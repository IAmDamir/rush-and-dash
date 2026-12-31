#!/usr/bin/env python3
"""Makes every sound and music loop of the game from scratch. No samples are used.

    python3 tools/make_sounds.py [effects] [fire] [music] [sea_calm] [boss] ...

Needs numpy, and ffmpeg for the music. Effects go to audio/sfx/*.wav, music to audio/music/*.ogg.
sound_kit.py holds what they are all made of. Read its header before adding a sound.
"""
import os
import struct
import subprocess
import sys
from concurrent.futures import ProcessPoolExecutor

import numpy as np

import sound_music
from sound_kit import (SR, air, band, decay, fold, hum, late, midi, mix, noise, rng, room, strike, sweep, swell, t_of, thump)

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "audio")

# Notes an effect may use
D3, E3, G3, A3, D4, E4, G4, A4, C5, D5, E5, G5, A5, D6, E6, G6, A6 = (50, 52, 55, 57, 62, 64, 67, 69, 72, 74, 76, 79, 81, 86, 88, 91, 93)


def notes(names, sec, rate, hard, gap):
    return mix(*[late(strike(n, sec, rate, hard), gap * i) for i, n in enumerate(names)])


def horn(note, sec, peak=0.2, bright=900, bend=0.97):
    f = midi(note)
    return hum(sweep(f, f * bend, sec), bright) * swell(sec, peak)


# --- Effects ----------------------------------------------------------------------------------

def ship_sounds():
    fx = {}
    fx["dash"] = room(mix(air(0.34, 7000, 500) * swell(0.34, 0.12), thump(240, 62, 0.28, 9, 1.0) * 0.8, thump(118, 34, 0.42, 8, 2.5) * 0.8), 0.12)
    fx["thrust"] = room(air(0.24, 3800, 900) * swell(0.24, 0.15), 0.08)
    fx["empty"] = room(mix(strike(D3, 0.12, 30, 0.4), late(strike(A3 - 12, 0.18, 24, 0.4), 0.08)), 0.08)
    fx["refund"] = room(notes((D6, A6), 0.4, 13, 0.35, 0.05), 0.15)
    fx["ready"] = room(strike(A5, 0.25, 18, 0.25), 0.12)
    fx["hurt"] = room(mix(hum(sweep(midi(G3), midi(A3 - 24), 0.35), 1500, 2.2) * decay(0.35, 9) * 0.6, fold(0.16, np.random.default_rng(3)) * 0.5,
                          thump(150, 45, 0.3, 11, 2.0) * 0.7), 0.15)
    fx["heal"] = room(notes((G4, A4, D5), 0.5, 7, 0.2, 0.07), 0.2)
    fx["barrier"] = room(mix(strike(E5, 0.6, 7, 0.6), strike(A5, 0.6, 7, 0.5) * 0.6, band(noise(0.1), lo=2500, hi=9000) * decay(0.1, 45) * 0.6), 0.25)
    fx["low_hull"] = room(notes((E5, E5), 0.16, 13, 0.45, 0.16), 0.1)
    fx["deflect"] = room(mix(strike(E6, 0.35, 13, 0.7), np.sin(sweep(700, 2100, 0.1)) * decay(0.1, 20) * 0.4), 0.2)
    fx["mark"] = room(notes((A5, D6), 0.2, 19, 0.35, 0.07), 0.12)
    fx["chain"] = room(mix(strike(A4, 0.32, 11, 0.45), thump(160, 80, 0.08, 40) * 0.3), 0.15)
    fx["slow"] = room(np.sin(sweep(midi(D5), midi(D3), 0.7) + 2.0 * np.sin(sweep(9, 3, 0.7))) * swell(0.7, 0.1), 0.2)
    fx["blast"] = room(mix(air(0.45, 3000, 300) * swell(0.45, 0.08), thump(160, 45, 0.4, 9)), 0.2)
    fx["broadside"] = room(mix(*[late(mix(band(noise(0.16), hi=2600) * decay(0.16, 25), thump(230, 65, 0.14, 20)), 0.028 * i) for i in range(3)]), 0.12)
    return fx


