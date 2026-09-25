import { AbsoluteFill, Img, interpolate, spring, staticFile, useCurrentFrame, useVideoConfig } from 'remotion';
import { C, F, easeIn, easeOut, prog } from './theme.js';

/* ---------------------------------------------------------------- backgrounds */

const GRAIN =
  "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' width='240' height='240'><filter id='n'><feTurbulence type='fractalNoise' baseFrequency='0.9' numOctaves='2' stitchTiles='stitch'/><feColorMatrix values='0 0 0 0 0.5  0 0 0 0 0.5  0 0 0 0 0.5  0 0 0 0.55 0'/></filter><rect width='100%' height='100%' filter='url(%23n)'/></svg>";

export function Grain({ opacity = 0.07 }) {
  return (
    <AbsoluteFill
      style={{ background: `url("${GRAIN}")`, opacity, mixBlendMode: 'overlay', pointerEvents: 'none' }}
    />
  );
}

export function DarkBackground({ glowX = 0.7, glowY = 0.35, intensity = 1 }) {
  const frame = useCurrentFrame();
  const drift = Math.sin(frame / 70) * 60;
  const drift2 = Math.cos(frame / 90) * 80;
  return (
    <AbsoluteFill style={{ background: C.bg, overflow: 'hidden' }}>
      <AbsoluteFill
        style={{
          background: `radial-gradient(900px 700px at ${glowX * 1920 + drift}px ${glowY * 1080 + drift2}px, rgba(45,212,168,${0.2 * intensity}), transparent 70%)`,
        }}
      />
      <AbsoluteFill
        style={{
          background: `radial-gradient(800px 600px at ${(1 - glowX) * 1920 - drift2}px ${(1 - glowY) * 1080}px, rgba(79,184,232,${0.08 * intensity}), transparent 70%)`,
        }}
      />
      <AbsoluteFill
        style={{
          backgroundImage:
            'linear-gradient(rgba(75,224,180,0.05) 1px, transparent 1px), linear-gradient(90deg, rgba(75,224,180,0.05) 1px, transparent 1px)',
          backgroundSize: '80px 80px',
          backgroundPosition: `${frame * 0.4}px ${frame * 0.2}px`,
          maskImage: 'radial-gradient(ellipse 70% 60% at 50% 50%, black, transparent)',
          WebkitMaskImage: 'radial-gradient(ellipse 70% 60% at 50% 50%, black, transparent)',
        }}
      />
      <AbsoluteFill style={{ background: 'radial-gradient(ellipse at center, transparent 55%, rgba(0,0,0,0.55))' }} />
      <Grain opacity={0.06} />
    </AbsoluteFill>
  );
}

export function PaperBackground() {
  const frame = useCurrentFrame();
  return (
    <AbsoluteFill style={{ background: C.paper, overflow: 'hidden' }}>
      <AbsoluteFill
        style={{
          background: `radial-gradient(1100px 700px at ${70 + Math.sin(frame / 60) * 4}% 10%, rgba(30,125,95,0.10), transparent 70%), radial-gradient(900px 700px at 10% 100%, rgba(236,231,218,1), transparent 70%)`,
        }}
      />
      <Grain opacity={0.1} />
    </AbsoluteFill>
  );
}

/* ---------------------------------------------------------------- scene wrapper */

/** Camera-style in/out: a quick blur-scale settle on enter and a push-through on exit. */
export function Scene({ children, duration, enter = 10, exit = 8, exitStyle = 'push' }) {
  const frame = useCurrentFrame();
  const i = prog(frame, 0, enter);
  const o = prog(frame, duration - exit, exit, easeIn);
  const scale = (1.06 - 0.06 * i) * (exitStyle === 'push' ? 1 + 0.12 * o : 1 - 0.04 * o);
  const blur = 14 * (1 - i) + 16 * o;
  return (
    <AbsoluteFill style={{ transform: `scale(${scale})`, filter: `blur(${blur}px)`, opacity: Math.min(1, i * 1.6) * (1 - o) }}>
      {children}
    </AbsoluteFill>
  );
}

