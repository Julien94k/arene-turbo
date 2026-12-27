extends RefCounted
## Réglages persistants de l'Arène Turbo : caméra, sensibilités, zones mortes et touches
## (calqués sur Rocket League, avec sauvegarde dédiée dans user://arene_reglages.json).
const CHEMIN := "user://arene_reglages.json"
const Garage := preload("res://arene/garage.gd")

const CAMERA_DEFAUT := {
	"fov": 110.0,            # 60 .. 110 (FOV horizontal en degrés)
	"distance": 270.0,       # 100 .. 400 (uu -> mètres / 100)
	"hauteur": 100.0,        # 40 .. 200 (uu -> mètres / 100)
	"angle": -4.0,           # -15 .. 0 (degrés)
	"rigidite": 0.45,        # 0.00 .. 1.00 (Stiffness)
	"pivot": 5.0,            # 1.0 .. 10.0 (Swivel Speed)
	"transition": 1.30,      # 1.00 .. 2.00 (Transition Speed)
	"bascule_ballon": true,  # true = Bascule, false = Maintien
	"secousses": false,      # Camera Shake
	"inverser_pivot": false, # Inverser le stick droit
}

const COMMANDES_DEFAUT := {
	"sens_direction": 1.00,  # 1.00 .. 10.00
	"sens_air": 1.00,        # 1.00 .. 10.00
	"zone_morte": 0.09,      # 0.00 .. 0.75 (Controller Deadzone)
	"zone_camera": 0.15,     # Stick droit, indépendant de la direction
	"zone_esquive": 0.65,    # 0.10 .. 1.00 (Dodge Deadzone)
	"inverser_tangage": false,
	"boost_infini": false,
	"vibrations": false,
	"force_vibrations": 1.0, # 0.00 .. 3.00
}

## Onglets Entraînement, Interface, Adapté aux streams, Audio et Vidéo.
const DIVERS_DEFAUT := {
	"vitesse": 100.0,         # 10 .. 100 (% de la vitesse normale)
	"aide_commandes": true,   # rappel des commandes du ballon en haut à droite
	"hitbox": false,          # arêtes de la boîte physique de la voiture
	"imperial": false,        # mi/h au lieu de km/h
	"interface_masquee": false,
	"replays": true,          # revoir chaque but avant le nouvel engagement
	"volume": 100.0,
	"anticrenelage": 4.0,     # 0, 2, 4 ou 8 échantillons
	"vsync": true,
	# Match contre les bots.
	"format": 1.0,            # 1 à 3 joueurs par équipe
	"niveau_bots": 0.0,       # voir Partie.NIVEAUX, 0 = adaptatif
	"duree": 5.0,             # minutes, 0 = illimitée
}

const PREREGLAGES_CAMERA := {
	"auteur": {"nom": "Auteur", "fov": 110.0, "distance": 270.0, "hauteur": 110.0, "angle": -3.0, "rigidite": 0.35, "pivot": 4.0, "transition": 1.20,
		"sens_direction": 1.40, "sens_air": 1.45, "zone_morte": 0.10, "zone_camera": 0.10, "zone_esquive": 0.55},
	"pro": {"nom": "Pro", "fov": 110.0, "distance": 270.0, "hauteur": 100.0, "angle": -4.0, "rigidite": 0.45, "pivot": 5.0, "transition": 1.30},
	"defaut": {"nom": "Défaut", "fov": 100.0, "distance": 270.0, "hauteur": 100.0, "angle": -3.0, "rigidite": 0.50, "pivot": 2.5, "transition": 1.20},
	"large": {"nom": "Large", "fov": 110.0, "distance": 300.0, "hauteur": 110.0, "angle": -5.0, "rigidite": 0.35, "pivot": 6.0, "transition": 1.50},
	"proche": {"nom": "Proche", "fov": 110.0, "distance": 240.0, "hauteur": 90.0, "angle": -3.0, "rigidite": 0.60, "pivot": 5.0, "transition": 1.40},
}

