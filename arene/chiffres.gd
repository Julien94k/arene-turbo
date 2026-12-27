extends RefCounted
## Chiffres au trait du score, du chrono, du décompte et de la jauge, tracés d'après les images de Rocket League. Coins à peine arrondis.
const TRAITS := {
	"0": [[Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Vector2(0, 0)]],
	"1": [[Vector2(0.28, 0), Vector2(0.64, 0), Vector2(0.64, 1)]],
	"2": [[Vector2(0, 0), Vector2(1, 0), Vector2(1, 0.5), Vector2(0, 0.5), Vector2(0, 1), Vector2(1, 1)]],
	"3": [[Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)], [Vector2(0.14, 0.5), Vector2(1, 0.5)]],
	"4": [[Vector2(0.12, 0), Vector2(0, 0.62), Vector2(1, 0.62)], [Vector2(0.76, 0.26), Vector2(0.76, 1)]],
	"5": [[Vector2(1, 0), Vector2(0, 0), Vector2(0, 0.46), Vector2(1, 0.46), Vector2(1, 1), Vector2(0, 1)]],
	"6": [[Vector2(0.94, 0), Vector2(0, 0), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0.46), Vector2(0, 0.46)]],
	"7": [[Vector2(0, 0), Vector2(1, 0), Vector2(0.42, 1)]],
	"8": [[Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Vector2(0, 0)], [Vector2(0, 0.48), Vector2(1, 0.48)]],
	"9": [[Vector2(1, 0.54), Vector2(0, 0.54), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0.06, 1)]],
	"G": [[Vector2(1, 0.17), Vector2(1, 0), Vector2(0, 0), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0.52), Vector2(0.52, 0.52)]],
	"O": [[Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Vector2(0, 0)]],
	"+": [[Vector2(0.5, 0.2), Vector2(0.5, 0.8)], [Vector2(0.12, 0.5), Vector2(0.88, 0.5)]],
}


static func largeur(texte: String, l: float, espace: float) -> float:
	var total := -espace
	for c in texte:
		total += (l * 0.16 if c == ":" else (l * 0.36 if c == "!" else l)) + espace
	return total


## centre : milieu du nombre. taille : largeur et hauteur d'un chiffre. rayon : arrondi des coins, en part du petit côté.
static func ecrire(ci: CanvasItem, centre: Vector2, texte: String, taille: Vector2, espace: float, epaisseur: float, couleur: Color, rayon := 0.11) -> void:
	var x := centre.x - largeur(texte, taille.x, espace) * 0.5
	var haut := centre.y - taille.y * 0.5
	for c in texte:
		if c == ":":
			for y in [0.24, 0.76]:
				ci.draw_rect(Rect2(x + taille.x * 0.08 - epaisseur * 0.8, haut + taille.y * y - epaisseur * 0.8, epaisseur * 1.6, epaisseur * 1.6), couleur)
			x += taille.x * 0.16 + espace
			continue
		if c == "!":
			var axe := x + taille.x * 0.26
			ci.draw_line(Vector2(axe, haut), Vector2(axe, haut + taille.y * 0.76), couleur, epaisseur, true)
			ci.draw_line(Vector2(axe, haut + taille.y * 0.91), Vector2(axe, haut + taille.y), couleur, epaisseur, true)
			x += taille.x * 0.36 + espace
			continue
		for gras: Array in TRAITS.get(c, []):
			ci.draw_polyline(_arrondir(gras, Vector2(x, haut), taille, minf(taille.x, taille.y) * rayon, maxf(0.0, epaisseur - 7.0) * 0.45), couleur, epaisseur, true)
		x += taille.x + espace


## Le même tracé dans son halo : de larges traits presque transparents, puis un liseré sombre pour rester lisible sur le ciel.
static func lueur(ci: CanvasItem, centre: Vector2, texte: String, taille: Vector2, espace: float, epaisseur: float, couleur: Color, halo: Color, rayon := 0.24) -> void:
	for k in 7:
		ecrire(ci, centre, texte, taille, espace, epaisseur + 26.0 - k * 3.6, Color(halo, 0.050 * couleur.a), rayon)
	ecrire(ci, centre, texte, taille, espace, epaisseur + 3.0, Color(0.20, 0.07, 0.0, 0.42 * couleur.a), rayon)
	ecrire(ci, centre, texte, taille, espace, epaisseur, couleur, rayon)


static func _arrondir(points: Array, origine: Vector2, taille: Vector2, rayon: float, deborde := 0.0) -> PackedVector2Array:
	var ferme: bool = points[0] == points[-1]
	var n := points.size() - (1 if ferme else 0)
	var trace := PackedVector2Array()
	for i in n:
		var p: Vector2 = origine + points[i] * taille
		if not ferme and (i == 0 or i == n - 1):
			# Un halo large dépasse aussi des bouts ouverts, sinon il s'arrête net.
			var voisin: Vector2 = origine + points[1 if i == 0 else n - 2] * taille
			trace.append(p + (p - voisin).normalized() * deborde)
			continue
		var a: Vector2 = origine + points[(i - 1 + n) % n] * taille
		var b: Vector2 = origine + points[(i + 1) % n] * taille
		var entree := p + (a - p).limit_length(rayon)
		var sortie := p + (b - p).limit_length(rayon)
		for k in 5:
			var t := k / 4.0
			trace.append(entree.lerp(p, t).lerp(p.lerp(sortie, t), t))
	if ferme:
		trace.append(trace[0])
		trace.append(trace[1])
	return trace
