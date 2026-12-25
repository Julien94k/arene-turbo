"""Volutes du turbo et des souffles de l'Arène Turbo : huit formes de fumée calculées, aucune image reprise.

Usage : python outils/construire_volutes.py [sortie.png]
Planche de 4 x 2 cases de 128 px. Rouge : densité de la bouffée, avec ses lobes. Vert : grain fin, pour l'émietter.
Bleu : relief, clair là où un lobe avance vers l'œil. Les cases ont un bord vide, les niveaux réduits ne débordent pas.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

N, SUR = 128, 2  # côté d'une case, suréchantillonnage
SORTIE = Path(__file__).resolve().parent.parent / "arene/volutes.png"


def bruit(alea, cote, mailles):
    """Bruit de valeurs lissé, non périodique, entre 0 et 1."""
    g = alea.random((mailles + 2, mailles + 2))
    x = np.linspace(0, mailles, cote, endpoint=False)
    i = x.astype(int)
    f = x - i
    f = f * f * (3 - 2 * f)
    a = g[np.ix_(i, i)] * (1 - f)[None] + g[np.ix_(i, i + 1)] * f[None]
    b = g[np.ix_(i + 1, i)] * (1 - f)[None] + g[np.ix_(i + 1, i + 1)] * f[None]
    return a * (1 - f)[:, None] + b * f[:, None]


def fractal(alea, cote, mailles, octaves, chute=0.55):
    s = sum(chute ** k * bruit(alea, cote, mailles * 2 ** k) for k in range(octaves))
    return s / sum(chute ** k for k in range(octaves))


def bouffee(graine):
    alea = np.random.default_rng(700 + graine)
    n = N * SUR
    y, x = np.mgrid[0:n, 0:n] / (n / 2) - 1 + 1 / n
    # Le repère est tordu par un bruit lent : les lobes s'étirent comme de la fumée.
    x = x + 0.34 * (fractal(alea, n, 3, 4) - 0.5) * 2
    y = y + 0.34 * (fractal(alea, n, 3, 4) - 0.5) * 2
    densite = np.zeros((n, n))
    relief = np.zeros((n, n))
    cx, cy = 0.0, 0.0
    for _ in range(13):
        angle, pas = alea.uniform(0, 2 * np.pi), alea.uniform(0.08, 0.27)
        cx, cy = 0.72 * cx + pas * np.cos(angle), 0.72 * cy + pas * np.sin(angle)
        r = alea.uniform(0.20, 0.36)
        lobe = np.exp(-(((x - cx) ** 2 + (y - cy) ** 2) / (r * r)) * 1.5)
        densite = 1 - (1 - densite) * (1 - 0.62 * lobe)
        relief = np.maximum(relief, lobe * alea.uniform(0.6, 1.0))
    grain = fractal(alea, n, 9, 4, 0.62)
    voile = fractal(alea, n, 5, 5, 0.6)
    densite = densite * (0.52 + 0.96 * voile)
    yy, xx = np.mgrid[0:n, 0:n] / (n / 2) - 1 + 1 / n
    bord = np.clip((0.97 - np.hypot(xx, yy)) / 0.25, 0, 1)
    grain = np.clip((grain - 0.5) * 2.1 + 0.5, 0, 1)
    c = np.stack([np.clip(densite, 0, 1) * bord, grain, np.clip(relief * (0.75 + 0.5 * voile), 0, 1)], -1)
    return c.reshape(N, SUR, N, SUR, 3).mean((1, 3))


def construire():
    return np.vstack([np.hstack([bouffee(4 * j + i) for i in range(4)]) for j in range(2)])


if __name__ == "__main__":
    sortie = Path(sys.argv[1]) if len(sys.argv) > 1 else SORTIE
    Image.fromarray((construire() * 255).round().astype(np.uint8)).save(sortie, optimize=True)
    print(sortie.name, sortie.stat().st_size // 1024, "Ko")
