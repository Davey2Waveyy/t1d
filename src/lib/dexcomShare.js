// Live Dexcom CGM readings via Dexcom Share, straight from the browser.
//
// Dexcom Share is the service behind the Dexcom app's "followers" feature. It has no public API;
// this uses the same calls as Sugarmate/xDrip/pydexcom. Its servers allow cross-origin requests,
// so nothing passes through a BetaTrace server: the login and readings stay on this device.
// Unofficial and personal-use: Dexcom can change or block it at any time.

import { canSeal, forgetKey, seal, unseal } from './secretVault'
import { reloadWidgets, setWidgetConfig } from './native'

const APP_ID = 'd89443d2-327c-4a6f-89e5-496bbb0317db' // public Share application id used by all Share clients
export const DEXCOM_REGIONS = {
  ous: { label: 'Outside the US (incl. Canada)', base: 'https://shareous1.dexcom.com' },
  us: { label: 'United States', base: 'https://share2.dexcom.com' },
  jp: { label: 'Japan', base: 'https://share.dexcom.jp' },
}

const CONNECTION_KEY = 'betatrace_dexcom_connection'
const READINGS_KEY = 'betatrace_dexcom_glucose'
const KEEP_DAYS = 30
const SESSION_ERRORS = /Session(NotValid|IdNotFound)/i
// Dexcom rejected the login itself. Never retry these automatically: repeated attempts can lock the account.
const AUTH_ERRORS = /PasswordInvalid|AccountNotFound|MaxAttempts|AccountLocked|InvalidArgument/i
const TRENDS = {
  DoubleUp: '⇈', SingleUp: '↑', FortyFiveUp: '↗', Flat: '→',
  FortyFiveDown: '↘', SingleDown: '↓', DoubleDown: '⇊',
}
const TREND_BY_NUMBER = [null, 'DoubleUp', 'SingleUp', 'FortyFiveUp', 'Flat', 'FortyFiveDown', 'SingleDown', 'DoubleDown']

export class DexcomError extends Error {
  constructor(code, message) {
    super(message || code)
    this.name = 'DexcomError'
    this.code = code
  }
  get isAuth() { return AUTH_ERRORS.test(this.code) }
  get isSession() { return SESSION_ERRORS.test(this.code) }
}

/* ---------- storage ---------- */

const memory = new Map()
const storage = () => (typeof localStorage !== 'undefined' ? localStorage : {
  getItem: (k) => (memory.has(k) ? memory.get(k) : null),
  setItem: (k, v) => memory.set(k, String(v)),
  removeItem: (k) => memory.delete(k),
})

function readJson(key, fallback) {
  try { return JSON.parse(storage().getItem(key)) ?? fallback } catch { return fallback }
}
const writeJson = (key, value) => storage().setItem(key, JSON.stringify(value))

const listeners = new Set()
export function subscribeToDexcomChanges(listener) {
  listeners.add(listener)
  return () => listeners.delete(listener)
}
function emit(detail) {
  for (const l of listeners) { try { l(detail) } catch (err) { console.error('Dexcom listener failed.', err) } }
}

/** { accountName, region, sessionId, hasPassword, connectedAt, lastSyncAt, lastError } or null. Never returns the password. */
export function getDexcomConnection() {
  const c = readJson(CONNECTION_KEY, null)
  if (!c) return null
  const { password, sealedPassword, ...safe } = c
  return { ...safe, hasPassword: Boolean(password || sealedPassword) }
}

export const isDexcomConnected = () => Boolean(readJson(CONNECTION_KEY, null))

/** True when syncing has stopped until the user signs in again. */
export const needsDexcomLogin = (code) => Boolean(code && (AUTH_ERRORS.test(code) || /SessionExpired/i.test(code)))

/** Stored readings as BetaTrace glucose records (mg/dL), newest first. */
export function getDexcomGlucose() {
  const list = readJson(READINGS_KEY, [])
  return Array.isArray(list) ? list : []
}

/* ---------- parsing ---------- */

