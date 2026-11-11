import { useEffect, useRef, useState } from 'react';
import { Link } from 'react-router-dom';
import { describeDraft, interpretCheckIn } from '../../../lib/checkin';
import { saveCheckIn } from '../../../lib/dataService';
import { toDisplayGlucose } from '../../../lib/glucoseUnits';
import { usePatterns } from '../../../hooks/usePatterns';

const STORAGE_KEY = 'betatrace_checkin_thread';

const SUGGESTIONS = [
  'Pasta for dinner, about 70g. Took 7 units. Was 142 before.',
  'Went for a 20 minute walk after dinner',
  'How was my week?',
  'Help me prep for my next appointment',
];

const ROW_TONE = {
  meal: 'text-chart-carbs',
  insulin: 'text-chart-insulin',
  glucose: 'text-glucose-normal',
  note: 'text-text-secondary',
};

const REFUSAL =
  "I can't help with doses or treatment decisions. Those belong with you and your care team. I can log what happened, show your patterns, or get your questions ready for your next appointment.";
const UNKNOWN =
  "That one's outside what I can do. Tell me what you ate, took, or noticed and I'll log it, or ask how your week looked.";

function loadThread() {
  try {
    const parsed = JSON.parse(sessionStorage.getItem(STORAGE_KEY) || '[]');
    return Array.isArray(parsed) ? parsed : [];
  } catch {
    return [];
  }
}

function whenLabel(iso) {
  const date = new Date(iso);
  const time = date.toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' });
  const today = new Date().toDateString() === date.toDateString();
  return today ? `Today, ${time}` : `${date.toLocaleDateString([], { weekday: 'short' })}, ${time}`;
}

let nextId = 0;
const newId = () => `${Date.now()}-${nextId++}`;

