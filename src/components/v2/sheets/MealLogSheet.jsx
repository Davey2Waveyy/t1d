import { useEffect, useRef, useState } from 'react';
import { useNavigate, useLocation, useSearchParams } from 'react-router-dom';
import Sheet from '../ui/Sheet';
import Field, { inputCls } from '../ui/Field';
import WhenField, { resolveWhen } from '../ui/WhenField';
import MealPhoto from '../ui/MealPhoto';
import { addMeal, getMeals } from '../../../lib/dataService';
import { getMealShortcuts, isStarred, toggleStar } from '../../../lib/mealLibrary';
import { savePhoto, deletePhoto, getPhotoBlob } from '../../../lib/mealPhotos';
import { useOnline } from '../../../hooks/useOnline';
import { tapFeedback } from '../../../lib/native';
import { useAiStatus } from '../../../hooks/useAi';
import { aiEstimateMeal, aiFoodLabels, blobToBase64, buildEstimatePrompt } from '../../../lib/ai';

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

/** Widget/shortcut deep links: ?photo=1 opens on the photo step, ?repeat=last fills in the latest meal. */
export function readMealLink(searchParams) {
  return {
    photoFirst: searchParams.get('photo') === '1',
    repeatLast: searchParams.get('repeat') === 'last',
  };
}

// The latest meal as a starting point for now: same food, carbs and photo, eaten now.
export function repeatPrefill(meal) {
  if (!meal) return null;
  const { food_name, name, carbs, photo_id, photo_path } = meal;
  return { food_name: food_name ?? name, carbs, photo_id: photo_id ?? null, photo_path: photo_path ?? null };
}

