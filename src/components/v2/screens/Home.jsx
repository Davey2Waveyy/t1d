import { useEffect, useState } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import GlucoseHero from '../cards/GlucoseHero';
import QuickLog from '../cards/QuickLog';
import InsightsCard from '../cards/InsightsCard';
import ActivityRow from '../cards/ActivityRow';
import EmptyState from '../ui/EmptyState';
import EntrySheet from '../sheets/EntrySheet';
import { getDexcomConnection, subscribeToDexcomChanges, explainDexcomError } from '../../../lib/dexcomShare';
import { useDashboardData } from '../../../hooks/useDashboardData';
import { useAiStatus } from '../../../hooks/useAi';
import { useSettings } from '../../../contexts/SettingsContext';
import { getThresholds, toDisplayGlucose } from '../../../lib/glucoseUnits';

function formatClock(iso) {
  if (!iso) return '';
  return new Date(iso).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' });
}

// Shaped like the loaded screen: top card with chart, log buttons, today strip, rows.
function HomeSkeleton() {
  return (
    <div className="flex flex-col gap-lg" aria-hidden="true">
      <div className="skeleton h-[300px] w-full rounded-lg" />
      <div className="grid grid-cols-3 gap-sm">
        <div className="skeleton h-11 rounded-lg" />
        <div className="skeleton h-11 rounded-lg" />
        <div className="skeleton h-11 rounded-lg" />
      </div>
      <div className="skeleton h-16 rounded-lg" />
      <div className="flex flex-col gap-2">
        <div className="skeleton h-16 rounded-lg" />
        <div className="skeleton h-16 rounded-lg" />
      </div>
    </div>
  );
}

// Carbs and insulin since local midnight. (calculateStats zeroes these when there are no glucose readings.)
function sinceMidnight(items, field, key) {
  const midnight = new Date();
  midnight.setHours(0, 0, 0, 0);
  const total = items
    .filter((i) => new Date(i[key]).getTime() >= midnight.getTime())
    .reduce((sum, i) => sum + (Number(i[field]) || 0), 0);
  return Math.round(total * 10) / 10;
}

function TodayFigure({ label, value, unit }) {
  return (
    <div className="flex flex-col gap-xs px-3 py-2">
      <dt className="font-body text-[13px] text-text-secondary">{label}</dt>
      <dd className="font-body text-[20px] font-semibold text-text-primary tabular-nums">
        {value ?? '—'}{value != null && <span className="ml-0.5 text-[13px] font-normal text-text-muted">{unit}</span>}
      </dd>
    </div>
  );
}

// One compact line when a connected Dexcom's last sync failed; nothing when it's fine.
function DexcomProblem() {
  const [conn, setConn] = useState(getDexcomConnection);
  useEffect(() => subscribeToDexcomChanges(() => setConn(getDexcomConnection())), []);
  const message = explainDexcomError(conn?.lastError);
  if (!message) return null;
  return (
    <p role="status" className="-mt-sm flex items-start gap-2 font-body text-body-base text-text-secondary">
      <span className="material-symbols-outlined text-[18px] text-glucose-high" aria-hidden="true">sync_problem</span>
      <span className="min-w-0 flex-1">{message}</span>
      <Link
        to="/dashboard/more/settings"
        className="shrink-0 font-medium text-text-primary underline underline-offset-2 rounded focus-visible:outline focus-visible:outline-2 focus-visible:outline-primary"
      >
        Fix
      </Link>
    </p>
  );
}

export default function Home() {
  const { settings } = useSettings();
  const navigate = useNavigate();
  const { loading, error, stats, glucose, meals, insulin, recentActivity } = useDashboardData();
  const [selected, setSelected] = useState(null);
  const { ready: aiReady, profile } = useAiStatus();

  if (loading) return <HomeSkeleton />;

  const lastReading = glucose[glucose.length - 1];
  const thresholds = getThresholds(settings);
  const isEmpty = !lastReading && meals.length === 0 && insulin.length === 0;

  return (
    <div className="flex flex-col gap-lg">
      <h1 className="sr-only">Today</h1>

      {error && <p className="text-glucose-low text-body-base">Some dashboard data could not load.</p>}

      {isEmpty ? (
        <EmptyState
          icon="data_object"
          title="No data yet"
          description="Log your first reading to see your dashboard come to life."
          action="Log a reading"
          onAction={() => navigate('/dashboard/glucose/log', { state: { background: '/dashboard' } })}
        />
      ) : (
        <>
          <GlucoseHero
            value={lastReading ? toDisplayGlucose(stats?.currentGlucose, settings.glucoseUnit) : null}
            trend={stats?.glucoseTrend}
            recordedAt={lastReading?.recorded_at}
            unit={settings.glucoseUnit}
            thresholds={{
              low: toDisplayGlucose(thresholds.low, settings.glucoseUnit),
              high: toDisplayGlucose(thresholds.high, settings.glucoseUnit),
            }}
            readings={glucose}
            meals={meals}
            chartThresholds={thresholds}
          />
          <DexcomProblem />

          <QuickLog meals={meals} />

          {aiReady && <InsightsCard profile={profile} />}

          <section aria-labelledby="today-heading" className="flex flex-col gap-sm">
            <h2 id="today-heading" className="font-body text-[18px] font-semibold text-text-primary">Today</h2>
            <dl className="grid grid-cols-3 divide-x divide-border-subtle bg-surface-raised border border-border-subtle rounded-lg">
              <TodayFigure label="In range 24 h" value={glucose.length ? stats?.timeInRange : null} unit="%" />
              <TodayFigure label="Carbs" value={sinceMidnight(meals, 'carbs', 'logged_at')} unit="g" />
              <TodayFigure label="Insulin" value={sinceMidnight(insulin, 'units', 'logged_at')} unit="u" />
            </dl>

            {recentActivity.length > 0 && (
              <div className="flex flex-col gap-2">
                {recentActivity.map((activity) => (
                  <ActivityRow
                    {...activity}
                    key={activity.key}
                    time={formatClock(activity.occurredAt)}
                    onClick={() => setSelected(activity.entry)}
                  />
                ))}
              </div>
            )}
          </section>
        </>
      )}
      <EntrySheet entry={selected} onOpenChange={(open) => !open && setSelected(null)} />
    </div>
  );
}
