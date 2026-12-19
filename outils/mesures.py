"""Prépare des départs de la suite publique RocketGPU, sans ressources du jeu."""
import json
import sys
import numpy as np


def convertir(v):
    return [-float(v[0]), float(v[2]), -float(v[1])]


def trajectoires(archive):
    with np.load(archive, allow_pickle=False) as donnees:
        meta = json.loads(donnees["meta"].tobytes())
        etats = donnees["truth"]
        touches = donnees["ctl"]
        t = donnees["frame"]
        for debut in np.flatnonzero(np.diff(donnees["held"].astype(int)) == -1) + 1:
            fin = debut + 120
            if fin > len(t) or t[fin - 1] - t[debut] != 119:
                continue
            for index, modele in enumerate(meta["public_cars"]):
                if modele != "OCTANE":
                    continue
                initial = etats[debut - 1, index]
                cap = float(np.arctan2(initial[12], initial[9]))
                lignes = []
                for i in range(debut, fin):
                    e = etats[i, index]
                    # Positions et vitesses de la suite en unités Bullet (50 uu).
                    lignes.append(touches[i, index].tolist() + convertir(e[:3] / 2)
                                  + convertir(e[3:6] / 2) + convertir(-e[6:9])
                                  + convertir(e[9::3]) + convertir(e[11::3]))
                yield [convertir(initial[:3] / 2), cap, lignes, bool(touches[debut-1, index, 5])]


def ballons(archive):
    """Intervalles disjoints sans interaction avec un joueur, classés avant le test."""
    with np.load(archive, allow_pickle=False) as donnees:
        etats = donnees["truth"]
        t = donnees["frame"]
        held = donnees["held"]
        for debut in range(0, len(t) - 120, 120):
            fin = debut + 120
            if t[fin] - t[debut] != 120 or held[debut:fin+1].any():
                continue
            groupe = etats[debut:fin+1]
            b = groupe[:, -1]
            pos = b[:, :3] / 2
            if pos[0, 2] < 1.0 or np.linalg.norm(b[0, 3:6]) < 0.1:
                continue
            if np.linalg.norm(pos[:, None, :] - groupe[:, :-1, :3] / 2, axis=2).min() < 2.1:
                continue
            x, y = abs(pos[:, 0]), abs(pos[:, 1])
            mur = (x > 37.4) | (y > 47.6) | (x + y > 75.0) | (pos[:, 2] > 19.4)
            nature = "bord" if mur.any() else ("rebond" if pos[:, 2].min() < 1.0 else "vol")
            yield [nature, [convertir(e[:3] / 2) + convertir(e[3:6] / 2) + convertir(-e[6:9]) for e in b]]


if __name__ == "__main__":
    with open(sys.argv[1], "w", encoding="utf-8") as sortie:
        json.dump({"voitures": [t for f in sys.argv[2:] for t in trajectoires(f)],
                   "ballons": [t for f in sys.argv[2:] for t in ballons(f)]}, sortie)
