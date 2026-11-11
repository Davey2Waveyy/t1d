import { useMemo } from 'react';
import { useNavigate } from 'react-router-dom';
import EmptyState from '../ui/EmptyState';
import ScreenSkeleton from '../ui/Skeleton';
import { usePatterns } from '../../../hooks/usePatterns';
import { toDisplayGlucose } from '../../../lib/glucoseUnits';

const TAGS = {
  meal: { label: 'Meal', tone: 'text-chart-carbs', dot: 'bg-chart-carbs' },
  insulin: { label: 'Insulin', tone: 'text-chart-insulin', dot: 'bg-chart-insulin' },
  glucose: { label: 'Glucose', tone: 'text-glucose-normal', dot: 'bg-glucose-normal' },
  symptom: { label: 'Symptom', tone: 'text-glucose-high', dot: 'bg-glucose-high' },
  activity: { label: 'Activity', tone: 'text-primary', dot: 'bg-primary' },
  life: { label: 'Note', tone: 'text-text-secondary', dot: 'bg-text-secondary' },
};

const title = (word = '') => word.charAt(0).toUpperCase() + word.slice(1).toLowerCase();

function dayLabel(timestamp) {
  const date = new Date(timestamp);
  const today = new Date();
  today.setHours(0, 0, 0, 0);
  const day = new Date(date);
  day.setHours(0, 0, 0, 0);
  const diff = Math.round((today - day) / 86400000);
  if (diff === 0) return 'Today';
  if (diff === 1) return 'Yesterday';
  return date.toLocaleDateString([], { weekday: 'long', month: 'short', day: 'numeric' });
}

/** Everything logged in the last seven days as one list, newest first. */
function buildTimeline({ glucose, meals, insulin, notes }, unit) {
  return [
    ...meals.map((meal) => ({
      id: `meal-${meal.id}`, at: meal.logged_at, tag: 'meal',
      text: [title(meal.meal_type), meal.food_name ?? meal.name].filter(Boolean).join(' · '),
      value: `${meal.carbs ?? 0}g`,
    })),
    ...insulin.map((dose) => ({
      id: `insulin-${dose.id}`, at: dose.logged_at, tag: 'insulin',
      text: [title(dose.insulin_type), dose.brand].filter(Boolean).join(' · '),
      value: `${dose.units}u`,
    })),
    // The seeded demo sensor stream stays on the chart; only readings someone entered belong here.
    ...glucose.filter((reading) => !String(reading.id ?? '').startsWith('mock-g-')).map((reading) => ({
      id: `glucose-${reading.id ?? reading.recorded_at}`, at: reading.recorded_at, tag: 'glucose',
      text: reading.notes || 'Reading',
      value: `${toDisplayGlucose(reading.value, unit)} ${unit}`,
    })),
    ...notes.map((note) => ({ id: `note-${note.id}`, at: note.logged_at, tag: note.kind, text: note.text, value: '' })),
  ]
    .filter((item) => item.at)
    .sort((a, b) => new Date(b.at) - new Date(a.at));
}

export default function Timeline() {
  const navigate = useNavigate();
  const { loading, error, data, unit } = usePatterns();

  const days = useMemo(() => {
    const grouped = new Map();
    for (const item of buildTimeline(data, unit)) {
      const key = new Date(item.at).toDateString();
      if (!grouped.has(key)) grouped.set(key, []);
      grouped.get(key).push(item);
    }
    return [...grouped.values()];
  }, [data, unit]);

  if (loading) return <ScreenSkeleton hero={false} rows={6} />;

  return (
    <div className="flex flex-col gap-lg">
      <div className="flex items-baseline justify-between">
        <h1 className="font-body text-title-lg text-text-primary">Timeline</h1>
        <span className="font-mono text-[11px] uppercase tracking-wider text-text-muted">Last 7 days</span>
      </div>

      {error && <p role="alert" className="text-glucose-low text-body-base">Some entries could not load.</p>}

      {days.length === 0 ? (
        <EmptyState
          icon="view_timeline"
          title="Nothing on the record yet"
          description="Tell Beta about a meal, a dose, or how you feel, and it lands here."
          action="Check in"
          onAction={() => navigate('/dashboard/checkin')}
        />
      ) : (
        days.map((items) => (
          <section key={items[0].id} className="flex flex-col gap-2">
            <h2 className="text-label-caps uppercase tracking-widest text-text-secondary">{dayLabel(items[0].at)}</h2>
            <ol className="overflow-hidden rounded-xl border border-border-subtle bg-surface-raised">
              {items.map((item) => {
                const tag = TAGS[item.tag] ?? TAGS.life;
                return (
                  <li key={item.id} className="flex items-baseline gap-3 border-b border-border-subtle px-3 py-2.5 font-mono text-[13px] last:border-b-0">
                    <time dateTime={item.at} className="w-[58px] flex-shrink-0 tabular-nums text-text-muted">
                      {new Date(item.at).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit', hour12: false })}
                    </time>
                    <span className="min-w-0 flex-1 text-text-primary">
                      {item.text}
                      {item.value && <span className={`ml-2 tabular-nums ${tag.tone}`}>{item.value}</span>}
                    </span>
                    <span className={`flex flex-shrink-0 items-center gap-1.5 text-[10px] uppercase tracking-wider ${tag.tone}`}>
                      {tag.label}
                      <span className={`h-1.5 w-1.5 rounded-full ${tag.dot}`} aria-hidden="true" />
                    </span>
                  </li>
                );
              })}
            </ol>
          </section>
        ))
      )}
    </div>
  );
}
