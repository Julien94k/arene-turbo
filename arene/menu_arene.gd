extends Control
## Menus de l'Arène Turbo : panneau « En pause » puis
## fenêtre « Paramètres » à onglets. Tout est dessiné au format 1920 × 1080 puis réduit à l'écran du jeu.
const Reglages := preload("res://arene/reglages_arene.gd")
const Traits := preload("res://arene/traits.gd")
const Partie := preload("res://arene/partie.gd")

const LIBELLE := Color("cdd4ed")
const VALEUR := Color("faffff")
const BORD := Color("4b7f9f")
const LUEUR := Color("3f9be0")
const TITRE := Color("a9f2ff")
const SOUS_TITRE := Color("57b7fb")
const ENCRE := Color("155e76") # texte sombre sur fond sélectionné

const CADRE := Rect2(445, 150, 1030, 780)
const ZONE := Rect2(455, 271, 1006, 584)
const COL_LIBELLE := 954.0
const COL_CHAMP := 973.0
const COL_VALEUR := 1158.0
const PAS_LIGNE := 34.6
const GLISSIERE := Vector2(975, 1145) # course du curseur

const FOND_CADRE := [[0.0, Color("2b4374")], [0.15, Color("2b4374")], [0.25, Color("283d6d")], [0.40, Color("23355d")],
	[0.51, Color("222c50")], [0.56, Color("182749")], [0.66, Color("171e37")], [0.76, Color("0f1228")], [0.87, Color("0d091d")], [1.0, Color("070615")]]
const FOND_ZONE := [[0.0, Color("202e53")], [0.11, Color("1c2f50")], [0.22, Color("1d2c4c")], [0.34, Color("1a2745")], [0.45, Color("162140")],
	[0.56, Color("111a33")], [0.68, Color("101629")], [0.79, Color("0c0d20")], [0.96, Color("0a0716")], [1.0, Color("0a0716")]]
const FOND_PAUSE := [[0.0, Color("314674")], [0.14, Color("2e4673")], [0.35, Color("2e3d68")], [0.50, Color("243451")],
	[0.60, Color("1c2746")], [0.75, Color("14172d")], [0.85, Color("110e1f")], [1.0, Color("0a0a14")]]

# Boutons : couleurs relevées aux croisements (colonne, ligne), interpolées entre elles.
const BOUTON_U := [0.0, 0.07, 0.15, 0.85, 0.93, 1.0]
const BOUTON_V := [0.0, 0.4, 0.7, 1.0]
const BOUTON_REPOS := [
	[Color("1c4b68"), Color("1c4b68"), Color("1c4b68"), Color("1c4b68"), Color("1c4b68"), Color("1c4b68")],
	[Color("1b496a"), Color("1f4e71"), Color("25597c"), Color("25597c"), Color("1f4b6d"), Color("1d496b")],
	[Color("1d4b6c"), Color("28608a"), Color("2f6b99"), Color("2f6b99"), Color("235174"), Color("1d496b")],
	[Color("245577"), Color("2f6b95"), Color("2d719a"), Color("2d719a"), Color("37698f"), Color("1e486a")]]
const BOUTON_ACTIF := [
	[Color("b4dde9"), Color("b4dde9"), Color("b4dee7"), Color("b3dfe7"), Color("b3dfe7"), Color("b3dfe7")],
	[Color("b5deec"), Color("b7e0e8"), Color("bfe1ea"), Color("bfe0eb"), Color("b3dee9"), Color("b3dee9")],
	[Color("b4ddeb"), Color("c2e0eb"), Color("cde2e9"), Color("cde4ed"), Color("bde0e9"), Color("b4ddeb")],
	[Color("b8deeb"), Color("d2e5ed"), Color("d4e6eb"), Color("d4e6eb"), Color("c9e2ee"), Color("b4dce8")]]

const ONGLETS := [["entrainement", "ENTRAÎNEMENT"], ["camera", "CAMÉRA"], ["commandes", "COMMANDES"],
	["interface", "INTERFACE"], ["streams", "ADAPTÉ AUX STREAMS"], ["audio", "AUDIO"], ["video", "VIDÉO"]]
const ONGLETS_MATCH := [["match", "MATCH CONTRE LES BOTS"]]
const ONGLETS_TOUCHES := [["touches_manette", "MANETTE"], ["touches_clavier", "CLAVIER ET SOURIS"]]
const DEBUT_ONGLETS := 544.0
const FIN_ONGLETS := 1372.0

const PANNEAUX := ["pause", "mode", "fin", "confirmation"]

## « pause », « mode », « fin », « confirmation » (panneaux de boutons), ou un onglet de paramètres.
var onglet := "pause"
var _titre := ""
var _boutons: Array = []   # [texte, action]
var _lignes: Array = []    # dictionnaires créés par _curseur, _case, _deroulant…
var _choix := -1           # ligne ou bouton sélectionné, -1 si aucun
var _ancien := -1          # sélection précédente, qui s'éteint en fondu
var _extinction := 0.0
var _defil := 0.0
var _defil_cible := 0.0
var _hauteur_contenu := 0.0
var _rects_onglets: Dictionary = {}
var _liste := -1           # option survolée dans la liste déroulante ouverte, -1 si fermée
var _liste_ligne := -1
var _tire := -1            # ligne dont le curseur est tiré à la souris
var _tire_barre := false
var _attente: Dictionary = {}
var _message := ""
var _direction := ""
var _repetition := 0.0
var _muet := true          # ignore une direction déjà tenue à l'ouverture
var _retour_confirmation := ""
var _action_confirmation := Callable()
var _choix_pause := 0
var _contenu := Control.new()
var _dessus := Control.new()


func _ready() -> void:
	visible = false
	size = Vector2(1920, 1080)
	scale = Vector2.ONE * Traits.ECHELLE
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_contenu.position = ZONE.position + Vector2(0, 1)
	_contenu.size = ZONE.size - Vector2(0, 2)
	_contenu.clip_contents = true
	_dessus.size = size
	for c: Control in [_contenu, _dessus]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(c)
	_contenu.draw.connect(_dessiner_lignes)
	_dessus.draw.connect(_dessiner_dessus)


func ouvrir(depuis_onglet := "pause") -> void:
	visible = true
	onglet = "pause"
	_choix = 0
	afficher_onglet(depuis_onglet)


func fermer() -> void:
	_attente = {}
	_tire = -1
	_tire_barre = false
	_liste = -1
	visible = false


func _est_panneau() -> bool:
	return onglet in PANNEAUX


func _bandeau() -> Array:
	if onglet == "match":
		return ONGLETS_MATCH
	return ONGLETS_TOUCHES if onglet.begins_with("touches") else ONGLETS


