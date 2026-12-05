import { useState } from 'react';
import { useLocation, useNavigate } from 'react-router-dom';
import Sheet from '../ui/Sheet';
import MealPhoto from '../ui/MealPhoto';
import { deleteMeal, deleteInsulinDose, deleteGlucoseReading } from '../../../lib/dataService';
import { useSettings } from '../../../contexts/SettingsContext';
import { formatGlucose } from '../../../hooks/useDashboardData';

const TITLES = { meal: 'Meal', insulin: 'Insulin dose', glucose: 'Glucose reading' };
const LOG_PATHS = { meal: '/dashboard/meals/log', insulin: '/dashboard/insulin/log' };
const DELETERS = { meal: deleteMeal, insulin: deleteInsulinDose, glucose: deleteGlucoseReading };

const capitalize = (s) => (s ? s[0].toUpperCase() + s.slice(1) : s);

/** Dexcom readings and the seeded samples (no source, no real user) are read-only. */
export function canDeleteEntry(entry) {
  if (!entry?.id || entry.source === 'dexcom') return false;
  return Boolean(entry.source || (entry.user_id && entry.user_id !== 'guest-uid'));
}

/** What "Log again" carries into the log sheet: never the old time, so it logs as now. */
export function prefillFrom(entry) {
  if (entry.kind === 'meal') {
    return { food_name: entry.food_name ?? entry.name, carbs: entry.carbs, photo_id: entry.photo_id ?? null, photo_path: entry.photo_path ?? null, notes: entry.notes ?? '' };
  }
  return {
    units: entry.units,
    insulin_type: String(entry.insulin_type || 'bolus').toLowerCase(),
    brand: entry.brand ?? '',
    notes: entry.notes ?? '',
  };
}

function sourceLabel(source) {
  if (source === 'dexcom') return 'Dexcom';
  if (source === 'webmcp') return 'Agent logged';
  return source ? 'Manual' : 'Sample data';
}

function formatWhen(iso) {
  if (!iso) return null;
  return new Date(iso).toLocaleString([], { weekday: 'short', month: 'short', day: 'numeric', hour: '2-digit', minute: '2-digit' });
}

function details(entry, unit) {
  if (entry.kind === 'meal') {
    return [
      ['Food', entry.food_name ?? entry.name],
      ['Carbs', entry.carbs != null ? `${entry.carbs} g` : null],
      ['Type', capitalize(entry.meal_type)],
      ['Time', formatWhen(entry.logged_at ?? entry.created_at)],
      ['Note', entry.notes],
    ];
  }
  if (entry.kind === 'insulin') {
    return [
      ['Units', entry.units != null ? `${entry.units} u` : null],
      ['Type', capitalize(entry.insulin_type)],
      ['Brand', entry.brand],
      ['Time', formatWhen(entry.logged_at ?? entry.created_at)],
      ['Note', entry.notes],
    ];
  }
  return [
    ['Value', `${formatGlucose(entry.value, unit)} ${unit}`],
    ['Time', formatWhen(entry.recorded_at)],
    ['Source', sourceLabel(entry.source)],
    ['Note', entry.notes],
  ];
}

function EntryBody({ entry, onClose }) {
  const navigate = useNavigate();
  const { pathname } = useLocation();
  const { settings } = useSettings();
  const unit = settings?.glucoseUnit ?? 'mg/dL';
  const [confirming, setConfirming] = useState(false);
  const [deleting, setDeleting] = useState(false);
  const [error, setError] = useState(null);
  const noun = TITLES[entry.kind].toLowerCase();

  function logAgain() {
    onClose();
    navigate(LOG_PATHS[entry.kind], { state: { background: pathname, prefill: prefillFrom(entry) } });
  }

  async function confirmDelete() {
    setDeleting(true);
    setError(null);
    const { error: err } = await DELETERS[entry.kind](entry.id);
    setDeleting(false);
    if (err) {
      setError("Couldn't delete this. Check your connection and try again.");
      return;
    }
    onClose();
  }

  const secondary = 'h-11 rounded-lg border border-border-default bg-surface-raised font-body text-body-base font-medium text-text-primary focus-visible:outline focus-visible:outline-2 focus-visible:outline-primary disabled:opacity-50';

  return (
    <div className="flex flex-col gap-md">
      {entry.kind === 'meal' && (entry.photo_id || entry.photo_path) && (
        <MealPhoto photoId={entry.photo_id} photoPath={entry.photo_path} size={96} alt={`Photo of ${entry.food_name ?? entry.name ?? 'meal'}`} />
      )}

      <dl className="flex flex-col divide-y divide-border-subtle rounded-lg border border-border-subtle bg-surface-raised">
        {details(entry, unit)
          .filter(([, value]) => value != null && value !== '')
          .map(([label, value]) => (
            <div key={label} className="flex items-baseline justify-between gap-md px-3 py-2">
              <dt className="font-body text-body-base text-text-secondary">{label}</dt>
              <dd className="font-body text-body-base text-text-primary text-right tabular-nums break-words min-w-0">{value}</dd>
            </div>
          ))}
      </dl>

      {error && <p role="alert" className="font-body text-body-base text-glucose-low">{error}</p>}

      {confirming ? (
        <div className="flex flex-col gap-sm" role="group" aria-labelledby="entry-delete-q">
          <p id="entry-delete-q" className="font-body text-body-base text-text-primary">Delete this {noun}? This cannot be undone.</p>
          <div className="grid grid-cols-2 gap-sm">
            <button type="button" onClick={() => setConfirming(false)} disabled={deleting} className={secondary}>Cancel</button>
            <button
              type="button"
              onClick={confirmDelete}
              disabled={deleting}
              className={`${secondary} text-glucose-low`}
            >
              {deleting ? 'Deleting…' : 'Delete'}
            </button>
          </div>
        </div>
      ) : (
        <div className="flex flex-col gap-sm">
          {LOG_PATHS[entry.kind] && (
            <button
              type="button"
              onClick={logAgain}
              className="h-11 rounded-lg bg-primary text-on-primary font-body text-body-base font-medium focus-visible:outline focus-visible:outline-2 focus-visible:outline-primary"
            >
              Log again
            </button>
          )}
          {canDeleteEntry(entry) && (
            <button type="button" onClick={() => setConfirming(true)} className={secondary}>Delete</button>
          )}
        </div>
      )}
    </div>
  );
}

// `entry` is a raw meal, dose or reading plus `kind`; null closes the sheet.
export default function EntrySheet({ entry, onOpenChange }) {
  // Keep the last entry so the sheet still has content while it slides out.
  const [shown, setShown] = useState(entry);
  if (entry && entry !== shown) setShown(entry);

  return (
    <Sheet open={Boolean(entry)} onOpenChange={onOpenChange} title={shown ? TITLES[shown.kind] : undefined}>
      {shown && <EntryBody key={shown.id ?? shown.logged_at ?? shown.recorded_at} entry={shown} onClose={() => onOpenChange(false)} />}
    </Sheet>
  );
}
