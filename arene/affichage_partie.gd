extends Control
## Habillage d'un match au format 1920 × 1080 : score et chrono, décompte, annonces, points gagnés, fil des actions,
## noms au-dessus des voitures et bandeau du replay. Positions et couleurs relevées sur Rocket League (docs/technique.md, « Habillage du match »).
const Traits := preload("res://arene/traits.gd")
const Chiffres := preload("res://arene/chiffres.gd")
const Stats := preload("res://arene/statistiques.gd")
const BLEU := Color("426fe8")
const ORANGE := Color("dd7540")
const CAMPS: Array[Color] = [BLEU, ORANGE]
const VIFS: Array[Color] = [Color("a9d4ff"), Color("ffc79a")]
const OR := Color("fff08a")
const BRAISE := Color("e8741c")
const ROUGE := Color("ff6a4d")
const NOMS := ["BLEUS", "ORANGES"]
const DUREE_POINTS := 1.7
const DUREE_FIL := 4.5
const ANNONCE := 406.0 # ligne de base des grandes annonces
## Ce que le fil des actions montre à tout le monde. Le reste n'est annoncé qu'au joueur.
const FIL: Array[StringName] = [&"but", &"passe", &"arret", &"arret_exceptionnel", &"tir", &"demolition"]

var _score := Control.new()
var _montre := [] # ce que le panneau affiche, pour ne le redessiner que s'il change
var _temps_jeu := 9.0 # depuis le coup d'envoi
var _points: Array[Dictionary] = [] # texte, valeur, cle : annonces du joueur en attente
var _age_points := 0.0
var _fil: Array[Dictionary] = [] # place, cle, age
var _seconde := -1
var _rappel := "" # « 30 secondes restantes ! »
var _age_rappel := 9.0
var _age_but := 9.0


func _ready() -> void:
	size = Vector2(1920, 1080)
	scale = Vector2.ONE * Traits.ECHELLE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_score.size = size
	_score.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_score.draw.connect(_dessiner_score)
	add_child(_score)


## Un match commence.
func commencer(partie: RefCounted) -> void:
	_points.clear()
	_fil.clear()
	_seconde = -1
	_age_rappel = 9.0
	_temps_jeu = 9.0
	partie.stats.evenement.connect(_sur_points)
	partie.but.connect(func(_camp, _place): _age_but = 0.0)


func _sur_points(place: int, cle: StringName, valeur: int) -> void:
	if cle in FIL:
		_fil.push_front({"place": place, "cle": cle, "age": 0.0})
		if _fil.size() > 5:
			_fil.pop_back()
	if place == 0 and cle != &"touche":
		if _points.is_empty():
			_age_points = 0.0
		_points.append({"texte": Stats.LIBELLES[cle], "valeur": valeur, "cle": cle})


func _process(delta: float) -> void:
	var scene := get_parent()
	var partie: RefCounted = scene.partie
	visible = partie != null and not scene.pause and not bool(scene.reglages.divers["interface_masquee"])
	if partie == null or scene.pause:
		return
	_temps_jeu = 0.0 if partie.phase == &"decompte" else _temps_jeu + delta
	_age_but += delta
	_age_rappel += delta
	if not _points.is_empty():
		_age_points += delta
		if _age_points > (DUREE_POINTS if _points.size() == 1 else 0.95):
			_points.pop_front()
			_age_points = 0.0
	for f in _fil:
		f.age += delta
	_fil = _fil.filter(func(f): return f.age < DUREE_FIL)
	_surveiller_chrono(scene, partie)
	var etat := [partie.score.duplicate(), partie.horloge(), partie.prolongation]
	if etat != _montre:
		_montre = etat
		_score.queue_redraw()
	queue_redraw()


func _surveiller_chrono(scene: Node, partie: RefCounted) -> void:
	if partie.phase != &"jeu" or partie.illimite or partie.prolongation:
		return
	var s := ceili(partie.temps)
	if s == _seconde:
		return
	if _seconde > s:
		if s in [60, 30]:
			_rappel = "%s RESTANTES !" % ("1 MINUTE" if s == 60 else "30 SECONDES")
			_rappel = _rappel.replace("MINUTE RESTANTES", "MINUTE RESTANTE")
			_age_rappel = 0.0
		elif s in range(1, 11):
			_rappel = str(s)
			_age_rappel = 0.0
			scene.son.jouer("decompte", -7.0)
	_seconde = s


