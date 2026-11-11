/**
 * Check-in interpreter: turns one plain sentence ("Pasta for dinner, about
 * 70g. Took 7 units. Was 142 before.") into a draft of structured entries.
 *
 * Pure and deterministic: no network, no model, nothing leaves the device.
 * The draft is always shown to the person for confirmation before it is
 * saved, so a wrong guess costs one tap, never a wrong record.
 *
 * ponytail: rules, not a language model. The seam is interpretCheckIn(): swap
 * in a model call that returns the same shape when the phrasing it has to
 * understand outgrows these rules.
 */

const NUM = '(\\d+(?:\\.\\d+)?)';

const MEAL_TYPE_WORDS = { breakfast: 'breakfast', lunch: 'lunch', dinner: 'dinner', supper: 'dinner', snack: 'snack' };
const MEAL_TRIGGER = /\b(breakfast|lunch|dinner|supper|snack|ate|eaten|eating|meal)\b/i;
const FOOD_WORDS = /\b(pizza|pasta|rice|bread|toast|bagel|sandwich|wrap|burger|fries|chips|cereal|oats|oatmeal|porridge|granola|yogurt|pancakes?|waffles?|noodles|ramen|sushi|curry|tacos?|burrito|potato(?:es)?|salad|soup|chicken|steak|eggs?|fruit|banana|apple|orange|berries|juice|soda|coke|milk|smoothie|candy|chocolate|cookies?|cake|ice cream|dessert|crackers|glucose tabs?|dextrose)\b/i;

const BASAL_WORDS = /\b(basal|lantus|tresiba|levemir|toujeo|basaglar|long.?acting)\b/i;
const BRANDS = /\b(humalog|novolog|novorapid|fiasp|lyumjev|apidra|admelog|lantus|tresiba|levemir|toujeo|basaglar)\b/i;

const SYMPTOM_WORDS = /\b(felt|feel|feeling|shaky|dizzy|tired|exhausted|headache|nauseous|nausea|sick|sweaty|foggy|thirsty|hungry|weak|hypo|anxious|stressed)\b/i;
const ACTIVITY_WORDS = /\b(walk|walked|walking|run|ran|running|jog|jogged|gym|workout|worked out|exercise|exercised|bike|biked|cycling|swim|swam|yoga|hike|hiked|played|soccer|football|tennis|golf)\b/i;
const LIFE_WORDS = /\b(slept|sleep|nap|napped|stress|stressful|period|alcohol|beer|wine|drinks|travel|travelling|traveling|flight|site change|new sensor|new pod|changed my (?:site|sensor|pod))\b/i;

// A question that asks for a treatment decision. Checked before anything is
// parsed, so nothing in such a message is ever logged or acted on.
const ADVICE_ASK = /\b(should i|shall i|how much|how many units|what dose|what should|recommend|suggest|advise|do i need|can you (?:calculate|tell|work out)|calculate|is it (?:ok|okay|safe)|adjust|change my|increase|decrease|correct)\b/i;
const ADVICE_SUBJECT = /\b(insulin|dose|dosing|bolus|basal|correction|carb ratio|ratio|icr|isf|units?|eat|treat)\b/i;

const WEEK_ASK = /\b(how (?:was|is|did|has|am|are)\b.*\b(?:week|days?|doing|going|look(?:ing)?)|patterns?|trends?|what did you (?:notice|find|see)|notice anything|summary|summari[sz]e|recap)\b/i;
const VISIT_WORDS = /\b(appointment|visit|doctor|endo|endocrinologist|clinic|care team|nurse|educator)\b/i;
const VISIT_ASK = /\b(prep|prepare|ready|bring|ask|questions?|summary|what should)\b|\?/i;
const QUESTION = /\?\s*$|^\s*(what|why|how|should|can|could|is|are|do|does|when|which)\b/i;

function blank(text, match) {
  return text.slice(0, match.index) + ' '.repeat(match[0].length) + text.slice(match.index + match[0].length);
}

// ---- Time ------------------------------------------------------------------

function extractTime(text, now) {
  let rest = text;
  const date = new Date(now);
  let explicit = false;

  const ago = rest.match(/\b(\d+|an?|half an?)\s*(min(?:ute)?s?|h(?:ou)?rs?)\s+ago\b/i);
  if (ago) {
    const raw = ago[1].toLowerCase();
    const amount = raw.startsWith('half') ? 0.5 : /^an?$/.test(raw) ? 1 : Number(raw);
    const minutes = /^h/i.test(ago[2]) ? amount * 60 : amount;
    date.setTime(date.getTime() - minutes * 60000);
    return { occurredAt: date, rest: blank(rest, ago) };
  }

  const clock = rest.match(/\b(?:at|around|about)?\s*(\d{1,2})(?::(\d{2}))?\s*(am|pm)\b/i)
    ?? rest.match(/\b(?:at|around|about)?\s*(\d{1,2}):(\d{2})\b/);
  if (clock) {
    let hour = Number(clock[1]);
    const meridiem = clock[3]?.toLowerCase();
    if (meridiem === 'pm' && hour < 12) hour += 12;
    if (meridiem === 'am' && hour === 12) hour = 0;
    if (hour < 24) {
      date.setHours(hour, Number(clock[2] ?? 0), 0, 0);
      explicit = true;
      rest = blank(rest, clock);
    }
  }

  const dayBack = rest.match(/\b(yesterday|last night)\b/i);
  if (dayBack) {
    date.setDate(date.getDate() - 1);
    if (!explicit && /night/i.test(dayBack[0])) date.setHours(20, 0, 0, 0);
    rest = blank(rest, dayBack);
  } else if (date > now) {
    // "at 7pm" said at 9am means yesterday evening, never the future.
    date.setDate(date.getDate() - 1);
  }

  return { occurredAt: date, rest };
}

