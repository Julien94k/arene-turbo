"""Construit la Fennec de L'Arène Turbo (arene/fennec.glb).

Cotes en centimètres relevées par triangulation sur le tour de garage filmé (33 repères dans 8 vues, 2,4 px d'écart médian) et calées sur l'image d'engagement.
x vers l'avant, y vers la droite, z vers le haut. L'origine est celle du châssis, au sol.
Le côté droit est décrit, le gauche est son miroir.

    python outils/construire_fennec.py
"""
import json
import struct
import sys
from pathlib import Path

import numpy as np
from scipy.interpolate import PchipInterpolator, RegularGridInterpolator

RACINE = Path(__file__).resolve().parent.parent
SORTIE = RACINE / "arene/fennec.glb"
# Centre de la boîte physique au repos : origine à 17,01 cm du sol, décalage (13,876 ; 20,755).
CENTRE = np.array([13.87566, 0.0, 37.765])
AXES = {"AV": (51.25, 12.2, 12.2, 10.2), "AR": (-33.75, 13.7, 13.7, 11.6)}  # x, z, rayon, largeur
FLANC = {"AV": 34.4, "AR": 35.2}  # face extérieure du pneu

# Coordonnées de texture : projections à plat, 13,8 px/cm. Voir uv_atlas.
PPC = 13.8
ATLAS = (2048, 2560)
X0, X1, Y0, Z1 = -62.0, 82.0, -37.0, 54.0
DESSUS, COTE, ARRIERE, AVANT = range(4)

MATIERES = {  # couleur linéaire, métal, rugosité, émission
    "Carrosserie": ([1, 1, 1], 0.25, 0.3, None),
    "Vitres": ([0.012, 0.010, 0.022], 0.6, 0.08, None),
    "Noir": ([0.006, 0.0065, 0.007], 0.1, 0.5, None),
    "Calandre": ([0.004, 0.004, 0.0045], 0.1, 0.65, None),
    "Creux": ([0.0012, 0.0012, 0.0015], 0.0, 0.95, None),
    "Pneu": ([0.019, 0.0155, 0.0120], 0.0, 0.85, None),
    "FlancPneu": ([0.016, 0.016, 0.017], 0.0, 0.7, None),
    "Jante": ([0.0085, 0.0085, 0.009], 0.35, 0.45, None),
    "JanteTrait": ([0.034, 0.034, 0.036], 0.5, 0.4, None),
    "Alu": ([0.42, 0.42, 0.43], 0.8, 0.35, None),
    "Cadre": ([0.10, 0.10, 0.11], 0.7, 0.4, None),
    "Tuyere": ([0.05, 0.06, 0.20], 0.9, 0.25, None),
    "FeuxArriere": ([0.30, 0.010, 0.016], 0.0, 0.35, [0.05, 0.0, 0.004]),
    "FeuxCellules": ([0.62, 0.03, 0.06], 0.0, 0.3, [0.34, 0.01, 0.02]),
    "Phare": ([0.45, 0.5, 0.62], 0.6, 0.15, None),
    "PhareCoeur": ([0.8, 0.93, 1.0], 0.0, 0.2, [0.75, 0.92, 1.0]),
    # Dessous : au-delà de 0,9 de métal, piece.gdshader ajoute le reflet du ciel et de l'herbe.
    "Chassis": ([0.150, 0.135, 0.125], 0.94, 0.55, None),
    "Acier": ([0.52, 0.53, 0.55], 1.0, 0.3, None),
    "AcierSombre": ([0.075, 0.08, 0.09], 0.96, 0.4, None),
    "Embout": ([0.62, 0.62, 0.63], 0.96, 0.3, None),
    "Badge": ([0.35, 0.012, 0.02], 0.2, 0.4, None),
}


def v(*a):
    return np.array(a, float)


class Maillage:
    """Grilles de points regroupées par objet et matière, avec lissage sous un angle donné."""

    def __init__(self):
        self.lots = {}

    def faces(self, matiere, triangles, angle=34, objet=None, miroir=True, zone=None):
        t = np.asarray(triangles, float).reshape(-1, 3, 3)
        aire = np.linalg.norm(np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]), axis=1)
        t = t[aire > 1e-5]
        if not len(t):
            return
        n = normales(t, angle)
        ajoute = [(t, n)]
        if miroir:
            s = v(1, -1, 1)
            ajoute.append(((t * s)[:, ::-1], (n * s)[:, ::-1]))
        for a, b in ajoute:
            self.lots.setdefault((objet or matiere, matiere), []).append((a, b, zone))

    def grille(self, matiere, p, dehors=None, **options):
        """p[i][j] : points. dehors : direction approximative de la face visible."""
        p = np.asarray(p, float)
        a, b, c, d = p[:-1, :-1], p[1:, :-1], p[1:, 1:], p[:-1, 1:]
        t = np.concatenate([np.stack([a, b, c], 2).reshape(-1, 3, 3), np.stack([a, c, d], 2).reshape(-1, 3, 3)])
        n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]).sum(0)
        if dehors is None:
            c = p.reshape(-1, 3).mean(0)
            dehors = c - v(np.clip(c[0], -25, 45), 0, 22)
        if n @ np.asarray(dehors, float) < 0:
            t = t[:, ::-1]
        self.faces(matiere, t, **options)

    def prisme(self, matiere, contour, axe, bas, haut, **options):
        """Extrude un contour convexe ou étoilé (points 3D) le long d'un vecteur."""
        c = np.asarray(contour, float)
        axe = np.asarray(axe, float)
        A, B = c + axe * bas, c + axe * haut
        ma, mb = A.mean(0), B.mean(0)
        t = []
        for i in range(len(c)):
            j = (i + 1) % len(c)
            t += [[A[i], A[j], B[j]], [A[i], B[j], B[i]], [mb, B[i], B[j]], [ma, A[j], A[i]]]
        t = np.array(t)
        centre = c.mean(0) + axe * (bas + haut) / 2
        n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])
        if (n * (t.mean(1) - centre)).sum() < 0:
            t = t[:, ::-1]
        self.faces(matiere, t, **options)

    def bloc(self, matiere, centre, taille, chanfrein=0.0, **options):
        l, p, h = np.asarray(taille, float) / 2
        c = np.asarray(centre, float)
        k = min(chanfrein, l * 0.9, h * 0.9)
        prof = [(-l, -h + k), (-l + k, -h), (l - k, -h), (l, -h + k), (l, h - k), (l - k, h), (-l + k, h), (-l, h - k)] \
            if k else [(-l, -h), (l, -h), (l, h), (-l, h)]
        self.prisme(matiere, [c + v(a, 0, b) for a, b in prof], v(0, 1, 0), -p, p, **options)


def normales(t, angle):
    """Normales par coin, lissées entre faces voisines dont l'angle reste sous le seuil."""
    f = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])
    u = f / np.linalg.norm(f, axis=1, keepdims=True)
    cle = np.round(t.reshape(-1, 3) * 200).astype(np.int64)
    _, idx = np.unique(cle, axis=0, return_inverse=True)
    idx = idx.ravel()
    face = np.repeat(np.arange(len(t)), 3)
    ordre = np.argsort(idx, kind="stable")
    bornes = np.flatnonzero(np.diff(idx[ordre])) + 1
    n = np.zeros((len(idx), 3))
    seuil = np.cos(np.radians(angle))
    for groupe in np.split(ordre, bornes):
        fg = face[groupe]
        proche = (u[fg] @ u[fg].T) >= seuil
        n[groupe] = proche @ f[fg]
    n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-12
    return n.reshape(-1, 3, 3)


def courbe(*pts):
    """Interpolation monotone par axe d'une fonction de la première coordonnée."""
    p = np.array(sorted(pts), float)
    f = PchipInterpolator(p[:, 0], p[:, 1:], axis=0)
    return lambda x: f(np.clip(x, p[0, 0], p[-1, 0]))


def polyligne(pts, n):
    p = np.asarray(pts, float)
    s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))]
    q = np.linspace(0, s[-1], n)
    return np.stack([np.interp(q, s, p[:, k]) for k in range(p.shape[1])], 1)


