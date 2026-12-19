extends Control
## Accueil de l'arène : menu principal, choix du mode et garage, dessinés au format 1920 × 1080.
## La voiture posée sur la pelouse est celle du joueur ; les choix s'y voient tout de suite.
## Dessin au format 1920 × 1080, réduit à l'écran du jeu comme menu_arene.gd.
const Garage := preload("res://arene/garage.gd")
const Traits := preload("res://arene/traits.gd")
const Partie := preload("res://arene/partie.gd")
const IMAGES := {"libre": preload("res://arene/accueil/jeu_libre.jpg"), "bots": preload("res://arene/accueil/bots.jpg")}

const ONGLETS := [["sticker", "STICKER"], ["peinture", "PEINTURE"], ["turbo", "TURBO"]]
const PANNEAU := Rect2(22, 67, 626, 748)
const GRILLE := Vector2(38, 246)
const TUILE := Vector2(135, 156)
const PAS_TUILE := Vector2(144, 165)
const CASE := 43.0
const NUANCIERS := [Vector2(77, 296), Vector2(77, 572)]
const FOND := [[0.0, Color("2f4a80")], [0.12, Color("2a4276")], [0.35, Color("22325c")], [0.62, Color("151c37")], [1.0, Color("090817")]]
const BORD := Color("4b7f9f")
const BLEU := Color("57b7fb")
const CLAIR := Color("eef4fb")
const PALE := Color("8f9cc0")

## « menu », « jouer » ou « garage ».
var etat := "menu"
var actif := false
var onglet := "sticker"
var _choix := 0
var _retours := {"menu": 0, "jouer": 0}
var _apercu := {}              # choix survolé, pas encore équipé
var _cap := 0.0
var _hauteur := 0.0
var _cap_vu := 0.0
var _hauteur_vue := 0.0
var _decalage := 0.0
var _recul := 3.0
var _temps := 0.0
var _direction := ""
var _repetition := 0.0
var _muet := true
var _glisse := false
var _vignettes: Array[ColorRect] = []
var _dessus := Control.new()


func _ready() -> void:
	visible = false
	size = Vector2(1920, 1080)
	scale = Vector2.ONE * Traits.ECHELLE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for i in Garage.STICKERS.size():
		var v := ColorRect.new()
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://arene/vignette.gdshader")
		mat.set_shader_parameter("sticker_id", i)
		v.material = mat
		v.position = _rect_tuile(i).position + Vector2(3, 3)
		v.size = TUILE - Vector2(6, 6)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_vignettes.append(v)
		add_child(v)
	_dessus.size = size
	_dessus.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dessus.draw.connect(_dessiner_dessus)
	add_child(_dessus)


## Affiche un écran de l'accueil. La voiture doit déjà être posée (voir arene.gd › ouvrir_accueil).
func ouvrir(nouvel_etat := "menu") -> void:
	if not actif:
		_cap = _cap_voulu(nouvel_etat)
		_hauteur = 0.20
		_cap_vu = _cap
		_hauteur_vue = _hauteur
		_decalage = _decalage_voulu(nouvel_etat)
	elif etat != nouvel_etat:
		_cap = _cap_voulu(nouvel_etat)
		_hauteur = 0.20
	actif = true
	visible = true
	etat = nouvel_etat
	_muet = true
	_glisse = false
	if etat == "garage":
		_ouvrir_onglet(onglet)
	else:
		_choix = _retours[etat]
		_apercu = {}
		get_parent().decor.demontrer_turbo(get_parent().sim, false)
		get_parent().decor.habiller(_perso())
	modulate.a = 0.0
	_rafraichir()


func fermer() -> void:
	if not actif:
		return
	actif = false
	visible = false
	_apercu = {}
	get_parent().decor.habiller(_perso())
	get_parent().decor.demontrer_turbo(get_parent().sim, false)


## Une page de menu_arene.gd ouverte d'ici se referme.
func revenir(depuis: String) -> void:
	get_parent().menu.fermer()
	ouvrir("jouer" if depuis == "match" else "menu")


