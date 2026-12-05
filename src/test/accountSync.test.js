import { describe, it, expect, beforeEach, vi } from 'vitest';

const state = vi.hoisted(() => ({ user: null, results: [], calls: [], dexcom: [], connected: false }));

// Chainable PostgREST stand-in: every call is recorded; awaiting the chain returns the next queued result.
function builder(table) {
  const call = { table, ops: [] };
  state.calls.push(call);
  const chain = new Proxy({}, {
    get(_, prop) {
      if (prop === 'then') {
        const result = state.results.shift() ?? { data: null, error: null };
        return (resolve) => resolve(result);
      }
      return (...args) => { call.ops.push([prop, ...args]); return chain; };
    },
  });
  return chain;
}

vi.mock('../lib/supabase', () => ({
  supabase: {
    auth: { getUser: async () => ({ data: { user: state.user } }) },
    from: (table) => builder(table),
    storage: {
      from: () => ({
        upload: async (path) => { state.calls.push({ upload: path }); return { error: null }; },
        remove: async (paths) => { state.calls.push({ remove: paths }); return { error: null }; },
        createSignedUrl: async () => ({ data: { signedUrl: 'https://signed' }, error: null }),
      }),
    },
  },
}));

vi.mock('../lib/mealPhotos', async (orig) => ({
  ...(await orig()),
  uploadPhoto: async (userId, id) => `${userId}/${id}.jpg`,
}));

vi.mock('../lib/dexcomShare', async (orig) => ({
  ...(await orig()),
  isDexcomConnected: () => state.connected,
  getDexcomGlucose: () => state.dexcom,
}));

const { addMeal, getGlucoseReadings, getAllGlucoseReadings, deleteGlucoseReading, addGlucoseReading, getDemoSnapshot,
  addInsulinDose, deleteInsulinDose, subscribeToDemoDataChanges } =
  await import('../lib/dataService');

const ago = (min) => new Date(Date.now() - min * 60000).toISOString();

beforeEach(() => {
  localStorage.clear();
  Object.assign(state, { user: null, results: [], calls: [], dexcom: [], connected: false });
});

describe('deleteGlucoseReading (guest)', () => {
  it('removes a locally logged reading and refuses Dexcom ids', async () => {
    const { data } = await addGlucoseReading({ value: 111 });
    expect(getDemoSnapshot().glucose.some((r) => r.id === data.id)).toBe(true);
    expect((await deleteGlucoseReading(data.id)).error).toBeNull();
    expect(getDemoSnapshot().glucose.some((r) => r.id === data.id)).toBe(false);
    expect((await deleteGlucoseReading(data.id)).error).toBeTruthy();
    expect((await deleteGlucoseReading('dexcom-123')).error).toBeTruthy();
  });

  it('signed in: errors when no row was deleted', async () => {
    state.user = { id: 'u1' };
    state.results = [{ data: [], error: null }];
    expect((await deleteGlucoseReading('abc')).error).toBeTruthy();
    state.results = [{ data: [{ id: 'abc' }], error: null }];
    expect((await deleteGlucoseReading('abc')).error).toBeNull();
  });
});