// ---- Entries ---------------------------------------------------------------

function glucoseInRange(value, unit) {
  return unit === 'mmol/L' ? value >= 2.2 && value <= 27 : value >= 40 && value <= 500;
}

function extractGlucose(text, unit) {
  const withUnit = text.match(new RegExp(`${NUM}\\s*(mg\\/?dl|mmol(?:\\/l)?)`, 'i'));
  if (withUnit) {
    const saidUnit = /^mmol/i.test(withUnit[2]) ? 'mmol/L' : 'mg/dL';
    return { glucose: { value: Number(withUnit[1]), unit: saidUnit }, rest: blank(text, withUnit) };
  }

  const cues = [
    new RegExp(`\\b(?:bg|bs|glucose|blood sugar|sugars?|reading|levels?)\\b[^\\d\\n]{0,14}?${NUM}`, 'i'),
    new RegExp(`\\b(?:was|were|at|i'?m|now|to)\\s+${NUM}\\b(?!\\s*(?:g|grams?|carbs?|u|units?|min|mins|minutes?|hrs?|hours?|am|pm|%|:|k|km|mi|miles|steps|slices?|pieces?|cups?)\\b)`, 'i'),
  ];
  for (const cue of cues) {
    const match = text.match(cue);
    if (match && glucoseInRange(Number(match[1]), unit)) {
      return { glucose: { value: Number(match[1]), unit }, rest: blank(text, match) };
    }
  }
  return { glucose: null, rest: text };
}

function extractInsulin(text, original) {
  const match = text.match(new RegExp(`${NUM}\\s*(?:u|units?)\\b(?:\\s+of)?(?:\\s+(?:insulin|bolus|basal|correction))?`, 'i'));
  if (!match) return { insulin: null, rest: text };

  const insulinType = BASAL_WORDS.test(original) ? 'basal' : /\bcorrection\b/i.test(original) ? 'correction' : 'bolus';
  const brand = original.match(BRANDS)?.[0];
  return {
    insulin: { units: Number(match[1]), insulinType, ...(brand ? { brand: brand[0].toUpperCase() + brand.slice(1).toLowerCase() } : {}) },
    rest: blank(text, match).replace(BRANDS, (word) => ' '.repeat(word.length)),
  };
}

function extractCarbs(text) {
  const match = text.match(new RegExp(`${NUM}\\s*(?:g|grams?)\\b(?:\\s*(?:of\\s+)?carbs?)?`, 'i'))
    ?? text.match(new RegExp(`${NUM}\\s*carbs?\\b`, 'i'));
  return match ? { carbs: Number(match[1]), rest: blank(text, match) } : { carbs: null, rest: text };
}

function mealTypeFor(text, date) {
  const said = text.match(/\b(breakfast|lunch|dinner|supper|snack)\b/i)?.[1].toLowerCase();
  if (said) return MEAL_TYPE_WORDS[said];
  const hour = date.getHours() + date.getMinutes() / 60;
  if (hour >= 4 && hour < 10.5) return 'breakfast';
  if (hour >= 11 && hour < 15) return 'lunch';
  if (hour >= 17 && hour < 21.5) return 'dinner';
  return 'snack';
}

function fragments(text) {
  return text
    .split(/[.,;!\n]|\bthen\b|\band\s+(?=(?:i\s+)?(?:took|bolused|injected|gave|felt|feeling|was|bg|my|went)\b)/i)
    .map((part) => part.replace(/\s+/g, ' ').trim())
    .filter(Boolean);
}

function foodNameFrom(rest, mealType) {
  const part = fragments(rest).find((fragment) => MEAL_TRIGGER.test(fragment) || FOOD_WORDS.test(fragment)) ?? '';
  const name = part
    .replace(/^(?:i\s+)?(?:just\s+)?(?:had|ate|eaten|eating|having|drank)\s+/i, '')
    .replace(/\b(?:for|at|with my|after|before)\s+(?:breakfast|lunch|dinner|supper|a snack|snack)\b/i, '')
    .replace(/\b(?:about|around|roughly|approx(?:imately)?|maybe|of carbs|carbs?)\b|~/gi, '')
    .replace(/^(?:a|an|some)\s+/i, '')
    .replace(/\s+/g, ' ')
    .trim();
  const fallback = mealType[0].toUpperCase() + mealType.slice(1);
  if (!name || Object.hasOwn(MEAL_TYPE_WORDS, name.toLowerCase())) return fallback;
  return name[0].toUpperCase() + name.slice(1);
}

