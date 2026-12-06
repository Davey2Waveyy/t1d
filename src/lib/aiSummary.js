// Plain-text DATA block for the on-device coach. Pure: same input, same text.
// Glucose stays in mg/dL internally; only display strings are converted.
// Never reads icr_*, isf or targetGlucose: the coach must not be handed dose maths.
import { getThresholds, toDisplayGlucose } from './glucoseUnits';
import { mealResponse } from './mealResponse';

const MIN = 60000;
const HOUR = 60 * MIN;
const DAY = 24 * HOUR;
const EPISODE_GAP = 90 * MIN;
const CONTEXT_WINDOW = 3 * HOUR;
const MEAL_TYPES = ['breakfast', 'lunch', 'dinner', 'snack'];
const BUCKETS = [
  { label: 'Overnight 00–06', from: 0, to: 5 },
  { label: 'Morning 06–11', from: 6, to: 10 },
  { label: 'Afternoon 11–17', from: 11, to: 16 },
  { label: 'Evening 17–24', from: 17, to: 23 },
];
const EXERCISE = /\b(run|ran|running|runs|walk\w*|gym|exercis\w*|workout\w*|sport\w*)\b/i;

const ms = (iso) => new Date(iso).getTime();
const mean = (xs) => xs.reduce((a, b) => a + b, 0) / xs.length;
const pct = (n, total) => Math.round((n / total) * 100);
const plural = (n, word) => `${n} ${word}${n === 1 ? '' : 's'}`;

// Round half up (Math.round already does for positives).
function median(xs) {
  const s = [...xs].sort((a, b) => a - b);
  const mid = Math.floor(s.length / 2);
  return s.length % 2 ? s[mid] : (s[mid - 1] + s[mid]) / 2;
}

function makeClock(timezone) {
  const tz = timezone || undefined;
  const dayFmt = new Intl.DateTimeFormat('en-CA', { timeZone: tz, year: 'numeric', month: '2-digit', day: '2-digit' });
  const hourFmt = new Intl.DateTimeFormat('en-US', { timeZone: tz, hour: 'numeric', hourCycle: 'h23' });
  const labelFmt = new Intl.DateTimeFormat('en-US', { timeZone: tz, month: 'short', day: 'numeric' });
  return {
    day: (t) => dayFmt.format(t),
    hour: (t) => Number(hourFmt.formatToParts(t).find((p) => p.type === 'hour').value) % 24,
    label: (t) => labelFmt.format(t),
  };
}

const hour12 = (h) => `${h % 12 || 12}${h < 12 ? 'am' : 'pm'}`;
const duration = (minutes) => (minutes < 60 ? `${Math.max(10, Math.round(minutes / 10) * 10)} min` : `${Math.round(minutes / 60)}h`);
const mealName = (m) => String(m.food_name ?? m.name ?? 'Meal').trim().slice(0, 40) || 'Meal';
const insulinType = (d) => String(d.insulin_type ?? '').toLowerCase();
const mealType = (m) => String(m.meal_type ?? '').toLowerCase(); // demo data says 'Lunch'

/** Readings sorted ascending, split into low/high runs (see spec §2 "Episodes"). */
function findEpisodes(readings, low, high) {
  const episodes = [];
  let prev = null;
  for (const r of readings) {
    const kind = r.v < low ? 'low' : r.v > high ? 'high' : null;
    if (kind && !(prev && prev.kind === kind && r.t - prev.t <= EPISODE_GAP)) episodes.push({ kind, t: r.t });
    prev = { kind, t: r.t };
  }
  return episodes;
}

function prepare({ glucose = [], meals = [], insulin = [], settings = {}, now = new Date(), days = 14 }) {
  const end = ms(now);
  const start = end - days * DAY;
  const clock = makeClock(settings.timezone);
  // `days` local dates ending today: [now - days, now] would touch days + 1 dates ("bolus on 15 of 14 days").
  const firstDay = clock.day(start);
  const inWindow = (t) => Number.isFinite(t) && t >= start && t <= end && (t >= start + DAY || clock.day(t) !== firstDay);
  const readings = glucose
    .map((r) => ({ t: ms(r.recorded_at), v: Number(r.value), notes: r.notes }))
    .filter((r) => inWindow(r.t) && Number.isFinite(r.v))
    .sort((a, b) => a.t - b.t);
  const rawGlucose = glucose.filter((r) => inWindow(ms(r.recorded_at)));
  const mealsIn = meals.filter((m) => inWindow(ms(m.logged_at)));
  const insulinIn = insulin.filter((d) => inWindow(ms(d.logged_at)));
  const { low, high } = getThresholds(settings);
  return { readings, rawGlucose, mealsIn, insulinIn, clock, low, high, end, days };
}

