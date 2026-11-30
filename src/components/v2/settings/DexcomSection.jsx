import { useEffect, useState } from 'react';
import Field, { inputCls } from '../ui/Field';
import { useSettings } from '../../../contexts/SettingsContext';
import {
  DEXCOM_REGIONS,
  connectDexcom,
  disconnectDexcom,
  explainDexcomError,
  getDexcomConnection,
  getDexcomGlucose,
  subscribeToDexcomChanges,
  syncDexcom,
} from '../../../lib/dexcomShare';

const sectionCls = 'bg-surface-raised border border-border-subtle rounded-lg p-sm sm:p-md flex flex-col gap-sm';
const btnPrimary = 'bg-primary text-on-primary py-sm px-md rounded-full font-body text-body-base font-semibold disabled:opacity-50 active:scale-[0.98] transition-transform';
const btnQuiet = 'border border-border-default text-text-primary py-sm px-md rounded-full font-body text-body-base disabled:opacity-50';

function minutesAgo(iso) {
  if (!iso) return null;
  const m = Math.round((Date.now() - new Date(iso).getTime()) / 60000);
  return m < 1 ? 'just now' : m < 60 ? `${m} min ago` : `${Math.floor(m / 60)} h ago`;
}

export default function DexcomSection() {
  const { settings } = useSettings();
  const mgdl = (settings?.glucoseUnit ?? settings?.glucose_unit) === 'mg/dL';
  const [conn, setConn] = useState(() => getDexcomConnection());
  const [latest, setLatest] = useState(() => getDexcomGlucose()[0] ?? null);
  const [form, setForm] = useState({ accountName: '', password: '', region: 'ous', remember: false });
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState(null);

  useEffect(() => subscribeToDexcomChanges(() => {
    setConn(getDexcomConnection());
    setLatest(getDexcomGlucose()[0] ?? null);
  }), []);

  const needsLogin = !conn || (conn.lastError && /PasswordInvalid|AccountNotFound|MaxAttempts|AccountLocked|SessionExpired/i.test(conn.lastError));
  const set = (key) => (e) => setForm((f) => ({ ...f, [key]: e.target.type === 'checkbox' ? e.target.checked : e.target.value }));

  async function connect(event) {
    event.preventDefault();
    setBusy(true);
    setError(null);
    try {
      await connectDexcom({ ...form, accountName: form.accountName || conn?.accountName, region: conn?.region ?? form.region });
      setForm((f) => ({ ...f, password: '' }));
    } catch (err) {
      setError(explainDexcomError(err.code) ?? 'Could not connect to Dexcom.');
    } finally {
      setBusy(false);
    }
  }

  async function syncNow() {
    setBusy(true);
    await syncDexcom();
    setBusy(false);
  }

  return (
    <form onSubmit={connect} className={sectionCls} aria-labelledby="dexcom-title">
      <div className="flex items-center gap-sm">
        <span className="material-symbols-outlined text-[20px] text-primary" aria-hidden="true">sensors</span>
        <h2 id="dexcom-title" className="font-body text-[16px] font-semibold text-text-primary">Live Dexcom</h2>
        <span className="ml-auto rounded-full border border-border-default px-2 py-0.5 font-mono text-[10px] uppercase tracking-widest text-text-secondary">Beta</span>
      </div>

      {conn && (
        <div className="flex flex-col gap-1 rounded-lg border border-border-subtle bg-surface-overlay p-sm" aria-live="polite">
          <span className="font-body text-body-base text-text-primary">
            Connected as <b>{conn.accountName}</b>
          </span>
          <span className="font-mono text-[11px] text-text-secondary">
            {latest ? `Latest ${mgdl ? Math.round(latest.value) + ' mg/dL' : (latest.value / 18.016).toFixed(1) + ' mmol/L'} ${latest.trend ?? ''} · ${minutesAgo(latest.recorded_at)}` : 'No readings yet'}
            {conn.lastSyncAt ? ` · synced ${minutesAgo(conn.lastSyncAt)}` : ''}
          </span>
        </div>
      )}

      {(error || conn?.lastError) && (
        <p role="alert" className="rounded-lg border border-glucose-low/20 bg-glucose-low/10 px-md py-sm text-body-base text-glucose-low">
          {error ?? explainDexcomError(conn.lastError)}
        </p>
      )}

      {needsLogin && (
        <>
          {!conn && (
            <p className="font-body text-body-base text-text-secondary">
              Pull your CGM readings in every 5 minutes. Uses Dexcom Share (turn it on in the Dexcom app, with at least one follower).
              Your login goes straight from this device to Dexcom; BetaTrace never sees it.
            </p>
          )}
          <div className="grid grid-cols-1 sm:grid-cols-2 gap-sm">
            {!conn && (
              <Field label="Dexcom username or email">
                <input className={inputCls} autoComplete="username" value={form.accountName} onChange={set('accountName')} required />
              </Field>
            )}
            <Field label="Password">
              <input className={inputCls} type="password" autoComplete="current-password" value={form.password} onChange={set('password')} required />
            </Field>
            {!conn && (
              <Field label="Region">
                <select className={inputCls} value={form.region} onChange={set('region')}>
                  {Object.entries(DEXCOM_REGIONS).map(([key, r]) => <option key={key} value={key}>{r.label}</option>)}
                </select>
              </Field>
            )}
          </div>
          <label className="flex items-start gap-sm font-body text-body-base text-text-secondary">
            <input type="checkbox" className="mt-1 accent-primary" checked={form.remember} onChange={set('remember')} />
            <span>Remember password on this device, so expired sessions renew on their own. Off: you re-enter it about once a day.</span>
          </label>
        </>
      )}

      <div className="flex flex-wrap gap-sm">
        {needsLogin && <button type="submit" disabled={busy} className={btnPrimary}>{busy ? 'Connecting…' : conn ? 'Reconnect' : 'Connect Dexcom'}</button>}
        {conn && !needsLogin && <button type="button" onClick={syncNow} disabled={busy} className={btnQuiet}>{busy ? 'Syncing…' : 'Sync now'}</button>}
        {conn && <button type="button" onClick={disconnectDexcom} disabled={busy} className={btnQuiet}>Disconnect</button>}
      </div>

      <p className="font-mono text-[11px] text-text-muted">
        Unofficial connection, for personal use. Readings can lag the Dexcom app by a few minutes. Not for treatment decisions:
        use your Dexcom alerts and confirm with a meter.
      </p>
    </form>
  );
}
