# La caméra

La caméra d’une vidéo de Rocket League a été reconstituée sur 1 218 images (une toutes les 0,1 s) à partir du décor,
du ballon et de la voiture, puis comparée à la nôtre rejouée sur les mêmes replays. Les lois sont
dans `arene.gd` (`_afficher`, `_cible_auto`, `_loi`, `_allonge`). Réglages de la vidéo : préréglage **Auteur**.

- **Structure**. Le pivot est à la hauteur réglée au-dessus de la voiture (le long de la normale sur
  un mur). L’œil est au bout d’un bras de la distance réglée, plus un recul.
- **Recul**. Il dépend de la vitesse vers l’avant de la vue : `0,90 × (v/14)^0,81` m en caméra voiture
  (0,72 sur les murs), `0,70 × (v/14)^0,9` en caméra ballon. Quand la voiture vient vers la caméra,
  le bras raccourcit, à 60 % de ces valeurs. Le tout suit `(1 − rigidité) / 0,65`.
- **Caméra ballon**. Cap rattrapé à 10,6/s, inclinaison à 11,5/s. La vue garde l’angle réglé tant que le
  ballon est entre −18° et +22° environ, puis monte selon `VUE_BALLON`. Le bras s’incline un peu moins
  (`BRAS_BALLON`). Les plafonds de 5,9 et 3,0 rad/s évitent un demi-tour sec sous le ballon : la vidéo
  n’atteint jamais ces vitesses, la valeur exacte de Rocket League n’est pas connue.
- **Caméra voiture**. Au sol, la vue suit le nez mêlé à la trajectoire, de plus en plus vite après une
  réception. Sur un mur, elle suit la trajectoire à 4,48/s avec 8,5° de roulis. En vol, elle suit la
  vitesse à `2,0 × (v/14)^0,86` par seconde.
- **Bascule**. Approche exponentielle à `5,8 × transition`. En quittant le ballon, la vue repart de la
  trajectoire, depuis l’endroit où elle en était si on rebascule vite. En caméra voiture, la vue ballon
  reste pointée sans retard, et son retard de 10,6/s ne revient qu’en fin de bascule.
- **Ballon au zénith**. L’œil est au ras du sol et la voiture sort du cadre par le bas au-delà
  d’environ 55°, comme dans la vidéo.

| Écart avec la vidéo, médiane (9 images sur 10 sous) | Images | Écart |
|---|---:|---:|
| Direction de la vue, ensemble | 1 218 | 1,5° (5,5°) |
| Caméra ballon, voiture au sol | 248 | 1,0° (3,2°) |
| Caméra ballon, voiture en vol | 296 | 1,1° (3,6°) |
| Caméra voiture au sol | 306 | 1,1° (3,4°) |
| Caméra voiture sur les murs | 127 | 2,4° (6,0°) |
| Caméra voiture en vol | 241 | 3,7° (13,1°) |

**Limites.** Ces images ont aussi servi au réglage. La reconstitution a sa propre erreur, surtout en
vol et de nuit après un but. La position de l’œil sur les murs n’a été contrôlée qu’à l’œil. Les
lois sont calées sur un seul jeu de réglages : l’effet des autres valeurs de rigidité et de transition
est extrapolé. Le stick droit n’est jamais utilisé dans les vidéos.

La vidéo et les replays ne sont pas dans le dépôt. Pour rejouer la caméra sur un replay solo converti en JSON par
[rrrocket](https://github.com/nickbabcock/rrrocket) (`rrrocket -n`) :

```powershell
python outils/trajet_camera.py replay.json trajet.json --terrain
godot --headless --path . --script res://tests/rejouer_camera.gd -- trajet.json camera.csv 0 150 60
```
