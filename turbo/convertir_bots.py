"""Convertit les réseaux de ByteBotpack (SubparNova, MIT) pour la bibliothèque de l'Arène Turbo.

    python turbo/convertir_bots.py dossier_ByteBotpack

Écrit arene/bots/kilobyte.bin et megabyte.bin. Les archives PyTorch sont lues sans PyTorch et sans
exécuter leur contenu : le dépicklage n'accepte que les tenseurs. Format du fichier, petit-boutiste :
"TURBOBT1", nombre de couches n, n + 1 tailles, puis pour chaque couche les poids (sorties × entrées, float16),
les biais (float32) et, sauf pour la dernière, l'échelle et le décalage de LayerNorm (float32).
"""
import hashlib
import io
import json
import pickle
import struct
import sys
import zipfile
from pathlib import Path

import numpy as np

TAILLES = [233, 1024, 1024, 1024, 1024, 512, 512, 90]


class Module:
    """Remplace toute classe de l'archive : garde son état, n'exécute rien."""

    def __init__(self, *_):
        self.etat = {}

    def __setstate__(self, etat):
        self.etat = etat


class Lecteur(pickle.Unpickler):
    def __init__(self, archive):
        racine = next(n for n in archive.namelist() if n.endswith("/data.pkl"))[:-len("data.pkl")]
        super().__init__(io.BytesIO(archive.read(racine + "data.pkl")))
        self.archive, self.racine = archive, racine

    def find_class(self, module, nom):
        if module == "torch._utils" and nom.startswith("_rebuild_tensor"):
            return self.tenseur
        if module == "torch._utils" and nom == "_rebuild_parameter":
            return lambda donnees, *_: donnees
        if module == "collections" and nom == "OrderedDict":
            return dict
        if module == "torch" and nom.endswith("Storage"):
            return nom
        if module.startswith("__torch__"):
            return Module
        raise pickle.UnpicklingError(f"classe refusée : {module}.{nom}")

    def persistent_load(self, identifiant):
        _, genre, cle, *_ = identifiant
        if genre != "FloatStorage":
            raise pickle.UnpicklingError(f"stockage inattendu : {genre}")
        return np.frombuffer(self.archive.read(f"{self.racine}data/{cle}"), "<f4")

    @staticmethod
    def tenseur(stockage, debut, taille, pas, *_):
        attendu = (taille[1], 1) if len(taille) == 2 else (1,)
        if tuple(pas) != attendu:
            raise pickle.UnpicklingError("tenseur non contigu")
        return stockage[debut:debut + int(np.prod(taille))].reshape(taille)


def couches(chemin):
    """Modules de la séquence, dans l'ordre : {'weight': …, 'bias': …}, vide pour une activation."""
    with zipfile.ZipFile(chemin) as archive:
        racine = Lecteur(archive).load()
    sequence = {k: v for k, v in racine.etat.items() if k.isdigit()}
    return [{k: v for k, v in sequence[k].etat.items() if isinstance(v, np.ndarray)}
            for k in sorted(sequence, key=int)]


def convertir(dossier, modele, sortie):
    manifeste = json.loads((dossier / "rlbot/models/manifest.json").read_text())
    if (manifeste["observation_size"], manifeste["actions"], manifeste["tick_skip"], manifeste["action_delay"]) != (233, 90, 8, 7):
        raise SystemExit("Cette version de ByteBotpack change les entrées ou les actions : revoir bots.hpp.")
    empreintes = {f["path"]: f["sha256"] for m in manifeste["models"] for f in m["files"]}
    modules = []
    for nom in ["SHARED_HEAD.lt", "POLICY.lt"]:
        chemin = dossier / "rlbot/models" / modele / nom
        if hashlib.sha256(chemin.read_bytes()).hexdigest() != empreintes[f"models/{modele}/{nom}"]:
            raise SystemExit(f"Empreinte inattendue : {chemin}")
        modules += [m for m in couches(chemin) if m]
    n = len(TAILLES) - 1
    if len(modules) != 2 * n - 1:
        raise SystemExit(f"{len(modules)} couches, {2 * n - 1} attendues")
    with open(sortie, "wb") as f:
        f.write(b"TURBOBT1" + struct.pack(f"<{n + 2}I", n, *TAILLES))
        for i in range(n):
            lineaire = modules[2 * i]
            if lineaire["weight"].shape != (TAILLES[i + 1], TAILLES[i]):
                raise SystemExit(f"Couche {i} : taille {lineaire['weight'].shape}")
            blocs = [lineaire["weight"].astype("<f2"), lineaire["bias"]]
            if i < n - 1:
                norme = modules[2 * i + 1]
                if norme["weight"].shape != (TAILLES[i + 1],):
                    raise SystemExit(f"Norme {i} : taille {norme['weight'].shape}")
                blocs += [norme["weight"], norme["bias"]]
            for bloc in blocs:
                if not np.isfinite(bloc).all():
                    raise SystemExit("Valeur hors de portée du float16")
                f.write(bloc.tobytes())
    print(f"{sortie} : {sortie.stat().st_size / 1e6:.1f} Mo")


def calculer(chemin, entrees):
    """Réseau de référence en NumPy, pour vérifier la bibliothèque."""
    donnees = Path(chemin).read_bytes()
    n, = struct.unpack_from("<I", donnees, 8)
    tailles = struct.unpack_from(f"<{n + 1}I", donnees, 12)
    place = 12 + 4 * (n + 1)

    def lire(genre, forme):
        nonlocal place
        bloc = np.frombuffer(donnees, genre, int(np.prod(forme)), place).reshape(forme)
        place += bloc.nbytes
        return bloc.astype(np.float32)

    x = np.asarray(entrees, np.float32)
    for i in range(n):
        x = x @ lire("<f2", (tailles[i + 1], tailles[i])).T + lire("<f4", (tailles[i + 1],))
        if i < n - 1:
            x = (x - x.mean(-1, keepdims=True)) / np.sqrt(x.var(-1, keepdims=True) + 1e-5)
            x = np.maximum(0, x * lire("<f4", (tailles[i + 1],)) + lire("<f4", (tailles[i + 1],)))
    return x


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit(__doc__)
    cible = Path(__file__).resolve().parents[1] / "arene/bots"
    cible.mkdir(exist_ok=True)
    for nom in ["kilobyte", "megabyte"]:
        convertir(Path(sys.argv[1]), nom, cible / f"{nom}.bin")