export default function CheckIn({ onOpenForms }) {
  const { unit, patterns, week, summary } = usePatterns();
  const [thread, setThread] = useState(loadThread);
  const [text, setText] = useState('');
  const [savingId, setSavingId] = useState(null);
  const endRef = useRef(null);
  const inputRef = useRef(null);

  useEffect(() => {
    sessionStorage.setItem(STORAGE_KEY, JSON.stringify(thread.slice(-40)));
    endRef.current?.scrollIntoView?.({ block: 'end' });
  }, [thread]);

  const say = (...messages) => setThread((current) => [...current, ...messages.map((message) => ({ id: newId(), ...message }))]);

  const send = (raw) => {
    const message = raw.trim();
    if (!message) return;
    setText('');

    // The last thing Beta said decides whether this message answers a follow-up.
    const last = thread[thread.length - 1];
    const pending = last?.awaiting ? last.draft : null;
    const result = interpretCheckIn(message, { unit, pending });
    const you = { from: 'you', text: message };

    if (result.kind === 'refuse') return say(you, { from: 'beta', text: REFUSAL });
    if (result.kind === 'unknown') return say(you, { from: 'beta', text: UNKNOWN });

    if (result.kind === 'week') {
      if (!week.readings) return say(you, { from: 'beta', text: 'There are no readings from the last 7 days yet. Log a few and ask me again.' });
      return say(you, {
        from: 'beta',
        text: `Last 7 days: ${week.inRange}% in range, average ${toDisplayGlucose(week.average, unit)} ${unit}.`,
        points: patterns.slice(0, 3).map((pattern) => pattern.title),
        link: { to: '/dashboard/patterns', label: 'See all patterns' },
      });
    }

    if (result.kind === 'visit') {
      return say(you, {
        from: 'beta',
        text: summary.questions.length
          ? `I have ${summary.observations.length} observations and ${summary.questions.length} questions ready from the last 7 days.`
          : 'There is not enough logged yet to build a summary. A few days of readings and meals will do it.',
        points: summary.questions,
        link: { to: '/dashboard/patterns', label: 'Open the visit summary' },
      });
    }

    if (result.kind === 'ask-carbs') {
      return say(you, {
        from: 'beta',
        text: `Got it: ${result.draft.meal.foodName.toLowerCase()}. Roughly how many grams of carbs? Say “skip” if you'd rather not count it.`,
        draft: result.draft,
        awaiting: true,
      });
    }

    return say(you, { from: 'beta', text: 'Here is what I heard. Save it?', draft: result.draft, status: 'draft' });
  };

  const update = (id, patch) => setThread((current) => current.map((message) => (message.id === id ? { ...message, ...patch } : message)));

  const save = async (message) => {
    setSavingId(message.id);
    const { error } = await saveCheckIn(message.draft);
    setSavingId(null);

    if (error) return update(message.id, { error: error.message ?? 'Could not save. Try again.' });

    const related = message.draft.meal && patterns.find((pattern) => pattern.id === `rise-${message.draft.meal.mealType}`);
    update(message.id, {
      status: 'saved',
      error: null,
      text: 'Saved to your timeline.',
      context: related ? `For context: ${related.title.charAt(0).toLowerCase()}${related.title.slice(1)} this week.` : null,
    });
    inputRef.current?.focus();
  };

  return (
    <div className="flex flex-1 flex-col gap-md">
      <h1 className="font-body text-title-lg text-text-primary">Check in</h1>

      <div className="flex flex-1 flex-col gap-sm" role="log" aria-live="polite" aria-label="Conversation with Beta">
        <Bubble from="beta">
          Hi, I&apos;m Beta. Tell me what happened: a meal, a dose, a reading, or how you&apos;re feeling. I&apos;ll keep the record.
        </Bubble>

        {thread.map((message) => (
          <Bubble key={message.id} from={message.from}>
            {message.text}
            {message.points?.length > 0 && (
              <ul className="mt-2 flex flex-col gap-1.5">
                {message.points.map((point) => (
                  <li key={point} className="flex gap-2 text-[14px] leading-snug text-text-primary">
                    <span className="mt-[7px] h-1 w-1 flex-shrink-0 rounded-full bg-primary" aria-hidden="true" />
                    {point}
                  </li>
                ))}
              </ul>
            )}
            {message.status && <DraftCard message={message} saving={savingId === message.id} onSave={save} onDiscard={(id) => update(id, { status: 'discarded', text: 'Discarded. Nothing was saved.' })} />}
            {message.context && <p className="mt-2 text-[13px] leading-snug text-text-secondary">{message.context}</p>}
            {message.link && (
              <Link to={message.link.to} className="mt-2 inline-flex min-h-[44px] items-center gap-1 font-mono text-data-mono text-primary">
                {message.link.label}
                <span className="material-symbols-outlined text-[16px]" aria-hidden="true">chevron_right</span>
              </Link>
            )}
          </Bubble>
        ))}
        <div ref={endRef} className="scroll-mb-44" />
      </div>

      <div className="sticky bottom-0 -mx-md -mb-md flex flex-col gap-sm border-t border-border-subtle bg-surface-base/95 px-md pb-md pt-sm backdrop-blur-xl">
        {thread.length === 0 && (
          <div className="flex flex-col gap-1.5">
            <span className="text-label-caps uppercase tracking-widest text-text-muted">Try saying</span>
            {SUGGESTIONS.map((suggestion) => (
              <button
                key={suggestion}
                type="button"
                onClick={() => send(suggestion)}
                className="min-h-[44px] rounded-xl border border-border-subtle bg-surface-raised px-3 py-2 text-left font-body text-[14px] leading-snug text-text-secondary transition-colors duration-200 hover:border-border-default hover:text-text-primary active:scale-[0.99]"
              >
                {suggestion}
              </button>
            ))}
          </div>
        )}

        <form
          className="flex items-end gap-2"
          onSubmit={(event) => {
            event.preventDefault();
            send(text);
          }}
        >
          <label htmlFor="checkin-input" className="sr-only">Tell Beta what happened</label>
          <textarea
            id="checkin-input"
            ref={inputRef}
            rows={1}
            value={text}
            maxLength={500}
            onChange={(event) => setText(event.target.value)}
            onKeyDown={(event) => {
              if (event.key === 'Enter' && !event.shiftKey) {
                event.preventDefault();
                send(text);
              }
            }}
            placeholder="Tell Beta what happened"
            className="max-h-28 min-h-[48px] flex-1 resize-none rounded-2xl border border-border-default bg-surface-input px-4 py-3 font-body text-[16px] leading-snug text-text-primary placeholder:text-text-muted focus:border-primary focus:outline-none focus-visible:rounded-2xl"
          />
          <button
            type="submit"
            disabled={!text.trim()}
            aria-label="Send"
            className="flex h-12 w-12 flex-shrink-0 items-center justify-center rounded-full bg-primary text-on-primary transition-transform duration-200 active:scale-90 disabled:opacity-40"
          >
            <span className="material-symbols-outlined" aria-hidden="true">arrow_upward</span>
          </button>
        </form>

        <button type="button" onClick={onOpenForms} className="min-h-[32px] self-start font-mono text-[11px] text-text-muted underline-offset-4 hover:text-text-secondary hover:underline">
          Prefer a form? Log an entry by hand
        </button>
      </div>
    </div>
  );
}

