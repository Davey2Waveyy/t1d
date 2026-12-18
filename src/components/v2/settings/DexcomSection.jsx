import { useEffect, useId, useState } from 'react';
import Field, { inputCls } from '../ui/Field';
import Sheet from '../ui/Sheet';
import { useSettings } from '../../../contexts/SettingsContext';
import { isNativeApp } from '../../../lib/native';
import {
  DEXCOM_REGIONS,
  canRememberPassword,
  connectDexcom,
  disconnectDexcom,
  explainDexcomError,
  getDexcomConnection,
  getDexcomGlucose,
  needsDexcomLogin,
  subscribeToDexcomChanges,
  syncDexcom,
} from '../../../lib/dexcomShare';

const btnPrimary = 'h-11 px-md rounded-lg bg-primary text-on-primary font-body text-body-base font-semibold disabled:opacity-50 transition-opacity';
const btnQuiet = 'h-11 px-md rounded-lg border border-border-default text-text-primary font-body text-body-base font-medium disabled:opacity-50';

const PROMISES = [
  { icon: 'visibility', title: 'Reads glucose only', body: 'Readings and trend arrows. BetaTrace can’t change anything in your Dexcom account.' },
  { icon: 'lock', title: 'Your login goes straight to Dexcom', body: 'Sent from this device to Dexcom over HTTPS. No BetaTrace server ever sees it.' },
  { icon: 'link_off', title: 'Disconnect any time', body: 'Removes your login and every Dexcom reading from this device.' },
];

function ago(iso) {
  if (!iso) return null;
  const m = Math.round((Date.now() - new Date(iso).getTime()) / 60000);
  return m < 1 ? 'just now' : m < 60 ? `${m} min ago` : `${Math.floor(m / 60)} h ago`;
}

function ConnectSheet({ open, onOpenChange, conn, reconnect }) {
  const ids = useId();
  const [form, setForm] = useState({ accountName: '', password: '', region: 'ous', remember: true });
  const [showPassword, setShowPassword] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState(null);
  const set = (key) => (e) => setForm((f) => ({ ...f, [key]: e.target.type === 'checkbox' ? e.target.checked : e.target.value }));

  async function submit(event) {
    event.preventDefault();
    setBusy(true);
    setError(null);
    try {
      await connectDexcom({
        ...form,
        remember: form.remember && canRememberPassword(),
        accountName: reconnect ? conn.accountName : form.accountName,
        region: reconnect ? conn.region : form.region,
      });
      setForm((f) => ({ ...f, password: '' }));
      onOpenChange(false);
    } catch (err) {
      setError(explainDexcomError(err.code) ?? 'Could not connect to Dexcom.');
    } finally {
      setBusy(false);
    }
  }

  return (
    <Sheet open={open} onOpenChange={onOpenChange} title={reconnect ? 'Sign in to Dexcom again' : 'Connect Dexcom'}>
      <form onSubmit={submit} className="flex flex-col gap-md">
        {!reconnect && (
          <ul className="flex flex-col divide-y divide-border-subtle rounded-lg border border-border-subtle">
            {PROMISES.map((p) => (
              <li key={p.title} className="flex gap-sm p-sm">
                <span className="material-symbols-outlined text-[20px] text-text-secondary" aria-hidden="true">{p.icon}</span>
                <div className="flex flex-col">
                  <span className="font-body text-body-base font-medium text-text-primary">{p.title}</span>
                  <span className="font-body text-[13px] leading-snug text-text-secondary">{p.body}</span>
                </div>
              </li>
            ))}
          </ul>
        )}

        {reconnect ? (
          <p className="font-body text-body-base text-text-secondary">
            Signed in as <span className="text-text-primary">{conn.accountName}</span>. Enter your Dexcom password to keep readings coming in.
          </p>
        ) : (
          <Field label="Dexcom email or username">
            <input className={inputCls} autoComplete="username" autoCapitalize="none" spellCheck={false} value={form.accountName} onChange={set('accountName')} required />
          </Field>
        )}

        <Field label="Password">
          <div className="relative">
            <input
              className={`${inputCls} w-full pr-12`}
              type={showPassword ? 'text' : 'password'}
              autoComplete="current-password"
              value={form.password}
              onChange={set('password')}
              required
            />
            <button
              type="button"
              onClick={() => setShowPassword((v) => !v)}
              aria-label={showPassword ? 'Hide password' : 'Show password'}
              aria-pressed={showPassword}
              className="absolute inset-y-0 right-0 flex w-11 items-center justify-center text-text-secondary"
            >
              <span className="material-symbols-outlined text-[20px]" aria-hidden="true">{showPassword ? 'visibility_off' : 'visibility'}</span>
            </button>
          </div>
        </Field>

        {!reconnect && (
          <Field label="Where your Dexcom account is">
            <select className={inputCls} value={form.region} onChange={set('region')}>
              {Object.entries(DEXCOM_REGIONS).map(([key, r]) => <option key={key} value={key}>{r.label}</option>)}
            </select>
          </Field>
        )}

        {canRememberPassword() && (
          <label htmlFor={`${ids}-remember`} className="flex items-start gap-sm">
            <input id={`${ids}-remember`} type="checkbox" className="mt-1 h-4 w-4 accent-primary" checked={form.remember} onChange={set('remember')} />
            <span className="flex flex-col">
              <span className="font-body text-body-base text-text-primary">Stay signed in</span>
              <span className="font-body text-[13px] text-text-secondary">Your password is kept encrypted on this device only.</span>
              {isNativeApp() && (
                <span className="font-body text-[13px] text-text-secondary">Home Screen widgets use this login, stored in the iPhone Keychain.</span>
              )}
            </span>
          </label>
        )}

        {error && (
          <p role="alert" className="flex items-start gap-sm rounded-lg border border-glucose-low/30 bg-glucose-low/10 p-sm font-body text-body-base text-text-primary">
            <span className="material-symbols-outlined text-[20px] text-glucose-low" aria-hidden="true">error</span>
            {error}
          </p>
        )}

        <button type="submit" disabled={busy} className={`${btnPrimary} w-full`}>
          {busy ? 'Connecting…' : reconnect ? 'Sign in' : 'Connect'}
        </button>

        {!reconnect && (
          <p className="font-body text-[13px] text-text-muted">
            Needs Share turned on in the Dexcom app. This is an unofficial connection for personal use; keep relying on your
            Dexcom alerts for treatment decisions.
          </p>
        )}
      </form>
    </Sheet>
  );
}