function initialForm(prefill = {}) {
  const name = prefill.food_name ?? prefill.name ?? '';
  return {
    food_name: name,
    carbs: prefill.carbs != null ? String(prefill.carbs) : '',
    // A repeated meal takes the type of when it is eaten now, not when it was eaten before.
    meal_type: typeForTime(prefill.logged_at ? new Date(prefill.logged_at) : new Date()),
    photo_id: prefill.photo_id ?? null,
    // Account copy of a repeated meal's photo: shows (and is reused) when this device lost its copy.
    photo_path: prefill.photo_path ?? null,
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
  const [searchParams] = useSearchParams();
  const [{ photoFirst, repeatLast }] = useState(() => readMealLink(searchParams));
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
  const { ready: aiReady } = useAiStatus();
  // { state: 'running' | 'done' | 'none' | 'error', result? }; null when idle
  const [estimate, setEstimate] = useState(null);
  const [carbsEstimated, setCarbsEstimated] = useState(false);
  const formRef = useRef(form);
  formRef.current = form;

  // Photos are stored as soon as they're picked; any this sheet took but didn't save go when it closes.
  useEffect(() => () => {
    for (const id of ownPhotos.current) if (id !== savedPhoto.current) deletePhoto(id);
  }, []);

  useEffect(() => {
    let cancelled = false;
    getMeals(50).then(({ data }) => {
      if (cancelled) return;
      setShortcuts(getMealShortcuts(data ?? []));
      // Only fills an untouched form; the user still checks it and presses Save.
      const last = repeatLast && !prefilled ? repeatPrefill(data?.[0]) : null;
      if (last) setForm((f) => (f.food_name || f.carbs || f.photo_id ? f : initialForm(last)));
    });
    return () => { cancelled = true; };
  }, [repeatLast, prefilled]);

  const close = () => navigate(state?.background ?? '/dashboard');
  const set = (key) => (event) => setForm((f) => ({ ...f, [key]: event.target.value }));

  function applyShortcut(s) {
    setForm((f) => ({ ...f, food_name: s.food_name, carbs: String(s.carbs), meal_type: typeForTime(f.logged_at ? new Date(f.logged_at) : new Date()), photo_id: s.photo_id, photo_path: null, favourite: s.starred }));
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
    setForm((f) => ({ ...f, photo_id: id, photo_path: null }));
    setEstimate(null);
    if (photoFirst && aiReady) runEstimate(id);
  }

  // Photo -> Vision labels -> on-device estimate. Fills nothing until the user taps "Use estimate".
  async function runEstimate(photoId = form.photo_id) {
    setEstimate({ state: 'running' });
    try {
      const blob = await getPhotoBlob(photoId);
      if (!blob) throw new Error('no photo');
      const id = crypto.randomUUID();
      const labels = await aiFoodLabels({ id, imageBase64: await blobToBase64(blob) });
      const result = await aiEstimateMeal({ id, prompt: buildEstimatePrompt(labels, formRef.current.food_name) });
      const empty = result.foodName === 'Unknown' || (!result.carbs && !result.protein && !result.fat);
      if (formRef.current.photo_id !== photoId) return; // photo removed or replaced meanwhile
      setEstimate(empty ? { state: 'none' } : { state: 'done', result });
    } catch {
      if (formRef.current.photo_id === photoId) setEstimate({ state: 'error' });
    }
  }

  function applyEstimate() {
    const r = estimate.result;
    setForm((f) => ({
      ...f,
      food_name: f.food_name.trim() ? f.food_name : r.foodName,
      carbs: String(r.carbs),
      notes: [f.notes.split('\n').filter((l) => !/^\s*AI estimate:/i.test(l)).join('\n').trimEnd(), `AI estimate: ${r.protein} g protein, ${r.fat} g fat`].filter(Boolean).join('\n'),
    }));
    setCarbsEstimated(true);
    setEstimate(null);
  }

  function removePhoto() {
    setEstimate(null);
    if (ownPhotos.current.has(form.photo_id)) deletePhoto(form.photo_id);
    setForm((f) => ({ ...f, photo_id: null, photo_path: null }));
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
      // ponytail: a stored path is reused as-is (uploadPhoto passes it through), so no re-upload.
      ...(form.photo_path || form.photo_id ? { photo_id: form.photo_path ?? form.photo_id } : {}),
    };
    const { error: saveError } = await addMeal(meal);
    setSaving(false);

    if (saveError) {
      setError(saveError.message ?? 'Save failed.');
      return;
    }

    savedPhoto.current = form.photo_id;
    if (form.favourite !== isStarred(meal.food_name)) toggleStar(meal);
    tapFeedback();
    close();
  }

  const photoAlt = form.food_name ? `Photo of ${form.food_name}` : 'Meal photo';
  // A widget can't open the camera itself; the first tap here does. No `capture`, so iOS offers camera or library.
  const photoSection = (
    <div className="flex flex-col gap-xs">
      {!photoFirst && <span className="text-label-caps text-text-secondary">Photo</span>}
      <input
        ref={fileRef}
        type="file"
        accept="image/*"
        className="sr-only"
        tabIndex={-1}
        aria-hidden="true"
        onChange={pickPhoto}
      />
      {form.photo_id || form.photo_path ? (
        <div className="flex flex-wrap items-center gap-sm">
          <MealPhoto photoId={form.photo_id} photoPath={form.photo_path} size={photoFirst ? 96 : 64} alt={photoAlt} />
          <button type="button" onClick={removePhoto} className="h-11 px-md rounded-lg border border-border-subtle text-text-secondary">
            Remove photo
          </button>
          {aiReady && form.photo_id && (
            <button type="button" onClick={() => runEstimate()} disabled={estimate?.state === 'running'} className="h-11 px-md flex items-center gap-xs rounded-lg border border-border-subtle text-text-secondary disabled:opacity-50">
              <span className="material-symbols-outlined text-[20px]" aria-hidden="true">auto_awesome</span>
              Estimate from photo
            </button>
          )}
        </div>
      ) : photoFirst ? (
        <button
          type="button"
          onClick={() => fileRef.current?.click()}
          disabled={photoBusy}
          className="h-14 w-full flex items-center justify-center gap-xs rounded-lg border border-border-default bg-surface-raised text-text-primary font-medium text-body-base disabled:opacity-50"
        >
          <span className="material-symbols-outlined" aria-hidden="true">photo_camera</span>
          {photoBusy ? 'Adding photo...' : 'Take photo'}
        </button>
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
      {estimate?.state === 'running' && (
        <>
          <div className="skeleton h-44 rounded-lg" aria-hidden="true" />
          <span className="sr-only" aria-live="polite">Estimating…</span>
        </>
      )}
      {(estimate?.state === 'none' || estimate?.state === 'error') && (
        <p role="status" className="flex items-start gap-xs text-body-base text-text-secondary">
          <span className="material-symbols-outlined text-[20px] text-glucose-high" aria-hidden="true">info</span>
          {estimate.state === 'none' ? 'Couldn’t recognise food in this photo. Enter it manually.' : 'Couldn’t estimate this photo. Enter it manually.'}
        </p>
      )}
      {estimate?.state === 'done' && (
        <section aria-label="Photo estimate" className="flex flex-col gap-sm rounded-lg border border-border-subtle bg-surface-raised p-sm">
          <div className="flex items-start justify-between gap-sm">
            <p className="min-w-0 flex-1 font-semibold text-text-primary">{estimate.result.foodName}</p>
            <span className={`shrink-0 rounded-full border border-border-subtle px-2 py-0.5 text-[13px] ${estimate.result.confidence === 'low' ? 'text-glucose-high' : 'text-text-secondary'}`}>
              {{ low: 'Low', medium: 'Medium', high: 'High' }[estimate.result.confidence] ?? 'Low'} confidence
            </span>
          </div>
          <dl className="grid grid-cols-3 gap-xs">
            {[['Carbs', estimate.result.carbs], ['Protein', estimate.result.protein], ['Fat', estimate.result.fat]].map(([label, v]) => (
              <div key={label} className="flex flex-col">
                <dt className="text-[13px] text-text-secondary">{label}</dt>
                <dd className="text-[18px] font-semibold tabular-nums text-text-primary">{v}<span className="ml-0.5 text-[13px] font-normal text-text-muted">g</span></dd>
              </div>
            ))}
          </dl>
          {estimate.result.note && <p className="text-[13px] text-text-secondary">{estimate.result.note}</p>}
          <div className="grid grid-cols-2 gap-xs">
            <button type="button" onClick={applyEstimate} className="h-11 rounded-lg bg-primary text-on-primary font-semibold">Use estimate</button>
            <button type="button" onClick={() => setEstimate(null)} className="h-11 rounded-lg border border-border-strong bg-surface-overlay text-text-primary font-medium">Dismiss</button>
          </div>
        </section>
      )}
    </div>
  );

  return (
    <Sheet open onOpenChange={(open) => { if (!open) close(); }} title="Log meal">
      <form onSubmit={submit} className="flex flex-col gap-md font-body" noValidate>
        {photoFirst && photoSection}

        {!prefilled && shortcuts.length > 0 && (
          <div className="flex flex-col gap-xs">
            <span id="meal-shortcuts-label" className="text-label-caps text-text-secondary">Recent & favourites</span>
            <div className="flex gap-xs overflow-x-auto pb-1 snap-x snap-mandatory overscroll-x-contain no-scrollbar" role="group" aria-labelledby="meal-shortcuts-label">
              {shortcuts.map((s) => (
                <button
                  key={s.key}
                  type="button"
                  onClick={() => applyShortcut(s)}
                  aria-label={`Fill in ${s.food_name}, ${s.carbs} g carbs`}
                  className="h-11 shrink-0 snap-start flex items-center gap-xs px-sm rounded-lg border border-border-subtle bg-surface-raised text-text-primary text-body-base active:scale-[0.97] transition-transform"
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
            onChange={(e) => { setCarbsEstimated(false); set('carbs')(e); }}
            aria-describedby={carbsEstimated ? 'carbs-estimated' : undefined}
            className={`${fieldCls} h-14 text-[28px] tabular-nums`}
          />
        </Field>
        {carbsEstimated && (
          <p id="carbs-estimated" className="-mt-sm flex items-center gap-xs text-[13px] text-glucose-high">
            <span className="material-symbols-outlined text-[18px]" aria-hidden="true">warning</span>
            Estimated, check before saving
          </p>
        )}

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

        {!photoFirst && photoSection}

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
