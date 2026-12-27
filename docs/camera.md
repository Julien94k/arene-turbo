# La caméra

Depuis le 26 décembre, les lois de la caméra viennent d’un relevé exact de 16 941 images (281,8 s) en jeu libre, enregistré dans
Rocket League avec un plugin BakkesMod personnel (non inclus), qui donne la position, la direction et le champ de la caméra à chaque
image. Elles sont dans `arene.gd` (`_afficher`).

- **Champ de vision (FOV)** : élargissement linéaire progressif de `+5°` entre 0 et 23 m/s (à `25°/s`), puis `+10°` en supersonique (`110° → 120°`, à `40°/s` en montée, `25°/s` au retour). Écart médian mesuré : **0,000°**.
- **Rigidité (Stiffness)** : `0,05 × (1 − rigidité) × v` atteint à `4,0/s` (au lieu de `0,0447/0,65` à `3,7/s`) — en 3D sur le foyer en caméra voiture (produit naturellement le recul, le décalage latéral en virage/drift et le jeu vertical au saut) et 1D dans l’axe du regard en caméra ballon (écart médian `0,11 uu` = **1,1 mm**).
- **Caméra ballon** : suivi à `8,5/s` (au lieu de `9/s`, écart médian `0,013°`), montée du pivot `0,5222 m/rad` (`0,5 mm` d’écart), butée au sol à `15 cm`.
- **Caméra voiture** : au sol plat, suivi du nez (y compris en marche arrière) avec rampe à la réception (`InterpToGroundRate = 2/s`, `InterpToAirRate = 4/s`) et léger relèvement de pente lié à la vitesse et à la rigidité ; sur mur et plafond, suivi 3D du nez borné à `±65°` avec normale partielle (`0,45` vers le mur à `2,5/s`) ; en l’air, laisse 3D arrière (`8,0 m` horizontal, `7,5 m` vertical) évitant les demi-tours sur saut ou marche arrière ; stick droit `±120°` horizontal, `-45°..+30°` vertical avec retour `2 × pivot` ; vue arrière instantanée.
- **Bascules voiture ↔ ballon** : courbe `VTBlend_EaseOut` (`exp = 2,0`) sur `(2,0 − transition) × 0,5 s` (0,50 s à 1,0 ; 0,40 s à 1,2 ; 0,35 s à 1,3 ; instantanée à 2,0).

Comparaison continue sur les 16 537 images hors stick droit (médiane et p90, avant → après) :

| Régime | Images | Position (cm) | Angle (°) | FOV (°) |
|---|---:|---:|---:|---:|
| Ensemble | 16 537 | 17,0 (63,6) → **4,1 (37,1)** | 0,72 (9,85) → **0,33 (6,55)** | 3,19 → **0,000** |
| Ballon au sol | 2 402 | 12,5 (22,5) → **0,5 (2,9)** | 0,10 (0,94) → **0,07 (0,53)** | 3,42 → **0,000** |
| Ballon en vol | 4 151 | 11,8 (17,5) → **1,7 (6,6)** | 0,36 (1,37) → **0,31 (1,29)** | 3,12 → **0,000** |
| Voiture sol (rigidité 0,00 / 0,35 / 1,00) | 4 957 | 32,8 / 21,1 / 1,2 → **2,2 / 7,4 / 1,0** | 0,45 / 1,22 / 0,26 → **0,19 / 0,15 / 0,19** | 3,1 → **0,000** |
| Voiture murs & plafond | 652 | 74,5 (221,3) → **32,1 (89,7)** | 7,25 (53,89) → **6,03 (19,05)** | 4,15 → **0,000** |
| Voiture en vol | 3 108 | 33,8 (82,9) → **16,7 (59,3)** | 4,53 (15,52) → **3,60 (10,75)** | 3,20 → **0,000** |
| Bascules | 934 | 23,3 (69,8) → **11,5 (50,0)** | 3,32 (12,29) → **1,17 (9,63)** | 3,29 → **0,020** |

## Premières mesures sur vidéo

Cette partie et les suivantes décrivent les réglages d’avant le 26 décembre, tirés de vidéos. Elles expliquent la démarche. Quand une
valeur diffère, c’est celle du dessus qui sert dans le jeu.

