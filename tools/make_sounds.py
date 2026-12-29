#!/usr/bin/env python3
"""Makes every sound and music loop of the game from scratch. No samples are used.

    python3 tools/make_sounds.py [effects|music]

Needs numpy, and ffmpeg for the music. Effects go to audio/sfx/*.wav, music to audio/music/*.ogg.
Music loops are rendered "in a circle": notes and echoes that run past the end continue at the
start, so every loop is seamless. The calm and the fight loop of a sector have the same length and
harmony, so the game can fade between them at any moment.
"""
import os
import subprocess
import sys
import wave

import numpy as np

SR = 44100
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "audio")
rng = np.random.default_rng(7)


# --- Building blocks --------------------------------------------------------------------------

def t_of(sec):
    return np.arange(int(sec * SR)) / SR


def sweep(f0, f1, sec, curve=1.0):
    """Phase of a tone that glides from f0 to f1."""
    x = np.linspace(0.0, 1.0, int(sec * SR), endpoint=False) ** curve
    f = f0 * (f1 / f0) ** x
    return np.cumsum(f) / SR * 2 * np.pi


def saw(phase):
    x = phase / (2 * np.pi)
    return 2.0 * (x - np.floor(x + 0.5))


def noise(sec):
    return rng.uniform(-1, 1, int(sec * SR))


def decay(sec, rate, attack=0.002):
    t = t_of(sec)
    return np.minimum(t / attack, 1.0) * np.exp(-t * rate)


def swell(sec, peak=0.5):
    x = np.linspace(0, 1, int(sec * SR), endpoint=False)
    return np.where(x < peak, x / peak, (1 - x) / (1 - peak)) ** 1.5


def band(x, lo=None, hi=None, slope=2.0):
    """Smooth low cut / high cut in the frequency domain."""
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    g = np.ones_like(f)
    if hi:
        g *= 1.0 / (1.0 + (f / hi) ** (2 * slope))
    if lo:
        g *= 1.0 - 1.0 / (1.0 + (f / lo) ** (2 * slope))
    return np.fft.irfft(spec * g, len(x))


def moving_low(x, f0, f1):
    """Noise that gets darker or brighter over time: blend of fixed filters."""
    n = 6
    out = np.zeros_like(x)
    pos = np.linspace(0, n - 1, len(x))
    for i in range(n):
        f = f0 * (f1 / f0) ** (i / (n - 1))
        out += band(x, hi=f) * np.clip(1 - np.abs(pos - i), 0, 1)
    return out


def mix(*parts):
    n = max(len(p) for p in parts)
    out = np.zeros(n)
    for p in parts:
        out[: len(p)] += p
    return out


def late(x, sec):
    return np.concatenate([np.zeros(int(sec * SR)), x])


def room(x, sec=0.35, amount=0.2):
    ir = noise(sec) * np.exp(-t_of(sec) * 7 / sec)
    ir = band(ir, lo=300, hi=5000)
    ir /= np.sqrt(np.sum(ir ** 2))
    n = len(x) + len(ir)
    wet = np.fft.irfft(np.fft.rfft(x, n) * np.fft.rfft(ir, n), n)
    return mix(x, wet * amount)


def tone(f, sec, rate, harmonics=((1, 1.0),)):
    t = t_of(sec)
    return sum(a * np.sin(2 * np.pi * f * h * t) for h, a in harmonics) * decay(sec, rate)


BELL = ((1, 1.0), (2.0, 0.45), (3.01, 0.22), (5.4, 0.1))


def midi(n):
    return 440.0 * 2 ** ((n - 69) / 12)


# --- Effects ---------------------------------------------------------------------------------

