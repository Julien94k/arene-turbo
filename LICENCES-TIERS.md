# Licences et sources

Le code et les ressources produits pour ce projet sont sous licence MIT ([LICENSE](LICENSE)), **sauf** les
éléments ci-dessous.

## Composants tiers

| Composant | Auteur | Licence | Où | Modifications |
|---|---|---|---|---|
| [RocketGPU](https://github.com/thecosmicskye/RocketGPU), révision `506bb8a` | Cosmic Skye, d'après ZealanL | [MIT](licences/LICENCE-RocketGPU.txt), [notice](licences/NOTICE-RocketGPU.txt) | compilé dans `turbo/bin/turbo.dll` | `turbo/plans.patch` |
| [RocketSim](https://github.com/ZealanL/RocketSim), dont RocketGPU est dérivé | ZealanL | [MIT](licences/LICENCE-RocketGPU.txt) | compilé dans `turbo.dll` | par RocketGPU |
| [Bullet Physics](https://github.com/bulletphysics/bullet3), dont RocketGPU porte des routines | Erwin Coumans | [zlib](licences/LICENCE-Bullet.txt) | compilé dans `turbo.dll` | par RocketGPU |
| [godot-cpp](https://github.com/godotengine/godot-cpp), révision `7d69bf2` | contributeurs de Godot | [MIT](licences/LICENCE-godot-cpp.txt) | compilé dans `turbo.dll` | aucune |
| [ByteBotpack](https://github.com/SubparN0va/ByteBotpack), réseaux Kilobyte et Megabyte | SubparNova | [MIT](licences/LICENCE-ByteBotpack.txt) | `arene/bots/*.bin`, et `turbo/bots.hpp` pour les observations, les actions et les niveaux | poids convertis en float16, calcul réécrit en C++ |
| [Chakra Petch](https://github.com/m4rc1e/Chakra-Petch) | The Chakra Petch Project Authors | [SIL OFL 1.1](licences/OFL-ChakraPetch.txt) | `polices/` | aucune |

[Godot Engine](https://godotengine.org) (MIT) fait tourner le jeu. Les distributions Windows incluent le moteur,
sa licence et les notices de ses dépendances dans `licences/Godot-LICENSE.txt` et `licences/Godot-COPYRIGHT.txt`.
L'installateur utilise [NSIS](https://nsis.sourceforge.io/) 3.11 avec zlib (voir `licences/NSIS.txt`).

## Ce que la licence MIT de ce dépôt ne couvre pas

L'Arène Turbo est un projet de fan, gratuit et non officiel. **Il n'est ni affilié à Psyonix ou Epic Games, ni
approuvé par eux.** Rocket League, Fennec et les autres noms cités sont des marques de leurs propriétaires.

- **La voiture** (`arene/fennec.glb` et la forme décrite dans `outils/construire_fennec.py`) est un modèle refait à
  partir de vidéos. Le dessin d'origine appartient à Psyonix. Ces deux fichiers ne sont pas placés sous licence MIT
  et aucun droit n'est accordé dessus.
- **Le terrain, le ballon et la disposition des menus** imitent ceux du jeu. Le code qui les dessine est original,
  mais la licence ne donne aucun droit sur ce qui appartiendrait à Psyonix dans leur apparence.

Le dépôt ne contient aucun fichier extrait de Rocket League : ni modèle, ni texture, ni son, ni maillage de collision.
Le chargement de maillages fournis par l'utilisateur est facultatif ([docs/technique.md](docs/technique.md#collisions-externes)).

## Origine des ressources

| Ressource | Fabriquée par |
|---|---|
| Voiture `arene/fennec.glb` | `outils/construire_fennec.py` |
| Pelouse, herbe, métal, arbres, panneaux, ciel (`arene/parc/`) | `outils/construire_parc.py`, sans image extérieure |
| Stickers, ballon, effets | shaders de `arene/` |
| Sons de la voiture et du ballon (`arene/sons/`) | `outils/construire_sons_arene.py`, synthèse sans échantillon |
| Sons des menus et du match (`audio/`) | `outils/construire_sons_interface.mjs`, synthèse sans échantillon |
| Images des modes (`arene/accueil/`) et captures (`docs/images/`) | captures du projet |

## Références techniques

- Dimensions du terrain, positions de départ et dalles : wiki RLBot, [v4](https://wiki.rlbot.org/v4/botmaking/useful-game-values/)
  et [v5](https://wiki.rlbot.org/v5/botmaking/useful-game-values/).
- Saut : wiki RLBot, [physique du saut](https://wiki.rlbot.org/v4/botmaking/jumping-physics/).
- Constantes de la voiture : [RocketSim, RLConst.h](https://github.com/ZealanL/RocketSim/blob/main/src/RLConst.h).
- Trajectoires de contrôle : [RocketGPU-fullstate-suite](https://github.com/thecosmicskye/RocketGPU-fullstate-suite), non incluse.
