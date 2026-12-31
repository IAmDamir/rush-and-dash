"""The soundtrack: seven loops, played with the same materials as the effects (see sound_kit.py).

What drives a fight forward: a kick on every beat, a galloping bass on one low note, a figure in
sixteenths that keeps leaning on the half tone above its note, a clock that never stops, and a rise into
every new section. The calm loop of a sector keeps the tempo, the clock and a heartbeat, so choosing
the next stop is a held breath and not a rest.

Loops are rendered "in a circle": notes and echoes that run past the end continue at the start. A
fight loop is exactly twice as long as its calm loop and repeats the same chords, so the game can fade
between them at any moment.
"""
import numpy as np

from sound_kit import SR, air, band, decay, fast, hum, midi, mix, noise, saw, strike, sweep, t_of, thump, walls

CALM_BARS = 16
FIGHT_BARS = 32


class Loop:
    def __init__(self, bpm, bars):
        short = fast(int(CALM_BARS * 4 * 60.0 / bpm * SR))
        self.beat = short / SR / (CALM_BARS * 4)   # a hair slower than asked for
        self.n = short * (bars // CALM_BARS)
        self.drums = np.zeros((2, self.n))
        self.body = np.zeros((2, self.n))   # everything that makes way for the kick
        self.wet = np.zeros((2, self.n))
        self.push = np.zeros(self.n)
        self.known = {}

    def once(self, key, make):
        """Notes come back many times, so each is made once."""
        if key not in self.known:
            self.known[key] = make()
        return self.known[key]

    def add(self, x, beat, gain=1.0, pan=0.0, send=0.0, drum=False):
        at = int(round(beat * self.beat * SR)) % self.n
        to = self.drums if drum else self.body
        for c, g in enumerate((np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4))):
            done = 0
            while done < len(x):
                i = (at + done) % self.n
                part = x[done: done + self.n - i] * gain * g
                to[c, i: i + len(part)] += part
                if send:
                    self.wet[c, i: i + len(part)] += part * send
                done += len(part)

    def kick(self, x, beat, gain, push):
        self.add(x, beat, gain, drum=True)
        dip = push * np.exp(-t_of(0.22) * 14)
        idx = (int(round(beat * self.beat * SR)) + np.arange(len(dip))) % self.n
        self.push[idx] = np.maximum(self.push[idx], dip)

    def finish(self):
        out = np.zeros((2, self.n))
        for c in range(2):
            ir = np.zeros(self.n)
            step = int(0.75 * self.beat * SR)
            for k in range(1, 4):
                ir[k * step + c * 90] += 0.36 ** k
            tail = walls(1.8, c)
            ir[: len(tail)] += tail * 0.6
            wet = np.fft.irfft(np.fft.rfft(self.wet[c]) * np.fft.rfft(ir), self.n)
            out[c] = self.drums[c] + (self.body[c] + wet) * (1 - self.push)
        return out


# --- Instruments ------------------------------------------------------------------------------

def low(note, sec, bright, drive=1.7):
    """The bass: the hum of an engine, with an attack."""
    t = t_of(sec)
    return hum(2 * np.pi * midi(note) * t, bright, drive) * np.minimum(t / 0.004, 1) * np.exp(-t * 3.0) * np.clip((sec - t) / 0.02, 0, 1)


def bow(note, sec, bright):
    """A short, hard stroke of many strings."""
    t = t_of(sec)
    f = midi(note)
    x = sum(saw_at(f * d, t, p) for d, p in ((0.9955, 0.3), (1.0, 1.7), (1.0045, 4.1)))
    return band(x, lo=220, hi=bright) * np.minimum(t / 0.006, 1) * np.exp(-t * 9) * np.clip((sec - t) / 0.03, 0, 1) / 3


def saw_at(f, t, start=0.0):
    return saw(2 * np.pi * f * t + start)