func afficher_onglet(id: String) -> void:
	# « touches » ouvre la page de l'appareil utilisé.
	if id == "touches":
		id = "touches_manette" if get_parent().manette else "touches_clavier"
	var meme_fenetre := visible and not _est_panneau() and id not in PANNEAUX
	if onglet == "pause":
		_choix_pause = maxi(_choix, 0)
	onglet = id
	_attente = {}
	_message = ""
	_liste = -1
	_tire = -1
	_tire_barre = false
	_muet = true
	_ancien = -1
	_extinction = 0.0
	_defil = 0.0
	_defil_cible = 0.0
	_construire()
	_choix = 0
	if onglet == "pause":
		_choix = mini(_choix_pause, _boutons.size() - 1)
	elif onglet == "confirmation":
		_choix = 1
	elif not _est_panneau():
		_choix = _suivante(-1, 1)
	# Fondu d'ouverture de 0,12 s. Entre deux onglets, la fenêtre reste en place.
	modulate.a = 1.0 if meme_fenetre else 0.0
	_rafraichir()


func _rafraichir() -> void:
	queue_redraw()
	_contenu.queue_redraw()
	_dessus.queue_redraw()


# --- Contenu -----------------------------------------------------------------

func _construire() -> void:
	var scene := get_parent()
	_boutons = []
	_lignes = []
	match onglet:
		"pause":
			_titre = "EN PAUSE"
			_boutons = [
				["REPRENDRE LE MATCH", func(): scene.definir_pause(false)],
				["CHANGER DE MODE/DE PARTIE", afficher_onglet.bind("mode")],
				["PARAMÈTRES", afficher_onglet.bind("entrainement")],
				["QUITTER VERS LE MENU PRINCIPAL", scene.ouvrir_accueil],
			]
		"mode":
			_titre = "CHANGER DE MODE"
			_boutons = [["MATCH CONTRE LES BOTS", afficher_onglet.bind("match")]]
			if scene.partie:
				_boutons.append(["JEU LIBRE", scene.jeu_libre])
			else:
				_boutons.append_array([
					["RÉINITIALISER LE BALLON", func():
						scene.definir_pause(false)
						scene._engager()],
					["S'EMPARER DU BALLON", _placer.bind(&"devant")],
					["COMMENCER À DRIBBLER", _placer.bind(&"capot")],
					["PASSER LE BALLON", _placer.bind(&"passe")],
					["LANCER LE BALLON", _placer.bind(&"air")],
				])
		"fin":
			_titre = "VICTOIRE" if scene.partie.score[0] > scene.partie.score[1] else "DÉFAITE"
			_boutons = [
				["REVANCHE", scene.lancer_match],
				["CHANGER LES RÉGLAGES DU MATCH", afficher_onglet.bind("match")],
				["JEU LIBRE", scene.jeu_libre],
				["QUITTER VERS LE MENU PRINCIPAL", scene.ouvrir_accueil],
			]
		"confirmation":
			_titre = "PAR DÉFAUT"
			_boutons = [
				["RÉINITIALISER CET ONGLET", func():
					_action_confirmation.call()
					scene.reglages.sauvegarder()
					_appliquer_tout()
					afficher_onglet(_retour_confirmation)],
				["ANNULER", func(): afficher_onglet(_retour_confirmation)],
			]
		_:
			_titre = "COMMANDES" if onglet.begins_with("touches") else ("JOUER" if onglet == "match" else "PARAMÈTRES")
			call("_lignes_" + ("touches" if onglet.begins_with("touches") else onglet))
			_placer_lignes()


func _placer(mode: StringName) -> void:
	get_parent().definir_pause(false)
	get_parent().placer_ballon(mode)


func _appliquer_tout() -> void:
	var scene := get_parent()
	scene.actualiser_commandes()
	scene.actualiser_divers()
	scene.actualiser_camera_apercu()


func _bloc(groupe: String) -> Dictionary:
	return get_parent().reglages.get(groupe)


func _titre_ligne(nom: String) -> void:
	_lignes.append({"type": "titre", "nom": nom})


func _curseur(nom: String, groupe: String, cle: String, minimum: float, maximum: float, pas: float, format: String, aide: String) -> void:
	_lignes.append({"type": "curseur", "nom": nom, "groupe": groupe, "cle": cle, "min": minimum, "max": maximum,
		"pas": pas, "format": format, "aide": aide})


func _case(nom: String, groupe: String, cle: String, aide: String) -> void:
	_lignes.append({"type": "case", "nom": nom, "groupe": groupe, "cle": cle, "aide": aide})


## options : [[valeur, texte], …]. lire et ecrire remplacent la valeur enregistrée sous groupe/cle.
func _deroulant(nom: String, groupe: String, cle: String, options: Array, aide: String, lire := Callable(), ecrire := Callable()) -> void:
	_lignes.append({"type": "liste", "nom": nom, "groupe": groupe, "cle": cle, "options": options,
		"aide": aide, "lire": lire, "ecrire": ecrire})


func _lignes_entrainement() -> void:
	_titre_ligne("PARAMÈTRES GÉNÉRAUX")
	_curseur("VITESSE DE JEU", "divers", "vitesse", 10, 100, 5, "%d%%", "Ralentit le jeu libre pour travailler un geste.")
	_deroulant("AFFICHAGE DES COMMANDES", "divers", "aide_commandes", [[true, "Toujours visibles"], [false, "Masquées"]],
		"Affiche en haut à droite les commandes qui placent le ballon.")
	_titre_ligne("JEU LIBRE")
	_deroulant("OPTIONS DE TURBO", "commandes", "boost_infini", [[true, "Illimité"], [false, "Par défaut"]],
		"Illimité garde la réserve pleine. Par défaut, le turbo se ramasse sur le terrain.")
	_case("MATÉRIALISER LA HITBOX DU VÉHICULE", "divers", "hitbox", "Affiche la boîte de collision de la voiture.")


func _lignes_match() -> void:
	_lignes.append({"type": "bouton", "nom": "LANCER LE MATCH", "action": get_parent().lancer_match, "aide": "Commence un nouveau match avec ces réglages."})
	_deroulant("TAILLE DES ÉQUIPES", "divers", "format", [[1.0, "1 contre 1"], [2.0, "2 contre 2"], [3.0, "3 contre 3"]],
		"Des bots complètent votre équipe à partir du 2 contre 2.")
	_deroulant("NIVEAU DES BOTS", "divers", "niveau_bots", Partie.NIVEAUX,
		"Adaptatif suit le score pour garder un match serré. Les rangs sont des estimations.")
	_deroulant("DURÉE DU MATCH", "divers", "duree", [[3.0, "3 minutes"], [5.0, "5 minutes"], [10.0, "10 minutes"], [0.0, "Illimitée"]],
		"En cas d'égalité, le premier but en prolongation l'emporte.")


