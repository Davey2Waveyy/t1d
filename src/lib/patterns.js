/**
 * Pattern engine: reads a week of glucose, meals, and notes and returns
 * plain-language observations, each with the count behind it and a question
 * to take to a clinician.
 *
 * Observations only. Nothing here calculates or suggests a dose, a
 * correction, or a change to treatment.
 *
 * ponytail: fixed thresholds (a 40 mg/dL rise, a 3-hour window, 6-hour day
 * parts) and simple counts, no statistics. Fine for a week of data; revisit
 * with proper significance testing if this ever runs over months.
 */
import { toDisplayGlucose } from './glucoseUnits';

const HOUR = 3600000;
const RISE_THRESHOLD = 40; // mg/dL
const RISE_WINDOW = 3 * HOUR;
const BASELINE_WINDOW = 0.5 * HOUR;
const ACTIVITY_GAP = 15; // mg/dL difference worth pointing at

const DAY_PARTS = [
  { steady: 'Overnight holds steady', range: 'midnight and 6 am', from: 0, to: 6 },
  { steady: 'Mornings hold steady', range: '6 am and noon', from: 6, to: 12 },
  { steady: 'Afternoons hold steady', range: 'noon and 6 pm', from: 12, to: 18 },
  { steady: 'Evenings hold steady', range: '6 pm and midnight', from: 18, to: 24 },
];

const MEAL_TIME_WORD = { breakfast: 'mornings', lunch: 'days', dinner: 'nights', snack: 'days' };

const at = (record, field) => new Date(record[field]).getTime();
const average = (values) => values.reduce((sum, value) => sum + value, 0) / values.length;
const dayKey = (timestamp) => new Date(timestamp).toDateString();

function median(values) {
  const sorted = [...values].sort((a, b) => a - b);
  const mid = Math.floor(sorted.length / 2);
  return sorted.length % 2 ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2;
}

function partOf(timestamp) {
  const hour = new Date(timestamp).getHours();
  return DAY_PARTS.find((part) => hour >= part.from && hour < part.to);
}

/** How far glucose climbed in the three hours after a meal, or null if unknown. */
function riseAfter(meal, readings) {
  const mealAt = at(meal, 'logged_at');
  let baseline = null;
  let peak = null;

  for (const reading of readings) {
    const offset = reading.t - mealAt;
    if (Math.abs(offset) <= BASELINE_WINDOW && (!baseline || Math.abs(offset) < Math.abs(baseline.t - mealAt))) {
      baseline = reading;
    }
    if (offset > 0 && offset <= RISE_WINDOW && (!peak || reading.value > peak.value)) {
      peak = reading;
    }
  }

  if (!baseline || !peak || peak.t <= baseline.t) return null;
  return { rise: peak.value - baseline.value, minutesToPeak: Math.round((peak.t - mealAt) / 60000), mealAt };
}

