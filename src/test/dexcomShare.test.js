import { describe, it, expect, beforeEach, vi } from 'vitest';
import { setWidgetConfig, reloadWidgets } from '../lib/native';

vi.mock('../lib/native', () => ({ setWidgetConfig: vi.fn(), reloadWidgets: vi.fn(), isNativeApp: () => false }));
import {
  connectDexcom, syncDexcom, disconnectDexcom, getDexcomConnection, getDexcomGlucose,
  parseShareReading, mergeReadings, explainDexcomError, subscribeToDexcomChanges,
} from '../lib/dexcomShare';
import { getDemoSnapshot } from '../lib/dataService';

const NOW = Date.parse('2026-11-30T17:00:00Z');
const reading = (minsAgo, value, Trend = 'Flat') => ({ WT: `Date(${NOW - minsAgo * 60000})`, ST: `Date(${NOW - minsAgo * 60000})`, Value: value, Trend });

/** Fake Dexcom Share: replies are raw text, like the real servers (logins answer with a bare JSON string). */
function fakeDexcom({ password = 'right', sessionValid = true, readings = [reading(2, 113), reading(7, 110)] } = {}) {
  const calls = [];
  const state = { sessionValid };
  const fetchImpl = async (url, init) => {
    const path = url.split('/Services/')[1].split('?')[0];
    calls.push(path);
    const body = JSON.parse(init.body);
    const reply = (status, payload) => ({ ok: status < 400, status, text: async () => JSON.stringify(payload) });
    if (path.endsWith('AuthenticatePublisherAccount') || path.endsWith('LoginPublisherAccountById')) {
      if (body.password !== password) return reply(500, { Code: 'AccountPasswordInvalid', Message: 'Publisher account password failed' });
      state.sessionValid = true;
      return reply(200, path.endsWith('Account') ? 'acc-123' : 'sess-456');
    }
    if (!state.sessionValid) return reply(500, { Code: 'SessionIdNotFound', Message: 'Session ID not found' });
    return reply(200, readings);
  };
  return { fetchImpl, calls, state };
}

beforeEach(() => { localStorage.clear(); vi.clearAllMocks(); });

describe('parseShareReading', () => {
  it('reads Dexcom dates, values and trends (string or number)', () => {
    expect(parseShareReading(reading(0, 120, 'FortyFiveUp'))).toMatchObject({ value: 120, unit: 'mg/dL', trend: '↗', source: 'dexcom', recorded_at: new Date(NOW).toISOString() });
    expect(parseShareReading({ WT: '/Date(1700000000000)/', Value: 90, Trend: 7 }).trend).toBe('⇊');
    expect(parseShareReading({ WT: 'nonsense', Value: 90 })).toBeNull();
  });

  it('merges by timestamp and drops readings older than 30 days', () => {
    const a = parseShareReading(reading(5, 100));
    const old = parseShareReading(reading(31 * 24 * 60, 100));
    const merged = mergeReadings([a, old], [parseShareReading(reading(5, 100)), parseShareReading(reading(0, 104))], NOW);
    expect(merged.map((r) => r.value)).toEqual([104, 100]);
  });
});

