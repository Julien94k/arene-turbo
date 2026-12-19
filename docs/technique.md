# Fonctionnement

## Organisation

- `arene/arene.gd` relie les entrées, la caméra, la simulation et les menus.
- `simulation.gd` fait avancer la physique par pas fixes de 1/120 s. Le rendu interpole entre les deux derniers pas.
- `terrain.gd` construit les collisions et le maillage du terrain, `parc.gd` le stade, `decor.gd` la voiture et le ballon.
- `partie.gd` contient les règles d'un match, `vehicule.gd` une voiture de bot, `affichage_partie.gd` le score et les noms.
- `accueil.gd`, `menu_arene.gd` et `traits.gd` dessinent les menus au format 1920 × 1080, réduit à la base de 576 × 324.
- `reglages_arene.gd` sauvegarde les réglages, les touches et le garage dans `user://arene_reglages.json`.
- `garage.gd` liste les stickers et les turbos. Pour ajouter un sticker : un motif dans `stickers.gdshaderinc` et sa ligne
  au même rang dans `STICKERS`.

## Export Windows x64

Depuis la racine du dépôt, sous Windows avec PowerShell, `curl.exe`, `tar.exe` et Godot standard 4.7.2 :

```powershell
.\outils\exporter_windows.ps1 -Godot .\godot\Godot_v4.7.2-stable_win64_console.exe
```

Le script télécharge les modèles d’export officiels (environ 1,3 Go au premier lancement), NSIS et les notices
de Godot. Il vérifie leurs empreintes SHA-256, importe le projet, lance les deux suites de tests avec un profil
isolé, puis fabrique dans `build/` l’installateur, le ZIP portable et `SHA256SUMS.txt`. La version vient de
`config/version` dans `project.godot`. Les fichiers publiés sont des exécutables Windows x64 non signés.

Le profil `Windows x64` de `export_presets.cfg` intègre le paquet de données et les deux réseaux `arene/bots/*.bin`
dans le jeu. Godot détecte `turbo/bin/turbo.gdextension` à l’import et copie `turbo.dll` à côté de l’exécutable.
Conserver ce dossier visible pour Godot. Les licences accompagnent les deux distributions.

Le script vérifie aussi le jeu exporté avec `Arene-Turbo.exe --headless -- --test-export` avant l’empaquetage.
Ce parcours ouvre le jeu libre, lance un match à six voitures, puis revient à l’accueil. Sans `--headless`,
il enregistre une capture dans `user://match-export.png`. Les tests des sources tournent aussi sur GitHub Actions
à chaque envoi sur `main` et à chaque proposition de modification.

Avant publication, tester le démarrage hors du projet. L’option
`/S /PORTABLE /D=C:\chemin\vide` de l’installateur extrait les fichiers sans créer de raccourci ni de clé de registre.

## Terrain et engagements