func _draw() -> void:
	var scene := get_parent()
	var partie: RefCounted = scene.partie
	if partie == null:
		return
	if scene.rejeu.actif:
		_bandes()
	var tableau: bool = scene.scores.visible # il prend le milieu de l'écran : ni étiquettes ni annonces dessous
	if not tableau:
		_pseudos(scene, partie)
	_dessiner_fil(scene, partie)
	if scene.rejeu.actif:
		_replay(scene, partie)
		return
	if tableau:
		return
	_dessiner_points()
	match partie.phase:
		&"decompte":
			var reste := maxi(ceili(partie.attente), 1)
			_chiffre(str(reste), reste - partie.attente)
			if partie.prolongation:
				_annonce("PROLONGATION !", 1.0, 1.0, 292.0, 62)
		&"jeu":
			if _temps_jeu < 1.0:
				# Le mot grandit un peu en s'effaçant.
				_grand("GO!", 1.0 - smoothstep(0.55, 1.0, _temps_jeu), 1.0 + 0.16 * _temps_jeu + 0.5 * pow(maxf(0.0, 1.0 - _temps_jeu / 0.12), 2.0), Vector2(45, 63))
			elif _age_rappel < (0.95 if _rappel.length() < 3 else 2.4):
				if _rappel.length() < 3:
					_chiffre(_rappel, _age_rappel)
				else:
					_annonce(_rappel, smoothstep(0.0, 0.15, _age_rappel) * (1.0 - smoothstep(1.9, 2.4, _age_rappel)))
		&"but":
			var texte: String = "%s A MARQUÉ !" % partie.nom_de(partie.buteur).to_upper() if partie.buteur > 0 else "VOUS AVEZ MARQUÉ !"
			if partie.buteur < 0:
				texte = "LES %s MARQUENT !" % NOMS[partie.camp_but]
			_annonce(texte, smoothstep(0.0, 0.12, _age_but), 1.0 + 0.7 * pow(maxf(0.0, 1.0 - _age_but / 0.18), 2.0))


## 3, 2, 1 : le chiffre arrive en grand, se pose puis s'éteint avant le suivant. age : de 0 à 1 seconde.
func _chiffre(texte: String, age: float) -> void:
	_grand(texte, smoothstep(0.0, 0.08, age) * (1.0 - smoothstep(0.70, 0.98, age)), 1.0 + 1.1 * pow(maxf(0.0, 1.0 - age / 0.20), 2.0), Vector2(58, 84))


## Tracé fin aux coins ronds, centré à la hauteur du « GO! » de Rocket League.
func _grand(texte: String, alpha: float, zoom: float, taille: Vector2) -> void:
	if alpha <= 0.0:
		return
	draw_set_transform(Vector2(960, 374), 0.0, Vector2.ONE * zoom)
	Chiffres.lueur(self, Vector2.ZERO, texte, taille, 13, 4.2, Color(OR, alpha), BRAISE)
	draw_set_transform(Vector2.ZERO)


## Lettres fines jaunes dans un halo orangé, au-dessus de la voiture.
func _annonce(texte: String, alpha: float, zoom := 1.0, y := ANNONCE, taille := 90) -> void:
	if alpha <= 0.0:
		return
	taille = Traits.ajuster(Traits.TITRE, texte, taille, 1200)
	draw_set_transform(Vector2(960, y - taille * 0.35), 0.0, Vector2.ONE * zoom)
	Traits.lueur(self, Traits.TITRE, Vector2(0, taille * 0.35), texte, taille, Color(OR, alpha), BRAISE)
	draw_set_transform(Vector2.ZERO)


