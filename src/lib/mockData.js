/**
 * Realistic Mock Data for 'Guest Mode' demo.
 * Generates seven days of glucose, meals, and insulin — timestamps anchored
 * to believable local meal times so the log reads like a real day.
 */

const now = new Date();
const subtractHours = (h) => new Date(now.getTime() - h * 60 * 60 * 1000).toISOString();

// A local wall-clock time `daysAgo` days back (0 = today, 1 = yesterday).
function atTime(daysAgo, hour, minute) {
  const date = new Date(now);
  date.setDate(date.getDate() - daysAgo);
  date.setHours(hour, minute, 0, 0);
  return date.toISOString();
}

// If a "today" slot hasn't happened yet, roll it back a full week so entries
// never sit in the future and never collide with yesterday's slot. (A slot
// later in the day than "now" is still inside the seven-day window.)
function pastTime(daysAgo, hour, minute) {
  const iso = atTime(daysAgo, hour, minute);
  return new Date(iso) > now ? atTime(daysAgo + 7, hour, minute) : iso;
}

const mealTemplates = {
  Breakfast: [
    ['Oats and berries', 46, 7, 58],
    ['Eggs and toast', 31, 8, 12],
    ['Yogurt and granola', 35, 8, 5],
  ],
  Lunch: [
    ['Chicken wrap', 38, 12, 41],
    ['Rice bowl', 62, 13, 4],
    ['Soup and crackers', 44, 12, 52],
  ],
  Dinner: [
    ['Pasta night', 74, 19, 24],
    ['Homemade pizza', 96, 19, 47],
    ['Salmon and potatoes', 52, 18, 56],
  ],
};

export const mockMeals = Array.from({ length: 7 }, (_, day) => {
  return Object.entries(mealTemplates).map(([mealType, templates], mealIndex) => {
    const [name, carbs, hour, minute] = templates[day % templates.length];
    return {
      id: `m-${day}-${mealIndex}`,
      logged_at: pastTime(day, hour, minute),
      name,
      carbs,
      meal_type: mealType,
    };
  });
}).flat();

// Dinners followed by a logged walk. The glucose series below gives those
// nights a smaller rise, so the demo has one real "lived detail explains the
// numbers" pattern to find. Synthetic, like everything else in this file.
const WALK_DINNER_IDS = new Set(['m-3-2', 'm-4-2']);

function minutesAfter(iso, minutes) {
  return new Date(new Date(iso).getTime() + minutes * 60 * 1000).toISOString();
}

function mealTime(id) {
  return mockMeals.find((meal) => meal.id === id).logged_at;
}

export const mockNotes = [
  { id: 'n-walk-3', logged_at: minutesAfter(mealTime('m-3-2'), 35), text: '20 min walk after dinner', kind: 'activity' },
  { id: 'n-walk-4', logged_at: minutesAfter(mealTime('m-4-2'), 30), text: 'Walked the dog after dinner', kind: 'activity' },
  { id: 'n-shaky', logged_at: atTime(2, 22, 40), text: 'Felt a bit shaky before bed', kind: 'symptom' },
  { id: 'n-sleep', logged_at: atTime(5, 7, 5), text: 'Slept badly, up around 3am', kind: 'life' },
  { id: 'n-stress', logged_at: atTime(1, 16, 20), text: 'Stressful afternoon, deadline at work', kind: 'life' },
].map((note) => ({ ...note, user_id: 'guest-uid' }));

function seededNoise(index) {
  return Math.sin(index * 12.9898) * 7 + Math.sin(index * 4.73) * 4;
}

// Post-meal response: nothing before the meal, peak about 70 minutes after,
// then a slow return. Rise scales with the carbs actually logged for that meal.
const PEAK_HOURS = 1.2;
const RISE_PER_GRAM = 0.95;
const mealEffects = mockMeals.map((meal) => ({
  at: new Date(meal.logged_at).getTime(),
  rise: meal.carbs * RISE_PER_GRAM * (WALK_DINNER_IDS.has(meal.id) ? 0.5 : 1),
}));

function mealEffectAt(timestamp) {
  return mealEffects.reduce((sum, meal) => {
    const hours = (timestamp - meal.at) / 3600000;
    if (hours <= 0 || hours > 8) return sum;
    return sum + meal.rise * (hours / PEAK_HOURS) * Math.exp(1 - hours / PEAK_HOURS);
  }, 0);
}

export const mockGlucoseReadings = Array.from({ length: 7 * 24 * 6 }, (_, i) => {
  const time = subtractHours(i / 6);
  const date = new Date(time);
  const hour = date.getHours() + date.getMinutes() / 60;
  const overnightDrift = hour < 5 ? -8 + hour * 2 : 0;
  const morningRise = Math.max(0, 18 - Math.abs(hour - 6.7) * 9);
  const circadian = Math.sin((hour - 4) / 24 * Math.PI * 2) * 10;
  const value = Math.round(104 + overnightDrift + morningRise + circadian + mealEffectAt(date.getTime()) + seededNoise(i));

  return {
    id: `mock-g-${i}`,
    recorded_at: time,
    value: Math.max(50, Math.min(350, value)),
    user_id: 'guest-uid'
  };
}).reverse();

export const mockDoses = [
  { id: 'd1', logged_at: pastTime(0, 7, 52), units: 4.5, insulin_type: 'Bolus', brand: 'Humalog' },
  { id: 'd2', logged_at: pastTime(1, 19, 12), units: 7.5, insulin_type: 'Bolus', brand: 'Humalog' },
  { id: 'd3', logged_at: pastTime(1, 12, 35), units: 3.0, insulin_type: 'Bolus', brand: 'Humalog' },
  { id: 'd4', logged_at: pastTime(1, 22, 0), units: 22.0, insulin_type: 'Basal', brand: 'Lantus' },
  { id: 'd5', logged_at: pastTime(2, 19, 39), units: 9.5, insulin_type: 'Bolus', brand: 'Humalog' },
];

export const mockSettings = {
  user_id: 'guest-uid',
  timezone: 'America/New_York',
  glucoseUnit: 'mg/dL',
  targetGlucose: 110,
  lowThreshold: 70,
  highThreshold: 180,
  darkMode: true,
  icr_breakfast: 10,
  icr_lunch: 12,
  icr_dinner: 10,
  icr_snack: 15,
  isf: 40,
};