func _perso() -> Dictionary:
	return get_parent().reglages.garage


func _rafraichir() -> void:
	for v in _vignettes:
		v.visible = etat == "garage" and onglet == "sticker"
	queue_redraw()
	_dessus.queue_redraw()


# --- Contenu -----------------------------------------------------------------

func _entrees() -> Array:
	var scene := get_parent()
	if etat == "menu":
		return [["JOUER", ouvrir.bind("jouer")], ["GARAGE", ouvrir.bind("garage")],
			["PARAMÈTRES", _page.bind("entrainement")], ["QUITTER", scene.quitter]]
	if etat == "jouer":
		return [["JEU LIBRE", scene.jeu_libre], ["CONTRE LES BOTS", _page.bind("match")]]
	return []


func _page(nom: String) -> void:
	visible = false
	get_parent().menu.ouvrir(nom)


func _ouvrir_onglet(nom: String) -> void:
	onglet = nom
	_apercu = {}
	_choix = _rang_equipe()
	_cap = _cap_voulu("garage")
	get_parent().decor.habiller(_perso())
	get_parent().decor.demontrer_turbo(get_parent().sim, onglet == "turbo")
	_colorer_vignettes()
	_rafraichir()


func _changer_onglet(sens: int) -> void:
	for i in ONGLETS.size():
		if ONGLETS[i][0] == onglet:
			Audio.ui_survol()
			_ouvrir_onglet(ONGLETS[posmod(i + sens, ONGLETS.size())][0])
			return


func _colorer_vignettes() -> void:
	var p := _perso()
	for v in _vignettes:
		v.material.set_shader_parameter("principal", Color(p["principal"]))
		v.material.set_shader_parameter("accent", Color(p["accent"]))


func _nombre() -> int:
	if etat != "garage":
		return _entrees().size()
	match onglet:
		"sticker": return Garage.STICKERS.size()
		"turbo": return Garage.TURBOS.size()
	return Garage.COLONNES * Garage.RANGS * 2


func _rang_equipe() -> int:
	if onglet != "peinture":
		return int(_perso()[onglet])
	return maxi(_rang_couleur(0), 0)


## Case de la palette où se trouve la couleur équipée, -1 si elle n'y est pas.
func _rang_couleur(nuancier: int) -> int:
	var voulu := Color(_perso()["principal" if nuancier == 0 else "accent"])
	for i in Garage.COLONNES * Garage.RANGS:
		if Garage.teinte(i % Garage.COLONNES, i / Garage.COLONNES).to_html(false) == voulu.to_html(false):
			return i + nuancier * Garage.COLONNES * Garage.RANGS
	return -1


func _choix_en_perso(i: int) -> Dictionary:
	var p := _perso().duplicate()
	if onglet == "peinture":
		var n := Garage.COLONNES * Garage.RANGS
		p["principal" if i < n else "accent"] = Garage.teinte(i % Garage.COLONNES, (i % n) / Garage.COLONNES).to_html(false)
	else:
		p[onglet] = i
	return p


func _selectionner(i: int) -> void:
	if i == _choix and (etat != "garage" or not _apercu.is_empty()):
		return
	if i != _choix:
		Audio.ui_survol()
	_choix = i
	if etat == "garage":
		_apercu = _choix_en_perso(i)
		get_parent().decor.habiller(_apercu)
	else:
		_retours[etat] = i
	_rafraichir()


func _valider() -> void:
	Audio.ui_valider()
	if etat != "garage":
		_entrees()[_choix][1].call()
		return
	_equiper(_choix_en_perso(_choix))


func _equiper(perso: Dictionary) -> void:
	var reglages: RefCounted = get_parent().reglages
	reglages.garage = Garage.valider(perso)
	reglages.sauvegarder()
	_apercu = {}
	get_parent().decor.habiller(reglages.garage)
	_colorer_vignettes()
	_rafraichir()