## Panneaux légèrement en perspective, chiffres au trait doublés d'un reflet, séparations blanches.
func _dessiner_score() -> void:
	var partie: RefCounted = get_parent().partie
	if partie == null:
		return
	for camp in 2:
		var s := 1.0 if camp == 0 else -1.0
		var x := func(v: float) -> float: return v if camp == 0 else 1920.0 - v
		var c := CAMPS[camp]
		# Lueur de la couleur du camp autour du panneau.
		for k in 9:
			var e := 1.0 + k * 2.2
			var halo := StyleBoxFlat.new()
			halo.bg_color = Color(c, 0.035)
			halo.set_corner_radius_all(roundi(6 + e))
			_score.draw_style_box(halo, Rect2(minf(x.call(785.0 - e), x.call(864.0)), -20.0, 79.0 + e, 106.0 + e))
		var haut := c.lightened(0.06)
		var bas := c.darkened(0.04)
		var bord := c.lightened(0.16)
		_score.draw_polygon([Vector2(x.call(782), 17), Vector2(x.call(786), 11), Vector2(x.call(861), 0), Vector2(x.call(866), 86), Vector2(x.call(792), 87), Vector2(x.call(788), 82)],
			[bord, bord, haut, bas, bas, bord])
		_score.draw_polyline([Vector2(x.call(861), 0), Vector2(x.call(866), 86)], Color(1, 1, 1, 0.92), 2.0, true)
		_score.draw_polyline([Vector2(x.call(861), 0), Vector2(x.call(862), 18)], Color.WHITE, 4.0, true)
		_score.draw_polyline([Vector2(x.call(865), 68), Vector2(x.call(866), 86)], Color.WHITE, 4.0, true)
		var points := str(partie.score[camp])
		var seul := points.length() == 1
		var centre := Vector2(x.call(822), 45.5)
		Chiffres.ecrire(_score, centre + Vector2((7 if seul else 4) * s, 4), points, Vector2(36 if seul else 23, 36), 9, 4.5, Color(1, 1, 1, 0.26 if seul else 0.16))
		Chiffres.ecrire(_score, centre, points, Vector2(39 if seul else 24, 39), 9, 3.6, Color.WHITE)
	var noir := Color(0.045, 0.045, 0.07, 0.90)
	_score.draw_polygon([Vector2(864, 0), Vector2(1056, 0), Vector2(1052.5, 85), Vector2(867.5, 85)],
		[Color(0.07, 0.10, 0.20, 0.88), Color(0.17, 0.09, 0.06, 0.88), noir, noir])
	_score.draw_polyline([Vector2(928, 85), Vector2(934, 81.5), Vector2(986, 81.5), Vector2(992, 85)], Color(0.86, 0.72, 0.98, 0.75), 3.0, true)
	var horloge: String = partie.horloge()
	var taille := Vector2(34, 28) if horloge.length() < 5 else Vector2(27, 28)
	Chiffres.ecrire(_score, Vector2(960, 42), horloge, taille, 7, 2.8, Color.WHITE)
	if partie.prolongation:
		Traits.lueur(_score, Traits.BOUTON, Vector2(960, 112), "PROLONGATION", 20, OR, BRAISE, 0.5, 0.10, 14)


## Points gagnés par le joueur : la raison, la valeur en jaune et une grande icône estompée derrière.
func _dessiner_points() -> void:
	if _points.is_empty():
		return
	var p := _points[0]
	var a := smoothstep(0.0, 0.10, _age_points) * (1.0 - smoothstep(DUREE_POINTS - 0.35, DUREE_POINTS, _age_points))
	var zoom := 1.0 + 0.5 * pow(maxf(0.0, 1.0 - _age_points / 0.16), 2.0)
	draw_set_transform(Vector2(960, 226), 0.0, Vector2.ONE * zoom)
	icone(self, p.cle, Vector2(0, 4), 84.0, Color(BRAISE, 0.34 * a))
	Traits.lueur(self, Traits.BOUTON, Vector2(0, 12), p.texte, 38, Color(1, 1, 1, a), Color(0.05, 0.04, 0.08), 0.5, 0.16, 14)
	if p.valeur > 0:
		Traits.lueur(self, Traits.BOUTON, Vector2(0, 43), "+%d" % p.valeur, 28, Color(OR, a), Color(0.10, 0.04, 0.0), 0.5, 0.16, 12)
	draw_set_transform(Vector2.ZERO)


