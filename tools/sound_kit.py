"""What every sound of the game is made of, effects and music alike. This is what makes them one set:

  one key     Everything is on the white keys. Effects with a pitch use A, D, E and G (and C to
              climb), which fit every track.
  one metal   strike(): the same seven modes, whether it is a bell, a clank or a hull that folds.
  one low end thump(): every blow, explosion and kick drum.
  one voice   hum(): engines, fire, horns and the bass of the music.
  one room    room(): the same walls for all, only more or less of them.
"""
import numpy as np

SR = 44100
rng = np.random.default_rng(7)


# --- Basics -----------------------------------------------------------------------------------

def t_of(sec):
    return np.arange(int(sec * SR)) / SR


def midi(n):
    return 440.0 * 2 ** ((n - 69) / 12)


def sweep(f0, f1, sec, curve=1.0):
    """Phase of a tone that glides from f0 to f1."""
    x = np.linspace(0.0, 1.0, int(sec * SR), endpoint=False) ** curve
    return np.cumsum(f0 * (f1 / f0) ** x) / SR * 2 * np.pi


def saw(phase):
    """A sawtooth with rounded jumps (polyBLEP): sharp ones add false notes high up."""
    x = phase / (2 * np.pi) + 0.5
    at = x - np.floor(x)
    step = np.clip(np.gradient(x), 1e-6, 0.4)
    out = 2.0 * at - 1.0
    a, b = at / step, (at - 1.0) / step
    out -= np.where(at < step, 2 * a - a * a - 1, 0.0)
    out -= np.where(at > 1.0 - step, b * b + 2 * b + 1, 0.0)
    return out


def noise(sec, r=None):
    return (r or rng).uniform(-1, 1, int(sec * SR))


def decay(sec, rate, attack=0.002):
    t = t_of(sec)
    return np.minimum(t / attack, 1.0) * np.exp(-t * rate)


def swell(sec, peak=0.5):
    x = np.linspace(0, 1, int(sec * SR), endpoint=False)
    return np.where(x < peak, x / peak, (1 - x) / (1 - peak)) ** 1.5


def fast(n):
    """The next length that a Fourier transform is quick with (no prime factor above 7)."""
    while True:
        m = n
        for p in (2, 3, 5, 7):
            while m % p == 0:
                m //= p
        if m == 1:
            return n
        n += 1


def band(x, lo=None, hi=None, slope=2.0):
    """Smooth low cut / high cut in the frequency domain. A loop, whose length is a fast() one, wraps
    around and keeps its seam."""
    n = fast(len(x))
    spec = np.fft.rfft(x, n)
    f = np.fft.rfftfreq(n, 1 / SR)
    g = np.ones_like(f)
    if hi:
        g *= 1.0 / (1.0 + (f / hi) ** (2 * slope))
    if lo:
        g *= 1.0 - 1.0 / (1.0 + (f / lo) ** (2 * slope))
    return np.fft.irfft(spec * g, n)[: len(x)]


def mix(*parts):
    out = np.zeros(max(len(p) for p in parts))
    for p in parts:
        out[: len(p)] += p
    return out


def late(x, sec):
    return np.concatenate([np.zeros(int(sec * SR)), x])


# --- The materials ----------------------------------------------------------------------------

## ratio, loudness, how much faster than the lowest one it dies
METAL = ((1.0, 1.0, 1.0), (2.0, 0.62, 1.25), (2.99, 0.45, 1.6), (4.21, 0.32, 2.1), (5.43, 0.24, 2.8), (6.79, 0.15, 3.6), (8.21, 0.1, 4.6))


def strike(note, sec, rate, hard=0.5, bent=0.0, r=None):
    """Struck metal. `rate`: small rings, large clanks. `hard`: 0 a soft mallet, 1 steel on steel.
    `bent`: a hull that is out of shape has lost its tuning."""
    r = r or rng
    t = t_of(sec)
    out = np.zeros(len(t))
    for k, (ratio, loud, damp) in enumerate(METAL):
        f = midi(note) * ratio * (1 + bent * r.uniform(-1, 1))
        if f > 13000:
            continue
        # Every mode is a close pair, so what rings also shimmers.
        pair = np.sin(2 * np.pi * f * t) + 0.55 * np.sin(2 * np.pi * f * 1.0016 * t + 1.0)
        out += pair * loud * hard ** (0.5 * k) * np.exp(-t * rate * damp)
    return out * np.minimum(t / (0.0006 + 0.003 * (1 - hard)), 1.0) / 1.55


def thump(f0, f1, sec, rate, drive=1.5):
    return np.tanh(np.sin(sweep(f0, f1, sec, 0.6)) * drive) / np.tanh(drive) * decay(sec, rate)


def air(sec, f0, f1):
    """Rushing air that gets darker or brighter on the way."""
    x = band(noise(sec), lo=90)
    n = 6
    out = np.zeros_like(x)
    pos = np.linspace(0, n - 1, len(x))
    for i in range(n):
        out += band(x, hi=f0 * (f1 / f0) ** (i / (n - 1))) * np.clip(1 - np.abs(pos - i), 0, 1)
    return out


def hum(phase, bright=600, drive=1.6):
    """The voice of everything that burns, pulls or threatens."""
    return band(np.tanh((saw(phase) + 0.8 * np.sin(phase)) * drive), hi=bright)


def fold(sec, r, first=0.004, last=0.022, lo=330, hi=1900):
    """Metal that gives way: it catches and slips, ever more slowly, and each slip knocks a bent plate."""
    out = np.zeros(int(sec * SR))
    at = 0.0
    while at < sec - 0.03:
        far = at / sec
        note = 69 + 12 * np.log2(lo * (hi / lo) ** r.uniform() / 440)
        piece = strike(note, 0.05, r.uniform(45, 110), 1.0, 0.13, r)
        grit = band(noise(0.012, r), lo=700, hi=6500) * decay(0.012, 260, 0.0003)
        i = int(at * SR)
        slip = (mix(piece * 0.6, grit * 1.6) * r.uniform(0.45, 1.0) * np.exp(-far * 2.6))[: len(out) - i]
        out[i: i + len(slip)] += slip
        at += (first + (last - first) * far) * r.uniform(0.55, 1.6)
    return np.tanh(out * 1.8)


def walls(sec, seed=0):
    """The room as an impulse: a few near walls, then a tail."""
    r = np.random.default_rng(1100 + seed)
    ir = band(r.normal(0, 1, int(sec * SR)), lo=240, hi=4200) * np.exp(-t_of(sec) * 6.5 / sec)
    ir /= np.sqrt(np.sum(ir ** 2))
    for ms, loud in ((11, 0.4), (19, -0.3), (31, 0.24), (47, -0.17)):
        ir[int(ms * SR / 1000) + 20 * seed] += loud
    return ir


ROOM = walls(0.9)


def room(x, amount=0.2):
    n = fast(len(x) + len(ROOM))
    return mix(x, np.fft.irfft(np.fft.rfft(x, n) * np.fft.rfft(ROOM, n), n) * amount)
