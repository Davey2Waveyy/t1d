import { describe, expect, it } from 'vitest';
import { buildDataSummary, findRecurringPatterns } from './aiSummary';

const now = new Date('2026-12-05T18:00:00Z');
const UTC = { timezone: 'UTC', glucoseUnit: 'mg/dL' };
const g = (iso, value, extra = {}) => ({ recorded_at: iso, value, ...extra });
const at = (day, hh, mm = 0) => `2026-${day}T${String(hh).padStart(2, '0')}:${String(mm).padStart(2, '0')}:00Z`;

// Hourly in-range background readings for the 14 days before `now`.
function background(value = 120) {
  const out = [];
  for (let t = now.getTime() - 14 * 864e5 + 36e5; t <= now.getTime(); t += 36e5) out.push(g(new Date(t).toISOString(), value));
  return out;
}

describe('buildDataSummary', () => {
  it('computes TIR, average, SD and GMI in mg/dL and mmol/L', () => {
    const glucose = [g(at('12-01', 8), 60), g(at('12-02', 8), 100), g(at('12-03', 8), 140), g(at('12-04', 8), 200)];
    const mg = buildDataSummary({ glucose, settings: UTC, now }).text;
    expect(mg).toContain('Glucose over 4 days: average 125 mg/dL; in range 50%, above 25%, below 25%; SD 52; GMI 6.3%.');
    expect(mg).toContain('target range 70–180');
    const mmol = buildDataSummary({ glucose, settings: { ...UTC, glucoseUnit: 'mmol/L', lowThreshold: '3.9', highThreshold: '10' }, now }).text;
    expect(mmol).toContain('glucose in mmol/L; target range 3.9–10.0)');
    expect(mmol).toContain('average 6.9 mmol/L; in range 50%, above 25%, below 25%; SD 2.9; GMI 6.3%.');
  });

  it('counts 14 local dates, not the 15 that [now - 14d, now] touches', () => {
    const insulin = Array.from({ length: 15 }, (_, d) => ({ logged_at: new Date(now.getTime() - d * 864e5).toISOString(), insulin_type: 'bolus', units: 4 }));
    expect(buildDataSummary({ insulin, settings: UTC, now }).text).toContain('bolus on 14 of 14 days');
  });

  it('uses the local time zone for buckets', () => {
    const { text } = buildDataSummary({ glucose: [g('2026-12-04T03:00:00Z', 120)], settings: { timezone: 'America/Toronto' }, now });
    expect(text).toContain('- Evening 17–24: 120, 100%, 0, 0');
    expect(text).not.toContain('Overnight');
  });

  it('splits episodes on a 90 min gap and merges consecutive readings', () => {
    const glucose = [
      g(at('12-04', 1, 0), 60), g(at('12-04', 1, 30), 55), g(at('12-04', 2, 0), 58), // one episode
      g(at('12-04', 3, 40), 60), // 100 min later: new episode
      g(at('12-04', 4, 0), 100), g(at('12-04', 4, 30), 60), // in range in between: new episode
    ];
    expect(buildDataSummary({ glucose, settings: UTC, now }).text).toContain('- Overnight 00–06: 66, 17%, 3, 0');
  });

  it('lists rises by size, falls back to name, skips rise ≤ 0', () => {
    const glucose = [];
    const meals = [];
    const days = ['11-28', '11-29', '11-30', '12-01', '12-02', '12-03', '12-04'];
    [10, 30, 20, 50, 40, 60, 0].forEach((rise, i) => {
      const day = days[i];
      glucose.push(g(at(day, 12), 100), g(at(day, 12, 30), 100 + rise), g(at(day, 13), 100));
      meals.push(i === 3 ? { name: 'Pad thai', carbs: 85, meal_type: 'dinner', logged_at: at(day, 12) } : { food_name: `Meal ${i}`, carbs: 40, meal_type: 'lunch', logged_at: at(day, 12) });
    });
    const { text } = buildDataSummary({ glucose, meals, settings: UTC, now });
    const lines = text.split('\n');
    const start = lines.indexOf('Biggest rises after meals:');
    expect(lines.slice(start + 1, start + 6)).toEqual([
      '- Meal 5 on Dec 3 (40 g carbs): rose 60 mg/dL, peaking 30 min after eating',
      '- Pad thai on Dec 1 (85 g carbs): rose 50 mg/dL, peaking 30 min after eating',
      '- Meal 4 on Dec 2 (40 g carbs): rose 40 mg/dL, peaking 30 min after eating',
      '- Meal 1 on Nov 29 (40 g carbs): rose 30 mg/dL, peaking 30 min after eating',
      '- Meal 2 on Nov 30 (40 g carbs): rose 20 mg/dL, peaking 30 min after eating',
    ]);
    expect(lines[start + 6]).not.toMatch(/^- /);
    // Meal 6 had no rise; a top-5 list over 6 risers drops Meal 0.
    expect(text).not.toMatch(/- Meal [06], /);
  });

  it('merges Bolus and bolus', () => {
    const insulin = [
      { insulin_type: 'Bolus', units: 4, logged_at: at('12-04', 8) },
      { insulin_type: 'bolus', units: 6, logged_at: at('12-04', 12) },
      { insulin_type: 'Basal', units: 20, logged_at: at('12-04', 22) },
      { insulin_type: 'correction', units: 1, logged_at: at('12-04', 15) },
    ];
    expect(buildDataSummary({ insulin, settings: UTC, now }).text).toContain(
      'Insulin logged: bolus on 1 of 14 days, avg 2.0 entries and 10 u per logged day; basal on 1 of 14 days, avg 20 u; correction 1 time.',
    );
  });

  it('flags thin data', () => {
    const glucose = [g(at('12-03', 8), 100), g(at('12-04', 8), 100)];
    const meals = [1, 2, 3].map((d) => ({ food_name: 'Toast', carbs: 30, meal_type: 'breakfast', logged_at: at(`12-0${d}`, 8) }));
    const { text, glucoseDays, mealCount } = buildDataSummary({ glucose, meals, settings: UTC, now });
    expect(text).toContain('Data is thin: glucose on only 2 days. Few meals logged (3).');
    expect([glucoseDays, mealCount]).toEqual([2, 3]);
  });

  it('never emits ICR, ISF or ratios', () => {
    const settings = { ...UTC, icr_breakfast: '10', icr_lunch: '12', isf: '50', targetGlucose: '110' };
    const { text } = buildDataSummary({ glucose: background(), settings, now });
    expect(text).not.toMatch(/ICR|ISF|ratio|icr|isf/);
  });

  it('stays under 3600 chars and drops notes first', () => {
    const meals = [];
    for (let d = 0; d < 14; d++) {
      for (let k = 0; k < 30; k++) {
        meals.push({ food_name: `Food number ${d}-${k} with a long name`, carbs: 20 + k, meal_type: ['breakfast', 'lunch', 'dinner', 'snack'][k % 4], notes: 'x'.repeat(300), logged_at: new Date(now.getTime() - d * 864e5 - k * 6e4).toISOString() });
      }
    }
    const input = { glucose: background(), meals, settings: UTC, now };
    const full = buildDataSummary(input).text;
    expect(full.length).toBeLessThanOrEqual(3600);
    expect(full).toContain('Recent notes:');
    // Squeeze below what the full text needs: notes go first, the rest stays.
    const squeezed = buildDataSummary(input, { maxChars: full.length - 10 }).text;
    expect(squeezed).not.toContain('Recent notes:');
    expect(squeezed).toContain('Typical carbs');
    expect(squeezed).toContain('Recurring patterns');
    // Far too small: everything optional is gone, then a hard slice.
    const tiny = buildDataSummary(input, { maxChars: 300 }).text;
    expect(tiny.length).toBe(300);
    expect(tiny).not.toContain('Recurring patterns');
  });

  it('is deterministic, and matches a small snapshot', () => {
    const input = {
      glucose: [g(at('12-01', 7), 65), g(at('12-02', 13), 150), g(at('12-03', 19), 210), g(at('12-04', 19), 120, { notes: 'after a walk' })],
      meals: [{ food_name: 'Oatmeal', carbs: 45, meal_type: 'breakfast', logged_at: at('12-03', 7), notes: 'AI estimate: 5 g protein, 3 g fat\nfelt fine' }, { food_name: 'oatmeal', carbs: 50, meal_type: 'breakfast', logged_at: at('12-04', 7) }],
      insulin: [{ insulin_type: 'bolus', units: 5, logged_at: at('12-04', 7) }],
      settings: UTC,
      now,
    };
    const a = buildDataSummary(input).text;
    expect(buildDataSummary(input).text).toBe(a);
    expect(a).toMatchInlineSnapshot(`
      "DATA (last 14 days to Dec 5; times are local; glucose in mg/dL; target range 70–180)
      Data is thin: Few meals logged (2).
      Glucose over 4 days: average 136 mg/dL; in range 50%, above 25%, below 25%; SD 52; GMI 6.6%.
      By time of day (average, in range, low episodes, high episodes):
      - Morning 06–11: 65, 0%, 1, 0
      - Afternoon 11–17: 150, 100%, 0, 0
      - Evening 17–24: 165, 50%, 0, 1
      Typical carbs (median): breakfast 48 g (2 meals). Average 48 g per logged day.
      Most logged: Oatmeal (2)
      Insulin logged: bolus on 1 of 14 days, avg 1.0 entries and 5 u per logged day.
      Recent notes:
      - Dec 4, glucose: after a walk
      - Dec 3, meal "Oatmeal": felt fine"
    `);
  });
});