## Ordre d'affichage et libellés des actions configurables.
const ACTIONS_ORDRE := [
	["accelerer", "Accélérer"],
	["freiner", "Freiner / Reculer"],
	["gauche", "Tourner à gauche"],
	["droite", "Tourner à droite"],
	["haut", "Baisser le nez"],
	["bas", "Lever le nez"],
	["saut", "Saut"],
	["boost", "Turbo"],
	["deraper", "Dérapage"],
	["tonneau", "Tonneau libre"],
	["roulis_g", "Tonneau gauche"],
	["roulis_d", "Tonneau droite"],
	["camera", "Caméra ballon"],
	["arriere", "Regarder derrière"],
	["devant", "S'emparer du ballon"],
	["capot", "Dribbler"],
	["passe", "Passer le ballon"],
	["air", "Lancer le ballon"],
	["replacer", "Replacer"],
	["scores", "Tableau des scores"],
	["passer", "Passer le replay"],
]

## Chaque liaison est un dictionnaire :
##   {"t": "key", "c": physical_keycode}
##   {"t": "mouse", "b": mouse_button_index}
##   {"t": "joy_btn", "b": joy_button_index}
##   {"t": "joy_axis", "a": joy_axis, "s": sens (-1.0 ou 1.0)}
static func liaisons_defaut() -> Dictionary:
	return {
		"accelerer": {
			"clavier": [{"t": "key", "c": KEY_W}, {"t": "key", "c": KEY_UP}],
			"manette": [{"t": "joy_axis", "a": JOY_AXIS_TRIGGER_RIGHT, "s": 1.0}],
		},
		"freiner": {
			"clavier": [{"t": "key", "c": KEY_S}, {"t": "key", "c": KEY_DOWN}],
			"manette": [{"t": "joy_axis", "a": JOY_AXIS_TRIGGER_LEFT, "s": 1.0}],
		},
		"gauche": {
			"clavier": [{"t": "key", "c": KEY_A}, {"t": "key", "c": KEY_LEFT}],
			"manette": [{"t": "joy_axis", "a": JOY_AXIS_LEFT_X, "s": -1.0}],
		},
		"droite": {
			"clavier": [{"t": "key", "c": KEY_D}, {"t": "key", "c": KEY_RIGHT}],
			"manette": [{"t": "joy_axis", "a": JOY_AXIS_LEFT_X, "s": 1.0}],
		},
		"haut": {
			"clavier": [{"t": "key", "c": KEY_W}, {"t": "key", "c": KEY_UP}],
			"manette": [{"t": "joy_axis", "a": JOY_AXIS_LEFT_Y, "s": -1.0}],
		},
		"bas": {
			"clavier": [{"t": "key", "c": KEY_S}, {"t": "key", "c": KEY_DOWN}],
			"manette": [{"t": "joy_axis", "a": JOY_AXIS_LEFT_Y, "s": 1.0}],
		},
		"saut": {
			"clavier": [{"t": "key", "c": KEY_SPACE}, {"t": "mouse", "b": MOUSE_BUTTON_RIGHT}],
			"manette": [{"t": "joy_btn", "b": JOY_BUTTON_A}],
		},
		"boost": {
			"clavier": [{"t": "key", "c": KEY_CTRL}, {"t": "mouse", "b": MOUSE_BUTTON_LEFT}],
			"manette": [{"t": "joy_btn", "b": JOY_BUTTON_B}],
		},
		"deraper": {
			"clavier": [{"t": "key", "c": KEY_SHIFT}],
			"manette": [{"t": "joy_btn", "b": JOY_BUTTON_X}],
		},
		"tonneau": {
			"clavier": [{"t": "key", "c": KEY_SHIFT}],
			"manette": [{"t": "joy_btn", "b": JOY_BUTTON_X}],
		},
		"roulis_g": {
			"clavier": [{"t": "key", "c": KEY_Q}],
			"manette": [{"t": "joy_btn", "b": JOY_BUTTON_LEFT_SHOULDER}],
		},
		"roulis_d": {
			"clavier": [{"t": "key", "c": KEY_E}],
			"manette": [{"t": "joy_btn", "b": JOY_BUTTON_RIGHT_SHOULDER}],
		},
		"camera": {
			"clavier": [{"t": "key", "c": KEY_C}],
			"manette": [{"t": "joy_btn", "b": JOY_BUTTON_Y}],
		},
		"arriere": {
			"clavier": [{"t": "key", "c": KEY_V}, {"t": "mouse", "b": MOUSE_BUTTON_MIDDLE}],
			"manette": [{"t": "joy_btn", "b": JOY_BUTTON_RIGHT_STICK}],
		},
		"devant": {
			"clavier": [{"t": "key", "c": KEY_1}],
			"manette": [{"t": "joy_btn", "b": JOY_BUTTON_DPAD_UP}],
		},
		"capot": {
			"clavier": [{"t": "key", "c": KEY_2}],
			"manette": [{"t": "joy_btn", "b": JOY_BUTTON_DPAD_RIGHT}],
		},
		"passe": {
			"clavier": [{"t": "key", "c": KEY_3}],
			"manette": [{"t": "joy_btn", "b": JOY_BUTTON_DPAD_LEFT}],
		},
		"air": {
			"clavier": [{"t": "key", "c": KEY_4}],
			"manette": [{"t": "joy_btn", "b": JOY_BUTTON_DPAD_DOWN}],
		},
		"replacer": {
			"clavier": [{"t": "key", "c": KEY_R}],
			"manette": [{"t": "joy_btn", "b": JOY_BUTTON_BACK}],
		},
		"scores": {
			"clavier": [{"t": "key", "c": KEY_TAB}],
			"manette": [{"t": "joy_btn", "b": JOY_BUTTON_BACK}],
		},
		"passer": {
			"clavier": [{"t": "key", "c": KEY_SPACE}, {"t": "mouse", "b": MOUSE_BUTTON_RIGHT}],
			"manette": [{"t": "joy_btn", "b": JOY_BUTTON_X}],
		},
		"pause": {
			"clavier": [{"t": "key", "c": KEY_ESCAPE}, {"t": "key", "c": KEY_F1}],
			"manette": [{"t": "joy_btn", "b": JOY_BUTTON_START}],
		},
	}


