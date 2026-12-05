// Meal photos: downscaled JPEG Blobs in IndexedDB on this device. Signed-in users also get a copy in
// the private Supabase Storage bucket 'meal-photos' at '<userId>/<photoId>.jpg' (see dataService.addMeal).
// A photo_id with a '/' is such a remote path; anything else is a local IndexedDB key.
// Every function returns null / does nothing where IndexedDB or Supabase is missing.

import { supabase } from './supabase'

export const PHOTO_BUCKET = 'meal-photos'
export const isRemotePhotoPath = (id) => typeof id === 'string' && id.includes('/')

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

export async function getPhotoBlob(photo_id) {
  if (!photo_id || isRemotePhotoPath(photo_id)) return null
  return run('readonly', (store) => store.get(photo_id))
}

// ponytail: session-only signed URL cache, refetched ~5 min before the 1 h expiry.
const signedUrls = new Map()
export const clearSignedUrlCache = () => signedUrls.clear()
const SIGNED_URL_SECONDS = 3600

async function getSignedUrl(path) {
  const cached = signedUrls.get(path)
  if (cached && cached.expires > Date.now()) return cached.url
  if (!supabase) return null
  try {
    const { data, error } = await supabase.storage.from(PHOTO_BUCKET).createSignedUrl(path, SIGNED_URL_SECONDS)
    if (error || !data?.signedUrl) return null
    signedUrls.set(path, { url: data.signedUrl, expires: Date.now() + (SIGNED_URL_SECONDS - 300) * 1000 })
    return data.signedUrl
  } catch {
    return null
  }
}

/**
 * URL for a meal photo: the on-device copy first (a blob: URL the caller revokes), else a short-lived
 * signed URL for the account copy. `photo_path` is the remote fallback when photo_id is a local key.
 */
export async function getPhotoUrl(photo_id, photo_path = null) {
  const remote = isRemotePhotoPath(photo_id) ? photo_id : photo_path
  const blob = await getPhotoBlob(photo_id)
  if (blob) return URL.createObjectURL(blob)
  return remote ? getSignedUrl(remote) : null
}

/** Uploads the on-device photo to the user's folder; returns the storage path, or null on any failure. */
export async function uploadPhoto(userId, photo_id) {
  if (!supabase || !userId || !photo_id) return null
  if (isRemotePhotoPath(photo_id)) return photo_id // already in the account (a repeated meal)
  try {
    const blob = await getPhotoBlob(photo_id)
    if (!blob) return null
    const path = `${userId}/${photo_id}.jpg`
    // No upsert (that would need an UPDATE policy); the same photo re-logged is already there.
    const { error } = await supabase.storage.from(PHOTO_BUCKET).upload(path, blob, { contentType: 'image/jpeg' })
    if (!error || /exist|duplicate/i.test(error.message ?? '')) return path
    return null
  } catch {
    return null
  }
}

export async function deleteRemotePhoto(path) {
  if (!supabase || !path) return
  signedUrls.delete(path)
  try {
    await supabase.storage.from(PHOTO_BUCKET).remove([path])
  } catch {
    // ponytail: an orphaned object only costs storage; the meal row is already gone.
  }
}

export async function deletePhoto(photo_id) {
  if (!photo_id || isRemotePhotoPath(photo_id)) return
  await run('readwrite', (store) => store.delete(photo_id))
}
