import { useLocation, useNavigate } from 'react-router-dom';
import Sheet from '../ui/Sheet';
import { tapFeedback } from '../../../lib/native';

const actions = [
  { to: '/dashboard/glucose/log', icon: 'water_drop', label: 'Glucose', description: 'Fingerstick or meter reading' },
  { to: '/dashboard/meals/log', icon: 'restaurant', label: 'Meal', description: 'Carbs, photo, and timing' },
  { to: '/dashboard/insulin/log', icon: 'vaccines', label: 'Insulin', description: 'Bolus, basal, or correction' },
];

export default function LogActionSheet({ open, onOpenChange }) {
  const navigate = useNavigate();
  const location = useLocation();

  const choose = (to) => {
    tapFeedback();
    onOpenChange(false);
    navigate(to, { state: { background: location.pathname } });
  };

  return (
    <Sheet open={open} onOpenChange={onOpenChange} title="Log entry">
      <div className="flex flex-col gap-sm">
        {actions.map((action) => (
          <button
            key={action.to}
            type="button"
            onClick={() => choose(action.to)}
            className="w-full min-h-11 flex items-center gap-md p-md bg-surface-raised border border-border-subtle rounded-lg text-left hover:bg-surface-overlay active:bg-surface-overlay active:scale-[0.98] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-primary motion-safe:transition"
          >
            <span className="material-symbols-outlined text-text-secondary" aria-hidden="true">{action.icon}</span>
            <span className="flex-1 min-w-0">
              <span className="block text-text-primary font-body font-semibold">{action.label}</span>
              <span className="block text-text-secondary font-body text-[13px] leading-snug">{action.description}</span>
            </span>
            <span className="material-symbols-outlined text-text-muted" aria-hidden="true">chevron_right</span>
          </button>
        ))}
      </div>
    </Sheet>
  );
}
