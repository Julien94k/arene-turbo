# La caméra

La caméra d’une vidéo de Rocket League a été reconstituée sur 1 218 images (une toutes les 0,1 s) à partir du décor,
du ballon et de la voiture, puis comparée à la nôtre rejouée sur les mêmes replays. Les lois sont
dans `arene.gd` (`_afficher`, `_cible_auto`, `_courbe`, `_allonge`). Réglages de la vidéo : préréglage **Auteur**.

- **Structure**. Le pivot est à la hauteur réglée au-dessus de la voiture (le long de la normale sur
  un mur). L’œil est au bout d’un bras de la distance réglée, plus un recul.
- **Recul**. `0,0447 × v` m, où v est la vitesse vers l’avant de la vue, atteint à 3,7/s. Il est le même
  dans les deux caméras et sur les murs. Quand la voiture vient vers la caméra, le bras raccourcit à
  60 % de cette valeur. Le tout suit `(1 − rigidité) / 0,65`.
- **Supersonique**. Au passage à 2 200 uu/s, le champ s’élargit et toute l’image rapetisse de 10,5 % en
  0,2 s environ (constante de 0,07 s). Pour un réglage de 110°, il passe à 115,9°. Il revient aussi
  vite à la sortie du supersonique.
- **Turbo et frappe**. Hors supersonique, rien de particulier : ni recul supplémentaire au turbo, ni coup de
  caméra à la frappe. Un essai de recul ajouté a augmenté l’écart avec la vidéo et a été retiré.
- **Caméra ballon**. Cap rattrapé à 10,6/s, inclinaison à 11,5/s. La vue garde l’angle réglé tant que le
  ballon est entre −18° et +22° environ, puis monte selon `VUE_BALLON`. Le bras plonge un peu
  plus que la vue, jusqu’à 7° (`BRAS_BALLON`), sans retard. Les plafonds de 5,9 et 3,0 rad/s évitent un demi-tour sec sous le ballon : la vidéo
  n’atteint jamais ces vitesses, la valeur exacte de Rocket League n’est pas connue.
- **Caméra voiture**. Au sol, la vue suit le nez mêlé à la trajectoire, de plus en plus vite après une
  réception. En virage, le bras traîne un peu derrière la vue et la voiture glisse vers l’extérieur.
  Sur un mur, la vue suit la trajectoire à 4,48/s avec 8,5° de roulis. En vol, le bras suit la vitesse à
  `3,6 × (v/14)^1,25` par seconde et la vue suit le bras à 6/s : la voiture monte dans l’image au
  décollage et y plonge à la réception.
- **Bascule**. Approche exponentielle à `5,8 × transition`. En quittant le ballon, la vue repart de la
  trajectoire, depuis l’endroit où elle en était si on rebascule vite. En caméra voiture, la vue ballon
  reste pointée sans retard, et son retard de 10,6/s ne revient qu’en fin de bascule.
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
fidèle : sur le match, l’écart latéral médian passe de 2,5 à 5,3 px et les pires images en hauteur sont moins bonnes qu’avant.
Les flips et les murs se mesurent mal. Ces images ont servi au réglage et l’élargissement supersonique n’a été
relevé que sur le match, plus une ligne droite dans une troisième vidéo.

Les vidéos et les replays ne sont pas dans le dépôt. Pour rejouer la caméra sur un replay solo converti en JSON par
[rrrocket](https://github.com/nickbabcock/rrrocket) (`rrrocket -n`) :

```powershell
python outils/trajet_camera.py replay.json trajet.json --terrain
godot --headless --path . --script res://tests/rejouer_camera.gd -- trajet.json camera.csv 0 150 60
```
