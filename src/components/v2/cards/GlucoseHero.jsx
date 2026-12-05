import { useEffect, useReducer } from 'react';
import { Link } from 'react-router-dom';
import AnimatedNumber from '../ui/AnimatedNumber';
import GlucoseChart from '../charts/GlucoseChart';

const TREND = {
  rising_fast: { icon: 'north', label: 'Rising fast' },
  rising: { icon: 'north_east', label: 'Rising' },
  stable: { icon: 'east', label: 'Steady' },
  falling: { icon: 'south_east', label: 'Falling' },
  falling_fast: { icon: 'south', label: 'Falling fast' },
};

export function glucoseStatus(value, thresholds) {
  if (value == null || value === '') return { label: 'No reading', tone: 'text-secondary', icon: 'remove' };
  if (value < thresholds.low) return { label: 'Low', tone: 'glucose-low', icon: 'arrow_cool_down' };
  if (value > thresholds.high) return { label: 'High', tone: 'glucose-high', icon: 'arrow_warm_up' };
  return { label: 'In range', tone: 'glucose-normal', icon: 'check_circle' };
}

export function readingAge(iso, now = Date.now()) {
  if (!iso) return null;
  const minutes = Math.floor((now - new Date(iso).getTime()) / 60000);
  if (minutes < 1) return 'just now';
  if (minutes < 60) return `${minutes} min ago`;
  if (minutes < 1440) return `${Math.floor(minutes / 60)} h ago`;
  return `${Math.floor(minutes / 1440)} d ago`;
}

/** Plain warning once the latest reading is over 15 min old, so an old number is not read as current. */
export function staleNotice(iso, now = Date.now()) {
  if (!iso) return null;
  const minutes = Math.floor((now - new Date(iso).getTime()) / 60000);
  if (minutes <= 15) return null;
  return `Last reading ${readingAge(iso, now)}`;
}

// Current value + 24h chart in one card, so the trend is on screen the moment the app opens.
// `value` and `thresholds` are in display units; `chartThresholds` are mg/dL for GlucoseChart.
export default function GlucoseHero({ value, trend, recordedAt, unit = 'mg/dL', thresholds = { low: 70, high: 180 }, readings = [], meals = [], chartThresholds }) {
  // Re-render each minute and on return to the app, so the age and stale warning stay current.
  const [, tick] = useReducer((n) => n + 1, 0);
  useEffect(() => {
    const id = setInterval(tick, 60000);
    const onVisible = () => { if (document.visibilityState === 'visible') tick(); };
    document.addEventListener('visibilitychange', onVisible);
    return () => {
      clearInterval(id);
      document.removeEventListener('visibilitychange', onVisible);
    };
  }, []);

  const status = glucoseStatus(value, thresholds);
  const trendInfo = TREND[trend] ?? TREND.stable;
  const age = readingAge(recordedAt);
  const stale = staleNotice(recordedAt);

  return (
    <section aria-label="Current glucose" className="bg-surface-raised border border-border-subtle rounded-lg p-4 flex flex-col gap-sm">
      <div className="flex items-start justify-between gap-sm">
        <div className="flex flex-col gap-xs min-w-0">
          <div className="flex items-baseline gap-2">
            <span className="font-body text-headline-hero text-text-primary tabular-nums">
              <AnimatedNumber value={value} decimals={unit === 'mmol/L' ? 1 : 0} />
            </span>
            <span className="font-body text-body-base text-text-secondary">{unit}</span>
            <span className={`material-symbols-outlined text-[24px] text-${status.tone}`} aria-hidden="true">{trendInfo.icon}</span>
          </div>
          <p className="font-body text-body-base text-text-secondary flex flex-wrap items-center gap-x-2">
            <span className={`inline-flex items-center gap-1 font-medium text-${status.tone}`}>
              <span className="material-symbols-outlined text-[16px]" aria-hidden="true">{status.icon}</span>
              {status.label}
            </span>
            <span>{trendInfo.label}</span>
            {stale ? (
              <span className="inline-flex items-center gap-1 font-medium text-text-primary tabular-nums">
                <span className="material-symbols-outlined text-[16px]" aria-hidden="true">schedule</span>
                {stale}
              </span>
            ) : (
              age && <span className="text-text-muted tabular-nums">{age}</span>
            )}
          </p>
        </div>
        <Link
          to="/dashboard/glucose"
          className="shrink-0 font-body text-body-base text-text-secondary hover:text-text-primary rounded-lg px-2 h-11 inline-flex items-center gap-0.5 focus-visible:outline focus-visible:outline-2 focus-visible:outline-primary"
        >
          Details
          <span className="material-symbols-outlined text-[18px]" aria-hidden="true">chevron_right</span>
        </Link>
      </div>

      {readings.length > 0 && (
        <GlucoseChart readings={readings} meals={meals} unit={unit} thresholds={chartThresholds} height={190} framed={false} />
      )}
    </section>
  );
}