## Remet l'onglet ouvert comme à l'origine.
func _par_defaut() -> void:
	Audio.ui_valider()
	var p := _perso().duplicate()
	for cle in (["principal", "accent"] if onglet == "peinture" else [onglet]):
		p[cle] = Garage.DEFAUT[cle]
	_equiper(p)
	_choix = _rang_equipe()
	_rafraichir()


func _au_hasard() -> void:
	Audio.ui_valider()
	_equiper(Garage.hasard())
	_choix = _rang_equipe()
	_rafraichir()


func _retour() -> void:
	if etat == "menu":
		return
	Audio.ui_retour()
	ouvrir("menu")


# --- Navigation --------------------------------------------------------------

func _aller(direction: String) -> void:
	var dx := int(direction == "droite") - int(direction == "gauche")
	var dy := int(direction == "bas") - int(direction == "haut")
	if etat == "menu":
		if dy != 0:
			_selectionner(posmod(_choix + dy, _nombre()))
		return
	if etat == "jouer":
		if dx != 0:
			_selectionner(posmod(_choix + dx, _nombre()))
		return
	var colonnes := Garage.COLONNES if onglet == "peinture" else 4
	var x := posmod(_choix % colonnes + dx, colonnes)
	var y := posmod(_choix / colonnes + dy, _nombre() / colonnes)
	_selectionner(y * colonnes + x)


func _process(delta: float) -> void:
	if not actif:
		return
	_temps += delta
	if visible:
		if modulate.a < 1.0:
			modulate.a = minf(1.0, modulate.a + delta / 0.15)
		_naviguer(delta)
	_filmer(delta)


func _naviguer(delta: float) -> void:
	var tenue := ""
	for d in [["haut", "ui_up"], ["bas", "ui_down"], ["gauche", "ui_left"], ["droite", "ui_right"]]:
		if Input.is_action_pressed(d[1]):
			tenue = d[0]
			break
	if tenue == "":
		_muet = false
		_direction = ""
	elif not _muet:
		_repetition -= delta
		if tenue != _direction or _repetition <= 0.0:
			_repetition = 0.38 if tenue != _direction else 0.09
			_direction = tenue
			_aller(tenue)


func gerer_entree(e: InputEvent) -> bool:
	if not visible:
		return false
	if e is InputEventMouse:
		_souris(e)
		return true
	var garage := etat == "garage"
	if e is InputEventKey and e.pressed:
		match e.physical_keycode:
			KEY_ESCAPE:
				_retour()
				return true
			KEY_TAB:
				if garage:
					_changer_onglet(-1 if e.shift_pressed else 1)
				return true
			KEY_X:
				if garage:
					_par_defaut()
				return true
			KEY_C:
				if garage:
					_au_hasard()
				return true
	if e is InputEventJoypadButton and e.pressed:
		match e.button_index:
			JOY_BUTTON_B:
				_retour()
				return true
			JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER:
				if garage:
					_changer_onglet(-1 if e.button_index == JOY_BUTTON_LEFT_SHOULDER else 1)
				return true
			JOY_BUTTON_X:
				if garage:
					_par_defaut()
				return true
			JOY_BUTTON_Y:
				if garage:
					_au_hasard()
				return true
	if e.is_action_pressed("ui_accept") or (e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_A):
		_valider()
	return true


func _souris(e: InputEventMouse) -> void:
	var p: Vector2 = e.position / Traits.ECHELLE
	if e is InputEventMouseMotion:
		if _glisse:
			_tourner(Vector2(-e.relative.x, e.relative.y) * 0.010)
		elif e.relative != Vector2.ZERO:
			var i := _element_sous(p)
			if i >= 0:
				_selectionner(i)
		return
	if not e.pressed:
		_glisse = false
		return
	if e.button_index == MOUSE_BUTTON_RIGHT:
		_retour()
	elif e.button_index == MOUSE_BUTTON_LEFT:
		var i := _element_sous(p)
		if i >= 0:
			_selectionner(i)
			_valider()
			return
		if etat == "garage":
			for k in ONGLETS.size():
				if _rect_onglet(k).has_point(p):
					Audio.ui_valider()
					_ouvrir_onglet(ONGLETS[k][0])
					return
		var pied := _pied()
		for k in pied.size():
			if pied[k][4].is_valid() and pied[k][3].has_point(p):
				pied[k][4].call()
				return
		_glisse = etat != "jouer" and not (etat == "garage" and PANNEAU.has_point(p))


