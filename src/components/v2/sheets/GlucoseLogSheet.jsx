import { useState } from 'react';
import { useNavigate, useLocation } from 'react-router-dom';
import Sheet from '../ui/Sheet';
import Field, { inputCls } from '../ui/Field';
import WhenField, { resolveWhen } from '../ui/WhenField';
import { isDexcomConnected } from '../../../lib/dexcomShare';
import { addGlucoseReading } from '../../../lib/dataService';
import { useOnline } from '../../../hooks/useOnline';
import { tapFeedback } from '../../../lib/native';
import { useSettings } from '../../../contexts/SettingsContext';
import { toMgDl } from '../../../lib/glucoseUnits';

export default function GlucoseLogSheet() {
  const navigate = useNavigate();
  const { state } = useLocation();
  const { settings } = useSettings();
  const prefill = state?.prefill ?? {};
  const [value, setValue] = useState(prefill.value != null ? String(prefill.value) : '');
  const [unit, setUnit] = useState(prefill.unit ?? settings.glucoseUnit ?? 'mg/dL');
  const [notes, setNotes] = useState(prefill.notes ?? '');
  const [when, setWhen] = useState(prefill.recorded_at ?? null);
  const [dexcom] = useState(isDexcomConnected);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState(null);
  const online = useOnline();

  const close = () => navigate(state?.background ?? '/dashboard');

  async function submit(event) {
    event.preventDefault();
    if (!value || !online) return;

    setSaving(true);
    setError(null);
    const { error: saveError } = await addGlucoseReading({
      value: toMgDl(value, unit),
      unit,
      notes,
      recorded_at: resolveWhen(when),
    });
    setSaving(false);

    if (saveError) {
      setError(saveError.message ?? 'Save failed - check connection.');
      return;
    }

    tapFeedback();
    close();
  }

  return (
    <Sheet open onOpenChange={(open) => { if (!open) close(); }} title="Log glucose reading">
      <form onSubmit={submit} className="flex flex-col gap-md">
        {dexcom && <p className="text-text-muted text-body-base">Dexcom is logging readings automatically. Add a fingerstick here.</p>}
        <Field label="Reading" unit={unit}>
          <input
            type="number"
            inputMode="decimal"
            autoFocus
            value={value}
            onChange={(event) => setValue(event.target.value)}
            placeholder="e.g. 108"
            className={inputCls}
          />
        </Field>
        <div className="flex flex-col gap-xs">
          <span id="glucose-unit-label" className="text-label-caps text-text-secondary">Unit</span>
          <div className="flex gap-sm" role="group" aria-labelledby="glucose-unit-label">
            {['mg/dL', 'mmol/L'].map((u) => (
              <button
                type="button"
                key={u}
                onClick={() => setUnit(u)}
                aria-pressed={unit === u}
                className={`flex-1 h-11 rounded-lg border font-body ${unit === u ? 'border-transparent bg-primary text-on-primary' : 'border-border-default bg-surface-raised text-text-secondary'}`}
              >
                {u}
              </button>
            ))}
          </div>
        </div>
        <WhenField value={when} onChange={setWhen} />
        <Field label="Note">
          <textarea
            value={notes}
            onChange={(event) => setNotes(event.target.value)}
            rows={3}
            placeholder="Meal context, symptoms, activity, or sensor check"
            className={`${inputCls} resize-none leading-relaxed`}
          />
        </Field>
        {!online && <p className="text-glucose-high text-body-base">You're offline - reconnect to save this reading.</p>}
        {error && <p className="text-glucose-low text-body-base">{error}</p>}
        <button
          type="submit"
          disabled={!online || !value || saving}
          className="mt-sm bg-primary text-on-primary py-md rounded-lg font-medium disabled:opacity-50 active:scale-[0.98] transition-transform"
        >
          {!online ? 'Offline - try later' : (saving ? 'Saving...' : 'Save reading')}
        </button>
      </form>
    </Sheet>
  );
}
