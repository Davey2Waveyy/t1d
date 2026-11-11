import { useMemo, useState } from 'react';
import { useDashboardData } from './useDashboardData';
import { useSettings } from '../contexts/SettingsContext';
import { getThresholds } from '../lib/glucoseUnits';
import { buildVisitSummary, findPatterns, summarizeWeek } from '../lib/patterns';

const WEEK_HOURS = 24 * 7;

/** The last seven days, read once: raw entries, patterns, and the visit summary. */
export function usePatterns() {
  const { settings } = useSettings();
  const { loading, error, glucose, meals, insulin, notes } = useDashboardData({ glucoseHours: WEEK_HOURS });
  const { glucoseUnit: unit = 'mg/dL', lowThreshold, highThreshold } = settings;
  const [cutoff] = useState(() => Date.now() - WEEK_HOURS * 3600000);

  return useMemo(() => {
    const recent = (records) => records.filter((record) => new Date(record.logged_at).getTime() >= cutoff);
    const data = { glucose, meals: recent(meals), insulin: recent(insulin), notes: recent(notes) };
    const options = { ...getThresholds({ glucoseUnit: unit, lowThreshold, highThreshold }), unit };
    const patterns = findPatterns(data, options);
    const week = summarizeWeek(data, options);
    return { loading, error, unit, data, patterns, week, summary: buildVisitSummary(week, patterns, options) };
  }, [loading, error, glucose, meals, insulin, notes, unit, lowThreshold, highThreshold, cutoff]);
}
