import { useEffect, useRef, useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { useReducedMotion } from 'framer-motion';
import EmptyState from '../ui/EmptyState';
import { inputCls } from '../ui/Field';
import { useAuth } from '../../../contexts/AuthContext';
import { useSettings } from '../../../contexts/SettingsContext';
import { useAiStatus, useAiSummary } from '../../../hooks/useAi';
import { STATUS_FIX } from '../settings/AiCoachSection';
import {
  MESSAGE_CHARS, STARTERS, aiCancel, aiChat, buildChatPrompt, buildInstructions, clearChat, coachNameOf, loadChat, saveChat,
} from '../../../lib/ai';

const fieldCls = inputCls.replace('font-mono', 'font-body');
const iconBtn = 'h-11 w-11 shrink-0 flex items-center justify-center rounded-full disabled:opacity-40';
const uuid = () => crypto.randomUUID();

function CoachSkeleton() {
  return (
    <div className="flex flex-col gap-md" aria-hidden="true">
      <div className="skeleton h-7 w-40" />
      <div className="skeleton h-4 w-full" />
      <div className="skeleton h-24 w-[85%] rounded-2xl" />
    </div>
  );
}

function errorText(code, name) {
  if (code === 'busy') return `${name} is busy — try again in a moment.`;
  if (code === 'unavailable') return 'Apple Intelligence isn’t available right now. Check AI coach in Settings.';
  return 'Something went wrong. Try again.';
}

export default function Coach() {
  const navigate = useNavigate();
  const reduced = useReducedMotion();
  const { user } = useAuth();
  const { settings } = useSettings();
  const { native, status, ready, profile, recheck } = useAiStatus();
  const { summary, loading } = useAiSummary(ready);
  const name = coachNameOf(profile);
  const userId = user?.id;

  const [messages, setMessages] = useState(() => loadChat(userId));
  const [draft, setDraft] = useState('');
  const [streaming, setStreaming] = useState(null); // { id, text }
  const [error, setError] = useState(null); // { text, newChat? }
  const [announce, setAnnounce] = useState('');
  const latest = useRef('');
  const endRef = useRef(null);
  const inputRef = useRef(null);

  useEffect(() => {
    endRef.current?.scrollIntoView({ block: 'end', behavior: reduced ? 'auto' : 'smooth' });
  }, [messages.length, streaming?.text, error, reduced]);

  if (!native) {
    return <EmptyState icon="auto_awesome" title="Coach runs on iPhone" description="Open BetaTrace on an iPhone with Apple Intelligence." />;
  }
  if (status === null || (ready && loading)) return <CoachSkeleton />;
  if (!ready) {
    return (
      <EmptyState
        icon="auto_awesome"
        title={profile.enabled ? `${name} isn’t available` : `${name} is turned off`}
        description={profile.enabled ? (STATUS_FIX[status] ?? 'Apple Intelligence isn’t available on this iPhone.') : 'Turn on the AI coach in Settings.'}
        action="Open AI settings"
        onAction={() => navigate('/dashboard/more/settings')}
      />
    );
  }

  const commit = (next) => {
    setMessages(next);
    saveChat(userId, next);
  };

  async function send(raw) {
    const text = raw.trim().slice(0, MESSAGE_CHARS);
    if (!text || streaming) return;
    const history = messages;
    const withUser = [...history, { id: uuid(), role: 'user', text, at: new Date().toISOString() }];
    commit(withUser);
    setDraft('');
    setError(null);
    if (inputRef.current) inputRef.current.style.height = '';

    const unit = settings.glucoseUnit ?? 'mg/dL';
    const run = (hist, summaryText) => {
      const id = uuid();
      latest.current = '';
      setStreaming({ id, text: '' });
      return aiChat({
        id,
        instructions: buildInstructions(profile, summaryText, unit),
        prompt: buildChatPrompt(hist, text),
        onText: (t) => { latest.current = t; setStreaming({ id, text: t }); },
      });
    };
    const reply = (fields) => {
      commit([...withUser, { id: uuid(), role: 'coach', at: new Date().toISOString(), ...fields }]);
      setAnnounce(fields.text || 'Stopped'); // every reply (blocked, stopped, refused too), once, never mid-stream
    };

    try {
      let res;
      try {
        res = await run(history, summary?.text ?? '');
      } catch (err) {
        if (err?.code !== 'contextFull') throw err;
        // One retry: the last 2 turns and the DATA block cut to 2400 chars.
        res = await run(history.slice(-2), (summary?.text ?? '').slice(0, 2400));
      }
      reply({ text: res.text });
    } catch (err) {
      const code = err?.code;
      if (code === 'cancelled') reply({ text: latest.current, stopped: true });
      else if (code === 'guardrail' || code === 'refused') reply({ text: 'I can’t help with that one.' });
      else if (code === 'contextFull') setError({ text: 'This chat got too long. Start a new chat.', newChat: true });
      else {
        if (code === 'unavailable') recheck();
        if (code === 'badInput') console.error('BetaTraceAI badInput', err);
        setError({ text: errorText(code, name) });
      }
    } finally {
      setStreaming(null);
      // Send/Stop and the starter chips unmount mid-reply; put keyboard focus back on the composer.
      if (!document.activeElement || document.activeElement === document.body) inputRef.current?.focus({ preventScroll: true });
    }
  }

  function newChat() {
    clearChat(userId);
    setMessages([]);
    setError(null);
    inputRef.current?.focus();
  }

  function grow(el) {
    el.style.height = 'auto';
    el.style.height = `${Math.min(el.scrollHeight, 4 * 24 + 18)}px`;
  }

  return (
    <div className="flex min-h-[calc(100dvh-11rem-env(safe-area-inset-top)-env(safe-area-inset-bottom))] flex-col gap-md">
      <div className="flex flex-col gap-xs">
        <div className="flex items-center gap-sm">
          <h1 className="font-body text-title-lg font-semibold text-text-primary truncate">{name}</h1>
          <span className="inline-flex items-center gap-1 font-body text-[13px] text-text-muted whitespace-nowrap">
            <span className="material-symbols-outlined text-[16px]" aria-hidden="true">lock</span>
            On-device · private
          </span>
          <button type="button" onClick={newChat} disabled={!messages.length || Boolean(streaming)} aria-label="New chat" className={`${iconBtn} ml-auto text-text-primary`}>
            <span className="material-symbols-outlined" aria-hidden="true">edit_square</span>
          </button>
        </div>
        <p className="text-[13px] text-text-muted">{name} spots patterns in your logs. It isn’t medical advice and won’t suggest insulin doses.</p>
      </div>

      <ol aria-label="Conversation" className="flex flex-1 flex-col gap-sm">
        {messages.map((m) => (
          <li key={m.id} className={`selectable max-w-[85%] whitespace-pre-wrap rounded-2xl px-md py-sm font-body text-body-base ${m.role === 'user' ? 'self-end bg-primary text-on-primary' : 'self-start border border-border-subtle bg-surface-raised text-text-primary'}`}>
            {m.role === 'coach' && <span className="sr-only">{name}: </span>}
            {m.text}
            {m.stopped && <span className="text-text-muted">{m.text ? ' · ' : ''}Stopped</span>}
          </li>
        ))}
        {streaming && (
          <li aria-busy="true" className="selectable self-start max-w-[85%] w-full whitespace-pre-wrap rounded-2xl border border-border-subtle bg-surface-raised px-md py-sm font-body text-body-base text-text-primary">
            {streaming.text || (
              <span className="flex flex-col gap-2 py-1" aria-label={`${name} is thinking`}>
                <span className="skeleton block h-3 w-[90%] rounded" />
                <span className="skeleton block h-3 w-[75%] rounded" />
                <span className="skeleton block h-3 w-[50%] rounded" />
              </span>
            )}
          </li>
        )}
      </ol>

      {!messages.length && !streaming && (
        <div className="flex flex-wrap gap-xs" role="group" aria-label="Suggested questions">
          {STARTERS.map((s) => (
            <button key={s} type="button" onClick={() => send(s)} className="min-h-11 rounded-full border border-border-default bg-surface-raised px-md py-xs text-left font-body text-body-base text-text-primary motion-safe:active:scale-[0.97] motion-safe:transition-transform">
              {s}
            </button>
          ))}
        </div>
      )}

      {error && (
        <div role="alert" className="flex flex-wrap items-center gap-sm text-glucose-low font-body text-body-base">
          <span className="material-symbols-outlined text-[20px]" aria-hidden="true">error</span>
          <span className="min-w-0 flex-1">{error.text}</span>
          {error.newChat && <button type="button" onClick={newChat} className="h-11 rounded-lg border border-border-default px-md text-text-primary">New chat</button>}
        </div>
      )}
      <p className="sr-only" aria-live="polite">{announce}</p>
      <div ref={endRef} />

      <form
        onSubmit={(e) => { e.preventDefault(); send(draft); }}
        className="sticky bottom-0 -mx-md -mb-md mt-auto flex items-end gap-sm border-t border-border-subtle bg-surface-base/85 px-md pt-sm pb-md backdrop-blur-xl"
      >
        <label htmlFor="coach-input" className="sr-only">Message {name}</label>
        <textarea
          id="coach-input"
          ref={inputRef}
          rows={1}
          maxLength={MESSAGE_CHARS}
          enterKeyHint="send"
          value={draft}
          placeholder={`Ask ${name}…`}
          onChange={(e) => { setDraft(e.target.value); grow(e.target); }}
          onKeyDown={(e) => {
            if (e.key === 'Enter' && !e.shiftKey && !e.nativeEvent.isComposing) {
              e.preventDefault();
              send(draft);
            }
          }}
          className={`${fieldCls} min-h-11 flex-1 resize-none leading-6`}
        />
        {streaming ? (
          <button type="button" onClick={() => aiCancel(streaming.id)} aria-label="Stop" className={`${iconBtn} bg-primary text-on-primary`}>
            <span className="material-symbols-outlined icon-fill" aria-hidden="true">stop</span>
          </button>
        ) : (
          <button type="submit" disabled={!draft.trim()} aria-label="Send" className={`${iconBtn} bg-primary text-on-primary`}>
            <span className="material-symbols-outlined" aria-hidden="true">arrow_upward</span>
          </button>
        )}
      </form>
    </div>
  );
}