La caméra d’une vidéo de Rocket League a été reconstituée sur 1 218 images (une toutes les 0,1 s) à partir du décor,
du ballon et de la voiture, puis comparée à la nôtre rejouée sur les mêmes replays. Réglages de la vidéo : préréglage **Auteur**.

- **Structure**. Le pivot est à la hauteur réglée au-dessus de la voiture (le long de la normale sur
  un mur). L’œil est au bout d’un bras de la distance réglée, plus un recul.
- **Recul**. `0,0447 × v` m, où v est la vitesse dans l’axe de la vue, atteint à 3,7/s. Il est le même
  dans les deux caméras et sur les murs. Quand la voiture vient vers la caméra, le bras raccourcit à
  60 % de cette valeur. Le tout suit `(1 − rigidité) / 0,65`.
- **Supersonique**. Au passage à 2 200 uu/s, le champ s’élargit et toute l’image rapetisse de 10,5 % en
  0,2 s environ (constante de 0,07 s). Pour un réglage de 110°, il passe à 115,9°. Il revient aussi
  vite à la sortie du supersonique.
- **Turbo et frappe**. Hors supersonique, rien de particulier : ni recul supplémentaire au turbo, ni coup de
  caméra à la frappe. Un essai de recul ajouté a augmenté l’écart avec la vidéo et a été retiré.
- **Caméra ballon**. La vue se tourne vers le ballon avec un retard unique de 9/s, en cap comme en pente (63 % du
  chemin en un neuvième de seconde). Elle garde l’angle réglé tant que le ballon est à moins de 20° de l’horizon,
  puis le suit selon `VUE_BALLON`. Le bras a exactement la pente de la vue. C’est le pivot qui monte, sans
  retard, de 53 cm par radian d’écart entre le ballon et l’horizon (`MONTEE_PIVOT`), au-dessus comme en dessous.
  Le recul suit la vitesse **dans l’axe du regard** : monter vers un ballon haut allonge le bras, retomber le
  raccourcit. L’œil reste dans l’axe du ballon à 1 ou 2 cm près. Aucun plafond de vitesse n’apparaît jusqu’à
  66° de retard. Celui de 12 rad/s ne sert qu’au passage du ballon à la verticale, jamais filmé.
- **Toit et murs**. L’œil traverse le filet. Le bloquer sous le toit envoyait la voiture en haut de l’image.
- **Caméra voiture**. Au sol, la vue suit le nez mêlé à la trajectoire, de plus en plus vite après une
  réception. En virage, le bras traîne un peu derrière la vue et la voiture glisse vers l’extérieur.
  Sur un mur, la vue suit la trajectoire à 4,48/s avec 8,5° de roulis. En vol, le bras suit la vitesse à
  `3,6 × (v/14)^1,25` par seconde et la vue suit le bras à 6/s : la voiture monte dans l’image au
  décollage et y plonge à la réception.
- **Bascule**. Approche exponentielle à `5,8 × transition`. En quittant le ballon, la vue repart de la
  trajectoire, depuis l’endroit où elle en était si on rebascule vite. En caméra voiture, la vue ballon
  reste pointée sans retard, et son retard de 9/s ne revient qu’en fin de bascule.
- **Ballon au zénith**. L’œil est au ras du sol et la voiture sort du cadre par le bas au-delà
  d’environ 55°, comme dans la vidéo.

## Direction de la vue

| Écart avec la vidéo, médiane (9 images sur 10 sous) | Images | Écart |
|---|---:|---:|
| Direction de la vue, ensemble | 1 218 | 1,5° (5,5°) |
| Caméra ballon, voiture au sol | 248 | 1,0° (3,2°) |
| Caméra ballon, voiture en vol | 296 | 1,1° (3,6°) |
| Caméra voiture au sol | 306 | 1,1° (3,4°) |
| Caméra voiture sur les murs | 127 | 2,4° (6,0°) |
| Caméra voiture en vol | 241 | 3,7° (13,1°) |

Ce tableau date du premier réglage. Après le recalage décrit plus bas, la direction reste presque la même, sauf en
vue voiture en vol, un peu moins bonne (médiane de 2,5° à 2,8° sur les images de contrôle).