static func liaisons_competitif() -> Dictionary:
	var d := liaisons_defaut()
	d["deraper"]["manette"] = [{"t": "joy_btn", "b": JOY_BUTTON_LEFT_SHOULDER}]
	d["tonneau"]["manette"] = [{"t": "joy_btn", "b": JOY_BUTTON_LEFT_SHOULDER}]
	d["boost"]["manette"] = [{"t": "joy_btn", "b": JOY_BUTTON_RIGHT_SHOULDER}]
	d["roulis_g"]["manette"] = [{"t": "joy_btn", "b": JOY_BUTTON_X}]
	d["roulis_d"]["manette"] = [{"t": "joy_btn", "b": JOY_BUTTON_B}]
	return d


var camera: Dictionary = {}
var commandes: Dictionary = {}
var divers: Dictionary = {}
var liaisons: Dictionary = {}
var garage: Dictionary = {} # voir garage.gd
var persister := true


func _init() -> void:
	reinitialiser_tout()


func reinitialiser_tout() -> void:
	camera = CAMERA_DEFAUT.duplicate(true)
	commandes = COMMANDES_DEFAUT.duplicate(true)
	divers = DIVERS_DEFAUT.duplicate(true)
	garage = Garage.DEFAUT.duplicate()
	liaisons = liaisons_defaut()


func reinitialiser_camera() -> void:
	camera = CAMERA_DEFAUT.duplicate(true)


## Le turbo illimité appartient à l'onglet Entraînement, l'inversion du tangage à la page des touches.
func reinitialiser_commandes() -> void:
	for cle in COMMANDES_DEFAUT:
		if cle not in ["boost_infini", "inverser_tangage"]:
			commandes[cle] = COMMANDES_DEFAUT[cle]


func reinitialiser_divers(cles: Array) -> void:
	for cle in cles:
		divers[cle] = DIVERS_DEFAUT[cle]


func reinitialiser_liaisons(competitif := false) -> void:
	liaisons = liaisons_competitif() if competitif else liaisons_defaut()


func appliquer_prereglage_camera(cle: String, camera_seule := false) -> void:
	if not PREREGLAGES_CAMERA.has(cle):
		return
	var p: Dictionary = PREREGLAGES_CAMERA[cle]
	for k in p:
		if k == "nom":
			continue
		if camera.has(k):
			camera[k] = p[k]
		elif commandes.has(k) and not camera_seule:
			commandes[k] = p[k]