/* ---------------------------------------------------------------- text */

/** Word-by-word masked rise. `words` items may be strings or { t, italic, color }. */
export function RevealLine({ words, start = 0, stagger = 3, size = 110, color = C.ink, font = F.display, weight = 400, italicColor = C.accentDeep, letterSpacing = -0.03, lineHeight = 1.02, style }) {
  const frame = useCurrentFrame();
  return (
    <div style={{ display: 'flex', flexWrap: 'wrap', columnGap: size * 0.26, fontFamily: font, fontSize: size, fontWeight: weight, lineHeight, letterSpacing: `${letterSpacing}em`, color, ...style }}>
      {words.map((w, idx) => {
        const word = typeof w === 'string' ? { t: w } : w;
        const p = prog(frame, start + idx * stagger, 16);
        return (
          <span key={idx} style={{ display: 'inline-block', overflow: 'hidden', paddingBottom: size * 0.12, marginBottom: -size * 0.12 }}>
            <span
              style={{
                display: 'inline-block',
                transform: `translateY(${(1 - p) * 105}%) rotate(${(1 - p) * 4}deg)`,
                fontStyle: word.italic ? 'italic' : 'normal',
                color: word.color ?? (word.italic ? italicColor : color),
                transformOrigin: 'left bottom',
              }}
            >
              {word.t}
            </span>
          </span>
        );
      })}
    </div>
  );
}

export function Eyebrow({ children, start = 0, color = C.primary, border = C.border, bg = 'rgba(75,224,180,0.08)', style }) {
  const frame = useCurrentFrame();
  const p = prog(frame, start, 14);
  return (
    <div
      style={{
        display: 'inline-flex',
        alignItems: 'center',
        gap: 12,
        padding: '10px 18px',
        borderRadius: 999,
        border: `1px solid ${border}`,
        background: bg,
        color,
        fontFamily: F.mono,
        fontSize: 20,
        fontWeight: 600,
        letterSpacing: '0.14em',
        textTransform: 'uppercase',
        opacity: p,
        transform: `translateY(${(1 - p) * 16}px)`,
        ...style,
      }}
    >
      {children}
    </div>
  );
}

export function FadeUp({ start = 0, children, distance = 24, duration = 16, style }) {
  const frame = useCurrentFrame();
  const p = prog(frame, start, duration);
  return <div style={{ opacity: p, transform: `translateY(${(1 - p) * distance}px)`, filter: `blur(${(1 - p) * 6}px)`, ...style }}>{children}</div>;
}

export function Counter({ from = 0, to, start = 0, duration = 30, decimals = 0 }) {
  const frame = useCurrentFrame();
  const v = interpolate(frame, [start, start + duration], [from, to], { extrapolateLeft: 'clamp', extrapolateRight: 'clamp', easing: easeOut });
  return <>{v.toFixed(decimals)}</>;
}

/* ---------------------------------------------------------------- phone */

export const SCREEN_W = 390;
export const SCREEN_H = 844;
const STATUS_H = 47;

function StatusBar() {
  return (
    <div style={{ height: STATUS_H, background: '#071110', display: 'flex', alignItems: 'center', justifyContent: 'space-between', padding: '8px 30px 0 34px', color: C.text, fontFamily: F.sans, fontWeight: 600, fontSize: 16 }}>
      <span>7:48</span>
      <span style={{ display: 'flex', gap: 6, alignItems: 'center' }}>
        <svg width="18" height="12" viewBox="0 0 18 12">{[0, 1, 2, 3].map((i) => <rect key={i} x={i * 5} y={9 - i * 3} width="3.2" height={3 + i * 3} rx="1" fill={C.text} />)}</svg>
        <svg width="16" height="12" viewBox="0 0 16 12"><path d="M8 11.5 5.6 9a3.4 3.4 0 0 1 4.8 0zM3.4 6.8a6.5 6.5 0 0 1 9.2 0l-1.4 1.4a4.5 4.5 0 0 0-6.4 0zM1 4.4a9.9 9.9 0 0 1 14 0l-1.4 1.4a7.9 7.9 0 0 0-11.2 0z" fill={C.text} /></svg>
        <svg width="26" height="12" viewBox="0 0 26 12"><rect x="0.5" y="0.5" width="22" height="11" rx="3" fill="none" stroke={C.text} opacity="0.5" /><rect x="2" y="2" width="17" height="8" rx="1.6" fill={C.text} /><rect x="23.5" y="4" width="1.6" height="4" rx="0.8" fill={C.text} opacity="0.5" /></svg>
      </span>
    </div>
  );
}