func _lignes_camera() -> void:
	var reglages: RefCounted = get_parent().reglages
	var options := []
	for cle in ["defaut", "auteur", "pro", "large", "proche"]:
		options.append([cle, "Par défaut" if cle == "defaut" else str(Reglages.PREREGLAGES_CAMERA[cle]["nom"])])
	_deroulant("PRÉRÉGLAGES DE CAMÉRA", "", "", options,
		"Règle toute la caméra d'un coup. Chaque valeur reste modifiable ensuite.",
		reglages.prereglage_camera_actuel, func(cle: String): reglages.appliquer_prereglage_camera(cle, true))
	_case("SECOUSSES DE LA CAMÉRA", "camera", "secousses", "Fait trembler la caméra lors des chocs et des réceptions.")
	_deroulant("BALLON - MODE DE CAMÉRA", "camera", "bascule_ballon", [[true, "Activer/Désactiver"], [false, "Maintenir"]],
		"Un appui change de vue, ou la vue ballon dure tant que la touche est tenue.")
	_curseur("CHAMP DE VISION", "camera", "fov", 60, 110, 1, "%d°", "Angle horizontal visible à l'écran. Plus il est grand, plus on voit large.")
	_curseur("DISTANCE", "camera", "distance", 100, 400, 10, "%.2f", "Recul de la caméra derrière la voiture, en centimètres.")
	_curseur("HAUTEUR", "camera", "hauteur", 40, 200, 10, "%.2f", "Hauteur au-dessus de la voiture, en centimètres.")
	_curseur("ANGLE", "camera", "angle", -15, 0, 1, "%.2f", "Inclinaison de la vue vers le sol.")
	_curseur("RIGIDITÉ", "camera", "rigidite", 0, 1, 0.05, "%.2f", "À 1, la caméra garde sa distance. À 0, elle recule franchement avec la vitesse.")
	_curseur("VITESSE DE ROTATION", "camera", "pivot", 1, 10, 0.1, "%.2f", "Rapidité du regard au stick droit.")
	_curseur("VITESSE DE TRANSITION", "camera", "transition", 1, 2, 0.1, "%.2f", "Rapidité du passage entre la vue voiture et la vue ballon.")
	_case("INVERSER AXE DE ROTATION (MANETTE)", "camera", "inverser_pivot", "Inverse le haut et le bas du stick droit.")


func _lignes_commandes() -> void:
	_lignes.append({"type": "bouton", "nom": "VOIR/CHANGER LES COMMANDES", "action": afficher_onglet.bind("touches"), "aide": ""})
	_curseur("SENSIBILITÉ DE LA DIRECTION", "commandes", "sens_direction", 1, 10, 0.05, "%.2f", "Réaction du stick gauche au sol.")
	_curseur("SENSIBILITÉ AÉRIENNE", "commandes", "sens_air", 1, 10, 0.05, "%.2f", "Réaction du stick gauche en vol.")
	_curseur("ZONE MORTE DE LA MANETTE", "commandes", "zone_morte", 0, 0.75, 0.01, "%.2f", "Ignore les petits mouvements au centre du stick gauche.")
	_curseur("ZONE MORTE DE LA CAMÉRA LIBRE (MANETTE)", "commandes", "zone_camera", 0, 0.75, 0.01, "%.2f", "Ignore les petits mouvements au centre du stick droit.")
	_curseur("ZONE MORTE DIRECTIONNELLE DE L'ESQUIVE", "commandes", "zone_esquive", 0.1, 1, 0.05, "%.2f",
		"En dessous de ce seuil, le deuxième saut est un double saut. Au-dessus, la voiture esquive.")
	_deroulant("VIBRATIONS", "commandes", "vibrations", [[false, "Désactivées"], [true, "Activées"]],
		"Fait vibrer la manette aux frappes, aux réceptions et pendant le turbo.")
	_curseur("INTENSITÉ DES VIBRATIONS", "commandes", "force_vibrations", 0, 3, 0.05, "%.2f", "Règle la force des vibrations.")


func _lignes_interface() -> void:
	_deroulant("UNITÉS DE MESURE", "divers", "imperial", [[false, "Métriques"], [true, "Impériales"]],
		"Affiche la vitesse en km/h ou en mi/h sous la jauge de turbo.")
	_case("REPLAYS DES BUTS", "divers", "replays", "Montre chaque but depuis la voiture du buteur avant le nouvel engagement.")


func _lignes_streams() -> void:
	_case("MASQUER L'INTERFACE EN JEU", "divers", "interface_masquee", "Retire la jauge, la vitesse et le rappel des commandes pendant la conduite.")


func _lignes_audio() -> void:
	_curseur("VOLUME DU JEU", "divers", "volume", 0, 100, 5, "%d%%", "Règle le moteur, le turbo et les chocs de l'arène.")


func _lignes_video() -> void:
	_deroulant("ANTICRÉNELAGE", "divers", "anticrenelage", [[0.0, "Désactivé"], [2.0, "MSAA 2x"], [4.0, "MSAA 4x"], [8.0, "MSAA 8x"]],
		"Adoucit les bords. Une valeur élevée demande plus à la carte graphique.")
	_case("SYNCHRONISATION VERTICALE", "divers", "vsync", "Évite les déchirures de l'image, avec un léger retard.")


func _lignes_touches() -> void:
	var reglages: RefCounted = get_parent().reglages
	if onglet == "touches_manette":
		_deroulant("PRÉRÉGLAGES DE COMMANDES", "", "", [["defaut", "Par défaut"], ["competitif", "Compétitif"]],
			"Compétitif place le turbo sur RB et le dérapage sur LB. Ne change que la manette.",
			_prereglage_manette, _appliquer_prereglage_manette)
	for item in Reglages.ACTIONS_ORDRE:
		_lignes.append({"type": "touche", "nom": str(item[1]).to_upper(), "action": item[0],
			"colonne": onglet.trim_prefix("touches_"), "aide": "Validez puis appuyez sur la nouvelle touche."})
	_case("INVERSER LE TANGAGE EN VOL", "commandes", "inverser_tangage", "Inverse le haut et le bas pour incliner le nez en l'air.")


func _liaisons_prereglage(cle: String) -> Dictionary:
	return Reglages.liaisons_competitif() if cle == "competitif" else Reglages.liaisons_defaut()


func _appliquer_prereglage_manette(cle: String) -> void:
	var reglages: RefCounted = get_parent().reglages
	var source := _liaisons_prereglage(cle)
	for nom in source:
		reglages.liaisons[nom]["manette"] = source[nom]["manette"]
	reglages.appliquer_input_map()


func _prereglage_manette() -> String:
	var actuelles: Dictionary = get_parent().reglages.liaisons
	for cle in ["defaut", "competitif"]:
		var source := _liaisons_prereglage(cle)
		if source.keys().all(func(nom): return actuelles[nom]["manette"] == source[nom]["manette"]):
			return cle
	return ""


## Centre vertical de chaque ligne, depuis le haut de la zone.
func _placer_lignes() -> void:
	var y := 0.0
	for i in _lignes.size():
		var type: String = _lignes[i]["type"]
		var avant: String = _lignes[i - 1]["type"] if i > 0 else ""
		if i == 0:
			y = 38.7 if type == "titre" else (48.7 if type == "bouton" else 43.0)
		elif type == "titre":
			y += 64.7
		elif avant == "titre":
			y += 32.0
		elif avant == "bouton":
			y += 44.0
		else:
			y += PAS_LIGNE
		_lignes[i]["y"] = y
	_hauteur_contenu = y + 30.0


func _defil_max() -> float:
	return maxf(0.0, _hauteur_contenu - _contenu.size.y)


# --- Valeurs -----------------------------------------------------------------

func _actif(i: int) -> bool:
	return i >= 0 and i < _lignes.size() and _lignes[i]["type"] != "titre"


func _lire(l: Dictionary) -> Variant:
	var lire: Callable = l.get("lire", Callable())
	return lire.call() if lire.is_valid() else _bloc(l["groupe"])[l["cle"]]


