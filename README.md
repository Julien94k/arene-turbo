# L'Arène Turbo

Des voitures à turbo, un ballon géant et deux cages. Un jeu de fan inspiré de Rocket League, fait avec Godot 4.7 :
jeu libre, matchs contre des bots et garage.

*A fan-made car-football game built with Godot 4.7: 120 Hz physics, neural-network bots, free play and a garage.
Unofficial, not affiliated with Psyonix or Epic Games. Code and docs are in French.*

![Un match contre les bots](docs/images/match.png)

- **Physique à 120 Hz** avec [RocketGPU](https://github.com/thecosmicskye/RocketGPU), dans une extension C++.
- **Matchs du 1 contre 1 au 3 contre 3**, de Bronze à Légende +, avec les réseaux de
  [ByteBotpack](https://github.com/SubparN0va/ByteBotpack). Ni Python ni connexion.
- **Caméra réglable**, dont les lois ont été mesurées sur des vidéos de jeu ([détail](docs/camera.md)).
- **Garage** : 12 stickers calculés par shader, deux couleurs de peinture, 12 couleurs de turbo.
- **Images et sons fabriqués par des scripts** du dépôt.

| Jeu libre | Garage |
|---|---|
| ![Jeu libre](docs/images/jeu_libre.png) | ![Garage](docs/images/garage.png) |

## Jouer

Windows x64, avec une carte graphique compatible OpenGL 3.3.

1. Télécharger [Godot 4.7](https://godotengine.org/download) (version standard) et mettre l'exécutable dans un dossier
   `godot/` à la racine du projet.
2. Lancer `jouer.bat`. Le premier lancement importe les ressources et prend un peu plus de temps.

On peut aussi ouvrir `project.godot` dans l'éditeur et appuyer sur F5. Sous Linux, il faut d'abord
[compiler la bibliothèque](turbo/README.md), puis lancer `./jouer.sh`. Cette cible n'a pas été testée.

## Commandes

Les touches sont des positions physiques, notées ici pour un clavier AZERTY. Tout se change dans
**Paramètres → Commandes**.

| Action | Clavier et souris | Manette |
|---|---|---|
| Accélérer, freiner puis reculer | Z, S ou flèches | RT, LT |
| Tourner, et lever ou baisser le nez en vol | Q, D, S, Z | Stick gauche |
| Sauter | Espace ou clic droit | A |
| Turbo | Ctrl ou clic gauche | B |
| Déraper, tonneau libre en vol | Maj | X |
| Roulis gauche, droite | A, E | LB, RB |
| Vue ballon ou voiture | C | Y |
| Regarder derrière | V ou clic milieu | R3 |
| S'emparer du ballon, dribbler, passe, ballon en l'air (jeu libre) | 1, 2, 3, 4 | Croix haut, droite, gauche, bas |
| Nouveau départ (jeu libre) | R | View |
| Pause | Échap ou F1 | Start |

## Le dépôt

| Dossier | Contenu |
|---|---|
| `arene/` | Le jeu : scène, caméra, règles, menus, stade, voiture, shaders, sons |
| `turbo/` | L'extension C++ : physique et bots, avec la [marche à suivre pour la compiler](turbo/README.md) |
| `outils/` | Les scripts qui fabriquent les images, les sons et le modèle |
| `tests/` | Tests automatiques et captures |
| `docs/` | [Fonctionnement](docs/technique.md) et [caméra](docs/camera.md) |

```bash
godot --headless --path . --script res://tests/test_arene.gd   # conduite, collisions, caméra, commandes, garage
godot --headless --path . --script res://tests/test_bots.gd    # bots et règles du match
outils/capturer.sh                                             # parcours du jeu en images, dans captures/
```

## Licence et crédits

Le code est sous [licence MIT](LICENSE). Les composants tiers, leurs licences et l'origine de chaque ressource sont
dans [LICENCES-TIERS.md](LICENCES-TIERS.md). **Le dessin de la voiture appartient à Psyonix et n'est pas couvert par
la licence MIT.**

Merci à Cosmic Skye (RocketGPU), ZealanL (RocketSim), SubparNova (ByteBotpack), à la communauté RLBot et aux
contributeurs de Godot.
