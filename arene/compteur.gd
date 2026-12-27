extends Control
## Jauge de turbo, vitesse, rappel de la caméra du ballon et aide du jeu libre, au format 1920 × 1080.
const Traits := preload("res://arene/traits.gd")
const Chiffres := preload("res://arene/chiffres.gd")
const AIDES := [
	["replacer", "Réinitialiser le ballon"],
	["devant", "S'emparer du ballon"],
	["capot", "Commencer à dribbler"],
	["passe", "Passer le ballon"],
	["air", "Lancer le ballon"],
]
const CENTRE := Vector2(1752, 905) ## relevé sur les vidéos, comme les barres et la caméra du ballon
const CLAIR := Color("ecf5ff")
const JAUNE := Color("fff08c")
const OR := Color("ffc04a")
const BRAISE := Color("e8741c")
const ROUGE := Color("ff6a4d")
const ECLAT := 0.34


var _affiche := []
var _montre := -1.0 # réserve affichée, qui rattrape la vraie après une prise
var _reelle := 0.0
var _eclat := 9.0 # secondes depuis la dernière prise


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Après une remise en place, la jauge repart sans grimper ni briller.
func recaler() -> void:
	_montre = -1.0
	_eclat = 9.0


## Ne redessine que si une valeur affichée a changé.
func actualiser(delta: float) -> void:
	var scene := get_parent()
	var sim: RefCounted = scene.sim
	_suivre(sim, delta)
	var imperial: bool = scene.reglages.divers["imperial"]
	var etat := [roundi(sim.vitesse.length() * (2.23694 if imperial else 3.6)), imperial,
		roundi(_montre), sim.boost_infini, sim.supersonique, ceili(maxf(0.0, ECLAT - _eclat) * 60.0), scene.suivi,
		scene.rejeu.actif, scene.manette, scene.partie != null, scene.manque_place > 0, _cote_ballon(scene)]
	if etat != _affiche:
		_affiche = etat
		queue_redraw()


## Seule une recharge ramassée par la voiture du joueur fait monter sa réserve : le chiffre grimpe
## alors en 0,3 s et l'arc blanchit, comme dans Rocket League.
func _suivre(sim: RefCounted, delta: float) -> void:
	_eclat += delta
	if _montre < 0.0 or sim.boost_infini:
		_montre = sim.reserve
	elif sim.reserve > _reelle + 0.3:
		_eclat = 0.0
	_reelle = sim.reserve
	var reste := _reelle - _montre
	_montre = minf(_reelle, _montre + maxf(reste * (1.0 - exp(-delta / 0.085)), 20.0 * delta))


## Côté vers lequel se trouve le ballon hors champ en vue voiture, 0 s'il est visible.
func _cote_ballon(scene: Node) -> int:
	if scene.suivi:
		return 0
	var camera: Camera3D = scene.camera
	var centre: Vector3 = scene.decor.balle.position
	if camera.is_position_in_frustum(centre):
		return 0
	return 1 if (camera.global_transform.affine_inverse() * centre).x >= 0 else -1


func _draw() -> void:
	var scene := get_parent()
	if scene.pause or scene.rejeu.actif:
		return
	var sim: RefCounted = scene.sim
	var reglages: RefCounted = scene.reglages
	if reglages.divers["interface_masquee"]:
		return
	var col := "manette" if scene.manette else "clavier"
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * Traits.ECHELLE)
	_jauge(sim, scene.partie != null, bool(reglages.divers["imperial"]))
	if scene.suivi:
		_camera_ballon(reglages, col)
	var sens := _cote_ballon(scene)
	if sens != 0:
		# Le ballon est hors champ en vue voiture : une pointe sur le bord indique le côté.
		var p := Vector2(960 + sens * 900, 540)
		var pointe := PackedVector2Array([p + Vector2(sens * 26, 0), p + Vector2(-sens * 8, -24), p + Vector2(0, 0), p + Vector2(-sens * 8, 24)])
		Traits.contour(self, pointe, Color(BRAISE, 0.30), 10.0)
		draw_colored_polygon(pointe, OR)
	if scene.manque_place > 0:
		Traits.lueur(self, Traits.BOUTON, Vector2(960, 238), "PAS ASSEZ DE PLACE POUR LE BALLON", 32, CLAIR, Color(0.05, 0.04, 0.08), 0.5, 0.16, 14)
	if reglages.divers["aide_commandes"] and scene.partie == null:
		_rappel_commandes(reglages, col)
	draw_set_transform(Vector2.ZERO)