def regle(a, b, n, bombe=0.0, vers=(0, 0, 1)):
    """Surface entre deux lignes de même longueur, bombée au milieu."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    t = np.linspace(0, 1, n)
    return np.array([a + (b - a) * k + np.asarray(vers, float) * bombe * 4 * k * (1 - k) for k in t])


# ---------------------------------------------------------------------------
# Flanc : écartement y en fonction de (x, z).
_X = [-56, -50, -42, -34, -24, -15, -6, 6, 20, 32, 40, 51, 62, 70, 77]
_Z = [3, 9, 14, 20, 26, 29.5, 33, 36.5, 40]
_Y = np.array([
    # z=3   9     14    20    26    29.5  33    36.5  40
    [23.5, 25.0, 28.6, 29.8, 29.6, 29.4, 28.6, 26.6, 25.0],  # -56
    [25.5, 27.0, 29.6, 30.6, 30.6, 30.3, 29.2, 27.0, 25.5],  # -50
    [30.0, 31.2, 32.2, 33.2, 33.4, 32.6, 31.0, 28.2, 26.4],  # -42
    [32.0, 32.6, 33.2, 34.1, 34.4, 33.6, 31.9, 29.0, 26.8],  # -34
    [32.4, 32.8, 33.2, 33.9, 33.9, 33.0, 31.3, 28.6, 26.8],  # -24
    [33.0, 33.4, 33.4, 33.4, 32.8, 32.0, 30.4, 28.2, 26.8],  # -15
    [31.5, 31.0, 28.4, 29.2, 29.9, 30.0, 29.0, 27.2, 26.6],  # -6
    [31.0, 30.0, 28.3, 29.2, 30.0, 30.2, 28.6, 26.4, 26.2],  # 6
    [31.0, 30.0, 28.4, 29.4, 30.2, 30.2, 27.6, 25.9, 25.9],  # 20
    [31.0, 30.0, 29.0, 30.0, 30.8, 30.4, 27.2, 25.6, 25.6],  # 32
    [31.4, 31.0, 31.0, 31.8, 31.8, 30.6, 27.2, 25.6, 25.6],  # 40
    [31.6, 32.2, 32.8, 33.0, 32.4, 30.6, 27.0, 25.4, 25.4],  # 51
    [30.6, 31.6, 32.2, 32.2, 31.4, 29.8, 26.6, 25.2, 25.2],  # 62
    [28.6, 29.9, 30.4, 30.1, 29.2, 27.9, 26.0, 25.0, 25.0],  # 70
    [27.4, 28.6, 28.8, 28.2, 27.2, 26.3, 25.4, 24.8, 24.8],  # 77
])
_flanc = RegularGridInterpolator((_X, _Z), _Y, method="pchip")


def flanc(x, z):
    x, z = np.broadcast_arrays(np.asarray(x, float), np.asarray(z, float))
    return _flanc(np.stack([np.clip(x, -56, 77), np.clip(z, 3, 40)], -1))


def pf(x, z, marge=0.0):
    y = flanc(x, z) + marge
    return np.stack(np.broadcast_arrays(x, y, z), -1).astype(float)


# Arête haute : bord du capot puis ceinture de caisse.
haut_flanc = courbe((-50.5, 35.6), (-42, 37.2), (-34.6, 38.1), (-22.6, 37.0), (-8, 35.6), (8, 34.6), (18, 34.1),
                    (24.4, 34.1), (40, 33.6), (55, 32.6), (66, 30.9), (74, 29.0), (77, 28.2))
PASSAGE = {"AV": (51.0, 12.6, 14.9), "AR": (-33.6, 16.6, 15.9)}


def porte(z):
    """Arête de l'aile arrière : décroché oblique derrière la porte."""
    return np.interp(z, [6, 12.8, 22, 26.4, 32.7, 36], [-4.5, -6.5, -11.6, -12.9, -15.3, -17.0])


def bord_bas(x, roue, sol):
    cx, cz, r = PASSAGE[roue]
    d = r * r - (x - cx) ** 2
    return np.where(d > 0, np.maximum(cz + np.sqrt(np.maximum(d, 0)), sol), sol)


def carrosserie(m):
    # Porte et aile avant. Colonnes resserrées autour du passage de roue.
    cx, cz, r = PASSAGE["AV"]
    ang = np.linspace(0, np.pi, 33)
    devant = lambda z: np.interp(z, [4, 6, 9, 11.9, 15.2, 22.2, 26.6, 28.4, 30], [66, 68.5, 70.5, 72.0, 71.4, 72.5, 74.6, 76.6, 77])
    lignes = 18
    x_col = np.r_[np.linspace(-6, 35.9, 22), cx - r * np.cos(ang)[1:-1]]
    for a, b, bas in ((x_col[:22], None, 11.6), (x_col[21:], None, None)):
        cols = []
        for x in a:
            zb = bas if bas else float(bord_bas(x, "AV", cz))
            k = np.clip((x + 6) / 24, 0, 1) if bas else 1.0  # la première colonne suit l'arête oblique
            zh = float(haut_flanc(-17.0 * (1 - k) + (18 if x < 18 else x) * k)[0])
            z = np.linspace(zb, zh, lignes)
            xs = porte(z) * (1 - k) + 18 * k if x < 18 else np.full(lignes, x)
            cols.append(pf(xs, z))
        m.grille("Carrosserie", cols, (0, 1, 0.2))
    # Pointe de l'aile, devant la roue, jusqu'au bec et à la lame.
    cols = []
    z = np.r_[np.linspace(4.2, cz, 8), np.linspace(cz, float(haut_flanc(66)[0]), 15)[1:]]
    for k in np.linspace(0, 1, 10):
        arr = np.full_like(z, cx + r * 0.999)
        dz = np.clip(haut_flanc(arr + (devant(z) - arr) * k)[:, 0] - haut_flanc(arr)[:, 0], -9, 0)
        zz = z + dz * np.clip((z - cz) / (z[-1] - cz), 0, 1)
        cols.append(pf(arr + (devant(zz) - arr) * k, zz))
    m.grille("Carrosserie", cols, (0, 1, 0.2))

    # Aile arrière, de l'arête de porte à la poupe.
    cx, cz, r = PASSAGE["AR"]
    cols = []
    for k in np.linspace(0, 1, 8):
        zb = np.linspace(8.0, cz, 6)
        zh = np.linspace(cz, 1, 12)[1:]
        z = np.r_[zb, zh]
        x1 = cx + r
        col = []
        for i, zz in enumerate(z):
            if i >= 6:
                f = (i - 5) / 11
                top = float(haut_flanc(-17 + (x1 + 17) * k)[0])
                zz = cz + (top - cz) * f
            col.append((float(porte(zz)) * (1 - k) + x1 * k, zz))
        col = np.array(col)
        cols.append(pf(col[:, 0], col[:, 1]))
    m.grille("Carrosserie", cols, (0, 1, 0.2))
    cols = []
    for x in cx + r * np.cos(ang):
        z = np.linspace(float(bord_bas(x, "AR", cz)), float(haut_flanc(x)[0]), 14)
        cols.append(pf(np.full(14, x), z))
    m.grille("Carrosserie", cols, (0, 1, 0.2))
    poupe = lambda z: np.interp(z, [5.5, 8, 16, 18, 22.5, 25.8, 31.4, 34.4, 36.4], [-53, -55, -54.6, -54.6, -53.6, -53.4, -52.6, -51.4, -50.6])
    cols = []
    for k in np.linspace(0, 1, 5):
        z = np.r_[np.linspace(5.8, cz, 7), np.linspace(cz, 35.5, 12)[1:]]
        x0 = cx - r * 0.999
        x = x0 + (poupe(z) - x0) * k
        zz = np.where(z > cz, cz + (z - cz) / (35.5 - cz) * (haut_flanc(x)[:, 0] - cz), z)
        cols.append(pf(x, zz))
    m.grille("Carrosserie", cols, (0, 1, 0.1))

    # Retour du décroché et fond de la prise d'air.
    z = np.linspace(8, 35, 14)
    dehors = pf(porte(z), z)
    dedans = np.stack([porte(z) + 1.2, flanc(np.full(14, -5.0), z) - 0.6, z], 1)
    m.grille("Noir", [dehors, dedans], (1, 0.3, 0), angle=20)

    # Bas de caisse : volume en saillie, pincé vers la roue avant.
    x = np.linspace(-18.6, 36, 16)
    k = (x + 18.6) / 54.6
    bas = np.interp(x, [-18.6, -15.4, -10, 36], [8.4, 6.5, 5.7, 5.5])
    prof = [(28.0 + 0 * x, 13.2 - 1.2 * k), (31.0 + 1.6 * (1 - k), 11.9 - 1.4 * k), (32.4 + 1.2 * (1 - k), 9.6 - 0.8 * k),
            (31.4 + 1.6 * (1 - k), bas + 0.5), (30.2 + 0 * x, bas - 0.2), (22 + 0 * x, bas - 0.2)]
    m.grille("Carrosserie", [np.stack([x, a, b], 1) for a, b in prof], (0, 1, 0), angle=28)
    m.prisme("Creux", [v(36, b, c) for b, c in [(28, 11.6), (30.8, 10.3), (32.2, 8.6), (31.2, 6.1), (24, 5.4)]], v(1, 0, 0), -0.1, 0.05)

    # Arches : lèvre noire large, en saillie, puis intérieur du passage.
    for roue, a0, a1 in (("AV", -0.10, np.pi + 0.12), ("AR", -0.48, np.pi + 0.35)):
        cx, cz, r = PASSAGE[roue]
        a = np.linspace(a0, a1, 37)
        c, s = np.cos(a), np.sin(a)
        anneau = lambda rr, dy: np.stack([cx + rr * c, flanc(cx + r * c, np.maximum(cz + r * s, 4)) + dy, cz + rr * s], 1)
        larg = 2.0 if roue == "AR" else 1.9
        m.grille("Noir", [anneau(r + 0.1, -0.5), anneau(r + 0.15, 0.55), anneau(r - 0.5, 0.95), anneau(r - larg, 0.5),
                          anneau(r - larg, -1.2)], (0, 1, 0), angle=40)
        fond = anneau(r - larg, 0)
        fond[:, 1] = 16
        m.grille("Creux", [anneau(r - larg, -1.2), fond], (0, 0, -1))
        disque = np.array([v(cx, 16, cz)] * 37)
        m.grille("Creux", [fond, disque], (0, 1, 0))