def effects():
    fx = {}
    # The ship
    fx["dash"] = room(mix(moving_low(noise(0.34), 7000, 500) * swell(0.34, 0.12) * 1.0,
                          np.sin(sweep(240, 62, 0.28)) * decay(0.28, 9) * 0.9,
                          np.tanh(np.sin(sweep(118, 34, 0.42)) * 2.5) * decay(0.42, 8) * 0.8), 0.25, 0.12)   # the kick in the back
    fx["thrust"] = moving_low(noise(0.24), 3800, 900) * swell(0.24, 0.15)
    fx["empty"] = mix(tone(150, 0.12, 30, ((1, 1), (3, 0.4))), late(tone(118, 0.16, 26, ((1, 1), (3, 0.4))), 0.08))
    fx["refund"] = mix(tone(midi(84), 0.22, 18, BELL) * 0.7, late(tone(midi(91), 0.3, 14, BELL) * 0.6, 0.05))
    fx["ready"] = tone(midi(79), 0.2, 20, ((1, 1), (2, 0.25))) * 0.6
    fx["hurt"] = room(mix(np.tanh(saw(sweep(190, 55, 0.35)) * 2.2) * decay(0.35, 9) * 0.6,
                          band(noise(0.3), hi=2600) * decay(0.3, 13)), 0.3, 0.15)
    fx["heal"] = mix(*[late(tone(midi(n), 0.4, 9, ((1, 1), (2, 0.2))) * 0.5, 0.07 * i) for i, n in enumerate((67, 71, 74))])
    fx["barrier"] = room(mix(tone(midi(76), 0.5, 8, ((1, 1), (1.5, 0.6), (2.98, 0.3))), band(noise(0.12), lo=2500) * decay(0.12, 40)), 0.4, 0.3)
    fx["low_hull"] = mix(tone(620, 0.12, 14, ((1, 1), (2, 0.3))), late(tone(620, 0.16, 14, ((1, 1), (2, 0.3))), 0.16)) * 0.7

    # Hits
    fx["hit"] = mix(band(noise(0.14), hi=1500) * decay(0.14, 32), np.sin(sweep(170, 70, 0.14)) * decay(0.14, 24) * 0.7)
    fx["perfect"] = room(mix(band(noise(0.2), hi=5200) * decay(0.2, 26) * 0.8, np.sin(sweep(210, 46, 0.34)) * decay(0.34, 11) * 1.2,
                             np.tanh(np.sin(sweep(150, 30, 0.5)) * 3.0) * decay(0.5, 7.5) * 0.9,
                             tone(midi(83), 0.5, 11, ((1, 0.5), (1.503, 0.35), (2.76, 0.3), (5.4, 0.12)))), 0.4, 0.2)
    fx["shield"] = room(tone(430, 0.45, 10, ((1, 0.8), (1.47, 0.7), (2.09, 0.5), (2.94, 0.35), (4.1, 0.2))), 0.3, 0.2)
    fx["crash"] = room(mix(band(noise(0.3), hi=3000) * decay(0.3, 15), tone(210, 0.3, 16, ((1, 0.6), (1.53, 0.5), (2.41, 0.4)))), 0.25, 0.15)
    fx["kill"] = room(mix(moving_low(noise(0.55), 5000, 260) * decay(0.55, 7.5), np.sin(sweep(130, 38, 0.45)) * decay(0.45, 8)), 0.4, 0.2)
    fx["kill_small"] = mix(moving_low(noise(0.26), 6500, 700) * decay(0.26, 15), np.sin(sweep(320, 90, 0.18)) * decay(0.18, 20) * 0.7)
    fx["explosion"] = room(mix(moving_low(noise(1.1), 4200, 130) * decay(1.1, 4.2), np.sin(sweep(92, 27, 0.9)) * decay(0.9, 4.5) * 1.3), 0.7, 0.3)
    fx["rock"] = room(mix(band(noise(0.22), lo=150, hi=1100) * decay(0.22, 20) * 1.3, np.sin(sweep(150, 58, 0.24)) * decay(0.24, 15)), 0.3, 0.15)
    fx["shatter"] = mix(*[late(band(noise(0.16), lo=250, hi=1800 + 500 * i) * decay(0.16, 24), 0.045 * i) for i in range(5)])
    fx["chain"] = tone(midi(72), 0.24, 14, ((1, 1), (2, 0.4), (4, 0.12))) * 0.8
    fx["deflect"] = room(mix(np.sin(sweep(700, 2100, 0.12)) * decay(0.12, 16), tone(1500, 0.25, 18, BELL) * 0.4), 0.25, 0.2)
    fx["mark"] = mix(tone(midi(81), 0.09, 24), late(tone(midi(86), 0.16, 20), 0.07))
    fx["broadside"] = mix(*[late(mix(band(noise(0.16), hi=2600) * decay(0.16, 25), np.sin(sweep(260, 70, 0.14)) * decay(0.14, 20)), 0.028 * i) for i in range(3)])
    fx["blast"] = room(mix(moving_low(noise(0.45), 3000, 300) * swell(0.45, 0.08), np.sin(sweep(160, 45, 0.4)) * decay(0.4, 9)), 0.3, 0.2)
    fx["slow"] = np.sin(sweep(620, 130, 0.7) + 2.0 * np.sin(sweep(9, 3, 0.7))) * swell(0.7, 0.1) * 0.8

    # Enemies and hazards
    fx["shot"] = mix(np.sin(sweep(880, 260, 0.16)) * decay(0.16, 17), band(noise(0.06), lo=900) * decay(0.06, 50) * 0.4)
    fx["harpoon"] = mix(saw(sweep(180, 720, 0.22)) * decay(0.22, 11) * 0.45, band(noise(0.22), lo=700, hi=5000) * decay(0.22, 14) * 0.7)
    fx["hooked"] = mix(tone(300, 0.4, 9, ((1, 0.8), (1.41, 0.7), (2.2, 0.4))), late(np.tanh(saw(sweep(110, 84, 0.3)) * 2) * decay(0.3, 8) * 0.4, 0.03))
    fx["mine"] = fx["explosion"][: int(0.9 * SR)] * np.linspace(1, 0, int(0.9 * SR)) ** 0.5
    fx["kick"] = mix(tone(520, 0.2, 18, ((1, 0.8), (1.6, 0.5), (2.7, 0.3))), np.sin(sweep(260, 90, 0.16)) * decay(0.16, 18))
    crackle = noise(0.5) * (rng.uniform(0, 1, int(0.5 * SR)) > 0.985)
    fx["thunder"] = room(mix(band(noise(0.1), lo=1500) * decay(0.1, 30) * 1.4, band(crackle, lo=500) * decay(0.5, 7) * 3,
                             moving_low(noise(1.2), 2400, 90) * decay(1.2, 3.6)), 0.8, 0.35)
    fx["fire"] = moving_low(noise(0.8), 900, 2600) * swell(0.8, 0.2) + np.sin(sweep(80, 48, 0.8)) * swell(0.8, 0.15) * 0.5
    fx["cut"] = room(mix(np.sin(sweep(2400, 190, 0.3)) * decay(0.3, 10) * 0.7, band(noise(0.25), lo=2200) * decay(0.25, 20)), 0.3, 0.25)
    fx["wind"] = band(noise(0.9), lo=260, hi=1300) * swell(0.9, 0.35) * 1.5
    fx["warn"] = mix(*[late(np.tanh(saw(sweep(f, f * 0.97, 0.26)) * 1.6) * swell(0.26, 0.2) * 0.45, 0.28 * i) for i, f in enumerate((196, 196))])
    fx["boss"] = room(mix(np.tanh(saw(sweep(74, 52, 1.5)) * 2.5) * swell(1.5, 0.25) * 0.5, np.tanh(saw(sweep(111, 78, 1.5)) * 2.5) * swell(1.5, 0.3) * 0.35,
                          moving_low(noise(1.5), 300, 1500) * swell(1.5, 0.4) * 0.5), 1.0, 0.4)
    fx["bite"] = room(mix(band(noise(0.1), hi=4200) * decay(0.1, 35), tone(170, 0.35, 12, ((1, 1), (1.36, 0.8), (2.3, 0.5)))), 0.3, 0.2)

    # Menus and the run
    fx["hover"] = tone(midi(88), 0.05, 60) * 0.5
    fx["click"] = mix(tone(midi(76), 0.08, 40), late(tone(midi(83), 0.1, 34), 0.03)) * 0.8
    fx["orb"] = room(mix(*[late(tone(midi(n), 0.7, 6, BELL) * 0.5, 0.06 * i) for i, n in enumerate((69, 76, 81, 88))]), 0.6, 0.35)
    fx["upgrade"] = room(mix(*[late(tone(midi(n), 0.6, 6.5, ((1, 1), (2, 0.4), (3, 0.15))) * 0.5, 0.075 * i) for i, n in enumerate((62, 69, 74, 78))]), 0.6, 0.3)
    fx["wave"] = room(mix(tone(midi(57), 0.5, 6, ((1, 1), (2, 0.5), (3, 0.3))), late(tone(midi(64), 0.6, 5, ((1, 1), (2, 0.5), (3, 0.3))), 0.13)) * 0.6, 0.5, 0.3)
    fx["win"] = room(mix(*[late(tone(midi(n), 1.1, 3.4, ((1, 1), (2, 0.5), (3, 0.25), (4, 0.1))) * 0.45, s) for n, s in
                           ((62, 0), (66, 0), (69, 0), (69, 0.2), (74, 0.4), (78, 0.4), (81, 0.4))]), 0.9, 0.35)
    fx["lose"] = room(mix(*[late(tone(midi(n), 1.3, 2.8, ((1, 1), (2, 0.35), (3, 0.2))) * 0.5, 0.28 * i) for i, n in enumerate((62, 58, 55, 50))]), 0.9, 0.35)

    # The first boss (last in the list, so the noise in the others stays as it was)
    fx["clash"] = room(mix(band(noise(0.12), hi=6500) * decay(0.12, 26) * 1.2, np.sin(sweep(150, 30, 0.9)) * decay(0.9, 4.2) * 1.5,
                           tone(196, 1.2, 3.4, ((1, 0.7), (1.48, 0.6), (2.11, 0.5), (2.97, 0.35), (4.2, 0.22), (5.6, 0.12)))), 0.9, 0.35)
    fx["tear"] = room(mix(band(noise(0.5), lo=300, hi=4200) * decay(0.5, 8) * (0.6 + 0.4 * np.sign(np.sin(sweep(95, 40, 0.5)))),
                          np.tanh(saw(sweep(320, 60, 0.4)) * 2) * decay(0.4, 9) * 0.4, late(np.sin(sweep(120, 34, 0.5)) * decay(0.5, 8), 0.06)), 0.4, 0.2)
    fx["power_down"] = room(mix(np.tanh(saw(sweep(420, 38, 0.75)) * 1.6) * decay(0.75, 3.6) * 0.6, band(noise(0.18), lo=1500) * decay(0.18, 22) * 0.7,
                                late(np.sin(sweep(90, 32, 0.5)) * decay(0.5, 6), 0.05)), 0.5, 0.25)
    fx["power_up"] = room(mix(*[late(band(noise(0.05), lo=1800) * decay(0.05, 60) * 0.5, s) for s in (0.0, 0.09, 0.18, 0.27)],
                              np.tanh(saw(sweep(45, 300, 0.42)) * 1.5) * np.linspace(0.1, 1, len(sweep(45, 300, 0.42))) * 0.5,
                              late(tone(110, 0.5, 6, ((1, 0.9), (2, 0.5), (3, 0.3))), 0.4)), 0.5, 0.25)

    # The jump between two sectors: the ground crumbles away upward, then the next one drops into place.
    crumbs = [late(tone(midi(n), 0.16, 26, BELL) * (0.5 - 0.02 * i), 0.055 * i) for i, n in enumerate((57, 64, 60, 67, 62, 71, 66, 74, 69, 78, 73, 81))]
    fx["dissolve"] = room(mix(*crumbs, moving_low(noise(1.1), 400, 5200) * swell(1.1, 0.7) * 0.4, np.sin(sweep(60, 210, 1.0)) * swell(1.0, 0.8) * 0.5), 0.8, 0.35)
    fx["arrive"] = room(mix(np.sin(sweep(130, 38, 0.8)) * decay(0.8, 4) * 1.1, moving_low(noise(1.2), 5200, 300) * decay(1.2, 3) * 0.6,
                            *[late(tone(midi(n), 0.9, 4.5, BELL) * 0.4, 0.07 * i) for i, n in enumerate((62, 69, 74, 81))]), 0.9, 0.35)

    # Loudness: the level each effect should have next to the others (RMS of its loudest 100 ms).
    level = {"hover": -34, "click": -27, "ready": -31, "refund": -28, "chain": -26, "shot": -29, "thrust": -26, "mark": -27, "heal": -26,
             "perfect": -16, "explosion": -14, "mine": -15, "thunder": -15, "boss": -17, "hurt": -17, "kill": -18, "dash": -21,
             "wind": -26, "dissolve": -20, "arrive": -17, "empty": -25, "win": -19, "lose": -19, "warn": -22, "low_hull": -25, "clash": -13, "tear": -16, "power_down": -18, "power_up": -21, "hit": -21, "kill_small": -21}
    out = os.path.join(ROOT, "sfx")
    os.makedirs(out, exist_ok=True)
    for name, x in fx.items():
        x = band(np.concatenate([x, np.zeros(400)]), lo=28)
        fade = min(len(x), int(0.02 * SR))
        x[-fade:] *= np.linspace(1, 0, fade)
        win = int(0.1 * SR)
        energy = np.convolve(x ** 2, np.ones(win) / win, "valid") if len(x) > win else np.array([np.mean(x ** 2)])
        x *= 10 ** (level.get(name, -20) / 20) / np.sqrt(energy.max())
        x = np.tanh(x / 0.9) * 0.9   # soft limit
        with wave.open(os.path.join(out, name + ".wav"), "wb") as f:
            f.setnchannels(1)
            f.setsampwidth(2)
            f.setframerate(SR)
            f.writeframes((x * 32767).astype("<i2").tobytes())
    print(len(fx), "effects")