## Nom du préréglage qui correspond aux valeurs actuelles, vide si elles sont personnalisées.
func prereglage_camera_actuel() -> String:
	for cle in PREREGLAGES_CAMERA:
		var p: Dictionary = PREREGLAGES_CAMERA[cle]
		var egal := true
		for k in p:
			if camera.has(k) and not is_equal_approx(float(camera[k]), float(p[k])):
				egal = false
				break
		if egal:
			return cle
	return ""


func charger() -> void:
	reinitialiser_tout()
	if Jeu.commandes_simulees or not FileAccess.file_exists(CHEMIN):
		return
	var texte := FileAccess.get_file_as_string(CHEMIN)
	var d: Variant = JSON.parse_string(texte)
	if not (d is Dictionary):
		return
	_restaurer(d)


## Une valeur abîmée ne doit pas faire perdre les autres préférences.
func _restaurer(d: Dictionary) -> void:
	_restaurer_options(camera, d.get("camera"))
	_restaurer_options(commandes, d.get("commandes"))
	_restaurer_options(divers, d.get("divers"))
	if d.get("garage") is Dictionary:
		garage = Garage.valider(d["garage"])
	if d.has("liaisons") and d["liaisons"] is Dictionary:
		for nom in liaisons:
			if nom == "pause":
				continue
			if d["liaisons"].has(nom) and d["liaisons"][nom] is Dictionary:
				var entree: Dictionary = d["liaisons"][nom]
				for colonne in ["clavier", "manette"]:
					var liste: Variant = entree.get(colonne)
					# Un tableau vide signifie que le joueur a supprimé la touche.
					if liste is Array and liste.all(_liaison_valide.bind(colonne)):
						liaisons[nom][colonne] = liste.map(_normaliser_liaison)
	_borner()


static func _restaurer_options(options: Dictionary, valeurs: Variant) -> void:
	if valeurs is Dictionary:
		for cle in options:
			var v: Variant = valeurs.get(cle)
			if options[cle] is bool:
				if v is bool:
					options[cle] = v
			elif (v is float or v is int) and is_finite(v):
				options[cle] = float(v)


static func _indice(v: Variant, minimum: int, maximum: int) -> bool:
	return (v is float or v is int) and v >= minimum and v <= maximum and v == int(v)


## Les codes entiers des touches, boutons et axes sont lus comme des flottants en JSON.
static func _normaliser_liaison(b: Dictionary) -> Dictionary:
	match b.t:
		"key": return {"t": b.t, "c": int(b.c)}
		"joy_axis": return {"t": b.t, "a": int(b.a), "s": float(b.s)}
		_: return {"t": b.t, "b": int(b.b)}


static func _liaison_valide(b: Variant, colonne: String) -> bool:
	if not b is Dictionary:
		return false
	match b.get("t"):
		"key":
			return colonne == "clavier" and _indice(b.get("c"), 1, KEY_CODE_MASK) and b.c != KEY_ESCAPE
		"mouse":
			return colonne == "clavier" and _indice(b.get("b"), 1, MOUSE_BUTTON_XBUTTON2)
		"joy_btn":
			return colonne == "manette" and _indice(b.get("b"), 0, JOY_BUTTON_MAX - 1) and b.b != JOY_BUTTON_START
		"joy_axis":
			return colonne == "manette" and _indice(b.get("a"), 0, JOY_AXIS_MAX - 1) and b.get("s") in [-1.0, 1.0]
	return false


func sauvegarder() -> void:
	if Jeu.commandes_simulees or not persister:
		return
	_borner()
	var f := FileAccess.open(CHEMIN, FileAccess.WRITE)
	if not f:
		return
	f.store_string(JSON.stringify({
		"version": 1,
		"camera": camera,
		"commandes": commandes,
		"divers": divers,
		"garage": garage,
		"liaisons": liaisons,
	}, "\t"))