def pad(notes, sec, bright, side):
    t = t_of(sec)
    x = sum(saw_at(midi(n) * (1 + d + 0.0012 * side), t, n + 9 * d) for n in notes for d in (-0.004, 0.0, 0.0045))
    a = int(0.35 * SR)
    env = np.ones(len(t))
    env[:a] = np.linspace(0, 1, a) ** 1.5
    env[-a:] = np.linspace(1, 0, a) ** 1.5
    return band(x, lo=130, hi=bright, slope=1.2) * env / (3 * len(notes))


def call(note, sec):
    """The lead: a horn that pushes into its note from below."""
    t = t_of(sec)
    f = midi(note) * (1 - 0.03 * np.exp(-t * 30)) * (1 + 0.004 * np.sin(2 * np.pi * 5.5 * t) * np.clip(t * 4 - 0.6, 0, 1))
    x = hum(np.cumsum(f) / SR * 2 * np.pi, 1700, 1.3)
    return band(x, lo=180) * np.minimum(t / 0.015, 1) * np.exp(-t * 1.6) * np.clip((sec - t) / 0.05, 0, 1)


KICK = mix(thump(155, 44, 0.26, 13, 1.8), band(noise(0.012), lo=1200, hi=7000) * decay(0.012, 300, 0.0004) * 0.35)
HEART = thump(95, 40, 0.24, 14, 1.2)
SNARE = mix(band(noise(0.2), lo=700, hi=6500) * decay(0.2, 20), thump(230, 150, 0.12, 24) * 0.6, strike(57, 0.2, 22, 0.8, 0.05) * 0.5)   # partly a hull that is hit
HAT = band(noise(0.05), lo=6000, hi=12000) * decay(0.05, 80)
TOM = mix(thump(170, 72, 0.3, 11, 1.6), strike(50, 0.2, 24, 0.6) * 0.25)
TICK = strike(88, 0.05, 90, 0.7)
TOCK = strike(81, 0.06, 80, 0.7)


# --- The songs --------------------------------------------------------------------------------

def add_clock(s, beats, gain):
    for k in range(beats * 2):
        s.add(TICK if k % 2 else TOCK, k / 2, gain * (1.0 if k % 2 == 0 else 0.7), 0.35 * (-1) ** k, 0.25)


def rise(s, to, beats, gain):
    """Air and a siren that lead up to beat `to`."""
    sec = beats * s.beat
    up = np.linspace(0, 1, int(sec * SR)) ** 2
    s.add(air(sec, 500, 6500) * up, to - beats, 0.5 * gain, 0.0, 0.3)
    s.add(hum(sweep(midi(57), midi(69), sec), 1500) * up, to - beats, 0.2 * gain, 0.0, 0.4)


def calm(song):
    s = Loop(song["bpm"], CALM_BARS)
    add_clock(s, CALM_BARS * 4, 0.17)
    for i, (root, notes) in enumerate(song["chords"]):
        b = i * 8
        for c in (0, 1):
            s.add(pad(notes, 8 * s.beat + 0.35, 1300, c), b, 0.5, c * 1.1 - 0.55, 0.5)
        for beat in range(0, 8, 2):   # a heartbeat
            s.kick(HEART, b + beat, 0.42, 0.15)
            s.kick(HEART, b + beat + 0.5, 0.25, 0.1)
        for k in range(16):           # the engine idles, but it runs
            s.add(s.once(("low", root), lambda: low(root, s.beat * 0.45, 420, 1.4)), b + k / 2, 0.24 if k % 4 == 0 else 0.16)
        for k, at in enumerate((0, 1.5, 3, 5.5)):
            n = song["cell"][(k * 3 + i) % len(song["cell"])]
            n = sorted(notes)[-1] if n is None else sorted(notes)[n % 3] + 12
            s.add(s.once(("bell", n), lambda: strike(n, 1.5, 3.4, 0.35)), b + at, 0.13, 0.5 * (-1) ** k, 0.8)
    return s.finish()


