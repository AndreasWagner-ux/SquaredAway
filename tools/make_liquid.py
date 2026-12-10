"""Draws Squared Away's liquid and wind textures (Media/*.tga).

All textures are white; only the alpha carries the shape. The game tints them
with SetVertexColor (red healing potion, blue mana potion, linen bandage).

Wave textures are 256 x 32 and hold exactly two wave periods, so a texture two
icons wide can slide left (or right) by one icon width per loop and the end of
each loop matches its start. The curve has a second harmonic so it does not
look like a plain sine.

Run: python3 tools/make_liquid.py   (needs numpy and Pillow)
"""
import math
import os

import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(__file__), "..", "Media")
SS = 4  # supersampling for smooth edges


def save(name, alpha):
    """alpha: float array 0..1, shape (h, w). White RGB, uncompressed 32-bit TGA."""
    a = (np.clip(alpha, 0, 1) * 255 + 0.5).astype(np.uint8)
    h, w = a.shape
    rgba = np.zeros((h, w, 4), np.uint8)
    rgba[..., :3] = 255  # fully white under the alpha: no dark fringe when tinted
    rgba[..., 3] = a
    Image.fromarray(rgba, "RGBA").save(os.path.join(OUT, name + ".tga"), compression=None)


def grid(w, h):
    """pixel-centre coordinates, supersampled"""
    ys, xs = np.mgrid[0:h * SS, 0:w * SS]
    return (xs + 0.5) / SS, (ys + 0.5) / SS


def down(img, w, h):
    return img.reshape(h, SS, w, SS).mean(axis=(1, 3))


def curve(x, w, amp, mid, shift=0.0, harm=0.45, hphase=1.1):
    """two periods across w; y grows downward in image space"""
    t = 2 * math.pi * 2 * x / w + shift
    return mid - amp * (np.sin(t) + harm * np.sin(2 * t + hphase)) / (1 + harm)


def waves():
    w, h = 256, 32
    x, y = grid(w, h)
    mid, amp = 16.0, 7.0
    c = curve(x, w, amp, mid)
    # body: liquid below the curve (soft 1 px edge)
    body = np.clip((y - c) + 0.5, 0, 1)
    save("liquid_body", down(body, w, h))
    # top: everything above the curve (tinted dark: the empty part of the icon)
    save("liquid_top", down(1 - body, w, h))
    # crest: a bright line on the curve, fading a little into the liquid
    d = y - c
    crest = np.exp(-(d / 1.3) ** 2) + 0.35 * np.exp(-((d - 2.5) / 2.5) ** 2) * (d > 0)
    save("liquid_crest", down(np.clip(crest, 0, 1), w, h))
    # back wave: other shape, a little higher, soft filled band (additive, dim)
    cb = curve(x, w, amp * 0.8, mid - 2.0, shift=1.7, harm=0.6, hphase=-0.6)
    db = y - cb
    back = np.clip(db + 0.5, 0, 1) * np.exp(-np.clip(db, 0, None) / 6.0)
    save("liquid_back", down(back, w, h))
    # how far the front curve dips below the middle (for the bubble mask)
    print("trough below middle: %.2f px of %d" % ((c.max() - mid), h))


def depth():
    # darker toward the bottom: alpha 0 at the top, 1 at the bottom
    w, h = 8, 64
    a = np.tile(np.linspace(0, 1, h)[:, None] ** 1.4, (1, w))
    save("liquid_depth", a)


def bubble():
    w = h = 32
    x, y = grid(w, h)
    cx = cy = 16.0
    r = np.hypot(x - cx, y - cy)
    ring = np.exp(-((r - 12.0) / 1.6) ** 2)
    inner = 0.18 * (r < 12.0)
    hl = np.exp(-(((x - 11.5) ** 2 + (y - 11.0) ** 2) / 6.0))
    save("liquid_bubble", down(np.clip(ring + inner + hl, 0, 1), w, h))


def glint():
    # soft diagonal band for the "ready" glint
    w = h = 64
    x, y = grid(w, h)
    d = (x - y) / math.sqrt(2)
    band = np.exp(-(d / 5.0) ** 2) + 0.5 * np.exp(-((d - 11) / 2.0) ** 2)
    save("liquid_glint", down(np.clip(band, 0, 1), w, h))


def wind():
    """Wind streaks for the windstone (10 Dec 2026): 256 x 64, two identical halves,
    so the texture (two icons wide) can slide left by one icon width per loop.
    Each streak is a thin, slightly curved line, soft at both ends."""
    w, h = 256, 64
    x, y = grid(w, h)
    period = w / 2

    def layer(streaks):
        a = np.zeros_like(x)
        for x0, y0, length, thick, bend, strength in streaks:
            for shift in (0, period, -period, 2 * period):  # wrap: seamless across halves
                u = (x - x0 - shift) / length            # 0..1 along the streak
                inside = (u > 0) & (u < 1)
                ends = np.sin(np.clip(u, 0, 1) * math.pi) ** 1.5   # soft ends
                cy = y0 + bend * np.sin(u * math.pi * 1.6)
                line = np.exp(-((y - cy) / thick) ** 2) * ends * strength
                a = np.maximum(a, np.where(inside, line, 0))
        return a

    # near layer: few strong streaks; far layer: more, thinner, weaker
    near = layer([(5, 14, 70, 1.3, 3, 1.0), (60, 33, 55, 1.1, -3, 0.9), (20, 50, 62, 1.2, 2.5, 0.95),
                  (88, 24, 40, 0.9, 2, 0.7)])
    far = layer([(0, 9, 45, 0.8, 2, 0.6), (40, 20, 35, 0.7, -2, 0.5), (75, 42, 50, 0.8, 2, 0.55),
                 (100, 56, 38, 0.7, -1.5, 0.5), (30, 30, 30, 0.6, 1.5, 0.45), (110, 6, 28, 0.6, 1, 0.4)])
    save("wind_near", down(np.clip(near, 0, 1), w, h))
    save("wind_far", down(np.clip(far, 0, 1), w, h))


def swirl():
    """Three arcs around the centre, for the short swirl when the stone is ready."""
    w = h = 64
    x, y = grid(w, h)
    dx, dy = x - 32, y - 32
    r = np.hypot(dx, dy)
    ang = np.arctan2(dy, dx)
    a = np.zeros_like(x)
    for i, rad in enumerate((10, 18, 26)):
        start = i * 2.1
        u = ((ang - start) % (2 * math.pi)) / 2.4      # 0..1 along a 2.4 rad arc
        arc = (u < 1) * np.sin(np.clip(u, 0, 1) * math.pi)
        a = np.maximum(a, np.exp(-((r - rad) / 1.4) ** 2) * arc)
    save("wind_swirl", down(np.clip(a, 0, 1), w, h))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    waves()
    depth()
    bubble()
    glint()
    wind()
    swirl()