export function parseShareReading(raw) {
  const ms = Number(String(raw?.WT ?? raw?.ST ?? '').match(/\d+/)?.[0])
  const value = Number(raw?.Value)
  if (!Number.isFinite(ms) || !Number.isFinite(value) || value <= 0) return null
  const trendKey = typeof raw.Trend === 'number' ? TREND_BY_NUMBER[raw.Trend] : raw.Trend
  return {
    id: `dexcom-${ms}`,
    value,
    unit: 'mg/dL',
    recorded_at: new Date(ms).toISOString(),
    source: 'dexcom',
    trend: TRENDS[trendKey] ?? null,
    notes: '',
    user_id: 'guest-uid',
  }
}

/** Merge new readings into stored history (dedupe by timestamp), keep the last KEEP_DAYS days. */
export function mergeReadings(existing, incoming, now = Date.now()) {
  const byId = new Map(existing.map((r) => [r.id, r]))
  for (const r of incoming) if (r) byId.set(r.id, r)
  const cutoff = now - KEEP_DAYS * 864e5
  return [...byId.values()]
    .filter((r) => new Date(r.recorded_at).getTime() >= cutoff)
    .sort((a, b) => new Date(b.recorded_at) - new Date(a.recorded_at))
}

/* ---------- Share API ---------- */

async function post(fetchImpl, base, path, body) {
  let res
  try {
    res = await fetchImpl(`${base}/ShareWebServices/Services/${path}`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Accept: 'application/json' },
      body: JSON.stringify(body ?? {}),
    })
  } catch {
    throw new DexcomError('Network', 'Could not reach Dexcom. Check your connection.')
  }
  const text = await res.text()
  let json
  try { json = JSON.parse(text) } catch { throw new DexcomError(`HTTP${res.status}`, 'Dexcom sent an unexpected reply.') }
  if (!res.ok || (json && typeof json === 'object' && !Array.isArray(json) && json.Code)) {
    throw new DexcomError(json?.Code || `HTTP${res.status}`, json?.Message)
  }
  return json
}

async function login(fetchImpl, base, accountName, password) {
  const accountId = await post(fetchImpl, base, 'General/AuthenticatePublisherAccount', { accountName, password, applicationId: APP_ID })
  const sessionId = await post(fetchImpl, base, 'General/LoginPublisherAccountById', { accountId, password, applicationId: APP_ID })
  if (typeof sessionId !== 'string' || /^0{8}-/.test(sessionId)) throw new DexcomError('AccountPasswordInvalid', 'Dexcom did not accept that login.')
  return sessionId
}

const fetchLatest = (fetchImpl, base, sessionId) =>
  post(fetchImpl, base, `Publisher/ReadPublisherLatestGlucoseValues?sessionId=${encodeURIComponent(sessionId)}&minutes=1440&maxCount=288`, {})

function store(raw, now) {
  const merged = mergeReadings(getDexcomGlucose(), (Array.isArray(raw) ? raw : []).map(parseShareReading), now)
  writeJson(READINGS_KEY, merged)
  return merged
}

export const canRememberPassword = canSeal

/**
 * Sign in, save the connection, and pull the last 24 h. `remember` keeps the password, encrypted
 * (see secretVault), so expired sessions renew silently. The plain password is never written anywhere.
 */
export async function connectDexcom({ accountName, password, region = 'ous', remember = false }, { fetchImpl = fetch, now = Date.now() } = {}) {
  const name = String(accountName ?? '').trim()
  if (!name || !password) throw new DexcomError('InvalidArgument', 'Enter your Dexcom username and password.')
  const base = (DEXCOM_REGIONS[region] ?? DEXCOM_REGIONS.ous).base
  const sessionId = await login(fetchImpl, base, name, password)
  const raw = await fetchLatest(fetchImpl, base, sessionId)
  // If the vault can't be used here (storage blocked), connect anyway without remembering.
  const sealedPassword = remember && canSeal() ? await seal(password).catch(() => null) : null
  writeJson(CONNECTION_KEY, {
    accountName: name, region, sessionId, ...(sealedPassword ? { sealedPassword } : {}),
    connectedAt: new Date(now).toISOString(), lastSyncAt: new Date(now).toISOString(), lastError: null,
  })
  const readings = store(raw, now)
  // iOS app only (no-op on the web): widgets sign in themselves from the Keychain, so they get the login only if the user chose to stay signed in.
  setWidgetConfig({ dexcom: sealedPassword ? { accountName: name, password, region } : null })
  emit({ type: 'connect', count: readings.length })
  return getDexcomConnection()
}