function noteKind(text) {
  if (SYMPTOM_WORDS.test(text)) return 'symptom';
  if (ACTIVITY_WORDS.test(text)) return 'activity';
  return 'life';
}

function noteFrom(original, hasEntries) {
  const cue = (text) => SYMPTOM_WORDS.test(text) || ACTIVITY_WORDS.test(text) || LIFE_WORDS.test(text);
  if (!hasEntries) return { text: original.trim(), kind: noteKind(original) };
  const parts = fragments(original).filter(cue);
  if (parts.length === 0) return null;
  const text = parts.join(', ');
  return { text: text[0].toUpperCase() + text.slice(1), kind: noteKind(text) };
}

// ---- Public API ------------------------------------------------------------

/**
 * @returns {{ kind: 'log'|'ask-carbs'|'week'|'visit'|'refuse'|'unknown', draft?: object }}
 * draft = { occurredAt: ISO string, meal, insulin, glucose, note } (absent parts are null)
 */
export function interpretCheckIn(input, { now = new Date(), unit = 'mg/dL', pending = null } = {}) {
  const original = String(input ?? '').trim().slice(0, 500);
  if (!original) return { kind: 'unknown' };

  // Answering Beta's "how many carbs?" follow-up.
  if (pending?.meal && pending.meal.carbs == null) {
    const answer = original.match(new RegExp(`^\\D{0,14}${NUM}\\s*(?:g|grams?|carbs?)?\\W*$`, 'i'));
    if (answer) return { kind: 'log', draft: { ...pending, meal: { ...pending.meal, carbs: Number(answer[1]) } } };
    if (/^\W*(skip|not sure|no idea|don'?t know|unsure|idk)\b/i.test(original)) {
      const text = `${pending.meal.foodName} (carbs not counted)`;
      return { kind: 'log', draft: { ...pending, meal: null, note: pending.note ?? { text, kind: 'life' } } };
    }
  }

  if (ADVICE_ASK.test(original) && ADVICE_SUBJECT.test(original)) return { kind: 'refuse' };
  if (VISIT_WORDS.test(original) && VISIT_ASK.test(original)) return { kind: 'visit' };
  if (WEEK_ASK.test(original)) return { kind: 'week' };

  const time = extractTime(original, now);
  const sugar = extractGlucose(time.rest, unit);
  const dose = extractInsulin(sugar.rest, original);
  const carbs = extractCarbs(dose.rest);
  const rest = carbs.rest;

  // "walk after dinner" places a moment in the day; it is not a meal to log.
  const mealText = rest.replace(/\b(?:after|before|since|until)\s+(?:breakfast|lunch|dinner|supper)\b/gi, ' ');
  const isMeal = carbs.carbs != null || MEAL_TRIGGER.test(mealText) || FOOD_WORDS.test(mealText);
  const mealType = mealTypeFor(original, time.occurredAt);
  const meal = isMeal ? { foodName: foodNameFrom(rest, mealType), carbs: carbs.carbs, mealType } : null;
  const hasEntries = Boolean(meal || dose.insulin || sugar.glucose);

  if (!hasEntries && QUESTION.test(original)) return { kind: 'unknown' };

  const draft = {
    occurredAt: time.occurredAt.toISOString(),
    meal,
    insulin: dose.insulin,
    glucose: sugar.glucose,
    note: noteFrom(original, hasEntries),
  };
  return { kind: meal && meal.carbs == null ? 'ask-carbs' : 'log', draft };
}

const MEAL_LABEL = { breakfast: 'Breakfast', lunch: 'Lunch', dinner: 'Dinner', snack: 'Snack' };
const INSULIN_LABEL = { bolus: 'Bolus', basal: 'Basal', correction: 'Correction' };
const NOTE_LABEL = { symptom: 'Symptom', activity: 'Activity', life: 'Note' };

/** Rows for the confirmation card and the saved receipt. */
export function describeDraft(draft) {
  const rows = [];
  if (draft.meal) {
    rows.push({ type: 'meal', tag: MEAL_LABEL[draft.meal.mealType], text: draft.meal.foodName, value: `${draft.meal.carbs}g` });
  }
  if (draft.insulin) {
    rows.push({ type: 'insulin', tag: INSULIN_LABEL[draft.insulin.insulinType], text: draft.insulin.brand ?? 'Insulin', value: `${draft.insulin.units}u` });
  }
  if (draft.glucose) {
    rows.push({ type: 'glucose', tag: 'Glucose', text: 'Reading', value: `${draft.glucose.value} ${draft.glucose.unit}` });
  }
  if (draft.note) {
    rows.push({ type: 'note', tag: NOTE_LABEL[draft.note.kind], text: draft.note.text, value: '' });
  }
  return rows;
}
