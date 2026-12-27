"""Fabrique les sons de l'Arène Turbo dans arene/sons/ (synthèse pure, aucun extrait d'une vidéo ou d'un jeu).

Niveaux, harmoniques et durées viennent des mesures faites sur l'entraînement libre filmé
(docs/technique.md, « Sons »). Toutes les valeurs en dB sont celles de la vidéo : GAIN les
relève d'autant pour chaque fichier, et bruitage.gd les remet au même équilibre.
usage : python outils/construire_sons_arene.py [nom …]
Sans nom, tous les sons sont refaits. Le bruit tiré au hasard change un peu d'une version de numpy à l'autre : pour ne pas
toucher aux sons déjà validés, donner seulement les noms à refaire (« decompte engagement »).
"""
from pathlib import Path
import sys
import wave

import numpy as np

SR = 44100
GAIN = 12.0
SORTIE = Path(__file__).resolve().parent.parent / "arene" / "sons"
rng = np.random.default_rng(734)


def temps(duree):
    return np.arange(int(SR * duree)) / SR


def bruit(n, tiers):
    """Bruit périodique (boucle parfaite) dont chaque tiers d'octave a le niveau demandé [(Hz, dB), …]."""
    f = np.fft.rfftfreq(n, 1 / SR)[1:]
    hz, db = zip(*tiers)
    puissance = 10 ** (np.interp(np.log(f), np.log(hz), db, left=-120, right=-120) / 10) / (f * 0.2316 * n / SR)
    s = np.zeros(n // 2 + 1, complex)
    s[1:] = np.sqrt(2 * puissance) * n / 2 * np.exp(2j * np.pi * rng.random(len(f)))
    return np.fft.irfft(s, n)


def ecrire(nom, s, gain=GAIN):
    if len(sys.argv) > 1 and nom not in sys.argv[1:]:
        return
    s = s * 10 ** (gain / 20)
    crete = np.abs(s).max()
    assert crete <= 1.0, (nom, crete)
    SORTIE.mkdir(exist_ok=True)
    with wave.open(str(SORTIE / f"{nom}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((s * 32767).astype("<i2").tobytes())
    print(f"{nom:16s} {len(s) / SR:4.2f} s  crête {20 * np.log10(crete):5.1f} dB")


def moteur(base, ordres, tiers, accord, flottement=0.0):
    """Harmoniques d'un régime donné. accord proche de 1 aligne les phases : on entend chaque explosion."""
    t = temps(3.0)
    phase = 2 * np.pi * base * t + flottement * np.sin(2 * np.pi * t / 1.5) + 0.6 * flottement * np.sin(2 * np.pi * t + 1.0)
    s = bruit(len(t), tiers)
    for k, db in enumerate(ordres, 1):
        s += 10 ** (db / 20) * np.cos(k * phase + (1 - accord) * rng.random() * 2 * np.pi)
    return s


# Bandes d'un bruit bref, en Hz : chacune suit sa propre enveloppe [(ms, dB), …].
BANDES = {280: 420, 420: 640, 640: 1000, 1000: 1600, 1600: 2600, 2600: 4200, 4200: 7000, 7000: 11000, 11000: 16000}


def souffle(duree, tables, grain=0.0):
    t = temps(duree)
    s = np.zeros_like(t)
    for bas, points in tables.items():
        haut = BANDES[bas]
        f = np.fft.rfftfreq(len(t), 1 / SR)
        b = np.fft.irfft(((f >= bas) & (f < haut)) * np.exp(2j * np.pi * rng.random(len(f))), len(t))
        b /= np.sqrt((b ** 2).mean())
        ms, db = zip(*points)
        s += b * 10 ** (np.interp(t * 1000, ms, db) / 20)
    if grain: # souffle haché
        haches = np.interp(t, np.arange(0, duree + 0.02, 0.011), rng.uniform(1 - grain, 1 + grain, int(duree / 0.011) + 4)[:len(np.arange(0, duree + 0.02, 0.011))])
        s *= haches
    return s * np.minimum(1, t / 0.0006) * np.minimum(1, (duree - t) / 0.02)


def plongeon(duree, f0, f1, glisse, points):
    """Grave qui plonge de f0 à f1 Hz : le cœur d'une frappe, d'un turbo ou d'une réception."""
    t = temps(duree)
    phase = 2 * np.pi * np.cumsum(f1 + (f0 - f1) * np.exp(-t / glisse)) / SR
    ms, db = zip(*points)
    env = 10 ** ((np.interp(t * 1000, ms, db) + 3) / 20)
    return env * np.sin(phase) * np.minimum(1, t / 0.0015) * np.minimum(1, (duree - t) / 0.02)


def carillon(notes, duree, grave=0.0):
    t = temps(duree)
    s = np.zeros_like(t)
    for hz, debut, a in notes:
        u = np.maximum(0, t - debut)
        s += a * (t >= debut) * np.exp(-u / 0.11) * np.minimum(1, u / 0.004) * (np.sin(2 * np.pi * hz * u) + 0.25 * np.sin(4 * np.pi * hz * u))
    s += grave * np.sin(2 * np.pi * np.cumsum(70 + 90 * np.minimum(1, t / duree)) / SR) * np.exp(-t / 0.2)
    return s * np.minimum(1, (duree - t) / 0.05)


# Moteur : au ralenti 17 Hz, les gaz ouverts autour de 45 Hz, puis relâché en roulant.
ecrire("moteur_ralenti", moteur(17, [-90, -60, -56, -33, -39, -39, -41, -49, -52, -51, -50, -60, -60, -61, -64, -67, -67, -69, -71, -71, -74, -75, -73, -70],
    [(30, -62), (60, -50), (160, -52), (320, -64), (640, -78), (1250, -88), (16000, -88)], 0.82, 0.12))
ecrire("moteur_charge", moteur(45, [-62, -36, -44, -33, -51, -33, -53, -50, -51, -47, -52, -45, -62, -50, -59, -41, -51, -47, -51, -50, -56, -56, -62, -65,
    -67, -69, -70, -72, -73, -71, -70, -74], [(60, -72), (100, -63), (200, -60), (400, -57), (800, -54), (1250, -58), (2000, -60), (5000, -61), (8000, -65),
    (12500, -65), (18000, -80)], 0.35, 0.03))
ecrire("moteur_lache", moteur(32, [-80, -48, -46, -41, -60, -37, -62, -58, -60, -60, -62, -57, -62, -62, -62, -62, -60, -60, -62, -60],
    [(60, -58), (160, -54), (400, -56), (800, -54), (1600, -58), (3000, -60), (6300, -60), (10000, -72), (16000, -80)], 0.5, 0.06))

# Turbo : un claquement et un grave qui plonge, puis un souffle bien plus discret que le moteur.
t3 = temps(3.0)
ecrire("turbo", bruit(len(t3), [(40, -66), (63, -54), (100, -50), (200, -46), (315, -46), (800, -48), (1250, -52), (2500, -53), (4000, -52), (6300, -49), (8000, -50),
    (12500, -53), (17000, -66)]) * (1 + 0.16 * np.sin(2 * np.pi * 19 * t3) + 0.12 * np.sin(2 * np.pi * 31 * t3 + 1.1)))
ecrire("turbo_depart", plongeon(0.42, 270, 50, 0.026, [(0, -30), (20, -28), (60, -32), (110, -37), (160, -43), (300, -62)]) + souffle(0.42, {
    420: [(0, -44), (100, -45), (250, -52), (400, -66)], 640: [(0, -43), (20, -52), (200, -56), (400, -70)],
    1000: [(0, -35), (14, -41), (40, -45), (90, -51), (200, -53), (400, -68)], 1600: [(0, -30), (14, -38), (30, -43), (80, -45), (140, -51), (400, -66)],
    2600: [(0, -34), (14, -41), (90, -47), (180, -52), (400, -66)], 4200: [(0, -35), (14, -42), (140, -45), (220, -50), (400, -66)],
    7000: [(0, -39), (14, -46), (70, -45), (140, -47), (250, -51), (400, -68)], 11000: [(0, -41), (14, -52), (140, -50), (400, -72)]}))

# Frappes : le même « toc » pour toutes, relevé sur douze contacts du 19 décembre (docs/technique.md, « Impacts »). Un tir de 27 m/s n'a
# que 3 à 4 dB de plus qu'une touche de dribble. Niveaux au milieu de chaque tranche, fond de la vidéo retiré.
hasard = np.random.default_rng(1224) # à part : retoucher les frappes ne change pas les autres sons
TRANCHES = (3, 9, 16, 25, 37, 52, 70, 92, 122, 165)
FRAPPES = {
    "douce": {0: (-39, -36, -30, -29, -29.5, -33, -33, -36, -41, -50), 250: (-40, -37, -37, -40, -45, -48, -50, -53, -58, -66),
              500: (-39, -39, -40, -46, -47, -48, -51, -54, -59, -67), 1000: (-38, -42, -43, -49, -51, -53, -58, -61, -66, -74),
              2000: (-38, -44, -47, -51, -53, -54, -57, -60, -66, -74), 4000: (-44, -50, -52, -59, -60, -61, -64, -67, -72, -80),
              8000: (-59, -63, -64, -68, -68, -69, -71, -74, -78, -84)},
    "moyenne": {0: (-34.8, -33.5, -29.4, -26.8, -29, -33.5, -34, -36, -40, -49), 250: (-39, -37, -40, -44, -44, -50, -53, -55, -60, -68),
                500: (-39, -41, -42, -45, -47, -50, -53, -56, -60, -68), 1000: (-36, -42, -42, -50, -50, -51, -53, -56, -60, -68),
                2000: (-33, -41, -45, -49, -50, -51, -54, -56, -60, -68), 4000: (-37, -48, -48, -56, -56, -57, -58, -60, -64, -72),
                8000: (-50, -58, -60, -61, -61, -61, -63, -65, -68, -76)},
    "forte": {0: (-34.7, -29.6, -24.8, -25.4, -26.5, -28, -31, -32, -36, -45), 250: (-34, -36, -38, -37, -38, -41, -44, -47, -52, -60),
              500: (-32, -34, -36, -39, -42, -45, -48, -51, -55, -63), 1000: (-29, -34, -37, -42, -45, -47, -49, -52, -56, -64),
              2000: (-33, -36, -42, -45, -47, -48, -51, -53, -57, -65), 4000: (-36, -45, -48, -52, -53, -54, -55, -57, -61, -69),
              8000: (-49, -54, -57, -59, -59, -60, -61, -63, -66, -74)}}


def toc(tables, z):
    """Grave qui plonge de 250 à 50 Hz, et un bruit par octave au-dessus. z décale un peu la hauteur d'une variante à l'autre."""
    n = int(SR * 0.24)
    t = np.arange(n) / SR
    enveloppe = lambda db: 10 ** (np.interp(t * 1000, TRANCHES, db) / 20)
    phase = 2 * np.pi * np.cumsum(z * (50 + 200 * np.exp(-t / 0.022))) / SR
    s = np.sqrt(2) * enveloppe(tables[0]) * np.sin(phase)
    f = np.fft.rfftfreq(n, 1 / SR)
    for bas, db in tables.items():
        if bas:
            spectre = np.fft.rfft(hasard.standard_normal(n))
            spectre[(f < bas * z) | (f >= 2 * bas * z)] = 0
            b = np.fft.irfft(spectre, n)
            s += b / b.std() * enveloppe(db)
    return s * np.minimum(1, t / 0.0008) * np.minimum(1, (t[-1] - t) / 0.03)


# recalage : écart en dB relevé sur le son enregistré à la sortie du jeu.
for (genre, tables), recalage in zip(FRAPPES.items(), (1.2, 1.5, 1.5)):
    for variante, z in enumerate((0.95, 1.0, 1.06), 1):
        ecrire(f"frappe_{genre}_{variante}", toc(tables, z), GAIN + recalage)
# Rebond du ballon : absent des mesures, garde son ancien timbre.
CLAQUE = {280: (-39, -50, -58), 420: (-38, -50, -58), 640: (-37, -48, -56), 1000: (-34, -48, -55), 1600: (-34, -49, -56), 2600: (-36, -52, -60), 4200: (-40, -57, -66), 7000: (-48, -65, -76)}
ecrire("rebond", 0.8 * plongeon(0.20, 240, 62, 0.022, [(0, -33), (20, -30), (60, -37), (150, -58)]) + 0.5 * souffle(0.20, {bas: [(0, a), (13, a - 6), (24, b), (150, c - 8)] for bas, (a, b, c) in CLAQUE.items()}))

# Réception : les roues avant puis arrière, et la caisse qui s'écrase 80 ms après.
tap = {280: [(0, -35), (40, -34), (80, -40), (140, -41), (180, -46), (380, -56)], 420: [(0, -33), (20, -35), (50, -41), (100, -44), (200, -45), (400, -56)],
    640: [(0, -34), (20, -34), (50, -40), (120, -41), (200, -46), (400, -54)], 1000: [(0, -36), (20, -40), (60, -44), (120, -46), (200, -53), (400, -60)],
    1600: [(0, -37), (20, -41), (60, -44), (100, -48), (180, -55), (400, -64)], 2600: [(0, -41), (40, -44), (90, -49), (180, -54), (400, -62)],
    4200: [(0, -45), (40, -47), (90, -53), (200, -56), (400, -66)], 7000: [(0, -58), (40, -57), (140, -62), (400, -72)]}
s = plongeon(0.42, 260, 128, 0.02, [(0, -33), (30, -30), (80, -32), (130, -42), (260, -62)]) + souffle(0.42, tap)
s += plongeon(0.42, 48, 46, 0.1, [(0, -70), (40, -48), (70, -33), (110, -30), (180, -37), (280, -48), (400, -64)])
retard = int(0.062 * SR)
s[retard:] += 0.55 * souffle(0.42, {k: v for k, v in tap.items() if k < 4200})[:-retard]
ecrire("reception", s)

# Saut : les vérins soufflent haché pendant 0,16 s et se coupent net. Le flip est un long souffle qui s'assourdit.
ecrire("saut", plongeon(0.30, 190, 72, 0.03, [(0, -34), (40, -34), (120, -40), (200, -50), (290, -66)]) + souffle(0.30, {
    280: [(0, -36), (40, -42), (160, -45), (220, -54), (290, -66)], 420: [(0, -35), (40, -41), (100, -41), (170, -44), (210, -54), (290, -66)],
    640: [(0, -38), (30, -42), (60, -39), (100, -41), (165, -43), (200, -54), (290, -66)], 1000: [(0, -40), (60, -42), (100, -45), (165, -49), (190, -56), (290, -68)],
    1600: [(0, -37), (30, -40), (60, -39), (100, -44), (165, -46), (185, -54), (290, -68)], 2600: [(0, -36), (30, -38), (60, -35), (100, -41), (165, -40), (180, -53), (290, -68)],
    4200: [(0, -38), (30, -37), (60, -34), (100, -36), (165, -36), (180, -51), (290, -68)], 7000: [(0, -42), (60, -41), (100, -44), (165, -40), (180, -55), (290, -72)],
    11000: [(0, -51), (60, -54), (165, -57), (180, -68), (290, -80)]}, 0.55))
ecrire("flip", plongeon(0.58, 96, 47, 0.05, [(0, -44), (50, -36), (180, -38), (320, -44), (560, -60)]) + souffle(0.58, {
    280: [(0, -38), (60, -37), (200, -40), (300, -50), (560, -70)], 420: [(0, -42), (50, -40), (140, -39), (220, -42), (300, -50), (560, -70)],
    640: [(0, -43), (60, -38), (120, -39), (180, -40), (260, -43), (340, -48), (560, -62)], 1000: [(0, -44), (60, -40), (220, -39), (280, -41), (340, -45), (450, -50), (560, -62)],
    1600: [(0, -47), (50, -39), (140, -40), (240, -41), (340, -45), (420, -49), (560, -62)], 2600: [(0, -46), (50, -42), (180, -41), (260, -43), (440, -48), (560, -62)],
    4200: [(0, -46), (60, -43), (140, -42), (220, -43), (320, -46), (420, -53), (540, -66)], 7000: [(0, -47), (60, -44), (200, -42), (320, -45), (420, -60), (560, -76)],
    11000: [(0, -54), (100, -57), (200, -62), (400, -76)]}, 0.15))
ecrire("double_saut", plongeon(0.48, 150, 55, 0.03, [(0, -29), (30, -32), (80, -38), (200, -46), (400, -62)]) + souffle(0.48, {
    280: [(0, -39), (40, -37), (140, -38), (280, -43), (470, -56)], 420: [(0, -39), (40, -36), (140, -37), (220, -42), (470, -58)],
    640: [(0, -35), (80, -34), (140, -38), (220, -41), (340, -46), (470, -60)], 1000: [(0, -36), (80, -37), (180, -40), (280, -46), (470, -60)],
    1600: [(0, -37), (60, -39), (140, -41), (220, -45), (470, -58)], 2600: [(0, -38), (60, -41), (140, -43), (280, -48), (470, -60)],
    4200: [(0, -39), (100, -43), (220, -47), (470, -60)], 7000: [(0, -40), (100, -47), (220, -51), (470, -64)], 11000: [(0, -43), (40, -51), (220, -57), (470, -72)]}, 0.2))

# Flip reset : deux éclats brillants à 135 ms d'écart, un silence net entre les deux, puis un scintillement.
eclat1 = {640: [(0, -44), (40, -46), (48, -52), (76, -72)], 1000: [(0, -43), (30, -42), (48, -48), (76, -72)], 1600: [(0, -41), (30, -40), (48, -46), (76, -72)],
    2600: [(0, -33), (30, -35), (48, -37), (78, -70)], 4200: [(0, -34), (30, -37), (48, -39), (78, -70)], 7000: [(0, -39), (40, -43), (48, -46), (78, -74)], 11000: [(0, -42), (40, -46), (78, -78)]}
eclat2 = {420: [(0, -40), (40, -46), (90, -56), (300, -74)], 640: [(0, -36), (30, -40), (60, -45), (90, -55), (300, -72)], 1000: [(0, -33), (20, -37), (50, -42), (62, -37), (85, -44), (120, -53), (330, -68)],
    1600: [(0, -33), (20, -38), (50, -43), (62, -36), (85, -43), (120, -50), (330, -66)], 2600: [(0, -35), (20, -39), (50, -45), (62, -38), (90, -44), (330, -60)],
    4200: [(0, -37), (50, -45), (62, -40), (90, -46), (330, -62)], 7000: [(0, -42), (50, -51), (62, -46), (90, -51), (330, -66)], 11000: [(0, -42), (50, -54), (62, -49), (330, -72)]}
s = np.zeros(int(0.62 * SR))
for debut, d, eclat in ((0.0, 0.13, eclat1), (0.135, 0.36, eclat2)):
    b = souffle(d, eclat)
    s[int(debut * SR):int(debut * SR) + len(b)] += b
t = temps(0.62)
for hz, db in ((2960, -47), (3720, -46), (5240, -49)): # un peu de métal dans l'éclat
    s += 10 ** (db / 20) * np.sin(2 * np.pi * hz * t) * (np.exp(-t / 0.03) + (t > 0.135) * np.exp(-np.maximum(0, t - 0.135) / 0.07))
b = plongeon(0.2, 150, 62, 0.03, [(0, -38), (30, -36), (90, -44), (190, -62)])
s[int(0.135 * SR):int(0.135 * SR) + len(b)] += b
ecrire("reset", s)

# Passage supersonique : un grondement grave de 0,4 s. Dérapage : terre broyée, de 100 à 6 000 Hz.
t = temps(0.75)
s = bruit(len(t), [(35, -52), (50, -38), (63, -33), (80, -32), (100, -37), (160, -46), (400, -52), (1250, -55), (4000, -58), (9000, -70)])
s *= np.interp(t * 1000, [0, 60, 380, 560, 750], [0.5, 1, 0.9, 0.25, 0])
s[:int(0.2 * SR)] += 0.6 * plongeon(0.2, 250, 60, 0.03, [(0, -31), (60, -34), (180, -50)])
ecrire("passage", s)
grain = np.clip(1 + 0.38 * bruit(len(t3), [(6, -8), (14, -4), (40, -4), (60, -20)]) * 2, 0.2, 2.4)
ecrire("derapage", bruit(len(t3), [(60, -58), (100, -49), (250, -49), (500, -48), (1000, -48), (1600, -50), (3000, -54), (6300, -54), (8000, -60), (10000, -68), (16000, -84)]) * grain)

# Vent de la vitesse supersonique : un souffle clair, par rafales. Celui du flip est dans le son du flip.
rafales = 1 + 0.28 * np.sin(2 * np.pi * t3 / 1.5) * np.sin(2 * np.pi * 5 * t3 / 3 + 0.7) + 0.16 * np.sin(2 * np.pi * 3 * t3 + 1.9)
ecrire("vent", bruit(len(t3), [(250, -70), (500, -60), (1000, -55), (1600, -52), (2500, -53), (4000, -52), (6300, -54), (10000, -56), (14000, -62), (18000, -76)]) * rafales)

# Absents de la vidéo (réserve infinie) : ramassage des recharges, inchangé.
for nom, s, db in (("dalle", carillon([(660, 0, 0.7), (990, 0.045, 0.8)], 0.32), -5), ("sphere", carillon([(440, 0, 0.7), (660, 0.05, 0.7), (990, 0.10, 0.8), (1320, 0.15, 0.6)], 0.62, 0.9), -3)):
    ecrire(nom, s / np.abs(s).max() * 10 ** (db / 20), 0.0)

# Décompte d'engagement : trois notes brèves, puis une plus haute et plus longue au coup d'envoi. Rocket League n'est pas copié,
# la hauteur, la durée et le timbre sont les nôtres.
for nom, hz, duree, chute, db in (("decompte", 587.33, 0.34, 0.085, -8), ("engagement", 880.0, 0.95, 0.26, -5)):
    t = temps(duree)
    corps = sum(a * np.sin(2 * np.pi * hz * k * t * (1 + d)) for k, a, d in ((0.5, 0.55, 0), (1, 1.0, 0), (1, 0.5, 0.0035), (2, 0.28, 0), (3, 0.12, 0.001)))
    corps = np.tanh(1.3 * corps) * np.minimum(1, t / 0.003) * np.where(t < 0.07, 1.0, np.exp(-(np.maximum(0, t - 0.07)) / chute)) * np.minimum(1, (duree - t) / 0.04)
    ecrire(nom, corps / np.abs(corps).max() * 10 ** (db / 20), 0.0)