func _element_sous(p: Vector2) -> int:
	for i in _nombre():
		if _rect_element(i).has_point(p):
			return i
	return -1


# --- Caméra ------------------------------------------------------------------

func _cap_voulu(pour: String) -> float:
	return 1.02 if pour == "garage" and onglet == "turbo" else 0.62


## Part de l'écran dont la voiture s'écarte du centre, pour laisser la place au panneau.
func _decalage_voulu(pour: String) -> float:
	return 0.34 if pour == "garage" else (0.16 if pour == "menu" else 0.0)


func _tourner(angle: Vector2) -> void:
	_cap = wrapf(_cap + angle.x, -PI, PI)
	_hauteur = clampf(_hauteur + angle.y, 0.02, 1.25)


func _filmer(delta: float) -> void:
	var scene := get_parent()
	if visible and not Jeu.commandes_simulees and not Input.get_connected_joypads().is_empty():
		var id := Input.get_connected_joypads()[0]
		var stick: Vector2 = scene._pivot_manette(Vector2(Input.get_joy_axis(id, JOY_AXIS_RIGHT_X), Input.get_joy_axis(id, JOY_AXIS_RIGHT_Y)))
		_tourner(Vector2(-stick.x, stick.y) * 2.6 * delta)
	var lissage := 1.0 - exp(-9.0 * delta)
	_cap_vu = wrapf(_cap_vu + angle_difference(_cap_vu, _cap) * lissage, -PI, PI)
	_hauteur_vue = lerpf(_hauteur_vue, _hauteur, lissage)
	_decalage = lerpf(_decalage, _decalage_voulu(etat), lissage)
	_recul = lerpf(_recul, 3.15 if etat == "garage" and onglet == "turbo" else 2.75, lissage)
	var pose := Transform3D(scene.sim.axes, scene.sim.position)
	scene.decor.placer(scene.sim, pose, Transform3D(scene.sim.rotation_ballon, scene.sim.ballon), _temps, 0.32, delta, 0.0)
	var camera: Camera3D = scene.camera
	var centre: Vector3 = scene.decor.auto.position + Vector3(0, -0.04, 0)
	# Angle compté depuis le nez de la voiture.
	var axe: Vector3 = (-pose.basis.z).rotated(Vector3.UP, _cap_vu)
	var bras := (axe * cos(_hauteur_vue) + Vector3.UP * sin(_hauteur_vue)) * _recul
	camera.fov = 34.0
	camera.position = centre + bras
	camera.look_at(centre)
	# Décaler l'image plutôt que la visée garde la voiture droite.
	var demi := tan(deg_to_rad(camera.fov * 0.5)) * _recul * 16.0 / 9.0
	camera.position -= camera.basis.x * demi * _decalage


# --- Emplacements ------------------------------------------------------------

func _rect_element(i: int) -> Rect2:
	match etat:
		"menu": return Rect2(34, 360 + i * 53.0, 342, 47)
		"jouer": return Rect2(330 + i * 650.0, 330, 610, 400)
	if onglet == "peinture":
		var n := Garage.COLONNES * Garage.RANGS
		var origine: Vector2 = NUANCIERS[i / n]
		return Rect2(origine + Vector2(i % Garage.COLONNES, (i % n) / Garage.COLONNES) * CASE, Vector2.ONE * CASE)
	return _rect_tuile(i)