## Cinquante barres sur cinq secteurs, du bas vers le haut à droite. Elles s'allongent et passent de l'orange au blanc.
func _jauge(sim: RefCounted, en_match: bool, imperial: bool) -> void:
	var teinte := Color("a3adff") if en_match else Color.WHITE
	# Fond sombre qui se perd vers le bord, à peine teinté par la couleur du camp.
	for k in 16:
		draw_circle(CENTRE, 136.0 - k * 5.5, Color(0.015, 0.018, 0.040, 0.062), true, -1.0, true)
	for k in 5:
		draw_circle(CENTRE, 74.0 - k * 13.0, Color(Color("3b62e0") if en_match else Color("8a8a96"), 0.030), true, -1.0, true)
	var discret := Color(teinte.lerp(Color("8a93b8"), 0.4), 0.55)
	draw_arc(CENTRE, 84, PI * 0.5, PI * 1.75, 72, discret, 1.6, true)
	for i in 6:
		var dir := Vector2.from_angle(PI * 0.5 + PI * 0.25 * i)
		draw_line(CENTRE + dir * 84.0, CENTRE + dir * (104.0 + 4.0 * i), discret, 1.8, true)
	var charge := 100.0 if sim.boost_infini else _montre
	var eclat := 1.0 - smoothstep(0.14, ECLAT, _eclat)
	for i in 50:
		if charge < (i + 1) * 2.0 - 1.0:
			break
		var t := (i + 0.5) / 50.0
		var dir := Vector2.from_angle(PI * 0.5 + PI * 1.25 * t)
		var ext := 101.0 + 20.0 * t
		var c := Color("f8f6ff")
		if t < 0.4:
			c = Color("f3761c").lerp(Color("ffa01f"), t / 0.4)
		elif t < 0.8:
			c = Color("ffbd2c").lerp(Color("ffdb66"), (t - 0.4) / 0.4)
		c = c.lerp(Color.WHITE if _eclat < 0.09 else JAUNE, eclat)
		var a := dir.rotated(-0.034)
		var b := dir.rotated(0.034)
		draw_colored_polygon([CENTRE + a * 87.0, CENTRE + a * (ext + 4.0), CENTRE + b * (ext + 4.0), CENTRE + b * 87.0], Color(c, 0.16))
		a = dir.rotated(-0.025)
		b = dir.rotated(0.025)
		draw_colored_polygon([CENTRE + a * 90.0, CENTRE + a * ext, CENTRE + b * ext, CENTRE + b * 90.0], c)
	if charge >= 1.0:
		draw_arc(CENTRE, 85.5, PI * 0.5, PI * (0.5 + 0.0125 * charge), 72, Color(1, 1, 1, 0.95), 2.6, true)
	var valeur := "100" if sim.boost_infini else str(roundi(_montre))
	var taille := Vector2(57, 50) if valeur.length() < 3 else Vector2(37, 50)
	var y := CENTRE + Vector2(0, 4 if en_match else -8)
	Chiffres.ecrire(self, y + Vector2(6, 5), valeur, taille * 0.97, 9, 4.6, Color(teinte, 0.26))
	for k in 3:
		Chiffres.ecrire(self, y, valeur, taille, 9, 16.0 - k * 4.0, Color(teinte, 0.05))
	Chiffres.ecrire(self, y, valeur, taille, 9, 3.6, teinte)
	if not en_match:
		Traits.ecrire(self, Traits.BOUTON, CENTRE + Vector2(0, 50), "ILLIMITÉ" if sim.boost_infini else "TURBO", 21, Color(teinte, 0.85), 0.5)
	var vitesse := "%d %s" % [roundi(sim.vitesse.length() * (2.23694 if imperial else 3.6)), "mi/h" if imperial else "km/h"]
	Traits.lueur(self, Traits.BOUTON, Vector2(1880, 1048), vitesse, 25, Color("fdfbff") if sim.supersonique else Color("c9d2ea"), Color(0.02, 0.02, 0.05), 1.0, 0.07, 12)


func _camera_ballon(reglages: RefCounted, colonne: String) -> void:
	for k in 4:
		draw_circle(Vector2(75, 1010), 11.0 + k * 5.0, Color(ROUGE, 0.10), true, -1.0, true)
	draw_circle(Vector2(75, 1010), 9, Color("f0452f"), true, -1.0, true)
	Traits.lueur(self, Traits.BOUTON, Vector2(96, 1022), "CAMÉRA DU BALLON", 38, ROUGE, Color("ff3a20"), 0.0, 0.07, 22)
	var liste: Array = reglages.liaisons["camera"].get(colonne, [])
	if liste.is_empty() or not bool(reglages.camera["bascule_ballon"]):
		return
	var nom: String = reglages.nom_entree(liste[0])
	var police := Traits.texte_police()
	var x := 96.0
	Traits.ecrire(self, police, Vector2(x, 1054), "APPUYEZ SUR", 20, Color.WHITE)
	x += Traits.largeur(police, "APPUYEZ SUR", 20) + 9.0
	var l := Traits.largeur_touche(liste[0], nom)
	Traits.touche(self, Vector2(x + l * 0.5, 1047), liste[0], nom)
	Traits.ecrire(self, police, Vector2(x + l + 9.0, 1054), "POUR LA DÉSACTIVER.", 20, Color.WHITE)


## Liste en haut à droite (Paramètres › Entraînement › Affichage des commandes).
func _rappel_commandes(reglages: RefCounted, colonne: String) -> void:
	var ombre := Color(0, 0, 0, 0.22)
	var bas := 24.0 + AIDES.size() * 36.0
	draw_polygon([Vector2(1500, 12), Vector2(1640, 12), Vector2(1640, bas), Vector2(1500, bas)],
		[Color(ombre, 0), ombre, ombre, Color(ombre, 0)])
	draw_rect(Rect2(1640, 12, 280, bas - 12), ombre)
	for i in AIDES.size():
		var liste: Array = reglages.liaisons[AIDES[i][0]].get(colonne, [])
		var liaison: Dictionary = liste[0] if not liste.is_empty() else {}
		var nom: String = reglages.nom_entree(liaison)
		var y := 32.0 + i * 36.0
		var demi := maxf(12.0, Traits.largeur_touche(liaison, nom) * 0.5)
		Traits.touche(self, Vector2(1896 - demi, y), liaison, nom)
		Traits.ecrire(self, Traits.texte_police(), Vector2(1861 - 2.0 * (demi - 12.0), y + 8.5), AIDES[i][1], 24, Color.WHITE, 1.0)
