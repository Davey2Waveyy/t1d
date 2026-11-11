import { useState } from 'react';
import { useNavigate } from 'react-router-dom';
import StatCard from '../cards/StatCard';
import EmptyState from '../ui/EmptyState';
import ScreenSkeleton from '../ui/Skeleton';
import { usePatterns } from '../../../hooks/usePatterns';
import { toDisplayGlucose } from '../../../lib/glucoseUnits';

// Tone is always carried by an icon and a label as well as colour.
const TONES = {
  watch: { label: 'Worth a look', icon: 'visibility', className: 'text-glucose-high bg-glucose-high/10 border-glucose-high/30' },
  steady: { label: 'Going well', icon: 'check_circle', className: 'text-glucose-normal bg-glucose-normal/10 border-glucose-normal/30' },
};

export function PatternCard({ pattern }) {
  const tone = TONES[pattern.tone] ?? TONES.steady;
  return (
    <article className="flex flex-col gap-2 rounded-xl border border-border-subtle bg-surface-raised p-4 shadow-raise">
      <span className={`inline-flex items-center gap-1 self-start rounded-full border px-2 py-1 font-mono text-[10px] uppercase tracking-wider ${tone.className}`}>
        <span className="material-symbols-outlined text-[13px]" aria-hidden="true">{tone.icon}</span>
        {tone.label}
      </span>
      <h3 className="font-body text-[17px] font-semibold leading-snug text-text-primary">{pattern.title}</h3>
      <p className="font-body text-[14px] leading-relaxed text-text-secondary">{pattern.detail}</p>
    </article>
  );
}

export default function Patterns() {
  const navigate = useNavigate();
  const { loading, error, unit, patterns, week, summary } = usePatterns();
  const [copied, setCopied] = useState(null);

  if (loading) return <ScreenSkeleton hero={false} rows={4} />;

  const copy = async () => {
    try {
      await navigator.clipboard.writeText(summary.text);
      setCopied('Copied. Paste it into a note or message.');
    } catch {
      setCopied('Copying is blocked in this browser. Select the text above instead.');
    }
  };

  return (
    <div className="flex flex-col gap-lg">
      <div className="flex items-baseline justify-between">
        <h1 className="font-body text-title-lg text-text-primary">Patterns</h1>
        <span className="font-mono text-[11px] uppercase tracking-wider text-text-muted">Last 7 days</span>
      </div>

      {error && <p role="alert" className="text-glucose-low text-body-base">Some entries could not load.</p>}

      {!week.readings ? (
        <EmptyState
          icon="insights"
          title="No patterns yet"
          description="Patterns appear once there are a few days of readings and meals to compare."
          action="Check in"
          onAction={() => navigate('/dashboard/checkin')}
        />
      ) : (
        <>
          <div className="grid grid-cols-2 gap-sm">
            <StatCard label="In range" value={week.inRange} unit="%" />
            <StatCard label="Average" value={toDisplayGlucose(week.average, unit)} unit={unit} decimals={unit === 'mmol/L' ? 1 : 0} />
          </div>

          <section className="flex flex-col gap-sm" aria-labelledby="noticed-heading">
            <h2 id="noticed-heading" className="font-body text-[18px] font-semibold text-text-primary">What Beta noticed</h2>
            {patterns.length === 0 ? (
              <p className="rounded-xl border border-border-subtle bg-surface-raised p-4 font-body text-[14px] leading-relaxed text-text-secondary">
                Nothing repeats often enough to call a pattern yet. Logging meals alongside readings gives Beta more to compare.
              </p>
            ) : (
              patterns.map((pattern) => <PatternCard key={pattern.id} pattern={pattern} />)
            )}
          </section>

          <section className="flex flex-col gap-sm" aria-labelledby="visit-heading">
            <h2 id="visit-heading" className="font-body text-[18px] font-semibold text-text-primary">For your next appointment</h2>
            <div className="flex flex-col gap-md rounded-xl border border-border-default bg-surface-raised p-4">
              <div className="flex flex-col gap-1.5">
                <h3 className="text-label-caps uppercase tracking-widest text-text-secondary">The week in numbers</h3>
                {summary.numbers.map((line) => (
                  <p key={line} className="font-mono text-[13px] leading-relaxed text-text-primary">{line}</p>
                ))}
              </div>

              {summary.questions.length > 0 && (
                <div className="flex flex-col gap-1.5">
                  <h3 className="text-label-caps uppercase tracking-widest text-text-secondary">Questions to ask</h3>
                  <ol className="flex flex-col gap-2">
                    {summary.questions.map((question, index) => (
                      <li key={question} className="flex gap-2 font-body text-[14px] leading-snug text-text-primary">
                        <span className="font-mono text-[12px] tabular-nums text-primary">{index + 1}.</span>
                        {question}
                      </li>
                    ))}
                  </ol>
                </div>
              )}

              <button
                type="button"
                onClick={copy}
                className="flex h-12 items-center justify-center gap-2 rounded-lg bg-primary font-body font-semibold text-on-primary transition-transform active:scale-[0.98]"
              >
                <span className="material-symbols-outlined text-[18px]" aria-hidden="true">content_copy</span>
                Copy summary
              </button>
              <p role="status" className="min-h-[18px] font-mono text-[11px] text-text-secondary">{copied}</p>
            </div>
            <p className="font-body text-[12px] leading-relaxed text-text-muted">
              Observations from what you logged. Not medical advice, and never a dose or treatment suggestion.
            </p>
          </section>
        </>
      )}
    </div>
  );
}