## En haut à droite : qui a marqué, tiré, arrêté.
func _dessiner_fil(scene: Node, partie: RefCounted) -> void:
	var y := 45.0
	for f in _fil:
		var a: float = smoothstep(0.0, 0.12, f.age) * (1.0 - smoothstep(DUREE_FIL - 0.5, DUREE_FIL, f.age))
		var glisse: float = 40.0 * pow(1.0 - minf(1.0, f.age / 0.16), 2.0)
		var c: Color = CAMPS[partie.camp_de(f.place)]
		var nom: String = "VOUS" if f.place == 0 else partie.nom_de(f.place).to_upper()
		var l := _largeur_nom(nom, 21) + 34.0
		var droite := 1852.0 + glisse
		_gelule(Vector2(droite - l * 0.5, y), l, 31.0, partie.camp_de(f.place), a)
		_nom(Vector2(droite - l * 0.5, y + 7.5), nom, 21, a)
		draw_circle(Vector2(1884 + glisse, y), 22, Color(c, 0.18 * a), true, -1, true)
		icone(self, f.cle, Vector2(1884 + glisse, y), 19.0, Color(c.lightened(0.55), a))
		y += 44.0


static func _largeur_nom(nom: String, taille: int) -> float:
	return Traits.largeur(Traits.BOUTON, nom, taille) * 0.86


## Capitales resserrées, comme la police étroite des étiquettes de Rocket League.
func _nom(p: Vector2, nom: String, taille: int, alpha := 1.0) -> void:
	draw_set_transform(p, 0.0, Vector2(0.86, 1.0))
	draw_string_outline(Traits.BOUTON, Vector2(-Traits.largeur(Traits.BOUTON, nom, taille) * 0.5, 0), nom, HORIZONTAL_ALIGNMENT_LEFT, -1, taille, 3,
		Color(1, 1, 1, 0.35 * alpha), TextServer.JUSTIFICATION_NONE, TextServer.DIRECTION_AUTO, TextServer.ORIENTATION_HORIZONTAL, Traits.nettete(self))
	Traits.ecrire(self, Traits.BOUTON, Vector2.ZERO, nom, taille, Color(1, 1, 1, alpha), 0.5)
	draw_set_transform(Vector2.ZERO)


## Bleus : gélule. Oranges : bouts en pointe et liseré blanc. La forme distingue les camps sans la couleur.
func _gelule(centre: Vector2, l: float, h: float, camp: int, alpha := 1.0) -> void:
	var points := PackedVector2Array()
	var r := h * 0.5
	if camp == 0:
		for i in 25:
			var angle := PI * 0.5 + PI * i / 12.0 if i < 13 else -PI * 0.5 + PI * (i - 13) / 11.0
			points.append(centre + Vector2((-1.0 if i < 13 else 1.0) * (l * 0.5 - r), 0) + Vector2.from_angle(angle) * r)
	else:
		points = [centre + Vector2(-l * 0.5, 0), centre + Vector2(-l * 0.5 + r * 0.72, -r), centre + Vector2(l * 0.5 - r * 0.72, -r),
			centre + Vector2(l * 0.5, 0), centre + Vector2(l * 0.5 - r * 0.72, r), centre + Vector2(-l * 0.5 + r * 0.72, r)]
	var c := Color("2f6bf5") if camp == 0 else Color("e8692b")
	for k in 3:
		Traits.contour(self, points, Color(c, 0.13 * alpha), 10.0 - k * 3.0)
	draw_colored_polygon(points, Color(c, 0.90 * alpha))
	Traits.contour(self, points, Color(1, 1, 1, (0.30 if camp == 0 else 0.90) * alpha), 1.6 if camp == 0 else 2.2)


