import { describe, it, expect, beforeEach, vi } from 'vitest';
import { isStarred, toggleStar, setMealLibraryUser, subscribeToMealLibrary } from '../lib/mealLibrary';
import { formatGlucose } from '../hooks/useDashboardData';

describe('meal favourites per account', () => {
  beforeEach(() => {
    localStorage.clear();
    setMealLibraryUser(null);
  });

  it('keeps guest and account favourites apart and notifies on switch', () => {
    toggleStar({ food_name: 'Toast', carbs: 20 });
    const listener = vi.fn();
    const off = subscribeToMealLibrary(listener);
    setMealLibraryUser('user-1');
    expect(listener).toHaveBeenCalledTimes(1);
    expect(isStarred('Toast')).toBe(false);
    toggleStar({ food_name: 'Rice', carbs: 50 });
    expect(JSON.parse(localStorage.getItem('betatrace_saved_meals:user-1'))[0].food_name).toBe('Rice');
    setMealLibraryUser(null);
    expect(isStarred('Toast')).toBe(true);
    expect(isStarred('Rice')).toBe(false);
    off();
  });

  it('treats the offline guest id as guest', () => {
    toggleStar({ food_name: 'Toast', carbs: 20 });
    setMealLibraryUser('guest-uid');
    expect(isStarred('Toast')).toBe(true);
  });
});

describe('formatGlucose', () => {
  it('mmol/L always one decimal, mg/dL whole', () => {
    expect(formatGlucose(198, 'mmol/L')).toBe('11.0');
    expect(formatGlucose(100, 'mmol/L')).toBe('5.6');
    expect(formatGlucose(110.4, 'mg/dL')).toBe('110');
    expect(formatGlucose(undefined, 'mmol/L')).toBe('-');
  });
});