func _borner() -> void:
	camera["fov"] = clampf(float(camera["fov"]), 60.0, 110.0)
	camera["distance"] = clampf(float(camera["distance"]), 100.0, 400.0)
	camera["hauteur"] = clampf(float(camera["hauteur"]), 40.0, 200.0)
	camera["angle"] = clampf(float(camera["angle"]), -15.0, 0.0)
	camera["rigidite"] = clampf(float(camera["rigidite"]), 0.0, 1.0)
	camera["pivot"] = clampf(float(camera["pivot"]), 1.0, 10.0)
	camera["transition"] = clampf(float(camera["transition"]), 1.0, 2.0)
	camera["bascule_ballon"] = bool(camera["bascule_ballon"])
	camera["secousses"] = bool(camera["secousses"])
	camera["inverser_pivot"] = bool(camera["inverser_pivot"])
	commandes["sens_direction"] = clampf(float(commandes["sens_direction"]), 1.0, 10.0)
	commandes["sens_air"] = clampf(float(commandes["sens_air"]), 1.0, 10.0)
	commandes["zone_morte"] = clampf(float(commandes["zone_morte"]), 0.0, 0.75)
	commandes["zone_camera"] = clampf(float(commandes["zone_camera"]), 0.0, 0.75)
	commandes["zone_esquive"] = clampf(float(commandes["zone_esquive"]), 0.10, 1.00)
	commandes["inverser_tangage"] = bool(commandes["inverser_tangage"])
	commandes["boost_infini"] = bool(commandes["boost_infini"])
	commandes["vibrations"] = bool(commandes["vibrations"])
	commandes["force_vibrations"] = clampf(float(commandes["force_vibrations"]), 0.0, 3.0)
	divers["vitesse"] = clampf(float(divers["vitesse"]), 10.0, 100.0)
	divers["volume"] = clampf(float(divers["volume"]), 0.0, 100.0)
	if float(divers["anticrenelage"]) not in [0.0, 2.0, 4.0, 8.0]:
		divers["anticrenelage"] = DIVERS_DEFAUT["anticrenelage"]
	divers["format"] = clampf(roundf(float(divers["format"])), 1.0, 3.0)
	divers["niveau_bots"] = clampf(roundf(float(divers["niveau_bots"])), 0.0, 23.0)
	divers["duree"] = clampf(roundf(float(divers["duree"])), 0.0, 10.0)
	for cle in ["aide_commandes", "hitbox", "imperial", "interface_masquee", "replays", "vsync"]:
		divers[cle] = bool(divers[cle])


func appliquer_input_map() -> void:
	for nom in liaisons:
		var action := "arene_" + str(nom)
		if InputMap.has_action(action):
			InputMap.action_erase_events(action)
		else:
			InputMap.add_action(action, 0.08)
		if Jeu.commandes_simulees:
			continue
		var entree: Dictionary = liaisons[nom]
		for colonne in ["clavier", "manette"]:
			for b in entree.get(colonne, []):
				var ev := _evenement(b)
				if ev:
					InputMap.action_add_event(action, ev)


func nettoyer_input_map() -> void:
	for nom in liaisons:
		var action := "arene_" + str(nom)
		if InputMap.has_action(action):
			InputMap.erase_action(action)


static func _evenement(b: Dictionary) -> InputEvent:
	match str(b.get("t", "")):
		"key":
			var e := InputEventKey.new()
			e.physical_keycode = int(b.get("c", 0)) as Key
			return e
		"mouse":
			var e := InputEventMouseButton.new()
			e.button_index = int(b.get("b", 0)) as MouseButton
			return e
		"joy_btn":
			var e := InputEventJoypadButton.new()
			e.button_index = int(b.get("b", 0)) as JoyButton
			return e
		"joy_axis":
			var e := InputEventJoypadMotion.new()
			e.axis = int(b.get("a", 0)) as JoyAxis
			e.axis_value = float(b.get("s", 1.0))
			return e
	return null


static func depuis_evenement(e: InputEvent, colonne: String) -> Dictionary:
	if colonne == "clavier":
		if e is InputEventKey and e.pressed and not e.echo:
			var code: int = e.physical_keycode if e.physical_keycode != KEY_NONE else e.keycode
			if code == KEY_ESCAPE:
				return {}
			return {"t": "key", "c": int(code)}
		if e is InputEventMouseButton and e.pressed:
			if e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE,
					MOUSE_BUTTON_XBUTTON1, MOUSE_BUTTON_XBUTTON2]:
				return {"t": "mouse", "b": int(e.button_index)}
	elif colonne == "manette":
		if e is InputEventJoypadButton and e.pressed:
			if e.button_index == JOY_BUTTON_START:
				return {}
			return {"t": "joy_btn", "b": int(e.button_index)}
		if e is InputEventJoypadMotion and absf(e.axis_value) > 0.6:
			var sens := 1.0 if e.axis_value > 0 else -1.0
			if e.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
				sens = 1.0
			return {"t": "joy_axis", "a": int(e.axis), "s": sens}
	return {}