func _ecrire(l: Dictionary, valeur: Variant) -> void:
	var ecrire: Callable = l.get("ecrire", Callable())
	if ecrire.is_valid():
		ecrire.call(valeur)
	else:
		_bloc(l["groupe"])[l["cle"]] = valeur
	_appliquer_tout()
	_rafraichir()


func _enregistrer() -> void:
	get_parent().reglages.sauvegarder()


func _proportion(l: Dictionary) -> float:
	return clampf(inverse_lerp(l["min"], l["max"], float(_lire(l))), 0.0, 1.0)


func _texte_valeur(l: Dictionary) -> String:
	var v: Variant = _lire(l)
	if l["type"] == "liste":
		for o in l["options"]:
			if o[0] == v:
				return o[1]
		return "Personnalisé"
	return str(l["format"]) % (roundi(v) if "%d" in l["format"] else v)


func _ajuster(i: int, sens: int) -> void:
	var l: Dictionary = _lignes[i]
	var v := clampf(snappedf(float(_lire(l)) + sens * float(l["pas"]), l["pas"]), l["min"], l["max"])
	if not is_equal_approx(v, float(_lire(l))):
		Audio.ui_survol()
		_ecrire(l, v)
		_enregistrer()


func _glisser(i: int, x: float) -> void:
	var l: Dictionary = _lignes[i]
	var t := clampf(inverse_lerp(GLISSIERE.x, GLISSIERE.y, x), 0.0, 1.0)
	_ecrire(l, clampf(snappedf(lerpf(l["min"], l["max"], t), l["pas"]), l["min"], l["max"]))


func _valider(i: int) -> void:
	if _est_panneau():
		Audio.ui_valider()
		_boutons[i][1].call()
		return
	if not _actif(i) or _lignes[i]["type"] == "curseur":
		return
	Audio.ui_valider()
	var l: Dictionary = _lignes[i]
	match str(l["type"]):
		"case":
			_ecrire(l, not bool(_lire(l)))
			_enregistrer()
		"bouton":
			l["action"].call()
		"liste":
			_liste_ligne = i
			_liste = 0
			for k in l["options"].size():
				if l["options"][k][0] == _lire(l):
					_liste = k
		"touche":
			_attente = {"nom": l["action"], "colonne": l["colonne"]}
			_message = "Appuyez sur un bouton ou un axe de la manette." if l["colonne"] == "manette" else "Appuyez sur une touche ou un bouton de la souris."
	_rafraichir()


func _choisir_option(k: int) -> void:
	var l: Dictionary = _lignes[_liste_ligne]
	_liste = -1
	Audio.ui_valider()
	_ecrire(l, l["options"][k][0])
	_enregistrer()


func _demander_defaut() -> void:
	var reglages: RefCounted = get_parent().reglages
	match onglet:
		"entrainement":
			_action_confirmation = func():
				reglages.reinitialiser_divers(["vitesse", "aide_commandes", "hitbox"])
				reglages.commandes["boost_infini"] = false
		"match": _action_confirmation = reglages.reinitialiser_divers.bind(["format", "niveau_bots", "duree"])
		"camera": _action_confirmation = reglages.reinitialiser_camera
		"commandes": _action_confirmation = reglages.reinitialiser_commandes
		"interface": _action_confirmation = reglages.reinitialiser_divers.bind(["imperial"])
		"streams": _action_confirmation = reglages.reinitialiser_divers.bind(["interface_masquee"])
		"audio": _action_confirmation = reglages.reinitialiser_divers.bind(["volume"])
		"video": _action_confirmation = reglages.reinitialiser_divers.bind(["anticrenelage", "vsync"])
		"touches_manette", "touches_clavier":
			var colonne := onglet.trim_prefix("touches_")
			_action_confirmation = func():
				var source := Reglages.liaisons_defaut()
				for nom in source:
					reglages.liaisons[nom][colonne] = source[nom][colonne]
				reglages.commandes["inverser_tangage"] = false
				reglages.appliquer_input_map()
		_: return
	_retour_confirmation = onglet
	Audio.ui_valider()
	afficher_onglet("confirmation")


func _retour() -> void:
	Audio.ui_retour()
	if _liste >= 0:
		_liste = -1
		_rafraichir()
	elif onglet == "pause":
		get_parent().definir_pause(false)
	elif onglet == "fin":
		return
	elif get_parent().accueil.actif and onglet != "confirmation" and not onglet.begins_with("touches"):
		get_parent().accueil.revenir(onglet)
	elif onglet == "match" and not _match_fini():
		afficher_onglet("mode")
	elif onglet == "confirmation":
		afficher_onglet(_retour_confirmation)
	elif onglet.begins_with("touches"):
		afficher_onglet("commandes")
	else:
		afficher_onglet("fin" if _match_fini() else "pause")


func _match_fini() -> bool:
	var partie: RefCounted = get_parent().partie
	return partie != null and partie.phase == &"fin"


func _changer_onglet(delta: int) -> void:
	if _est_panneau():
		return
	var bandeau := _bandeau()
	for i in bandeau.size():
		if bandeau[i][0] == onglet:
			Audio.ui_survol()
			afficher_onglet(bandeau[posmod(i + delta, bandeau.size())][0])
			return


# --- Navigation --------------------------------------------------------------

func _suivante(depart: int, sens: int) -> int:
	var i := depart + sens
	while i >= 0 and i < _lignes.size():
		if _actif(i):
			return i
		i += sens
	return -1


func _selectionner(i: int, defiler := true) -> void:
	if i == _choix:
		return
	_ancien = _choix
	_extinction = 1.0
	_choix = i
	_message = ""
	Audio.ui_survol()
	if defiler and not _est_panneau():
		# Garder deux lignes visibles autour de la sélection, et le début de la liste tout en haut.
		var y: float = _lignes[i]["y"]
		var marge := 2.0 * PAS_LIGNE
		_defil_cible = clampf(_defil_cible, y + marge - _contenu.size.y, y - marge)
		if _suivante(i, -1) < 0:
			_defil_cible = 0.0
		_defil_cible = clampf(_defil_cible, 0.0, _defil_max())
	_rafraichir()


func _aller(direction: String) -> void:
	var sens := 1 if direction in ["bas", "droite"] else -1
	var vertical := direction in ["haut", "bas"]
	if _liste >= 0:
		if vertical:
			_liste = posmod(_liste + sens, _lignes[_liste_ligne]["options"].size())
			Audio.ui_survol()
			_rafraichir()
	elif _est_panneau():
		if vertical:
			_selectionner(posmod(_choix + sens, _boutons.size()))
	elif not vertical:
		if _actif(_choix) and _lignes[_choix]["type"] == "curseur":
			_ajuster(_choix, sens)
	else:
		var suivante := _suivante(_choix, sens) if _choix >= 0 else -1
		if suivante >= 0:
			_selectionner(suivante)
		else:
			# Plus rien à régler dans ce sens : montrer le bout de la liste.
			_defil_cible = clampf(_defil_cible + sens * PAS_LIGNE, 0.0, _defil_max())


func _direction_tenue() -> String:
	for d in [["haut", "ui_up"], ["bas", "ui_down"], ["gauche", "ui_left"], ["droite", "ui_right"]]:
		if Input.is_action_pressed(d[1]):
			return d[0]
	return ""