describe('connect + sync', () => {
  it('connects, stores readings, and never keeps the password unless asked', async () => {
    const dex = fakeDexcom();
    const conn = await connectDexcom({ accountName: ' me@example.com ', password: 'right' }, { fetchImpl: dex.fetchImpl, now: NOW });
    expect(conn).toMatchObject({ accountName: 'me@example.com', region: 'ous', sessionId: 'sess-456', hasPassword: false });
    expect(JSON.stringify(localStorage)).not.toContain('right');
    expect(getDexcomGlucose().map((r) => r.value)).toEqual([113, 110]);
    expect(dex.calls).toEqual(['General/AuthenticatePublisherAccount', 'General/LoginPublisherAccountById', 'Publisher/ReadPublisherLatestGlucoseValues']);
  });

  it('rejects a wrong password with a clear message', async () => {
    const dex = fakeDexcom();
    await expect(connectDexcom({ accountName: 'me', password: 'wrong' }, { fetchImpl: dex.fetchImpl })).rejects.toMatchObject({ code: 'AccountPasswordInvalid' });
    expect(explainDexcomError('AccountPasswordInvalid')).toMatch(/Outside the US/);
    expect(getDexcomConnection()).toBeNull();
  });

  it('renews an expired session silently when the password is remembered', async () => {
    const dex = fakeDexcom();
    await connectDexcom({ accountName: 'me', password: 'right', remember: true }, { fetchImpl: dex.fetchImpl, now: NOW });
    dex.state.sessionValid = false;
    dex.calls.length = 0;
    expect(await syncDexcom({ fetchImpl: dex.fetchImpl, now: NOW })).toMatchObject({ status: 'ok' });
    expect(dex.calls).toEqual(['Publisher/ReadPublisherLatestGlucoseValues', 'General/AuthenticatePublisherAccount', 'General/LoginPublisherAccountById', 'Publisher/ReadPublisherLatestGlucoseValues']);
  });

  it('stores a remembered password only encrypted', async () => {
    await connectDexcom({ accountName: 'me', password: 'hunter2-secret', remember: true }, { fetchImpl: fakeDexcom({ password: 'hunter2-secret' }).fetchImpl, now: NOW });
    expect(JSON.stringify(localStorage)).not.toContain('hunter2');
    expect(getDexcomConnection()).toMatchObject({ hasPassword: true });
    expect(JSON.stringify(getDexcomConnection())).not.toContain('sealed');
  });

  it('encrypts a plain-text password left by an older version, then still renews with it', async () => {
    const dex = fakeDexcom();
    await connectDexcom({ accountName: 'me', password: 'right' }, { fetchImpl: dex.fetchImpl, now: NOW });
    const legacy = JSON.parse(localStorage.getItem('betatrace_dexcom_connection'));
    localStorage.setItem('betatrace_dexcom_connection', JSON.stringify({ ...legacy, password: 'right' }));
    dex.state.sessionValid = false;
    expect(await syncDexcom({ fetchImpl: dex.fetchImpl, now: NOW })).toMatchObject({ status: 'ok' });
    expect(localStorage.getItem('betatrace_dexcom_connection')).not.toContain('right');
  });

  it('asks for the password again when the session expires and none is remembered', async () => {
    const dex = fakeDexcom();
    await connectDexcom({ accountName: 'me', password: 'right' }, { fetchImpl: dex.fetchImpl, now: NOW });
    dex.state.sessionValid = false;
    expect(await syncDexcom({ fetchImpl: dex.fetchImpl })).toMatchObject({ status: 'needs-login', error: 'SessionExpired' });
    expect(getDexcomConnection().lastError).toBe('SessionExpired');
  });

  it('stops calling Dexcom after it rejects the login (lockout guard)', async () => {
    const dex = fakeDexcom();
    await connectDexcom({ accountName: 'me', password: 'right', remember: true }, { fetchImpl: dex.fetchImpl, now: NOW });
    // password changed on Dexcom's side; session also expired
    const changed = fakeDexcom({ password: 'new', sessionValid: false });
    expect(await syncDexcom({ fetchImpl: changed.fetchImpl })).toMatchObject({ status: 'needs-login', error: 'AccountPasswordInvalid' });
    changed.calls.length = 0;
    expect(await syncDexcom({ fetchImpl: changed.fetchImpl })).toMatchObject({ status: 'needs-login' });
    expect(changed.calls).toEqual([]);
  });

  it('does not bring the connection back when disconnected during a sync', async () => {
    const dex = fakeDexcom();
    await connectDexcom({ accountName: 'me', password: 'right' }, { fetchImpl: dex.fetchImpl, now: NOW });
    const slow = async (...args) => { disconnectDexcom(); return dex.fetchImpl(...args); };
    expect(await syncDexcom({ fetchImpl: slow, now: NOW })).toMatchObject({ status: 'disconnected' });
    expect(getDexcomConnection()).toBeNull();
    expect(getDexcomGlucose()).toEqual([]);
  });

  it('drops an old plain-text password even while sign-in is blocked', async () => {
    await connectDexcom({ accountName: 'me', password: 'right' }, { fetchImpl: fakeDexcom().fetchImpl, now: NOW });
    const c = JSON.parse(localStorage.getItem('betatrace_dexcom_connection'));
    localStorage.setItem('betatrace_dexcom_connection', JSON.stringify({ ...c, password: 'right', lastError: 'AccountPasswordInvalid' }));
    expect(await syncDexcom({ fetchImpl: fakeDexcom().fetchImpl })).toMatchObject({ status: 'needs-login' });
    expect(localStorage.getItem('betatrace_dexcom_connection')).not.toContain('right');
  });

  it('notifies listeners and clears everything on disconnect', async () => {
    const events = [];
    const off = subscribeToDexcomChanges((e) => events.push(e.type));
    await connectDexcom({ accountName: 'me', password: 'right' }, { fetchImpl: fakeDexcom().fetchImpl, now: NOW });
    disconnectDexcom();
    off();
    expect(events).toEqual(['connect', 'disconnect']);
    expect(getDexcomConnection()).toBeNull();
    expect(getDexcomGlucose()).toEqual([]);
  });
});