function patternsFrom(ctx) {
  const { readings, mealsIn, insulinIn, rawGlucose, clock, low, high, end } = ctx;
  const weekStart = end - 7 * DAY;
  const episodes = findEpisodes(readings, low, high).map((e) => ({ ...e, hour: clock.hour(e.t), day: clock.day(e.t) }));
  const notes = [
    ...mealsIn.map((m) => ({ t: ms(m.logged_at), text: m.notes })),
    ...insulinIn.map((d) => ({ t: ms(d.logged_at), text: d.notes })),
    ...rawGlucose.map((r) => ({ t: ms(r.recorded_at), text: r.notes })),
  ].filter((n) => n.text);
  const before = (items, field, t) => items.filter((i) => { const it = ms(i[field]); return it <= t && it >= t - CONTEXT_WINDOW; });

  const patterns = [];
  for (const kind of ['low', 'high']) {
    let pool = episodes.filter((e) => e.kind === kind);
    const found = [];
    // Greedy ±1 h clusters by distinct days; each episode is used once.
    for (;;) {
      let best = null;
      for (let h = 0; h < 24; h++) {
        const near = pool.filter((e) => Math.min(Math.abs(e.hour - h), 24 - Math.abs(e.hour - h)) <= 1);
        const dayCount = new Set(near.map((e) => e.day)).size;
        const exact = near.filter((e) => e.hour === h).length; // tie-break: centre on the busiest hour
        if (!best || dayCount > best.dayCount || (dayCount === best.dayCount && exact > best.exact)) best = { h, near, dayCount, exact };
      }
      if (!best || best.dayCount < 2) break;
      pool = pool.filter((e) => !best.near.includes(e));
      // One episode per day (the first) so "3 of 4" counts days.
      const perDay = [];
      for (const e of best.near) if (!perDay.some((p) => p.day === e.day)) perDay.push(e);
      const recent = perDay.filter((e) => e.t >= weekStart).length;
      if (perDay.length >= 3 || recent >= 2) found.push({ kind, hour: best.h, episodes: perDay, recent });
    }
    found.sort((a, b) => b.episodes.length - a.episodes.length);
    patterns.push(...found.slice(0, kind === 'low' ? 3 : 2));
  }

  return patterns.map((p) => {
    const n = p.episodes.length;
    const half = (k) => k > 0 && k * 2 >= n;
    const ctxs = p.episodes.map((e) => {
      const meal = before(mealsIn, 'logged_at', e.t).sort((a, b) => ms(b.logged_at) - ms(a.logged_at))[0];
      const dose = before(insulinIn.filter((d) => ['bolus', 'correction'].includes(insulinType(d))), 'logged_at', e.t)
        .sort((a, b) => ms(b.logged_at) - ms(a.logged_at))[0];
      return {
        meal,
        doseMinutes: dose ? (e.t - ms(dose.logged_at)) / MIN : null,
        mealMinutes: meal ? (e.t - ms(meal.logged_at)) / MIN : null,
        exercise: notes.some((x) => x.t <= e.t && x.t >= e.t - CONTEXT_WINDOW && EXERCISE.test(x.text)),
      };
    });
    const withMeal = ctxs.filter((c) => c.meal);
    const withDose = ctxs.filter((c) => c.doseMinutes != null);
    const exercised = ctxs.filter((c) => c.exercise).length;
    const typeCounts = {};
    for (const c of withMeal) if (mealType(c.meal)) typeCounts[mealType(c.meal)] = (typeCounts[mealType(c.meal)] ?? 0) + 1;
    const commonType = half(withMeal.length) ? Object.entries(typeCounts).sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0]))[0]?.[0] : null;

    const phrases = [];
    const doseLine = half(withDose.length) && `${withDose.length} of ${n} came ~${duration(median(withDose.map((c) => c.doseMinutes)))} after a ${commonType ? `${commonType} ` : ''}bolus`;
    const mealLine = half(withMeal.length) && `${withMeal.length} of ${n} within ${Math.max(1, Math.ceil(Math.max(...withMeal.map((c) => c.mealMinutes)) / 60))}h of ${commonType ?? 'a meal'} (median ${Math.round(median(withMeal.map((c) => Number(c.meal.carbs) || 0)))} g carbs)`;
    if (p.kind === 'low') phrases.push(doseLine || mealLine);
    else phrases.push(mealLine, doseLine && `${withDose.length} of ${n} had a bolus ~${duration(median(withDose.map((c) => c.doseMinutes)))} before`);
    if (half(exercised)) phrases.push(`${exercised} of ${n} after exercise`);
    const contexts = phrases.filter(Boolean).join('; ');

    const dates = p.episodes.map((e) => e.t).sort((a, b) => a - b).map(clock.label).join(', ');
    return `- ${p.kind === 'low' ? 'Lows' : 'Highs'} around ${hour12(p.hour)} on ${n} days (last 7 days: ${p.recent}) — ${dates}.${contexts ? ` ${contexts}.` : ''}`;
  });
}

