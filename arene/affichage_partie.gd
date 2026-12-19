extends Control
## Score, chrono, annonces et pseudos au-dessus des voitures pendant un match, au format 1920 × 1080.
const Traits := preload("res://arene/traits.gd")
const CAMPS := [[Color("1d6fe8"), Color("0c2f77")], [Color("f5821f"), Color("8a3606")]]
const VIFS := [Color("8fc6ff"), Color("ffb878")]

var _depart := 0.0 # temps depuis le coup d'envoi, pour l'annonce


func _ready() -> void:
	size = Vector2(1920, 1080)
	scale = Vector2.ONE * Traits.ECHELLE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR


func _process(delta: float) -> void:
	var scene := get_parent()
	visible = scene.partie != null and not scene.pause
	if not visible:
		return
	_depart = 0.0 if scene.partie.phase == &"decompte" else _depart + delta
	queue_redraw()


func _draw() -> void:
	var scene := get_parent()
	var partie: RefCounted = scene.partie
	if partie == null or bool(scene.reglages.divers["interface_masquee"]):
		return
	_pseudos(scene, partie)
	_score(partie)
	match partie.phase:
		&"decompte":
			var reste := ceili(partie.attente)
			var battement: float = partie.attente - floorf(partie.attente)
			_annonce(str(maxi(reste, 1)), 400, 150 + roundi(34 * battement), Color.WHITE)
			if partie.prolongation:
				_annonce("PROLONGATION", 250, 54, Color("ffd86b"))
		&"jeu":
			if _depart < 0.7:
				_annonce("C'EST PARTI !", 400, 92, Color(1, 1, 1, 1.0 - smoothstep(0.4, 0.7, _depart)))
			elif not partie.illimite and not partie.prolongation and partie.temps <= 0.0:
				_annonce("DERNIÈRE ACTION", 196, 34, Color("ffd86b"))
		&"but":
			_annonce("BUT !", 350, 130, VIFS[partie.camp_but])
			if partie.buteur >= 0:
				_annonce(partie.nom_de(partie.buteur), 420, 46, Color.WHITE)


func _annonce(texte: String, y: float, taille: int, couleur: Color) -> void:
	var l := Traits.largeur(Traits.BOUTON, texte, taille)
	draw_string_outline(Traits.BOUTON, Vector2(960 - l * 0.5, y), texte, HORIZONTAL_ALIGNMENT_LEFT, -1, taille, maxi(9, taille / 9),
		Color(0.02, 0.05, 0.12, 0.85 * couleur.a), TextServer.JUSTIFICATION_NONE, TextServer.DIRECTION_AUTO,
		TextServer.ORIENTATION_HORIZONTAL, Traits.nettete(self))
	Traits.ecrire(self, Traits.BOUTON, Vector2(960, y), texte, taille, couleur, 0.5)


func _score(partie: RefCounted) -> void:
	for camp in 2:
		# Panneaux inclinés vers le chrono, les bleus à gauche.
		var s := -1.0 if camp == 0 else 1.0
		var points := PackedVector2Array([Vector2(960 + s * 84, 16), Vector2(960 + s * 196, 16),
			Vector2(960 + s * 180, 82), Vector2(960 + s * 84, 82)])
		var c: Array = CAMPS[camp]
		draw_polygon(points, [c[0], c[0], c[1], c[1]])
		Traits.contour(self, points, Color(VIFS[camp], 0.75), 2.0)
		Traits.ecrire(self, Traits.BOUTON, Vector2(960 + s * 135, 67), str(partie.score[camp]), 52, Color.WHITE, 0.5)
	var centre := PackedVector2Array([Vector2(872, 12), Vector2(1048, 12), Vector2(1040, 88), Vector2(880, 88)])
	var haut := Color("16233f", 0.95)
	var bas := Color("070b18", 0.95)
	draw_polygon(centre, [haut, haut, bas, bas])
	Traits.contour(self, centre, Color("6fa3c8"), 2.0)
	var urgent: bool = partie.prolongation or (not partie.illimite and partie.temps <= 30.0)
	Traits.ecrire(self, Traits.BOUTON, Vector2(960, 65), partie.horloge(), 44, Color("ffd86b") if urgent else Color.WHITE, 0.5)


func _pseudos(scene: Node, partie: RefCounted) -> void:
	var camera: Camera3D = scene.camera
	for i in scene.decor.bots.size():
		var bot: Node3D = scene.decor.bots[i]
		var p := bot.position + Vector3(0, 0.95, 0)
		var distance := camera.position.distance_to(p)
		if not bot.visible or distance < 1.5 or camera.is_position_behind(p):
			continue
		var v: RefCounted = scene.sim.autres[i]
		var ecran := camera.unproject_position(p) / Traits.ECHELLE
		var taille := roundi(lerpf(27, 18, clampf(distance / 45.0, 0.0, 1.0)))
		var l := Traits.largeur(Traits.texte_police(), v.nom, taille)
		var fond := Rect2(ecran - Vector2(l * 0.5 + 8, taille + 5), Vector2(l + 16, taille + 9))
		draw_rect(fond, Color(CAMPS[v.equipe][1], 0.62))
		draw_rect(Rect2(fond.position + Vector2(0, fond.size.y - 3), Vector2(fond.size.x, 3)), CAMPS[v.equipe][0])
		Traits.ecrire(self, Traits.texte_police(), ecran - Vector2(0, 5), v.nom, taille, Color.WHITE, 0.5)