func _rect_tuile(i: int) -> Rect2:
	return Rect2(GRILLE + Vector2(i % 4, i / 4) * PAS_TUILE, TUILE)


func _rect_onglet(k: int) -> Rect2:
	return Rect2(82 + k * 169.0, 74, 163, 56)


## Actions du bas : [liaison, touche, texte, zone, action].
func _pied() -> Array:
	var m: bool = get_parent().manette
	var actions := []
	if etat != "menu":
		actions.append([{"t": "joy_btn", "b": JOY_BUTTON_B} if m else {}, "B" if m else "Échap", "RETOUR", _retour])
	if etat == "garage":
		actions.append([{"t": "joy_btn", "b": JOY_BUTTON_A} if m else {}, "A" if m else "Entrée", "ÉQUIPER", _valider])
		actions.append([{"t": "joy_btn", "b": JOY_BUTTON_X} if m else {}, "X", "PAR DÉFAUT", _par_defaut])
		actions.append([{"t": "joy_btn", "b": JOY_BUTTON_Y} if m else {}, "Y" if m else "C", "AU HASARD", _au_hasard])
		actions.append([{}, "Stick D" if m else "Glisser", "TOURNER LA VOITURE", Callable()])
	var x := 44.0
	var places := []
	for a in actions:
		var l := Traits.largeur_touche(a[0], a[1]) + 11.0 + Traits.largeur(Traits.texte_police(), a[2], 19)
		places.append([a[0], a[1], a[2], Rect2(x, 836, l, 46), a[3]])
		x += l + 34.0
	return places


# --- Dessin ------------------------------------------------------------------

func _draw() -> void:
	match etat:
		"menu": _dessiner_menu()
		"jouer": _dessiner_jouer()
		"garage": _dessiner_panneau()


func _barre(r: Rect2, texte: String, choisie: bool) -> void:
	var forme := Traits.incline(r, 9.0)
	if choisie:
		for k in 3:
			Traits.contour(self, Traits.incline(r.grow(1.5 + k * 1.5), 9.0), Color(Color("7cc8ff"), 0.22 - k * 0.06), 3.0)
		draw_polygon(forme, [Color("b4dde9"), Color("b4dde9"), Color("d4e6eb"), Color("d4e6eb")])
	else:
		draw_polygon(forme, [Color(0.02, 0.03, 0.05, 0.93), Color(0.02, 0.03, 0.05, 0.93), Color(0.07, 0.09, 0.13, 0.93), Color(0.07, 0.09, 0.13, 0.93)])
	Traits.contour(self, forme, Color("e4ffff") if choisie else Color(1, 1, 1, 0.16), 1.6)
	Traits.ecrire(self, Traits.BOUTON, Vector2(r.position.x + 24, r.get_center().y + 9.5), texte, 27, Color("155e76") if choisie else CLAIR)


func _titre(texte: String, p: Vector2, taille: int, alignement := 0.0) -> void:
	var l := Traits.largeur(Traits.TITRE, texte, taille)
	for epaisseur in [20, 12]:
		draw_string_outline(Traits.TITRE, p - Vector2(l * alignement, 0), texte, HORIZONTAL_ALIGNMENT_LEFT, -1, taille, epaisseur,
			Color(Color("3f9be0"), 0.13), TextServer.JUSTIFICATION_NONE, TextServer.DIRECTION_AUTO, TextServer.ORIENTATION_HORIZONTAL, Traits.nettete(self))
	Traits.ecrire(self, Traits.TITRE, p, texte, taille, Color("d3f6ff"), alignement)


func _dessiner_menu() -> void:
	draw_polygon([Vector2(0, 0), Vector2(760, 0), Vector2(760, 1080), Vector2(0, 1080)],
		[Color(0.01, 0.02, 0.06, 0.62), Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0.01, 0.02, 0.06, 0.62)])
	_titre("L'ARÈNE", Vector2(40, 238), 46)
	Traits.ecrire(self, Traits.BOUTON, Vector2(37, 318), "TURBO", 92, Color("ffbf64"))
	var entrees := _entrees()
	for i in entrees.size():
		_barre(_rect_element(i), entrees[i][0], i == _choix)


