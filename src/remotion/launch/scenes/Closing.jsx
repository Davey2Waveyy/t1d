import { AbsoluteFill, interpolate, spring, useCurrentFrame, useVideoConfig } from 'remotion';
import { ArrowRight, Check, ShieldCheck, Sparkles, Wrench } from 'lucide-react';
import { C, F, easeIn, easeInOut, easeOut, prog } from '../theme.js';
import { DarkBackground, Eyebrow, FadeUp, Glass, LogoMark, PaperBackground, Phone, Pop, RevealLine, Screen, ScreenFlow } from '../primitives.jsx';

/* ------------------------------------------------------------------ Agent (WebMCP) */

const PROMPT = 'I just had Greek yogurt, 18g carbs. My glucose is 142.';

const codeLines = [
  [{ t: 'log_demo_entry', c: C.primary }, { t: '({', c: C.textSoft }],
  [{ t: '  glucose', c: C.carbs }, { t: ': { value: ', c: C.textSoft }, { t: '142', c: C.high }, { t: ', unit: ', c: C.textSoft }, { t: '"mg/dL"', c: C.primary }, { t: ' },', c: C.textSoft }],
  [{ t: '  meal', c: C.carbs }, { t: ': { foodName: ', c: C.textSoft }, { t: '"Greek yogurt"', c: C.primary }, { t: ', carbs: ', c: C.textSoft }, { t: '18', c: C.high }, { t: ' }', c: C.textSoft }],
  [{ t: '})', c: C.textSoft }],
];

function Code({ start }) {
  const frame = useCurrentFrame();
  return (
    <div style={{ fontFamily: F.mono, fontSize: 21, lineHeight: 1.7, whiteSpace: 'pre' }}>
      {codeLines.map((line, i) => {
        const p = prog(frame, start + i * 5, 10);
        return (
          <div key={i} style={{ opacity: p, transform: `translateX(${(1 - p) * -16}px)` }}>
            {line.map((seg, j) => (
              <span key={j} style={{ color: seg.c }}>{seg.t}</span>
            ))}
          </div>
        );
      })}
    </div>
  );
}

