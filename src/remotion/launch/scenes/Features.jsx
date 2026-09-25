import { AbsoluteFill, interpolate, spring, useCurrentFrame, useVideoConfig } from 'remotion';
import { Check, Lock, Ruler, Smartphone, Syringe, Target, UserRound } from 'lucide-react';
import { C, F, easeInOut, prog } from '../theme.js';
import { Counter, DarkBackground, Eyebrow, FadeUp, Glass, Phone, Pop, RevealLine, Screen, ScreenFlow, Tap } from '../primitives.jsx';

function Paragraph({ children, start, width = 640 }) {
  return (
    <FadeUp start={start} style={{ width, fontFamily: F.sans, fontSize: 30, lineHeight: 1.45, color: C.textSoft }}>
      {children}
    </FadeUp>
  );
}

/* ------------------------------------------------------------------ 01 Log */

function TypingPatch({ x, y, w, h, start, end }) {
  const frame = useCurrentFrame();
  const p = interpolate(frame, [start, end], [0, 1], { extrapolateLeft: 'clamp', extrapolateRight: 'clamp' });
  const steps = Math.round(p * 24) / 24; // stepped so it reads as keystrokes
  const left = x + w * steps;
  const caretOn = frame < end + 20 && Math.floor(frame / 8) % 2 === 0;
  return (
    <>
      <div style={{ position: 'absolute', left, top: y, width: x + w - left, height: h, background: '#060d0b' }} />
      {frame >= start - 10 && frame < end + 20 ? (
        <div style={{ position: 'absolute', left: left + 1, top: y + 3, width: 2, height: h - 6, background: C.primary, opacity: caretOn ? 1 : 0 }} />
      ) : null}
    </>
  );
}

const logSteps = [
  { at: 0, label: 'Tap +' },
  { at: 60, label: 'Pick meal, add carbs' },
  { at: 165, label: 'Save — it’s on your timeline' },
];