/**
 * iPhone-style device. Children render inside a 390×844 CSS-pixel app viewport
 * (the same space the screenshots were captured in), scaled to `width`.
 */
export function Phone({ width = 400, children, style, glow = true }) {
  const k = width / SCREEN_W;
  const bezel = 13;
  const screenH = (SCREEN_H + STATUS_H) * k;
  return (
    <div style={{ position: 'relative', width: width + bezel * 2, height: screenH + bezel * 2, ...style }}>
      {glow ? <div style={{ position: 'absolute', inset: -60, borderRadius: 120, background: 'radial-gradient(closest-side, rgba(45,212,168,0.28), transparent)', filter: 'blur(30px)' }} /> : null}
      <div
        style={{
          position: 'absolute',
          inset: 0,
          borderRadius: 64 * k + bezel,
          background: 'linear-gradient(145deg, #3a4a44, #0b1210 30%, #050807 70%, #2a3632)',
          boxShadow: '0 60px 120px -30px rgba(0,0,0,0.75), 0 0 0 1.5px rgba(255,255,255,0.08) inset, 0 30px 60px -20px rgba(0,0,0,0.5)',
        }}
      />
      <div style={{ position: 'absolute', left: -3, top: 180 * k, width: 4, height: 60 * k, borderRadius: 3, background: '#26312d' }} />
      <div style={{ position: 'absolute', right: -3, top: 230 * k, width: 4, height: 96 * k, borderRadius: 3, background: '#26312d' }} />
      <div style={{ position: 'absolute', left: bezel, top: bezel, width, height: screenH, borderRadius: 54 * k, overflow: 'hidden', background: '#071110' }}>
        <div style={{ width: SCREEN_W, height: SCREEN_H + STATUS_H, transform: `scale(${k})`, transformOrigin: 'top left', position: 'relative' }}>
          <StatusBar />
          <div style={{ position: 'absolute', top: STATUS_H, left: 0, width: SCREEN_W, height: SCREEN_H, overflow: 'hidden' }}>{children}</div>
          <div style={{ position: 'absolute', top: 11, left: (SCREEN_W - 122) / 2, width: 122, height: 35, borderRadius: 20, background: '#000' }} />
          <div style={{ position: 'absolute', bottom: 8, left: (SCREEN_W - 134) / 2, width: 134, height: 5, borderRadius: 3, background: 'rgba(237,247,242,0.7)' }} />
        </div>
        <div style={{ position: 'absolute', inset: 0, background: 'linear-gradient(120deg, rgba(255,255,255,0.07), transparent 35%)', pointerEvents: 'none' }} />
      </div>
    </div>
  );
}

export function Screen({ src, opacity = 1, y = 0, height = SCREEN_H, style }) {
  return (
    <Img
      src={staticFile(`launch/screens/${src}`)}
      style={{ position: 'absolute', top: 0, left: 0, width: SCREEN_W, height, transform: `translateY(${y}px)`, opacity, ...style }}
    />
  );
}

