extends RefCounted
## Dessin partagé par le menu et l'affichage en jeu de l'Arène Turbo, au format 1920 × 1080.
const ECHELLE := 0.3 # 1920 px de référence sur les 576 px de la base
const TITRE := preload("res://polices/ChakraPetch-Light.ttf")
const BOUTON := preload("res://polices/ChakraPetch-Medium.ttf")

static var _texte: FontVariation


static func texte_police() -> Font:
	if _texte == null:
		var base := SystemFont.new()
		base.font_names = PackedStringArray(["Arial", "Liberation Sans", "Helvetica", "DejaVu Sans"])
		base.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		base.hinting = TextServer.HINTING_NONE
		base.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_ONE_QUARTER
		# Le crénage d'Arial resserre l'espace après un A et colle les mots en petit.
		_texte = FontVariation.new()
		_texte.base_font = base
		_texte.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("kern"): 0}
	return _texte


static func largeur(police: Font, texte: String, taille: int) -> float:
	return police.get_string_size(texte, HORIZONTAL_ALIGNMENT_LEFT, -1, taille).x


## Réduit la taille pour tenir dans la largeur, comme les longs libellés du jeu de référence.
static func ajuster(police: Font, texte: String, taille: int, maximum: float) -> int:
	var l := largeur(police, texte, taille)
	return taille if l <= maximum else maxi(8, floori(taille * maximum / l))


## Les lettres sont tramées à leur taille finale à l'écran, pas à celle du dessin de référence.
static func nettete(ci: CanvasItem) -> float:
	return ECHELLE * ci.get_viewport().get_final_transform().x.length()


## alignement : 0 à gauche, 0.5 centré, 1 à droite du point donné (ligne de base).
static func ecrire(ci: CanvasItem, police: Font, p: Vector2, texte: String, taille: int,
		couleur: Color, alignement := 0.0) -> void:
	if alignement > 0.0:
		p.x -= largeur(police, texte, taille) * alignement
	ci.draw_string(police, p, texte, HORIZONTAL_ALIGNMENT_LEFT, -1, taille, couleur,
		TextServer.JUSTIFICATION_NONE, TextServer.DIRECTION_AUTO, TextServer.ORIENTATION_HORIZONTAL, nettete(ci))


## etapes : [[0.0, couleur], …, [1.0, couleur]] de haut en bas.
static func degrade(ci: CanvasItem, r: Rect2, etapes: Array) -> void:
	for i in etapes.size() - 1:
		var y0 := r.position.y + r.size.y * float(etapes[i][0])
		var y1 := r.position.y + r.size.y * float(etapes[i + 1][0])
		var a: Color = etapes[i][1]
		var b: Color = etapes[i + 1][1]
		ci.draw_polygon([Vector2(r.position.x, y0), Vector2(r.end.x, y0), Vector2(r.end.x, y1), Vector2(r.position.x, y1)], [a, a, b, b])


static func contour(ci: CanvasItem, points: PackedVector2Array, couleur: Color, epaisseur: float) -> void:
	var ferme := points.duplicate()
	ferme.append(points[0])
	ferme.append(points[1])
	ci.draw_polyline(ferme, couleur, epaisseur, true)


static func cadre(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])


static func incline(r: Rect2, biais: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(r.position.x + biais, r.position.y), Vector2(r.end.x, r.position.y),
		Vector2(r.end.x - biais, r.end.y), Vector2(r.position.x, r.end.y)])


## Image du bouton ou de la touche d'une liaison (voir reglages_arene.gd), centrée sur p.
static func touche(ci: CanvasItem, p: Vector2, liaison: Dictionary, nom: String, alpha := 1.0) -> void:
	if str(liaison.get("t", "")) == "joy_btn":
		match int(liaison.get("b", -1)):
			JOY_BUTTON_A: return rond(ci, p, "A", Color("a4d23c"), Color("3c5a1c"), alpha)
			JOY_BUTTON_B: return rond(ci, p, "B", Color("d8394a"), Color("3d0f1c"), alpha)
			JOY_BUTTON_X: return rond(ci, p, "X", Color("4f9fd0"), Color("12304c"), alpha)
			JOY_BUTTON_Y: return rond(ci, p, "Y", Color("e2bd2e"), Color("4b3c10"), alpha)
			JOY_BUTTON_DPAD_UP: return croix(ci, p, Vector2.UP, alpha)
			JOY_BUTTON_DPAD_DOWN: return croix(ci, p, Vector2.DOWN, alpha)
			JOY_BUTTON_DPAD_LEFT: return croix(ci, p, Vector2.LEFT, alpha)
			JOY_BUTTON_DPAD_RIGHT: return croix(ci, p, Vector2.RIGHT, alpha)
	capuchon(ci, p, nom, alpha)