## Noms au-dessus des voitures. À l'engagement, deux voitures peuvent être dans le même axe : les étiquettes s'empilent.
func _pseudos(scene: Node, partie: RefCounted) -> void:
	var camera: Camera3D = scene.camera
	var posees: Array[Rect2] = []
	for place in partie.format * 2:
		var auto: Node3D = scene.decor.auto if place == 0 else scene.decor.bots[place - 1]
		var p := auto.position + Vector3(0, 0.95, 0)
		var distance := camera.position.distance_to(p)
		if (place == 0 and not scene.rejeu.actif) or not auto.visible or distance < 1.2 or camera.is_position_behind(p):
			continue
		var ecran := camera.unproject_position(p) / Traits.ECHELLE
		var h := lerpf(29, 24, clampf(distance / 50.0, 0.0, 1.0))
		var taille := roundi(h * 0.70)
		var nom: String = "VOUS" if place == 0 else partie.nom_de(place).to_upper()
		var l := maxf(h * 3.9, _largeur_nom(nom, taille) + h * 1.25)
		var fond := Rect2(ecran - Vector2(l * 0.5, h), Vector2(l, h))
		while posees.any(func(r): return fond.intersects(r)):
			fond.position.y -= h + 5.0
		posees.append(fond)
		_gelule(fond.get_center(), l, h, partie.camp_de(place))
		_nom(fond.get_center() + Vector2(0, taille * 0.35), nom, taille)


## Bandes sombres du haut et du bas, avec leur décrochement.
func _bandes() -> void:
	var noir := Color(0.02, 0.02, 0.03, 0.74)
	for s: float in [1.0, -1.0]:
		var x := func(v: float) -> float: return v if s > 0 else 1920.0 - v
		draw_colored_polygon([Vector2(x.call(0), 0), Vector2(960, 0), Vector2(960, 52), Vector2(x.call(780), 60), Vector2(x.call(330), 75), Vector2(x.call(300), 110), Vector2(x.call(0), 128)], noir)
		draw_colored_polygon([Vector2(x.call(0), 1080), Vector2(960, 1080), Vector2(960, 1022), Vector2(x.call(330), 1004), Vector2(x.call(300), 969), Vector2(x.call(0), 948)], noir)