describe('signed-in glucose + on-device Dexcom', () => {
  it('merges, dedupes by time, keeps the window and sort order', async () => {
    state.user = { id: 'u1' };
    state.connected = true;
    const shared = ago(10);
    state.dexcom = [
      { id: 'dexcom-a', value: 150, recorded_at: ago(5) },
      { id: 'dexcom-b', value: 140, recorded_at: shared },
      { id: 'dexcom-old', value: 90, recorded_at: ago(60 * 30) },
    ];
    const account = [{ id: 'acc-1', value: 120, recorded_at: ago(20) }, { id: 'acc-2', value: 141, recorded_at: shared }];

    state.results = [{ data: account, error: null }];
    const { data: day } = await getGlucoseReadings(24);
    expect(day.map((r) => r.id)).toEqual(['acc-1', 'acc-2', 'dexcom-a']);

    state.results = [{ data: [...account].reverse(), error: null }];
    const { data: all } = await getAllGlucoseReadings(3);
    expect(all.map((r) => r.id)).toEqual(['dexcom-a', 'acc-2', 'acc-1']);
  });

  it('leaves account rows alone when Dexcom is not connected', async () => {
    state.user = { id: 'u1' };
    state.dexcom = [{ id: 'dexcom-a', value: 150, recorded_at: ago(5) }];
    state.results = [{ data: [{ id: 'acc-1', value: 120, recorded_at: ago(20) }], error: null }];
    expect((await getGlucoseReadings(24)).data.map((r) => r.id)).toEqual(['acc-1']);
  });
});

describe('addMeal (signed in) photo fallback', () => {
  it('retries without photo_path when the column is missing and keeps the photo on-device', async () => {
    state.user = { id: 'u1' };
    state.results = [
      { data: null, error: { code: '42703', message: 'column "photo_path" does not exist' } },
      { data: { id: 'm1', food_name: 'Toast', carbs: 31 }, error: null }, // retry insert
    ];
    const { data, error } = await addMeal({ food_name: 'Toast', carbs: 30.6, photo_id: 'photo-1' });

    expect(error).toBeNull();
    expect(data).toMatchObject({ id: 'm1', photo_id: 'photo-1', photo_path: null });
    const inserts = state.calls.filter((c) => c.table === 'meals' && c.ops[0]?.[0] === 'insert').map((c) => c.ops[0][1]);
    expect(inserts[0]).toMatchObject({ photo_path: 'u1/photo-1.jpg', carbs: 31, user_id: 'u1' });
    expect(inserts[1]).not.toHaveProperty('photo_path');
    expect(inserts[1].carbs).toBe(31);
    expect(JSON.parse(localStorage.getItem('betatrace_meal_photos'))).toEqual({ m1: 'photo-1' });
    // Orphan check never queries the missing column; the unused upload is removed.
    expect(state.calls.some((c) => c.ops?.some(([op, col]) => op === 'eq' && col === 'photo_path'))).toBe(false);
    expect(state.calls).toContainEqual({ remove: ['u1/photo-1.jpg'] });
  });

  it('stores photo_path when the column exists', async () => {
    state.user = { id: 'u1' };
    state.results = [{ data: { id: 'm2', photo_path: 'u1/photo-2.jpg' }, error: null }];
    const { data } = await addMeal({ food_name: 'Rice', carbs: 45, photo_id: 'photo-2' });
    expect(data.photo_path).toBe('u1/photo-2.jpg');
  });
});

describe('deleteInsulinDose', () => {
  it('guest: removes a logged dose, errors when missing, notifies lists', async () => {
    const { data } = await addInsulinDose({ units: 3, insulin_type: 'bolus' });
    const events = [];
    const off = subscribeToDemoDataChanges((e) => events.push(e));
    expect((await deleteInsulinDose(data.id)).error).toBeNull();
    expect(getDemoSnapshot().insulin.some((d) => d.id === data.id)).toBe(false);
    expect((await deleteInsulinDose(data.id)).error).toBeTruthy();
    off();
    expect(events.filter((e) => e.type === 'delete')).toHaveLength(1);
  });

  it('signed in: errors on 0 rows, notifies on success', async () => {
    state.user = { id: 'u1' };
    const events = [];
    const off = subscribeToDemoDataChanges((e) => events.push(e));
    state.results = [{ data: [], error: null }];
    expect((await deleteInsulinDose('d1')).error).toBeTruthy();
    state.results = [{ data: [{ id: 'd1' }], error: null }];
    expect((await deleteInsulinDose('d1')).error).toBeNull();
    off();
    expect(events.filter((e) => e.type === 'delete')).toHaveLength(1);
  });
});
