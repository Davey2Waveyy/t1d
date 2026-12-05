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

export default function ActivityRow({ type, title, subtitle, value, unit, time, tone, source, photoId }) {
  const photoUrl = usePhotoUrl(photoId);
  const visual = TYPE_VISUALS[tone] ?? TYPE_VISUALS[type] ?? TYPE_VISUALS.glucose;
  const isAgentLogged = source === 'webmcp';

  return (
    <div className="bg-surface-overlay border border-border-subtle rounded-lg p-3 flex items-center gap-3">
      {photoUrl ? (
        <img src={photoUrl} alt={title ? `Photo of ${title}` : 'Meal photo'} width={40} height={40} className="w-10 h-10 shrink-0 rounded-lg object-cover" />
      ) : (
        <div className="w-10 h-10 rounded-full bg-surface-input text-text-secondary flex items-center justify-center">
          <span className="material-symbols-outlined">{visual.icon}</span>
        </div>
      )}
      <div className="flex-1 flex flex-col min-w-0">
        <span className="font-body text-body-base text-text-primary font-medium truncate flex items-center gap-1.5">
          <span className="truncate">{title}</span>
          {isAgentLogged && (
            <span className="shrink-0 rounded-full bg-primary/15 px-1.5 py-0.5 font-mono text-[9px] text-primary">
              Agent logged
            </span>
          )}
        </span>
        {subtitle && <span className="font-mono text-[11px] text-text-secondary truncate">{subtitle}</span>}
      </div>
      <div className="flex flex-col items-end">
        {/* colour only where it means something: carbs and insulin amounts */}
        <span className={`font-mono text-data-mono ${type === 'meal' ? 'text-chart-carbs' : type === 'insulin' ? 'text-chart-insulin' : 'text-text-primary'}`}>{value}{unit}</span>
        <span className="font-mono text-[11px] text-text-muted">{time}</span>
      </div>
    </div>
  );
}