function Bubble({ from, children }) {
  const mine = from === 'you';
  return (
    <div className={`flex ${mine ? 'justify-end' : 'justify-start'}`}>
      <div
        className={`max-w-[88%] rounded-2xl px-3.5 py-2.5 font-body text-[15px] leading-snug ${
          mine ? 'rounded-br-md bg-primary text-on-primary' : 'rounded-bl-md border border-border-subtle bg-surface-raised text-text-primary'
        }`}
      >
        <span className="sr-only">{mine ? 'You: ' : 'Beta: '}</span>
        {children}
      </div>
    </div>
  );
}

function DraftCard({ message, saving, onSave, onDiscard }) {
  const { draft, status, error } = message;
  return (
    <div className="mt-2 flex flex-col gap-2 rounded-xl border border-border-subtle bg-surface-base p-3">
      <span className="font-mono text-[11px] text-text-muted">{whenLabel(draft.occurredAt)}</span>
      <ul className="flex flex-col gap-1.5">
        {describeDraft(draft).map((row) => (
          <li key={row.type} className="flex items-baseline gap-2 font-mono text-[13px]">
            <span className={`w-[76px] flex-shrink-0 text-[10px] uppercase tracking-wider ${ROW_TONE[row.type]}`}>{row.tag}</span>
            <span className="min-w-0 flex-1 text-text-primary">{row.text}</span>
            {row.value && <span className={`flex-shrink-0 tabular-nums ${ROW_TONE[row.type]}`}>{row.value}</span>}
          </li>
        ))}
      </ul>

      {error && <p role="alert" className="text-[13px] text-glucose-low">{error}</p>}

      {status === 'draft' && (
        <div className="flex gap-2 pt-1">
          <button
            type="button"
            onClick={() => onSave(message)}
            disabled={saving}
            className="flex h-11 flex-1 items-center justify-center rounded-lg bg-primary font-body text-[14px] font-semibold text-on-primary transition-transform active:scale-[0.98] disabled:opacity-60"
          >
            {saving ? 'Saving…' : 'Save'}
          </button>
          <button
            type="button"
            onClick={() => onDiscard(message.id)}
            disabled={saving}
            className="flex h-11 items-center justify-center rounded-lg border border-border-default px-4 font-body text-[14px] text-text-secondary transition-colors hover:text-text-primary"
          >
            Discard
          </button>
        </div>
      )}
      {status === 'saved' && (
        <span className="flex items-center gap-1 font-mono text-[11px] uppercase tracking-wider text-glucose-normal">
          <span className="material-symbols-outlined text-[15px]" aria-hidden="true">check_circle</span>
          Saved
        </span>
      )}
      {status === 'discarded' && <span className="font-mono text-[11px] uppercase tracking-wider text-text-muted">Not saved</span>}
    </div>
  );
}