export function LogScene() {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const enter = prog(frame, 0, 30);
  const saved = spring({ frame: frame - 176, fps, config: { damping: 12, stiffness: 160 } });
  const zoom = prog(frame, 172, 30, easeInOut);
  const typingEnd = 128;
  return (
    <AbsoluteFill>
      <DarkBackground glowX={0.72} glowY={0.4} />
      <div style={{ position: 'absolute', left: 150, top: 200 }}>
        <Eyebrow start={2}>01 · Log</Eyebrow>
        <div style={{ marginTop: 34 }}>
          <RevealLine words={['Log', 'a', 'meal']} start={6} size={112} color={C.text} />
          <RevealLine words={[{ t: 'in', italic: true }, { t: 'seconds.', italic: true }]} start={14} size={112} color={C.text} italicColor={C.primary} />
        </div>
        <div style={{ marginTop: 34 }}>
          <Paragraph start={24}>Glucose, meals and insulin share one quick sheet. A few taps and it’s on your timeline.</Paragraph>
        </div>
        <div style={{ marginTop: 44, display: 'flex', flexDirection: 'column', gap: 16 }}>
          {logSteps.map((s, i) => {
            const next = logSteps[i + 1];
            const active = frame >= s.at + 20 && (!next || frame < next.at + 20);
            const done = next && frame >= next.at + 20;
            return (
              <FadeUp key={s.label} start={34 + i * 5}>
                <div style={{ display: 'flex', alignItems: 'center', gap: 18, fontFamily: F.sans, fontSize: 26, color: active ? C.text : done ? C.textSoft : C.muted }}>
                  <span
                    style={{
                      width: 38,
                      height: 38,
                      borderRadius: 19,
                      display: 'grid',
                      placeItems: 'center',
                      fontFamily: F.mono,
                      fontSize: 16,
                      border: `1.5px solid ${active || done ? C.primary : C.border}`,
                      background: done ? C.primary : active ? 'rgba(75,224,180,0.15)' : 'transparent',
                      color: done ? C.bg : C.primary,
                      boxShadow: active ? '0 0 24px rgba(75,224,180,0.45)' : 'none',
                    }}
                  >
                    {done ? <Check size={20} strokeWidth={3} /> : i + 1}
                  </span>
                  {s.label}
                </div>
              </FadeUp>
            );
          })}
        </div>
      </div>
      <AbsoluteFill style={{ perspective: 2400 }}>
        <div
          style={{
            position: 'absolute',
            left: 1170,
            top: 90,
            transform: `translateX(${(1 - enter) * 500}px) rotateY(${interpolate(frame, [0, 240], [-16, -4])}deg) rotateX(4deg) scale(${1 + zoom * 0.06})`,
            transformOrigin: '50% 50%',
          }}
        >
          <Phone width={392}>
            <ScreenFlow
              steps={[
                { at: 0, src: 'home.png' },
                { at: 28, src: 'log-menu.png' },
                { at: 64, src: 'meal-empty.png' },
                { at: 84, src: 'meal-filled.png' },
                { at: 170, src: 'home-after-meal.png' },
              ]}
            />
            {frame >= 80 && frame < 172 ? (
              <>
                <TypingPatch x={36} y={511} w={206} h={29} start={96} end={typingEnd} />
                <TypingPatch x={36} y={583} w={26} h={29} start={140} end={148} />
              </>
            ) : null}
            {frame >= 176 ? (
              <div
                style={{
                  position: 'absolute',
                  left: 16,
                  top: 402,
                  width: 176,
                  height: 94,
                  borderRadius: 14,
                  border: `2.5px solid ${C.carbs}`,
                  boxShadow: `0 0 ${24 * saved}px ${C.carbs}`,
                  opacity: Math.min(1, saved),
                  transform: `scale(${1.15 - 0.15 * saved})`,
                }}
              />
            ) : null}
            <Tap at={24} x={195} y={791} />
            <Tap at={60} x={205} y={689} />
            <Tap at={80} x={241} y={458} />
            <Tap at={90} x={195} y={525} />
            <Tap at={134} x={195} y={597} />
            <Tap at={165} x={195} y={791} />
          </Phone>
        </div>
      </AbsoluteFill>
      <Pop at={180} style={{ position: "absolute", left: 1610, top: 470 }}>
        <Glass style={{ padding: '22px 28px', display: 'flex', alignItems: 'center', gap: 20 }}>
          <span style={{ width: 52, height: 52, borderRadius: 26, background: C.primary, display: 'grid', placeItems: 'center', color: C.bg }}>
            <Check size={30} strokeWidth={3} />
          </span>
          <div>
            <div style={{ fontFamily: F.mono, fontSize: 16, letterSpacing: '0.14em', color: C.textSoft }}>TODAY’S CARBS</div>
            <div style={{ fontFamily: F.mono, fontSize: 46, fontWeight: 700, color: C.text }}>
              <Counter from={158} to={216} start={184} duration={24} />
              <span style={{ fontSize: 24, color: C.carbs }}> g</span>
              <span style={{ fontSize: 22, color: C.primary, marginLeft: 14 }}>+58</span>
            </div>
          </div>
        </Glass>
      </Pop>
    </AbsoluteFill>
  );
}

/* ------------------------------------------------------------------ 02 Trends */