func _dessiner_jouer() -> void:
	draw_rect(Rect2(0, 0, 1920, 1080), Color(0.01, 0.01, 0.03, 0.74))
	Traits.ecrire(self, Traits.BOUTON, Vector2(60, 235), "JOUER", 210, Color(1, 1, 1, 0.06))
	var d: Dictionary = get_parent().reglages.divers
	var niveau := ""
	for n in Partie.NIVEAUX:
		if n[0] == float(d["niveau_bots"]):
			niveau = n[1]
	var textes := [["JEU LIBRE", "Ballon, turbo et placements à volonté, sans chrono."],
		["CONTRE LES BOTS", "%d contre %d, niveau %s. Réglages sur la page suivante." % [d["format"], d["format"], niveau]]]
	for i in 2:
		var r := _rect_element(i)
		var choisie := i == _choix
		var image: Texture2D = IMAGES["libre" if i == 0 else "bots"]
		draw_texture_rect(image, r, false, Color.WHITE if choisie else Color(0.62, 0.66, 0.74))
		var bas := Rect2(r.position + Vector2(0, r.size.y - 150), Vector2(r.size.x, 150))
		draw_polygon(Traits.cadre(bas), [Color(0, 0.02, 0.06, 0), Color(0, 0.02, 0.06, 0), Color(0, 0.02, 0.06, 0.94), Color(0, 0.02, 0.06, 0.94)])
		Traits.ecrire(self, Traits.BOUTON, r.position + Vector2(24, r.size.y - 54), textes[i][0], 46, Color.WHITE)
		var taille := Traits.ajuster(Traits.texte_police(), textes[i][1], 21, r.size.x - 48)
		Traits.ecrire(self, Traits.texte_police(), r.position + Vector2(25, r.size.y - 21), textes[i][1], taille, Color("b9cfe6"))
		_cadre_choix(self, r, choisie)


func _cadre_choix(ci: CanvasItem, r: Rect2, choisie: bool) -> void:
	if choisie:
		for k in 4:
			Traits.contour(ci, Traits.cadre(r.grow(2.5 + k * 2.0)), Color(Color("7ccfff"), 0.30 - k * 0.07), 3.0)
	Traits.contour(ci, Traits.cadre(r), Color.WHITE if choisie else Color(BORD, 0.75), 3.5 if choisie else 2.0)


func _dessiner_panneau() -> void:
	Traits.degrade(self, PANNEAU, FOND)
	Traits.contour(self, Traits.cadre(PANNEAU), Color("407396"), 2.0)
	for k in ONGLETS.size():
		var r := _rect_onglet(k)
		var ouvert: bool = ONGLETS[k][0] == onglet
		if ouvert:
			for j in 4:
				Traits.contour(self, Traits.cadre(r.grow(1.0 + j * 1.8)), Color(Color("7ccfff"), 0.24 - j * 0.05), 3.0)
		Traits.degrade(self, r, [[0.0, Color("c7f2fd") if ouvert else Color("1d4a69")], [1.0, Color("f2fdff") if ouvert else Color("265d80")]])
		var taille := Traits.ajuster(Traits.BOUTON, ONGLETS[k][1], 24, r.size.x - 22)
		Traits.ecrire(self, Traits.BOUTON, r.get_center() + Vector2(0, 8.5), ONGLETS[k][1], taille, Color("1c6a8c") if ouvert else CLAIR, 0.5)
	draw_rect(Rect2(PANNEAU.position.x, 131, PANNEAU.size.x, 3), Color("8fe0ff"))
	if get_parent().manette:
		Traits.gachette(self, Rect2(34, 89, 38, 27), "LB", true)
		Traits.gachette(self, Rect2(598, 89, 38, 27), "RB", false)
	else:
		Traits.capuchon(self, Vector2(617, 102), "Tab")
	_titre({"sticker": "STICKER", "peinture": "PEINTURE", "turbo": "ACCÉLÉRATION TURBO"}[onglet], Vector2(40, 190), 44)
	var sous: String = {"sticker": "%d MOTIFS" % Garage.STICKERS.size(), "turbo": "%d COULEURS" % Garage.TURBOS.size(),
		"peinture": "DEUX COULEURS POUR TOUS LES STICKERS"}[onglet]
	Traits.ecrire(self, Traits.BOUTON, Vector2(41, 224), sous, 19, BLEU)
	if onglet == "peinture":
		_dessiner_nuanciers()