def blows():
    """What meets what. The ring, the crunch and the boom of a kill often sound at once, so each has
    a range of its own: the ring above 800 Hz, the crunch around it, the boom below and later."""
    fx = {}
    fx["hit"] = room(mix(band(noise(0.14), hi=1500) * decay(0.14, 34), thump(170, 70, 0.14, 24) * 0.8, strike(D4, 0.08, 55, 0.6, 0.05) * 0.35), 0.08)
    # A perfect hit is a blow and, as a sound of its own, the ring. In game only the ring climbs.
    fx["perfect"] = room(mix(band(noise(0.05), lo=1800, hi=9000) * decay(0.05, 90, 0.0004) * 1.2, fold(0.09, np.random.default_rng(21), 0.003, 0.01) * 0.5,
                             thump(210, 46, 0.34, 11, 1.4) * 1.2, thump(150, 30, 0.5, 7.5, 3.0) * 0.8), 0.15)
    fx["perfect_ring"] = room(mix(strike(A5, 1.9, 2.5, 0.85), strike(E6, 1.5, 3.4, 0.6) * 0.5, strike(A4, 1.0, 5.0, 0.4) * 0.35), 0.3)
    fx["shield"] = room(mix(strike(A4, 0.5, 9, 0.75), strike(E4, 0.5, 9, 0.6) * 0.6), 0.2)
    fx["crash"] = room(mix(fold(0.2, np.random.default_rng(5)) * 0.8, strike(G3, 0.35, 14, 0.7, 0.04) * 0.6, thump(150, 50, 0.25, 14, 2.0)), 0.15)
    for i in range(3):
        fx["crunch_%d" % (i + 1)] = crunch(40 + i)
    fx["kill"] = room(mix(air(0.6, 2600, 200) * decay(0.6, 6.5, 0.03), thump(125, 36, 0.5, 7, 2.0) * 0.9, late(fold(0.3, np.random.default_rng(9), 0.012, 0.05), 0.09) * 0.22), 0.2)
    fx["kill_small"] = room(mix(air(0.26, 5500, 700) * decay(0.26, 15), thump(300, 85, 0.18, 20) * 0.7), 0.12)
    fx["explosion"] = room(mix(air(1.1, 3800, 130) * decay(1.1, 4.2, 0.008), thump(92, 27, 0.9, 4.5, 1.8) * 1.2, late(fold(0.6, np.random.default_rng(10), 0.015, 0.07), 0.1) * 0.25), 0.3)
    fx["mine"] = fx["explosion"][: int(0.9 * SR)] * np.linspace(1, 0, int(0.9 * SR)) ** 0.5
    fx["rock"] = room(mix(band(noise(0.22), lo=150, hi=1100) * decay(0.22, 20) * 1.3, thump(150, 58, 0.24, 15)), 0.15)
    fx["shatter"] = room(mix(*[late(band(noise(0.16), lo=250, hi=1800 + 500 * i) * decay(0.16, 24), 0.045 * i) for i in range(5)]), 0.12)
    fx["kick"] = room(mix(strike(E4, 0.25, 16, 0.6), thump(240, 85, 0.16, 18)), 0.12)
    fx["clash"] = room(mix(band(noise(0.1), lo=600, hi=8000) * decay(0.1, 30) * 0.9, thump(150, 30, 0.9, 4.2, 2.0) * 1.4, fold(0.25, np.random.default_rng(12)) * 0.6,
                           strike(A3, 1.6, 2.6, 0.85) * 0.9, strike(E4, 1.4, 3.2, 0.7) * 0.5), 0.35)
    fx["tear"] = room(mix(fold(0.5, np.random.default_rng(13), 0.006, 0.03), hum(sweep(midi(E4), midi(A3 - 24), 0.4), 1800, 2.0) * decay(0.4, 9) * 0.4,
                          late(thump(120, 34, 0.5, 8), 0.06)), 0.2)
    return fx


def crunch(seed):
    """Two hulls run into each other: the blow, the plates folding, and bits that come off."""
    r = np.random.default_rng(seed)
    bits = [late(strike(r.choice((A5, D6, E6, G6)), 0.16, r.uniform(22, 40), 0.9, 0.06, r) * r.uniform(0.08, 0.2), r.uniform(0.12, 0.38)) for _ in range(6)]
    body = mix(fold(0.36, r), late(fold(0.2, r, 0.005, 0.016, 500, 2600) * 0.6, r.uniform(0.03, 0.06)),
               strike(r.choice((D3, E3, G3)), 0.3, 17, 0.8, 0.08, r) * 0.45)
    return room(mix(np.tanh(body * 1.7), thump(175, 50, 0.24, 14, 2.2) * 1.0, *bits), 0.14)