function mulberry(seed) {
  return () => {
    seed |= 0;
    seed = (seed + 0x6d2b79f5) | 0;
    let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

const MEALS = [
  [7.9, 46],
  [12.7, 38],
  [19.4, 74],
];

function buildWeek() {
  const rand = mulberry(7);
  const readings = [];
  const markers = [];
  for (let d = 0; d < 7; d++) {
    for (const [h, carbs] of MEALS) {
      const jitter = (rand() - 0.5) * 1.2;
      markers.push({ t: d * 24 + h + jitter, carbs: carbs + Math.round((rand() - 0.5) * 30) });
    }
  }
  let noise = 0;
  for (let i = 0; i < 336; i++) {
    const t = i * 0.5;
    const hour = t % 24;
    let v = 118 + 14 * Math.sin(((hour - 4) / 24) * Math.PI * 2);
    for (const m of markers) {
      const dt = t - m.t;
      if (dt > 0 && dt < 5) v += m.carbs * 0.78 * (dt / 1.1) * Math.exp(1 - dt / 1.1);
    }
    noise = noise * 0.85 + (rand() - 0.5) * 5;
    readings.push({ t, v: Math.max(72, Math.min(232, v + noise)) });
  }
  return { readings, markers };
}

const WEEK = buildWeek();

function WeekChart({ start, width = 1040, height = 400 }) {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const pad = { l: 70, r: 20, t: 20, b: 50 };
  const w = width - pad.l - pad.r;
  const h = height - pad.t - pad.b;
  const x = (t) => pad.l + (t / 168) * w;
  const y = (v) => pad.t + h - ((v - 40) / (260 - 40)) * h;
  const draw = prog(frame, start, 56, easeInOut);
  const path = WEEK.readings.map((r, i) => `${i ? 'L' : 'M'}${x(r.t).toFixed(1)},${y(r.v).toFixed(1)}`).join(' ');
  const area = `${path} L${x(167.5)},${y(40)} L${x(0)},${y(40)} Z`;
  const days = ['Fri', 'Sat', 'Sun', 'Mon', 'Tue', 'Wed', 'Thu'];
  return (
    <svg width={width} height={height}>
      <defs>
        <linearGradient id="area" x1="0" x2="0" y1="0" y2="1">
          <stop offset="0" stopColor={C.teal} stopOpacity="0.35" />
          <stop offset="1" stopColor={C.teal} stopOpacity="0" />
        </linearGradient>
        <clipPath id="reveal">
          <rect x="0" y="0" width={pad.l + w * draw} height={height} />
        </clipPath>
      </defs>
      <rect x={pad.l} y={y(180)} width={w} height={y(70) - y(180)} fill="rgba(45,212,168,0.07)" stroke="rgba(45,212,168,0.25)" strokeDasharray="6 6" />
      {[70, 180].map((v) => (
        <text key={v} x={pad.l - 14} y={y(v) + 6} textAnchor="end" fill={C.muted} fontFamily={F.mono} fontSize="16">
          {v}
        </text>
      ))}
      {days.map((d, i) => (
        <text key={d} x={x(i * 24 + 12)} y={height - 14} textAnchor="middle" fill={C.muted} fontFamily={F.mono} fontSize="16" opacity={prog(frame, start + i * 4, 12)}>
          {d}
        </text>
      ))}
      <g clipPath="url(#reveal)">
        <path d={area} fill="url(#area)" />
        <path d={path} fill="none" stroke={C.teal} strokeWidth="3" strokeLinejoin="round" style={{ filter: 'drop-shadow(0 0 6px rgba(45,212,168,0.6))' }} />
      </g>
      {WEEK.markers.map((m, i) => {
        const appear = (m.t / 168) * 56 + start;
        const s = spring({ frame: frame - appear, fps, config: { damping: 11, stiffness: 180 } });
        return (
          <g key={i} transform={`translate(${x(m.t)}, ${y(40) - 6}) scale(${s})`} opacity={Math.min(1, s)}>
            <line x1="0" y1="0" x2="0" y2="-26" stroke={C.carbs} strokeWidth="2" />
            <circle cx="0" cy="-30" r="6" fill={C.carbs} />
          </g>
        );
      })}
      {draw > 0 && draw < 1 ? (
        <circle cx={pad.l + w * draw} cy={y(WEEK.readings[Math.min(335, Math.floor(draw * 336))].v)} r="8" fill={C.text} style={{ filter: 'drop-shadow(0 0 10px #2dd4a8)' }} />
      ) : null}
    </svg>
  );
}

function StatPill({ at, label, value, unit, decimals = 0 }) {
  return (
    <Pop at={at}>
      <div style={{ padding: '14px 22px', borderRadius: 16, background: 'rgba(75,224,180,0.07)', border: `1px solid ${C.border}` }}>
        <div style={{ fontFamily: F.mono, fontSize: 14, letterSpacing: '0.14em', color: C.textSoft }}>{label}</div>
        <div style={{ fontFamily: F.mono, fontSize: 38, fontWeight: 700, color: C.text }}>
          <Counter to={value} start={at} duration={26} decimals={decimals} />
          <span style={{ fontSize: 18, color: C.textSoft }}> {unit}</span>
        </div>
      </div>
    </Pop>
  );
}

export function TrendsScene() {
  const frame = useCurrentFrame();
  const enter = prog(frame, 0, 30);
  return (
    <AbsoluteFill>
      <DarkBackground glowX={0.3} glowY={0.6} />
      <div style={{ position: 'absolute', left: 150, top: 110 }}>
        <Eyebrow start={2}>02 · Review</Eyebrow>
        <div style={{ marginTop: 28, display: 'flex', gap: 28, alignItems: 'baseline' }}>
          <RevealLine words={['Your', 'week,', { t: 'at', italic: true }, { t: 'a', italic: true }, { t: 'glance.', italic: true }]} start={6} size={100} color={C.text} italicColor={C.primary} />
        </div>
      </div>
      <FadeUp start={12} distance={50} style={{ position: 'absolute', left: 150, top: 400 }}>
        <Glass style={{ width: 1100, padding: '26px 30px 18px' }}>
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: 10 }}>
            <div>
              <div style={{ fontFamily: F.mono, fontSize: 15, letterSpacing: '0.14em', color: C.textSoft }}>GLUCOSE + MEALS · LAST 7 DAYS</div>
              <div style={{ fontFamily: F.sans, fontSize: 30, color: C.text, marginTop: 6 }}>Target band always visible</div>
            </div>
            <div style={{ display: 'flex', gap: 14 }}>
              <StatPill at={40} label="AVG GLUCOSE" value={139} unit="mg/dL" />
              <StatPill at={50} label="GMI" value={7} unit="%" />
            </div>
          </div>
          <WeekChart start={18} />
        </Glass>
      </FadeUp>
      <AbsoluteFill style={{ perspective: 2400 }}>
        <div style={{ position: 'absolute', left: 1360, top: 120, transform: `translateY(${(1 - enter) * 700}px) rotateY(${interpolate(frame, [0, 180], [-8, 6])}deg) rotateZ(${(1 - enter) * 10}deg)` }}>
          <Phone width={370}>
            <ScreenFlow steps={[{ at: 0, src: 'glucose-24h.png' }, { at: 64, src: 'glucose-7d.png' }]} fade={5} />
            <Tap at={60} x={150} y={233} />
          </Phone>
        </div>
      </AbsoluteFill>
    </AbsoluteFill>
  );
}

