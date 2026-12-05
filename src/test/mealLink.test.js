import { describe, it, expect } from 'vitest';
import { readMealLink, repeatPrefill } from '../components/v2/sheets/MealLogSheet';

describe('meal deep links', () => {
  it('reads ?photo=1 and ?repeat=last', () => {
    expect(readMealLink(new URLSearchParams('photo=1'))).toEqual({ photoFirst: true, repeatLast: false });
    expect(readMealLink(new URLSearchParams('repeat=last'))).toEqual({ photoFirst: false, repeatLast: true });
    expect(readMealLink(new URLSearchParams(''))).toEqual({ photoFirst: false, repeatLast: false });
  });

  it('repeats food, carbs and photo but not the old time or notes', () => {
    const p = repeatPrefill({ name: 'Toast', carbs: 30, photo_id: 'photo-1', logged_at: '2026-01-01T08:00:00Z', notes: 'x' });
    expect(p).toEqual({ food_name: 'Toast', carbs: 30, photo_id: 'photo-1', photo_path: null });
    expect(repeatPrefill(undefined)).toBeNull();
  });
});