func _replay(scene: Node, partie: RefCounted) -> void:
	var t: float = scene.rejeu.temps
	var battement := 0.72 + 0.28 * cos(t * TAU / 1.6)
	for k in 4:
		draw_circle(Vector2(39, 1035), 11.0 + k * 5.0, Color(ROUGE, 0.10 * battement), true, -1, true)
	draw_circle(Vector2(39, 1035), 10, Color(Color("e2402f"), 0.55 + 0.45 * battement), true, -1, true)
	Traits.lueur(self, Traits.BOUTON, Vector2(58, 1048), "REPLAY", 38, ROUGE, Color("ff3a20"), 0.0, 0.07, 22)
	# Bouton pour passer, avec l'image de la touche.
	var col := "manette" if scene.manette else "clavier"
	var liste: Array = scene.reglages.liaisons["passer"].get(col, [])
	var liaison: Dictionary = liste[0] if not liste.is_empty() else {}
	var police := Traits.texte_police()
	if not liaison.is_empty():
		var touche: String = scene.reglages.nom_entree(liaison)
		var fin := " POUR PASSER."
		var l := Traits.largeur_touche(liaison, touche)
		var x := 1898.0 - Traits.largeur(police, fin, 20)
		Traits.ecrire(self, police, Vector2(x, 1048), fin, 20, Color.WHITE)
		Traits.touche(self, Vector2(x - l * 0.5 - 4.0, 1041), liaison, touche)
		Traits.ecrire(self, police, Vector2(x - l - 12.0, 1048), "APPUYEZ SUR", 20, Color.WHITE, 1.0)
	# Le buteur apparaît un peu après le début, comme dans Rocket League.
	var a := smoothstep(0.30, 0.62, t)
	if a <= 0.0:
		return
	var b: Dictionary = partie.but_marque
	var c := CAMPS[b.camp]
	var clair := VIFS[b.camp]
	var auteur: String = partie.nom_de(b.place) if b.place >= 0 else "Les %s" % NOMS[b.camp].to_lower()
	Traits.lueur(self, Traits.BOUTON, Vector2(1001, 852), "VOTRE BUT" if b.place == 0 else "BUT DE", 27, Color(clair, a), c, 0.5, 0.10, 16)
	var sombre := Color(c.darkened(0.55), 0.94 * a)
	var vif := Color(c.darkened(0.12), 0.94 * a)
	draw_polygon([Vector2(812, 862), Vector2(1190, 862), Vector2(1190, 938), Vector2(812, 938)], [sombre, vif, vif, sombre])
	draw_colored_polygon([Vector2(1110, 862), Vector2(1140, 862), Vector2(1095, 938), Vector2(1065, 938)], Color(1, 1, 1, 0.07 * a))
	draw_colored_polygon([Vector2(1152, 862), Vector2(1168, 862), Vector2(1123, 938), Vector2(1107, 938)], Color(1, 1, 1, 0.07 * a))
	Traits.ecrire(self, Traits.BOUTON, Vector2(830, 913), auteur, Traits.ajuster(Traits.BOUTON, auteur, 37, 340), Color(1, 1, 1, a))
	draw_rect(Rect2(718, 854, 92, 92), Color(0.93, 0.94, 0.97, a))
	draw_rect(Rect2(724, 860, 80, 80), Color(c.darkened(0.45), a))
	icone(self, &"but", Vector2(764, 900), 27, Color(clair, a))
	for coin in [Vector2(718, 854), Vector2(810, 854), Vector2(718, 946), Vector2(810, 946)]:
		draw_circle(coin, 5, Color(0.93, 0.94, 0.97, a), true, -1, true)
	# Heure du but et vitesse du ballon, sur un fond qui les détache d'une explosion.
	var ombre := Color(c.darkened(0.88), 0.66 * a)
	var bas := 1040.0 if b.passeur >= 0 else 998.0
	draw_polygon([Vector2(720, 946), Vector2(850, 946), Vector2(850, bas), Vector2(720, bas)], [Color(ombre, 0), ombre, ombre, Color(ombre, 0)])
	draw_rect(Rect2(850, 946, 300, bas - 946), ombre)
	draw_polygon([Vector2(1150, 946), Vector2(1280, 946), Vector2(1280, bas), Vector2(1150, bas)], [ombre, Color(ombre, 0), Color(ombre, 0), ombre])
	var imperial: bool = scene.reglages.divers["imperial"]
	var vitesse := "%d" % roundi(b.vitesse * (2.23694 if imperial else 3.6))
	var teinte := Color(clair, a)
	_chrono(Vector2(873, 975), 15, teinte)
	Traits.lueur(self, Traits.BOUTON, Vector2(897, 987), b.horloge, 33, teinte, c, 0.0, 0.08, 14)
	icone(self, &"tir", Vector2(1034, 975), 18, teinte)
	Traits.lueur(self, Traits.BOUTON, Vector2(1062, 987), vitesse, 33, teinte, c, 0.0, 0.08, 14)
	Traits.ecrire(self, Traits.BOUTON, Vector2(1068 + Traits.largeur(Traits.BOUTON, vitesse, 33), 987), "MI/H" if imperial else "KM/H", 21, teinte)
	if b.passeur >= 0:
		Traits.lueur(self, Traits.BOUTON, Vector2(960, 1030), "VOTRE PASSE" if b.passeur == 0 else "PASSE DE %s" % partie.nom_de(b.passeur).to_upper(), 23, teinte, c, 0.5, 0.08, 12)


func _chrono(p: Vector2, r: float, c: Color) -> void:
	draw_circle(p, r, c, true, -1, true)
	draw_rect(Rect2(p + Vector2(-r * 0.30, -r * 1.42), Vector2(r * 0.6, r * 0.30)), c)
	draw_polyline([p + Vector2(0, -r * 0.62), p, p + Vector2(r * 0.42, r * 0.30)], Color(0.05, 0.08, 0.16, c.a), r * 0.2, true)


