#!/usr/bin/env python3
"""Bakes the small textures the game uses. Run from anywhere: python3 tools/bake_textures.py
noise.png   random values on a 256 x 256 lattice; shaders/noise.gdshaderinc reads smooth noise from it
panels.png  armor panels with seams and rivets, tileable, laid over every hull (MeshKit.solid)
clouds.png  five layers of noise.png's kind added up, for the sky (cloud_sea.gdshader)
stone.png   soft grain for rocks (MeshKit.stone)"""
import os
import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "textures")
rng = np.random.default_rng(7)

Image.fromarray(rng.integers(0, 256, (256, 256), dtype=np.uint8), "L").save(os.path.join(OUT, "noise.png"), optimize=True)

SIZE = 256
panels = np.ones((SIZE, SIZE))


def cut(x0, y0, x1, y1, depth=0):
    """Splits a plate until it is small, then paints it: its own shade, a seam and a lit edge."""
    w, h = x1 - x0, y1 - y0
    if depth < 2 or (max(w, h) > 84 and rng.random() < 0.8):
        share = rng.uniform(0.35, 0.65)
        if w > h:
            m = x0 + int(w * share)
            cut(x0, y0, m, y1, depth + 1)
            cut(m, y0, x1, y1, depth + 1)
        else:
            m = y0 + int(h * share)
            cut(x0, y0, x1, m, depth + 1)
            cut(x0, m, x1, y1, depth + 1)
        return
    shade = rng.uniform(0.8, 1.0)
    panels[y0:y1, x0:x1] = shade
    panels[y0 + 3:y0 + 6, x0 + 3:x1] = min(shade * 1.12, 1.0)
    panels[y0:y0 + 3, x0:x1] = 0.42
    panels[y0:y1, x0:x0 + 3] = 0.42
    if w > 40 and h > 40:
        for rx, ry in ((x0 + 10, y0 + 12), (x1 - 10, y0 + 12), (x0 + 10, y1 - 9), (x1 - 10, y1 - 9)):
            panels[ry - 2:ry + 2, rx - 2:rx + 2] = 0.55


cut(0, 0, SIZE, SIZE)
Image.fromarray((panels * 255).astype(np.uint8), "L").save(os.path.join(OUT, "panels.png"), optimize=True)

# Noise from a few waves with whole numbers of periods, so it repeats without a seam.
y, x = np.mgrid[0:128, 0:128] / 128 * 2 * np.pi
stone = np.zeros((128, 128))
for _ in range(60):
    fx, fy = rng.integers(-9, 10, 2)
    stone += np.cos(fx * x + fy * y + rng.uniform(0, 2 * np.pi)) / (1 + np.hypot(fx, fy)) ** 0.7
stone = (stone - stone.min()) / (stone.max() - stone.min())
Image.fromarray((255 * (0.72 + 0.28 * stone)).astype(np.uint8), "L").save(os.path.join(OUT, "stone.png"), optimize=True)


def layer(cells, size):
    """Smooth noise with `cells` random numbers along each side, repeating."""
    dots = rng.random((cells, cells))
    at = np.arange(size) / size * cells
    i = at.astype(int)
    f = at - i
    u = f * f * (3 - 2 * f)
    j = (i + 1) % cells
    rows = dots[i] * (1 - u)[:, None] + dots[j] * u[:, None]
    return rows[:, i] * (1 - u) + rows[:, j] * u


CLOUDS = 512
clouds = sum(layer(16 << k, CLOUDS) * 0.5 ** (k + 1) for k in range(5))
Image.fromarray((255 * clouds + 0.5).astype(np.uint8), "L").save(os.path.join(OUT, "clouds.png"), optimize=True)