/**
 * Pull the latest 24 h. Renews an expired session with the remembered password if there is one.
 * After an auth failure it does nothing until the user reconnects (lockout guard).
 */
export async function syncDexcom({ fetchImpl = fetch, now = Date.now() } = {}) {
  const c = readJson(CONNECTION_KEY, null)
  if (!c) return { status: 'disconnected' }
  // Only write back if this connection is still the stored one: the user may have disconnected
  // (or reconnected) while a request was in flight.
  const stillCurrent = () => readJson(CONNECTION_KEY, null)?.connectedAt === c.connectedAt
  const save = (patch) => stillCurrent() && writeJson(CONNECTION_KEY, { ...c, ...patch })
  // Older versions stored the password in plain text: encrypt it (or drop it if we can't) before anything else.
  if (c.password) {
    const sealed = canSeal() ? await seal(c.password).catch(() => null) : null
    delete c.password
    if (sealed) c.sealedPassword = sealed
    save({})
  }
  if (c.lastError && AUTH_ERRORS.test(c.lastError)) return { status: 'needs-login', error: c.lastError }
  const base = (DEXCOM_REGIONS[c.region] ?? DEXCOM_REGIONS.ous).base
  try {
    let raw
    try {
      raw = await fetchLatest(fetchImpl, base, c.sessionId)
    } catch (err) {
      if (!(err instanceof DexcomError && err.isSession)) throw err
      const password = c.sealedPassword ? await unseal(c.sealedPassword) : null
      if (!password) {
        save({ sessionId: null, sealedPassword: undefined, lastError: 'SessionExpired' })
        emit({ type: 'error', error: 'SessionExpired' })
        return { status: 'needs-login', error: 'SessionExpired' }
      }
      c.sessionId = await login(fetchImpl, base, c.accountName, password)
      raw = await fetchLatest(fetchImpl, base, c.sessionId)
    }
    if (!stillCurrent()) return { status: 'disconnected' }
    const readings = store(raw, now)
    save({ sessionId: c.sessionId, lastSyncAt: new Date(now).toISOString(), lastError: null })
    emit({ type: 'sync', count: readings.length })
    reloadWidgets()
    return { status: 'ok', count: readings.length }
  } catch (err) {
    const code = err instanceof DexcomError ? err.code : 'Unknown'
    save({ lastError: code })
    // Dexcom rejected the login: take it away from the widgets too, so they can't retry it into a lockout.
    if (AUTH_ERRORS.test(code)) setWidgetConfig({ dexcom: null })
    emit({ type: 'error', error: code })
    return { status: AUTH_ERRORS.test(code) ? 'needs-login' : 'error', error: code }
  }
}

/** Forget the login and every Dexcom reading on this device; the app goes back to sample data. */
export function disconnectDexcom() {
  storage().removeItem(CONNECTION_KEY)
  storage().removeItem(READINGS_KEY)
  forgetKey()
  setWidgetConfig({ dexcom: null })
  emit({ type: 'disconnect' })
}

/** Plain-language version of a Dexcom error code, for the UI. */
export function explainDexcomError(code) {
  if (!code) return null
  if (/MaxAttempts|AccountLocked/i.test(code)) return 'Too many sign-in attempts. Dexcom paused sign-in for a while; wait 10 minutes, then reconnect.'
  if (/PasswordInvalid|AccountNotFound/i.test(code)) return 'Dexcom did not accept that login. Check the username, password, and region (a Canadian account is "Outside the US").'
  if (/SessionExpired/i.test(code)) return 'Your Dexcom session expired. Enter your password to reconnect.'
  if (/Network/i.test(code)) return 'Could not reach Dexcom. Check your connection.'
  return `Dexcom returned an error (${code}).`
}