func _process(delta: float) -> void:
	if not visible:
		return
	if modulate.a < 1.0:
		modulate.a = minf(1.0, modulate.a + delta / 0.12)
	if _extinction > 0.0:
		_extinction = maxf(0.0, _extinction - delta / 0.25)
		_rafraichir()
	if _defil != _defil_cible:
		_defil = lerpf(_defil, _defil_cible, 1.0 - exp(-22.0 * delta))
		if absf(_defil - _defil_cible) < 0.3:
			_defil = _defil_cible
		_rafraichir()
	var tenue := _direction_tenue()
	if not _attente.is_empty():
		_muet = true
	elif tenue == "":
		_muet = false
		_direction = ""
	elif not _muet:
		if tenue != _direction:
			_direction = tenue
			_repetition = 0.38
			_aller(tenue)
		else:
			_repetition -= delta
			if _repetition <= 0.0:
				_repetition = 0.035 if tenue in ["gauche", "droite"] else 0.085
				_aller(tenue)


func gerer_entree(e: InputEvent) -> bool:
	if not _attente.is_empty():
		return _capturer(e)
	if e is InputEventMouse:
		return _souris(e)
	if e is InputEventKey and e.pressed:
		match e.physical_keycode:
			KEY_ESCAPE:
				_retour()
				return true
			KEY_TAB:
				_changer_onglet(-1 if e.shift_pressed else 1)
				return true
			KEY_X:
				if not _est_panneau() and _liste < 0:
					_demander_defaut()
				return true
	if e is InputEventJoypadButton and e.pressed:
		match e.button_index:
			JOY_BUTTON_B:
				_retour()
				return true
			JOY_BUTTON_X:
				if not _est_panneau() and _liste < 0:
					_demander_defaut()
				return true
			JOY_BUTTON_LEFT_SHOULDER:
				_changer_onglet(-1)
				return true
			JOY_BUTTON_RIGHT_SHOULDER:
				_changer_onglet(1)
				return true
	if e.is_action_pressed("ui_accept") or (e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_A):
		if _liste >= 0:
			_choisir_option(_liste)
		elif _choix >= 0:
			_valider(_choix)
		return true
	return false


func _capturer(e: InputEvent) -> bool:
	var scene := get_parent()
	var nom: String = _attente["nom"]
	var colonne: String = _attente["colonne"]
	var annuler: bool = (e is InputEventKey and e.pressed and e.physical_keycode == KEY_ESCAPE) \
		or (e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_START)
	var effacer: bool = (e is InputEventKey and e.pressed and e.physical_keycode in [KEY_DELETE, KEY_BACKSPACE]) \
		or (e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_BACK and colonne == "manette")
	var entree: Dictionary = {} if annuler or effacer else Reglages.depuis_evenement(e, colonne)
	if annuler or effacer or not entree.is_empty():
		_attente = {}
		_message = ""
		if not annuler:
			Audio.ui_valider()
			scene.reglages.definir_liaison(nom, colonne, entree)
			scene.compteur.queue_redraw()
		_rafraichir()
		return true
	return e is InputEventKey or e is InputEventMouse or e is InputEventJoypadButton or e is InputEventJoypadMotion


func _souris(e: InputEventMouse) -> bool:
	var p: Vector2 = e.position / Traits.ECHELLE
	if e is InputEventMouseMotion:
		if _tire_barre:
			_defiler_vers(p.y)
		elif _tire >= 0:
			_glisser(_tire, p.x)
		elif _liste >= 0:
			var k := _option_sous(p)
			if k >= 0 and k != _liste:
				_liste = k
				Audio.ui_survol()
				_rafraichir()
		elif e.relative != Vector2.ZERO:
			var i := _element_sous(p)
			if i >= 0:
				_selectionner(i, false)
		return true
	if not e.pressed:
		if e.button_index == MOUSE_BUTTON_LEFT:
			if _tire >= 0:
				_enregistrer()
			_tire = -1
			_tire_barre = false
		return true
	match e.button_index:
		MOUSE_BUTTON_RIGHT:
			_retour()
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if not _est_panneau() and _liste < 0:
				var sens := 1.0 if e.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1.0
				_defil_cible = clampf(_defil_cible + sens * 2.0 * PAS_LIGNE, 0.0, _defil_max())
		MOUSE_BUTTON_LEFT:
			_cliquer(p)
	return true


func _cliquer(p: Vector2) -> void:
	if _liste >= 0:
		var k := _option_sous(p)
		if k >= 0:
			_choisir_option(k)
		else:
			_liste = -1
			_rafraichir()
		return
	if not _est_panneau():
		for id: String in _rects_onglets:
			if _rects_onglets[id].has_point(p):
				if id != onglet:
					Audio.ui_valider()
					afficher_onglet(id)
				return
		if p.y > 874 and p.y < 910:
			for i in _rects_pied().size():
				var bornes: Vector2 = _rects_pied()[i]
				if p.x > bornes.x and p.x < bornes.y:
					if i == 0:
						_retour()
					else:
						_demander_defaut()
					return
		if _defil_max() > 0.0 and Rect2(1426, 290, 32, 552).has_point(p):
			_tire_barre = true
			_defiler_vers(p.y)
			return
	var i := _element_sous(p)
	if i < 0:
		return
	_selectionner(i, false)
	if not _est_panneau() and _lignes[i]["type"] == "curseur":
		if p.x > GLISSIERE.x - 12 and p.x < GLISSIERE.y + 12:
			_tire = i
			_glisser(i, p.x)
	elif _est_panneau() or p.x > COL_CHAMP - 6 or _lignes[i]["type"] == "bouton":
		_valider(i)


func _defiler_vers(y: float) -> void:
	var h := _rect_ascenseur().size.y
	_defil_cible = clampf(inverse_lerp(295.0 + h * 0.5, 837.0 - h * 0.5, y), 0.0, 1.0) * _defil_max()


func _element_sous(p: Vector2) -> int:
	if _est_panneau():
		for i in _boutons.size():
			if _rect_bouton(i).has_point(p):
				return i
		return -1
	if not ZONE.has_point(p) or p.x < 520 or p.x > 1380:
		return -1
	for i in _lignes.size():
		if _actif(i) and absf(_y_ecran(i) - p.y) < PAS_LIGNE * 0.5:
			return i
	return -1


func _y_ecran(i: int) -> float:
	return _contenu.position.y + float(_lignes[i]["y"]) - _defil


# --- Dessin ------------------------------------------------------------------

func _rect_panneau() -> Rect2:
	var h := 298.0 + (_boutons.size() - 4) * 49.6
	# À la fin d'un match, le tableau des scores occupe le haut de l'écran.
	return Rect2(745, (860.0 if onglet == "fin" else 540.0) - h * 0.5, 430, h)


func _rect_bouton(i: int) -> Rect2:
	return Rect2(778.5, _rect_panneau().position.y + 75.5 + i * 49.6, 364, 41.5)


