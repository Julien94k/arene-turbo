"""Dessine les images du stade de L'Arène Turbo dans arene/parc/.

Tout est calculé ici, sans image extérieure. Les positions (peintures au sol, lignes, bandes de
tonte, tours, sommets) viennent de vidéos de jeu redressées en vue de dessus ou
converties en azimut et élévation grâce aux dalles de turbo, dont la place est connue.

    python outils/construire_parc.py            tout
    python outils/construire_parc.py sol ciel   une partie
"""
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
from scipy import ndimage

RACINE = Path(__file__).resolve().parent.parent
DOSSIER = RACINE / "arene/parc"
POLICES = RACINE / "polices"
rng = np.random.default_rng(1812)


def nuage(h, w, pente=1.8, mini=1.0, maxi=1e9, sx=1.0, sy=1.0):
    """Bruit fractal raccordable, ramené entre 0 et 1 par ses rangs (répartition uniforme)."""
    fy, fx = np.fft.fftfreq(h) * h * sy, np.fft.rfftfreq(w) * w * sx
    f = np.hypot(fy[:, None], fx[None])
    amp = np.where((f >= mini) & (f <= maxi), 1 / np.maximum(f, 1e-6) ** pente, 0)
    phase = rng.random(amp.shape) * 2 * np.pi
    n = np.fft.irfft2(amp * np.exp(1j * phase), s=(h, w))
    n = (n - n.mean()) / n.std()
    return 0.5 + 0.5 * np.vectorize(math.erf)(np.linspace(-4, 4, 2001) / math.sqrt(2))[
        np.clip(((n + 4) / 8 * 2000), 0, 2000).astype(int)]


