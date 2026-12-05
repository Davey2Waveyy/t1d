// Meal photos stay on this device: downscaled JPEG Blobs in IndexedDB.
// Every function returns null / does nothing where IndexedDB is missing.

const DB_NAME = 'betatrace-photos'
const STORE = 'photos'
const MAX_EDGE = 1024

let dbPromise = null

function openDb() {
  if (typeof indexedDB === 'undefined') return Promise.resolve(null)
  if (!dbPromise) {
    dbPromise = new Promise((resolve) => {
      const req = indexedDB.open(DB_NAME, 1)
      req.onupgradeneeded = () => req.result.createObjectStore(STORE)
      req.onsuccess = () => resolve(req.result)
      req.onerror = () => resolve(null)
    })
  }
  return dbPromise
}

async function run(mode, fn) {
  const db = await openDb()
  if (!db) return null
  return new Promise((resolve) => {
    let req
    try {
      req = fn(db.transaction(STORE, mode).objectStore(STORE))
    } catch {
      return resolve(null) // database closed or deleted (e.g. site data cleared in another tab)
    }
    req.onsuccess = () => resolve(req.result ?? null)
    req.onerror = () => resolve(null)
  })
}

async function downscale(file) {
  const bitmap = await createImageBitmap(file)
  const scale = Math.min(1, MAX_EDGE / Math.max(bitmap.width, bitmap.height))
  const canvas = document.createElement('canvas')
  canvas.width = Math.round(bitmap.width * scale)
  canvas.height = Math.round(bitmap.height * scale)
  canvas.getContext('2d').drawImage(bitmap, 0, 0, canvas.width, canvas.height)
  bitmap.close?.()
  return new Promise((resolve) => canvas.toBlob(resolve, 'image/jpeg', 0.8))
}

/** Stores a downscaled copy of the image; returns its photo_id, or null on failure. */
export async function savePhoto(file) {
  if (!file || typeof indexedDB === 'undefined') return null
  try {
    const blob = await downscale(file)
    if (!blob) return null
    const id = `photo-${crypto.randomUUID?.() ?? `${Date.now()}-${Math.random().toString(36).slice(2)}`}`
    const ok = await run('readwrite', (store) => store.put(blob, id))
    return ok == null ? null : id
  } catch {
    return null
  }
}

export async function getPhotoUrl(photo_id) {
  if (!photo_id) return null
  const blob = await run('readonly', (store) => store.get(photo_id))
  return blob ? URL.createObjectURL(blob) : null
}

export async function deletePhoto(photo_id) {
  if (!photo_id) return
  await run('readwrite', (store) => store.delete(photo_id))
}