export function AgentScene() {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const typed = Math.floor(interpolate(frame, [20, 70], [0, PROMPT.length], { extrapolateLeft: 'clamp', extrapolateRight: 'clamp' }));
  const caret = frame < 76 && Math.floor(frame / 7) % 2 === 0;
  const enter = prog(frame, 0, 30);
  const scroll = interpolate(frame, [132, 172], [0, -530], { extrapolateLeft: 'clamp', extrapolateRight: 'clamp', easing: easeInOut });
  const hl = spring({ frame: frame - 176, fps, config: { damping: 12, stiffness: 150 } });
  const success = spring({ frame: frame - 124, fps, config: { damping: 11, stiffness: 180 } });
  return (
    <AbsoluteFill>
      <DarkBackground glowX={0.35} glowY={0.3} intensity={1.2} />
      <div style={{ position: 'absolute', left: 130, top: 90 }}>
        <Eyebrow start={0} color={C.high} border="rgba(242,179,61,0.35)" bg="rgba(242,179,61,0.08)">
          <Sparkles size={18} /> New · WebMCP
        </Eyebrow>
        <div style={{ marginTop: 26 }}>
          <RevealLine words={['Your', 'AI', 'agent']} start={4} size={96} color={C.text} />
          <RevealLine words={['can', { t: 'log', italic: true }, { t: 'it,', italic: true }, { t: 'too.', italic: true }]} start={10} size={96} color={C.text} italicColor={C.primary} />
        </div>
      </div>
      <FadeUp start={14} distance={40} style={{ position: 'absolute', left: 130, top: 430 }}>
        <Glass style={{ width: 900, padding: 28 }}>
          <div style={{ display: 'flex', justifyContent: 'flex-end' }}>
            <div style={{ maxWidth: 640, padding: '18px 24px', borderRadius: '22px 22px 6px 22px', background: 'rgba(237,247,242,0.95)', color: C.ink, fontFamily: F.sans, fontSize: 27, lineHeight: 1.35, minHeight: 36 }}>
              {PROMPT.slice(0, typed)}
              <span style={{ opacity: caret ? 1 : 0, color: C.accentDeep }}>|</span>
            </div>
          </div>
          <Pop at={82} from={0.92} style={{ marginTop: 22 }}>
            <div style={{ borderRadius: 18, border: `1px solid ${C.border}`, background: 'rgba(4,10,8,0.7)', padding: '18px 24px' }}>
              <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', fontFamily: F.mono, fontSize: 16, letterSpacing: '0.12em', color: C.textSoft, marginBottom: 10 }}>
                <span style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
                  <Wrench size={17} color={C.primary} /> TOOL CALL
                </span>
                <span
                  style={{
                    display: 'flex',
                    alignItems: 'center',
                    gap: 8,
                    color: C.primary,
                    opacity: Math.min(1, success),
                    transform: `scale(${0.7 + 0.3 * success})`,
                  }}
                >
                  <Check size={18} strokeWidth={3} /> 2 ENTRIES LOGGED
                </span>
              </div>
              <Code start={90} />
            </div>
          </Pop>
        </Glass>
      </FadeUp>
      <FadeUp start={140} style={{ position: 'absolute', left: 130, top: 968, fontFamily: F.mono, fontSize: 19, color: C.muted, letterSpacing: '0.02em' }}>
        Built on WebMCP · records only what you say, never recommends a dose
      </FadeUp>
      <AbsoluteFill style={{ perspective: 2400 }}>
        <div style={{ position: 'absolute', left: 1180, top: 90, transform: `translateX(${(1 - enter) * 600}px) rotateY(${interpolate(frame, [0, 240], [-14, -4])}deg) rotateX(3deg)` }}>
          <Phone width={392}>
            {frame < 136 ? <ScreenFlow steps={[{ at: 0, src: 'home-after-meal.png' }, { at: 126, src: 'home-agent.png' }]} fade={6} /> : null}
            {frame >= 130 ? <Screen src="home-agent-tall.png" height={1500} y={scroll} /> : null}
            {frame >= 130 ? <Screen src="nav-strip.png" height={80} style={{ top: 844 - 80 }} /> : null}
            {frame >= 176
              ? [932, 1006].map((top, i) => (
                  <div
                    key={top}
                    style={{
                      position: 'absolute',
                      left: 12,
                      top: top - 530 - 30,
                      width: 366,
                      height: 62,
                      borderRadius: 14,
                      border: `2.5px solid ${C.primary}`,
                      boxShadow: `0 0 ${26 * hl}px rgba(75,224,180,0.8)`,
                      opacity: Math.min(1, hl * 1.2) * (i === 0 ? 1 : prog(frame, 180, 8)),
                      transform: `scale(${1.1 - 0.1 * hl})`,
                    }}
                  />
                ))
              : null}
          </Phone>
        </div>
      </AbsoluteFill>
    </AbsoluteFill>
  );
}

/* ------------------------------------------------------------------ Safety */

export function SafetyScene() {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const s = spring({ frame: frame - 2, fps, config: { damping: 12, stiffness: 160 } });
  return (
    <AbsoluteFill>
      <DarkBackground glowX={0.5} glowY={0.5} intensity={0.6} />
      <AbsoluteFill style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', transform: `scale(${1 + frame * 0.0015})` }}>
        <div style={{ color: C.primary, transform: `scale(${s})`, marginBottom: 30 }}>
          <ShieldCheck size={84} strokeWidth={1.6} />
        </div>
        <RevealLine words={['Observations,', { t: 'never', italic: true }, { t: 'dosing', italic: true }, { t: 'advice.', italic: true }]} start={4} stagger={3} size={92} color={C.text} italicColor={C.primary} style={{ justifyContent: 'center' }} />
        <FadeUp start={16} style={{ marginTop: 26, fontFamily: F.sans, fontSize: 28, color: C.textSoft }}>
          Betatrace is for logging and review. Always follow your care plan.
        </FadeUp>
      </AbsoluteFill>
    </AbsoluteFill>
  );
}

