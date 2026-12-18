import { useCallback, useEffect, useRef, useState } from 'react';
import { Link } from 'react-router-dom';
import { useAuth } from '../../../contexts/AuthContext';
import { useSettings } from '../../../contexts/SettingsContext';
import { useAiSummary } from '../../../hooks/useAi';
import { aiInsights, buildInstructions, coachNameOf, djb2, loadInsights, localDate, saveInsights } from '../../../lib/ai';

const KIND = {
  good: { icon: 'check_circle', tone: 'text-glucose-normal', label: 'Going well:' },
  watch: { icon: 'visibility', tone: 'text-glucose-high', label: 'Worth watching:' },
  info: { icon: 'info', tone: 'text-text-secondary', label: 'Pattern:' },
};

/** "{name}'s take" on Home. Generates once a day (cached), on demand via Refresh. Hidden on error. */
export default function InsightsCard({ profile }) {
  const { user } = useAuth();
  const { settings } = useSettings();
  const { loading, summary } = useAiSummary(true);
  const userId = user?.id;
  const name = coachNameOf(profile);
  const [cache, setCache] = useState(() => loadInsights(userId));
  const [busy, setBusy] = useState(false);
  const [failed, setFailed] = useState(false);
  const autoTried = useRef(false);
  const today = localDate(settings.timezone);
  const thin = summary && summary.glucoseDays < 3;

  const generate = useCallback(async () => {
    if (!summary) return;
    setBusy(true);
    try {
      const insights = await aiInsights({ id: crypto.randomUUID(), instructions: buildInstructions(profile, summary.text, settings.glucoseUnit ?? 'mg/dL') });
      if (!insights) throw new Error('filtered');
      const next = { date: localDate(settings.timezone), hash: djb2(summary.text), insights, at: new Date().toISOString() };
      saveInsights(userId, next);
      setCache(next);
      setFailed(false);
    } catch {
      setFailed(true);
    } finally {
      setBusy(false);
    }
  }, [summary, profile, settings.glucoseUnit, settings.timezone, userId]);

  useEffect(() => {
    if (!summary || thin || autoTried.current || cache?.date === today) return;
    autoTried.current = true;
    generate();
  }, [summary, thin, cache?.date, today, generate]);

  if (loading || (busy && !thin)) return <div className="skeleton h-24 rounded-lg" aria-hidden="true" />;
  if (!summary) return null;
  const insights = !thin && cache?.insights;
  if (!thin && (!insights || (failed && cache?.date !== today))) return null;
  const stale = insights && cache.date === today && cache.hash !== djb2(summary.text);

  return (
    <section aria-labelledby="insights-heading" className="flex flex-col gap-sm rounded-lg border border-border-subtle bg-surface-raised p-md">
      <div className="flex items-center gap-sm">
        <h2 id="insights-heading" className="min-w-0 flex-1 truncate font-body text-[18px] font-semibold text-text-primary">{name}’s take</h2>
        {stale && <span className="font-body text-[13px] text-text-muted">New data since this morning</span>}
        {!thin && (
          <button type="button" onClick={generate} disabled={busy} aria-label="Refresh insights" className="-my-2 -mr-2 flex h-11 w-11 shrink-0 items-center justify-center rounded-full text-text-secondary disabled:opacity-40">
            <span className="material-symbols-outlined" aria-hidden="true">refresh</span>
          </button>
        )}
      </div>

      {thin ? (
        <p className="font-body text-body-base text-text-secondary">Log a few more days of glucose and {name} will start spotting patterns.</p>
      ) : (
        <>
          <p className="font-body text-body-base font-semibold text-text-primary">{insights.headline}</p>
          <ul className="flex flex-col gap-sm">
            {insights.points.map((p, i) => {
              const k = KIND[p.kind] ?? KIND.info;
              return (
                <li key={i} className="flex items-start gap-sm font-body text-body-base text-text-secondary">
                  <span className={`material-symbols-outlined mt-0.5 text-[20px] ${k.tone}`} aria-hidden="true">{k.icon}</span>
                  <span className="min-w-0 flex-1"><span className="sr-only">{k.label} </span>{p.text}</span>
                </li>
              );
            })}
          </ul>
        </>
      )}

      <Link to="/dashboard/coach" className="-mb-2 inline-flex min-h-11 w-fit items-center gap-1 font-body text-body-base font-medium text-text-primary">
        Ask {name}
        <span className="material-symbols-outlined text-[18px]" aria-hidden="true">arrow_forward</span>
      </Link>
    </section>
  );
}