func _draw() -> void:
	if onglet not in ["pause", "mode", "fin"]:
		draw_rect(Rect2(0, 0, 1920, 1080), Color(0, 0, 0, 0.78))
	if _est_panneau():
		_dessiner_panneau()
		return
	_fenetre(CADRE, FOND_CADRE)
	_dessiner_titre(_titre, Vector2(960, 196), 44)
	Traits.degrade(self, ZONE, FOND_ZONE)
	var bord := StyleBoxFlat.new()
	bord.draw_center = false
	bord.border_color = Color(BORD, 0.62)
	bord.set_border_width_all(2)
	bord.set_corner_radius_all(6)
	draw_style_box(bord, ZONE.grow(1))
	_dessiner_bandeau()


func _fenetre(r: Rect2, fond: Array) -> void:
	Traits.degrade(self, r, fond)
	for k in 3:
		Traits.contour(self, Traits.cadre(r.grow(1.0 + k * 1.5)), Color(LUEUR, 0.16 - k * 0.045), 3.0)
	Traits.contour(self, Traits.cadre(r), Color("407396"), 2.0)


func _dessiner_titre(texte: String, p: Vector2, taille: int) -> void:
	var l := Traits.largeur(Traits.TITRE, texte, taille)
	# Lueur allongée derrière les lettres : ellipses concentriques très légères.
	for k in 14:
		var t := 1.0 - k / 14.0
		draw_set_transform(p - Vector2(0, taille * 0.33), 0.0, Vector2((l * 0.5 + 110.0) * t, (taille * 0.75) * t))
		draw_circle(Vector2.ZERO, 1.0, Color(LUEUR, 0.022), true)
	draw_set_transform(Vector2.ZERO)
	for epaisseur in [18, 11]:
		draw_string_outline(Traits.TITRE, p - Vector2(l * 0.5, 0), texte, HORIZONTAL_ALIGNMENT_LEFT, -1, taille, epaisseur,
			Color(LUEUR, 0.11), TextServer.JUSTIFICATION_NONE, TextServer.DIRECTION_AUTO, TextServer.ORIENTATION_HORIZONTAL, Traits.nettete(self))
	Traits.ecrire(self, Traits.TITRE, p, texte, taille, TITRE, 0.5)


func _dessiner_panneau() -> void:
	var r := _rect_panneau()
	_fenetre(r, FOND_PAUSE)
	_dessiner_titre(_titre, Vector2(960, r.position.y + 46.5), 43)
	for i in _boutons.size():
		_dessiner_bouton(self, _rect_bouton(i), _boutons[i][0], i == _choix, _extinction if i == _ancien else 0.0, 22, 5.5)


func _dessiner_bouton(ci: CanvasItem, r: Rect2, texte: String, actif: bool, eclat: float, taille: int, biais: float) -> void:
	var teintes := BOUTON_ACTIF if actif else BOUTON_REPOS
	var forme := Traits.incline(r, biais)
	if actif:
		for k in 3:
			Traits.contour(ci, Traits.incline(r.grow(1.5 + k * 1.5), biais), Color(Color("7cc8ff"), 0.22 - k * 0.06), 3.0)
	for j in BOUTON_V.size() - 1:
		for i in BOUTON_U.size() - 1:
			var coins := PackedVector2Array()
			var couleurs := PackedColorArray()
			for c in [[i, j], [i + 1, j], [i + 1, j + 1], [i, j + 1]]:
				var v: float = BOUTON_V[c[1]]
				coins.append(forme[0].lerp(forme[3], v).lerp(forme[1].lerp(forme[2], v), BOUTON_U[c[0]]))
				couleurs.append(teintes[c[1]][c[0]].lerp(Color("a9b9bf"), eclat * 0.5))
			ci.draw_polygon(coins, couleurs)
	Traits.contour(ci, forme, Color("8fc4ea") if actif else Color("4f86a8"), 1.8)
	# À la manette, le bouton de validation précède le texte et l'ensemble reste centré.
	var icone := 33.0 if actif and get_parent().manette else 0.0
	taille = Traits.ajuster(Traits.BOUTON, texte, taille, r.size.x - 22.0 - icone)
	var x := r.get_center().x - (Traits.largeur(Traits.BOUTON, texte, taille) + icone) * 0.5
	if icone > 0.0:
		Traits.touche(ci, Vector2(x + 12.0, r.get_center().y), {"t": "joy_btn", "b": JOY_BUTTON_A}, "A")
	Traits.ecrire(ci, Traits.BOUTON, Vector2(x + icone, r.get_center().y + taille * 0.35), texte, taille, ENCRE if actif else Color("eef4fb"))


func _dessiner_bandeau() -> void:
	var bandeau := _bandeau()
	var largeurs := []
	var courant := 0
	for i in bandeau.size():
		var taille := Traits.ajuster(Traits.BOUTON, bandeau[i][1], 20, 160.0)
		largeurs.append([Traits.largeur(Traits.BOUTON, bandeau[i][1], taille) + 27.5, taille])
		if bandeau[i][0] == onglet:
			courant = i
	# Faire glisser la barre juste assez pour que l'onglet ouvert soit entier.
	var premier := 0
	while premier < courant:
		var fin := DEBUT_ONGLETS
		for i in range(premier, courant + 1):
			fin += largeurs[i][0] + 0.9
		if fin <= FIN_ONGLETS:
			break
		premier += 1
	_rects_onglets = {}
	var x := DEBUT_ONGLETS
	var i := premier
	while i < bandeau.size() and x + largeurs[i][0] <= FIN_ONGLETS:
		var r := Rect2(x, 228.7, largeurs[i][0], 34.6)
		_rects_onglets[bandeau[i][0]] = r
		if i != courant:
			_dessiner_onglet(self, r, bandeau[i][1], largeurs[i][1], false)
		x += largeurs[i][0] + 0.9
		i += 1
	if i < bandeau.size():
		# Amorce de l'onglet suivant, qui s'efface vers la droite.
		_rects_onglets[bandeau[i][0]] = Rect2(x, 228.7, 34, 34.6)
		var vide := Color("1d4a69", 0.0)
		draw_polygon(Traits.incline(Rect2(x, 228.7, 39, 34.6), 5.4), [Color("1d4a69"), vide, vide, Color("265d80")])
		draw_polyline_colors([Vector2(x + 34, 263.3), Vector2(x, 263.3), Vector2(x + 5.4, 228.7), Vector2(x + 34, 228.7)],
			[Color(BORD, 0), BORD, BORD, Color(BORD, 0)], 1.8, true)
		draw_colored_polygon([Vector2(x + 13, 239.5), Vector2(x + 24, 245.5), Vector2(x + 13, 251.5)], Color.WHITE)
	if premier > 0:
		_rects_onglets[bandeau[premier - 1][0]] = Rect2(508, 228.7, 32, 34.6)
		draw_colored_polygon([Vector2(530, 239.5), Vector2(519, 245.5), Vector2(530, 251.5)], Color.WHITE)
	if get_parent().manette:
		Traits.gachette(self, Rect2(464.5, 236, 34.5, 25.5), "LB", true)
		Traits.gachette(self, Rect2(1416.5, 236, 34.5, 25.5), "RB", false)
	else:
		Traits.capuchon(self, Vector2(1434, 248.5), "Tab")