/* ------------------------------------------------------------------ End card */

export function EndScene() {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const wipe = prog(frame, 0, 16, easeOut);
  const mark = spring({ frame: frame - 6, fps, config: { damping: 12, stiffness: 140 } });
  const phonesIn = prog(frame, 8, 40);
  const cta = spring({ frame: frame - 44, fps, config: { damping: 12, stiffness: 160 } });
  const shine = interpolate(frame, [70, 110], [-40, 140], { extrapolateLeft: 'clamp', extrapolateRight: 'clamp' });
  const fadeOut = prog(frame, 146, 14, easeIn);
  return (
    <AbsoluteFill style={{ background: C.bg }}>
      <AbsoluteFill style={{ clipPath: `circle(${wipe * 1250}px at 50% 50%)` }}>
        <PaperBackground />
        <AbsoluteFill style={{ perspective: 2400 }}>
          <div style={{ position: 'absolute', left: -120, top: 140, transform: `translateX(${(1 - phonesIn) * -300}px) rotateY(24deg) rotateZ(-8deg) translateY(${Math.sin(frame / 30) * 10}px)`, opacity: 0.95 }}>
            <Phone width={330} glow={false}>
              <Screen src="glucose-7d.png" />
            </Phone>
          </div>
          <div style={{ position: 'absolute', right: -120, top: 170, transform: `translateX(${(1 - phonesIn) * 300}px) rotateY(-24deg) rotateZ(8deg) translateY(${Math.cos(frame / 30) * 10}px)`, opacity: 0.95 }}>
            <Phone width={330} glow={false}>
              <Screen src="home-agent.png" />
            </Phone>
          </div>
        </AbsoluteFill>
        <AbsoluteFill style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', transform: `scale(${1 + frame * 0.0004})` }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 30 }}>
            <div style={{ transform: `scale(${mark}) rotate(${(1 - mark) * -20}deg)` }}>
              <LogoMark size={120} draw={prog(frame, 10, 24)} />
            </div>
            <RevealLine words={['Betatrace']} start={12} size={140} color={C.ink} letterSpacing={-0.035} />
          </div>
          <div style={{ marginTop: 26 }}>
            <RevealLine words={['See', 'your', 'Type', '1', 'patterns,', { t: 'in', italic: true }, { t: 'one', italic: true }, { t: 'place.', italic: true }]} start={24} stagger={2} size={50} color={C.inkSoft} italicColor={C.accentDeep} style={{ justifyContent: 'center' }} />
          </div>
          <div style={{ marginTop: 56, transform: `scale(${0.7 + 0.3 * cta})`, opacity: Math.min(1, cta * 1.5) }}>
            <div style={{ position: 'relative', overflow: 'hidden', display: 'flex', alignItems: 'center', gap: 16, padding: '24px 40px', borderRadius: 999, background: C.ink, color: C.paper, fontFamily: F.sans, fontSize: 34, fontWeight: 600, boxShadow: '0 24px 50px -18px rgba(28,43,36,0.6)' }}>
              Try the live demo
              <span style={{ width: 44, height: 44, borderRadius: 22, background: 'rgba(246,243,234,0.14)', display: 'grid', placeItems: 'center' }}>
                <ArrowRight size={24} />
              </span>
              <div style={{ position: 'absolute', top: 0, bottom: 0, left: `${shine}%`, width: 80, background: 'linear-gradient(90deg, transparent, rgba(255,255,255,0.25), transparent)', transform: 'skewX(-20deg)' }} />
            </div>
          </div>
          <FadeUp start={56} style={{ marginTop: 28, fontFamily: F.mono, fontSize: 24, color: C.inkSoft, letterSpacing: '0.04em' }}>
            betatrace.vercel.app · no account needed
          </FadeUp>
        </AbsoluteFill>
      </AbsoluteFill>
      <AbsoluteFill style={{ background: '#000', opacity: fadeOut }} />
    </AbsoluteFill>
  );
}
