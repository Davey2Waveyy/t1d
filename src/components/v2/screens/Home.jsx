import { Link, useNavigate } from 'react-router-dom';
import GlucoseHero from '../cards/GlucoseHero';
import StatCard from '../cards/StatCard';
import ActivityRow from '../cards/ActivityRow';
import GlucoseChart from '../charts/GlucoseChart';
import EmptyState from '../ui/EmptyState';
import ScreenSkeleton from '../ui/Skeleton';
import { useDashboardData } from '../../../hooks/useDashboardData';
import { usePatterns } from '../../../hooks/usePatterns';
import { useAuth } from '../../../contexts/AuthContext';
import { useSettings } from '../../../contexts/SettingsContext';
import { getThresholds, toDisplayGlucose, toMgDl } from '../../../lib/glucoseUnits';

function relTime(iso) {
  if (!iso) return null;

  const diff = (Date.now() - new Date(iso).getTime()) / 60000;
  if (diff < 1) return 'just now';
  if (diff < 60) return `${Math.floor(diff)}m ago`;
  if (diff < 1440) return `${Math.floor(diff / 60)}h ago`;
  return `${Math.floor(diff / 1440)}d ago`;
}

function formatClock(iso) {
  if (!iso) return '';
  return new Date(iso).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' });
}

export default function Home() {
  const { user } = useAuth();
  const { settings } = useSettings();
  const navigate = useNavigate();
  const { loading, error, stats, glucose, meals, insulin, recentActivity } = useDashboardData();
  const { patterns } = usePatterns();

  if (loading) return <ScreenSkeleton />;

  const lastReading = glucose[glucose.length - 1];
  const thresholds = getThresholds(settings);
  const target = toDisplayGlucose(
    toMgDl(settings.targetGlucose, settings.glucoseUnit) ?? 110,
    settings.glucoseUnit,
  );
  const isEmpty = !lastReading && meals.length === 0 && insulin.length === 0;

  return (
    <div className="flex flex-col gap-lg">
      <div className="flex flex-col gap-xs">
        <h1 className="font-body text-title-lg text-text-primary">Good {greeting()}, {user?.email?.split('@')[0] ?? 'friend'}</h1>
      </div>

      <Link
        to="/dashboard/checkin"
        className="flex min-h-[56px] items-center gap-3 rounded-2xl border border-border-default bg-surface-input px-4 py-3 transition-colors duration-200 hover:border-border-strong active:scale-[0.99]"
      >
        <span className="material-symbols-outlined text-primary icon-fill" aria-hidden="true">chat_bubble</span>
        <span className="flex-1 font-body text-[15px] text-text-muted">Tell Beta what happened</span>
        <span className="material-symbols-outlined text-text-muted" aria-hidden="true">arrow_forward</span>
      </Link>

      {error && <p className="text-glucose-low text-body-base">Some dashboard data could not load.</p>}

      {isEmpty ? (
        <EmptyState
          icon="data_object"
          title="No data yet"
          description="Tell Beta about a reading, a meal, or a dose and today fills in."
          action="Check in"
          onAction={() => navigate('/dashboard/checkin')}
        />
      ) : (
        <>
          <GlucoseHero
            value={toDisplayGlucose(stats?.currentGlucose, settings.glucoseUnit)}
            trend={stats?.glucoseTrend}
            updatedAt={relTime(lastReading?.recorded_at)}
            unit={settings.glucoseUnit}
            target={target}
            thresholds={{
              low: toDisplayGlucose(thresholds.low, settings.glucoseUnit),
              high: toDisplayGlucose(thresholds.high, settings.glucoseUnit),
            }}
          />

          {patterns[0] && (
            <Link
              to="/dashboard/patterns"
              className="flex items-center gap-3 rounded-xl border border-border-subtle bg-surface-raised p-4 shadow-raise transition-colors duration-200 hover:border-border-default active:scale-[0.99]"
            >
              <span className="flex min-w-0 flex-1 flex-col gap-1">
                <span className="text-label-caps uppercase tracking-widest text-primary">Beta noticed</span>
                <span className="font-body text-[15px] font-semibold leading-snug text-text-primary">{patterns[0].title}</span>
                {patterns.length > 1 && (
                  <span className="font-mono text-[11px] text-text-secondary">+{patterns.length - 1} more this week</span>
                )}
              </span>
              <span className="material-symbols-outlined text-text-muted" aria-hidden="true">chevron_right</span>
            </Link>
          )}

          <div className="grid grid-cols-2 gap-sm">
            <StatCard label="Today's Carbs" value={stats?.carbsToday} unit="g" unitTone="chart-carbs" />
            <StatCard label="Last Insulin" value={insulin[0]?.units} unit="u" unitTone="chart-insulin" />
            <StatCard label="Time in Range" value={stats?.timeInRange} unit="%" />
            <StatCard label="A1C Est." value={stats?.estimatedA1C} unit="%" />
          </div>

          <div className="flex flex-col gap-sm">
            <div className="flex justify-between items-end">
              <h2 className="font-body text-[18px] font-semibold text-text-primary">24h Trend</h2>
              <button onClick={() => navigate('/dashboard/glucose')} className="font-mono text-data-mono text-primary flex items-center gap-1">
                Details <span className="material-symbols-outlined text-[16px]">chevron_right</span>
              </button>
            </div>
            <GlucoseChart readings={glucose} unit={settings.glucoseUnit} thresholds={thresholds} />
          </div>

          {recentActivity.length > 0 && (
            <div className="flex flex-col gap-sm">
              <div className="flex justify-between items-end">
                <h2 className="font-body text-[18px] font-semibold text-text-primary">Recent Activity</h2>
                <Link to="/dashboard/timeline" className="font-mono text-data-mono text-primary flex items-center gap-1">
                  Timeline <span className="material-symbols-outlined text-[16px]" aria-hidden="true">chevron_right</span>
                </Link>
              </div>
              <div className="flex flex-col gap-2">
                {recentActivity.map((activity) => (
                  <ActivityRow
                    {...activity}
                    key={activity.key}
                    time={formatClock(activity.occurredAt)}
                  />
                ))}
              </div>
            </div>
          )}
        </>
      )}
    </div>
  );
}

function greeting() {
  const hour = new Date().getHours();
  if (hour < 12) return 'morning';
  if (hour < 18) return 'afternoon';
  return 'evening';
}