# ---------------------------------------------------------------------------
# Capot : plateau central surélevé, deux rampes sombres et les ailes.
_bord = lambda x: np.stack([x, flanc(x, haut_flanc(x)[:, 0]), haut_flanc(x)[:, 0]], 1)
capot_z = courbe((24, 36.2), (34.8, 36.3), (50, 35.5), (62, 34.2), (74.6, 32.2))
aile_z = courbe((24, 34.9), (35, 34.7), (50, 33.7), (62, 32.2), (72.5, 30.1), (77.4, 28.9))


def capot(m):
    n = 20
    xc = np.linspace(26, 74.6, n)
    # Le plateau s'évase vers l'arrière de 12,1 à 11,1 cm et se creuse un peu au centre.
    larg = np.interp(xc, [26, 34.8, 74.6], [10.9, 11.1, 12.1])
    lignes = []
    for t in np.linspace(0, 1, 6):
        lignes.append(np.stack([xc, larg * t, capot_z(xc)[:, 0] + 0.35 * (1 - t ** 2)], 1))
    m.grille("Carrosserie", lignes, (0, 0, 1))
    # Flanc du plateau, presque noir, qui s'ouvre vers l'avant.
    xe = np.linspace(26, 75.6, n)
    ecart = np.interp(xe, [26, 40, 76], [0.8, 1.5, 3.2])
    bas = np.stack([xe, larg + ecart, aile_z(xe)[:, 0]], 1)
    m.grille("Carrosserie", [lignes[-1], bas], (0, 0.5, 1))
    # Dessus des ailes jusqu'à l'arête du flanc, avec un arrondi.
    xb = np.linspace(26, 77, n)
    bord = _bord(xb)
    rangs = []
    for t in np.linspace(0, 1, 8):
        p = bas + (bord - bas) * t
        p[:, 2] += 1.1 * np.sin(np.pi * t) * np.interp(p[:, 0], [26, 50, 77], [0.35, 1.0, 0.5])
        rangs.append(p)
    m.grille("Carrosserie", rangs, (0, 0, 1))
    # Auvent sombre au pied du pare-brise.
    y = np.linspace(0, 1, 9)
    arriere = np.stack([31.6 - 6.8 * y ** 2.2, 25.0 * y, 35.5 - 1.0 * y], 1)
    avant = np.stack([np.full(9, 35.2) - 2.2 * y ** 2, np.minimum(25.0 * y, 10.9), 36.3 - 0.2 * y], 1)
    m.grille("Noir", [arriere + v(-1, 0, -0.5), avant + v(0, 0, 0.08)], (0, 0, 1))
    # Deux loquets chromés sur les ailes.
    for dx in (-1.6, 1.6):
        m.bloc("Noir", (54.9 + dx, 25.4, 33.3), (0.5, 1.0, 1.4))
    m.prisme("Cadre", [v(54.9 + a, 25.4, 33.4 + b) for a, b in [(-2.1, 0.3), (-1.4, 1.1), (1.4, 1.1), (2.1, 0.3), (2.1, -0.1), (-2.1, -0.1)]],
             v(0, 1, 0), -0.35, 0.35)


