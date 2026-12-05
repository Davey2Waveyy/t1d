import { useEffect, useRef, useState } from 'react';
import { useNavigate, useLocation } from 'react-router-dom';
import Sheet from '../ui/Sheet';
import Field, { inputCls } from '../ui/Field';
import WhenField, { resolveWhen } from '../ui/WhenField';
import MealPhoto from '../ui/MealPhoto';
import { addMeal, getMeals } from '../../../lib/dataService';
import { getMealShortcuts, isStarred, toggleStar } from '../../../lib/mealLibrary';
import { savePhoto, deletePhoto } from '../../../lib/mealPhotos';
import { useOnline } from '../../../hooks/useOnline';

const TYPES = ['breakfast', 'lunch', 'dinner', 'snack'];
const fieldCls = inputCls.replace('font-mono', 'font-body');
const chip = (active) =>
  `h-11 px-sm rounded-lg border font-body text-body-base capitalize whitespace-nowrap ${active ? 'border-transparent bg-primary text-on-primary' : 'border-border-default bg-surface-raised text-text-secondary'}`;

export function typeForTime(date = new Date()) {
  const minutes = date.getHours() * 60 + date.getMinutes();
  if (minutes < 10 * 60 + 30) return 'breakfast';
  if (minutes < 15 * 60) return 'lunch';
  if (minutes < 21 * 60) return 'dinner';
  return 'snack';
}

function initialForm(prefill = {}) {
  const name = prefill.food_name ?? prefill.name ?? '';
  return {
    food_name: name,
    carbs: prefill.carbs != null ? String(prefill.carbs) : '',
    // A repeated meal takes the type of when it is eaten now, not when it was eaten before.
    meal_type: typeForTime(prefill.logged_at ? new Date(prefill.logged_at) : new Date()),
    photo_id: prefill.photo_id ?? null,
    notes: prefill.notes ?? '',
    logged_at: prefill.logged_at ?? null,
    favourite: isStarred(name),
  };
}

function validate(form) {
  if (!form.food_name.trim()) return 'Add what you ate.';
  const carbs = Number(form.carbs);
  if (form.carbs.trim() === '' || !Number.isFinite(carbs)) return 'Enter the carbs in grams.';
  if (carbs < 0 || carbs > 500) return 'Carbs must be between 0 and 500 g.';
  return null;
}

