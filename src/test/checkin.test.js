import { describe, expect, it } from 'vitest';
import { describeDraft, interpretCheckIn } from '../lib/checkin';

// A fixed "now": 8:30 pm local.
const now = new Date(2026, 10, 11, 20, 30, 0);
const read = (text, options) => interpretCheckIn(text, { now, ...options });

describe('interpretCheckIn', () => {
  it('reads a meal, a dose, and a reading out of one sentence', () => {
    const { kind, draft } = read('Pasta for dinner, about 70g. Took 7 units. Was 142 before.');
    expect(kind).toBe('log');
    expect(draft.meal).toEqual({ foodName: 'Pasta', carbs: 70, mealType: 'dinner' });
    expect(draft.insulin).toEqual({ units: 7, insulinType: 'bolus' });
    expect(draft.glucose).toEqual({ value: 142, unit: 'mg/dL' });
    expect(draft.note).toBeNull();
  });

  it('keeps multi-word food names and picks up the insulin brand', () => {
    const { draft } = read('had oatmeal with berries 45g carbs and took 4u humalog, bg 118');
    expect(draft.meal.foodName).toBe('Oatmeal with berries');
    expect(draft.meal.carbs).toBe(45);
    expect(draft.insulin).toEqual({ units: 4, insulinType: 'bolus', brand: 'Humalog' });
    expect(draft.glucose.value).toBe(118);
  });

  it('asks for carbs instead of guessing, then finishes the draft', () => {
    const first = read('Had pizza for dinner');
    expect(first.kind).toBe('ask-carbs');
    expect(first.draft.meal).toEqual({ foodName: 'Pizza', carbs: null, mealType: 'dinner' });

    const second = read('about 80', { pending: first.draft });
    expect(second.kind).toBe('log');
    expect(second.draft.meal.carbs).toBe(80);
  });

  it('saves everyday details as a note when there is nothing to count', () => {
    const { kind, draft } = read('Went for a 30 minute walk after dinner');
    expect(kind).toBe('log');
    expect(draft.meal).toBeNull();
    expect(draft.glucose).toBeNull();
    expect(draft.note).toEqual({ text: 'Went for a 30 minute walk after dinner', kind: 'activity' });
  });

  it('keeps the feeling alongside the numbers', () => {
    const { draft } = read('bg 62, felt shaky');
    expect(draft.glucose.value).toBe(62);
    expect(draft.note).toEqual({ text: 'Felt shaky', kind: 'symptom' });
  });

  it('understands clock times and never logs into the future', () => {
    const morning = read('22u lantus at 8am');
    expect(morning.draft.insulin).toEqual({ units: 22, insulinType: 'basal', brand: 'Lantus' });
    expect(new Date(morning.draft.occurredAt).getHours()).toBe(8);
    expect(new Date(morning.draft.occurredAt).getDate()).toBe(11);

    const late = read('snack at 11pm, 15g');
    expect(new Date(late.draft.occurredAt).getDate()).toBe(10);
  });

  it('reads mmol/L when that is the chosen unit', () => {
    expect(read('woke up, bg 6.4', { unit: 'mmol/L' }).draft.glucose).toEqual({ value: 6.4, unit: 'mmol/L' });
  });

  it('refuses treatment decisions and logs nothing from them', () => {
    expect(read('How much should I bolus for 60g of pasta?')).toEqual({ kind: 'refuse' });
    expect(read('should I take more insulin')).toEqual({ kind: 'refuse' });
  });

  it('does not mistake a logged dose for a request for advice', () => {
    expect(read('took a correction of 2u').kind).toBe('log');
  });

  it('routes week and appointment questions', () => {
    expect(read('how was my week?').kind).toBe('week');
    expect(read('help me prep for my endo appointment').kind).toBe('visit');
    expect(read('what is the capital of France?').kind).toBe('unknown');
  });
});

describe('describeDraft', () => {
  it('lists one row per entry in the draft', () => {
    const { draft } = read('Pasta for dinner 70g, took 7u, was 142, felt tired');
    expect(describeDraft(draft).map((row) => row.type)).toEqual(['meal', 'insulin', 'glucose', 'note']);
  });
});
