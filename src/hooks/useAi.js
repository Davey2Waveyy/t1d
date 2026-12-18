import { useCallback, useEffect, useState } from 'react';
import { aiNative, aiStatus, loadProfile, saveProfile } from '../lib/ai';
import { buildDataSummary } from '../lib/aiSummary';
import { getGlucoseReadings, getInsulinDoses, getMeals, subscribeToDemoDataChanges } from '../lib/dataService';
import { useSettings } from '../contexts/SettingsContext';

/** status is null while the first check runs. Re-checks when the app comes back (e.g. from iOS Settings). */
export function useAiStatus() {
  const native = aiNative();
  const [status, setStatus] = useState(native ? null : 'web');
  const [profile, setProfileState] = useState(loadProfile);

  const recheck = useCallback(() => {
    if (!native) return Promise.resolve();
    return aiStatus().then((r) => setStatus(r.status));
  }, [native]);

  useEffect(() => {
    if (!native) return undefined;
    recheck();
    const onVisible = () => { if (document.visibilityState === 'visible') recheck(); };
    document.addEventListener('visibilitychange', onVisible);
    return () => document.removeEventListener('visibilitychange', onVisible);
  }, [native, recheck]);

  const setProfile = useCallback((p) => setProfileState(saveProfile(p)), []);
  const ready = native && profile.enabled && status === 'available';
  return { native, status, ready, profile, setProfile, recheck };
}

/** 14-day DATA summary for the coach. Does nothing until enabled. */
export function useAiSummary(enabled) {
  const { settings } = useSettings();
  const [state, setState] = useState({ loading: true, summary: null });
  const [tick, setTick] = useState(0);

  useEffect(() => {
    if (!enabled) return undefined;
    // ponytail: demo-data changes already relay Dexcom changes, so one subscription covers both.
    return subscribeToDemoDataChanges(() => setTick((t) => t + 1));
  }, [enabled]);

  useEffect(() => {
    if (!enabled) return undefined;
    let cancelled = false;
    Promise.all([getGlucoseReadings(336), getMeals(500), getInsulinDoses(500)])
      .then(([g, m, i]) => {
        if (cancelled) return;
        const summary = buildDataSummary({ glucose: g.data ?? [], meals: m.data ?? [], insulin: i.data ?? [], settings });
        setState({ loading: false, summary });
      })
      .catch(() => { if (!cancelled) setState({ loading: false, summary: null }); });
    return () => { cancelled = true; };
  }, [enabled, tick, settings]);

  return state;
}