def lisse(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def ecrire(nom, a, **options):
    im = Image.fromarray(np.clip(a, 0, 255).round().astype(np.uint8)) if isinstance(a, np.ndarray) else a
    im.save(DOSSIER / nom, **options)
    print(nom, im.size, (DOSSIER / nom).stat().st_size // 1024, "Ko")


# ---------------------------------------------------------------------------
def sol():
    """Demi-terrain vu de dessus, but en haut. R peinture, V boue, B lignes crème.

    Les valeurs servent de hauteur : le shader les compare au grain de l'herbe pour un bord net.
    """
    W, H = 2048, 1280
    ech = W / 84.0
    x, y = np.meshgrid((np.arange(W) + 0.5) / ech - 42, 52.5 - (np.arange(H) + 0.5) / ech)
    ax = np.abs(x)
    gros, moyen, fin = nuage(H, W, 1.5, 5), nuage(H, W, 1.2, 22), nuage(H, W, 0.9, 90)
    usure = 0.45 * gros + 0.35 * moyen + 0.2 * fin
    bord = lambda d, flou=0.12: np.clip(0.5 + d / flou * 0.5, 0, 1)  # d > 0 à l'intérieur
    dans = lambda dx, dy: np.minimum(dx, dy)

    peinture = np.zeros((H, W))
    def poser(d, force, rogne):
        nonlocal peinture
        peinture = np.maximum(peinture, bord(d) * np.clip(force - rogne * lisse(0.52, 0.92, usure), 0, 1))
    grand = dans(22.25 - ax, y - 31.55)
    boite = dans(12.2 - ax, y - 42.15)
    poser(np.minimum(grand, -boite), 1.0, 0.75)
    c = np.mod(y - ax + 0.6, 4.2)
    rayon = np.minimum(c, 2.45 - c) * 0.7071
    poser(np.minimum(dans(11.75 - ax, y - 42.85), rayon), 1.0, 0.62)
    # Coups de pinceau en travers des couloirs, plus longs d'un côté à l'autre.
    c = y - 1.18 * ax + 9.0
    num = np.floor(c / 3.35)
    alea = lambda k: np.modf(np.abs(np.sin(num * 12.9898 + k * 78.233) * 43758.5453))[0]
    e = np.mod(c, 3.35)
    trait = np.minimum(e - 0.1, 0.95 + 0.55 * alea(1) - e) * 0.65
    long = np.minimum(ax - 14.9 - 2.4 * alea(2), 24.0 - 2.2 * alea(3) - ax)
    poser(np.minimum(np.minimum(trait, long), np.minimum(y - 5.5, 28.5 - y)), 0.94, 0.95)
    for yc in (21.3, 17.8, 14.2, 10.6):
        inc = y - yc - 0.35 * (ax - 36.1)
        poser(np.minimum(0.95 - np.abs(ax - 36.1), 1.15 - np.abs(inc)), 0.9, 0.55)
    # Rosace du centre.
    r, a = np.hypot(x, y), np.arctan2(x, y)
    rosace = np.minimum(np.minimum(r - 2.2, 5.3 + 0.9 * np.cos(8 * a) - r), (np.cos(8 * a) + 0.35) * r * 0.2)
    poser(rosace, 0.92, 0.8)

    boue = np.zeros((H, W))
    def salir(poids, seuil):
        nonlocal boue
        boue = np.maximum(boue, np.clip(0.5 + (usure2 - 1 + poids * seuil) * 3.2, 0, 1) * (poids > 0.02))
    usure2 = 0.5 * nuage(H, W, 1.35, 9) + 0.36 * nuage(H, W, 1.1, 30) + 0.14 * nuage(H, W, 0.8, 110)
    tache = lambda cx, cy, rx, ry: np.exp(-(((ax - cx) / rx) ** 2 + ((y - cy) / ry) ** 2))
    salir(bord(boite, 2.5) * (0.65 + 0.35 * lisse(52, 45, y)), 0.56)
    salir(np.maximum(tache(5.5, 38.2, 5.5, 2.6), tache(14.5, 37.6, 5.5, 3.2)), 0.56)
    salir(np.maximum(tache(18.5, 23.5, 5.5, 4.5), tache(20.5, 11.0, 4.0, 4.0)), 0.60)
    salir(np.maximum(tache(27.5, 24, 6, 7), tache(29, 8, 5, 6)), 0.49)
    salir(np.maximum(tache(0, 0, 5.5, 5.0), tache(30.5, 41, 4, 3)), 0.60)
    salir(np.full((H, W), 1.0), 0.11)

    # Lignes à la chaux, interrompues par l'usure.
    marge = np.minimum(np.minimum(40.96 - ax, 51.2 - y), (80.64 - ax - y) * 0.7071)
    ligne = np.zeros((H, W))
    def tirer(d, large, zone=1.0):
        nonlocal ligne
        ligne = np.maximum(ligne, bord(large - np.abs(d), 0.09) * zone)
    tirer(y - 31.0, 0.085, ax < 22.2)
    tirer(y - 42.15, 0.05, ax < 12.2)
    tirer(x, 0.065, (y > 3.2) & (y < 27.4))
    tirer(y - 19.2, 0.075, ax < 33)
    tirer(y - 15.4, 0.06, (ax > 23.4) & (ax < 33))
    tirer(ax - 15.5, 0.06, (y > 4) & (y < 28))
    tirer(ax - 23.6, 0.06, (y > 4) & (y < 28))
    tirer(y, 0.085, (ax > 11) & (ax < 37.3))
    tirer(r - 11.0, 0.085)
    tirer(marge - 3.6, 0.07, ax > 11.5)
    pointille = np.clip(1.35 - 1.15 * lisse(0.30, 0.95, 0.5 * moyen + 0.5 * fin), 0, 1)
    ligne *= pointille
    peinture *= 1 - 0.55 * lisse(0.55, 0.9, boue)
    ecrire("sol.png", np.stack([peinture, boue, ligne], -1) * 255, optimize=True)


def herbe():
    """Carreau raccordable de 3 m. R brins, V grain de bord, B terre."""
    N, S = 1024, 2
    im = Image.new("L", (N * S, N * S), 70)
    d = ImageDraw.Draw(im)
    fond = nuage(64, 64, 1.0)
    for i in range(120000):
        px, py = rng.random(2) * N * S
        a = rng.normal(0, 0.5) - np.pi / 2
        l = rng.uniform(5, 14)
        t = int(np.clip(rng.normal(95 + 62 * (i / 120000) + 50 * (fond[int(py / 32) % 64, int(px / 32) % 64] - 0.5), 30), 18, 250))
        q = (px + np.cos(a) * l, py + np.sin(a) * l)
        for ox in (0, N * S if px < 40 else -N * S if px > N * S - 40 else 0):
            for oy in (0, N * S if py < 40 else -N * S if py > N * S - 40 else 0):
                d.line((px + ox, py + oy, q[0] + ox, q[1] + oy), fill=t, width=int(rng.integers(2, 4)))
    brins = np.asarray(im.resize((N, N), Image.LANCZOS), float) / 255
    grain = ndimage.gaussian_filter(brins, 0.7, mode="wrap")
    grain = np.argsort(np.argsort(grain.ravel())).reshape(N, N) / (N * N)
    terre = 0.42 + 0.30 * (nuage(N, N, 1.3, 6) - 0.5) + 0.36 * (nuage(N, N, 0.5, 40) - 0.5)
    h = nuage(N, N, 1.0, 24)
    terre += 0.8 * (h - np.roll(h, (2, 2), (0, 1)))
    ecrire("herbe.png", np.stack([brins, grain, np.clip(terre, 0, 1)], -1) * 255, optimize=True)


def metal():
    """Carreau raccordable. R patine, V dalles hexagonales, B brossage."""
    N = 1024
    patine = 0.55 * nuage(N, N, 1.5, 3) + 0.45 * nuage(N, N, 0.8, 24)
    rayures = nuage(N, N, 0.6, 8, sx=0.06)
    x, y = np.meshgrid(np.arange(N) / N * 6, np.arange(N) / N * 6 * 1.0)
    kx, ky = 1.0, 3 / 2  # deux réseaux décalés, étirés pour tomber juste sur le carreau
    def d(ox, oy):
        u = np.mod(x + ox, kx) - kx / 2
        w = np.mod(y + oy, ky) - ky / 2
        return np.abs(u), np.abs(w) * 1.1547
    a, b = d(0, 0), d(0.5, 0.75)
    pa, pb = np.hypot(*a) < np.hypot(*b), None
    u, w = np.where(pa, a[0], b[0]), np.where(pa, a[1], b[1])
    joint = 0.5 - np.maximum(u, u * 0.5 + w * 0.866)
    hexa = lisse(0.004, 0.028, np.abs(joint)) * (0.82 + 0.18 * nuage(N, N, 0.7, 12))
    ecrire("metal.png", np.stack([patine, hexa, rayures], -1) * 255, optimize=True)


# ---------------------------------------------------------------------------
def feuillage():
    """Quatre peupliers (512 × 1536) puis quatre buissons (512 × 512)."""
    S = 2
    planche = Image.new("RGBA", (2048, 2048))
    sombre, vert, jaune, clair = (np.array(c, float) for c in ((32, 40, 22), (92, 100, 42), (176, 188, 70), (222, 234, 132)))

    def teinte(l):
        l = float(np.clip(l, 0, 1))
        if l < 0.4:
            c = sombre + (vert - sombre) * l / 0.4
        elif l < 0.75:
            c = vert + (jaune - vert) * (l - 0.4) / 0.35
        else:
            c = jaune + (clair - jaune) * (l - 0.75) / 0.25
        return tuple(int(v) for v in np.clip(c + rng.normal(0, 7), 0, 255)) + (255,)

    def touffe(d, cx, cy, rx, ry, lum, n, montant):
        """Feuilles serrées, claires en haut à droite de la touffe, sombres dessous."""
        for i in range(n):
            a, r = rng.random() * 2 * np.pi, math.sqrt(rng.random())
            u, w = np.cos(a) * r, np.sin(a) * r
            px, py = cx + u * rx, cy + w * ry
            l = lum + 0.24 * (u * 0.55 - w * 0.95) + rng.normal(0, 0.07) - 0.10 * (1 - i / n)
            t, k = rng.uniform(3.2, 8.5) * S, rng.normal(0, 0.55) if montant else rng.uniform(-1.5, 1.5)
            dx, dy = np.sin(k) * t, -np.cos(k) * t
            q = rng.uniform(0.28, 0.5)
            d.polygon([(px, py), (px + dx * 0.5 - dy * q, py + dy * 0.5 + dx * q), (px + dx, py + dy),
                       (px + dx * 0.5 + dy * q, py + dy * 0.5 - dx * q)], fill=teinte(l))

    for k in range(4):
        W, H = 512 * S, 1536 * S
        im = Image.new("RGBA", (W, H))
        d = ImageDraw.Draw(im)
        for _ in range(3):
            o = rng.normal(0, 9 * S)
            d.polygon([(W / 2 + o - 9 * S, H), (W / 2 + o + 9 * S, H), (W / 2 + o * 0.3 + 4 * S, H * 0.55), (W / 2 + o * 0.3 - 4 * S, H * 0.55)], fill=(58, 50, 36, 255))
        gab = lambda h: np.interp(h, [0.02, 0.06, 0.2, 0.45, 0.65, 0.82, 0.94, 0.985], [0.15, 0.27, 0.33, 0.30, 0.25, 0.17, 0.09, 0.03]) * W
        for j in range(330):
            f = j / 329
            h = np.clip(0.04 + 0.92 * (f * 0.75 + 0.25 * rng.random()) ** 0.95, 0.04, 0.955)
            l = gab(h) * (0.94 + 0.12 * np.sin(h * 21 + k * 2))
            cx = W / 2 + rng.uniform(-1, 1) * l * 0.80
            rx, ry = rng.uniform(17, 34) * S * np.interp(h, [0, 1], [1.15, 0.62]), rng.uniform(40, 92) * S * np.interp(h, [0, 1], [1.1, 0.72])
            lum = 0.02 + 0.86 * h ** 1.15 + 0.16 * (cx - W / 2) / (l + 1) + rng.normal(0, 0.05)
            touffe(d, cx, H * (1 - h), rx, ry, lum, 210, True)
        planche.paste(im.resize((512, 1536), Image.LANCZOS), (512 * k, 0))
    for k in range(4):
        W = 512 * S
        im = Image.new("RGBA", (W, W))
        d = ImageDraw.Draw(im)
        for j in range(80):
            f = j / 79
            h = 0.06 + 0.62 * f * rng.uniform(0.7, 1)
            cx = W / 2 + rng.normal(0, 0.21 if k % 2 else 0.17) * W * (1 - 0.62 * h)
            touffe(d, np.clip(cx, 80, W - 80), W * (1 - h), rng.uniform(30, 62) * S, rng.uniform(24, 46) * S, 0.22 + 0.72 * h + (0.08 if k > 1 else -0.05), 190, False)
        planche.paste(im.resize((512, 512), Image.LANCZOS), (512 * k, 1536))
    # Étaler la couleur sous les pixels transparents pour éviter un halo noir dans les réductions.
    a = np.asarray(planche).astype(float)
    plein = a[..., 3] > 127
    _, (iy, ix) = ndimage.distance_transform_edt(~plein, return_indices=True)
    a[..., :3] = a[iy, ix, :3]
    ecrire("feuillage.png", a, optimize=True)


# ---------------------------------------------------------------------------
def affiches():
    """Dix panneaux de 1024 × 204 sur deux colonnes, puis deux bannières (bleue, orange)."""
    gras = lambda t: ImageFont.truetype(str(next(iter(sorted(POLICES.glob("ChakraPetch-Bold*"))), POLICES / "ChakraPetch-Medium.ttf")), t)
    planche = Image.new("RGB", (2048, 2048))

    def spirale(d, cx, cy, r, couleur, e):
        pts = [(cx + r * t / 13 * np.cos(t), cy + r * t / 13 * np.sin(t)) for t in np.linspace(1.2, 13, 90)]
        d.line(pts, fill=couleur, width=e, joint="curve")

    def ecusson(d, cx, cy, t, trait, fond):
        c = [(-1, -0.86), (0, -1.05), (1, -0.86), (0.93, 0.15), (0.55, 0.78), (0, 1.15), (-0.55, 0.78), (-0.93, 0.15)]
        d.polygon([(cx + a * t, cy + b * t) for a, b in c], fill=trait)
        d.polygon([(cx + a * t * 0.86, cy + b * t * 0.87) for a, b in c], fill=fond)
        spirale(d, cx, cy - 0.02 * t, t * 0.58, trait, max(3, int(t * 0.13)))

    def texte(d, x, y, mots, taille, couleur, ancre="lm", gras_=2):
        d.text((x, y), mots, font=gras(taille), fill=couleur, anchor=ancre, stroke_width=gras_, stroke_fill=couleur)

    noir, blanc, bleu, orange = (16, 18, 24), (238, 242, 244), (24, 104, 214), (238, 104, 34)
    modeles = [("turbo", noir, blanc, "ARÈNE TURBO", ""), ("gris", (186, 194, 198), noir, "ARÈNE TURBO", ""),
               ("live", (64, 30, 118), blanc, "RADIO ROUTE", "EN DIRECT"), ("bulles", (14, 72, 104), (150, 244, 236), "AUTO-LAVAGE", "ROULEAUX NEUFS"),
               ("damier", (200, 36, 30), (255, 224, 120), "CASSE-CROÛTE", "CHAUD DEVANT !"), ("turbo", noir, blanc, "ARÈNE TURBO", ""),
               ("trame", (226, 232, 236), (28, 110, 130), "LA TRIBUNE", "PLACES DEBOUT"), ("chevrons", (34, 132, 70), blanc, "HORS-PISTE", ""),
               ("live", (20, 26, 66), (126, 214, 255), "NUIT BLANCHE", "OUVERT 24 H"), ("damier", (236, 150, 24), noir, "PLEIN TURBO", "+100")]
    for i, (genre, fond, encre, titre, sous) in enumerate(modeles):
        im = Image.new("RGB", (1024, 204), fond)
        d = ImageDraw.Draw(im)
        f = np.array(fond, float)
        plus = lambda k: tuple(int(v) for v in np.clip(f + k, 0, 255))
        if genre in ("turbo", "gris"):
            for k in range(9):
                d.polygon([(560 + k * 60, 0), (590 + k * 60, 0), (510 + k * 60, 204), (480 + k * 60, 204)], fill=plus(9 if genre == "turbo" else -9))
            ecusson(d, 150, 98, 74, bleu if genre == "gris" else (70, 150, 250), noir if genre == "gris" else (20, 40, 92))
            haut, bas = titre.split(" ")
            texte(d, 262, 66, haut, 88, encre, gras_=4)
            texte(d, 262, 144, bas, 88, encre, gras_=4)
        else:
            if genre == "bulles":
                for _ in range(70):
                    px, py, r = rng.uniform(0, 1024), rng.uniform(0, 204), rng.uniform(4, 26)
                    d.ellipse((px - r, py - r, px + r, py + r), outline=plus(40), width=3)
            elif genre == "damier":
                for a in range(26):
                    for b in range(5):
                        if (a + b) % 2:
                            d.rectangle((560 + a * 41, b * 41, 600 + a * 41, 40 + b * 41), fill=plus(-34))
            elif genre == "trame":
                for a in range(46):
                    px = 620 + a * 9
                    d.ellipse((px - 4, 170 - 70 * abs(math.sin(a * 0.9)) - 26, px + 22, 200 - 70 * abs(math.sin(a * 0.9))), fill=plus(-60 - 20 * (a % 3)))
            elif genre == "chevrons":
                for a in range(5):
                    px = 690 + a * 66
                    d.polygon([(px, 20), (px + 30, 20), (px + 72, 102), (px + 30, 184), (px, 184), (px + 42, 102)], fill=plus(34 + 12 * a))
            else:
                for k in range(7):
                    d.arc((600 - k * 46, 102 - k * 46, 1000 + k * 46, 102 + k * 46), 200, 340, fill=plus(30 + 10 * k), width=14)
            texte(d, 44, 92 if sous else 102, titre, 104 if len(titre) < 13 else 84, encre, gras_=4)
            if sous:
                texte(d, 50, 164, sous, 44, encre, gras_=1)
        d.rectangle((0, 0, 1023, 203), outline=plus(-30), width=5)
        planche.paste(im, (1024 * (i % 2), 204 * (i // 2)))
    for i, fond in enumerate((bleu, orange)):
        im = Image.new("RGB", (512, 1024), fond)
        d = ImageDraw.Draw(im)
        f = np.array(fond, float)
        clair = tuple(int(v) for v in f + (255 - f) * 0.78)
        fonce = tuple(int(v) for v in f * 0.82)
        for k in range(7):
            d.polygon([(0, 150 * k), (512, 150 * k - 190), (512, 150 * k - 130), (0, 150 * k + 60)], fill=tuple(int(v) for v in f * 0.94))
        texte(d, 256, 140, "ARÈNE", 138, clair, "mm", 6)
        texte(d, 256, 262, "TURBO", 138, clair, "mm", 6)
        ecusson(d, 256, 480, 158, clair, fond)
        d.rounded_rectangle((110, 720, 402, 950), 34, outline=clair, width=16)
        spirale(d, 256, 835, 88, clair, 15)
        d.rectangle((0, 0, 511, 26), fill=fonce)
        planche.paste(im, (512 * i, 1024))
    a = np.asarray(planche).astype(float)
    salete = nuage(2048, 2048, 1.2, 6)
    ecrire("affiches.png", a * (0.86 + 0.2 * salete)[..., None], optimize=True)


# ---------------------------------------------------------------------------
PPD = 8192 / 360  # pixels par degré


def ciel():
    """Panorama : azimut 0 vers le but orange, 90 à droite. Élévation de 85° en haut à -5° en bas."""
    W, H = 8192, 2048
    el = 85 - (np.arange(H) + 0.5) / PPD
    az = (np.arange(W) + 0.5) / PPD
    reperes = [(-5, (196, 216, 208)), (0, (226, 243, 244)), (4, (206, 236, 240)), (9, (158, 212, 222)), (14, (110, 180, 198)),
               (20, (58, 126, 156)), (28, (24, 78, 114)), (38, (12, 54, 90)), (60, (8, 40, 74)), (85, (8, 36, 68))]
    e, c = np.array([r[0] for r in reperes]), np.array([r[1] for r in reperes], float)
    image = np.stack([np.interp(el, e, c[:, k]) for k in range(3)], -1)[:, None].repeat(W, 1)

    # Nuages étirés par le vent, projetés sur un plafond plat.
    sud = np.maximum(el, 1.5)
    r = 1 / np.tan(np.radians(sud))[:, None]
    a = np.radians(az)[None]
    px, py = r * np.sin(a), r * np.cos(a)
    N = 2048
    large, detail = nuage(N, N, 2.1, 4, 400, sx=1.0, sy=0.45), nuage(N, N, 1.45, 14)
    deforme = nuage(N, N, 2.0, 3) - 0.5
    def lire(t, u, w, k):
        return ndimage.map_coordinates(t, [np.mod(w * k, 1) * N, np.mod(u * k, 1) * N], order=1, mode="wrap")
    q = lire(deforme, px, py, 0.05) * 1.6
    corps = 0.62 * lire(large, px + q, py + 0.7 * q, 0.072) + 0.38 * lire(detail, px + q, py, 0.11)
    voile = (lisse(5.5, 12, el) * (1 - 0.55 * lisse(40, 75, el)))[:, None]
    masse = lisse(0.735, 0.80, corps) * voile
    dessous = lire(large, px + q + 0.16, py + 0.7 * q + 0.10, 0.072) * 0.62 + 0.38 * lire(detail, px + q, py, 0.11)
    relief = np.clip(0.80 + 2.6 * (corps - dessous) + 0.55 * (lire(detail, px, py, 0.31) - 0.5), 0.28, 1.0)[..., None]
    blanc = np.array((250, 250, 242.0)) * relief + np.array((92, 128, 150.0)) * (1 - relief)
    image += (blanc - image) * (masse * 0.94)[..., None]
    halo = lisse(0.56, 0.70, corps) * voile * 0.14
    image += (255 - image) * halo[..., None]
    soleil = np.cos(np.radians(el))[:, None] * np.cos(a - math.radians(62)) * math.cos(math.radians(50)) + np.sin(np.radians(el))[:, None] * math.sin(math.radians(50))
    image += np.array((255, 240, 205.0)) * (0.16 * np.clip(soleil, 0, 1) ** 24 + 0.9 * lisse(0.9992, 0.9996, soleil))[..., None]

    # Montagnes : crêtes relevées, pentes ombrées par un bruit en arêtes.
    sommets = [(-118, 4), (-108, 8), (-100, 6.5), (-92, 10.5), (-85, 8.5), (-78, 12.5), (-72, 11), (-67, 16.1), (-64.3, 13.8), (-62.2, 14), (-60.2, 16.2),
               (-56.8, 12.3), (-51.2, 10), (-47, 11.5), (-42, 12.6), (-37, 14.8), (-34, 14.4), (-29, 11.4), (-25, 13.2), (-21.6, 9.9), (-15, 6), (-6, 3)]
    sommets2 = [(-176, 4), (-168, 8), (-160, 11), (-156.9, 13.1), (-153.4, 15.0), (-150, 12.1), (-142, 10), (-134, 11.5), (-126, 7), (-118, 4)]
    azs = np.where(az > 180, az - 360, az)
    arete = 1 - np.abs(2 * nuage(1024, W, 1.7, 70, 1400, sx=1, sy=13) - 1)
    strie = nuage(1024, W, 1.5, 260, 3000, sx=1, sy=10)
    relief_mont = lambda t: (lambda g: np.clip(g / g.std(), -2.2, 2.2))(np.gradient(t, axis=1) + 0.35 * np.gradient(t, axis=0))
    for liste, loin in ((sommets2, 0.10), (sommets, 0.0)):
        p = np.array(liste, float)
        crete = np.interp(azs, p[:, 0], p[:, 1], left=-9, right=-9)
        dent = 0.9 * (nuage(8, W, 1.0, 30)[0] - 0.5) + 0.45 * (nuage(8, W, 0.5, 200)[0] - 0.5)
        crete = crete + dent * np.clip(crete / 9, 0, 1)
        haut = crete[None] - el[:, None]
        masque = np.clip(haut * PPD * 0.7, 0, 1)
        i = np.clip(np.arange(H) - (H - 1024 - 60), 0, 1023)
        # Les arêtes descendent des sommets en s'écartant.
        descente = np.clip(haut, 0, 12) * PPD
        decale = (np.arange(W)[None] + 0.9 * descente * np.sign(np.gradient(ndimage.gaussian_filter1d(crete, 40, mode="wrap")))[None] * 0.55).astype(int) % W
        pente = 0.21 * relief_mont(arete)[i[:, None], decale] + 0.11 * relief_mont(strie)[i[:, None], decale]
        flanc = np.clip(0.62 + pente + 0.25 * (strie[i] - 0.5), 0.05, 1)
        neige = lisse(3.4, 6.8, el[:, None] + 3.2 * (arete[i] - 0.5) + 2.2 * (strie[i] - 0.5))
        roche = np.array((72, 84, 92.0)) + np.array((64, 66, 62.0)) * flanc[..., None]
        glace = np.array((96, 126, 150.0)) * (1 - flanc[..., None]) + np.array((250, 250, 248.0)) * flanc[..., None]
        coul = roche + (glace - roche) * neige[..., None]
        brume = np.clip(0.50 - el[:, None] / 22 + loin, 0.04, 0.75)[..., None]
        coul += (np.array((186, 214, 224.0)) - coul) * brume
        image += (coul - image) * masque[..., None]

    # Ville : (azimut, largeur, élévation), dans les deux directions relevées puis complétée à l'est.
    im = Image.fromarray(np.clip(image, 0, 255).astype(np.uint8))
    d = ImageDraw.Draw(im)
    tours = [(6.0, 3.6, 28.0, "aiguille"), (9.4, 1.9, 15.9, ""), (17.5, 2.7, 20.3, ""), (20.8, 1.9, 15.3, ""), (24.2, 1.7, 12.0, ""), (25.6, 5.0, 9.3, "large"),
             (12.6, 8.6, 7.3, "large"), (-4.2, 2.5, 9.5, ""), (-7.2, 2.1, 16.0, ""), (-13.8, 3.3, 14.5, "arche"), (-18, 2.4, 13.2, ""), (-21.6, 4.3, 11.8, "large"),
             (32.5, 2.9, 10.8, "large"), (37, 2.1, 7.7, ""), (-34.5, 2.2, 9.6, ""), (-0.3, 5.0, 7.0, "large"), (-28, 3.2, 8.6, "large"),
             (130.2, 7.1, 11.8, "large"), (122.9, 7.3, 8.9, "large"), (138.6, 3.3, 6.5, ""), (146.3, 2.7, 7.5, ""), (154.2, 4.5, 16.2, ""), (149.9, 4.2, 5.5, "large"),
             (158.3, 2.8, 7.7, ""), (162.1, 3.3, 12.3, ""), (168.9, 7.5, 14.4, "large"), (178.9, 3.7, 16.1, "arche"), (-175.9, 3.9, 14.6, ""), (-169.1, 4.5, 21.3, ""), (-160.5, 3.5, 6.3, "large")]
    az0 = 43.0
    while az0 < 116:
        l = rng.uniform(2.2, 6.5)
        tours.append((az0, l, rng.uniform(5, 9) + (7 if rng.random() < 0.28 else 0), "large" if l > 3.6 else ""))
        az0 += l * rng.uniform(0.75, 1.3)
    for a0 in np.arange(-32, 180, 4.1):
        tours.append((a0 + rng.uniform(-1, 1), rng.uniform(2.5, 4.5), rng.uniform(3.2, 5.6), "large"))
    Y = lambda e_: (85 - e_) * PPD
    for a0, l, h, genre in sorted(tours, key=lambda t: -t[2] if t[2] < 6 else t[2] * 0.01 - 99):
        tour(d, (a0 % 360) * PPD, l * PPD, Y(h), Y(-1.0), genre, np.interp(h, [3, 9, 20], [0.40, 0.18, 0.06]))
        if a0 % 360 * PPD + l * PPD > W:
            tour(d, (a0 % 360) * PPD - W, l * PPD, Y(h), Y(-1.0), genre, 0.2)
    # Tribune allongée derrière le but bleu.
    g, dr = 109 * PPD, 137 * PPD
    d.polygon([(g, Y(6.4)), (dr, Y(4.6)), (dr, Y(0)), (g, Y(0))], fill=(112, 110, 104))
    for k in range(38):
        px = g + (dr - g) * k / 38
        s = Y(6.4) + (Y(4.6) - Y(6.4)) * k / 38
        d.rectangle((px, s + 14, px + 9, s + 40), fill=(62, 66, 72))
        d.rectangle((px + 2, s + 46, px + 14, s + 70), fill=(80, 82, 84))
    image = np.asarray(im).astype(float)

    # Rideaux d'arbres et prairie, adoucis par l'air.
    for base, ampl, coul, f0 in ((2.7, 1.7, (104, 150, 88), 40), (1.4, 1.3, (128, 146, 78), 70)):
        n = nuage(8, W, 0.9, f0)[0]
        bosse = base + ampl * (n - 0.5) + 0.5 * (nuage(8, W, 0.3, 300)[0] - 0.5)
        m = np.clip((bosse[None] - el[:, None]) * PPD * 0.6, 0, 1)[..., None]
        g2 = nuage(256, W, 1.0, 220, sy=24)[np.clip(np.arange(H) - (H - 256), 0, 255)]
        eclat = np.clip(0.62 + 0.75 * (g2 - 0.35) - 0.10 * (bosse[None] - el[:, None]), 0.55, 1.35)[..., None]
        image += (np.array(coul, float) * eclat - image) * m
    ecrire("panorama.jpg", image, quality=93, subsampling=0)


def tour(d, cx, l, haut, bas, genre, voile):
    g, dr = cx - l / 2, cx + l / 2
    air = np.array((176, 212, 226.0))
    ton = lambda c: tuple(int(v) for v in np.array(c, float) * (1 - voile) + air * voile)
    k = rng.uniform(0.88, 1.12)
    ombre, face, vitre, trait = (np.array(c) * k for c in ((24, 34, 50.0), (44, 64, 86.0), (112, 156, 184.0), (28, 40, 58.0)))
    arete = g + l * (0.36 if genre != "large" else 0.22)
    corps = [(g, haut, dr, bas)]
    if genre == "aiguille":
        # Trois retraits, puis un couronnement en deux griffes.
        H_ = bas - haut
        corps = [(g, haut + H_ * 0.46, dr, bas), (g + l * 0.13, haut + H_ * 0.17, dr - l * 0.13, bas), (g + l * 0.22, haut + H_ * 0.10, dr - l * 0.20, bas)]
        d.polygon([(g + l * 0.22, haut + H_ * 0.11), (g + l * 0.30, haut + H_ * 0.055), (g + l * 0.43, haut + H_ * 0.10)], fill=ton(ombre))
        d.polygon([(g + l * 0.42, haut + H_ * 0.11), (g + l * 0.74, haut), (dr - l * 0.20, haut + H_ * 0.11)], fill=ton(face))
        d.polygon([(g + l * 0.60, haut + H_ * 0.11), (g + l * 0.74, haut), (dr - l * 0.20, haut + H_ * 0.11)], fill=ton(vitre * 0.8))
    for x0, y0, x1, y1 in corps:
        xa = x0 + (x1 - x0) * (arete - g) / l
        d.rectangle((x0, y0, xa, y1), fill=ton(ombre))
        d.rectangle((xa, y0, x1, y1), fill=ton(face))
        pas, etage = (5, 7) if genre != "large" else (6, 7)
        x = x0 + 2
        while x < x1 - 3:
            sombre = x < xa
            y = y0 + 4
            while y < y1:
                if rng.random() < 0.80:
                    c = (vitre if not sombre else vitre * 0.55) * rng.uniform(0.62, 1.18)
                    d.rectangle((x, y, min(x + pas - 3, x1 - 1), y + etage - 4), fill=ton(np.clip(c, 0, 255)))
                y += etage
            x += pas
        for s in np.arange(y0 + rng.uniform(20, 60), y1, rng.uniform(46, 90)):
            d.rectangle((x0, s, x1, s + 2), fill=ton(trait))
        d.line((x0, y0, x1, y0), fill=ton(vitre * 1.15), width=2)
    if genre == "arche":
        d.rectangle((g + l * 0.28, haut + l * 0.28, dr - l * 0.26, haut + l * 1.5), fill=ton((150, 204, 216)))
    elif genre == "" and l > 40:
        d.rectangle((g + l * 0.3, haut - 7, dr - l * 0.2, haut), fill=ton(ombre))


PARTIES = {"sol": sol, "herbe": herbe, "metal": metal, "feuillage": feuillage, "affiches": affiches, "ciel": ciel}
if __name__ == "__main__":
    DOSSIER.mkdir(exist_ok=True)
    for nom in sys.argv[1:] or PARTIES:
        PARTIES[nom]()
