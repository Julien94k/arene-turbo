"""Extrait un entraînement solo du JSON de rrrocket -n, sans les données de compte."""
import argparse
import json
from math import hypot
from pathlib import Path
from statistics import median


def vecteur(v):
    return [v[k] / 100 for k in "xyz"] if v else [0, 0, 0]


def pose(etat):
    return vecteur(etat["location"]) + vecteur(etat["linear_velocity"]) + [
        etat["rotation"][k] for k in "xyzw"
    ]


def extraire(donnees):
    objets = donnees["objects"]
    acteurs = {}
    lignes = []
    voiture = balle = None
    suivi, turbo, flip = True, False, False
    frames = donnees["network_frames"]["frames"]
    for frame in frames:
        for ident in frame["deleted_actors"]:
            acteurs.pop(ident, None)
        for acteur in frame["new_actors"]:
            nom = objets[acteur["object_id"]]
            acteurs[acteur["actor_id"]] = nom
            if nom == "Archetypes.Car.Car_Default":
                if sum(n == nom for n in acteurs.values()) > 1:
                    raise ValueError("Le test nécessite un seul véhicule.")
                voiture = None
                turbo = flip = False
            elif nom.startswith("Archetypes.Ball."):
                balle = None
        for mod in frame["updated_actors"]:
            nom = acteurs.get(mod["actor_id"], "")
            cle = objets[mod["object_id"]].split(":")[-1]
            attr = mod["attribute"]
            if cle == "ReplicatedRBState":
                if nom == "Archetypes.Car.Car_Default":
                    voiture = pose(attr["RigidBody"])
                elif nom.startswith("Archetypes.Ball."):
                    balle = pose(attr["RigidBody"])
            elif cle == "bUsingSecondaryCamera":
                suivi = attr["Boolean"]
            elif cle == "ReplicatedActive":
                if nom.endswith("Component_Boost"):
                    turbo = bool(attr["Byte"] % 2)
                if nom.endswith("Component_Dodge"):
                    flip = bool(attr["Byte"] % 2)
        if voiture and balle:
            lignes.append([frame["time"] - frames[0]["time"], *voiture, *balle, suivi, turbo, flip])
    if len(lignes) < 2:
        raise ValueError("Trajectoire manquante, vérifier le mode réseau de rrrocket.")
    return lignes


def mesurer_terrain(lignes):
    """Projette le centre de la voiture jusqu'au plan d'appui des roues."""
    appuis = {"côté": [], "fond": [], "pan à 45°": []}
    repos = [l[3] for l in lignes if 0.1 < l[3] < 0.25 and hypot(*l[4:7]) < 0.05]
    if not repos:
        raise ValueError("Il faut un arrêt au sol pour mesurer la garde au sol.")
    hauteur = median(repos)
    for l in lignes:
        x, y, z, w = l[7:11]
        # Axe vertical local après rotation par le quaternion du replay.
        nx, ny, nz = 2*(x*z + w*y), 2*(y*z - w*x), 1 - 2*(x*x + y*y)
        if abs(nz) > 0.03 or abs(nx*l[4] + ny*l[5] + nz*l[6]) > 0.15:
            continue
        px, py = l[1] - hauteur*nx, l[2] - hauteur*ny
        if abs(nx) > 0.999 and px*nx < 0:
            appuis["côté"].append(abs(px))
        elif abs(ny) > 0.999 and py*ny < 0:
            appuis["fond"].append(abs(py))
        elif abs(abs(nx) - abs(ny)) < 0.025 and px*nx < 0 and py*ny < 0:
            appuis["pan à 45°"].append(abs(px) + abs(py))
    for nom, valeurs in appuis.items():
        if valeurs:
            print(f"{nom} : médiane {median(valeurs):.3f} m ({len(valeurs)} échantillons)")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("entree", type=Path)
    parser.add_argument("sortie", type=Path)
    parser.add_argument("--terrain", action="store_true", help="Estimer les plans parcourus sur les roues.")
    args = parser.parse_args()
    donnees = json.loads(args.entree.read_text(encoding="utf-8-sig"))
    lignes = extraire(donnees)
    args.sortie.write_text(json.dumps(lignes, separators=(",", ":")), encoding="utf-8")
    print(f"{len(lignes)} états sur {lignes[-1][0]:.2f} s")
    if args.terrain:
        mesurer_terrain(lignes)