static func largeur_touche(liaison: Dictionary, nom: String) -> float:
	if str(liaison.get("t", "")) == "joy_btn" and int(liaison.get("b", -1)) in [JOY_BUTTON_A, JOY_BUTTON_B,
			JOY_BUTTON_X, JOY_BUTTON_Y, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]:
		return 24.0
	return maxf(24.0, largeur(texte_police(), nom, 14) + 14.0)


static func rond(ci: CanvasItem, p: Vector2, lettre: String, vif: Color, fond: Color, alpha := 1.0) -> void:
	ci.draw_circle(p, 12.0, Color(0, 0, 0, 0.45 * alpha), true, -1.0, true)
	ci.draw_circle(p, 10.5, Color(fond, alpha), true, -1.0, true)
	ci.draw_circle(p, 10.5, Color(vif, alpha), false, 1.8, true)
	ecrire(ci, texte_police(), p + Vector2(0, 5.2), lettre, 15, Color(vif, alpha), 0.5)


static func croix(ci: CanvasItem, p: Vector2, sens: Vector2, alpha := 1.0) -> void:
	ci.draw_circle(p, 11.5, Color(0.10, 0.09, 0.09, 0.9 * alpha), true, -1.0, true)
	ci.draw_circle(p, 10.5, Color(0.62, 0.60, 0.58, alpha), false, 1.2, true)
	var gris := Color(0.47, 0.45, 0.44, alpha)
	ci.draw_rect(Rect2(p - Vector2(3.6, 9.5), Vector2(7.2, 19)), gris)
	ci.draw_rect(Rect2(p - Vector2(9.5, 3.6), Vector2(19, 7.2)), gris)
	var blanc := Color(1, 1, 1, alpha)
	var cote := sens.orthogonal()
	ci.draw_colored_polygon([p + sens * 3.0 - cote * 3.6, p + sens * 9.5 - cote * 3.6, p + sens * 9.5 + cote * 3.6, p + sens * 3.0 + cote * 3.6], blanc)
	ci.draw_colored_polygon([p + sens * 12.5 - cote * 4.2, p + sens * 17.0, p + sens * 12.5 + cote * 4.2], blanc)


static func capuchon(ci: CanvasItem, p: Vector2, nom: String, alpha := 1.0) -> void:
	var l := largeur_touche({}, nom)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.04, 0.07, 0.85 * alpha)
	style.border_color = Color(0.72, 0.78, 0.84, alpha)
	style.set_border_width_all(2)
	style.set_corner_radius_all(5)
	ci.draw_style_box(style, Rect2(p - Vector2(l * 0.5, 11), Vector2(l, 22)))
	ecrire(ci, texte_police(), p + Vector2(0, 5), nom, 14, Color(1, 1, 1, alpha), 0.5)


## LB et RB de la barre d'onglets : un coin extérieur largement arrondi.
static func gachette(ci: CanvasItem, r: Rect2, nom: String, a_gauche: bool) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("060a12")
	style.border_color = Color("9aa7b8")
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	if a_gauche:
		style.corner_radius_top_left = 15
	else:
		style.corner_radius_top_right = 15
	ci.draw_style_box(style, r)
	ecrire(ci, texte_police(), r.get_center() + Vector2(0, 5.5), nom, 15, Color.WHITE, 0.5)


## Lettres fines entourées d'un halo, comme les annonces de Rocket League. force : opacité du halo.
static func lueur(ci: CanvasItem, police: Font, p: Vector2, texte: String, taille: int, couleur: Color, halo: Color, alignement := 0.5,
		force := 0.055, epaisseur := 30) -> void:
	p.x -= largeur(police, texte, taille) * alignement
	var fin := nettete(ci)
	for k in 7:
		ci.draw_string_outline(police, p, texte, HORIZONTAL_ALIGNMENT_LEFT, -1, taille, maxi(1, roundi(epaisseur * (1.0 - k * 0.13))),
			Color(halo, force * couleur.a), TextServer.JUSTIFICATION_NONE, TextServer.DIRECTION_AUTO, TextServer.ORIENTATION_HORIZONTAL, fin)
	# Liseré sombre : les lettres fines restent lisibles sur le ciel et dans une explosion.
	ci.draw_string_outline(police, p, texte, HORIZONTAL_ALIGNMENT_LEFT, -1, taille, 5, Color(halo.darkened(0.8), 0.50 * couleur.a),
		TextServer.JUSTIFICATION_NONE, TextServer.DIRECTION_AUTO, TextServer.ORIENTATION_HORIZONTAL, fin)
	ci.draw_string(police, p, texte, HORIZONTAL_ALIGNMENT_LEFT, -1, taille, couleur,
		TextServer.JUSTIFICATION_NONE, TextServer.DIRECTION_AUTO, TextServer.ORIENTATION_HORIZONTAL, fin)