export default function DexcomSection() {
  const { settings } = useSettings();
  const mgdl = (settings?.glucoseUnit ?? settings?.glucose_unit) === 'mg/dL';
  const [conn, setConn] = useState(() => getDexcomConnection());
  const [latest, setLatest] = useState(() => getDexcomGlucose()[0] ?? null);
  // Mode is fixed when the sheet opens, so connecting doesn't flip it to the reconnect form mid-close;
  // `opens` remounts the sheet (fresh form) only when it opens.
  const [sheet, setSheet] = useState({ open: false, reconnect: false, opens: 0 });
  const openSheet = () => setSheet((s) => ({ open: true, reconnect: Boolean(conn), opens: s.opens + 1 }));
  const [busy, setBusy] = useState(false);

  useEffect(() => subscribeToDexcomChanges(() => {
    setConn(getDexcomConnection());
    setLatest(getDexcomGlucose()[0] ?? null);
  }), []);

  const needsLogin = needsDexcomLogin(conn?.lastError);
  const live = conn && !needsLogin;
  const status = live ? 'Live' : needsLogin ? 'Signed out' : 'Not connected';

  async function syncNow() {
    setBusy(true);
    await syncDexcom();
    setBusy(false);
  }

  return (
    <section className="flex flex-col gap-sm rounded-lg border border-border-subtle bg-surface-raised p-md" aria-labelledby="dexcom-title">
      <div className="flex items-center justify-between">
        <h2 id="dexcom-title" className="font-body text-[16px] font-semibold text-text-primary">Dexcom</h2>
        <span className={`inline-flex items-center gap-1.5 font-body text-[13px] ${live ? 'text-glucose-normal' : 'text-text-secondary'}`}>
          <span className={`h-2 w-2 rounded-full ${live ? 'bg-glucose-normal' : needsLogin ? 'bg-glucose-high' : 'bg-text-muted'}`} aria-hidden="true" />
          {status}
        </span>
      </div>

      {!conn && (
        <p className="font-body text-body-base text-text-secondary">Bring in your CGM readings live, every 5 minutes.</p>
      )}

      {conn && (
        <div className="flex flex-col gap-0.5" aria-live="polite">
          {latest && (
            <span className="font-body text-body-base text-text-primary tabular-nums">
              {mgdl ? `${Math.round(latest.value)} mg/dL` : `${(latest.value / 18.016).toFixed(1)} mmol/L`} {latest.trend ?? ''}
              <span className="text-text-secondary"> · {ago(latest.recorded_at)}</span>
            </span>
          )}
          <span className="font-body text-[13px] text-text-secondary">
            {conn.accountName}{conn.lastSyncAt ? ` · synced ${ago(conn.lastSyncAt)}` : ''}
          </span>
        </div>
      )}

      {conn?.lastError && (
        <p role="alert" className="flex items-start gap-sm rounded-lg border border-glucose-high/30 bg-glucose-high/10 p-sm font-body text-body-base text-text-primary">
          <span className="material-symbols-outlined text-[20px] text-glucose-high" aria-hidden="true">warning</span>
          {explainDexcomError(conn.lastError)}
        </p>
      )}

      <div className="flex flex-wrap gap-sm pt-xs">
        {(!conn || needsLogin) && (
          <button type="button" onClick={openSheet} className={btnPrimary}>
            {conn ? 'Sign in again' : 'Connect Dexcom'}
          </button>
        )}
        {live && <button type="button" onClick={syncNow} disabled={busy} className={btnQuiet}>{busy ? 'Syncing…' : 'Sync now'}</button>}
        {conn && <button type="button" onClick={disconnectDexcom} disabled={busy} className={btnQuiet}>Disconnect</button>}
      </div>

      <ConnectSheet
        key={sheet.opens}
        open={sheet.open}
        onOpenChange={(open) => setSheet((s) => ({ ...s, open }))}
        conn={conn}
        reconnect={sheet.reconnect}
      />
    </section>
  );
}