def enemies_and_hazards():
    fx = {}
    fx["shot"] = room(mix(np.sin(sweep(midi(A5), midi(C5 - 12), 0.16)) * decay(0.16, 17), band(noise(0.06), lo=900, hi=7000) * decay(0.06, 50) * 0.4), 0.08)
    fx["harpoon"] = room(mix(hum(sweep(midi(G3 - 2), midi(E5), 0.22), 3000) * decay(0.22, 11) * 0.45, air(0.22, 1500, 5000) * decay(0.22, 12) * 0.7), 0.1)
    fx["hooked"] = room(mix(strike(D4, 0.4, 9, 0.7), late(hum(sweep(midi(A3 - 12), midi(E3 - 12), 0.3), 900, 2.0) * decay(0.3, 8) * 0.5, 0.03)), 0.15)
    crackle = noise(0.5) * (rng.uniform(0, 1, int(0.5 * SR)) > 0.985)
    fx["thunder"] = room(mix(band(noise(0.1), lo=1500, hi=9000) * decay(0.1, 30) * 1.4, band(crackle, lo=500) * decay(0.5, 7) * 3,
                             air(1.2, 2400, 90) * decay(1.2, 3.6), thump(80, 30, 0.8, 5) * 0.5), 0.35)
    # A burst of fire. What goes on burning is heard as the hum, see fire().
    fx["fire"] = room(mix(air(0.8, 900, 2600) * swell(0.8, 0.2), hum(sweep(midi(A3 - 12), midi(A3 - 12), 0.8), 500) * swell(0.8, 0.15) * 0.5, thump(110, 45, 0.4, 8) * 0.5), 0.15)
    fx["ignite"] = room(mix(air(0.35, 600, 2400) * swell(0.35, 0.3), hum(sweep(midi(E3 - 12), midi(A3 - 12), 0.35), 600) * swell(0.35, 0.35) * 0.6), 0.12)
    fx["cut"] = room(mix(np.sin(sweep(midi(D6 + 12), midi(G3), 0.3)) * decay(0.3, 10) * 0.6, strike(D6, 0.3, 14, 0.8) * 0.4, band(noise(0.25), lo=2200, hi=9000) * decay(0.25, 20)), 0.25)
    fx["wind"] = room(band(noise(0.9), lo=260, hi=1300) * swell(0.9, 0.35), 0.15)
    fx["warn"] = room(mix(horn(G3, 0.26), horn(D3, 0.26) * 0.5, late(horn(G3, 0.26), 0.28), late(horn(D3, 0.26) * 0.5, 0.28)), 0.15)
    fx["boss"] = room(mix(horn(D3 - 12, 1.5, 0.25, 700, 0.75) * 0.6, horn(A3 - 12, 1.5, 0.3, 700, 0.75) * 0.4, air(1.5, 300, 1500) * swell(1.5, 0.4) * 0.5, thump(90, 28, 1.0, 4) * 0.5), 0.4)
    fx["bite"] = room(mix(fold(0.14, np.random.default_rng(15)), strike(E3, 0.35, 12, 0.7)), 0.2)
    fx["power_down"] = room(mix(hum(sweep(midi(A4), midi(D3 - 24), 0.75), 1600) * decay(0.75, 3.6) * 0.6, fold(0.18, np.random.default_rng(16)) * 0.35,
                                late(thump(90, 32, 0.5, 6), 0.05)), 0.25)
    rise = sweep(midi(D3 - 24), midi(D4), 0.42)
    fx["power_up"] = room(mix(*[late(strike(A4, 0.06, 60, 0.9) * 0.3, s) for s in (0.0, 0.09, 0.18, 0.27)],
                              hum(rise, 1600) * np.linspace(0.1, 1, len(rise)) * 0.5, late(strike(A3, 0.6, 6, 0.6), 0.4)), 0.25)
    return fx