/** Lines like "- Lows around 7pm on 4 days (last 7 days: 3) — Dec 1, …". Empty array when none. */
export function findRecurringPatterns(input) {
  return patternsFrom(prepare(input));
}

/** maxChars defaults to the 3600-char budget; the contextFull retry asks for less. */
export function buildDataSummary(input, { maxChars = 3600 } = {}) {
  const ctx = prepare(input);
  const { readings, rawGlucose, mealsIn, insulinIn, clock, low, high, end, days } = ctx;
  const settings = input.settings ?? {};
  const unit = settings.glucoseUnit === 'mmol/L' ? 'mmol/L' : 'mg/dL';
  const fmt = (v) => (unit === 'mmol/L' ? toDisplayGlucose(v, unit).toFixed(1) : String(Math.round(v)));
  const glucoseDays = new Set(readings.map((r) => clock.day(r.t))).size;
  const mealCount = mealsIn.length;
  const parts = []; // { key, lines }
  const add = (key, lines) => lines.length && parts.push({ key, lines });

  add('header', [`DATA (last ${days} days to ${clock.label(end)}; times are local; glucose in ${unit}; target range ${fmt(low)}–${fmt(high)})`]);

  const thin = [];
  if (glucoseDays < 3) thin.push(`glucose on only ${plural(glucoseDays, 'day')}.`);
  if (mealCount < 5) thin.push(`Few meals logged (${mealCount}).`);
  if (thin.length) add('thin', [`Data is thin: ${thin.join(' ')}`]);

  const stats = (rs) => {
    const vs = rs.map((r) => r.v);
    const avg = mean(vs);
    return {
      avg,
      sd: Math.sqrt(mean(vs.map((v) => (v - avg) ** 2))),
      inRange: pct(vs.filter((v) => v >= low && v <= high).length, vs.length),
      above: pct(vs.filter((v) => v > high).length, vs.length),
      below: pct(vs.filter((v) => v < low).length, vs.length),
    };
  };

  if (!readings.length) {
    add('glucose', [`Glucose: no readings in the last ${days} days.`]);
  } else {
    const s = stats(readings);
    add('glucose', [`Glucose: ${readings.length} readings on ${plural(glucoseDays, 'day')}. In range ${s.inRange}%, above ${s.above}%, below ${s.below}%. Average ${fmt(s.avg)}, SD ${fmt(s.sd)}, GMI ${(3.31 + 0.02392 * s.avg).toFixed(1)}%.`]);

    const patterns = patternsFrom(ctx);
    if (patterns.length) add('patterns', ['Recurring patterns:', ...patterns]);
    else if (glucoseDays >= 5) add('patterns', ['Recurring patterns: none found yet.']);

    const split = end - 7 * DAY;
    const recent = readings.filter((r) => r.t >= split);
    const previous = readings.filter((r) => r.t < split);
    const dayCount = (rs) => new Set(rs.map((r) => clock.day(r.t))).size;
    if (dayCount(recent) >= 2 && dayCount(previous) >= 2) {
      const a = stats(recent);
      const b = stats(previous);
      add('week', [`Last 7 days vs previous 7: in range ${a.inRange}% vs ${b.inRange}%, average ${fmt(a.avg)} vs ${fmt(b.avg)}.`]);
    }

    const episodes = findEpisodes(readings, low, high);
    const bucketLines = BUCKETS.flatMap((b) => {
      const inBucket = (t) => { const h = clock.hour(t); return h >= b.from && h <= b.to; };
      const rs = readings.filter((r) => inBucket(r.t));
      if (!rs.length) return [];
      const s = stats(rs);
      const count = (kind) => episodes.filter((e) => e.kind === kind && inBucket(e.t)).length;
      return [`- ${b.label}: ${fmt(s.avg)}, ${s.inRange}%, ${count('low')}, ${count('high')}`];
    });
    add('buckets', ['By time of day (average, in range, low episodes, high episodes):', ...bucketLines]);
  }

  const rises = mealsIn
    .map((m) => ({ m, r: mealResponse(m, input.glucose ?? []) }))
    .filter((x) => x.r && x.r.rise > 0)
    .sort((a, b) => b.r.rise - a.r.rise || ms(b.m.logged_at) - ms(a.m.logged_at))
    .slice(0, 5)
    .map(({ m, r }) => `- ${mealName(m)}, ${Math.round(Number(m.carbs) || 0)} g, +${fmt(r.rise)}, ${r.minutesToPeak} min, ${clock.label(ms(m.logged_at))}`);
  if (rises.length) add('rises', ['Biggest rises after meals (food, carbs, rise, minutes to peak, date):', ...rises]);

  if (mealCount) {
    const typical = MEAL_TYPES.flatMap((type) => {
      const carbs = mealsIn.filter((m) => mealType(m) === type).map((m) => Number(m.carbs) || 0);
      return carbs.length ? [{ type, med: Math.round(median(carbs)), n: carbs.length }] : [];
    }).map((x, i) => `${x.type} ${x.med} g (${i === 0 ? plural(x.n, 'meal') : x.n})`);
    const mealDays = new Set(mealsIn.map((m) => clock.day(ms(m.logged_at)))).size;
    const total = mealsIn.reduce((sum, m) => sum + (Number(m.carbs) || 0), 0);
    const avgLine = `Average ${Math.round(total / mealDays)} g per logged day.`;
    add('carbs', [typical.length ? `Typical carbs (median): ${typical.join(', ')}. ${avgLine}` : `Carbs: ${avgLine}`]);

    const groups = new Map();
    for (const m of mealsIn) {
      const name = mealName(m);
      const key = name.toLowerCase();
      const g = groups.get(key) ?? { name, n: 0 };
      g.n += 1;
      groups.set(key, g);
    }
    const top = [...groups.values()].filter((g) => g.n >= 2)
      .sort((a, b) => b.n - a.n || a.name.localeCompare(b.name)).slice(0, 5);
    if (top.length) add('most', [`Most logged: ${top.map((g) => `${g.name} (${g.n})`).join(', ')}`]);
  }

  if (insulinIn.length) {
    const byType = (type) => insulinIn.filter((d) => insulinType(d) === type);
    const perDay = (doses) => {
      const map = new Map();
      for (const d of doses) {
        const day = clock.day(ms(d.logged_at));
        const e = map.get(day) ?? { n: 0, u: 0 };
        e.n += 1;
        e.u += Number(d.units) || 0;
        map.set(day, e);
      }
      const ds = [...map.values()];
      return { days: ds.length, entries: mean(ds.map((d) => d.n)), units: Math.round(mean(ds.map((d) => d.u))) };
    };
    const bits = [];
    const bolus = byType('bolus');
    if (bolus.length) { const p = perDay(bolus); bits.push(`bolus on ${p.days} of ${days} days, avg ${p.entries.toFixed(1)} entries and ${p.units} u per logged day`); }
    const basal = byType('basal');
    if (basal.length) { const p = perDay(basal); bits.push(`basal on ${p.days} of ${days} days, avg ${p.units} u`); }
    const corr = byType('correction');
    if (corr.length) bits.push(`correction ${plural(corr.length, 'time')}`);
    if (bits.length) add('insulin', [`Insulin logged: ${bits.join('; ')}.`]);
  }

  const noteStart = end - 7 * DAY;
  const clean = (text) => String(text ?? '').split('\n').filter((l) => !/^\s*AI estimate:/i.test(l)).join(' ').replace(/\s+/g, ' ').trim().slice(0, 80);
  const notes = [
    ...mealsIn.map((m) => ({ t: ms(m.logged_at), what: `meal "${mealName(m)}"`, text: clean(m.notes) })),
    ...insulinIn.map((d) => ({ t: ms(d.logged_at), what: 'insulin', text: clean(d.notes) })),
    ...rawGlucose.map((r) => ({ t: ms(r.recorded_at), what: 'glucose', text: clean(r.notes) })),
  ].filter((n) => n.text && n.t >= noteStart).sort((a, b) => b.t - a.t).slice(0, 5)
    .map((n) => `- ${clock.label(n.t)}, ${n.what}: ${n.text}`);
  if (notes.length) add('notes', ['Recent notes:', ...notes]);

  const render = () => parts.map((p) => p.lines.join('\n')).join('\n');
  const drop = (key) => { const i = parts.findIndex((p) => p.key === key); if (i >= 0) parts.splice(i, 1); };
  // Least valuable first; recurring patterns go last.
  const steps = [() => drop('notes'), () => drop('most'), () => { const r = parts.find((p) => p.key === 'rises'); if (r) r.lines = r.lines.slice(0, 4); }, () => drop('week'), () => drop('patterns')];
  let text = render();
  for (const step of steps) {
    if (text.length <= maxChars) break;
    step();
    text = render();
  }
  return { text: text.slice(0, maxChars), glucoseDays, mealCount };
}