func _dessiner_onglet(ci: CanvasItem, r: Rect2, texte: String, taille: int, actif: bool) -> void:
	var forme := Traits.incline(r, 5.4)
	var haut := Color("c7f2fd") if actif else Color("1d4a69")
	var bas := Color("e9fafc") if actif else Color("265d80")
	var c := r.get_center().x
	if actif:
		var pointe := PackedVector2Array([Vector2(c - 23, r.end.y - 1), Vector2(c + 23, r.end.y - 1), Vector2(c + 5, r.end.y + 14.5),
			Vector2(c, r.end.y + 16), Vector2(c - 5, r.end.y + 14.5)])
		for k in 4:
			Traits.contour(ci, Traits.incline(r.grow(1.0 + k * 1.6), 5.4), Color(Color("7ccfff"), 0.24 - k * 0.05), 3.0)
			ci.draw_polyline([pointe[0] + Vector2(-k, k), pointe[4] + Vector2(-k, k), pointe[3] + Vector2(0, k), pointe[2] + Vector2(k, k), pointe[1] + Vector2(k, k)],
				Color(Color("7ccfff"), 0.22 - k * 0.05), 3.0, true)
		ci.draw_colored_polygon(pointe, Color("ecfbfd"))
		Traits.contour(ci, pointe, Color("ecfbfd"), 2.0)
	ci.draw_polygon(forme, [haut, haut, bas, bas])
	Traits.contour(ci, forme, Color("e4ffff") if actif else Color("4c87ad"), 1.8)
	if actif:
		ci.draw_line(Vector2(c - 20, r.end.y), Vector2(c + 20, r.end.y), Color("ecfbfd"), 3.0)
		ci.draw_polyline([Vector2(c - 10, r.end.y + 1.5), Vector2(c, r.end.y + 8), Vector2(c + 10, r.end.y + 1.5)], ENCRE, 1.8, true)
	Traits.ecrire(ci, Traits.BOUTON, Vector2(c, r.position.y + 18 + taille * 0.34), texte, taille,
		Color("1c6a8c") if actif else Color("eef4fb"), 0.5)


func _dessiner_lignes() -> void:
	if _est_panneau():
		return
	# Le conteneur découpe les lignes. Dessiner dans le repère de l'écran.
	_contenu.draw_set_transform(-_contenu.position)
	for i in _lignes.size():
		var y := _y_ecran(i)
		if y > ZONE.position.y - 30.0 and y < ZONE.end.y + 30.0:
			_dessiner_ligne(_contenu, _lignes[i], y, i == _choix, _extinction if i == _ancien else 0.0)


func _dessiner_ligne(ci: CanvasItem, l: Dictionary, y: float, choisie: bool, eclat: float) -> void:
	var police := Traits.texte_police()
	var type: String = l["type"]
	if type == "titre":
		Traits.ecrire(ci, Traits.BOUTON, Vector2(959, y + 8), l["nom"], 23, SOUS_TITRE, 0.5)
		return
	if type == "bouton":
		_dessiner_bouton(ci, Rect2(875, y - 14.5, 258.5, 29), l["nom"], choisie, eclat, 14, 5.0)
		return
	var taille := Traits.ajuster(police, l["nom"], 17, 428.0)
	Traits.ecrire(ci, police, Vector2(COL_LIBELLE, y + taille * 0.36), l["nom"], taille, LIBELLE, 1.0)
	var vif := Color.WHITE if choisie else BORD.lerp(Color.WHITE, eclat * 0.6)
	match type:
		"curseur":
			_dessiner_curseur(ci, y, _proportion(l), choisie)
			Traits.ecrire(ci, police, Vector2(COL_VALEUR, y + 6.5), _texte_valeur(l), 18, VALEUR)
		"case":
			_dessiner_case(ci, y, bool(_lire(l)), choisie)
		"liste":
			_champ(ci, Rect2(COL_CHAMP, y - 14, 174.5, 28), _texte_valeur(l), choisie, vif, true)
		"touche":
			_dessiner_touche(ci, l, y, choisie, vif)


func _dessiner_curseur(ci: CanvasItem, y: float, t: float, choisie: bool) -> void:
	var x := lerpf(GLISSIERE.x, GLISSIERE.y, t)
	var rail := StyleBoxFlat.new()
	rail.bg_color = Color("01060c")
	rail.border_color = Color.WHITE if choisie else Color("5887a5")
	rail.set_border_width_all(2)
	rail.set_corner_radius_all(5)
	ci.draw_style_box(rail, Rect2(971, y - 5, 177, 10))
	if x - 974.0 > 1.5:
		ci.draw_rect(Rect2(974, y - 3, x - 974.0, 6), Color("0c3049", 0.9))
		ci.draw_rect(Rect2(974, y - 1.5, x - 974.0, 3), Color("e6fbff") if choisie else Color("a5d6f5"))
	if choisie:
		ci.draw_rect(Rect2(x - 6.5, y - 10.5, 13, 21), Color("7ccfff", 0.35))
	ci.draw_rect(Rect2(x - 4.3, y - 8.5, 8.6, 17), Color.WHITE if choisie else Color("588499"))
	ci.draw_rect(Rect2(x - 4.3, y - 8.5, 8.6, 17), Color.WHITE if choisie else Color("7fa9bd"), false, 1.0)


func _dessiner_case(ci: CanvasItem, y: float, cochee: bool, choisie: bool) -> void:
	var r := Rect2(COL_CHAMP, y - 12.7, 25.4, 25.4)
	var haut := Color("0a2534") if cochee or choisie else Color("00040a")
	var bas := Color("1d4558") if cochee or choisie else Color("201f22")
	Traits.degrade(ci, r.grow(-1), [[0.0, haut], [1.0, bas]])
	var bord := StyleBoxFlat.new()
	bord.draw_center = false
	bord.border_color = Color.WHITE if choisie else Color("5b8095")
	bord.set_border_width_all(2)
	bord.set_corner_radius_all(4)
	ci.draw_style_box(bord, r)
	if choisie:
		Traits.contour(ci, Traits.cadre(r.grow(2.5)), Color("7ccfff", 0.25), 3.0)
	if cochee:
		ci.draw_polyline([r.position + Vector2(6, 12.5), r.position + Vector2(10.7, 17.8), r.position + Vector2(19.5, 7.6)],
			Color("e6ffff"), 4.2, true)


func _champ(ci: CanvasItem, r: Rect2, texte: String, choisie: bool, vif: Color, fleche: bool) -> void:
	var bas := Color("12394d") if choisie else Color("201f22")
	Traits.degrade(ci, r, [[0.0, Color("00050c")], [1.0, bas]])
	if fleche:
		var b := Rect2(r.end.x - 28, r.position.y, 28, 28)
		if choisie:
			ci.draw_rect(b, Color.WHITE)
		else:
			Traits.degrade(ci, b, [[0.0, Color("5c8ba7")], [1.0, Color("41647b")]])
		var c := b.get_center() + Vector2(0, 0.5)
		ci.draw_colored_polygon([c + Vector2(-7, -4.5), c + Vector2(7, -4.5), c + Vector2(0, 5)], Color("2387a8") if choisie else Color("050d16"))
	if choisie:
		Traits.contour(ci, Traits.cadre(r.grow(2.0)), Color("7ccfff", 0.22), 3.0)
	Traits.contour(ci, Traits.cadre(r), vif, 1.8)
	var taille := Traits.ajuster(Traits.texte_police(), texte, 18, r.size.x - (36.0 if fleche else 12.0))
	Traits.ecrire(ci, Traits.texte_police(), Vector2(r.position.x + 4, r.get_center().y + 6), texte, taille, VALEUR)