# --- Music ------------------------------------------------------------------------------------

class Loop:
    """A stereo loop. Notes and echoes that run past the end wrap around to the start."""

    def __init__(self, bpm, bars):
        self.beat = 60.0 / bpm
        self.n = int(round(bars * 4 * self.beat * SR))
        self.dry = np.zeros((2, self.n))
        self.wet = np.zeros((2, self.n))

    def add(self, x, beat, gain=1.0, pan=0.0, send=0.0):
        at = int(round(beat * self.beat * SR)) % self.n
        idx = (at + np.arange(len(x))) % self.n
        for c, g in enumerate((np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4))):
            np.add.at(self.dry[c], idx, x * gain * g)
            if send:
                np.add.at(self.wet[c], idx, x * gain * g * send)

    def finish(self, echo=0.75):
        out = self.dry.copy()
        # Echo and reverb by circular convolution, so tails wrap around too.
        for c in range(2):
            ir = np.zeros(self.n)
            step = int(echo * self.beat * SR)
            for k in range(1, 5):
                ir[(k * step + (c * 90)) % self.n] += 0.42 ** k
            tail = np.random.default_rng(11 + c).normal(0, 1, int(2.4 * SR)) * np.exp(-t_of(2.4) * 2.6)
            tail = band(tail, lo=250, hi=4200)
            ir[: len(tail)] += tail / np.sqrt(np.sum(tail ** 2)) * 0.6
            out[c] += np.fft.irfft(np.fft.rfft(self.wet[c]) * np.fft.rfft(ir), self.n)
        return out


