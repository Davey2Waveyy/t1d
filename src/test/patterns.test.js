import { describe, expect, it } from 'vitest';
import { buildVisitSummary, findPatterns, summarizeWeek } from '../lib/patterns';
import { mockGlucoseReadings, mockMeals, mockNotes } from '../lib/mockData';

const HOUR = 3600000;
const start = new Date(2026, 10, 2, 0, 0, 0).getTime();
const iso = (day, hour) => new Date(start + day * 24 * HOUR + hour * HOUR).toISOString();

// Seven days, a reading every 30 minutes, flat at 110 except where `bump` says otherwise.
function week(bump) {
  const glucose = [];
  for (let day = 0; day < 7; day += 1) {
    for (let half = 0; half < 48; half += 1) {
      const hour = half / 2;
      glucose.push({ recorded_at: iso(day, hour), value: 110 + (bump(day, hour) ?? 0) });
    }
  }
  return glucose;
}

const dinners = Array.from({ length: 7 }, (_, day) => ({ meal_type: 'Dinner', carbs: 60, logged_at: iso(day, 19) }));
const afterDinner = (rise) => (day, hour) => (hour > 19 && hour <= 21 ? rise(day) : 0);

describe('findPatterns', () => {
  it('counts the nights glucose climbed after dinner', () => {
    const glucose = week(afterDinner((day) => (day < 5 ? 60 : 10)));
    const rise = findPatterns({ glucose, meals: dinners }).find((pattern) => pattern.id === 'rise-dinner');
    expect(rise.title).toBe('After-dinner rise on 5 of 7 nights');
    expect(rise.detail).toContain('60 mg/dL');
    expect(rise.question).toMatch(/after dinner/);
  });

  it('says nothing about a meal that rarely moves glucose', () => {
    const glucose = week(afterDinner((day) => (day < 2 ? 60 : 10)));
    expect(findPatterns({ glucose, meals: dinners }).some((pattern) => pattern.id === 'rise-dinner')).toBe(false);
  });

  it('notices a smaller rise on nights with a walk logged afterwards', () => {
    const glucose = week(afterDinner((day) => (day < 2 ? 30 : 70)));
    const notes = [0, 1].map((day) => ({ kind: 'activity', text: 'walk', logged_at: iso(day, 19.5) }));
    const pattern = findPatterns({ glucose, meals: dinners, notes }).find((item) => item.id === 'activity-dinner');
    expect(pattern.detail).toContain('30 mg/dL on the 2 nights');
    expect(pattern.detail).toContain('70 mg/dL on the other 5');
  });

  it('reports lows first, with the part of the day they cluster in', () => {
    const glucose = week((day, hour) => (day < 2 && hour >= 15 && hour < 16 ? -50 : 0));
    const [first] = findPatterns({ glucose, meals: [] });
    expect(first.id).toBe('lows');
    expect(first.title).toBe('Lows on 2 days this week');
    expect(first.detail).toContain('noon and 6 pm');
  });

  it('speaks in the chosen unit', () => {
    const glucose = week(afterDinner(() => 54));
    const rise = findPatterns({ glucose, meals: dinners }, { unit: 'mmol/L' })[0];
    expect(rise.detail).toContain('3 mmol/L');
  });

  it('returns nothing without readings', () => {
    expect(findPatterns({ glucose: [], meals: dinners })).toEqual([]);
  });

  it('finds the walk pattern in the seeded demo week', () => {
    const ids = findPatterns({ glucose: mockGlucoseReadings, meals: mockMeals, notes: mockNotes }).map((p) => p.id);
    expect(ids).toContain('rise-dinner');
    expect(ids).toContain('activity-dinner');
  });
});

describe('buildVisitSummary', () => {
  it('turns the week into numbers, observations, and questions', () => {
    const glucose = week(afterDinner(() => 60));
    const data = { glucose, meals: dinners, insulin: [], notes: [] };
    const summary = buildVisitSummary(summarizeWeek(data), findPatterns(data));
    expect(summary.numbers[0]).toBe('100% in range, 0% below, 0% above');
    expect(summary.questions).toHaveLength(1);
    expect(summary.text).toContain('Not medical advice.');
  });
});