# ---------------------------------------------------------------------------
def habitacle(m):
    n = 25
    # Lignes de construction : pied des vitres, rail de toit.
    xs = np.linspace(-41.5, 24.0, n)
    ceinture = np.stack([xs, np.interp(xs, [-41.5, -34.6, -22, 0, 18, 24], [25.9, 26.8, 27.3, 26.9, 26.1, 25.8]),
                         np.interp(xs, [-41.5, -34.6, -22, -8, 8, 18, 24], [38.4, 38.1, 37.0, 35.7, 34.7, 34.2, 34.2])], 1)
    xh = np.linspace(-40.5, 8.6, n)
    rail = np.stack([xh, np.interp(xh, [-40.5, -30, 0, 8.6], [20.9, 21.6, 20.9, 19.8]),
                     np.interp(xh, [-40.5, -30, -14, 0, 8.6], [46.9, 47.4, 47.7, 47.5, 46.6])], 1)
    cote = regle(ceinture, rail, 9, 1.0, (0, 1, 0.35))
    m.grille("Carrosserie", cote, (0, 1, 0.3))
    # Vitres latérales posées un rien devant la tôle, d'après leurs contours en vue de côté.
    def sur_cote(u, w, marge=0.14):
        i, j = w * 8, u * (n - 1)
        i0, j0 = np.minimum(i.astype(int), 7), np.minimum(j.astype(int), n - 2)
        a, b = (i - i0)[..., None], (j - j0)[..., None]
        p = (cote[i0, j0] * (1 - a) + cote[i0 + 1, j0] * a) * (1 - b) + (cote[i0, j0 + 1] * (1 - a) + cote[i0 + 1, j0 + 1] * a) * b
        return p + v(0, 0.94, 0.34) * marge
    def vitre(u_bas, u_haut, w_bas, w_haut, matiere, marge):
        t, s = np.meshgrid(np.linspace(0, 1, 13), np.linspace(0, 1, 7))
        lo = np.interp(t, [0, 1], u_bas)
        hi = np.interp(t, [0, 1], u_haut)
        w = np.interp(t, [0, 1], w_bas) * (1 - s) + np.interp(t, [0, 1], w_haut) * s
        m.grille(matiere, sur_cote(lo + (hi - lo) * s, w, marge), (0, 1, 0.3))
    vitre([0.098, 0.925], [0.165, 0.895], [0.03, 0.02], [0.90, 0.90], "Noir", 0.08)
    vitre([0.118, 0.365], [0.180, 0.375], [0.07, 0.07], [0.84, 0.85], "Vitres", 0.16)
    vitre([0.435, 0.895], [0.430, 0.865], [0.07, 0.07], [0.85, 0.84], "Vitres", 0.16)

    # Toit bombé, avec une rigole sombre au-dessus des portes.
    t = np.linspace(0, 1, 9)
    toit = []
    for k in t:
        y = rail[:, 1] * k
        av = 1.75 * (1 - k ** 2) * np.clip((xh + 5) / 13.6, 0, 1) ** 2
        z = rail[:, 2] + np.interp(xh, [-40.5, -20, 2, 8.6], [1.1, 1.3, 1.1, 0.7]) * (1 - k ** 2.6)
        toit.append(np.stack([xh + av, y, z], 1))
    m.grille("Carrosserie", toit, (0, 0, 1))
    m.grille("Noir", [rail + v(0, -0.35, 0.22), rail + v(0, 0.25, 0.2), rail + v(0, 0.35, -0.15)], (0, 1, 1))

    # Pare-brise : bords haut et bas cintrés.
    y = np.linspace(0, 1, 13)
    haut = np.stack([8.9 + 1.5 * (1 - y ** 2), 19.0 * y, 47.3 - 0.8 * y ** 2.4], 1)
    bas = np.stack([32.0 - 8.0 * y ** 2.4, 24.2 * y, 35.2 - 0.9 * y ** 2], 1)
    m.grille("Vitres", regle(bas, haut, 9, 0.35, (0.45, 0, 0.9)), (0.5, 0, 1))
    bord = np.array(regle(bas, haut, 9, 0.35, (0.45, 0, 0.9)))[:, -1]
    mont = regle(bord, np.asarray(cote)[:, -1], 5, 0.4, (0.6, 0.6, 0.3))
    m.grille("Carrosserie", mont, (0.6, 0.7, 0.4))
    cadre = regle(bas + v(0.3, 0, 0), haut + v(0, 0, 0.1), 9, 0.4, (0.45, 0, 0.9))
    m.grille("Noir", [cadre[:, -1] + v(0.05, -1.5, 0.0), cadre[:, -1] + v(0, 0.1, 0.06)], (0.5, 0.3, 1))
    m.grille("Noir", [haut * v(1, 1, 1) + v(0.9, 0, -0.5), haut + v(0, 0, 0.16)], (0.5, 0, 1))

    # Lunette arrière et montants.
    haut = np.stack([-41.2 - 0.6 * (1 - y ** 2), 19.6 * y, 47.8 - 0.9 * y ** 2.4], 1)
    bas = np.stack([-51.6 + 1.2 * y ** 2, 22.4 * y, 36.7 + 0.7 * y ** 2], 1)
    m.grille("Vitres", regle(bas, haut, 7, 0.7, (-0.6, 0, 0.6)), (-1, 0, 0.8))
    coin = []
    for i, w in enumerate(np.linspace(0, 1, 9)):
        a = bas[-1] + (haut[-1] - bas[-1]) * w + v(-0.6, 0, 0.6) * 0.7 * 4 * w * (1 - w)
        c = cote[i, 0]
        k = np.linspace(0, 1, 7)[:, None]
        coude = v((a[0] + c[0]) / 2 - 2.6, c[1] - 0.6, (a[2] + c[2]) / 2)
        coin.append((1 - k) ** 2 * a + 2 * k * (1 - k) * coude + k ** 2 * c)
    m.grille("Carrosserie", coin, (-1, 0.8, 0.2))
    # Tablette entre la lunette et le bandeau rouge, puis raccord avec l'aile.
    tab = np.stack([-52.8 + 2.2 * y ** 2.5, 27.6 * y, 35.2 - 0.1 * y], 1)
    m.grille("Carrosserie", regle(tab, bas, 3, 0.15, (-0.5, 0, 0.6)), (-0.6, 0, 1))
    xs2 = np.linspace(-50.5, -41.5, 7)
    aile = np.stack([xs2, flanc(xs2, haut_flanc(xs2)[:, 0]), haut_flanc(xs2)[:, 0]], 1)
    pied = np.asarray(coin[0])
    m.grille("Carrosserie", regle(aile, pied, 3), (0, 0.5, 1))
    # Épaulement entre la ceinture et le haut de l'aile arrière.
    xs3 = np.linspace(-41.5, 24.0, n)
    ar = np.stack([xs3, flanc(xs3, haut_flanc(xs3)[:, 0]), haut_flanc(xs3)[:, 0]], 1)
    m.grille("Carrosserie", regle(ar, ceinture, 3, 0.12, (0, 0.5, 0.6)), (0, 0.6, 1))
    # Trait noir replié au-dessus du passage de roue arrière.
    pli = pf(np.linspace(-50, -22, 12), np.interp(np.linspace(-50, -22, 12), [-50, -41, -31, -22], [33.0, 34.6, 35.9, 36.9]), 0.12)
    ep = np.interp(np.linspace(0, 1, 12), [0, 0.35, 1], [1.6, 1.5, 0.1])
    m.grille("Noir", [pli, pf(pli[:, 0], pli[:, 2] - ep, 0.12)], (0, 1, 0.5))

    # Aileron : lame relevée et dérives.
    yl = np.linspace(0, 21.9, 8)
    prof = [(-41.8, 48.3), (-44, 49.0), (-49.6, 50.9), (-49.9, 50.1), (-44, 48.0), (-41.8, 48.3)]
    haut_l = [np.stack([np.full(8, a), yl, np.full(8, b)], 1) for a, b in prof]
    m.grille("Carrosserie", haut_l[:3], (-0.2, 0, 1))
    m.grille("Noir", haut_l[2:], (-0.5, 0, -1))
    m.prisme("Noir", [v(a, 22.4, b) for a, b in [(-50.4, 48.2), (-49.2, 51.2), (-46.5, 50.9), (-41.4, 49.4), (-40.6, 48.0), (-43.4, 44.0), (-45.2, 45.6), (-48.2, 46.6)]],
             v(0, 1, 0), -0.65, 0.75, angle=20)


