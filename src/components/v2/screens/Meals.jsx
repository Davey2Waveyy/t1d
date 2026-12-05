import { useEffect, useMemo, useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { useDashboardData, formatGlucose } from '../../../hooks/useDashboardData';
import ActivityRow from '../cards/ActivityRow';
import EmptyState from '../ui/EmptyState';
import EntrySheet from '../sheets/EntrySheet';
import ScreenSkeleton from '../ui/Skeleton';
import { useSettings } from '../../../contexts/SettingsContext';
import { mealResponse } from '../../../lib/mealResponse';
import { getMealShortcuts, isStarred, toggleStar, subscribeToMealLibrary } from '../../../lib/mealLibrary';

const LOG_PATH = '/dashboard/meals/log';

function formatDay(dateValue) {
  const date = new Date(dateValue);
  const today = new Date();
  const day = new Date(date);

  today.setHours(0, 0, 0, 0);
  day.setHours(0, 0, 0, 0);

  const diffDays = Math.round((today - day) / 86400000);

  if (diffDays === 0) return 'Today';
  if (diffDays === 1) return 'Yesterday';

  return date.toLocaleDateString([], { weekday: 'long', month: 'short', day: 'numeric' });
}

function formatTime(dateValue) {
  return new Date(dateValue).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' });
}

/** "+3.1 mmol/L in 2 h, peaked at 55 min" (rise is mg/dL in, user's unit out). */
export function formatResponse(response, unit, mealTime, now = Date.now()) {
  if (!response) return null;
  const span = now - new Date(mealTime).getTime() >= 2 * 3600000 ? 'in 2 h' : 'so far';
  if (response.rise <= 0) return `No rise ${span}`;
  return `+${formatGlucose(response.rise, unit)} ${unit} ${span}, peaked at ${response.minutesToPeak} min`;
}

export default function Meals() {
  const navigate = useNavigate();
  const { meals, glucose, loading, error } = useDashboardData({ glucoseHours: 24 * 7 });
  const { settings } = useSettings();
  const unit = settings?.glucoseUnit ?? 'mg/dL';
  const [libraryVersion, setLibraryVersion] = useState(0);
  useEffect(() => subscribeToMealLibrary(() => setLibraryVersion((v) => v + 1)), []);
  const [selected, setSelected] = useState(null);

  const openLog = (prefill) => navigate(LOG_PATH, { state: { background: '/dashboard/meals', prefill } });
  // libraryVersion re-reads the starred list after a star toggle.
  const saved = useMemo(
    () => getMealShortcuts(meals, Infinity).filter((s) => s.starred),
    [meals, libraryVersion], // eslint-disable-line react-hooks/exhaustive-deps
  );

  const groups = useMemo(() => {
    const grouped = meals.reduce((acc, meal) => {
      const date = meal.logged_at ?? meal.created_at;
      const dayKey = new Date(date).toDateString();

      if (!acc.has(dayKey)) acc.set(dayKey, []);
      acc.get(dayKey).push(meal);
      return acc;
    }, new Map());

    return [...grouped.entries()];
  }, [meals]);

  if (loading) {
    return <ScreenSkeleton hero={false} rows={5} />;
  }

  if (meals.length === 0) {
    return (
      <EmptyState
        icon="restaurant"
        title="No meals logged"
        description="Track what you eat to see how it affects your glucose."
        action="Log a meal"
        onAction={() => openLog()}
      />
    );
  }

  return (
    <div className="flex flex-col gap-lg">
      <div className="flex flex-col gap-xs">
        <h1 className="font-body text-title-lg text-text-primary">Meals</h1>
      </div>

      {saved.length > 0 && (
        <section className="flex flex-col gap-sm" aria-labelledby="saved-meals-heading">
          <h2 id="saved-meals-heading" className="text-label-caps text-text-secondary">Favourites</h2>
          <div className="flex flex-wrap gap-xs">
            {saved.map((s) => (
              <button
                key={s.key}
                type="button"
                onClick={() => openLog({ food_name: s.food_name, carbs: s.carbs, meal_type: s.meal_type, photo_id: s.photo_id })}
                aria-label={`Log ${s.food_name} again, ${s.carbs} g carbs`}
                className="h-11 flex items-center gap-xs px-sm rounded-lg border border-border-subtle bg-surface-raised font-body text-body-base text-text-primary"
              >
                <span className="max-w-[10rem] truncate">{s.food_name}</span>
                <span className="text-text-muted tabular-nums">{s.carbs} g</span>
              </button>
            ))}
          </div>
        </section>
      )}

      {error && <p className="text-glucose-low text-body-base">Some meals could not load.</p>}

      {groups.map(([day, items]) => (
        <section key={day} className="flex flex-col gap-sm">
          <h2 className="text-label-caps text-text-secondary">{formatDay(day)}</h2>
          <div className="flex flex-col gap-2">
            {items.map((meal) => {
              const name = meal.food_name ?? meal.name;
              const when = meal.logged_at ?? meal.created_at;
              const starred = isStarred(name);
              const response = formatResponse(mealResponse(meal, glucose), unit, when);
              return (
                <div key={meal.id ?? meal.logged_at} className="flex flex-col gap-1">
                  <div className="flex items-center gap-2">
                    <div className="flex-1 min-w-0">
                      <ActivityRow
                        type="meal"
                        title={name ?? 'Meal'}
                        subtitle={meal.meal_type ? meal.meal_type[0].toUpperCase() + meal.meal_type.slice(1) : null}
                        value={meal.carbs ?? 0}
                        unit="g"
                        time={formatTime(when)}
                        tone={(meal.meal_type ?? 'meal').toLowerCase()}
                        source={meal.source}
                        photoId={meal.photo_id}
                        photoPath={meal.photo_path}
                        onClick={() => setSelected({ ...meal, kind: 'meal' })}
                      />
                    </div>
                    {name && (
                      <button
                        type="button"
                        aria-pressed={starred}
                        aria-label={`Favourite ${name}`}
                        onClick={() => toggleStar(meal)}
                        className="w-11 h-11 shrink-0 flex items-center justify-center rounded-lg text-text-secondary"
                      >
                        <span className={`material-symbols-outlined${starred ? ' icon-fill text-text-primary' : ''}`} aria-hidden="true">star</span>
                      </button>
                    )}
                  </div>
                  {response && <p className="px-3 font-body text-body-base text-text-secondary tabular-nums">{response}</p>}
                </div>
              );
            })}
          </div>
        </section>
      ))}
      <EntrySheet entry={selected} onOpenChange={(open) => !open && setSelected(null)} />
    </div>
  );
}