**Limites.** Ces images ont aussi servi au réglage. La reconstitution a sa propre erreur, surtout en
vol et de nuit après un but. La position de l’œil sur les murs n’a été contrôlée qu’à l’œil. Les
lois sont calées sur un seul jeu de réglages : l’effet des autres valeurs de rigidité et de transition
est extrapolé. Le stick droit n’est jamais utilisé dans les vidéos.

## Mesure à 30 images par seconde

La voiture a ensuite été repérée dans chaque image des deux vidéos (6 249 mesures), puis comparée
à la caméra du jeu rejouée sur les mêmes trajectoires. Seules les images où la voiture est bien repérée
comptent. Écarts sur une image de 1920 × 1080, médiane (9 images sur 10 sous). « Avant » est la
version 0.1.0.

| Passage | Images | Hauteur avant | Hauteur maintenant | Taille avant | Taille maintenant |
|---|---:|---:|---:|---:|---:|
| Supersonique | 46 | 12,4 px (57,6) | 4,4 px (13,7) | 8,0 % | 1,8 % |
| Ballon, au sol | 816 | 1,9 px (13,7) | 1,2 px (8,5) | 1,1 % | 1,0 % |
| Ballon, turbo au sol | 82 | 6,6 px (48,8) | 2,8 px (11,1) | 1,9 % | 1,4 % |
| Ballon, moins de 0,3 s après une frappe | 107 | 17,1 px (49,9) | 5,3 px (15,6) | 2,8 % | 1,9 % |
| Ballon, en vol | 618 | 18,2 px (47,2) | 4,4 px (16,6) | 3,0 % | 2,2 % |
| Voiture, au sol (match) | 104 | 12,7 px (19,1) | 0,9 px (4,0) | 3,0 % | 1,3 % |
| Voiture, au sol (entraînement) | 476 | 12,7 px (18,8) | 1,8 px (16,1) | 4,6 % | 1,3 % |
| Voiture, en vol ou au mur (match) | 57 | 10,3 px (21,2) | 9,6 px (31,7) | 4,3 % | 4,0 % |
| Voiture, en vol ou au mur (entraînement) | 147 | 29,8 px (48,2) | 10,1 px (33,0) | 3,5 % | 2,0 % |

