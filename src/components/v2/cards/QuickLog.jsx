import { useEffect, useReducer } from 'react';
import { useLocation, useNavigate } from 'react-router-dom';
import { getMealShortcuts, subscribeToMealLibrary } from '../../../lib/mealLibrary';

const buttonCls = 'bg-surface-raised border border-border-subtle rounded-lg text-text-primary font-body hover:border-border-default active:scale-[0.97] transition-transform focus-visible:outline focus-visible:outline-2 focus-visible:outline-primary';

// One-tap meal shortcuts (the Log button in the bottom bar covers new entries). Shortcuts only prefill the meal sheet; the user still presses Save.
export default function QuickLog({ meals = [] }) {
  const navigate = useNavigate();
  const { pathname } = useLocation();
  const [, refresh] = useReducer((n) => n + 1, 0);
  useEffect(() => subscribeToMealLibrary(refresh), []);

  const shortcuts = getMealShortcuts(meals, 6);
  const open = (path, prefill) => navigate(path, { state: { background: pathname, prefill } });

  if (shortcuts.length === 0) return null;

  return (
    <section aria-labelledby="quicklog-title" className="flex flex-col gap-sm">
      <h2 id="quicklog-title" className="font-body text-body-base font-semibold text-text-primary">Log again</h2>
      {(
        <ul aria-label="Meal shortcuts" className="flex gap-sm overflow-x-auto -mx-md px-md pb-1 snap-x snap-mandatory overscroll-x-contain no-scrollbar">
          {shortcuts.map((meal) => (
            <li key={meal.key} className="shrink-0 snap-start">
              <button
                type="button"
                aria-label={`Log ${meal.food_name}, ${meal.carbs} g carbs${meal.starred ? ', favourite' : ''}`}
                onClick={() => open('/dashboard/meals/log', {
                  food_name: meal.food_name,
                  carbs: meal.carbs,
                  meal_type: meal.meal_type,
                  photo_id: meal.photo_id ?? null,
                })}
                className={`${buttonCls} h-11 px-3 inline-flex items-center gap-1.5 text-body-base max-w-[220px]`}
              >
                {meal.starred && <span className="material-symbols-outlined text-[16px] text-text-secondary" aria-hidden="true">star</span>}
                <span className="truncate">{meal.food_name}</span>
                <span className="text-text-muted tabular-nums">{meal.carbs} g</span>
              </button>
            </li>
          ))}
        </ul>
      )}
    </section>
  );
}