def pad(freqs, sec, bright):
    n = int(sec * SR)
    t = np.arange(n) / SR
    x = np.zeros(n)
    for f in freqs:
        for d in (-0.35, 0.0, 0.4):
            x += saw(2 * np.pi * f * 2 ** (d / 60) * t + f + d)
    x = band(x, lo=110, hi=bright, slope=1.2)
    a = int(0.45 * SR)
    env = np.ones(n)
    env[:a] = np.linspace(0, 1, a) ** 1.5
    env[-a:] = np.linspace(1, 0, a) ** 1.5
    return x * env / (3 * len(freqs))


def pluck(f, sec=0.42, bright=2600):
    t = t_of(sec)
    x = saw(2 * np.pi * f * t) * 0.6 + np.sin(2 * np.pi * f * t)
    return band(x, hi=bright) * decay(sec, 9)


def bass(f, sec, bright=520, drive=1.6):
    t = t_of(sec)
    x = np.tanh((saw(2 * np.pi * f * t) + 0.8 * np.sin(2 * np.pi * f * t)) * drive)
    env = np.minimum(t / 0.004, 1) * np.exp(-t * 2.2) * np.clip((sec - t) / 0.03, 0, 1)
    return band(x, hi=bright) * env


KICK = np.sin(sweep(150, 44, 0.3, 0.5)) * decay(0.3, 13)
SNARE = mix(band(noise(0.22), lo=900, hi=7500) * decay(0.22, 19), np.sin(sweep(230, 160, 0.12)) * decay(0.12, 26) * 0.7)
HAT = band(noise(0.06), lo=7000) * decay(0.06, 70)
OPEN = band(noise(0.22), lo=6500) * decay(0.22, 17)
TOM = np.sin(sweep(170, 72, 0.32)) * decay(0.32, 11)