**Limites.** Ce n’est pas identique au pixel près. La vue voiture en vol et sur les murs reste la moins
fidèle (murs repris depuis, voir [Appuis et murs](#appuis-et-murs)) : sur le match, l’écart latéral médian passe de 2,5 à 5,3 px et les pires images en hauteur sont moins bonnes qu’avant.
Les flips et les murs se mesurent mal. Ces images ont servi au réglage et l’élargissement supersonique n’a été
relevé que sur le match, plus une ligne droite dans une troisième vidéo.

Les vidéos et les replays ne sont pas dans le dépôt. Pour rejouer la caméra sur un replay solo converti en JSON par
[rrrocket](https://github.com/nickbabcock/rrrocket) (`rrrocket -n`) :

```powershell
python outils/trajet_camera.py replay.json trajet.json --terrain
godot --headless --path . --script res://tests/rejouer_camera.gd -- trajet.json camera.csv 0 150 60
```

## Vol avec le ballon

Le 24 décembre, la vue ballon en vol a été recalée. La position de la caméra a été
résolue sur 1 388 images en vue ballon (voiture et ballon repérés ensemble), ce qui a remplacé quatre réglages par les
trois lois ci-dessus : bras dans l’axe de la vue, pivot qui monte, recul dans l’axe du regard. L’inclinaison séparée
du bras et son « serrage » sous un ballon haut étaient des artefacts. Écarts sur une image de 1920 × 1080, médiane
(9 images sur 10 sous), avant et après, sur toutes les images des deux vidéos :

| En vue ballon | Images voiture / ballon | Hauteur voiture | Hauteur ballon | Ballon de côté |
|---|---:|---:|---:|---:|
| En vol | 775 / 1 281 | 5,6 px (31,3) → 3,9 px (10,3) | 5,6 px (19,2) → 2,7 px (10,5) | 1,9 px (7,5) → 1,2 px (4,1) |
| En vol, ballon à moins de 4 m | 381 / 705 | 5,9 px (24,9) → 3,7 px (9,9) | 6,0 px (20,5) → 3,7 px (13,0) | 2,5 px (9,5) → 1,4 px (5,4) |
| En vol, au-dessus de 15 m | 76 / 93 | 37,4 px (497) → 2,6 px (5,6) | 22,7 px (163) → 1,9 px (4,3) | 1,0 px (2,2) → 0,8 px (2,2) |
| Au sol | 765 / 1 502 | 1,4 px (11,5) → 2,1 px (11,1) | 2,5 px (14,1) → 1,6 px (7,5) | 2,4 px (9,2) → 1,2 px (4,5) |

Une moitié des passages n’a pas servi au réglage. Sur ceux-là, en vol : voiture 6,4 px (31,3) → 4,2 px (14,0),
ballon 7,1 px (23,1) → 4,2 px (15,0).

Deux repères visuels du vol ont été recalés sur les mêmes vidéos :

- **Traînée de turbo** (`sillage.gd`, `_panache`). Position passée de la voiture projetée dans chaque image : les
  bouffées restent en place, gardent leur taille jusqu’à 0,75 s et ont disparu à 1 s. Les nôtres s’éteignaient à 0,3 s.
  Elles sont opaques, larges de 17 à 20 cm, sur deux files, et s’émiettent au lieu de pâlir. Même nombre de bouffées
  à peu près (146 contre 128), 0,23 ms par voiture et par image contre 0,18.
- **Filet** (`filet.gdshader`). Image redressée dans le plan du mur et du toit : mailles de 16 cm à bords horizontaux, contre
  64 cm avant. Vues de l’extérieur, elles restent visibles devant la voiture.

**Limites.** Juste après une frappe ou à moins de 2 m du ballon, l’écart du ballon reste de 7 à 13 px : le replay ne date
pas assez finement le contact. Au sol, la hauteur de la voiture est un peu moins bonne (moins de 1 px en médiane,
1,6 px sur les images de contrôle). La vue voiture en vol n’a pas été modifiée : un réajustement testé vol par vol ne gagnait que 3 %, avec
des vols qui empiraient. Il faudrait une vidéo de vols en vue voiture avec son replay.

## Appuis et murs

La caméra tressautait quand la voiture se collait au mur, par exemple sur un wavedash. Le défaut n’existait
qu’en vue voiture : le pivot basculait de la verticale à la normale du mur environ six fois trop vite. Trois lois dans `arene.gd` :

- le pivot passe d’une orientation à l’autre à 1,8/s (`SUITE_PIVOT`), en une bonne demi-seconde ;
- à chaque nouvel appui des roues, la poursuite de la vue repart de zéro (`_reprise`) ;
- en montant au mur roues braquées, la vue finit son virage en 0,1 s (`_elan_axe`).

| Voiture à l’écran, image de 1920 × 1080 | Avant | Maintenant |
|---|---:|---:|
| Écart avec la vidéo en quittant le mur (x / y) | 115 / 88 px | 11 / 5 px |
| Montées au mur, entraînement, 34,97 s et 58,25 s | 107 / 76 et 101 / 50 px | 16 / 5 et 26 / 16 px |
| Montée au mur, entraînement, 45,7 s | 82 / 28 px | 44 / 51 px |
| Pire à-coup d’un wavedash au mur | 58 px | 26 px |
| Quatre wavedashs enchaînés, à-coups de plus de 30 px | 11 | 0 |
| Quatre wavedashs enchaînés, somme des à-coups | 768 px | 314 px |

**Limites.** Il n’y a que quatre passages au mur dans les vidéos, lus à la main à 8 px près, et aucun wavedash au mur : celui-ci est
vérifié sur un banc, pas contre Rocket League. La montée à 45,7 s est moins bonne en hauteur. En vol sur le match, l’écart médian
en hauteur passe de 9,7 à 10,8 px (57 images). Les 0,1 s de fin de virage sont un choix. Les 26 px restants viennent de la vue qui
suit la vitesse en vol, loi mesurée : ne pas les lisser à l’œil. `tests/test_arene.gd` (`_colle_au_mur`) échoue avec l’ancienne caméra.