# ---------------------------------------------------------------------------
def poupe(m):
    y = np.linspace(0, 1, 13)
    # x du panneau en fonction de |y| : plat au centre, replié au droit des ailes.
    recul = lambda yy: np.interp(yy, [0, 16, 25, 30.2], [0, 0, 0.6, 3.2])
    def bande(matiere, z0, z1, x0, x1, l0=29.6, l1=29.6, **o):
        a = np.stack([x0 + recul(l0 * y), l0 * y, np.full(13, z0)], 1)
        b = np.stack([x1 + recul(l1 * y), l1 * y, np.full(13, z1)], 1)
        m.grille(matiere, [a, b], (-1, 0, 0.1), **o)
    bande("Noir", 18.8, 33.4, -54.3, -53.4, 30.4, 29.4)
    bande("Carrosserie", 20.6, 27.6, -54.5, -54.2, 9.0, 9.0)
    # Bandeau rouge : barre centrale fine, blocs latéraux à cinq cellules creuses.
    def plaque(matiere, pts, x, e, **o):
        m.prisme(matiere, [v(x + recul(a), a, b) for a, b in pts], v(-1, 0, 0), 0, e, **o)
    m.grille("FeuxArriere", [[v(-54.7, 0, 33.2), v(-54.7, 14.2, 33.2)], [v(-54.9, 0, 34.0), v(-54.9, 14.2, 34.1)],
                             [v(-54.2, 0, 34.9), v(-54.2, 14.2, 35.0)]], (-1, 0, 0), angle=15)
    bloc_r = [(12.4, 34.6), (13.8, 35.3), (26.6, 35.3), (29.7, 33.9), (28.8, 32.4), (14.6, 32.4)]
    plaque("FeuxArriere", bloc_r, -53.7, 1.0, angle=15)
    for i in range(5):
        c = 16.0 + 2.55 * i
        for a, b, l, h in [(c, 34.55, 1.9, 0.26), (c, 33.15, 1.9, 0.26), (c - 0.85, 33.85, 0.26, 1.5), (c + 0.85, 33.85, 0.26, 1.5)]:
            m.bloc("FeuxCellules", (-54.85 + recul(c), a, b), (0.3, l, h))
    # Grands blocs noirs cerclés d'alu et ouïes extérieures.
    cadre = [(15.7, 32.0), (24.0, 32.0), (24.9, 31.1), (24.7, 24.9), (24.0, 24.2), (15.9, 22.8)]
    dedans = [(16.8, 31.0), (23.5, 31.0), (23.9, 30.6), (23.8, 25.3), (23.5, 25.0), (16.9, 23.9)]
    plaque("Cadre", cadre, -54.1, 1.7, angle=15)
    plaque("Creux", dedans, -54.1, 1.76)
    liseré = [(15.0, 32.6), (28.8, 32.4), (29.3, 31.4), (28.4, 23.0), (27.4, 22.2), (15.1, 21.9)]
    plaque("Badge", liseré, -54.1, 0.35)
    plaque("Noir", [(15.4, 32.3), (28.5, 32.1), (28.9, 31.3), (28.1, 23.3), (27.2, 22.6), (15.5, 22.3)], -54.1, 0.42)
    plaque("Cadre", [(25.5, 31.6), (27.9, 31.6), (28.4, 30.9), (28.0, 25.1), (27.4, 24.5), (25.4, 24.6)], -54.1, 1.35, angle=15)
    for i in range(4):
        plaque("Creux", [(26.0, 30.8 - i * 1.55), (27.8, 30.8 - i * 1.55), (27.7, 29.7 - i * 1.55), (26.0, 29.7 - i * 1.55)], -54.1, 1.42)
    # Traverse en aluminium brossé, attaches, tuyères de turbo.
    m.prisme("Alu", [v(-55.2, 0, 31.9), v(-55.2, 10.4, 31.9), v(-55.2, 11.5, 31.0), v(-55.2, 11.0, 28.9), v(-55.2, 0, 28.7)], v(-1, 0, 0), -1.0, 0.9, angle=15)
    m.bloc("Alu", (-55.0, 13.7, 31.6), (1.6, 2.3, 2.5), 0.4)
    a = np.linspace(0, 2 * np.pi, 21)
    c, s = np.cos(a), np.sin(a)
    tube = lambda x, r: np.stack([np.full(21, x), 12.7 + r * c, 26.5 + r * s], 1)
    for p, mat, d in (([tube(-53.5, 2.6), tube(-55.6, 2.6), tube(-55.9, 2.0), tube(-57.7, 1.95)], "Noir", None),
                      ([tube(-57.7, 1.95), tube(-58.2, 1.75), tube(-58.2, 1.35), tube(-57.6, 1.25)], "Tuyere", None),
                      ([tube(-57.6, 1.25), tube(-57.5, 0.0)], "Creux", (-1, 0, 0))):
        t = revolution(p, v(0, 12.7, 26.5), d)
        m.faces(mat, t, angle=40)
    # Pare-chocs : poutre noire arrondie qui enveloppe les ailes.
    yb = np.array([0, 8, 16, 22, 26.5, 29.3, 30.9, 31.4, 31.4])
    xb = np.array([-59.2, -59.1, -58.8, -58.2, -57.2, -55.6, -53.0, -50.4, -48.9])
    sect = [(1.2, 20.9), (0.3, 20.6), (0, 19.8), (0, 17.6), (0.5, 16.8), (2.6, 16.5)]
    m.grille("Noir", [np.stack([xb + dx * np.interp(yb, [0, 28, 31.4], [1, 1, 0.0]), yb - dx * np.interp(yb, [0, 26, 31.4], [0, 0.2, 1.0]),
                                np.full(9, z) + np.interp(yb, [0, 26, 31.4], [0, 0, -0.8])], 1) for dx, z in sect], (-1, 0.1, 0), angle=45)
    for c0, c1 in ((4.0, 11.4), (16.2, 20.2)):  # rehauts turquoise sur la poutre
        m.grille("Carrosserie", [[v(-59.0, c0, 20.95), v(-58.8, c1, 20.95)], [v(-59.35, c0, 20.3), v(-59.1, c1, 20.3)]], (-0.5, 0, 1))
    # Jupe arrière, pointes latérales, échappements, dérives de diffuseur.
    yy = np.linspace(0, 29.6, 25)
    bas = np.interp(yy, [0, 11.6, 12.6, 21.2, 21.8, 22.6, 24.6, 29.6], [8.8, 8.8, 10.6, 10.6, 9.0, 7.0, 6.4, 15.8])
    ligne = lambda x, z: np.stack([x + np.interp(yy, [0, 16, 25, 29.8], [0, 0.2, 1.2, 5.0]), yy, z], 1)
    haut = np.full(25, 17.0)
    m.grille("Carrosserie", [ligne(-57.6, haut), ligne(-57.0, (haut + bas) / 2), ligne(-55.4, bas)], (-1, 0.2, 0))
    m.grille("Creux", [ligne(-55.4, bas), ligne(-47.0, bas + 1.0)], (0, 0, -1))
    a = np.linspace(0, 2 * np.pi, 25)
    ov = lambda x, l, h: np.stack([np.full(25, x), 17.4 + np.clip(1.5 * l * np.cos(a), -l, l) * 1.0, 9.1 + h * np.sign(np.sin(a)) * np.abs(np.sin(a)) ** 0.7], 1)
    for p, mat, d in (([ov(-50, 3.5, 1.25), ov(-57.4, 3.5, 1.25), ov(-57.7, 3.3, 1.05), ov(-57.5, 2.9, 0.75)], "Cadre", None),
                      ([ov(-57.5, 2.9, 0.75), ov(-57.4, 0, 0)], "Creux", (-1, 0, 0))):
        m.faces(mat, revolution(p, v(0, 17.4, 9.1), d), angle=40)
    for yd in (3.6, 8.6):
        m.prisme("Noir", [v(a, yd, b) for a, b in [(-47, 9.5), (-56, 9.5), (-56.6, 8.4), (-55.8, 5.9), (-52, 6.4)]], v(0, 1, 0), -0.22, 0.22)


def revolution(anneaux, axe, dehors=None):
    p = np.asarray(anneaux, float)
    a, b, c, d = p[:-1, :-1], p[1:, :-1], p[1:, 1:], p[:-1, 1:]
    t = np.concatenate([np.stack([a, b, c], 2).reshape(-1, 3, 3), np.stack([a, c, d], 2).reshape(-1, 3, 3)])
    n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])
    ref = np.asarray(dehors, float) if dehors is not None else (t.mean(1) - axe) * v(0, 1, 1)
    return t[:, ::-1] if (n * ref).sum() < 0 else t