def fight(song):
    s = Loop(song["bpm"], FIGHT_BARS)
    chords = song["chords"] * 2
    add_clock(s, FIGHT_BARS * 4, 0.24)
    for i, (root, notes) in enumerate(chords):
        b = i * 8
        part = i // 4            # four sections of 8 bars: it starts, it fills up, it holds its breath, it breaks loose
        held = part == 2 and i % 4 < 2
        heat = (0.35, 0.7, 0.55, 1.0)[part] + 0.05 * (i % 4)
        triad = sorted(notes)

        # The gallop. It stays on the root, and only the end of the phrase moves.
        for k in range(32):
            if not song["gallop"][k % len(song["gallop"])]:
                continue
            n = root + (song["turn"][(k - 28) % 4] if k >= 28 else 12 if song["jumps"] and k % 16 == 14 else 0)
            hard = k % 4 == 0
            bright = round((600 + 1000 * heat) * (1.35 if hard else 1.0) * (0.6 if held else 1.0), -1)
            s.add(s.once(("low", n, bright), lambda: low(n, s.beat * 0.24, bright)), b + k / 4, 0.44 if hard else 0.38)
            if hard:
                s.add(s.once(("sub", n), lambda: thump(midi(n - 12), midi(n - 12), s.beat * 0.5, 5, 1.0)), b + k / 4, 0.12)

        # The figure in sixteenths. None is the half tone (or tone) that pulls away from the chord.
        lift = 12 if part in (1, 3) else 0
        for k in range(32):
            step = song["cell"][k % len(song["cell"])]
            n = triad[0] + song["lean"][i % len(song["lean"])] if step is None else triad[step % 3] + 12 * (step // 3)
            loud = 1.0 if k % 16 in song["accents"] else 0.55
            bright = 2200 + 300 * int(8 * heat * (0.6 + 0.4 * (k % 32) / 32))
            for octave, g in ((0, 1.0), (12, 0.45 if lift else 0.0)):
                if g:
                    s.add(s.once(("bow", n + octave, bright), lambda: bow(n + octave, s.beat * 0.3, bright)), b + k / 4,
                          0.85 * loud * g, (0.45 if octave else -0.3) * (1 if k % 2 else 0.6), 0.22)

        for c in (0, 1):
            s.add(pad(notes, 8 * s.beat + 0.35, 1100 + 900 * heat, c), b, 0.30 if not held else 0.45, c * 1.2 - 0.6, 0.4)

        # Horns: a stab where the chord changes, and calls in the last section.
        if part in (1, 3) or i % 2 == 0:
            for at in (0, 1.5) if part != 2 else (0,):
                for n in (root + 12, root + 19):
                    s.add(s.once(("stab", n), lambda: call(n, s.beat * 0.9)), b + at, 0.24, 0.2, 0.5)
        if part == 3:
            for at, step, beats in song["call"]:
                n = triad[step % 3] + 12 * (step // 3)
                s.add(s.once(("call", n, beats), lambda: call(n, s.beat * beats)), b + at, 0.34, -0.15, 0.55)

        # Drums
        for beat in range(8):
            if held:
                if beat % 2 == 0:
                    s.kick(HEART, b + beat, 0.9, 0.3)
                    s.kick(HEART, b + beat + 0.5, 0.55, 0.2)
            else:
                s.kick(KICK, b + beat, 0.7, 0.45)
                if beat % 2 == 1 and part > 0:
                    s.add(SNARE, b + beat, 0.62, 0.05, 0.2, True)
                for h in range(4):
                    if part > 0 or h % 2 == 0:
                        s.add(HAT, b + beat + h / 4, (0.30, 0.15, 0.40, 0.18)[h], 0.25, 0, True)
        if not held:
            for k in song["extra"]:
                s.kick(KICK, b + k, 0.45, 0.22)
                if part > 0:
                    s.add(TOM, b + k, 0.35, -0.35, 0.25, True)

        # Into the next section
        if i % 4 == 3:
            rise(s, b + 8, 8, 1.0 if part in (0, 2) else 0.7)
            for k in range(16):
                s.add(SNARE if part in (0, 2) else TOM, b + 4 + k / 4, 0.06 + 0.024 * k, 0.4 * np.sin(k), 0.2, True)
    return s.finish()


def songs():
    # Triads around middle C, a bass note under each, two bars long.
    Am, Bo, C, Dm, Em, F, G = ((57, 60, 64), (59, 62, 65), (60, 64, 67), (57, 62, 65), (59, 64, 67), (57, 60, 65), (59, 62, 67))
    return {
        # Cloud Sea: a chase in the open. A minor.
        "sea": {"bpm": 132, "chords": [(45, Am), (45, Am), (41, F), (43, G), (45, Am), (38, Dm), (41, F), (40, Em)],
                "gallop": (1, 0, 1, 1), "turn": (0, 0, 2, 3), "jumps": True, "cell": (0, 1, 2, 1, 0, 1, 2, 3, 0, 1, 2, 1, None, 0, 1, 2),
                "lean": (2, 2, 2, 1), "accents": (0, 3, 6, 8, 11, 14), "extra": (3.75, 6.5),
                "call": ((0, 2, 1.4), (1.5, 3, 1.4), (3, 4, 2.0), (5.5, 3, 0.9), (6.5, 2, 1.4))},
        # Ember Reach: heavy, over one low D.
        "ember": {"bpm": 136, "chords": [(38, Dm), (38, Dm), (38, F), (36, C), (38, Dm), (45, Am), (41, F), (40, Em)],
                  "gallop": (1, 1, 1, 0, 1, 0, 1, 1), "turn": (0, 3, 2, 0), "jumps": False, "cell": (0, None, 0, 1, 0, None, 0, 2),
                  "lean": (2, 2, 2, 2), "accents": (0, 3, 8, 11), "extra": (1.75, 5.75, 7.5),
                  "call": ((0, 1, 1.8), (2, 2, 0.9), (3, 1, 0.9), (4, 3, 2.2), (6.5, 2, 1.4))},
        # The Loom: E with the F right above it, and accents that never fall where the last ones did.
        "loom": {"bpm": 142, "chords": [(40, Em), (41, F), (40, Em), (38, Dm), (40, Em), (41, F), (43, G), (41, F)],
                 "gallop": (1, 0, 1, 1, 0, 1, 1, 0), "turn": (1, 0, 1, 0), "jumps": True, "cell": (0, 1, None, 2, 0, 1, None, 3, 2, 1, 0, None, 2, 1, 3, 2),
                 "lean": (1, 2, 1, 2), "accents": (0, 3, 6, 8, 11, 13), "extra": (2.75, 4.5, 6.25),
                 "call": ((0, 3, 0.9), (0.75, 2, 0.9), (2, 4, 1.8), (4, 3, 0.9), (4.75, 2, 0.9), (6, 1, 1.8))},
        # A boss: A minor pulled apart by B and F.
        "boss": {"bpm": 152, "chords": [(45, Am), (45, Am), (41, F), (47, Bo), (45, Am), (38, Dm), (41, Bo), (40, Em)],
                 "gallop": (1, 1, 1, 1), "turn": (0, 2, 3, 2), "jumps": True, "cell": (0, 2, 1, 2, None, 2, 1, 2, 0, 2, 1, 3, None, 3, 2, 1),
                 "lean": (2, 2, 2, 1), "accents": (0, 3, 6, 9, 12, 14), "extra": (1.5, 3.75, 5.5, 7.75),
                 "call": ((0, 3, 1.4), (1.5, 4, 1.4), (3, 5, 0.9), (4, 4, 1.8), (6, 3, 0.9), (7, 2, 0.9))},
    }


## name -> level (RMS, dB)
TRACKS = {"sea_calm": -23, "sea_fight": -19, "ember_calm": -23, "ember_fight": -19, "loom_calm": -23, "loom_fight": -19, "boss": -18}


def track(name):
    place, _, kind = name.partition("_")
    return (calm if kind == "calm" else fight)(songs()[place])
