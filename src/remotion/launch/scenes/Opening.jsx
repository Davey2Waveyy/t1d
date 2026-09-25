import { AbsoluteFill, interpolate, spring, useCurrentFrame, useVideoConfig } from 'remotion';
import { Droplet, NotebookPen, Utensils } from 'lucide-react';
import { C, F, easeIn, easeInOut, easeOut, prog } from '../theme.js';
import { Counter, DarkBackground, Glass, LogoMark, PaperBackground, Phone, RevealLine, Screen } from '../primitives.jsx';

/* ------------------------------------------------------------------ Hook */

const fragments = [
  { at: 10, x: 1340, y: 190, rot: -7, icon: Droplet, color: C.accentDeep, label: 'Glucose app', title: '142 mg/dL', sub: 'Today · 7:48 pm' },
  { at: 40, x: 1450, y: 470, rot: 5, icon: Utensils, color: '#2f86b3', label: 'Food tracker', title: 'Pasta night', sub: '74 g carbs' },
  { at: 70, x: 1300, y: 740, rot: -3, icon: NotebookPen, color: '#7a5fd0', label: 'Paper notebook', title: '5.5u Humalog', sub: 'with dinner… I think?' },
];

function Fragment({ f }) {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const s = spring({ frame: frame - f.at, fps, config: { damping: 12, stiffness: 150 } });
  const gather = prog(frame, 94, 24, easeInOut);
  const float = Math.sin((frame + f.at * 3) / 18) * 8;
  const x = interpolate(gather, [0, 1], [f.x, 960 - 170]);
  const y = interpolate(gather, [0, 1], [f.y + float, 470]);
  const Icon = f.icon;
  return (
    <div
      style={{
        position: 'absolute',
        left: x,
        top: y,
        transform: `rotate(${f.rot * (1 - gather) + f.rot * 0.3 * gather}deg) scale(${(0.7 + 0.3 * s) * (1 - 0.5 * gather)})`,
        opacity: Math.min(1, s * 1.5) * (1 - prog(frame, 110, 10)),
        filter: `blur(${gather * 8}px)`,
      }}
    >
      <Glass dark={false} style={{ width: 340, padding: '22px 26px', borderRadius: 22 }}>
        <div style={{ display: 'flex', alignItems: 'center', gap: 10, fontFamily: F.mono, fontSize: 15, letterSpacing: '0.12em', textTransform: 'uppercase', color: C.inkSoft }}>
          <span style={{ width: 34, height: 34, borderRadius: 10, display: 'grid', placeItems: 'center', background: `${f.color}18`, color: f.color }}>
            <Icon size={19} strokeWidth={2.2} />
          </span>
          {f.label}
        </div>
        <div style={{ marginTop: 14, fontFamily: F.display, fontSize: 40, color: C.ink, letterSpacing: '-0.02em' }}>{f.title}</div>
        <div style={{ marginTop: 4, fontFamily: F.sans, fontSize: 20, color: C.inkSoft }}>{f.sub}</div>
      </Glass>
    </div>
  );
}

const hookLines = [
  { at: 6, words: ['Glucose', 'in', 'one', 'app.'] },
  { at: 36, words: ['Meals', 'in', 'another.'] },
  { at: 66, words: ['Insulin', 'in', { t: 'a', italic: true }, { t: 'notebook.', italic: true }] },
];

export function HookScene() {
  const frame = useCurrentFrame();
  const out = prog(frame, 100, 14, easeIn);
  const wipe = prog(frame, 158, 22, easeIn);
  return (
    <AbsoluteFill>
      <PaperBackground />
      <AbsoluteFill style={{ transform: `scale(${1 + frame * 0.0006})` }}>
        <div style={{ position: 'absolute', left: 170, top: 250, opacity: 1 - out, filter: `blur(${out * 12}px)`, transform: `translateY(${-out * 40}px)` }}>
          {hookLines.map((line, idx) => {
            const next = hookLines[idx + 1];
            const dim = next ? prog(frame, next.at, 10) : 0;
            return (
              <div key={idx} style={{ opacity: 1 - dim * 0.72, marginBottom: 26 }}>
                <RevealLine words={line.words} start={line.at} size={112} />
              </div>
            );
          })}
        </div>
        {fragments.map((f) => <Fragment key={f.title} f={f} />)}
        <AbsoluteFill style={{ display: 'grid', placeItems: 'center', textAlign: 'center' }}>
          <div style={{ transform: `scale(${1 + wipe * 0.25})`, opacity: 1 - wipe }}>
            <RevealLine words={['What', 'if', 'it', 'all', 'lived']} start={120} size={120} style={{ justifyContent: 'center' }} />
            <RevealLine words={['in', { t: 'one', italic: true }, { t: 'place?', italic: true }]} start={132} size={120} style={{ justifyContent: 'center' }} />
          </div>
        </AbsoluteFill>
      </AbsoluteFill>
      <AbsoluteFill style={{ background: C.bg, clipPath: `circle(${wipe * 1200}px at 50% 50%)` }} />
    </AbsoluteFill>
  );
}