def menus_and_run():
    fx = {}
    fx["hover"] = strike(E6, 0.06, 60, 0.2)
    fx["click"] = room(mix(strike(E5, 0.09, 40, 0.4), late(strike(A5, 0.12, 32, 0.4), 0.03)), 0.08)
    fx["orb"] = room(notes((A4, E5, A5, E6), 0.8, 5.5, 0.4, 0.06), 0.35)
    fx["upgrade"] = room(notes((D4, A4, D5, G5), 0.8, 5.5, 0.4, 0.075), 0.3)
    fx["wave"] = room(mix(notes((A3, E4), 0.7, 5, 0.5, 0.13), horn(A3 - 12, 0.6, 0.2, 500, 1.0) * 0.4), 0.3)
    fx["win"] = room(mix(*[late(strike(n, 1.5, 2.8, 0.4) * 0.6, s) for n, s in ((C5 - 12, 0), (E4, 0), (G4, 0), (G4, 0.2), (C5, 0.4), (E5, 0.4), (G5, 0.4))],
                         late(thump(110, 40, 0.5, 7) * 0.6, 0.4)), 0.35)
    fx["lose"] = room(mix(*[late(mix(strike(n, 1.5, 2.6, 0.35), horn(n - 12, 1.0, 0.1, 500, 0.98) * 0.25), 0.28 * i) for i, n in enumerate((E4, D4, C5 - 12, A3))]), 0.35)
    # The jump between two sectors: the ground crumbles away upward, then the next one drops into place.
    crumbs = [late(strike(n, 0.2, 22, 0.5) * (0.6 - 0.025 * i), 0.055 * i) for i, n in enumerate((A3, E4, C5 - 12, G4, D4, C5, A4, D5, G4, E5, D5, A5))]
    fx["dissolve"] = room(mix(*crumbs, air(1.1, 400, 5200) * swell(1.1, 0.7) * 0.4, np.sin(sweep(60, 220, 1.0)) * swell(1.0, 0.8) * 0.5), 0.35)
    fx["arrive"] = room(mix(thump(130, 38, 0.8, 4), air(1.2, 5200, 300) * decay(1.2, 3) * 0.6, notes((D4, A4, D5, A5), 1.0, 4.5, 0.4, 0.07) * 0.5), 0.35)
    return fx


## The level each effect has next to the others (RMS of its loudest 100 ms, in dB). -20 if not listed.
LEVEL = {"hover": -34, "click": -27, "ready": -31, "refund": -28, "chain": -25, "shot": -29, "thrust": -26, "mark": -27, "heal": -26,
         "perfect": -16, "perfect_ring": -20, "crunch_1": -14.5, "crunch_2": -14.5, "crunch_3": -14.5, "crash": -18, "explosion": -14, "mine": -15,
         "thunder": -15, "boss": -17, "hurt": -17, "kill": -18, "dash": -21, "wind": -26, "dissolve": -20, "arrive": -17, "empty": -25, "win": -19,
         "lose": -19, "warn": -22, "low_hull": -25, "clash": -13, "tear": -16, "power_down": -18, "power_up": -21, "hit": -21, "kill_small": -21,
         "ignite": -23}


