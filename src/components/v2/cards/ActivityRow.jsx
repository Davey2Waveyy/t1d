import { usePhotoUrl } from '../ui/MealPhoto';

const TYPE_VISUALS = {
  meal: { icon: 'restaurant', tone: 'chart-carbs' },
  breakfast: { icon: 'bakery_dining', tone: 'glucose-high' },
  lunch: { icon: 'lunch_dining', tone: 'chart-carbs' },
  dinner: { icon: 'dinner_dining', tone: 'chart-insulin' },
  snack: { icon: 'cookie', tone: 'glucose-normal' },
  insulin: { icon: 'vaccines', tone: 'chart-insulin' },
  glucose: { icon: 'water_drop', tone: 'glucose-normal' },
};

// With onClick the whole row is one button (opens the entry sheet); without it, a plain row.
export default function ActivityRow({ type, title, subtitle, value, unit, time, tone, source, photoId, photoPath, onClick }) {
  const photoUrl = usePhotoUrl(photoId, photoPath);
  const visual = TYPE_VISUALS[tone] ?? TYPE_VISUALS[type] ?? TYPE_VISUALS.glucose;
  const isAgentLogged = source === 'webmcp';

  const Row = onClick ? 'button' : 'div';

  return (
    <Row
      {...(onClick && { type: 'button', onClick })}
      className={`w-full text-left bg-surface-overlay border border-border-subtle rounded-lg p-3 flex items-center gap-3${onClick ? ' hover:border-border-default active:scale-[0.98] transition-transform focus-visible:outline focus-visible:outline-2 focus-visible:outline-primary' : ''}`}
    >
      {photoUrl ? (
        <img src={photoUrl} alt={title ? `Photo of ${title}` : 'Meal photo'} width={40} height={40} className="w-10 h-10 shrink-0 rounded-lg object-cover" />
      ) : (
        <span className="w-10 h-10 shrink-0 rounded-full bg-surface-input text-text-secondary flex items-center justify-center">
          <span className="material-symbols-outlined" aria-hidden="true">{visual.icon}</span>
        </span>
      )}
      <span className="flex-1 flex flex-col min-w-0">
        <span className="font-body text-body-base text-text-primary font-medium truncate flex items-center gap-1.5">
          <span className="truncate">{title}</span>
          {isAgentLogged && (
            <span className="shrink-0 rounded-full border border-border-default px-1.5 py-0.5 font-body text-[11px] text-text-secondary">
              Agent logged
            </span>
          )}
        </span>
        {subtitle && <span className="font-body text-[13px] text-text-secondary truncate">{subtitle}</span>}
      </span>
      <span className="flex flex-col items-end">
        {/* colour only where it means something: carbs and insulin amounts */}
        <span className={`font-body font-semibold tabular-nums ${type === 'meal' ? 'text-chart-carbs' : type === 'insulin' ? 'text-chart-insulin' : 'text-text-primary'}`}>{value}{unit}</span>
        <span className="font-body text-[13px] text-text-muted tabular-nums">{time}</span>
      </span>
    </Row>
  );
}