func _dessiner_touche(ci: CanvasItem, l: Dictionary, y: float, choisie: bool, vif: Color) -> void:
	var r := Rect2(COL_CHAMP, y - 14, 240, 28)
	var ecoute := choisie and not _attente.is_empty()
	_champ(ci, r, "…" if ecoute else "", choisie, vif, false)
	if ecoute:
		return
	var liste: Array = get_parent().reglages.liaisons[l["action"]].get(l["colonne"], [])
	if liste.is_empty():
		Traits.ecrire(ci, Traits.texte_police(), Vector2(r.position.x + 8, y + 6), "Aucune", 17, Color("85849a"))
		return
	var x := r.position.x + 8.0
	for k in mini(liste.size(), 2):
		var nom := Reglages.nom_entree(liste[k])
		var large := Traits.largeur_touche(liste[k], nom)
		Traits.touche(ci, Vector2(x + large * 0.5, y), liste[k], nom)
		x += large + 8.0


func _rect_ascenseur() -> Rect2:
	var h := 542.0 * clampf(_contenu.size.y / _hauteur_contenu, 0.1, 1.0)
	var t := _defil / _defil_max() if _defil_max() > 0.0 else 0.0
	return Rect2(1432.5, 295.0 + (542.0 - h) * t, 18, h)


func _rect_liste() -> Rect2:
	var y := _y_ecran(_liste_ligne) + 14.0
	var h: float = _lignes[_liste_ligne]["options"].size() * 30.0
	if y + h > ZONE.end.y:
		y -= h + 28.0
	return Rect2(COL_CHAMP, y, 174.5, h)


func _option_sous(p: Vector2) -> int:
	var r := _rect_liste()
	return int((p.y - r.position.y) / 30.0) if r.has_point(p) else -1


func _dessiner_dessus() -> void:
	if _est_panneau():
		return
	var ci := _dessus
	# L'onglet ouvert déborde sur la zone par sa pointe.
	for info in _bandeau():
		if info[0] == onglet and _rects_onglets.has(onglet):
			_dessiner_onglet(ci, _rects_onglets[onglet], info[1], Traits.ajuster(Traits.BOUTON, info[1], 20, 160.0), true)
	if _defil_max() > 0.0:
		var rail := StyleBoxFlat.new()
		rail.bg_color = Color("020308")
		rail.set_corner_radius_all(11)
		ci.draw_style_box(rail, Rect2(1430, 293, 23, 546))
		var r := _rect_ascenseur()
		var haut := Color("46a3e0")
		var bas := Color("204c6e")
		var c := r.get_center().x
		ci.draw_circle(Vector2(c, r.position.y + 9), 9, haut, true, -1.0, true)
		ci.draw_circle(Vector2(c, r.end.y - 9), 9, bas, true, -1.0, true)
		Traits.degrade(ci, Rect2(r.position + Vector2(0, 9), r.size - Vector2(0, 18)), [[0.0, haut], [0.5, Color("29618a")], [1.0, bas]])
		ci.draw_polyline([Vector2(c - 5, r.position.y + 10), Vector2(c, r.position.y + 5), Vector2(c + 5, r.position.y + 10)], Color("061320"), 2.0, true)
		ci.draw_polyline([Vector2(c - 5, r.end.y - 10), Vector2(c, r.end.y - 5), Vector2(c + 5, r.end.y - 10)], Color("061320"), 2.0, true)
	_dessiner_pied(ci)
	if _liste >= 0:
		_dessiner_liste(ci)


func _dessiner_liste(ci: CanvasItem) -> void:
	var police := Traits.texte_police()
	var r := _rect_liste()
	var options: Array = _lignes[_liste_ligne]["options"]
	ci.draw_rect(r, Color("050b14"))
	for k in options.size():
		var o := Rect2(r.position + Vector2(0, k * 30.0), Vector2(r.size.x, 30))
		if k == _liste:
			Traits.degrade(ci, o, [[0.0, Color("b4dde9")], [1.0, Color("d4e6eb")]])
		Traits.ecrire(ci, police, o.position + Vector2(8, 21), options[k][1], Traits.ajuster(police, options[k][1], 18, r.size.x - 16.0),
			ENCRE if k == _liste else VALEUR)
	Traits.contour(ci, Traits.cadre(r), Color("9fd6ee"), 1.8)


## Touches du bas : [liaison, nom, texte].
func _actions_pied() -> Array:
	var manette: bool = get_parent().manette
	if not _attente.is_empty():
		return [[{}, "Start" if manette else "Échap", "ANNULER"], [{}, "Retour" if manette else "Suppr", "EFFACER"]]
	return [
		[{"t": "joy_btn", "b": JOY_BUTTON_B} if manette else {}, "B" if manette else "Échap", "RETOUR"],
		[{"t": "joy_btn", "b": JOY_BUTTON_X} if manette else {}, "X", "PAR DÉFAUT"],
	]


## Bornes horizontales de chaque action du bas, pour le dessin et les clics.
func _rects_pied() -> Array[Vector2]:
	var bornes: Array[Vector2] = []
	var x := 467.0
	for t in _actions_pied():
		var l := Traits.largeur_touche(t[0], t[1]) + 11.0 + Traits.largeur(Traits.texte_police(), t[2], 18)
		bornes.append(Vector2(x, x + l))
		x += l + 25.0
	return bornes


func _dessiner_pied(ci: CanvasItem) -> void:
	var police := Traits.texte_police()
	var actions := _actions_pied()
	var bornes := _rects_pied()
	for i in actions.size():
		var l := Traits.largeur_touche(actions[i][0], actions[i][1])
		Traits.touche(ci, Vector2(bornes[i].x + l * 0.5, 892), actions[i][0], actions[i][1])
		Traits.ecrire(ci, police, Vector2(bornes[i].y, 898), actions[i][2], 18, LIBELLE, 1.0)
	var aide := _message
	if aide == "" and _choix >= 0:
		aide = _lignes[_choix]["aide"]
	var x := maxf(bornes[-1].y + 25.0, 781.0)
	var lignes := _couper(police, aide, 19, minf(612.0, 1448.0 - x))
	for i in mini(lignes.size(), 2):
		Traits.ecrire(ci, police, Vector2(x, (898.5 if lignes.size() == 1 else 885.0) + i * 26.5), lignes[i], 19, VALEUR)


func _couper(police: Font, texte: String, taille: int, maximum: float) -> PackedStringArray:
	var lignes := PackedStringArray()
	var ligne := ""
	for mot in texte.split(" ", false):
		var essai := mot if ligne == "" else ligne + " " + mot
		if ligne != "" and Traits.largeur(police, essai, taille) > maximum:
			lignes.append(ligne)
			ligne = mot
		else:
			ligne = essai
	if ligne != "":
		lignes.append(ligne)
	return lignes