/* ------------------------------------------------------------------ 03 Meals */

const SCREEN_NAV_TOP = 844 - 80;

const mealChips = [
  { at: 34, label: 'Breakfast', food: 'Oats and berries', g: 46, color: C.high },
  { at: 44, label: 'Lunch', food: 'Chicken wrap', g: 38, color: C.carbs },
  { at: 54, label: 'Dinner', food: 'Salmon, rice and greens', g: 58, color: C.insulin },
];

export function MealsScene() {
  const frame = useCurrentFrame();
  const enter = prog(frame, 0, 26);
  const scroll = interpolate(frame, [14, 112], [0, -760], { extrapolateLeft: 'clamp', extrapolateRight: 'clamp', easing: easeInOut });
  return (
    <AbsoluteFill>
      <DarkBackground glowX={0.3} glowY={0.4} />
      <AbsoluteFill style={{ perspective: 2400 }}>
        <div style={{ position: 'absolute', left: 300, top: 95, transform: `translateY(${(1 - enter) * -600}px) rotateY(${interpolate(frame, [0, 120], [14, 6])}deg) rotateX(3deg)` }}>
          <Phone width={380}>
            <Screen src="meals-tall.png" height={1700} y={scroll} />
            <Screen src="nav-strip.png" height={80} style={{ top: SCREEN_NAV_TOP }} />
          </Phone>
        </div>
      </AbsoluteFill>
      <div style={{ position: 'absolute', left: 900, top: 200 }}>
        <Eyebrow start={2}>03 · Meals</Eyebrow>
        <div style={{ marginTop: 30 }}>
          <RevealLine words={['Every', 'meal,']} start={6} size={108} color={C.text} />
          <RevealLine words={[{ t: 'grouped', italic: true }, { t: 'by', italic: true }, { t: 'day.', italic: true }]} start={12} size={108} color={C.text} italicColor={C.primary} />
        </div>
        <div style={{ marginTop: 40, display: 'flex', flexDirection: 'column', gap: 14 }}>
          {mealChips.map((m) => (
            <Pop key={m.label} at={m.at} from={0.9}>
              <Glass style={{ width: 620, padding: '18px 24px', display: 'flex', alignItems: 'center', justifyContent: 'space-between', borderRadius: 18 }}>
                <div style={{ display: 'flex', alignItems: 'center', gap: 16 }}>
                  <span style={{ width: 12, height: 12, borderRadius: 6, background: m.color, boxShadow: `0 0 12px ${m.color}` }} />
                  <span style={{ fontFamily: F.mono, fontSize: 16, letterSpacing: '0.12em', color: C.textSoft, width: 120 }}>{m.label.toUpperCase()}</span>
                  <span style={{ fontFamily: F.sans, fontSize: 26, color: C.text }}>{m.food}</span>
                </div>
                <span style={{ fontFamily: F.mono, fontSize: 28, fontWeight: 700, color: m.color }}>{m.g}g</span>
              </Glass>
            </Pop>
          ))}
        </div>
      </div>
    </AbsoluteFill>
  );
}