export default function MealLogSheet() {
  const navigate = useNavigate();
  const { state } = useLocation();
  const [form, setForm] = useState(() => initialForm(state?.prefill));
  const [shortcuts, setShortcuts] = useState([]);
  const [saving, setSaving] = useState(false);
  const [photoBusy, setPhotoBusy] = useState(false);
  const [error, setError] = useState(null);
  const fileRef = useRef(null);
  // Photos taken in this sheet; a photo from a shortcut is shared and must not be deleted here.
  const ownPhotos = useRef(new Set());
  const savedPhoto = useRef(null);
  const online = useOnline();
  const prefilled = Boolean(state?.prefill);

  // Photos are stored as soon as they're picked; any this sheet took but didn't save go when it closes.
  useEffect(() => () => {
    for (const id of ownPhotos.current) if (id !== savedPhoto.current) deletePhoto(id);
  }, []);

  useEffect(() => {
    let cancelled = false;
    getMeals(50).then(({ data }) => {
      if (!cancelled) setShortcuts(getMealShortcuts(data ?? []));
    });
    return () => { cancelled = true; };
  }, []);

  const close = () => navigate(state?.background ?? '/dashboard');
  const set = (key) => (event) => setForm((f) => ({ ...f, [key]: event.target.value }));

  function applyShortcut(s) {
    setForm((f) => ({ ...f, food_name: s.food_name, carbs: String(s.carbs), meal_type: typeForTime(f.logged_at ? new Date(f.logged_at) : new Date()), photo_id: s.photo_id, favourite: s.starred }));
    setError(null);
  }

  async function pickPhoto(event) {
    const file = event.target.files?.[0];
    event.target.value = '';
    if (!file) return;
    setPhotoBusy(true);
    const id = await savePhoto(file);
    setPhotoBusy(false);
    if (!id) {
      setError("That photo couldn't be saved on this device.");
      return;
    }
    ownPhotos.current.add(id);
    setForm((f) => ({ ...f, photo_id: id }));
  }

  function removePhoto() {
    if (ownPhotos.current.has(form.photo_id)) deletePhoto(form.photo_id);
    setForm((f) => ({ ...f, photo_id: null }));
  }

  async function submit(event) {
    event.preventDefault();
    if (!online) return;
    const problem = validate(form);
    if (problem) {
      setError(problem);
      return;
    }
    setSaving(true);
    setError(null);
    const meal = {
      food_name: form.food_name.trim(),
      carbs: Number(form.carbs),
      meal_type: form.meal_type,
      notes: form.notes.trim() || null,
      logged_at: resolveWhen(form.logged_at),
      ...(form.photo_id ? { photo_id: form.photo_id } : {}),
    };
    const { error: saveError } = await addMeal(meal);
    setSaving(false);

    if (saveError) {
      setError(saveError.message ?? 'Save failed.');
      return;
    }

    savedPhoto.current = form.photo_id;
    if (form.favourite !== isStarred(meal.food_name)) toggleStar(meal);
    close();
  }

  return (
    <Sheet open onOpenChange={(open) => { if (!open) close(); }} title="Log meal">
      <form onSubmit={submit} className="flex flex-col gap-md font-body" noValidate>
        {!prefilled && shortcuts.length > 0 && (
          <div className="flex flex-col gap-xs">
            <span id="meal-shortcuts-label" className="text-label-caps text-text-secondary">Recent & favourites</span>
            <div className="flex gap-xs overflow-x-auto pb-1" role="group" aria-labelledby="meal-shortcuts-label">
              {shortcuts.map((s) => (
                <button
                  key={s.key}
                  type="button"
                  onClick={() => applyShortcut(s)}
                  aria-label={`Fill in ${s.food_name}, ${s.carbs} g carbs`}
                  className="h-11 shrink-0 flex items-center gap-xs px-sm rounded-lg border border-border-subtle bg-surface-raised text-text-primary text-body-base"
                >
                  {s.starred && <span className="material-symbols-outlined icon-fill text-[18px] text-text-secondary" aria-hidden="true">star</span>}
                  <span className="max-w-[10rem] truncate">{s.food_name}</span>
                  <span className="text-text-muted tabular-nums">{s.carbs} g</span>
                </button>
              ))}
            </div>
          </div>
        )}

        <Field label="What did you eat?">
          <input type="text" value={form.food_name} onChange={set('food_name')} placeholder="e.g. Oatmeal and berries" className={fieldCls} />
        </Field>
        <Field label="Carbs" unit="g">
          <input
            type="number"
            inputMode="decimal"
            min="0"
            max="500"
            value={form.carbs}
            onChange={set('carbs')}
            className={`${fieldCls} h-14 text-[28px] tabular-nums`}
          />
        </Field>

        <div className="flex flex-col gap-xs">
          <span id="meal-type-label" className="text-label-caps text-text-secondary">Type</span>
          <div className="grid grid-cols-4 gap-xs" role="group" aria-labelledby="meal-type-label">
            {TYPES.map((type) => (
              <button
                type="button"
                key={type}
                aria-pressed={form.meal_type === type}
                onClick={() => setForm((f) => ({ ...f, meal_type: type }))}
                className={chip(form.meal_type === type)}
              >
                {type}
              </button>
            ))}
          </div>
        </div>

        <div className="flex flex-col gap-xs">
          <span className="text-label-caps text-text-secondary">Photo</span>
          <input ref={fileRef} type="file" accept="image/*" className="sr-only" tabIndex={-1} aria-hidden="true" onChange={pickPhoto} />
          {form.photo_id ? (
            <div className="flex items-center gap-sm">
              <MealPhoto photoId={form.photo_id} size={64} alt={form.food_name ? `Photo of ${form.food_name}` : 'Meal photo'} />
              <button type="button" onClick={removePhoto} className="h-11 px-md rounded-lg border border-border-subtle text-text-secondary">
                Remove photo
              </button>
            </div>
          ) : (
            <button
              type="button"
              onClick={() => fileRef.current?.click()}
              disabled={photoBusy}
              className="h-11 flex items-center justify-center gap-xs rounded-lg border border-border-subtle bg-surface-raised text-text-primary disabled:opacity-50"
            >
              <span className="material-symbols-outlined" aria-hidden="true">photo_camera</span>
              {photoBusy ? 'Adding photo...' : 'Add photo'}
            </button>
          )}
        </div>

        <WhenField value={form.logged_at} onChange={(value) => setForm((f) => ({ ...f, logged_at: value }))} />

        <Field label="Note">
          <textarea
            value={form.notes}
            onChange={set('notes')}
            rows={2}
            placeholder="Timing, symptoms, activity, or anything worth remembering"
            className={`${fieldCls} resize-none leading-relaxed`}
          />
        </Field>

        <label className="flex items-center gap-sm min-h-11 text-text-primary">
          <input
            type="checkbox"
            checked={form.favourite}
            onChange={(e) => setForm((f) => ({ ...f, favourite: e.target.checked }))}
            className="w-5 h-5 accent-current"
          />
          Add to favourites
        </label>

        {/* Save stays in view, so a repeated meal is chip -> Save without scrolling */}
        <div className="sticky bottom-0 -mx-md px-md py-sm bg-surface-base border-t border-border-subtle flex flex-col gap-xs">
          {!online && <p className="text-glucose-high text-body-base">You're offline - reconnect to save this meal.</p>}
          {error && <p role="alert" className="text-glucose-low text-body-base">{error}</p>}
          <button type="submit" disabled={!online || saving} className="h-11 bg-primary text-on-primary rounded-lg font-medium disabled:opacity-50">
            {!online ? 'Offline - try later' : (saving ? 'Saving...' : 'Save meal')}
          </button>
        </div>
      </form>
    </Sheet>
  );
}
