import { useState } from 'react';
import { inputCls } from './Field';

// "When did this happen?" for log sheets. Defaults to now; quick chips cover the usual
// "I forgot to log it" cases, and "Pick" opens the native date-time picker.
// value: ISO string or null (null = now, resolved at save time with resolveWhen).

const QUICK = [
  { label: 'Now', minutes: 0 },
  { label: '15 min ago', minutes: 15 },
  { label: '30 min ago', minutes: 30 },
  { label: '1 h ago', minutes: 60 },
];

/** ISO timestamp to save: the picked time, or now. Never in the future (a typed or iOS-picked time can be). */
export function resolveWhen(value) {
  const now = Date.now();
  const t = value ? new Date(value).getTime() : now;
  return new Date(Number.isFinite(t) ? Math.min(t, now) : now).toISOString();
}

// <input type="datetime-local"> wants local time without zone: YYYY-MM-DDTHH:mm
function toLocalInput(iso) {
  const d = new Date(iso);
  const pad = (n) => String(n).padStart(2, '0');
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(d.getHours())}:${pad(d.getMinutes())}`;
}

export default function WhenField({ value, onChange }) {
  const [quick, setQuick] = useState(value ? null : 0);
  // A prefilled time shows in the picker, so what will be saved is visible.
  const [picking, setPicking] = useState(Boolean(value));
  const chip = (active) =>
    `h-11 px-sm rounded-lg border active:scale-[0.97] transition-transform font-body text-body-base whitespace-nowrap ${active ? 'border-transparent bg-primary text-on-primary' : 'border-border-default bg-surface-raised text-text-secondary'}`;

  return (
    // Not <Field>: that wraps a <label>, and a label around several buttons would click the first one.
    <div className="flex flex-col gap-xs">
      <span id="when-label" className="text-label-caps text-text-secondary">When</span>
      <div className="flex flex-wrap gap-xs" role="group" aria-labelledby="when-label">
        {QUICK.map((q) => (
          <button
            key={q.label}
            type="button"
            aria-pressed={quick === q.minutes && !picking}
            className={chip(quick === q.minutes && !picking)}
            onClick={() => {
              setQuick(q.minutes);
              setPicking(false);
              onChange(q.minutes === 0 ? null : new Date(Date.now() - q.minutes * 60000).toISOString());
            }}
          >
            {q.label}
          </button>
        ))}
        <button type="button" aria-pressed={picking} className={chip(picking)} onClick={() => { setPicking(true); setQuick(null); }}>
          Pick…
        </button>
      </div>
      {picking && (
        <input
          type="datetime-local"
          aria-label="Date and time"
          className={`${inputCls} mt-xs`}
          max={toLocalInput(new Date().toISOString())}
          value={value ? toLocalInput(value) : toLocalInput(new Date().toISOString())}
          onChange={(e) => e.target.value && onChange(new Date(e.target.value).toISOString())}
        />
      )}
    </div>
  );
}