func _dessiner_nuanciers() -> void:
	var n := Garage.COLONNES * Garage.RANGS
	for k in 2:
		var o: Vector2 = NUANCIERS[k]
		Traits.ecrire(self, Traits.BOUTON, o + Vector2(0, -15), "PRINCIPAL" if k == 0 else "ACCENT", 22, CLAIR)
		var actuelle := Color(_perso()["principal" if k == 0 else "accent"])
		var pastille := Rect2(o + Vector2(CASE * Garage.COLONNES - 96, -33), Vector2(96, 24))
		draw_rect(pastille, actuelle)
		Traits.contour(self, Traits.cadre(pastille), Color(1, 1, 1, 0.6), 1.6)
		for i in n:
			draw_rect(_rect_element(i + k * n).grow(-1.0), Garage.teinte(i % Garage.COLONNES, i / Garage.COLONNES))


func _dessiner_dessus() -> void:
	var ci := _dessus
	if etat == "garage":
		match onglet:
			"peinture":
				for k in 2:
					var rang := _rang_couleur(k)
					if rang >= 0:
						_coche(ci, _rect_element(rang).get_center(), 0.8)
				_cadre_choix(ci, _rect_element(_choix), true)
			"turbo": _dessiner_turbos(ci)
			"sticker":
				for i in Garage.STICKERS.size():
					_etiquette_tuile(ci, i, Garage.STICKERS[i][0])
		_dessiner_fiche(ci)
	var pied := _pied()
	if pied.is_empty():
		return
	if etat == "garage":
		var fin: Rect2 = pied[-1][3]
		ci.draw_rect(Rect2(22, 836, fin.end.x, 46), Color(0.02, 0.03, 0.07, 0.88))
	for a in pied:
		var l := Traits.largeur_touche(a[0], a[1])
		Traits.touche(ci, Vector2(a[3].position.x + l * 0.5, 859), a[0], a[1])
		Traits.ecrire(ci, Traits.texte_police(), Vector2(a[3].end.x, 866), a[2], 19, Color("dfe8f6"), 1.0)


func _etiquette_tuile(ci: CanvasItem, i: int, nom: String) -> void:
	var r := _rect_tuile(i)
	var bas := Rect2(r.position + Vector2(3, r.size.y - 60), Vector2(r.size.x - 6, 57))
	ci.draw_polygon(Traits.cadre(bas), [Color(0.01, 0.02, 0.05, 0), Color(0.01, 0.02, 0.05, 0), Color(0.01, 0.02, 0.05, 0.96), Color(0.01, 0.02, 0.05, 0.96)])
	var taille := Traits.ajuster(Traits.texte_police(), nom, 20, r.size.x - 14)
	Traits.ecrire(ci, Traits.texte_police(), Vector2(r.get_center().x, r.end.y - 14), nom, taille, CLAIR, 0.5)
	if int(_perso()[onglet]) == i:
		_coche(ci, r.position + Vector2(r.size.x - 25, 24), 1.0)
	_cadre_choix(ci, r, i == _choix)


func _coche(ci: CanvasItem, p: Vector2, echelle: float) -> void:
	var trait_ := PackedVector2Array([p + Vector2(-9, 0) * echelle, p + Vector2(-3, 7) * echelle, p + Vector2(10, -8) * echelle])
	ci.draw_polyline(trait_, Color(0, 0.04, 0.08, 0.85), 9.0 * echelle, true)
	ci.draw_polyline(trait_, Color("e6ffff"), 4.5 * echelle, true)


