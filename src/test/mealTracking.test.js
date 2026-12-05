import { describe, it, expect, beforeEach } from 'vitest';
import { mealResponse } from '../lib/mealResponse';
import { getMealShortcuts, isStarred, toggleStar, subscribeToMealLibrary } from '../lib/mealLibrary';
import { addMeal, getMeals, deleteMeal, getDemoSnapshot } from '../lib/dataService';

const T0 = Date.parse('2026-12-01T12:00:00Z');
const at = (min) => new Date(T0 + min * 60000).toISOString();
const reading = (min, value) => ({ recorded_at: at(min), value });

beforeEach(() => localStorage.clear());

describe('mealResponse', () => {
  const meal = { logged_at: at(0) };

  it('measures rise and time to peak from meal time', () => {
    const r = mealResponse(meal, [reading(-5, 100), reading(30, 140), reading(55, 156), reading(110, 120), reading(200, 300)]);
    expect(r).toEqual({ start: 100, peak: 156, rise: 56, minutesToPeak: 55 });
  });

  it('needs a reading within 15 min of the meal', () => {
    expect(mealResponse(meal, [reading(20, 100), reading(40, 140), reading(60, 150)])).toBeNull();
  });

  it('says nothing until there are 30 min of readings after the meal', () => {
    expect(mealResponse(meal, [reading(-5, 100), reading(0, 101), reading(10, 104)])).toBeNull();
  });

  it('needs at least 3 readings in the window', () => {
    expect(mealResponse(meal, [reading(0, 100), reading(30, 140), reading(-30, 90)])).toBeNull();
  });
});

describe('meal library', () => {
  const meals = [
    { food_name: 'Toast', carbs: 30, meal_type: 'breakfast', logged_at: at(-100) },
    { food_name: 'toast ', carbs: 32, meal_type: 'breakfast', logged_at: at(-10) },
    { name: 'Pasta', carbs: 70, meal_type: 'dinner', logged_at: at(-50) },
    { food_name: 'Apple', carbs: 15, meal_type: 'snack', logged_at: at(-200), photo_id: 'p1' },
  ];

  it('dedupes recent meals by name, newest wins, then caps', () => {
    const s = getMealShortcuts(meals);
    expect(s.map((x) => x.food_name)).toEqual(['toast', 'Pasta', 'Apple']);
    expect(s[0].carbs).toBe(32);
    expect(s[2].photo_id).toBe('p1');
    expect(getMealShortcuts(meals, 2)).toHaveLength(2);
  });

  it('puts starred meals first and toggles them', () => {
    let calls = 0;
    const off = subscribeToMealLibrary(() => { calls += 1; });
    expect(toggleStar({ food_name: 'Apple', carbs: 15, meal_type: 'snack' })).toBe(true);
    expect(isStarred('APPLE')).toBe(true);
    const s = getMealShortcuts(meals);
    expect(s[0]).toMatchObject({ food_name: 'Apple', starred: true });
    expect(s.filter((x) => x.key === 'apple')).toHaveLength(1);
    expect(toggleStar({ food_name: 'apple' })).toBe(false);
    expect(isStarred('Apple')).toBe(false);
    off();
    expect(calls).toBe(2);
  });
});

describe('guest meals with photos', () => {
  it('keeps photo_id on the record and removes the meal on delete', async () => {
    const { data, error } = await addMeal({ food_name: 'Soup', carbs: 20, meal_type: 'lunch', photo_id: 'photo-x', logged_at: new Date().toISOString() });
    expect(error).toBeNull();
    expect(data.photo_id).toBe('photo-x');
    const { data: list } = await getMeals(5);
    expect(list.find((m) => m.id === data.id)?.photo_id).toBe('photo-x');
    await deleteMeal(data.id);
    expect(getDemoSnapshot().meals.some((m) => m.id === data.id)).toBe(false);
  });
});
