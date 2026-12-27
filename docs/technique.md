# Fonctionnement

## Organisation

- `arene/arene.gd` relie les entrées, la caméra, la simulation et les menus.
- `simulation.gd` fait avancer la physique par pas fixes de 1/120 s. Le rendu interpole entre les deux derniers pas.
- `terrain.gd` construit les collisions et le maillage du terrain, `parc.gd` le stade, `recharges.gd` les recharges de turbo, `decor.gd` la voiture et le ballon.
- `partie.gd` contient les règles d'un match, `vehicule.gd` une voiture de bot, `affichage_partie.gd` l’habillage du match.
- `statistiques.gd` compte les points, `tableau_scores.gd` les montre, `rejeu.gd` rejoue les buts et `chiffres.gd` trace les chiffres du score.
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

## Habillage du match

Refait le 27 décembre d’après des vidéos de jeu et cinq images publiques en 1920 × 1080
([Interface In Game](https://interfaceingame.com/games/rocket-league/)). Tout est dessiné par le code, aucune image ni police de
Rocket League n’est reprise. Positions relevées en 1920 × 1080 :

| Élément | Relevé |
|---|---|
| Score | panneaux de 783 à 865 et de 1055 à 1138, hauteur 86, chrono centré de 28 px de haut |
| « GO! » et annonces | jaune, trait de 3 à 4 px, de y = 343 à 406, centré |
| Points gagnés | texte de y = 210 à 238, valeur en dessous, grande icône estompée derrière |
| Fil des actions | gélules de 30 px à droite, icône à x = 1880 |
| Étiquettes | 25 px de haut, gélule bleue, orange aux bouts en pointe et liseré blanc |
| Jauge | centre (1752, 905), 225° depuis le bas, orange jusqu’à 40, or jusqu’à 80, blanc ensuite |

- `chiffres.gd` trace les chiffres au trait du score, du chrono, du décompte et de la jauge.
- **3, 2, 1** : aucune vidéo ne montre ce moment. Le style et la place viennent de l’image du « GO! » ; le chiffre qui arrive en
  grand et s’éteint avant le suivant est fait de mémoire. Les deux sons (`decompte`, `engagement`) sont synthétisés.
- Annonces : « X A MARQUÉ ! », une minute et trente secondes restantes, puis les dix dernières secondes.
- **Souris** (`arene.gd › mode_souris`) : cachée et retenue dans la fenêtre en jeu. Dans les menus, cachée à la manette, visible
  dès qu’on la bouge ou qu’on touche au clavier. Rendue hors de la fenêtre et en quittant l’arène.
- Coût mesuré en 3 contre 3 : moins d’une milliseconde par image.

## Points et tableau des scores

**Tab** ou **Back** maintenu (réassignable) montre les deux équipes, le meilleur score en tête : score, buts, passes, arrêts, tirs.
Le tableau revient avec le MVP (meilleur score du camp gagnant) à la fin du match.

| Action | Points | Action | Points |
|---|---|---|---|
| But | 100 | Tir cadré | 10 |
| Passe décisive | 50 | Centre | 10 |
| Arrêt | 50 | Dégagement | 20 |
| Arrêt exceptionnel | 75 | Touche (une par seconde au plus) | 2 |
| But en prolongation | +25 | 3 buts, 3 passes ou 3 arrêts | +25 |
| But aérien, de loin, en arrière, bicyclette, tortue | +20 | 7e démolition | +20 |
| Tape au sol, en vol | 5, 20 | Démolition | 0 |

- Barème : [WhatNerd](https://whatnerd.com/why-rocket-league-score-low-points-system-explained) et
  [un relevé de la communauté Steam](https://steamcommunity.com/app/252950/discussions/0/1627412171722898765). Contrôle sur les totaux
  de 251 replays (811 joueurs) : une fois retirés buts, passes, arrêts et tirs, il reste toujours au moins 2 points, et au
  moins 111 à partir de trois buts. Seul le but « billard » du barème n’est pas repris.
- **Ce qui est approché** : Rocket League ne publie pas ses seuils. Un tir est un ballon qui entrerait en moins de 3 s sans personne
  pour y toucher (`statistiques.gd › prevoir`). L’arrêt est exceptionnel à moins de 0,35 s de la ligne. La passe compte jusqu’à 3 s
  avant l’action du buteur. Les zones du centre et du dégagement sont les nôtres.
- La prévision tombe à environ 0,02 s de l’entrée réelle (médiane de sept séries sur huit, 0,1 s dans la dernière qui n’a que six buts).
  Sur 112 minutes de bots, deux tirs annoncés n’ont été ni touchés ni marqués.
- Les points impairs de ces replays laissent estimer 13 à 20 % d’arrêts exceptionnels. Les bots en font 16 %.

| Par joueur et par minute, 2 contre 2 | Buts | Tirs | Arrêts | Passes | Autres points |
|---|---|---|---|---|---|
| Joueurs des replays (512) | 0,31 | 0,74 | 0,32 | 0,16 | 38 |
| Bots Diamant (30 min) | 0,25 | 0,49 | 0,24 | 0,12 | 26 |
| Bots Légende + (30 min) | 0,22 | 0,86 | 0,58 | 0,10 | 33 |

## Replay de but

Après les trois secondes de célébration, le but repasse depuis sept secondes avant, en vue ballon derrière la voiture du buteur, et
s’arrête 1,2 s après. Durées, bandes sombres, « REPLAY », bandeau « BUT DE », heure et vitesse viennent des vidéos ; la ligne
de la passe est un ajout. **X**, **Espace** ou le clic droit passe le replay (réassignable). Paramètres › Interface › **Replays des
buts** le désactive. Le chrono ne bouge pas, et le but en or se revoit avant l’écran de fin.

`rejeu.gd` garde les derniers pas rendus par le moteur (`simulation.gd › brut`) et les déroule dans une copie sans moteur
(`Sim.new(true)`, `rejouer`). La scène échange `sim` pendant ce temps : caméra, effets et sons repassent par le même code qu’en jeu.
`_sujet()` est la voiture suivie par la caméra. Au niveau des règles, `partie.montrer_buts` ouvre la phase `replay` et la scène
appelle `reprendre()` à la fin.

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

### Rendu du terrain

Recalé le 26 décembre sur des captures du jeu : lucarnes de cage de 1,02 m, congé bas de 0,44 m, rampe de fond pleine jusqu’à 1,45 m des
poteaux, tonte centrée, mailles du filet plus lisibles, peupliers aérés et brume sur les tours et les montagnes. Les images restent
dessinées par `outils/construire_parc.py`, sans image extérieure. Une explosion de but ou une démolition combine une onde de choc
(`onde.gdshader`), un anneau, des volutes et des éclats. Au-dessus de 13,5 m/s, le ballon laisse un double ruban aux couleurs du camp qui
l’a frappé.

## Turbo

Chaque engagement démarre à 33,3 de turbo et réactive toutes les dalles.

| Bonus | Nombre | Gain | Retour |
|---|---:|---|---:|
| Petite dalle | 28 | +12, plafonné à 100 | 4 s |
| Sphère sur grande dalle | 6 | Plein à 100 | 10 s |

Une dalle prise reste éteinte jusqu’à son retour. Son apparence et ses éclats sont décrits dans [Recharges](#recharges).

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
| Frappe | claquement de 15 ms, plongeon de 250 à 50 Hz, 80 ms en tout, presque sans effet de la force ([impacts](#impacts)) |
| Saut, double saut, flip | souffle haché coupé net à 0,16 s ; coup sourd ; souffle de 0,5 s qui s’assourdit |
| Réception | deux appuis à 60 ms d’écart, puis la caisse à 46 Hz |
| Flip reset | deux éclats de 1 à 7 kHz à 135 ms d’écart |
| Supersonique | grondement de 50 à 100 Hz pendant 0,4 s au passage, puis vent au-dessus de 1 kHz |

Le rebond du ballon et le ramassage des recharges, absents de la vidéo, sont inventés.

### Impacts

But : les mêmes impacts que Rocket League, pas des impacts plus forts. Image mesurée sur les contacts du match
du 18 décembre, dont le replay donne la force exacte (0,8 à 27 m/s donnés au ballon). Son mesuré sur douze contacts de
l’entraînement du 19 décembre (force estimée à l’image, à 2 m/s près), la vidéo du match étant muette.

**Un contact fait presque la même chose quelle que soit sa force.** C’est la vitesse du ballon qui montre la puissance.

| | Rocket League | Avant | Maintenant |
|---|---|---|---|
| Volume, de la touche au tir | 0,13 dB par m/s, 2 dB d’écart au hasard | 9 dB de montée, « boum » deux fois trop long | la loi mesurée |
| Écart du timbre, par bande et tranche (touche / frappe / tir) | | 3,5 / 3,3 / 5,0 dB | 1,3 / 1,8 / 2,5 dB |
| Lueur : force à 0, 33, 67, 100 ms | 81, 95, 33, 14 | étoile qui grossit avec la force | 97, 81, 26, 19 |
| Lueur : diamètre à mi-hauteur | 34, 25, 24, 21 cm | 16 à 78 cm | 33, 25, 24, 22 cm |
| Touches marquées en dribble | 2,6 à 4,6 par seconde, jamais à moins de 0,16 s | muettes sous 0,65 m/s | 4 par seconde, 0,15 s au moins |

- **Braise** (`sillage.gd`, `frapper`). Boule floue de l’orange au rouge, éteinte en 0,13 s. Elle avance avec la voiture (4 cm d’écart
  médian, contre 33 cm si elle restait sur place). Seize étincelles de 5 cm, une moitié avec la voiture, l’autre sur place.
  Le ballon ne s’illumine plus.
- **Toc** (`outils/construire_sons_arene.py`, `FRAPPES`, et `bruitage.gd`, `frapper`). Trois variantes par genre. Le moteur baisse de 5 dB
  derrière une frappe de plus de 5 m/s environ, pas derrière une touche.
- **Touches marquées** (`simulation.gd`, `_marquer`). Seuil de 0,3 m/s et délai de 18 pas par voiture. Au-dessus de 3 m/s, une frappe
  marque toujours. Cette exception est un choix, la vidéo ne la montre pas.

**Limites.** Deux contacts seulement au-dessus de 20 m/s avec un son net, tous deux en flip : le souffle du flip s’y mélange. Nombre et
vitesse des étincelles sont réglés sur les images agrandies, pas mesurés un par un. Les vibrations de la manette ne se voient pas
sur une vidéo, elles n’ont pas changé. Le rebond du ballon sur le décor garde son son inventé.

## Turbo, vent et sauts

Relevés sur un match et un entraînement filmés le 18 décembre, recoupés avec la vidéo du 19. Nos images sont rendues aux mêmes instants, avec la même caméra.

| | Rocket League | Avant | Maintenant |
|---|---|---|---|
| Départ du turbo | les deux feux extérieurs, à 20 cm de l’axe | tubes intérieurs, à 12,7 cm | 20 cm |
| Lueur du turbo sur la pelouse | aucune | tache verte | aucune |
| Clarté des filets de vent d’un flip | 9 à 23 niveaux, en moyenne 15, constante | 60 à 71 près de la voiture | 10 à 16, constante |
| Dôme du saut, couleur médiane | (153, 100, 61) | sphère orange vif | (151, 94, 55) |
| Boule du flip, couleur médiane | (188, 86, 55) | flamme | (189, 91, 46) |

- **Turbo**. Un dard de 16 à 36 cm sort de chaque feu. Les bouffées n’apparaissent qu’après 0,1 s, puis restent en place une
  seconde. Leur forme vient de `volutes.png`, fabriquée par `outils/construire_volutes.py` (huit volutes, aucune image copiée).
- **Accélérateur seul**. Feux et bouts d’échappement allumés, petites bouffées accrochées jusqu’à 40 cm derrière la voiture, aucune traînée.
- **Flammèches** roses et blanches dans les tubes intérieurs, sur 30 % des images de la vidéo, avec ou sans turbo.
  Leur déclencheur n’a pas été trouvé : elles sont tirées au hasard à la même fréquence.
- **Saut du sol**. Dôme saumon de 1,3 m sous la caisse pendant une image de 33 ms, puis l’air se plie jusqu’à 0,15 s. Pas de fumée.
- **Flip et double saut**. Boule orange de 50 cm pendant deux images au plus, puis nuage brun laissé sur place 0,3 à 0,5 s.
- **Supersonique**. Traits de roue et d’air au sol seulement : aucun sur les neuf passages en vol regardés dans le match.

**Limites.** Le bord des bouffées reste plus net que sur la vidéo (compression et flou de mouvement en expliquent une part).
Les cadences des bouffées accrochées et des flammèches sont réglées pour retrouver leur fréquence à l’image, pas mesurées une par une.
Coût du sillage au turbo, en flip et en supersonique à la fois : 0,76 ms par voiture et par image contre 0,68 (banc sans affichage).

## Recharges

`recharges.gd` pose les 34 recharges et leurs éclats, mesurés sur 11 prises filmées dans Rocket League et rendus aux mêmes instants
avec la même caméra.

| | Rocket League | Avant | Maintenant |
|---|---|---|---|
| Rayon de la boule | 19,8 cm | 36 cm | 19,8 cm |
| Boule au-dessus du sol | 80 cm, immobile | 73 cm, flottait de ± 4,5 cm | 80 cm, immobile |
| Socle éteint | sombre jusqu’au retour | cercle de progression | sombre jusqu’au retour |
| Prise d’une grande, surface orange à 13 / 47 / 80 ms | 3,8 / 1,4 / 0,35 m² | aucun éclat | 4,6 / 1,6 / 0,78 m² |
| Prise d’une petite, à 13 / 47 / 80 / 113 ms | 1,57 / 0,99 / 0,61 / 0,21 m² | aucun éclat | 1,38 / 1,19 / 0,64 / 0,04 m² |
| Chiffre de la jauge, image par image de 33 ms | 30, 51, 68, 77, 83, 87 | saut immédiat | 30, 53, 68, 78, 85, 90 |

Les surfaces du jeu pour la grande comptent environ 0,5 m² de panneaux publicitaires orange, absents de la vidéo.

- **Socles**. Trois branches, dessinées d’après des vues redressées de la pelouse. Petite : anneau de 32 cm de rayon, branches à 51 cm.
  Grande : branches à 92 cm, dont une vise le mur ou le coin. L’anneau du cœur bat toutes les 0,52 s.
- **Prise d’une grande**. Lueur orangée très forte pendant une image, six billes dorées qui retombent en s’affinant, fini en 0,18 s.
- **Prise d’une petite**. Colonne jaune de 1,2 m, lueur de 0,1 s et 18 gouttes dorées jusqu’à 3 m, fini en 0,3 s.
- **Retour**. La petite se rallume en 0,13 s. Pour la grande, des billes montent du socle et forment la boule en 0,2 s.
- **Jauge**. L’arc blanchit puis jaunit et le chiffre grimpe en 0,3 s, seulement quand c’est la voiture du joueur qui ramasse.

Tout l’état se déduit de `sim.delais` : une remise en place rallume les 34 recharges sans éclat, et les prises des bots se voient aussi.
`recharges.gdshader` dessine les éclats, `dalles.gdshader` les cœurs et `halo.gdshader` les flammes basses.

**Limites.** L’instant exact d’une prise est connu à 30 ms près. Le retour d’une grande n’a été vu qu’une fois. Les volutes de la
colonne sont plus régulières que dans la vidéo, et les vagues des socles allumés ne sont pas calées dans le temps.
Les sons `dalle` et `sphere` restent inventés : seize prises de vidéos avec du son ont été comparées, le bruit de prise ne ressort
pas du moteur et des contacts. Coût : 0,02 ms de carte graphique par image pour les 34 recharges.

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
