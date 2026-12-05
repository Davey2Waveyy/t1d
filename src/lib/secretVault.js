// Keeps a secret (the remembered Dexcom password) encrypted at rest.
//
// The browser generates an AES-GCM key marked non-extractable and stores it in IndexedDB, so its bytes can
// never be read out, not even by this app. localStorage only ever holds ciphertext. That keeps the password out
// of storage dumps, backups and anything that reads localStorage. Code running inside this page could still ask
// the key to decrypt; no browser storage can prevent that.

const DB = 'betatrace-vault'
const STORE = 'keys'
const KEY_ID = 'dexcom-login'
let memoryKey = null
// Key reads, creations and deletes run one at a time, so a disconnect's delete can't land after a new key
// is stored, and two first uses can't each create a key.
let queue = Promise.resolve()
function serial(fn) {
  const run = queue.then(fn)
  queue = run.catch(() => {})
  return run
}

const generate = () => crypto.subtle.generateKey({ name: 'AES-GCM', length: 256 }, false, ['encrypt', 'decrypt'])
const b64 = (buf) => btoa(String.fromCharCode(...new Uint8Array(buf)))
const unb64 = (s) => Uint8Array.from(atob(s), (c) => c.charCodeAt(0))

function withStore(mode, fn) {
  return new Promise((resolve, reject) => {
    const open = indexedDB.open(DB, 1)
    open.onupgradeneeded = () => open.result.createObjectStore(STORE)
    open.onerror = () => reject(open.error)
    open.onsuccess = () => {
      const db = open.result
      const tx = db.transaction(STORE, mode)
      const req = fn(tx.objectStore(STORE))
      tx.oncomplete = () => { db.close(); resolve(req.result) }
      tx.onerror = () => { db.close(); reject(tx.error) }
    }
  })
}

function getKey() {
  return serial(loadOrCreateKey)
}

async function loadOrCreateKey() {
  // ponytail: no IndexedDB (tests, locked-down browsers) means the key lives for this page load only;
  // the user just types the password again next visit.
  if (typeof indexedDB === 'undefined') return (memoryKey ??= await generate())
  const existing = await withStore('readonly', (s) => s.get(KEY_ID))
  if (existing) return existing
  const key = await generate()
  await withStore('readwrite', (s) => s.put(key, KEY_ID))
  return key
}

export const canSeal = () => Boolean(globalThis.crypto?.subtle)

export async function seal(text) {
  const iv = crypto.getRandomValues(new Uint8Array(12))
  const data = await crypto.subtle.encrypt({ name: 'AES-GCM', iv }, await getKey(), new TextEncoder().encode(text))
  return { iv: b64(iv), data: b64(data) }
}

/** Returns the secret, or null if it can't be opened (key gone, data tampered with). */
export async function unseal(sealed) {
  try {
    const plain = await crypto.subtle.decrypt({ name: 'AES-GCM', iv: unb64(sealed.iv) }, await getKey(), unb64(sealed.data))
    return new TextDecoder().decode(plain)
  } catch {
    return null
  }
}

/** Destroys the key, so any ciphertext left anywhere is unreadable. */
export function forgetKey() {
  return serial(async () => {
    memoryKey = null
    if (typeof indexedDB !== 'undefined') await withStore('readwrite', (s) => s.delete(KEY_ID)).catch(() => {})
  })
}