# ---------------------------------------------------------------------------
def proue(m):
    # Bec : casquette du capot puis calandre fuyante.
    y = np.linspace(0, 1, 11)
    casq = np.stack([74.6 + 2.2 * (1 - y ** 3) * 0.4, 12.1 * y, 32.2 + 0.3 * (1 - y ** 2)], 1)
    bec = np.stack([77.6 - 0.3 * y, 12.6 * y, np.full(11, 28.4)], 1)
    m.grille("Noir", [casq, np.stack([76.6 + 0 * y, 12.3 * y, np.full(11, 31.0)], 1), bec], (1, 0, 0.8), angle=25)
    # Le bord avant de l'aile descend sous l'arête : visière au-dessus du phare.
    yv = np.linspace(12.6, 26.0, 9)
    dessus = np.stack([np.interp(yv, [12.6, 17.5, 26], [75.6, 76.8, 77.0]), yv, np.interp(yv, [12.6, 18, 26], [29.3, 29.0, 28.2])], 1)
    visiere = dessus + v(0.2, 0, -1.6)
    m.grille("Noir", [dessus, visiere], (1, 0, 0))
    fond = np.stack([np.interp(yv, [12.6, 26], [74.6, 73.0]), yv, np.full(9, 26.2)], 1)
    m.grille("Noir", [visiere, fond], (0, 0, -1))
    # Masque avant.
    ym = np.array([0, 6, 12.6, 18, 23, 26.6, 28.4])
    xm = lambda b: b + np.interp(ym, [0, 12.6, 26.6, 28.4], [2.2, 1.4, -0.8, -1.8])
    m.grille("Calandre", [np.stack([xm(73.4), ym, np.full(7, 28.0)], 1), np.stack([xm(72.4), ym, np.full(7, 21.5)], 1),
                          np.stack([xm(71.6), ym, np.full(7, 14.0)], 1), np.stack([xm(71.2), ym, np.full(7, 4.6)], 1)], (1, 0, 0))
    for i in range(6):  # lamelles de calandre
        z = 27.3 - i * 1.55
        x = 75.9 - 0.16 * (27.3 - z) * 1.0
        m.prisme("Noir", [v(x, 0, z + 0.45), v(x, 12.4, z + 0.45), v(x - 0.4, 12.4, z - 0.35), v(x - 0.4, 0, z - 0.35)], v(1, 0, 0), -0.8, 0.5, angle=15)
    # Phares ronds, clignotants, déflecteurs.
    a = np.linspace(0, 2 * np.pi, 33)
    rond = lambda x, r: np.stack([np.full(33, x), 22.0 + r * np.cos(a), 22.9 + r * np.sin(a)], 1)
    c = v(0, 22.0, 22.9)
    for p, mat in (([rond(71.5, 3.5), rond(74.0, 3.5), rond(74.3, 3.2)], "Noir"), ([rond(74.3, 3.2), rond(74.45, 3.0), rond(74.2, 2.75)], "Cadre")):
        m.faces(mat, revolution(p, c), angle=40)
    for p, mat in (([rond(74.2, 2.75), rond(73.7, 1.9)], "Phare"), ([rond(73.7, 1.9), rond(73.8, 1.45)], "Creux"),
                   ([rond(73.8, 1.45), rond(74.3, 0.0)], "PhareCoeur")):
        m.faces(mat, revolution(p, c, (1, 0, 0)), angle=40)
    m.bloc("Phare", (74.2, 15.4, 24.8), (0.9, 2.7, 1.7), 0.3)
    m.grille("Carrosserie", [[v(73.6, 15.2, 18.4), v(73.0, 17.8, 18.9)], [v(73.3, 16.2, 16.6), v(73.0, 17.0, 16.8)]], (1, 0, 0))
    m.grille("Carrosserie", [[v(72.8, 23.0, 17.4), v(71.6, 27.2, 18.2)], [v(72.8, 22.6, 16.2), v(71.6, 27.4, 16.4)]], (1, 0, 0))
    # Pare-chocs tubulaire et lame basse.
    yb = np.array([0, 10, 18, 24, 27.6, 29.8, 30.8, 31.2])
    xb = np.array([79.4, 79.2, 78.5, 77.2, 75.6, 73.4, 70.2, 67.0])
    for mat, sect in (("Noir", [(2.2, 16.1), (0.4, 15.8), (0, 14.9), (0.1, 12.8), (0.8, 12.0), (3.0, 11.8)]),
                      ("Noir", [(5.5, 10.2), (2.4, 9.0), (0.3, 6.6), (0.1, 5.0), (1.0, 4.1), (9.0, 4.0)])):
        bas = sect[0][1] < 12
        g = [np.stack([xb - (1.6 if bas else 0) - dx * np.interp(yb, [0, 29, 31.2], [1, 0.9, 0.1]),
                       yb * (0.985 if bas else 1) - dx * np.interp(yb, [0, 24, 31.2], [0, 0.15, 0.8]), np.full(8, z)], 1) for dx, z in sect]
        m.grille(mat, g, (1, 0.2, 0), angle=45)
    p = [v(77.0, 20.6, 9.0), v(75.2, 26.2, 9.0)]
    m.grille("PhareCoeur", [np.array(p), np.array(p) + v(0.35, 0, -0.55)], (1, 0, 0))


def accessoires(m):
    # Anneau de remorquage bleui, badge rouge et ouïe, sur l'aile avant.
    a = np.linspace(0, 2 * np.pi, 21)
    base = v(30.6, flanc(30.6, 26.8).item(), 26.8)
    an = lambda dy, r: np.stack([base[0] + r * np.cos(a), np.full(21, base[1] + dy), base[2] + r * 0.95 * np.sin(a)], 1)
    for p, mat in (([an(-0.8, 1.6), an(0.9, 1.5), an(1.1, 1.25), an(0.9, 1.0)], "Tuyere"),):
        t = np.asarray(p)
        m.grille(mat, t, (0, 1, 0), angle=40)
    m.grille("Creux", [an(0.9, 1.0), an(0.5, 0.0)], (0, 1, 0))
    x = np.linspace(38.2, 44.2, 4)
    m.grille("Badge", [pf(x, 28.6 - 0.02 * (x - 38), 0.2), pf(x + 0.6, 27.0 - 0.02 * (x - 38), 0.2)], (0, 1, 0))
    for dx0, dx1, dz0, dz1 in ((0, 1.1, 1.35, 1.35), (0.15, 0.95, 0.35, -0.35)):
        m.grille("Alu", [pf(np.array([40.3, 41.6]), np.array([28.3, 28.2]) - (0 if dz0 > 1 else 0.95), 0.26),
                         pf(np.array([40.4, 41.7]), np.array([28.1, 28.0]) - (0 if dz0 > 1 else 0.95), 0.26)], (0, 1, 0))
    m.grille("Alu", [pf(np.array([41.2, 41.5]), np.array([28.2, 28.2]), 0.26), pf(np.array([40.5, 40.8]), np.array([27.2, 27.2]), 0.26)], (0, 1, 0))
    m.grille("Creux", [pf(np.array([62.2, 64.9]), np.array([25.4, 25.2]), 0.1), pf(np.array([64.0, 65.2]), np.array([20.6, 20.8]), 0.1)], (0, 1, 0))
    for i in range(4):
        z = 24.7 - i * 1.0
        m.grille("Cadre", [pf(np.array([62.5 + i * 0.38, 64.9]), np.array([z, z - 0.1]), 0.3), pf(np.array([62.6 + i * 0.38, 64.9]), np.array([z - 0.4, z - 0.5]), 0.14)], (0, 1, 0.3))