def song(bpm, chords, scale, mood, fight, seed):
    """chords: (root, [notes]) per 2 bars, 16 bars. scale: notes the melody picks from."""
    r = np.random.default_rng(seed)
    bars = 2 * len(chords)
    s = Loop(bpm, bars)
    bright = 1500 if not fight else 2300
    motif = [int(r.integers(0, len(scale))) for _ in range(6)]
    for i, (root, notes) in enumerate(chords):
        b = i * 8
        sec = 8 * s.beat + 0.45
        for c, pan in ((0, -0.55), (1, 0.55)):
            s.add(pad([midi(n) * (1 + 0.0015 * c) for n in notes], sec, bright), b, 0.5 if not fight else 0.36, pan, 0.5)
        if not fight:
            s.add(bass(midi(root), 7.5 * s.beat, 260, 1.0), b, 0.34)
            # A few bells: the same short figure, moved with the harmony.
            for k, m in enumerate(motif):
                if (k + i) % 3 == 0 and k > 2:
                    continue
                at = b + (0, 1.5, 3, 4, 5.5, 6.5)[k]
                n = min(notes, key=lambda x: abs((x - scale[m]) % 12)) + 12 if k == 0 else scale[(m + i) % len(scale)] + 12
                s.add(tone(midi(n), 1.6, 3.2, ((1, 1), (2, 0.3), (3, 0.1))), at, 0.16, 0.5 * (-1) ** k, 0.9)
            for k in range(8):
                s.add(HAT, b + k + 0.5, 0.05, 0.3, 0.3)
        else:
            pattern = mood["bass"]
            for bar in range(2):
                for k, step in enumerate(pattern):
                    if step is None:
                        continue
                    s.add(bass(midi(root + step), s.beat * 0.5, 620 + 200 * (k % 3 == 0)), b + bar * 4 + k * 0.5, 0.52)
            up = sorted(notes) + [notes[0] + 12, notes[1] + 12]
            for k in range(32):
                if mood["arp"][k % len(mood["arp"])]:
                    n = up[(k * mood["stride"] + i) % len(up)] + 12
                    s.add(pluck(midi(n), 0.3, 2200 + 900 * np.sin(np.pi * (b + k / 4) / (bars * 2)) ** 2), b + k / 4, 0.17, 0.6 * np.sin(k * 0.9), 0.45)
            if i >= len(chords) // 2:   # the second half has a lead line
                for k, m in enumerate(motif):
                    at = b + (0, 1.5, 3, 4, 5.5, 6.5)[k]
                    f = midi(scale[(m + i) % len(scale)] + 12)
                    ln = 1.2 * s.beat
                    t = t_of(ln)
                    v = saw(2 * np.pi * f * t + 0.12 * np.sin(2 * np.pi * 5.5 * t))
                    s.add(band(v, lo=200, hi=2600) * np.minimum(t / 0.02, 1) * np.exp(-t * 2.0) * np.clip((ln - t) / 0.05, 0, 1), at, 0.16, -0.15, 0.8)
            for beat in range(8):
                for k in mood["kick"]:
                    if k // 4 == beat % 4:
                        s.add(KICK, b + beat + (k % 4) / 4, 0.85)
                if beat % 2 == 1:
                    s.add(SNARE, b + beat, 0.42, 0.05, 0.18)
                for h in range(4 if mood["busy"] else 2):
                    s.add(HAT, b + beat + h / (4 if mood["busy"] else 2), 0.16 if h % 2 else 0.24, 0.25)
                if beat % 4 == 3:
                    s.add(OPEN, b + beat + 0.5, 0.16, -0.3)
            if i % 4 == 3:
                for k in range(4):
                    s.add(TOM * 1.0, b + 7 + k / 4, 0.4, -0.4 + 0.27 * k, 0.2)
    return s.finish()