describe('iOS widgets', () => {
  it('hands the login to the widgets only when staying signed in, and takes it back on disconnect', async () => {
    await connectDexcom({ accountName: ' me ', password: 'right', region: 'us', remember: true }, { fetchImpl: fakeDexcom().fetchImpl, now: NOW });
    expect(setWidgetConfig).toHaveBeenLastCalledWith({ dexcom: { accountName: 'me', password: 'right', region: 'us' } });
    await connectDexcom({ accountName: 'me', password: 'right' }, { fetchImpl: fakeDexcom().fetchImpl, now: NOW });
    expect(setWidgetConfig).toHaveBeenLastCalledWith({ dexcom: null });
    disconnectDexcom();
    expect(setWidgetConfig).toHaveBeenLastCalledWith({ dexcom: null });
  });

  it('reloads widgets after a successful sync, and clears their login when Dexcom rejects it', async () => {
    await connectDexcom({ accountName: 'me', password: 'right', remember: true }, { fetchImpl: fakeDexcom().fetchImpl, now: NOW });
    await syncDexcom({ fetchImpl: fakeDexcom().fetchImpl, now: NOW });
    expect(reloadWidgets).toHaveBeenCalledTimes(1);
    setWidgetConfig.mockClear();
    await syncDexcom({ fetchImpl: fakeDexcom({ password: 'new', sessionValid: false }).fetchImpl });
    expect(setWidgetConfig).toHaveBeenCalledWith({ dexcom: null });
    expect(reloadWidgets).toHaveBeenCalledTimes(1);
  });
});

describe('live mode in the data layer', () => {
  it('replaces every seeded sample with real Dexcom data, and keeps manual entries', async () => {
    const before = getDemoSnapshot();
    expect(before.meals.length).toBeGreaterThan(0);
    await connectDexcom({ accountName: 'me', password: 'right' }, { fetchImpl: fakeDexcom().fetchImpl, now: NOW });
    const live = getDemoSnapshot();
    expect(live.glucose.every((r) => r.source === 'dexcom')).toBe(true);
    expect(live.glucose.map((r) => r.value)).toEqual([113, 110]);
    expect(live.meals).toEqual([]);
    expect(live.insulin).toEqual([]);
    disconnectDexcom();
    expect(getDemoSnapshot().meals.length).toBe(before.meals.length);
  });
});