func _dessiner_turbos(ci: CanvasItem) -> void:
	for i in Garage.TURBOS.size():
		var r := _rect_tuile(i)
		ci.draw_rect(r, Color("0b1122"))
		# Deux jets de bouffées, de la tuyère (en bas à gauche) vers le haut.
		for k in 22:
			var t := k / 21.0
			var c := Garage.couleur_turbo(i) if Garage.TURBOS[i][1] != "" else Color.from_hsv(t, 0.8, 1.0)
			var p := r.position + Vector2(22 + 84 * t, 108 - 74 * t) + Vector2(sin(k * 2.4), cos(k * 3.1)) * (3.0 + 7.0 * t)
			ci.draw_circle(p, 8.0 + 13.0 * t, Color(c, 0.30 * (1.0 - t * 0.75)), true, -1.0, true)
			ci.draw_circle(p, 4.0 + 3.0 * t, Color(c.lerp(Color.WHITE, 0.6), 0.34 * (1.0 - t)), true, -1.0, true)
		_etiquette_tuile(ci, i, Garage.TURBOS[i][0])


## Carte à droite du panneau, comme dans le jeu de référence.
func _dessiner_fiche(ci: CanvasItem) -> void:
	var nom := ""
	var famille := ""
	var texte := ""
	var equipe := int(_perso()[onglet]) == _choix if onglet != "peinture" else false
	match onglet:
		"sticker":
			nom = Garage.STICKERS[_choix][0]
			famille = Garage.STICKERS[_choix][1]
			texte = Garage.STICKERS[_choix][2]
		"turbo":
			nom = Garage.TURBOS[_choix][0]
			famille = "Accélération turbo"
			texte = "Colore les flammes, leur lueur au sol et les traînées des roues."
		"peinture":
			var premier := _choix < Garage.COLONNES * Garage.RANGS
			nom = "Couleur principale" if premier else "Couleur d'accent"
			famille = "Peinture"
			texte = "Le fond de la carrosserie." if premier else "Les motifs du sticker."
			equipe = _choix in [_rang_couleur(0), _rang_couleur(1)]
	var lignes := _couper(texte, 19, 284.0)
	var r := Rect2(666, 72, 320, 132 + lignes.size() * 26)
	Traits.degrade(ci, r, [[0.0, Color(0.10, 0.17, 0.30, 0.95)], [1.0, Color(0.03, 0.04, 0.09, 0.95)]])
	Traits.contour(ci, Traits.cadre(r), Color("407396"), 2.0)
	Traits.ecrire(ci, Traits.TITRE, r.position + Vector2(17, 41), nom.to_upper(), Traits.ajuster(Traits.TITRE, nom.to_upper(), 33, 286), Color.WHITE)
	Traits.ecrire(ci, Traits.texte_police(), r.position + Vector2(18, 69), famille, 18, PALE)
	for i in lignes.size():
		Traits.ecrire(ci, Traits.texte_police(), r.position + Vector2(18, 101 + i * 26), lignes[i], 19, CLAIR)
	Traits.ecrire(ci, Traits.texte_police(), Vector2(r.position.x + 18, r.end.y - 14), "Équipé" if equipe else "Aperçu, à équiper pour le garder", 17,
		Color("7dffb4") if equipe else Color("ffcf6b"))


func _couper(texte: String, taille: int, maximum: float) -> PackedStringArray:
	var lignes := PackedStringArray([""])
	for mot in texte.split(" ", false):
		var essai := mot if lignes[-1] == "" else lignes[-1] + " " + mot
		if lignes[-1] != "" and Traits.largeur(Traits.texte_police(), essai, taille) > maximum:
			lignes.append(mot)
		else:
			lignes[-1] = essai
	return lignes
