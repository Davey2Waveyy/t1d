// Repeatable meals: starred ("saved") meals plus distinct recent meals, so a usual
// breakfast is one tap to prefill. Prefill only — the log sheet still needs Save.

const GUEST_KEY = 'betatrace_saved_meals'
const listeners = new Set()
let savedKey = GUEST_KEY

const notify = () => { for (const listener of listeners) listener() }

/** Scopes favourites to an account; null (or the offline guest id) uses the guest list. */
export function setMealLibraryUser(userId) {
  const next = userId && userId !== 'guest-uid' ? `${GUEST_KEY}:${userId}` : GUEST_KEY
  if (next === savedKey) return
  savedKey = next
  notify()
}

const keyOf = (name) => String(name ?? '').trim().toLowerCase()

function readSaved() {
  try {
    const parsed = JSON.parse(localStorage.getItem(savedKey) || '[]')
    return Array.isArray(parsed) ? parsed : []
  } catch {
    return []
  }
}

function writeSaved(list) {
  localStorage.setItem(savedKey, JSON.stringify(list))
  notify()
}

export function getSavedMeals() {
  return readSaved()
}

export function isStarred(food_name) {
  const key = keyOf(food_name)
  return key !== '' && readSaved().some((m) => keyOf(m.food_name) === key)
}

/** Stars or unstars by name. Returns the new starred state. */
export function toggleStar(meal) {
  const name = meal?.food_name ?? meal?.name
  const key = keyOf(name)
  if (!key) return false
  const saved = readSaved()
  if (saved.some((m) => keyOf(m.food_name) === key)) {
    writeSaved(saved.filter((m) => keyOf(m.food_name) !== key))
    return false
  }
  writeSaved([
    { food_name: String(name).trim(), carbs: Number(meal.carbs) || 0, meal_type: meal.meal_type ?? 'snack', photo_id: meal.photo_id ?? null },
    ...saved,
  ])
  return true
}

export function subscribeToMealLibrary(listener) {
  listeners.add(listener)
  return () => listeners.delete(listener)
}

/** Starred meals first, then distinct recent meals (newest wins), capped at `limit`. */
export function getMealShortcuts(meals, limit = 6) {
  const seen = new Set()
  const out = []
  const push = (m, starred) => {
    const name = m.food_name ?? m.name
    const key = keyOf(name)
    if (!key || seen.has(key)) return
    seen.add(key)
    out.push({ key, food_name: String(name).trim(), carbs: Number(m.carbs) || 0, meal_type: m.meal_type ?? 'snack', photo_id: m.photo_id ?? null, starred })
  }
  readSaved().forEach((m) => push(m, true))
  ;[...(meals ?? [])]
    .sort((a, b) => new Date(b.logged_at ?? b.created_at) - new Date(a.logged_at ?? a.created_at))
    .forEach((m) => push(m, false))
  return out.slice(0, limit)
}
