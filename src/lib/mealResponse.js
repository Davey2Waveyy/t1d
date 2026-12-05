// How glucose moved after a meal. Values stay in mg/dL; convert for display.

const MIN = 60000
const BEFORE = 10 * MIN
const AFTER = 120 * MIN
const START_TOLERANCE = 15 * MIN
const MIN_AFTER = 30 * MIN

const timeOf = (value) => new Date(value).getTime()

/**
 * Glucose response from meal time -10 min to +2 h.
 * Needs a reading within 15 min of the meal, at least 3 readings, and readings reaching 30 min after it, else null.
 * Returns { start, peak, rise, minutesToPeak } (minutes counted from meal time).
 */
export function mealResponse(meal, glucoseReadings) {
  const t0 = timeOf(meal?.logged_at ?? meal?.created_at)
  if (!Number.isFinite(t0)) return null

  const window = (glucoseReadings ?? [])
    .map((r) => ({ t: timeOf(r.recorded_at), v: Number(r.value) }))
    .filter((r) => Number.isFinite(r.t) && Number.isFinite(r.v) && r.t >= t0 - BEFORE && r.t <= t0 + AFTER)
    .sort((a, b) => a.t - b.t)
  if (window.length < 3) return null
  // Too early to say anything: wait for 30 min of readings after the meal.
  if (window[window.length - 1].t < t0 + MIN_AFTER) return null

  const startReading = window.reduce((best, r) => (Math.abs(r.t - t0) < Math.abs(best.t - t0) ? r : best))
  if (Math.abs(startReading.t - t0) > START_TOLERANCE) return null

  const peakReading = window
    .filter((r) => r.t >= startReading.t)
    .reduce((best, r) => (r.v > best.v ? r : best))

  return {
    start: startReading.v,
    peak: peakReading.v,
    rise: peakReading.v - startReading.v,
    minutesToPeak: Math.max(0, Math.round((peakReading.t - t0) / MIN)),
  }
}