/* ------------------------------------------------------------------ Grid */

const tiles = [
  { icon: Syringe, color: C.insulin, title: 'Bolus, basal, correction', body: 'Units, type and brand, logged in one quick sheet.' },
  { icon: Ruler, color: C.carbs, title: 'Your ranges, your units', body: 'mg/dL or mmol/L, with your target on every chart.' },
  { icon: Target, color: C.teal, title: 'Time in range', body: 'High, target and low balance at a glance.' },
  { icon: Smartphone, color: C.primary, title: 'Installs like an app', body: 'A PWA for your home screen. No app store needed.' },
  { icon: Lock, color: C.high, title: 'Private by default', body: 'Row-level security: only you can read your data.' },
  { icon: UserRound, color: C.low, title: 'Try it in one click', body: 'Guest demo, no account. Data stays on your device.' },
];

export function GridScene() {
  const frame = useCurrentFrame();
  return (
    <AbsoluteFill>
      <DarkBackground glowX={0.5} glowY={0.2} />
      <div style={{ position: 'absolute', top: 110, left: 0, right: 0, display: 'flex', flexDirection: 'column', alignItems: 'center' }}>
        <Eyebrow start={0}>Everything else</Eyebrow>
        <div style={{ marginTop: 26 }}>
          <RevealLine words={['Built', 'for', { t: 'real', italic: true }, { t: 'life.', italic: true }]} start={4} size={96} color={C.text} italicColor={C.primary} style={{ justifyContent: 'center' }} />
        </div>
      </div>
      <div style={{ position: 'absolute', top: 400, left: 180, width: 1560, display: 'grid', gridTemplateColumns: 'repeat(3, 1fr)', gap: 28, transform: `scale(${1 + frame * 0.0003})` }}>
        {tiles.map((t, i) => {
          const Icon = t.icon;
          const at = 20 + i * 15;
          const glow = Math.max(0, 1 - Math.abs(frame - at - 6) / 16);
          return (
            <Pop key={t.title} at={at} from={0.8}>
              <Glass style={{ height: 250, padding: '30px 32px', position: 'relative', overflow: 'hidden', borderColor: `rgba(75,224,180,${0.18 + glow * 0.5})` }}>
                <div style={{ position: 'absolute', right: -40, top: -40, width: 200, height: 200, borderRadius: 100, background: `radial-gradient(closest-side, ${t.color}33, transparent)` }} />
                <div style={{ width: 60, height: 60, borderRadius: 16, display: 'grid', placeItems: 'center', background: `${t.color}1f`, color: t.color, border: `1px solid ${t.color}44` }}>
                  <Icon size={30} strokeWidth={2} />
                </div>
                <div style={{ marginTop: 26, fontFamily: F.sans, fontWeight: 600, fontSize: 32, color: C.text, letterSpacing: '-0.01em' }}>{t.title}</div>
                <div style={{ marginTop: 10, fontFamily: F.sans, fontSize: 23, lineHeight: 1.4, color: C.textSoft }}>{t.body}</div>
              </Glass>
            </Pop>
          );
        })}
      </div>
    </AbsoluteFill>
  );
}