def save(name, x, rms_db):
    x = np.stack([band(c, lo=30, hi=15000) for c in x])
    x *= 10 ** (rms_db / 20) / np.sqrt(np.mean(x ** 2))
    x = np.tanh(x / 0.95) * 0.95
    out = os.path.join(ROOT, "music")
    os.makedirs(out, exist_ok=True)
    raw = (np.clip(x, -1, 1).T * 32767).astype("<i2").tobytes()
    subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-f", "s16le", "-ar", str(SR), "-ac", "2", "-i", "-",
                    "-c:a", "libvorbis", "-q:a", "3", os.path.join(out, name + ".ogg")], input=raw, check=True)
    print(name, "%.1f s" % (x.shape[1] / SR))


def music():
    # Cloud Sea: open and hopeful. Ember Reach: heavy, low. The Loom: tense, uneven.
    sea = [(45, [57, 60, 64, 71]), (41, [57, 60, 65, 69]), (48, [55, 60, 64, 67]), (43, [55, 59, 62, 69]),
           (45, [57, 60, 64, 71]), (38, [57, 62, 65, 69]), (41, [57, 60, 65, 67]), (43, [55, 59, 62, 67])]
    ember = [(38, [57, 62, 65, 69]), (38, [57, 62, 65, 67]), (46, [58, 62, 65, 69]), (45, [57, 61, 64, 67]),
             (38, [57, 62, 65, 69]), (43, [58, 62, 67, 69]), (46, [58, 62, 65, 67]), (45, [57, 61, 64, 69])]
    loom = [(42, [57, 61, 66, 68]), (42, [57, 61, 66, 71]), (38, [57, 62, 66, 69]), (37, [56, 61, 65, 71]),
            (42, [57, 61, 66, 68]), (35, [59, 62, 66, 69]), (38, [57, 62, 66, 68]), (37, [56, 61, 65, 68])]
    boss = [(40, [55, 59, 64, 67]), (40, [55, 60, 64, 66]), (36, [55, 60, 64, 67]), (35, [54, 59, 63, 69]),
            (40, [55, 59, 64, 71]), (43, [55, 59, 62, 67]), (36, [55, 60, 64, 71]), (35, [54, 59, 63, 66])]
    moods = {
        "sea": {"bass": (0, None, 0, 12, None, 0, 7, 12), "arp": (1, 0, 1, 1, 0, 1, 1, 0), "stride": 1, "kick": (0, 6, 8, 11), "busy": False},
        "ember": {"bass": (0, 0, None, 0, 1, None, 0, -2), "arp": (1, 0, 0, 1, 0, 0, 1, 0), "stride": 2, "kick": (0, 3, 8, 10), "busy": False},
        "loom": {"bass": (0, None, 0, 0, None, 0, 8, 7), "arp": (1, 1, 0, 1, 1, 0, 1, 0, 1, 1, 0, 1, 0, 1, 1, 0), "stride": 3, "kick": (0, 5, 8, 14), "busy": True},
        "boss": {"bass": (0, 0, 12, 0, 0, 10, 0, 7), "arp": (1, 1, 1, 0), "stride": 2, "kick": (0, 4, 8, 12), "busy": True},
    }
    scales = {"sea": [57, 60, 62, 64, 67, 69], "ember": [57, 58, 62, 64, 65, 69], "loom": [57, 61, 62, 66, 68, 69], "boss": [55, 59, 60, 64, 66, 67]}
    for k, (name, bpm, chords) in enumerate((("sea", 108, sea), ("ember", 112, ember), ("loom", 118, loom))):
        save(name + "_calm", song(bpm, chords, scales[name], moods[name], False, 20 + k), -23)
        save(name + "_fight", song(bpm, chords, scales[name], moods[name], True, 20 + k), -19)
    save("boss", song(136, boss, scales["boss"], moods["boss"], True, 31), -18)


if __name__ == "__main__":
    what = sys.argv[1:] or ["effects", "music"]
    if "effects" in what:
        effects()
    if "music" in what:
        music()
