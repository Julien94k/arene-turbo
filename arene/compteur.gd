extends Control
## Police vectorielle propre à la vue 3D.
const Traits := preload("res://arene/traits.gd")
const AIDES := [
	["replacer", "Réinitialiser le ballon"],
	["devant", "S'emparer du ballon"],
	["capot", "Commencer à dribbler"],
	["passe", "Passer le ballon"],
	["air", "Lancer le ballon"],
]
const FOND := Color("0d132be8")
const TURQUOISE := Color("52edff")
const OR := Color("ffbf64")
const CLAIR := Color("ecf5ff")
const PALE := Color("aec1dc")
const JAUNE := Color("fff08c")
const ECLAT := 0.34


var police: Font
var _affiche := []
var _montre := -1.0 # réserve affichée, qui rattrape la vraie après une prise
var _reelle := 0.0
var _eclat := 9.0 # secondes depuis la dernière prise


func _ready() -> void:
	police = get_parent().police
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _texte(p: Vector2, texte: String, couleur := CLAIR, petit := false) -> void:
	draw_string(police, p, texte,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 9 if petit else 13, couleur)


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
		scene.vue_arriere, scene.manette, scene.partie != null, scene.manque_place > 0, _cote_ballon(scene)]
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


func _couleur_arc(sim: RefCounted) -> Color:
	var normale := TURQUOISE if sim.supersonique else OR
	if _eclat >= ECLAT:
		return normale
	return Color.WHITE.lerp(JAUNE, smoothstep(0.05, 0.14, _eclat)).lerp(normale, smoothstep(0.16, ECLAT, _eclat))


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
	if scene.pause:
		return
	var sim: RefCounted = scene.sim
	var reglages: RefCounted = scene.reglages
	if reglages.divers["interface_masquee"]:
		return
	var manette: bool = scene.manette
	var col := "manette" if manette else "clavier"
	var bas := Jeu.ECRAN.y - 10
	var mode := "BALLON" if scene.suivi else "VOITURE"
	if scene.vue_arriere:
		mode += " (ARR.)"
	var touche_cam: String = reglages.texte_liaison("camera", col)
	var touche_rep: String = reglages.texte_liaison("replacer", col)
	var touche_pause := "Start" if manette else "Échap"
	draw_rect(Rect2(10, bas - 29, 174, 29), Color(FOND, 0.65))
	draw_rect(Rect2(10, bas - 29, 2, 29), OR)
	_texte(Vector2(17, bas - 17), "%s  CAMÉRA %s" % [touche_cam, mode], OR, true)
	_texte(Vector2(17, bas - 5), ("%s Pause" % touche_pause) if scene.partie else "%s Pause  •  %s Replacer" % [touche_pause, touche_rep], PALE, true)

	var centre := Vector2(Jeu.ECRAN.x - 42, bas - 32)
	var charge := 1.0 if sim.boost_infini else roundf(_montre) / 100.0
	draw_circle(centre, 30, Color(FOND, 0.78), true, -1.0, true)
	var contour := TURQUOISE if sim.supersonique else Color(PALE,0.36)
	draw_arc(centre, 30, 0, TAU, 80, contour, 1.0, true)
	draw_arc(centre,26,0.78*PI,2.22*PI,96,Color("37435d"),3.5,true)
	if charge > 0.0:
		draw_arc(centre,26,0.78*PI,(0.78+1.44*charge)*PI,96,_couleur_arc(sim),3.5,true)
	var texte_boost := "∞" if sim.boost_infini else str(roundi(_montre))
	var largeur := police.get_string_size(texte_boost, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	_texte(centre + Vector2(-roundf(largeur * 0.5), -1), texte_boost, CLAIR)
	_texte(centre + Vector2(-14, 10), "TURBO", OR, true)
	var vitesse := "%d km/h" % roundi(sim.vitesse.length() * 3.6)
	if reglages.divers["imperial"]:
		vitesse = "%d mi/h" % roundi(sim.vitesse.length() * 2.23694)
	largeur = police.get_string_size(vitesse, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
	_texte(centre + Vector2(-roundf(largeur * 0.5), 22), vitesse, TURQUOISE if sim.supersonique else PALE, true)
	var sens := _cote_ballon(scene)
	if sens != 0:
		var p := Vector2(Jeu.ECRAN.x - 18 if sens > 0 else 18, Jeu.ECRAN.y / 2)
		draw_circle(p, 5, OR)
		draw_line(p, p + Vector2(sens * 10, 0), OR, 2)
	if scene.manque_place > 0:
		_texte(Vector2(19, 45), "Pas assez de place pour le ballon", OR, true)
	if reglages.divers["aide_commandes"] and scene.partie == null:
		_rappel_commandes(reglages, col)


## Liste en haut à droite (Paramètres › Entraînement › Affichage des commandes).
func _rappel_commandes(reglages: RefCounted, colonne: String) -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * Traits.ECHELLE)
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
	draw_set_transform(Vector2.ZERO)
