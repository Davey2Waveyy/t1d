import { Easing, continueRender, delayRender, interpolate, staticFile } from 'remotion';

export const C = {
  paper: '#f6f3ea',
  paperDeep: '#ece7da',
  ink: '#1c2b24',
  inkSoft: '#56685d',
  accentDeep: '#1e7d5f',
  bg: '#060f0c',
  bgRaised: '#0e1e19',
  primary: '#4be0b4',
  teal: '#2dd4a8',
  text: '#edf7f2',
  textSoft: '#9cb8ad',
  muted: '#648577',
  carbs: '#4fb8e8',
  insulin: '#a78bfa',
  high: '#f2b33d',
  low: '#f2708a',
  border: 'rgba(75, 224, 180, 0.16)',
};

export const F = {
  display: "'Fraunces', Georgia, serif",
  sans: "'Instrument Sans', -apple-system, sans-serif",
  mono: "'Spline Sans Mono', ui-monospace, monospace",
};

// Brand fonts are bundled locally so renders never depend on network access.
const faces = [
  ['Fraunces', 'launch/fonts/fraunces.woff2', { style: 'normal', weight: '300 700' }],
  ['Fraunces', 'launch/fonts/fraunces-italic.woff2', { style: 'italic', weight: '300 700' }],
  ['Instrument Sans', 'launch/fonts/instrument-sans.woff2', { weight: '400 700' }],
  ['Spline Sans Mono', 'launch/fonts/spline-sans-mono.woff2', { weight: '400 700' }],
];

if (typeof document !== 'undefined' && typeof FontFace !== 'undefined') {
  const handle = delayRender('Loading Betatrace brand fonts', { timeoutInMilliseconds: 90000, retries: 2 });
  Promise.all(
    faces.map(([family, file, descriptors]) =>
      new FontFace(family, `url(${staticFile(file)}) format('woff2')`, descriptors)
        .load()
        .then((face) => document.fonts.add(face)),
    ),
  )
    .then(() => continueRender(handle))
    .catch((err) => {
      console.error(err);
      continueRender(handle);
    });
}

export const easeOut = Easing.bezier(0.16, 1, 0.3, 1);
export const easeInOut = Easing.bezier(0.65, 0, 0.35, 1);
export const easeIn = Easing.bezier(0.55, 0, 1, 0.45);

/** 0 → 1 over [start, start + duration], clamped, eased. */
export function prog(frame, start, duration, easing = easeOut) {
  return interpolate(frame, [start, start + duration], [0, 1], {
    extrapolateLeft: 'clamp',
    extrapolateRight: 'clamp',
    easing,
  });
}

export function mix(a, b, t) {
  return a + (b - a) * t;
}