La piste mesure **81,92 × 102,40 m** entre les parois. Le plafond est à **20,48 m**. Les cages font
**17,8551 × 6,42775 m** et **8,80 m** de profondeur. Ces valeurs viennent du
[wiki RLBot](https://wiki.rlbot.org/v4/botmaking/useful-game-values/) et ont été retrouvées dans deux replays avec
`outils/trajet_camera.py --terrain`.

Les rampes suivent des courbes de Bézier cubiques : rayon de 2,56 m sur les côtés, 1,60 m au fond et 5,12 m pour la voûte.
Les courbes et la voûte sont une reconstruction analytique.

`Sim.ENGAGEMENTS` contient cinq départs tirés au hasard :

| Départ bleu | X Godot | Z Godot | Cap du moteur physique |
|---|---:|---:|---:|
| Axial | 0 | 46,08 | 90° |
| Arrière gauche | −2,56 | 38,40 | 90° |
| Arrière droit | +2,56 | 38,40 | 90° |
| Diagonale droite | +20,48 | 25,60 | 45° |
| Diagonale gauche | −20,48 | 25,60 | 135° |

## Turbo

Chaque engagement démarre à 33,3 de turbo et réactive toutes les dalles.

| Bonus | Nombre | Gain | Retour |
|---|---:|---|---:|
| Petite dalle | 28 | +12, plafonné à 100 | 4 s |
| Sphère sur grande dalle | 6 | Plein à 100 | 10 s |

## Bots

| Choix du menu | Réglage | Réseau |
|---|---|---|
| Adaptatif | part de Platine, monte quand le joueur mène, baisse quand il est mené | Kilobyte |
| Bronze à Grand champion | 2, 5, 8, 11, 14, 17, 20 | Kilobyte bridé |
| Légende | 22 | Kilobyte entier |
| Légende + | 23 | Megabyte |

Les réseaux, le bridage et les paliers viennent de [ByteBotpack](https://github.com/SubparN0va/ByteBotpack). Son auteur
donne les rangs pour des estimations. Une heure simulée entre deux choix voisins, en 1 contre 1, confirme leur ordre :

| Affiche | Buts |
|---|---|
| Bronze – Argent | 20 – 33 |
| Argent – Or | 17 – 49 |
| Or – Platine | 23 – 43 |
| Platine – Diamant | 26 – 50 |
| Diamant – Champion | 16 – 72 |
| Champion – Grand champion | 17 – 113 |
| Grand champion – Légende | 37 – 83 |
| Légende – Légende + | 22 – 75 |

- `turbo/bots.hpp` refait en C++ ce que voit un bot (233 nombres), le calcul du réseau et le choix parmi 90 actions,
  15 fois par seconde. Le calcul se fait sur un autre fil et l'action sert 7 pas plus tard, comme à l'entraînement.
- `turbo/convertir_bots.py` contient une version NumPy du réseau (`calculer`). L'écart avec le C++ est inférieur à 0,0001.
- La place 0 est le joueur. `regler_bot(0, niveau)` la confie aussi à un bot, pour un match de démonstration.

## Collisions externes

Le jeu utilise les formes de `terrain.gd`. Pour employer à la place des maillages Soccar que vous possédez
([marche à suivre de RocketGPU](https://github.com/thecosmicskye/RocketGPU#collision-meshes)), indiquez le dossier
**parent** de `soccar` avant de lancer le jeu :

```powershell
$env:ROCKETGPU_COLLISION_MESH_DIR = "C:\chemin\collision_meshes"
.\jouer.bat
```

Si les fichiers manquent ou sont refusés, un avertissement signale le retour aux collisions intégrées. Aucun maillage
externe n'est livré.

## Ombres

Le stade et le soleil ne bougent pas. `ombres.gd` calcule leurs ombres une seule fois au chargement : une vue depuis le
soleil donne la profondeur du décor (`cuisson.gdshader`), puis une vue de dessus l'ombre de la pelouse
(`masque_sol.gdshader`). L'ombre du ballon est une formule exacte. Seules la voiture et les sphères ont une ombre en direct.

Un nouvel objet fixe doit rejoindre le maillage `parois` pour porter une ombre, et un nouveau matériau éclairé la liste
`ombres.materiaux`.

## Sons

`outils/construire_sons_arene.py` fabrique tous les sons de `arene/sons/` par synthèse. Les niveaux, les hauteurs et les
durées ont été mesurés sur un entraînement libre filmé. **Aucun extrait n'est copié, et il ne faut pas en ajouter.**
`bruitage.gd` les rejoue au même équilibre.

| Son | Ce que montre la vidéo |
|---|---|
| Moteur | 17 Hz au ralenti, bond à 37 Hz en une demi-seconde, puis quatre vitesses entre 40 et 50 Hz. Creux de 4 dB et 0,18 s à chaque passage |
| Turbo | claquement de 1 à 4 kHz, grave qui plonge de 270 à 50 Hz en 70 ms, puis souffle plus faible que le moteur |
| Frappe | claquement de 15 ms, plongeon de 310 à 49 Hz, puis « boum » de 70 à 150 ms selon la force |
| Saut, double saut, flip | souffle haché coupé net à 0,16 s ; coup sourd ; souffle de 0,5 s qui s’assourdit |
| Réception | deux appuis à 60 ms d’écart, puis la caisse à 46 Hz |
| Flip reset | deux éclats de 1 à 7 kHz à 135 ms d’écart |
| Supersonique | grondement de 50 à 100 Hz pendant 0,4 s au passage, puis vent au-dessus de 1 kHz |

Le rebond du ballon et le ramassage des recharges, absents de la vidéo, sont inventés.

## Précision de la physique

Mesures faites avec les collisions intégrées, avant la séparation de ce dépôt.
Le test rejoue des séquences d’une seconde à 120 Hz tirées des enregistrements publics de la
[suite RocketGPU v3](https://github.com/thecosmicskye/RocketGPU-fullstate-suite). Aucun recalage
en cours de séquence. La mesure compte chaque état physique qui satisfait simultanément les
tolérances de position (2 cm), de vitesse (3 cm/s) et de vitesse angulaire (0,05 rad/s). Les deux
axes avant et haut de la voiture doivent aussi rester dans une distance de 0,05 des vecteurs
enregistrés. Pour la balle, la texture et son orientation absolue ne sont pas évaluées.

| Cas | États dans les tolérances | Part |
|---|---:|---:|
| Voiture, 176 départs | 21 120 / 21 120 | 100 % |
| Dont rotation active de flip | 5 007 / 5 007 | 100 % |
| Ballon en vol dans le terrain | 46 920 / 46 920 | 100 % |
| Ballon au voisinage du sol hors bord | 15 480 / 15 480 | 100 % |
| Ballon aux bords, plafond et cages compris | 33 815 / 35 880 | 94,24 % |

Ces chiffres mesurent uniquement les séquences sélectionnées. Les départs rejouent les commandes
des enregistrements après le décompte avec le châssis compact. Les intervalles du ballon sont
disjoints, sans joueur à moins de 2,1 m, avec une balle en mouvement initialement à plus de 1 m
du sol. Un passage proche du bord suffit à classer la séquence entière dans « bord ». Les
courbes et la voûte de cette piste restent une reconstruction analytique du terrain de référence
sans les 16 maillages de collision propriétaires du jeu. Les écarts restants (38 séquences sur 299)
se concentrent au bas du fond (560 états), au bas des rampes latérales (405), dans le bas des
courbes (351) et sur les poteaux des cages (381) : sur les rampes concaves où le profil correspond
déjà à moins d’un millimètre, la moyenne des normales sur plusieurs triangles dans le solveur Bullet
dépend encore du découpage exact et du recouvrement des maillages d’origine.
Les duels, les frappes en match et le ressenti de la caméra ne sont pas couverts par ce taux.
Le test renvoie 1 tant que chaque catégorie n’a pas atteint 99 %.

Pour répéter le test, récupérer les enregistrements `d01` à `d06` et `d16` en 1v1 dans `fullstate-suite-v3.tar`, puis :

```powershell
$fichiers = Get-ChildItem "$env:TEMP/data" -Filter '*.npz' | Where-Object { $_.Name -match '^d(0[1-6]|16)_1v1_[^.]+\.npz$' }
python outils/mesures.py "$env:TEMP/mesures.json" $fichiers.FullName
godot --headless --path . --script res://tests/mesures_arene.gd -- "$env:TEMP/mesures.json"
```