/* ------------------------------------------------------------------ Logo */

function EcgLine({ progress, y = 540, opacity = 0.35 }) {
  const pts = [];
  for (let x = 0; x <= 1920; x += 8) {
    const beat = x % 480;
    let dy = Math.sin(x / 90) * 10;
    if (beat > 200 && beat < 280) {
      const t = (beat - 200) / 80;
      dy += t < 0.3 ? -t * 160 : t < 0.55 ? -48 + (t - 0.3) * 560 : t < 0.75 ? 92 - (t - 0.55) * 520 : -12 + (t - 0.75) * 48;
    }
    pts.push(`${x},${y + dy}`);
  }
  return (
    <svg width="1920" height="1080" style={{ position: 'absolute', inset: 0 }}>
      <defs>
        <linearGradient id="ecg" x1="0" x2="1">
          <stop offset="0" stopColor={C.teal} stopOpacity="0" />
          <stop offset="0.5" stopColor={C.teal} stopOpacity="1" />
          <stop offset="1" stopColor={C.teal} stopOpacity="0" />
        </linearGradient>
      </defs>
      <polyline points={pts.join(' ')} fill="none" stroke="url(#ecg)" strokeWidth="3" strokeDasharray="4000" strokeDashoffset={4000 * (1 - progress)} opacity={opacity} style={{ filter: 'drop-shadow(0 0 8px rgba(45,212,168,0.8))' }} />
    </svg>
  );
}

export function LogoScene() {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const flash = 1 - prog(frame, 0, 14);
  const markIn = spring({ frame: frame - 2, fps, config: { damping: 12, stiffness: 140 } });
  const slide = prog(frame, 20, 22, easeInOut);
  const word = 'Betatrace';
  const wordWidth = 630;
  const out = prog(frame, 80, 10, easeIn);
  return (
    <AbsoluteFill>
      <DarkBackground glowX={0.5} glowY={0.5} intensity={1.3} />
      <EcgLine progress={prog(frame, 0, 50, easeOut)} opacity={0.3 * (1 - out)} />
      <AbsoluteFill style={{ background: `radial-gradient(circle at 50% 50%, rgba(160,255,225,${0.55 * flash}), transparent 60%)` }} />
      <AbsoluteFill style={{ display: 'grid', placeItems: 'center', transform: `scale(${1 + frame * 0.0012 + out * 0.2})`, opacity: 1 - out, filter: `blur(${out * 14}px)` }}>
        <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center' }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 40, transform: `translateX(${(1 - slide) * (wordWidth + 40) / 2}px)` }}>
            <div style={{ transform: `scale(${markIn}) rotate(${(1 - markIn) * -20}deg)` }}>
              <LogoMark size={150} draw={prog(frame, 6, 26)} style={{ boxShadow: '0 0 80px rgba(45,212,168,0.35), 0 1px 0 rgba(255,255,255,0.12) inset' }} />
            </div>
            <div style={{ width: wordWidth * slide, overflow: 'hidden', whiteSpace: 'nowrap' }}>
              <div style={{ fontFamily: F.display, fontSize: 168, color: C.text, letterSpacing: '-0.035em', lineHeight: 1 }}>
                {word.split('').map((ch, i) => {
                  const p = prog(frame, 24 + i * 1.6, 16);
                  return (
                    <span key={i} style={{ display: 'inline-block', opacity: p, transform: `translateY(${(1 - p) * 60}px)`, filter: `blur(${(1 - p) * 8}px)` }}>
                      {ch}
                    </span>
                  );
                })}
              </div>
            </div>
          </div>
          <div style={{ marginTop: 34 }}>
            <RevealLine words={['See', 'your', 'Type', '1', 'patterns,', { t: 'in', italic: true }, { t: 'one', italic: true }, { t: 'place.', italic: true }]} start={46} stagger={2} size={54} color={C.textSoft} italicColor={C.primary} style={{ justifyContent: 'center' }} />
          </div>
        </div>
      </AbsoluteFill>
    </AbsoluteFill>
  );
}