def write_wav(name, x, loops=False):
    data = (np.clip(x, -1, 1) * 32767).astype("<i2").tobytes()
    chunks = [(b"fmt ", struct.pack("<HHIIHH", 1, 1, SR, SR * 2, 2, 16)), (b"data", data)]
    if loops:   # Godot reads the loop from the file
        chunks.append((b"smpl", struct.pack("<9I", 0, 0, 1000000000 // SR, 60, 0, 0, 0, 1, 0) + struct.pack("<6I", 0, 0, 0, len(x) - 1, 0, 0)))
    body = b"WAVE" + b"".join(k + struct.pack("<I", len(c)) + c for k, c in chunks)
    out = os.path.join(ROOT, "sfx")
    os.makedirs(out, exist_ok=True)
    with open(os.path.join(out, name + ".wav"), "wb") as f:
        f.write(b"RIFF" + struct.pack("<I", len(body)) + body)


def effects():
    fx = ship_sounds() | blows() | enemies_and_hazards() | menus_and_run()
    for name, x in fx.items():
        # The same finish for all: no rumble, a soft top, one level, one soft limit.
        x = band(np.concatenate([x, np.zeros(2000)]), lo=32, hi=11000, slope=1.5)
        win = int(0.1 * SR)
        energy = np.convolve(x ** 2, np.ones(win) / win, "valid") if len(x) > win else np.array([np.mean(x ** 2)])
        x *= 10 ** (LEVEL.get(name, -20) / 20) / np.sqrt(energy.max())
        x = np.tanh(x / 0.9) * 0.9
        heard = np.nonzero(np.abs(x) > 0.0012)[0]
        x = x[: min(heard[-1] + 1, len(x))]
        fade = min(len(x), int(0.03 * SR))
        x[-fade:] *= np.linspace(1, 0, fade)
        write_wav(name, x)
    print(len(fx), "effects")


# --- Fire -------------------------------------------------------------------------------------

def fire():
    """The hum of what burns, as four loops that run in step. The game adds the next one as more things
    burn. Each brings a higher note of the same open chord on A, so ten fires are a fuller chord than
    one, and not ten times the same noise on top of itself."""
    sec = 4.0   # every tone below fits into it a whole number of times, so the loops have no seam
    n = int(sec * SR)
    r = np.random.default_rng(77)

    def wander(lo, hi, depth):
        """A slow, uneven flicker that comes round."""
        f = np.fft.rfftfreq(n, 1 / SR)
        w = np.fft.irfft(np.where((f >= lo) & (f <= hi), np.exp(2j * np.pi * r.uniform(size=len(f))), 0), n)
        return 1 + depth * np.clip(w / np.std(w) / 2, -1, 1)

    def note(f, bright):
        p = 2 * np.pi * f * np.arange(n) / SR
        # More overtones than ground note, so that small speakers have it too.
        return band(hum(p, bright) + 0.6 * hum(p * (1 + 0.5 / f) + 1.3, bright), lo=f * 1.8, slope=1.0) * wander(2, 9, 0.35)

    def breath(lo, hi):
        return band(r.normal(0, 1, n), lo=lo, hi=hi) * wander(3, 13, 0.6)

    def crackle(per_second):
        x = np.zeros(n)
        for at in r.integers(0, n, int(per_second * sec)):
            snap = band(np.concatenate([noise(0.004, r) * np.exp(-np.arange(int(0.004 * SR)) / 40), np.zeros(900)]), lo=900, hi=6000)
            x[(at + np.arange(len(snap))) % n] += snap * r.uniform(0.2, 1.0) ** 2
        return x

    def unit(x):
        return x / np.sqrt(np.mean(x ** 2))

    layers = {
        "fire_hum_1": (unit(note(110, 700)) + 0.35 * unit(note(55, 200)) + 0.4 * unit(breath(200, 900)) + 0.14 * unit(crackle(9)), -29),
        "fire_hum_2": (unit(note(165, 900)) + 0.35 * unit(breath(250, 1100)) + 0.2 * unit(crackle(14)), -31),
        "fire_hum_3": (unit(note(220, 900)) + 0.5 * unit(note(330, 1100)) + 0.45 * unit(breath(400, 1800)) + 0.25 * unit(crackle(22)), -32),
        "fire_hum_4": (0.8 * unit(note(440, 1500)) + 1.0 * unit(breath(90, 900)) + 0.5 * unit(breath(700, 2800)) + 0.3 * unit(crackle(40)), -30),
    }
    for name, (x, level) in layers.items():
        x = band(x, lo=36, hi=9000, slope=1.5)
        write_wav(name, unit(x) * 10 ** (level / 20), True)
    print(len(layers), "fire loops")


# --- Music ------------------------------------------------------------------------------------

def music(name):
    x, rms_db = sound_music.track(name), sound_music.TRACKS[name]
    x = np.stack([band(c, lo=32, hi=13000, slope=1.5) for c in x])
    x *= 10 ** (rms_db / 20) / np.sqrt(np.mean(x ** 2))
    x = np.tanh(x / 0.95) * 0.95
    out = os.path.join(ROOT, "music")
    os.makedirs(out, exist_ok=True)
    raw = (np.clip(x, -1, 1).T * 32767).astype("<i2").tobytes()
    subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-f", "s16le", "-ar", str(SR), "-ac", "2", "-i", "-",
                    "-c:a", "libvorbis", "-q:a", "3", os.path.join(out, name + ".ogg")], input=raw, check=True)
    print(name, "%.1f s" % (x.shape[1] / SR))


def make(what):
    if what == "effects":
        effects()
    elif what == "fire":
        fire()
    else:
        music(what)


if __name__ == "__main__":
    wanted = sys.argv[1:] or ["effects", "fire", "music"]
    jobs = [w for w in wanted if w != "music"] + (list(sound_music.TRACKS) if "music" in wanted else [])
    with ProcessPoolExecutor(min(5, len(jobs))) as pool:   # a track needs about half a gigabyte
        list(pool.map(make, jobs))
