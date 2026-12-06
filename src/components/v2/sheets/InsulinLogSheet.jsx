import { useEffect, useRef, useState } from 'react';
import { useNavigate, useLocation } from 'react-router-dom';
import Sheet from '../ui/Sheet';
import Field, { inputCls } from '../ui/Field';
import WhenField, { resolveWhen } from '../ui/WhenField';
import { addInsulinDose, getInsulinDoses } from '../../../lib/dataService';
import { useOnline } from '../../../hooks/useOnline';
import { tapFeedback } from '../../../lib/native';

const TYPES = ['bolus', 'basal', 'correction'];
const EMPTY = { insulin_type: 'bolus', brand: '', units: '', injection_site: '', notes: '' };

/**
 * Repeat chips from past doses: distinct by type+brand+units, newest first.
 * Only repeats what the user logged before (seeded samples have neither source nor user_id); never computes a dose.
 */
export function recentDoseChips(doses, limit = 4) {
  const seen = new Set();
  const chips = [];
  const sorted = [...(doses ?? [])].sort((a, b) => new Date(b.logged_at) - new Date(a.logged_at));
  for (const d of sorted) {
    if (!d.source && !d.user_id) continue;
    const units = Number(d.units);
    if (!(units > 0)) continue;
    const type = String(d.insulin_type || 'bolus').toLowerCase();
    const brand = (d.brand || '').trim();
    const key = `${type}|${brand.toLowerCase()}|${units}`;
    if (seen.has(key)) continue;
    seen.add(key);
    chips.push({ key, insulin_type: type, brand, units, label: `${units}u${brand ? ` ${brand}` : ''} · ${type}` });
    if (chips.length >= limit) break;
  }
  return chips;
}

export default function InsulinLogSheet() {
  const navigate = useNavigate();
  const { state } = useLocation();
  const [form, setForm] = useState(() => {
    const p = state?.prefill ?? {};
    return { ...EMPTY, ...p, units: p.units != null ? String(p.units) : '' };
  });
  const [when, setWhen] = useState(state?.prefill?.logged_at ?? null);
  const [recent, setRecent] = useState([]);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState(null);
  const online = useOnline();
  const unitsRef = useRef(null);

  useEffect(() => {
    let alive = true;
    getInsulinDoses(30).then(({ data }) => { if (alive) setRecent(recentDoseChips(data)); });
    return () => { alive = false; };
  }, []);

  const close = () => navigate(state?.background ?? '/dashboard');
  const set = (key) => (event) => setForm({ ...form, [key]: event.target.value });

  async function submit(event) {
    event.preventDefault();
    if (!online) return;
    setSaving(true);
    setError(null);
    const { error: saveError } = await addInsulinDose({
      insulin_type: form.insulin_type,
      brand: form.brand,
      injection_site: form.injection_site,
      notes: form.notes,
      units: Number(form.units) || 0,
      logged_at: resolveWhen(when),
    });
    setSaving(false);

    if (saveError) {
      setError(saveError.message ?? 'Save failed.');
      return;
    }

    tapFeedback();
    close();
  }

  const chip = (active) =>
    `h-11 shrink-0 snap-start px-md rounded-lg border font-body active:scale-[0.97] transition-transform text-body-base whitespace-nowrap ${active ? 'border-transparent bg-primary text-on-primary' : 'border-border-default bg-surface-raised text-text-secondary'}`;

  return (
    <Sheet open onOpenChange={(open) => { if (!open) close(); }} title="Log insulin dose">
      <form onSubmit={submit} className="flex flex-col gap-md">
        {recent.length > 0 && (
          <div className="flex flex-col gap-xs">
            <span id="recent-doses-label" className="text-label-caps text-text-secondary">Recent</span>
            <div className="flex gap-xs overflow-x-auto snap-x snap-mandatory overscroll-x-contain no-scrollbar" role="group" aria-labelledby="recent-doses-label">
              {recent.map((r) => (
                <button
                  key={r.key}
                  type="button"
                  aria-label={`Fill form with ${r.label}`}
                  className={`${chip(false)} tabular-nums`}
                  onClick={() => {
                    setForm({ ...form, insulin_type: r.insulin_type, brand: r.brand, units: String(r.units) });
                    // Put the amount in front of the user to check, rather than letting a repeat slide through.
                    requestAnimationFrame(() => unitsRef.current?.select());
                  }}
                >
                  {r.label}
                </button>
              ))}
            </div>
          </div>
        )}
        <div className="flex flex-col gap-xs">
          <span id="insulin-type-label" className="text-label-caps text-text-secondary">Type</span>
          <div className="grid grid-cols-3 gap-sm" role="group" aria-labelledby="insulin-type-label">
            {TYPES.map((type) => (
              <button
                type="button"
                key={type}
                aria-pressed={form.insulin_type === type}
                onClick={() => setForm({ ...form, insulin_type: type })}
                className={`${chip(form.insulin_type === type)} capitalize`}
              >
                {type}
              </button>
            ))}
          </div>
        </div>
        <Field label="Units" unit="u">
          <input
            type="number"
            ref={unitsRef}
            inputMode="decimal"
            step="0.5"
            min="0"
            autoFocus
            value={form.units}
            onChange={set('units')}
            className="h-14 bg-surface-input border border-border-subtle rounded-lg px-md font-body text-[28px] tabular-nums text-text-primary focus:outline-none focus:border-primary transition-colors"
          />
        </Field>
        <Field label="Brand (optional)">
          <input type="text" value={form.brand} onChange={set('brand')} placeholder="e.g. Humalog" className={inputCls} />
        </Field>
        <WhenField value={when} onChange={setWhen} />
        <Field label="Note">
          <textarea
            value={form.notes}
            onChange={set('notes')}
            rows={3}
            placeholder="Dose reason, timing, site, or anything to review later"
            className={`${inputCls} resize-none leading-relaxed`}
          />
        </Field>
        {!online && <p className="text-glucose-high text-body-base">You're offline - reconnect to save this dose.</p>}
        {error && <p className="text-glucose-low text-body-base">{error}</p>}
        <button type="submit" disabled={!online || saving} className="mt-sm h-11 bg-primary text-on-primary rounded-lg font-body font-medium disabled:opacity-50 motion-safe:active:scale-[0.98] motion-safe:transition-transform">
          {!online ? 'Offline - try later' : (saving ? 'Saving...' : 'Save dose')}
        </button>
      </form>
    </Sheet>
  );
}