/** Sequence of screenshots with short crossfades: steps = [{ at, src }]. */
export function ScreenFlow({ steps, fade = 6 }) {
  const frame = useCurrentFrame();
  return (
    <>
      {steps.map((s, idx) => {
        const next = steps[idx + 1];
        const inP = idx === 0 ? 1 : prog(frame, s.at, fade);
        const visible = frame >= s.at - 1 && (!next || frame < next.at + fade + 1);
        if (!visible) return null;
        return <Screen key={s.src + idx} src={s.src} opacity={inP} />;
      })}
    </>
  );
}

/** Touch indicator inside the 390×844 app space. */
export function Tap({ at, x, y }) {
  const frame = useCurrentFrame();
  const t = frame - at;
  if (t < -8 || t > 22) return null;
  const approach = prog(frame, at - 8, 8);
  const press = t >= 0 ? Math.sin(Math.min(1, t / 6) * Math.PI) : 0;
  const ring = prog(frame, at, 20);
  const fade = 1 - prog(frame, at + 10, 12);
  return (
    <div style={{ position: 'absolute', left: x, top: y, pointerEvents: 'none', zIndex: 20 }}>
      <div style={{ position: 'absolute', width: 120, height: 120, left: -60, top: -60, borderRadius: '50%', border: `3px solid rgba(237,247,242,${0.7 * (1 - ring)})`, transform: `scale(${0.3 + ring * 0.9})` }} />
      <div
        style={{
          position: 'absolute',
          width: 46,
          height: 46,
          left: -23,
          top: -23,
          borderRadius: '50%',
          background: 'rgba(237,247,242,0.55)',
          boxShadow: '0 0 0 2px rgba(255,255,255,0.35), 0 8px 24px rgba(0,0,0,0.4)',
          transform: `scale(${(0.6 + 0.4 * approach) * (1 - 0.22 * press)})`,
          opacity: approach * fade,
        }}
      />
    </div>
  );
}

/* ---------------------------------------------------------------- cards */

export function Glass({ children, style, dark = true }) {
  return (
    <div
      style={{
        borderRadius: 24,
        border: dark ? '1px solid rgba(75,224,180,0.18)' : '1px solid rgba(28,43,36,0.1)',
        background: dark ? 'linear-gradient(160deg, rgba(20,48,40,0.85), rgba(10,26,21,0.85))' : 'rgba(255,254,250,0.92)',
        boxShadow: dark
          ? '0 1px 0 rgba(255,255,255,0.06) inset, 0 30px 60px -20px rgba(0,0,0,0.7)'
          : '0 1px 0 rgba(255,255,255,0.8) inset, 0 24px 50px -24px rgba(28,43,36,0.35)',
        backdropFilter: 'blur(12px)',
        ...style,
      }}
    >
      {children}
    </div>
  );
}

export function Pop({ at, children, style, from = 0.6 }) {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const s = spring({ frame: frame - at, fps, config: { damping: 13, stiffness: 170, mass: 0.8 } });
  return <div style={{ opacity: Math.min(1, s * 1.4), transform: `scale(${from + (1 - from) * s}) translateY(${(1 - s) * 30}px)`, ...style }}>{children}</div>;
}

export function LogoMark({ size = 96, draw = 1, style }) {
  const len = 60;
  return (
    <div
      style={{
        width: size,
        height: size,
        borderRadius: size * 0.28,
        background: 'linear-gradient(155deg, #2b4437, #1c2b24 70%)',
        display: 'grid',
        placeItems: 'center',
        boxShadow: '0 1px 0 rgba(255,255,255,0.12) inset, 0 20px 40px -12px rgba(0,0,0,0.5)',
        ...style,
      }}
    >
      <svg width={size * 0.56} height={size * 0.56} viewBox="0 0 24 24" fill="none">
        <path d="M22 12h-4l-3 9L9 3l-3 9H2" stroke={C.paper} strokeWidth="2.4" strokeLinecap="round" strokeLinejoin="round" strokeDasharray={len} strokeDashoffset={len * (1 - draw)} />
      </svg>
    </div>
  );
}

export { easeOut };