export function findPatterns({ glucose = [], meals = [], notes = [] } = {}, { low = 70, high = 180, unit = 'mg/dL' } = {}) {
  const readings = glucose
    .map((reading) => ({ t: at(reading, 'recorded_at'), value: Number(reading.value) }))
    .filter((reading) => Number.isFinite(reading.t) && Number.isFinite(reading.value))
    .sort((a, b) => a.t - b.t);
  if (readings.length === 0) return [];

  const show = (delta) => `${toDisplayGlucose(delta, unit)} ${unit}`;
  const activityTimes = notes.filter((note) => note.kind === 'activity').map((note) => at(note, 'logged_at'));
  const patterns = [];

  // 1. Rises after each kind of meal, and whether moving afterwards changes them.
  const byType = {};
  for (const meal of meals) {
    const measured = riseAfter(meal, readings);
    if (!measured) continue;
    const type = String(meal.meal_type ?? 'snack').toLowerCase();
    (byType[type] ??= []).push(measured);
  }

  for (const [type, measured] of Object.entries(byType)) {
    if (measured.length < 3) continue;
    const rises = measured.filter((item) => item.rise >= RISE_THRESHOLD);
    const when = MEAL_TIME_WORD[type] ?? 'days';
    const moved = measured.filter((item) => activityTimes.some((time) => time >= item.mealAt && time <= item.mealAt + RISE_WINDOW));
    const still = measured.filter((item) => !moved.includes(item));

    if (rises.length >= Math.ceil(measured.length / 2)) {
      const typical = median(rises.map((item) => item.rise));
      patterns.push({
        id: `rise-${type}`,
        tone: 'watch',
        title: `After-${type} rise on ${rises.length} of ${measured.length} ${when}`,
        detail: `A typical climb of about ${show(typical)}, peaking around ${Math.round(median(rises.map((item) => item.minutesToPeak)) / 5) * 5} minutes after eating.`,
        question: `My glucose climbs after ${type} on most ${when}. What should we look at?`,
        weight: (rises.length / measured.length) * typical,
        evidence: [...measured]
          .sort((a, b) => a.mealAt - b.mealAt)
          .map((item) => ({ at: item.mealAt, rise: Math.round(item.rise), moved: moved.includes(item) })),
      });
    }

    if (moved.length >= 2 && still.length >= 2) {
      const movedRise = average(moved.map((item) => item.rise));
      const stillRise = average(still.map((item) => item.rise));
      if (stillRise - movedRise >= ACTIVITY_GAP) {
        patterns.push({
          id: `activity-${type}`,
          tone: 'steady',
          title: `Smaller ${type} rise on ${when} you moved`,
          detail: `About ${show(movedRise)} on the ${moved.length} ${when} with a walk or workout logged afterwards, ${show(stillRise)} on the other ${still.length}.`,
          question: `My after-${type} rise looks smaller when I walk afterwards. Is that worth building on?`,
          weight: stillRise - movedRise,
        });
      }
    }
  }

  // 2. Lows and highs: how many days, and which part of the day.
  for (const [id, label, outOfRange] of [
    ['lows', 'Lows', (reading) => reading.value < low],
    ['highs', 'Highs', (reading) => reading.value > high],
  ]) {
    const hits = readings.filter(outOfRange);
    if (hits.length === 0) continue;
    const hitDays = new Set(hits.map((reading) => dayKey(reading.t))).size;
    const counts = DAY_PARTS.map((part) => hits.filter((reading) => partOf(reading.t) === part).length);
    const worst = DAY_PARTS[counts.indexOf(Math.max(...counts))];
    patterns.push({
      id,
      tone: 'watch',
      title: `${label} on ${hitDays} ${hitDays === 1 ? 'day' : 'days'} this week`,
      detail: `Most often between ${worst.range}.`,
      question: `I had ${label.toLowerCase()} on ${hitDays} ${hitDays === 1 ? 'day' : 'days'} this week, mostly between ${worst.range}. What could be behind that?`,
      weight: id === 'lows' ? 1000 + hitDays : hitDays * 10,
    });
  }

  // 3. The steadiest part of the day.
  const steadiest = DAY_PARTS
    .map((part) => {
      const inPart = readings.filter((reading) => partOf(reading.t) === part);
      const inRange = inPart.filter((reading) => reading.value >= low && reading.value <= high).length;
      const spread = inPart.length ? Math.max(...inPart.map((r) => r.value)) - Math.min(...inPart.map((r) => r.value)) : Infinity;
      return { part, count: inPart.length, share: inPart.length ? inRange / inPart.length : 0, spread };
    })
    .filter((item) => item.count >= 20 && item.share >= 0.85)
    .sort((a, b) => b.share - a.share || a.spread - b.spread)[0];
  if (steadiest) {
    patterns.push({
      id: 'steady',
      tone: 'steady',
      title: steadiest.part.steady,
      detail: `${Math.round(steadiest.share * 100)}% in range between ${steadiest.part.range}.`,
      question: null,
      weight: 0,
    });
  }

  const order = { watch: 0, steady: 1 };
  return patterns.sort((a, b) => order[a.tone] - order[b.tone] || b.weight - a.weight);
}

export function summarizeWeek({ glucose = [], meals = [], insulin = [], notes = [] } = {}, { low = 70, high = 180 } = {}) {
  const values = glucose.map((reading) => Number(reading.value)).filter(Number.isFinite);
  const share = (test) => (values.length ? Math.round((values.filter(test).length / values.length) * 100) : null);
  return {
    readings: values.length,
    average: values.length ? Math.round(average(values)) : null,
    inRange: share((value) => value >= low && value <= high),
    below: share((value) => value < low),
    above: share((value) => value > high),
    meals: meals.length,
    doses: insulin.length,
    notes: notes.length,
  };
}

/** One page to bring to an appointment: the week in numbers, what stood out, what to ask. */
export function buildVisitSummary(week, patterns, { unit = 'mg/dL' } = {}) {
  const numbers = week.readings
    ? [
        `${week.inRange}% in range, ${week.below}% below, ${week.above}% above`,
        `Average glucose ${toDisplayGlucose(week.average, unit)} ${unit} across ${week.readings} readings`,
        `${week.meals} meals, ${week.doses} insulin doses, and ${week.notes} notes logged`,
      ]
    : [];
  const observations = patterns.map((pattern) => `${pattern.title}. ${pattern.detail}`);
  const questions = patterns.map((pattern) => pattern.question).filter(Boolean);

  const section = (title, lines) => (lines.length ? [`${title}`, ...lines.map((line) => `- ${line}`), ''] : []);
  const text = [
    'Betatrace — last 7 days',
    '',
    ...section('The week in numbers', numbers),
    ...section('What stood out', observations),
    ...section('Questions to ask', questions),
    'Descriptive summary of self-logged data. Not medical advice.',
  ].join('\n');

  return { numbers, observations, questions, text };
}