/* ------------------------------------------------------------------ Hero */

function Callout({ at, x, y, label, value, unit, color, chip, align = 'left' }) {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const s = spring({ frame: frame - at, fps, config: { damping: 13, stiffness: 150 } });
  const float = Math.sin((frame + at) / 22) * 6;
  return (
    <div style={{ position: 'absolute', left: x, top: y + float, opacity: Math.min(1, s * 1.4), transform: `translateX(${(1 - s) * (align === 'left' ? -60 : 60)}px) scale(${0.85 + 0.15 * s})` }}>
      <Glass style={{ padding: '24px 30px', minWidth: 300 }}>
        <div style={{ fontFamily: F.mono, fontSize: 16, letterSpacing: '0.14em', textTransform: 'uppercase', color: C.textSoft, display: 'flex', alignItems: 'center', gap: 10 }}>
          <span style={{ width: 10, height: 10, borderRadius: 5, background: color, boxShadow: `0 0 12px ${color}` }} />
          {label}
        </div>
        <div style={{ marginTop: 10, display: 'flex', alignItems: 'baseline', gap: 10 }}>
          <span style={{ fontFamily: F.mono, fontSize: 72, fontWeight: 700, color: C.text, letterSpacing: '-0.03em' }}>
            <Counter to={value} start={at} duration={26} />
          </span>
          <span style={{ fontFamily: F.mono, fontSize: 26, color }}>{unit}</span>
        </div>
        {chip ? (
          <div style={{ marginTop: 10, display: 'inline-block', padding: '6px 14px', borderRadius: 999, border: `1px solid ${color}55`, color, fontFamily: F.mono, fontSize: 16, letterSpacing: '0.1em' }}>{chip}</div>
        ) : null}
      </Glass>
    </div>
  );
}

export function HeroScene() {
  const frame = useCurrentFrame();
  const enter = prog(frame, 0, 34);
  const rotY = interpolate(frame, [0, 34, 150], [-38, -14, 10], { extrapolateRight: 'clamp', easing: easeOut });
  const rotX = interpolate(enter, [0, 1], [22, 6]);
  return (
    <AbsoluteFill>
      <DarkBackground glowX={0.5} glowY={0.45} />
      <AbsoluteFill style={{ perspective: 2200, display: 'grid', placeItems: 'center' }}>
        <div style={{ transform: `translateY(${(1 - enter) * 520}px) rotateX(${rotX}deg) rotateY(${rotY}deg) rotateZ(${(1 - enter) * 8}deg) scale(${0.92 + frame * 0.0006})`, transformStyle: 'preserve-3d' }}>
          <Phone width={372}>
            <Screen src="home.png" />
          </Phone>
        </div>
      </AbsoluteFill>
      <Callout at={26} x={250} y={180} label="Current glucose" value={169} unit="mg/dL" color={C.teal} chip="IN RANGE · STEADY" />
      <Callout at={42} x={1330} y={330} label="Today's carbs" value={158} unit="g" color={C.carbs} align="right" chip="3 MEALS LOGGED" />
      <Callout at={58} x={300} y={640} label="Last insulin" value={5} unit="u bolus" color={C.insulin} chip="LOGGED TODAY" />
      <div style={{ position: 'absolute', left: 0, right: 0, bottom: 56, textAlign: 'center' }}>
        <RevealLine words={['Glucose,', 'meals', 'and', 'insulin.', { t: 'One', italic: true }, { t: 'timeline.', italic: true }]} start={70} stagger={3} size={48} color={C.text} italicColor={C.primary} style={{ justifyContent: 'center' }} />
      </div>
    </AbsoluteFill>
  );
}
