"""Synthesize the Betatrace launch video soundtrack.

Everything is generated from scratch (no samples, no licensing), and every sound
effect is placed from the cue list in src/remotion/launch/timeline.json so hits
land exactly on the video's cuts.

    pip install numpy scipy
    python3 scripts/launch-soundtrack.py   # writes public/launch/soundtrack.wav
"""

import json
import wave
from pathlib import Path

import numpy as np
from scipy.signal import butter, fftconvolve, sosfilt

ROOT = Path(__file__).resolve().parent.parent
TL = json.loads((ROOT / "src/remotion/launch/timeline.json").read_text())
SR = 48000
FPS = TL["fps"]
BPM = TL["bpm"]
BEAT = 60 / BPM
DUR = TL["durationInFrames"] / FPS
N = int(DUR * SR)
rng = np.random.default_rng(42)


def sec(frame):
    return frame / FPS


def t_arr(length):
    return np.arange(int(length * SR)) / SR


def lp(x, hz, order=2):
    return sosfilt(butter(order, hz, "low", fs=SR, output="sos"), x)


def hp(x, hz, order=2):
    return sosfilt(butter(order, hz, "high", fs=SR, output="sos"), x)


def bp(x, lo, hi, order=2):
    return sosfilt(butter(order, [lo, hi], "band", fs=SR, output="sos"), x)


def place(buf, sig, at, gain=1.0):
    i = int(at * SR)
    if i >= len(buf):
        return
    j = min(len(buf), i + len(sig))
    buf[i:j] += sig[: j - i] * gain


def env_ad(length, attack, decay_curve=6.0):
    t = t_arr(length)
    a = np.clip(t / max(attack, 1e-4), 0, 1)
    return a * np.exp(-decay_curve * t / length)


def saw(freq, t, detune=0.0):
    ph = (freq * (1 + detune)) * t
    return 2 * (ph - np.floor(ph + 0.5))


# ------------------------------------------------------------------ musical structure

DROP = sec(TL["cues"]["impacts"][0])        # beat drops with the logo
BREAK = sec(TL["scenes"]["safety"][0])      # breakdown under the safety line
END = sec(TL["scenes"]["end"][0])           # final hit on the end card

CHORDS = [  # one chord per bar (2 s at 120 bpm)
    ([220.0, 261.63, 329.63, 392.0, 493.88], 55.0),     # Am9
    ([174.61, 220.0, 261.63, 329.63, 392.0], 43.65),    # Fmaj9
    ([261.63, 329.63, 392.0, 493.88, 587.33], 65.41),   # Cmaj9
    ([196.0, 246.94, 293.66, 329.63, 440.0], 49.0),     # G6/9
]
BAR = BEAT * 4