func definir_liaison(nom: String, colonne: String, liaison: Dictionary) -> void:
	if not liaisons.has(nom) or nom == "pause":
		return
	liaisons[nom][colonne] = [] if liaison.is_empty() else [liaison]
	appliquer_input_map()
	sauvegarder()


func texte_liaison(nom: String, colonne: String) -> String:
	if not liaisons.has(nom):
		return "—"
	var liste: Array = liaisons[nom].get(colonne, [])
	if liste.is_empty():
		return "Aucun"
	var morceaux: PackedStringArray = []
	for i in mini(liste.size(), 2):
		morceaux.append(nom_entree(liste[i]))
	return " / ".join(morceaux)


static func nom_entree(b: Dictionary) -> String:
	match str(b.get("t", "")):
		"key":
			return _nom_touche(int(b.get("c", 0)))
		"mouse":
			match int(b.get("b", 0)):
				MOUSE_BUTTON_LEFT: return "Clic G"
				MOUSE_BUTTON_RIGHT: return "Clic D"
				MOUSE_BUTTON_MIDDLE: return "Clic M"
				MOUSE_BUTTON_XBUTTON1: return "Souris 4"
				MOUSE_BUTTON_XBUTTON2: return "Souris 5"
				_: return "Souris"
		"joy_btn":
			match int(b.get("b", 0)):
				JOY_BUTTON_A: return "A"
				JOY_BUTTON_B: return "B"
				JOY_BUTTON_X: return "X"
				JOY_BUTTON_Y: return "Y"
				JOY_BUTTON_LEFT_SHOULDER: return "LB"
				JOY_BUTTON_RIGHT_SHOULDER: return "RB"
				JOY_BUTTON_LEFT_STICK: return "L3"
				JOY_BUTTON_RIGHT_STICK: return "R3"
				JOY_BUTTON_BACK: return "Retour"
				JOY_BUTTON_START: return "Start"
				JOY_BUTTON_DPAD_UP: return "Croix ▲"
				JOY_BUTTON_DPAD_DOWN: return "Croix ▼"
				JOY_BUTTON_DPAD_LEFT: return "Croix ◀"
				JOY_BUTTON_DPAD_RIGHT: return "Croix ▶"
				_: return "Btn %d" % int(b.get("b", 0))
		"joy_axis":
			var a := int(b.get("a", 0))
			var s := float(b.get("s", 1.0))
			match a:
				JOY_AXIS_TRIGGER_RIGHT: return "RT"
				JOY_AXIS_TRIGGER_LEFT: return "LT"
				JOY_AXIS_LEFT_X: return "Stick G ▶" if s > 0 else "Stick G ◀"
				JOY_AXIS_LEFT_Y: return "Stick G ▼" if s > 0 else "Stick G ▲"
				JOY_AXIS_RIGHT_X: return "Stick D ▶" if s > 0 else "Stick D ◀"
				JOY_AXIS_RIGHT_Y: return "Stick D ▼" if s > 0 else "Stick D ▲"
				_: return "Axe %d" % a
	return "—"


static func _nom_touche(code: int) -> String:
	# Libellés AZERTY français pour les touches physiques usuelles.
	match code:
		KEY_W: return "Z"
		KEY_A: return "Q"
		KEY_Q: return "A"
		KEY_Z: return "W"
		KEY_M: return ","
		KEY_SPACE: return "Espace"
		KEY_SHIFT: return "Maj"
		KEY_CTRL: return "Ctrl"
		KEY_ALT: return "Alt"
		KEY_UP: return "▲"
		KEY_DOWN: return "▼"
		KEY_LEFT: return "◀"
		KEY_RIGHT: return "▶"
		KEY_ESCAPE: return "Échap"
		KEY_TAB: return "Tab"
		KEY_BACKSPACE: return "Ret."
		KEY_ENTER, KEY_KP_ENTER: return "Entrée"
		KEY_1: return "1"
		KEY_2: return "2"
		KEY_3: return "3"
		KEY_4: return "4"
		_: return OS.get_keycode_string(code as Key)