describe('findRecurringPatterns', () => {
  it('finds lows around 7pm after a dinner bolus', () => {
    const glucose = background();
    const meals = [];
    const insulin = [];
    ['11-30', '12-01', '12-02', '12-04'].forEach((day, i) => {
      glucose.push(g(at(day, 19, 5), 60), g(at(day, 19, 20), 62));
      if (i < 3) {
        meals.push({ food_name: 'Pasta', carbs: 70, meal_type: 'dinner', logged_at: at(day, 17) });
        insulin.push({ insulin_type: 'bolus', units: 6, logged_at: at(day, 17, 5) });
      }
    });
    const input = { glucose, meals, insulin, settings: UTC, now };
    const line = '- Lows around 7pm on 4 days (last 7 days: 4) — Nov 30, Dec 1, Dec 2, Dec 4. 3 of 4 came ~2h after a dinner bolus.';
    expect(findRecurringPatterns(input)).toEqual([line]);
    const text = buildDataSummary(input).text;
    expect(text).toContain(`Recurring patterns:\n${line}`);
    expect(text.indexOf('Recurring patterns')).toBeLessThan(text.indexOf('By time of day'));
  });

  it('finds highs after breakfast', () => {
    const glucose = background();
    const meals = [];
    ['11-28', '11-29', '12-01', '12-03', '12-04'].forEach((day) => {
      glucose.push(g(at(day, 9, 10), 220), g(at(day, 9, 40), 230));
      meals.push({ food_name: 'Cereal', carbs: 50, meal_type: 'breakfast', logged_at: at(day, 7, 30) });
    });
    expect(findRecurringPatterns({ glucose, meals, settings: UTC, now })).toEqual([
      '- Highs around 9am on 5 days (last 7 days: 4) — Nov 28, Nov 29, Dec 1, Dec 3, Dec 4. 5 of 5 within 2h of breakfast (median 50 g carbs).',
    ]);
  });

  it('says none found when nothing recurs', () => {
    const glucose = background();
    [['11-25', 2], ['11-27', 8], ['11-29', 13], ['12-01', 17], ['12-03', 22]].forEach(([day, h]) => glucose.push(g(at(day, h, 10), 55)));
    expect(findRecurringPatterns({ glucose, settings: UTC, now })).toEqual([]);
    expect(buildDataSummary({ glucose, settings: UTC, now }).text).toContain('Recurring patterns: none found yet.');
  });
});