## Petits dessins des actions, au trait. r : rayon.
static func icone(ci: CanvasItem, cle: StringName, p: Vector2, r: float, c: Color) -> void:
	var gras := maxf(1.6, r * 0.10)
	match cle:
		&"tir", &"lointain":
			# Ballon lancé, avec sa traînée.
			var b := p + Vector2(r * 0.25, -r * 0.18)
			_ballon(ci, b, r * 0.62, c, gras)
			for k in 3:
				var d := Vector2(-0.80, 0.60).rotated((k - 1) * 0.42)
				ci.draw_line(b + d * r * 0.72, b + d * r * (1.35 if k == 1 else 1.12), c, gras * 1.4, true)
		&"but", &"prolongation", &"triple", &"aerien", &"arriere", &"bicyclette", &"tortue":
			# Ballon dans la cage.
			ci.draw_polyline([p + Vector2(-r, r * 0.80), p + Vector2(-r, -r * 0.75), p + Vector2(r, -r * 0.75), p + Vector2(r, r * 0.80)], c, gras * 1.7, true)
			for k in [-0.5, 0.0, 0.5]:
				ci.draw_line(p + Vector2(k * r, -r * 0.72), p + Vector2(k * r * 0.86, -r * 0.34), Color(c, c.a * 0.6), gras * 0.8, true)
			_ballon(ci, p + Vector2(0, r * 0.28), r * 0.52, c, gras)
		&"arret", &"arret_exceptionnel", &"sauveur":
			# Écu, avec une étoile pour l'arrêt exceptionnel.
			ci.draw_polyline([p + Vector2(0, -r), p + Vector2(r * 0.80, -r * 0.66), p + Vector2(r * 0.72, r * 0.25), p + Vector2(0, r), p + Vector2(-r * 0.72, r * 0.25),
				p + Vector2(-r * 0.80, -r * 0.66), p + Vector2(0, -r), p + Vector2(r * 0.80, -r * 0.66)], c, gras * 1.5, true)
			if cle == &"arret":
				_ballon(ci, p + Vector2(0, -r * 0.06), r * 0.42, c, gras)
			else:
				_etoile(ci, p + Vector2(0, -r * 0.06), r * 0.46, c)
		&"passe", &"meneur", &"centre", &"degagement":
			ci.draw_polyline([p + Vector2(-r, r * 0.55), p + Vector2(-r * 0.2, -r * 0.35), p + Vector2(r * 0.62, -r * 0.35)], c, gras * 1.7, true)
			ci.draw_colored_polygon([p + Vector2(r * 0.52, -r * 0.78), p + Vector2(r, -r * 0.35), p + Vector2(r * 0.52, r * 0.08)], c)
			_ballon(ci, p + Vector2(r * 0.36, r * 0.56), r * 0.34, c, gras)
		&"demolition", &"extermination":
			var points := PackedVector2Array()
			for k in 16:
				points.append(p + Vector2.from_angle(TAU * k / 16.0) * r * (1.0 if k % 2 == 0 else 0.55))
			points.append(points[0])
			points.append(points[1])
			ci.draw_polyline(points, c, gras * 1.4, true)
			ci.draw_circle(p, r * 0.24, c, true, -1, true)
		_:
			_etoile(ci, p, r * 0.9, c)


## Ballon cousu : un pentagone au centre, cinq coutures qui se séparent et cinq pièces coupées par le bord.
static func _ballon(ci: CanvasItem, p: Vector2, r: float, c: Color, gras: float) -> void:
	ci.draw_circle(p, r, Color(c, c.a * 0.22), true, -1.0, true)
	ci.draw_arc(p, r, 0, TAU, 40, c, gras * 1.2, true)
	var penta := PackedVector2Array()
	for k in 5:
		var d := Vector2.from_angle(-PI * 0.5 + TAU * k / 5.0)
		penta.append(p + d * r * 0.36)
		var a := p + d.rotated(-0.30) * r * 0.97
		var b := p + d.rotated(0.30) * r * 0.97
		ci.draw_colored_polygon([a, p + d.rotated(-0.20) * r * 0.76, p + d.rotated(0.20) * r * 0.76, b, p + d * r], c)
		ci.draw_line(p + d * r * 0.34, p + d * r * 0.74, c, gras * 0.7, true)
	ci.draw_colored_polygon(penta, c)


static func _etoile(ci: CanvasItem, p: Vector2, r: float, c: Color) -> void:
	var points := PackedVector2Array()
	for k in 10:
		points.append(p + Vector2.from_angle(-PI * 0.5 + TAU * k / 10.0) * r * (1.0 if k % 2 == 0 else 0.44))
	ci.draw_colored_polygon(points, c)