def chassis(m):
    """Dessous de la voiture, relevé sur trois images redressées des vidéos (repère calé à 98 %).

    Les contours sont donnés pour y positif et fermés par symétrie. Hauteurs estimées à 2 cm près.
    """
    bas = (0, 0, -1)

    def plaque(matiere, bords, z, epaisseur=1.0, biseau=0.0):
        """Plaque symétrique : bords = [(x, demi-largeur)] d'avant en arrière, face visible en z."""
        b = np.array(bords, float)
        x, y = b[:, 0], b[:, 1]
        r = np.maximum(y - biseau, 0)
        t = np.linspace(0, 1, 2)
        m.grille(matiere, [np.stack([x, r * k, np.full(len(x), z)], 1) for k in t], bas)
        m.grille(matiere, [np.stack([x, r, np.full(len(x), z)], 1), np.stack([x, y, np.full(len(x), z + epaisseur)], 1)], (0, 1, -0.6))
        for i in (0, -1):
            m.grille(matiere, [[v(x[i], 0, z), v(x[i], r[i], z)], [v(x[i], 0, z + epaisseur), v(x[i], y[i], z + epaisseur)]], (1 if i == 0 else -1, 0, 0))

    def bande(matiere, dehors, dedans, z, epaisseur=1.6, **o):
        """Profilé entre deux lignes qui se suivent point par point."""
        a, b = (np.array([(x, y, 0) for x, y in q], float) for q in (dehors, dedans))
        h = lambda p, dz: p + v(0, 0, z + dz)
        m.grille(matiere, [h(a, epaisseur), h(a, 0), h(b, 0), h(b, epaisseur)], bas, angle=20, **o)

    def tube(matiere, points, rayon, n=8, **o):
        p = np.array(points, float)
        d = np.gradient(p, axis=0)
        d /= np.linalg.norm(d, axis=1)[:, None]
        u = np.cross(d, v(0, 0, 1))
        u /= np.linalg.norm(u, axis=1)[:, None]
        w = np.cross(u, d)
        a = np.linspace(0, 2 * np.pi, n + 1)
        g = np.stack([p + rayon * (np.cos(k) * u + np.sin(k) * w) for k in a], 1)
        t = np.array(g)
        q = np.concatenate([np.stack([t[:-1, :-1], t[1:, :-1], t[1:, 1:]], 2).reshape(-1, 3, 3), np.stack([t[:-1, :-1], t[1:, 1:], t[:-1, 1:]], 2).reshape(-1, 3, 3)])
        c = np.concatenate([np.repeat((p[:-1] + p[1:]) / 2, n, 0)] * 2)
        if (np.cross(q[:, 1] - q[:, 0], q[:, 2] - q[:, 0]) * (q.mean(1) - c)).sum() < 0:
            q = q[:, ::-1]
        m.faces(matiere, q, angle=60, **o)
        for i, s in ((0, -1), (-1, 1)):
            m.faces(matiere, [[p[i], *(g[i][[k, k + 1]] if s > 0 else g[i][[k + 1, k]])] for k in range(n)], **o)

    # Fond noir en retrait au centre, plus bas sous les portes.
    x = np.linspace(-47, 72, 9)
    m.grille("Creux", [np.stack([x, np.full(9, y), np.full(9, z)], 1) for y, z in ((0, 13.5), (20.5, 13.5), (20.5, 7.5))], bas, angle=20)
    x = np.linspace(-17, 35, 5)
    m.grille("Creux", [np.stack([x, np.full(5, y), np.full(5, z)], 1) for y, z in ((20.5, 7.5), (27, 6.2))], bas)

    # Cadre soudé : caisson avant, élargissement sous l'habitacle, resserrement et bras des embouts.
    dehors = [(66.7, 0), (66.7, 11.2), (65.6, 12.5), (36.4, 13.0), (32.2, 18.0), (-17.4, 18.2), (-29.5, 10.0), (-35.5, 9.4), (-39.8, 14.6), (-44.6, 18.8), (-51.4, 20.0)]
    dedans = [(62.4, 0), (62.4, 9.6), (61.8, 10.6), (36.0, 10.8), (30.6, 15.3), (-12.2, 15.4), (-21.6, 9.3), (-36.6, 7.0), (-42.2, 9.4), (-46.0, 14.2), (-51.4, 14.9)]
    bande("Chassis", dehors, dedans, 9.6)
    plaque("Chassis", [(-21.2, 9.4), (-36.6, 7.4), (-42.2, 9.6)], 10.0, 0.6)

    # Bloc avant : deux traverses, un boîtier d'un seul côté.
    for x0, x1, marche in ((61.4, 57.6, 0.0), (50.2, 46.0, 0.6)):
        plaque("Acier", [(x0, 10.2), (x1 + marche, 10.2)], 10.2, 1.4, 0.5)
        plaque("Acier", [(x0 - 0.8, 4.2), (x1 + 0.9, 4.2)], 9.8, 0.5, 0.3)
    m.bloc("AcierSombre", (53.8, 6.4, 11.9), (7.0, 6.4, 1.6), 0.3, miroir=False)
    m.bloc("Acier", (53.8, 6.4, 11.1), (5.0, 4.4, 0.4), 0.15, miroir=False)
    m.bloc("AcierSombre", (53.8, -3.0, 12.6), (7.0, 10.0, 1.0), 0.2, miroir=False)
    bande("AcierSombre", [(43.6, 10.2), (37.0, 10.3), (32.6, 13.4)], [(43.6, 6.6), (37.6, 6.6), (32.0, 9.6)], 11.4, 0.8)

    # Plaque centrale : nez étroit, épaules larges, dégagement en V vers l'arrière.
    haut_ = [(45.0, 3.5), (43.2, 4.7), (33.0, 5.5), (25.8, 12.2)]
    plaque("Acier", haut_ + [(17.2, 12.2)], 9.2, 1.4, 0.5)
    bande("Acier", [(17.2, 11.7), (8.0, 11.7)], [(17.2, 0.0), (8.0, 5.7)], 9.2, 1.4)
    m.grille("Creux", [[v(17.0, 0, 9.12), v(17.0, 2.0, 9.12)], [v(15.4, 0, 9.12), v(15.4, 2.5, 9.12)]], bas)
    plaque("AcierSombre", [(28.0, 2.1), (20.8, 2.1)], 9.05, 0.2)
    plaque("AcierSombre", [(34.2, 2.4), (32.7, 2.4)], 9.05, 0.2)
    for y0, y1, x0, x1, mat in ((6.0, 7.1, 25.8, 16.4, "AcierSombre"), (8.5, 9.0, 24.0, 9.6, "Chassis"), (10.2, 10.6, 24.0, 9.0, "Chassis")):
        bande(mat, [(x0, y1), (x1, y1)], [(x0, y0), (x1, y0)], 9.02, 0.2)

    # Échappements, tringles latérales et bout clair des tuyaux.
    tube("AcierSombre", [(9.0, 8.8, 11.0), (-6.0, 8.7, 11.0), (-13.4, 8.6, 11.0)], 1.75, 12)
    tube("Embout", [(-13.2, 8.6, 11.0), (-14.8, 8.6, 11.0)], 1.0)
    tube("Embout", [(22.0, 13.3, 10.6), (-0.8, 13.2, 10.6)], 0.38, 6)

    # Langue centrale, collerette et carter arrière.
    plaque("Acier", [(-5.8, 2.3), (-6.6, 2.9), (-12.6, 3.4), (-18.8, 3.9)], 9.6, 1.6, 0.4)
    plaque("Acier", [(-18.8, 4.6), (-20.2, 7.2), (-21.6, 7.2)], 9.2, 1.4, 0.4)
    plaque("Acier", [(-21.6, 5.4), (-39.4, 5.2)], 8.9, 1.6, 0.6)
    plaque("AcierSombre", [(-21.8, 7.0), (-36.0, 6.4)], 9.7, 0.6)
    plaque("Chassis", [(-31.9, 4.4), (-32.4, 4.4)], 8.84, 0.1)

    # Demi-arbres et combinés derrière les roues.
    for x, z, y0 in ((51.25, 12.2, 12.4), (-33.75, 13.7, 8.8)):
        tube("AcierSombre", [(x, y0, 11.6), (x, 18.0, (z + 11.6) / 2), (x, 26.0, z)], 1.1)
        tube("AcierSombre", [(x - 3.4, y0, 11.8), (x - 1.0, 26.0, z)], 0.6, 6)

    # Embouts clairs au bout des bras, sous le pare-chocs.
    m.bloc("Embout", (-53.9, 17.4, 9.1), (5.2, 7.1, 2.7), 0.3)


def roue(m, nom):
    """Roue droite centrée sur son axe : pneu à crampons, flasque pleine à hexagone."""
    _, _, r, l = AXES[nom]
    obj = "Roue_" + nom
    n = 48
    a = np.linspace(0, 2 * np.pi, n + 1)
    f = r / 13.7
    def an(y, rr, crante=0.0):
        rr = rr - crante * ((np.arange(n + 1) // 2) % 2)
        return np.stack([rr * np.cos(a), np.full(n + 1, y), rr * np.sin(a)], 1)
    def tour(mat, prof, angle=40, sens=None):
        p = np.array([an(*q) for q in prof])
        t = revolution_y(p, sens)
        m.faces(mat, t, angle=angle, objet=obj, miroir=False)
    e = l / 2
    tour("Pneu", [(-e, r * 0.66), (-e, r * 0.92), (-e + 0.9, r - 0.12)])
    tour("Pneu", [(-e + 0.9, r - 0.12, 0.35), (-0.5, r, 0.35), (-0.5, r - 0.45), (0.5, r - 0.45), (0.5, r, 0.35), (e - 0.9, r - 0.12, 0.35)], 20)
    tour("Pneu", [(e - 0.9, r - 0.12), (e - 0.1, r * 0.93), (e, r * 0.90)])
    tour("FlancPneu", [(e, r * 0.90), (e + 0.15, r * 0.84), (e + 0.1, r * 0.77), (e - 0.3, r * 0.73)])
    # Flasque : jonc, cuvette, hexagone central et six rayons dessinés en relief.
    tour("JanteTrait", [(e - 0.3, r * 0.73), (e - 0.1, r * 0.715), (e - 0.35, r * 0.69)], sens=1)
    tour("Jante", [(e - 0.35, r * 0.69), (e - 0.9, r * 0.60), (e - 0.75, r * 0.42), (e - 0.2, r * 0.30), (e - 0.1, 0.0)], sens=1)
    tour("Creux", [(-e, r * 0.66), (-e + 1.5, 0.0)], sens=-1)
    dessus = lambda rr: np.interp(rr, [0, r * 0.30, r * 0.42, r * 0.60, r * 0.69], [e - 0.1, e - 0.2, e - 0.75, e - 0.9, e - 0.35]) + 0.12
    q = []
    for k in range(6):
        t0, t1 = k * np.pi / 3 + np.pi / 6, (k + 1) * np.pi / 3 + np.pi / 6
        p0, p1 = v(np.cos(t0), 0, np.sin(t0)), v(np.cos(t1), 0, np.sin(t1))
        for r0, r1 in ((0.33, 0.295),):
            q.append([[p0 * r * r0 + v(0, dessus(r * r0), 0), p1 * r * r0 + v(0, dessus(r * r0), 0)],
                      [p0 * r * r1 + v(0, dessus(r * r1), 0), p1 * r * r1 + v(0, dessus(r * r1), 0)]])
        lat = v(-np.sin(t0), 0, np.cos(t0)) * 0.22 * f
        rr = np.linspace(0.33, 0.68, 6) * r
        q.append([[p0 * u + lat + v(0, dessus(u), 0) for u in rr], [p0 * u - lat + v(0, dessus(u), 0) for u in rr]])
    for g in q:
        m.grille("JanteTrait", g, (0, 1, 0), objet=obj, miroir=False)
    tour("Cadre", [(e - 0.0, 0.9 * f), (e + 0.15, 0.7 * f), (e + 0.15, 0.0)], sens=1)


def revolution_y(p, sens=None):
    a, b, c, d = p[:-1, :-1], p[1:, :-1], p[1:, 1:], p[:-1, 1:]
    t = np.concatenate([np.stack([a, b, c], 2).reshape(-1, 3, 3), np.stack([a, c, d], 2).reshape(-1, 3, 3)])
    n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])
    s = (n * t.mean(1) * v(1, 0, 1)).sum() if sens is None else n[:, 1].sum() * sens
    return t[:, ::-1] if s < 0 else t


