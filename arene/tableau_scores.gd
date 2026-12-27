extends Control
## Tableau des scores : Tab ou Back maintenu pendant un match, et sous le résultat à la fin. Un bloc par camp, le plus haut score en tête.
const Traits := preload("res://arene/traits.gd")
const Affichage := preload("res://arene/affichage_partie.gd")
const Chiffres := preload("res://arene/chiffres.gd")
const LARGEUR := 1180.0
const LIGNE := 60.0
const ENTETE := 46.0
const ECART := 26.0
const COLONNES := [["SCORE", "score", 700.0], ["BUTS", "buts", 828.0], ["PASSES", "passes", 930.0], ["ARRÊTS", "arrets", 1036.0], ["TIRS", "tirs", 1130.0]]

var _ouverture := 0.0


func _ready() -> void:
	size = Vector2(1920, 1080)
	scale = Vector2.ONE * Traits.ECHELLE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR


func _au_resultat() -> bool:
	var scene := get_parent()
	return scene.partie != null and scene.partie.phase == &"fin" and scene.menu.visible and scene.menu.onglet == "fin"


func _process(delta: float) -> void:
	var scene := get_parent()
	var partie: RefCounted = scene.partie
	var tenu: bool = InputMap.has_action("arene_scores") and Input.is_action_pressed("arene_scores") and not scene.pause
	var montre := partie != null and (tenu or _au_resultat())
	_ouverture = move_toward(_ouverture, 1.0 if montre else 0.0, delta / 0.09)
	visible = partie != null and _ouverture > 0.0
	if visible:
		queue_redraw()


func _draw() -> void:
	var partie: RefCounted = get_parent().partie
	if partie == null:
		return
	var a := _ouverture
	var hauteur: float = 2.0 * (ENTETE + partie.format * LIGNE) + ECART
	var fini: bool = partie.phase == &"fin"
	var x := (1920.0 - LARGEUR) * 0.5
	var y := (118.0 if _au_resultat() else maxf(118.0, 520.0 - hauteur * 0.5)) - 14.0 * (1.0 - a)
	var gagnant := (0 if partie.score[0] > partie.score[1] else 1) if fini else -1
	var meilleur: int = partie.stats.meilleur(gagnant) if fini else -1
	for camp in 2:
		_equipe(partie, camp, x, y, a, meilleur)
		y += ENTETE + partie.format * LIGNE + ECART


func _equipe(partie: RefCounted, camp: int, x: float, y: float, a: float, meilleur: int) -> void:
	var c: Color = Affichage.CAMPS[camp]
	var h: float = ENTETE + partie.format * LIGNE
	for k in 4:
		Traits.contour(self, Traits.cadre(Rect2(x, y, LARGEUR, h).grow(1.0 + k * 3.0)), Color(c, (0.16 - k * 0.035) * a), 4.0)
	draw_rect(Rect2(x, y, LARGEUR, h), Color(0.030, 0.036, 0.060, 0.93 * a))
	# Score de l'équipe à gauche, sur sa couleur.
	var haut := Color(c.lightened(0.08), a)
	var bas := Color(c.darkened(0.18), a)
	draw_polygon([Vector2(x, y), Vector2(x + 128, y), Vector2(x + 112, y + h), Vector2(x, y + h)], [haut, haut, bas, bas])
	draw_polyline([Vector2(x + 128, y), Vector2(x + 112, y + h)], Color(1, 1, 1, 0.9 * a), 3.0, true)
	var points := str(partie.score[camp])
	var seul := points.length() == 1
	Chiffres.ecrire(self, Vector2(x + 60 + (8 if seul else 4), y + h * 0.5 + 4), points, Vector2(43 if seul else 29, 45), 10, 5.0, Color(1, 1, 1, (0.24 if seul else 0.14) * a))
	Chiffres.ecrire(self, Vector2(x + 60, y + h * 0.5), points, Vector2(46 if seul else 30, 48), 10, 4.4, Color(1, 1, 1, a))
	draw_polygon([Vector2(x + 128, y), Vector2(x + LARGEUR, y), Vector2(x + LARGEUR, y + ENTETE), Vector2(x + 128 - 16 * ENTETE / h, y + ENTETE)],
		[Color(c, 0.46 * a), Color(c, 0.12 * a), Color(c, 0.12 * a), Color(c, 0.46 * a)])
	Traits.ecrire(self, Traits.BOUTON, Vector2(x + 152, y + 32), Affichage.NOMS[camp], 27, Color(1, 1, 1, a))
	for col in COLONNES:
		Traits.ecrire(self, Traits.BOUTON, Vector2(x + col[2], y + 31), col[0], 20, Color(Affichage.VIFS[camp], a), 0.5)
	var ligne := y + ENTETE
	for place: int in partie.stats.classement(camp):
		_joueur(partie, place, x, ligne, a, place == meilleur, c)
		ligne += LIGNE


func _joueur(partie: RefCounted, place: int, x: float, y: float, a: float, meilleur: bool, c: Color) -> void:
	var gauche := x + 134.0
	if place == 0:
		draw_rect(Rect2(gauche, y + 2, LARGEUR - 138.0, LIGNE - 4), Color(1, 1, 1, 0.13 * a))
		draw_rect(Rect2(gauche, y + 2, 4, LIGNE - 4), Color(1, 1, 1, a))
	else:
		draw_line(Vector2(gauche + 8, y), Vector2(x + LARGEUR - 14, y), Color(1, 1, 1, 0.07 * a), 1.5)
	var nom: String = partie.nom_de(place)
	var maximum := 386.0 if meilleur else 476.0
	var taille := Traits.ajuster(Traits.BOUTON, nom, 29, maximum)
	Traits.ecrire(self, Traits.BOUTON, Vector2(gauche + 24, y + 40), nom, taille, Color(1, 1, 1, a))
	if meilleur:
		var m := gauche + 42.0 + Traits.largeur(Traits.BOUTON, nom, taille)
		Affichage._etoile(self, Vector2(m + 10, y + 29), 12, Color(Affichage.OR, a))
		Traits.ecrire(self, Traits.BOUTON, Vector2(m + 28, y + 38), "MVP", 23, Color(Affichage.OR, a))
	var s: Dictionary = partie.stats.lignes[place]
	for col in COLONNES:
		var fort: bool = col[1] == "score"
		Traits.ecrire(self, Traits.BOUTON, Vector2(x + col[2], y + (41 if fort else 40)), str(s[col[1]]), 32 if fort else 28,
			Color(1, 1, 1, a) if fort or s[col[1]] > 0 else Color(0.62, 0.68, 0.78, a), 0.5)
