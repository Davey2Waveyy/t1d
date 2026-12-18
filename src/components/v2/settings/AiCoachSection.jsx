import { useState } from 'react';
import { createPortal } from 'react-dom';
import Field, { inputCls } from '../ui/Field';
import Toast from '../ui/Toast';
import { useAuth } from '../../../contexts/AuthContext';
import { useAiStatus } from '../../../hooks/useAi';
import { LIMITS, TONES, clearChat } from '../../../lib/ai';

const btnPrimary = 'h-11 px-md rounded-lg bg-primary text-on-primary font-body text-body-base font-semibold disabled:opacity-50 transition-opacity';
const btnQuiet = 'h-11 px-md rounded-lg border border-border-strong bg-surface-overlay text-text-primary font-body text-body-base font-medium disabled:opacity-50';
const fieldCls = inputCls.replace('font-mono', 'font-body');
const chip = (active) =>
  `h-11 px-sm rounded-lg border font-body text-body-base whitespace-nowrap ${active ? 'border-transparent bg-primary text-on-primary' : 'border-border-strong bg-surface-overlay text-text-secondary'}`;

export const STATUS_FIX = {
  appleIntelligenceNotEnabled: 'Turn on Apple Intelligence in Settings › Apple Intelligence & Siri, then come back.',
  modelNotReady: 'Apple Intelligence is still downloading. Keep your iPhone on Wi-Fi and charging, then check again.',
  deviceNotEligible: 'This iPhone doesn’t support Apple Intelligence.',
  unsupportedLanguage: 'Apple Intelligence doesn’t support your iPhone’s language yet.',
  osTooOld: 'Needs iOS 26 or later.',
};

const STATUS_LABEL = {
  available: { text: 'On device · Ready', tone: 'text-glucose-normal', dot: 'bg-glucose-normal' },
  modelNotReady: { text: 'Downloading', tone: 'text-glucose-high', dot: 'bg-glucose-high' },
  appleIntelligenceNotEnabled: { text: 'Needs setup', tone: 'text-glucose-high', dot: 'bg-glucose-high' },
};
const UNAVAILABLE = { text: 'Unavailable', tone: 'text-text-secondary', dot: 'bg-text-muted' };

export default function AiCoachSection() {
  const { user } = useAuth();
  const { status, profile, setProfile, recheck } = useAiStatus();
  const [form, setForm] = useState(profile);
  const [toast, setToast] = useState(null); // { key, text }
  const notify = (text) => setToast((t) => ({ key: (t?.key ?? 0) + 1, text }));
  const [checking, setChecking] = useState(false);
  const set = (key) => (e) => setForm((f) => ({ ...f, [key]: e.target.type === 'checkbox' ? e.target.checked : e.target.value }));
  const label = status === null ? { text: 'Checking…', tone: 'text-text-secondary', dot: 'bg-text-muted' } : (STATUS_LABEL[status] ?? UNAVAILABLE);

  function save(event) {
    event.preventDefault();
    setProfile(form);
    notify('Saved');
  }

  async function checkAgain() {
    setChecking(true);
    await recheck();
    setChecking(false);
  }

  return (
    <section className="flex flex-col gap-sm rounded-lg border border-border-subtle bg-surface-raised p-md" aria-labelledby="ai-heading">
      <div className="flex items-center justify-between">
        <h2 id="ai-heading" className="font-body text-[16px] font-semibold text-text-primary">AI coach</h2>
        <span className={`inline-flex items-center gap-1.5 font-body text-[13px] ${label.tone}`} aria-live="polite">
          <span className={`h-2 w-2 rounded-full ${label.dot}`} aria-hidden="true" />
          {label.text}
        </span>
      </div>

      {STATUS_FIX[status] && <p className="font-body text-body-base text-text-secondary">{STATUS_FIX[status]}</p>}
      {status === 'modelNotReady' && (
        <button type="button" onClick={checkAgain} disabled={checking} className={`${btnQuiet} self-start`}>
          {checking ? 'Checking…' : 'Check again'}
        </button>
      )}

      <form onSubmit={save} className="flex flex-col gap-md pt-xs">
        <label className="flex min-h-11 items-center gap-sm font-body text-body-base text-text-primary">
          <input type="checkbox" checked={form.enabled} onChange={set('enabled')} className="h-5 w-5 accent-current" />
          Use AI coach
        </label>

        <Field label="Coach name">
          <input type="text" maxLength={LIMITS.coachName} value={form.coachName} onChange={set('coachName')} placeholder="Trace" className={fieldCls} />
        </Field>
        <Field label="What should it call you?">
          <input type="text" maxLength={LIMITS.callMe} value={form.callMe} onChange={set('callMe')} autoComplete="given-name" className={fieldCls} />
        </Field>

        <div className="flex flex-col gap-xs">
          <span id="ai-tone-label" className="text-label-caps text-text-secondary">Tone</span>
          <div className="grid grid-cols-2 gap-xs" role="group" aria-label="Tone">
            {Object.entries(TONES).map(([key, t]) => (
              <button key={key} type="button" aria-pressed={form.tone === key} onClick={() => setForm((f) => ({ ...f, tone: key }))} className={chip(form.tone === key)}>
                {t.label}
              </button>
            ))}
          </div>
          <p className="font-body text-[13px] leading-snug text-text-muted">{TONES[form.tone].text}</p>
        </div>

        <label className="flex flex-col gap-xs">
          <span className="flex items-baseline justify-between">
            <span className="text-label-caps text-text-secondary">About me</span>
            <span id="ai-about-count" className="font-body text-[13px] tabular-nums text-text-muted">{form.aboutMe.length}/{LIMITS.aboutMe}</span>
          </span>
          <textarea
            rows={4}
            maxLength={LIMITS.aboutMe}
            value={form.aboutMe}
            onChange={set('aboutMe')}
            aria-describedby="ai-about-count"
            placeholder="e.g. Diagnosed 2015, on a pump, run 3 times a week, hate being lectured."
            className={`${fieldCls} resize-none leading-relaxed`}
          />
        </label>

        <div className="flex flex-wrap gap-sm">
          <button type="submit" className={btnPrimary}>Save</button>
          <button type="button" onClick={() => { clearChat(user?.id); notify('Chat history cleared'); }} className={btnQuiet}>Clear chat history</button>
        </div>
      </form>

      <p className="font-body text-[13px] text-text-muted">Runs entirely on your iPhone. Nothing you type or log is sent anywhere. Awareness only, not medical advice.</p>
      {/* Portal: the screen wrapper is transformed, which would pin the toast to the page top instead of the viewport. */}
      {createPortal(<div role="status">{toast && <Toast key={toast.key} duration={2500}>{toast.text}</Toast>}</div>, document.body)}
    </section>
  );
}