def uv_atlas(t, n):
    """Choisit une projection par triangle selon sa normale et donne ses coordonnées en pixels."""
    m = n.mean(1)
    poids = np.stack([m[:, 2] * 1.25, np.abs(m[:, 1]), -m[:, 0] * 1.05, m[:, 0] * 0.95], 1)
    zone = poids.argmax(1)
    x, y, z = t[..., 0], t[..., 1], t[..., 2]
    h = 74 * PPC
    u = np.zeros(t.shape[:2] + (2,))
    px = (x - X0) * PPC
    for k, (a, b) in enumerate((
            (px, (y - Y0) * PPC), (px, h + 2 + (Z1 - z) * PPC),
            ((y - Y0) * PPC, h + 2 + 54 * PPC + 2 + (Z1 - z) * PPC),
            (h + 2 + (y - Y0) * PPC, h + 2 + 54 * PPC + 2 + (Z1 - z) * PPC))):
        s = zone == k
        u[s] = np.stack([a, b], -1)[s]
    return u / np.array(ATLAS), zone


def construire():
    m = Maillage()
    carrosserie(m)
    capot(m)
    habitacle(m)
    poupe(m)
    proue(m)
    accessoires(m)
    chassis(m)
    for nom in AXES:
        roue(m, nom)
    return m


def vers_godot(p):
    return np.stack([p[..., 1], p[..., 2], -p[..., 0]], -1)


def ecrire(m, sortie):
    """glTF binaire minimal : un nœud par objet, une primitive par matière."""
    tampon, vues, acces, mailles, noeuds, mats = bytearray(), [], [], [], [], []
    index_mat = {}
    for nom, (c, metal, rug, emi) in MATIERES.items():
        index_mat[nom] = len(mats)
        mat = {"name": nom, "pbrMetallicRoughness": {"baseColorFactor": [*c, 1], "metallicFactor": metal, "roughnessFactor": rug}}
        if emi:
            mat["emissiveFactor"] = emi
        mats.append(mat)

    def ajoute(a, cible, genre, bornes=False):
        a = np.ascontiguousarray(a)
        while len(tampon) % 4:
            tampon.append(0)
        vues.append({"buffer": 0, "byteOffset": len(tampon), "byteLength": a.nbytes, "target": cible})
        tampon.extend(a.tobytes())
        acc = {"bufferView": len(vues) - 1, "componentType": 5125 if a.dtype == np.uint32 else 5126, "count": len(a), "type": genre}
        if bornes:
            acc["min"], acc["max"] = a.min(0).tolist(), a.max(0).tolist()
        acces.append(acc)
        return len(acces) - 1

    objets = {}
    for (objet, matiere), lots in m.lots.items():
        t = np.concatenate([l[0] for l in lots])
        n = np.concatenate([l[1] for l in lots])
        objets.setdefault(objet, []).append((matiere, t, n))
    total = 0
    for objet, parts in objets.items():
        roue_nom = objet[5:] if objet.startswith("Roue_") else None
        variantes = [(objet, 1, None)] if not roue_nom else [("Roue_%s_D" % roue_nom, 1, roue_nom), ("Roue_%s_G" % roue_nom, -1, roue_nom)]
        for nom, cote, axe in variantes:
            prims = []
            for matiere, t, n in parts:
                u = None
                if matiere == "Carrosserie":
                    u = uv_atlas(t, n)[0].reshape(-1, 2)
                if cote < 0:
                    t, n = (t * v(1, -1, 1))[:, ::-1], (n * v(1, -1, 1))[:, ::-1]
                p = (t if axe else t - CENTRE) / 100
                # glTF : face avant dans le sens direct. Le repère x avant, y droite, z haut est indirect.
                P, N = vers_godot(p)[:, ::-1].reshape(-1, 3), vers_godot(n)[:, ::-1].reshape(-1, 3)
                cols = [np.round(P, 5), np.round(N, 3)]
                if u is not None:
                    cols.append(np.round(u.reshape(-1, 3, 2)[:, ::-1].reshape(-1, 2), 5))
                _, prem, inv = np.unique(np.concatenate(cols, 1), axis=0, return_index=True, return_inverse=True)
                attr = {"POSITION": ajoute(P[prem].astype(np.float32), 34962, "VEC3", True), "NORMAL": ajoute(N[prem].astype(np.float32), 34962, "VEC3")}
                if u is not None:
                    attr["TEXCOORD_0"] = ajoute(cols[2][prem].astype(np.float32), 34962, "VEC2")
                prims.append({"attributes": attr, "indices": ajoute(inv.ravel().astype(np.uint32), 34963, "SCALAR"), "material": index_mat[matiere]})
                total += len(t)
            mailles.append({"name": nom, "primitives": prims})
            noeud = {"name": nom, "mesh": len(mailles) - 1}
            if axe:
                x, z, _, l = AXES[axe]
                noeud["translation"] = (vers_godot(v(x, cote * (FLANC[axe] - l / 2), z) - CENTRE) / 100).tolist()
            noeuds.append(noeud)
    noeuds.append({"name": "Fennec", "children": list(range(len(noeuds)))})
    doc = {"asset": {"version": "2.0", "generator": "outils/construire_fennec.py"}, "scene": 0, "scenes": [{"nodes": [len(noeuds) - 1]}],
           "nodes": noeuds, "meshes": mailles, "materials": mats, "accessors": acces, "bufferViews": vues, "buffers": [{"byteLength": len(tampon)}]}
    j = json.dumps(doc, separators=(",", ":")).encode()
    j += b" " * (-len(j) % 4)
    b = bytes(tampon) + b"\0" * (-len(tampon) % 4)
    Path(sortie).write_bytes(struct.pack("<III", 0x46546C67, 2, 28 + len(j) + len(b)) + struct.pack("<II", len(j), 0x4E4F534A) + j
                             + struct.pack("<II", len(b), 0x004E4942) + b)
    pts = np.concatenate([l[0].reshape(-1, 3) for (o, _), ls in m.lots.items() if not o.startswith("Roue") for l in ls])
    print(f"{Path(sortie).name} : {total} triangles, caisse {np.ptp(pts, 0).round(1)} cm")


if __name__ == "__main__":
    ecrire(construire(), sys.argv[1] if len(sys.argv) > 1 else SORTIE)
