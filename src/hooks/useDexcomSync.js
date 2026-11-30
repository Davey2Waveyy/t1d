import { useEffect } from 'react';
import { isDexcomConnected, syncDexcom } from '../lib/dexcomShare';

const EVERY_MS = 5 * 60 * 1000; // Dexcom produces a reading every 5 minutes

/**
 * Keeps Dexcom readings fresh while the app is open: on mount, every 5 minutes while the tab is
 * visible, and as soon as it becomes visible again. Does nothing when Dexcom isn't connected.
 */
export function useDexcomSync() {
  useEffect(() => {
    let running = false;
    const tick = async () => {
      if (running || !isDexcomConnected() || document.visibilityState !== 'visible') return;
      running = true;
      try {
        await syncDexcom();
      } finally {
        running = false;
      }
    };
    tick();
    const id = setInterval(tick, EVERY_MS);
    const onVisible = () => document.visibilityState === 'visible' && tick();
    document.addEventListener('visibilitychange', onVisible);
    return () => {
      clearInterval(id);
      document.removeEventListener('visibilitychange', onVisible);
    };
  }, []);
}
