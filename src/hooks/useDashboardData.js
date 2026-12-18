import { useState, useCallback, useEffect } from 'react';
import { getGlucoseReadings, getMeals, getInsulinDoses, calculateStats, subscribeToDemoDataChanges } from '../lib/dataService';
import { useSettings } from '../contexts/SettingsContext';
import { getThresholds, toDisplayGlucose } from '../lib/glucoseUnits';
import { DEFAULT_SETTINGS } from '../lib/publishConfig';

/** mg/dL in, display string out: mmol/L always one decimal (11.0), mg/dL whole numbers. */
export function formatGlucose(mgdl, unit = 'mg/dL') {
  const value = toDisplayGlucose(mgdl, unit);
  if (typeof value !== 'number') return '-';
  return unit === 'mmol/L' ? value.toFixed(1) : String(value);
}

const mealTypeLabel = (t) => (t ? t[0].toUpperCase() + t.slice(1) : 'Meal');

function buildRecentActivity(meals, insulin, glucose, settings) {
  const mealItems = (meals ?? []).slice(0, 4).map((meal) => ({
    key: `meal-${meal.id ?? meal.logged_at}`,
    type: 'meal',
    // The food is what you recognise; the meal type is context.
    title: meal.food_name ?? meal.name ?? 'Meal',
    subtitle: mealTypeLabel(meal.meal_type),
    value: meal.carbs ?? 0,
    unit: 'g',
    occurredAt: meal.logged_at,
    source: meal.source,
    photoId: meal.photo_id ?? null,
    photoPath: meal.photo_path ?? null,
    entry: { ...meal, kind: 'meal' },
  }));

  const insulinItems = (insulin ?? []).slice(0, 4).map((dose) => ({
    key: `insulin-${dose.id ?? dose.logged_at}`,
    type: 'insulin',
    title: dose.insulin_type ?? 'Insulin',
    subtitle: dose.brand ?? 'Dose',
    value: dose.units ?? 0,
    unit: 'u',
    occurredAt: dose.logged_at,
    source: dose.source,
    entry: { ...dose, kind: 'insulin' },
  }));

  // A CGM writes every 5 min: show only its latest reading, so it can't push meals and doses out of the feed.
  const all = glucose ?? []; // oldest first
  const cgm = all.filter((r) => r.source === 'dexcom');
  const manual = all.filter((r) => r.source !== 'dexcom');
  const glucoseItems = [...cgm.slice(-1), ...manual.slice(-4)].map((reading) => ({
    key: `glucose-${reading.id ?? reading.recorded_at}`,
    type: 'glucose',
    title: 'Glucose',
    subtitle: reading.source === 'dexcom' ? 'Dexcom' : 'Manual reading',
    value: formatGlucose(reading.value, settings.glucoseUnit),
    unit: ` ${settings.glucoseUnit}`,
    occurredAt: reading.recorded_at,
    source: reading.source,
    entry: { ...reading, kind: 'glucose' },
  }));

  return [...mealItems, ...insulinItems, ...glucoseItems]
    .filter((item) => item.occurredAt)
    .sort((a, b) => new Date(b.occurredAt) - new Date(a.occurredAt))
    .slice(0, 6);
}

export function useDashboardData({ glucoseHours = 24 } = {}) {
  const { settings = DEFAULT_SETTINGS } = useSettings();
  const { glucoseUnit, lowThreshold, highThreshold } = settings;
  const [state, setState] = useState({
    loading: true,
    error: null,
    stats: null,
    recentActivity: [],
    glucose: [],
    meals: [],
    insulin: [],
  });
  const [refreshKey, setRefreshKey] = useState(0);
  const refresh = useCallback(() => setRefreshKey((key) => key + 1), []);

  useEffect(() => {
    let cancelled = false;
    // Skeleton only before the first load; a Dexcom sync or new entry refreshes in place instead of blanking Home.
    setState((current) => (current.loaded ? current : { ...current, loading: true }));

    // Only the primitives actually read below are in the dependency array;
    // deriving this here (rather than reading the outer `settings` object)
    // keeps the effect from re-running on every unrelated settings change.
    const effectSettings = { glucoseUnit, lowThreshold, highThreshold };

    Promise.all([getGlucoseReadings(glucoseHours), getMeals(50), getInsulinDoses(50)])
      .then(([glucoseResult, mealsResult, insulinResult]) => {
        if (cancelled) return;

        const glucose = glucoseResult.data ?? [];
        const meals = mealsResult.data ?? [];
        const insulin = insulinResult.data ?? [];

        setState({
          loading: false,
          loaded: true,
          error: glucoseResult.error ?? mealsResult.error ?? insulinResult.error ?? null,
          stats: calculateStats(glucose, meals, insulin, getThresholds(effectSettings)),
          recentActivity: buildRecentActivity(meals, insulin, glucose, effectSettings),
          glucose,
          meals,
          insulin,
        });
      })
      .catch((error) => {
        if (!cancelled) {
          setState((current) => ({ ...current, loading: false, error }));
        }
      });

    return () => {
      cancelled = true;
    };
  }, [refreshKey, glucoseHours, glucoseUnit, lowThreshold, highThreshold]);

  // Manual log sheets and WebMCP tools both write through the same demo
  // data store; refresh immediately whenever either one succeeds.
  useEffect(() => {
    return subscribeToDemoDataChanges(() => refresh());
  }, [refresh]);

  return { ...state, refresh };
}