def chord_at(time):
    return CHORDS[int(time // BAR) % len(CHORDS)]


drums = np.zeros(N)
bass = np.zeros(N)
pad = np.zeros(N)
pluck = np.zeros(N)
sfx = np.zeros(N)
verb_send = np.zeros(N)

# ---- pad: detuned saws, filtered, per bar with crossfade
for bar in range(int(DUR // BAR) + 2):
    start = bar * BAR
    notes, _ = chord_at(start + 0.01)
    length = BAR + 0.6
    t = t_arr(length)
    sig = sum(saw(f, t, d) for f in notes for d in (-0.004, 0.0, 0.005)) / (len(notes) * 3)
    env = np.clip(t / 0.35, 0, 1) * np.clip((length - t) / 0.6, 0, 1)
    cutoff = 900 if start < DROP else 2200
    sig = lp(sig, cutoff) * env
    place(pad, sig, start, 0.5)

# ---- drums, bass, arp (only after the drop, paused for the breakdown)
def groove_active(time):
    return DROP <= time < BREAK

beat_times = np.arange(0, DUR, BEAT)
kick = None
t = t_arr(0.45)
f = 45 + 110 * np.exp(-t * 28)
kick = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 7.5)
kick += np.exp(-t * 400) * rng.standard_normal(len(t)) * 0.15
clap_t = t_arr(0.25)
clap = bp(rng.standard_normal(len(clap_t)), 900, 5000) * np.exp(-clap_t * 22)
hat_t = t_arr(0.06)
hat = hp(rng.standard_normal(len(hat_t)), 7000) * np.exp(-hat_t * 90)

duck = np.ones(N)
for i, bt in enumerate(beat_times):
    # soft ticking pulse before the drop
    if bt < DROP and bt >= 2.0:
        place(drums, hat, bt + BEAT / 2, 0.12)
    if not groove_active(bt):
        continue
    place(drums, kick, bt, 0.95)
    s = int(bt * SR)
    d = np.clip(t_arr(BEAT) / 0.18, 0, 1) * 0.65 + 0.35
    duck[s : s + len(d)] = np.minimum(duck[s : s + len(d)], d[: len(duck[s : s + len(d)])])
    if i % 2 == 1:
        place(drums, clap, bt, 0.42)
        place(verb_send, clap, bt, 0.25)
    place(drums, hat, bt + BEAT / 2, 0.28)
    place(drums, hat, bt + BEAT / 4, 0.09)
    place(drums, hat, bt + 3 * BEAT / 4, 0.12)
    # bass: 8th-note pulses on the root
    _, root = chord_at(bt + 0.01)
    for k in range(2):
        tb = t_arr(BEAT / 2)
        sig = np.sin(2 * np.pi * root * tb) + 0.35 * lp(saw(root * 2, tb), 700)
        sig *= np.clip(tb / 0.01, 0, 1) * np.exp(-tb * 5)
        place(bass, sig, bt + k * BEAT / 2, 0.55)

# ---- plucked arp from the first feature scene onward
ARP_START = sec(TL["scenes"]["log"][0])
step = BEAT / 4
for k, st in enumerate(np.arange(ARP_START, BREAK, step)):
    notes, _ = chord_at(st + 0.01)
    pattern = [0, 2, 4, 2, 1, 3, 4, 3]
    f0 = notes[pattern[k % len(pattern)]] * 2
    tp = t_arr(0.35)
    sig = (np.sign(np.sin(2 * np.pi * f0 * tp)) * 0.35 + np.sin(2 * np.pi * f0 * tp)) * np.exp(-tp * 14)
    sig = lp(sig, 3200)
    place(pluck, sig, st, 0.11 if k % 4 else 0.15)
    place(verb_send, sig, st, 0.05)

# ------------------------------------------------------------------ sound effects

def whoosh(length=0.55):
    t = t_arr(length)
    n = rng.standard_normal(len(t))
    out = np.zeros_like(n)
    segs = 12
    for s_ in range(segs):
        a, b = s_ * len(t) // segs, (s_ + 1) * len(t) // segs
        c = 400 + 5000 * np.sin(np.pi * (s_ + 0.5) / segs)
        out[a:b] = bp(n, c * 0.6, min(c * 1.6, 20000))[a:b]
    return out * np.sin(np.pi * t / length) ** 2


def tap_sfx():
    t = t_arr(0.05)
    return (np.sin(2 * np.pi * 1700 * t) * np.exp(-t * 120) + hp(rng.standard_normal(len(t)), 3000) * np.exp(-t * 400) * 0.6)


def pop_sfx():
    t = t_arr(0.12)
    f = 500 + 700 * (1 - np.exp(-t * 40))
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 30)


def tick_sfx():
    t = t_arr(0.12)
    return np.sin(2 * np.pi * 900 * t) * np.exp(-t * 60) * 0.8 + np.sin(2 * np.pi * 70 * t) * np.exp(-t * 30)


def key_sfx():
    t = t_arr(0.03)
    return hp(rng.standard_normal(len(t)), 2000) * np.exp(-t * 250) + np.sin(2 * np.pi * (2200 + rng.uniform(-300, 300)) * t) * np.exp(-t * 200) * 0.3


def chime():
    out = np.zeros(int(0.9 * SR))
    for k, (f, d) in enumerate([(1318.5, 0.0), (1760.0, 0.09)]):
        t = t_arr(0.8)
        s = sum(np.sin(2 * np.pi * f * h * t) / h**1.5 for h in (1, 2.01, 3.02)) * np.exp(-t * 6)
        i = int(d * SR)
        out[i : i + len(s)] += s[: len(out) - i]
    return out


def impact():
    t = t_arr(2.2)
    f = 38 + 80 * np.exp(-t * 12)
    boom = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 2.2)
    crash = hp(rng.standard_normal(len(t)), 3000) * np.exp(-t * 2.8) * 0.35
    return boom + crash


def riser(length):
    t = t_arr(length)
    n = rng.standard_normal(len(t))
    out = np.zeros_like(n)
    segs = 20
    for s_ in range(segs):
        a, b = s_ * len(t) // segs, (s_ + 1) * len(t) // segs
        out[a:b] = hp(n, 300 + 7000 * (s_ / segs) ** 2)[a:b]
    tone = np.sin(2 * np.pi * np.cumsum(220 + 900 * (t / length) ** 2) / SR) * 0.25
    return (out * 0.5 + tone) * (t / length) ** 2


cues = TL["cues"]
for fr in cues["ticks"]:
    place(sfx, tick_sfx(), sec(fr), 0.5)
for fr in cues["pops"]:
    place(sfx, pop_sfx(), sec(fr), 0.3)
for fr in cues["taps"]:
    place(sfx, tap_sfx(), sec(fr), 0.45)
for a, b in cues["typing"]:
    tt = sec(a)
    while tt < sec(b):
        place(sfx, key_sfx(), tt, 0.35)
        tt += rng.uniform(0.055, 0.11)
for fr in cues["success"]:
    place(sfx, chime(), sec(fr), 0.28)
    place(verb_send, chime(), sec(fr), 0.2)
for fr in cues["whooshes"]:
    w = whoosh()
    place(sfx, w, sec(fr) - 0.3, 0.45)
    place(verb_send, w, sec(fr) - 0.3, 0.12)
for a, b in cues["risers"]:
    place(sfx, riser(sec(b) - sec(a)), sec(a), 0.45)
for fr in cues["impacts"]:
    place(sfx, impact(), sec(fr), 0.9)
    place(verb_send, impact(), sec(fr), 0.3)

# ------------------------------------------------------------------ end: resolve on Am9 with a long tail
t = t_arr(DUR - END)
notes, root = CHORDS[0]
tail = sum(saw(f, t, d) for f in notes for d in (-0.004, 0.005)) / (len(notes) * 2)
tail = lp(tail, 1800) * np.clip(t / 0.05, 0, 1) * np.exp(-t * 0.5)
place(pad, tail, END, 0.55)
place(verb_send, tail, END, 0.2)
tb = t_arr(DUR - END)
place(bass, np.sin(2 * np.pi * root * tb) * np.exp(-tb * 0.9), END, 0.6)

# ------------------------------------------------------------------ mix

ir_t = t_arr(2.4)
ir = rng.standard_normal(len(ir_t)) * np.exp(-ir_t * 2.6)
ir = lp(ir, 5000)
ir /= np.sqrt(np.sum(ir**2))
verb = fftconvolve(verb_send + pad * 0.25 + pluck * 0.6, ir)[:N] * 0.5

mix_l = drums + bass * duck + pad * duck * 0.9 + pluck * duck + sfx + verb
# gentle stereo: slightly delayed, differently-filtered right channel for the pad/verb
pad_r = np.roll(pad * duck * 0.9 + verb, int(0.011 * SR))
mix_r = drums + bass * duck + pad_r + np.roll(pluck * duck, int(0.007 * SR)) + sfx
stereo = np.stack([mix_l, mix_r], axis=1)

# fade in the very start and out at the end
fade_in = np.clip(np.arange(N) / (0.05 * SR), 0, 1)
fade_out = np.clip((N - np.arange(N)) / (2.2 * SR), 0, 1)
stereo *= (fade_in * fade_out)[:, None]

stereo = np.tanh(stereo * 1.3) / np.tanh(1.3)
stereo /= np.max(np.abs(stereo)) / 0.89

out = ROOT / "public/launch/soundtrack.wav"
with wave.open(str(out), "wb") as w:
    w.setnchannels(2)
    w.setsampwidth(2)
    w.setframerate(SR)
    w.writeframes((stereo * 32767).astype("<i2").tobytes())
print(f"wrote {out} ({DUR:.1f}s)")
