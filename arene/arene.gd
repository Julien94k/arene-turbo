extends Node3D
## Entraînement libre ou match contre les bots. Les actions dédiées disparaissent avec la scène.
const Sim := preload("res://arene/simulation.gd")
const Decor := preload("res://arene/decor.gd")
const Compteur := preload("res://arene/compteur.gd")
const Menu := preload("res://arene/menu_arene.gd")
const Reglages := preload("res://arene/reglages_arene.gd")
const Partie := preload("res://arene/partie.gd")
const Affichage := preload("res://arene/affichage_partie.gd")
const TableauScores := preload("res://arene/tableau_scores.gd")
const Rejeu := preload("res://arene/rejeu.gd")
const Accueil := preload("res://arene/accueil.gd")
const Bruitage := preload("res://arene/bruitage.gd")
const SHADER_VITESSE := preload("res://arene/vitesse.gdshader")

var sim := Sim.new()
var decor := Decor.new()
var camera := Camera3D.new()
var police := SystemFont.new()
var compteur := Compteur.new()
var menu := Menu.new()
var accueil := Accueil.new()
var reglages := Reglages.new()
var son := Bruitage.new()
var partie: Partie # nul en jeu libre
var affichage := Affichage.new()
var scores := TableauScores.new()
var rejeu := Rejeu.new()
var _sim_match: Sim # pendant un replay, sim est la copie qui déroule le but et la vraie attend ici
var _suivi_match := true
var _place_vue := 0 # voiture suivie par la caméra : le joueur, ou le buteur pendant un replay
var _voile_vitesse := ColorRect.new()
var _mat_vitesse := ShaderMaterial.new()
var suivi := true
var pause := false
var manque_place := 0.0
var manette := false
var vue_arriere := false

var _axe_auto := Vector3.FORWARD  # direction du bras en caméra voiture
var _vue_auto := Vector3.FORWARD  # direction de la vue : en vol, elle suit le bras avec retard
var _suite_vue := 0.0             # vivacité de ce suivi
var _traine := 0.0                # décalage latéral du bras en virage, en radians
var _elargi := 0.0                # élargissement du champ en supersonique, de 0 à 1
var _reprise := 0.0               # vivacité du cap, croît avec le temps passé au sol
var _vit_axe := Vector3.ZERO      # vitesse de rotation de _axe_auto
var _elan_axe := Vector3.ZERO     # celle qu'il avait au pied du mur, prolongée un instant
var _appui := 0                   # 0 en vol, 1 au sol, 2 sur un mur ou au plafond
var _normale := Vector3.UP        # axe du pivot : vertical, ou normale du mur
var _roulis := 0.0
var _recul_auto := 0.0
var _cap_balle := 0.0
var _vue_balle := 0.0
var _montee := 0.0                # le pivot monte quand le ballon quitte l'horizon, en caméra ballon
var _recul_balle := 0.0
var _centre_prec := Vector3.ZERO
var _ballon_prec := Vector3.ZERO
var _poids_ballon := 1.0
var _suivi_prec := true
var _ecart_caps := 0.0
var _regard_x := 0.0
var _regard_y := 0.0
var _arriere := 0.0
var _saut_demande := false
var _depart_vu := &""
var _reste := 0.0
var _temps := 0.0
var _volant := 0.0
var _msaa: int
var _vsync: int
var _hitbox := MeshInstance3D.new()
var _auto_prec := Transform3D.IDENTITY
var _balle_prec := Transform3D.IDENTITY
var _franchissement := 0.0
var _etait_super := false
var _boost_lisse := 0.0
var _super_lisse := 0.0
var _secousse := 0.0
var _phase_secousse := 0.0
var _au_sol_prec := true
var _vy_prec := 0.0


func _ready() -> void:
	if not sim.disponible():
		set_process(false)
		set_process_input(false)
		get_tree().quit(1)
		return
	_msaa = get_viewport().msaa_3d
	_vsync = DisplayServer.window_get_vsync_mode()
	reglages.charger()
	reglages.appliquer_input_map()
	add_child(decor)
	_creer_hitbox()
	decor.installer_dalles(sim.dalles)
	sim.frappe.connect(decor._sillage.frapper)
	sim.frappe.connect(_sur_frappe)
	sim.propulsion.connect(decor._sillage.propulser)
	sim.propulsion.connect(_sur_propulsion)
	add_child(camera)
	camera.near = 0.06
	camera.far = 190
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	_mat_vitesse.shader = SHADER_VITESSE
	_voile_vitesse.material = _mat_vitesse
	_voile_vitesse.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_voile_vitesse.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_voile_vitesse)
	police.font_names = PackedStringArray(["Segoe UI", "Noto Sans", "DejaVu Sans"])
	police.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	police.font_weight = 600
	add_child(compteur)
	add_child(affichage)
	add_child(scores)
	add_child(accueil)
	add_child(menu)
	add_child(son)
	actualiser_commandes()
	actualiser_divers()
	decor.habiller(reglages.garage)
	ouvrir_accueil()
	if "--test-export" in OS.get_cmdline_user_args():
		preload("res://arene/verification_export.gd").verifier.call_deferred(self)


func _exit_tree() -> void:
	if not sim.disponible():
		return
	get_viewport().msaa_3d = _msaa as Viewport.MSAA
	DisplayServer.window_set_vsync_mode(_vsync as DisplayServer.VSyncMode)
	reglages.nettoyer_input_map()
	if not Jeu.commandes_simulees:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## En jeu, la souris disparaît et reste dans la fenêtre, comme dans Rocket League. Dans les menus elle ne se montre
## que si on s'en sert : la manette la cache, un geste de souris ou une touche du clavier la rend.
static func mode_souris(en_menu: bool, a_la_manette: bool, premier_plan := true) -> Input.MouseMode:
	if not premier_plan:
		return Input.MOUSE_MODE_VISIBLE
	if not en_menu:
		return Input.MOUSE_MODE_CONFINED_HIDDEN
	return Input.MOUSE_MODE_HIDDEN if a_la_manette else Input.MOUSE_MODE_VISIBLE


func _regler_souris() -> void:
	if Jeu.commandes_simulees:
		return
	var mode := mode_souris(pause, manette, get_window().has_focus())
	if Input.mouse_mode != mode:
		Input.mouse_mode = mode


func _engager() -> void:
	_replacer(randi_range(0, Sim.ENGAGEMENTS.size() - 1))


func _replacer(index := 0) -> void:
	var depart: Array = Sim.ENGAGEMENTS[index]
	sim.replacer(depart[0], depart[1], Sim.CENTRE, 33.3)
	_recaler()


## Après une remise en place : effets éteints et caméra posée sans élan.
func _recaler() -> void:
	decor.reinitialiser_effets()
	compteur.recaler()
	son.taire()
	manque_place = 0.0
	_reste = 0.0
	_ecart_caps = 0.0
	_cap_balle = 0.0
	_poids_ballon = 1.0 if suivi else 0.0
	_regard_x = 0.0
	_regard_y = 0.0
	_arriere = 0.0
	vue_arriere = false
	_saut_demande = false
	_memoriser_poses()
	_franchissement = 0.0
	_etait_super = false
	_boost_lisse = 0.0
	_super_lisse = 0.0
	_secousse = 0.0
	_au_sol_prec = sim.au_sol
	_vy_prec = 0.0
	_afficher(0.0)


## Menu principal et garage : la voiture pose sur la pelouse, la partie en cours s'arrête.
func ouvrir_accueil() -> void:
	son.arreter()
	_quitter_partie()
	pause = true
	_voile_vitesse.visible = false
	menu.fermer()
	sim.replacer(Vector3(-6, 0.17, 24), deg_to_rad(-55), Sim.CENTRE)
	_recaler()
	compteur.queue_redraw()
	accueil.ouvrir()


func _quitter_partie() -> void:
	_fermer_rejeu()
	rejeu.vider()
	if partie:
		partie.quitter()
	partie = null
	decor.installer_bots([])


func lancer_match() -> void:
	accueil.fermer()
	_quitter_partie()
	var noms := Partie.NOMS.duplicate()
	noms.shuffle()
	var d: Dictionary = reglages.divers
	partie = Partie.new(sim, int(d["format"]), float(d["niveau_bots"]), float(d["duree"]), noms)
	if partie.phase == &"impossible":
		push_error("Bots indisponibles. Voir turbo/README.md pour recompiler la bibliothèque.")
		jeu_libre()
		return
	decor.installer_bots(sim.autres)
	partie.montrer_buts = true
	partie.engagement.connect(func():
		rejeu.vider()
		_recaler())
	partie.but.connect(_sur_but)
	partie.ralenti.connect(_lancer_rejeu)
	affichage.commencer(partie)
	partie.fin.connect(_sur_fin)
	partie.engager()
	definir_pause(false)


func jeu_libre() -> void:
	accueil.fermer()
	_quitter_partie()
	actualiser_commandes()
	_engager()
	definir_pause(false)


func _sur_propulsion(genre: StringName) -> void:
	if _place_vue > 0:
		return
	son.propulser(genre)
	if genre == &"reset":
		vibrer(0.8, 0.25, 0.14)


func _sur_frappe(_point: Vector3, _normale: Vector3, impact: float, _elan: Vector3, place: int) -> void:
	son.frapper(impact, _sujet().position.distance_to(sim.ballon) - 1.2 if place != _place_vue else 0.0)
	if place == 0:
		var force := clampf(impact / 22.0, 0.0, 1.0)
		vibrer(0.3 + 0.7 * force, force, 0.07 + 0.11 * force)


## Vibration de la manette, si elle est activée dans l'onglet Commandes. leger et lourd : les deux moteurs, de 0 à 1.
func vibrer(leger: float, lourd: float, duree: float) -> void:
	if not manette or rejeu.actif or not bool(reglages.commandes["vibrations"]) or Jeu.commandes_simulees:
		return
	var gain := float(reglages.commandes["force_vibrations"])
	for id in Input.get_connected_joypads():
		# Un choc en cours n'est pas coupé par le léger bourdonnement du turbo.
		if Input.get_joy_vibration_remaining_duration(id) > duree:
			continue
		Input.start_joy_vibration(id, clampf(leger * gain, 0.0, 1.0), clampf(lourd * gain, 0.0, 1.0), duree)


func _sur_but(camp: int, _place: int) -> void:
	rejeu.noter_but()
	_exploser_but(camp)


func _exploser_but(camp: int) -> void:
	decor._sillage.exploser(Vector3(sim.ballon.x, sim.ballon.y, signf(sim.ballon.z) * Sim.LONGUEUR), decor.COULEURS[camp], 2.0)
	Audio.jouer("but_pour" if camp == 0 else "but_contre")


## La célébration est finie : revoir le but en vue ballon depuis la voiture du buteur.
func _lancer_rejeu() -> void:
	if not rejeu.pret() or not bool(reglages.divers["replays"]):
		partie.reprendre()
		return
	_sim_match = sim
	sim = rejeu.ouvrir(sim)
	sim.frappe.connect(decor._sillage.frapper)
	sim.frappe.connect(_sur_frappe)
	sim.propulsion.connect(decor._sillage.propulser)
	sim.propulsion.connect(_sur_propulsion)
	# But contre son camp sans touche du camp qui marque : suivre celui qui a touché le ballon en dernier.
	var b: Dictionary = partie.but_marque
	_place_vue = maxi(0, b.place if b.place >= 0 else partie.dernier[1 - b.camp])
	_suivi_match = suivi
	suivi = true
	_recaler()


## Rend la main à la vraie simulation, sans rien décider du match.
func _fermer_rejeu() -> void:
	if not rejeu.actif:
		return
	rejeu.fermer()
	sim = _sim_match
	_sim_match = null
	_place_vue = 0
	suivi = _suivi_match


func passer_rejeu() -> void:
	if rejeu.actif:
		_fermer_rejeu()
		partie.reprendre()


func _avancer_rejeu(delta: float) -> void:
	_reste += minf(delta, 0.1)
	while _reste >= Sim.PAS:
		_reste -= Sim.PAS
		_temps += Sim.PAS
		_memoriser_poses()
		var avant_pas := sim.vitesse
		var delais_prec := sim.delais
		var demolie := sim.demolie
		var vu := _sujet()
		var vu_demoli: bool = vu.demolie
		var but := rejeu.avancer()
		if _place_vue > 0 and vu.depart != &"" and vu.depart != _depart_vu:
			son.propulser(vu.depart)
		_depart_vu = vu.depart if _place_vue > 0 else &""
		_suivre_pas(avant_pas, delais_prec, demolie)
		if but:
			_exploser_but(partie.but_marque.camp)
		if vu_demoli and not vu.demolie:
			_memoriser_poses()
			_afficher(0.0)
		if rejeu.fini():
			passer_rejeu()
			return
	_volant = rejeu.volant()
	son.actualiser(_sujet(), delta)
	_afficher(delta, clampf(_reste / Sim.PAS, 0.0, 1.0))


## Voiture suivie par la caméra. Celle d'un autre joueur porte les mêmes noms que l'état du joueur.
func _sujet() -> RefCounted:
	return sim if _place_vue <= 0 or _place_vue > sim.autres.size() else sim.autres[_place_vue - 1]


func _sur_fin(gagnant: int) -> void:
	Audio.jouer("victoire" if gagnant == 0 else "defaite")
	definir_pause(true, "fin")


func definir_pause(actif: bool, onglet := "pause") -> void:
	pause = actif
	_saut_demande = false
	_voile_vitesse.visible = not pause
	if pause:
		menu.ouvrir(onglet)
	else:
		menu.fermer()
	compteur.queue_redraw()


func actualiser_camera_apercu() -> void:
	if not accueil.actif:
		_afficher(0.0)


func actualiser_commandes() -> void:
	sim.definir_boost_infini(partie == null and bool(reglages.commandes["boost_infini"]))
	compteur.queue_redraw()


## Applique les onglets Entraînement, Interface, Streams, Audio et Vidéo.
func actualiser_divers() -> void:
	var d: Dictionary = reglages.divers
	_hitbox.visible = bool(d["hitbox"])
	son.regler_volume(float(d["volume"]) / 100.0)
	var niveaux := {0: Viewport.MSAA_DISABLED, 2: Viewport.MSAA_2X, 4: Viewport.MSAA_4X, 8: Viewport.MSAA_8X}
	get_viewport().msaa_3d = niveaux[int(d["anticrenelage"])]
	if not Jeu.commandes_simulees:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if bool(d["vsync"]) else DisplayServer.VSYNC_DISABLED)
	compteur.queue_redraw()


func _creer_hitbox() -> void:
	var aretes := ImmediateMesh.new()
	aretes.surface_begin(Mesh.PRIMITIVE_LINES)
	var d := Sim.DEMI_BOITE
	for axe in 3:
		for i in [-1.0, 1.0]:
			for j in [-1.0, 1.0]:
				for bout in [-1.0, 1.0]:
					var p := Vector3.ZERO
					p[axe] = d[axe] * bout
					p[(axe + 1) % 3] = d[(axe + 1) % 3] * i
					p[(axe + 2) % 3] = d[(axe + 2) % 3] * j
					aretes.surface_add_vertex(p)
	aretes.surface_end()
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.albedo_color = Color("ffe14a")
	matiere.no_depth_test = true
	_hitbox.mesh = aretes
	_hitbox.material_override = matiere
	_hitbox.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	decor.auto.add_child(_hitbox)


func quitter() -> void:
	get_tree().quit()


## Commandes du ballon partagées par les raccourcis et le menu.
func placer_ballon(mode: StringName) -> void:
	manque_place = 0.0 if sim.placer_ballon(mode) else 1.2
	if manque_place == 0.0:
		decor._sillage.effacer_frappe()
	_balle_prec = Transform3D(sim.rotation_ballon, sim.ballon)


func _input(e: InputEvent) -> void:
	if e.is_echo():
		return
	if e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.4):
		manette = true
	elif e is InputEventKey or e is InputEventMouseButton or (pause and e is InputEventMouseMotion and e.relative.length() > 2.0):
		manette = false
	if e.is_action("arene_scores") and not pause:
		get_viewport().set_input_as_handled() # Tab ne doit rien ouvrir d'autre
	if pause:
		if accueil.gerer_entree(e) or (menu.visible and menu.gerer_entree(e)):
			get_viewport().set_input_as_handled()
			return
		if not accueil.actif and e.is_action_pressed("arene_pause"):
			definir_pause(false)
			get_viewport().set_input_as_handled()
			return
		return
	if e.is_action_pressed("arene_pause"):
		definir_pause(true)
	elif rejeu.actif:
		# Un saut encore en cours à la fin de la célébration ne doit pas passer le replay.
		if e.is_action_pressed("arene_passer") and rejeu.temps > 0.4:
			passer_rejeu()
	elif partie == null and e.is_action_pressed("arene_replacer"):
		_engager()
	else:
		for mode in ["devant", "capot", "passe", "air"]:
			if partie == null and e.is_action_pressed("arene_" + mode):
				placer_ballon(mode)
				return
		if e.is_action_pressed("arene_camera"):
			if bool(reglages.camera["bascule_ballon"]):
				suivi = not suivi
			else:
				suivi = true
		elif e.is_action_released("arene_camera") and not bool(reglages.camera["bascule_ballon"]):
			suivi = false
		if e.is_action_pressed("arene_saut"):
			_saut_demande = true


func _notification(quoi: int) -> void:
	if quoi == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready() and not Jeu.commandes_simulees:
		if not pause:
			definir_pause(true)


func _process(delta: float) -> void:
	son.pauser(pause)
	_regler_souris()
	if pause:
		return
	if rejeu.actif:
		_avancer_rejeu(delta)
		return
	if not bool(reglages.camera["bascule_ballon"]):
		suivi = Input.is_action_pressed("arene_camera")
	manque_place = maxf(0.0, manque_place - delta)
	if partie == null:
		delta *= float(reglages.divers["vitesse"]) / 100.0
	var gaz := Input.get_axis("arene_freiner", "arene_accelerer")
	var roulis_dir := Input.get_axis("arene_roulis_g", "arene_roulis_d")
	var sens_dir := float(reglages.commandes["sens_direction"])
	var sens_air := float(reglages.commandes["sens_air"])
	var volant_sol := _axe("gauche", "droite", sens_dir)
	var volant_air := _axe("gauche", "droite", sens_air)
	var tangage := _axe("haut", "bas", sens_air)
	if bool(reglages.commandes["inverser_tangage"]):
		tangage = -tangage
	# Le seuil d'esquive se mesure sur le stick avant la zone morte et la sensibilité.
	var brut_x := _axe_brut("gauche", "droite")
	var brut_y := _axe_brut("haut", "bas")
	var amplitude_esquive := Vector2(brut_x, brut_y).length()
	var zone_esquive := float(reglages.commandes["zone_esquive"])
	var tonneau_libre := Input.is_action_pressed("arene_tonneau")
	var saut := Input.is_action_pressed("arene_saut")
	var boost := Input.is_action_pressed("arene_boost")
	var glisse := Input.is_action_pressed("arene_deraper")
	_volant = volant_sol
	var impact := 0.0
	var choc_sol := false
	_reste += minf(delta, 0.1)
	while _reste >= Sim.PAS:
		if partie and not partie.joue():
			var avant := ceili(partie.attente)
			partie.patienter(Sim.PAS)
			if partie.phase == &"decompte" and ceili(partie.attente) != avant:
				son.jouer("decompte")
			elif partie.phase == &"jeu":
				son.jouer("engagement")
			_saut_demande = false
			_reste -= Sim.PAS
			_temps += Sim.PAS
			continue
		var demolie := sim.demolie
		var poussee := 1.0 if boost and sim.reserve > 0 and sim.au_sol else gaz
		var volant_pas := volant_sol
		var lacet_pas := volant_sol
		var tangage_pas := tangage
		var roulis_pas := roulis_dir
		if not sim.au_sol:
			if tonneau_libre:
				lacet_pas = 0.0
				roulis_pas = clampf(roulis_dir + volant_air, -1.0, 1.0)
			else:
				lacet_pas = volant_air
			if _saut_demande and maxf(amplitude_esquive, absf(roulis_dir)) < zone_esquive:
				lacet_pas = 0.0
				tangage_pas = 0.0
				roulis_pas = 0.0
		_memoriser_poses()
		var avant_pas := sim.vitesse
		var delais_prec := sim.delais
		sim.avancer(poussee, volant_pas, tangage_pas, roulis_pas, _saut_demande, saut, boost, glisse, lacet_pas)
		if partie:
			rejeu.garder(sim.brut)
		if demolie and not sim.demolie:
			_memoriser_poses()
			_afficher(0.0)
		choc_sol = _suivre_pas(avant_pas, delais_prec, demolie) or choc_sol
		impact = maxf(impact, sim.impact)
		_saut_demande = false
		_reste -= Sim.PAS
		_temps += Sim.PAS
		if partie:
			partie.avancer()
			if pause or rejeu.actif: # fin du match, ou but à revoir
				return
	if partie: # les frappes des autres s'entendent selon la distance
		impact /= 1.0 + maxf(0.0, sim.position.distance_to(sim.ballon) - 4.0) / 18.0
	if bool(reglages.camera["secousses"]):
		if impact > 5.0:
			_secousse = maxf(_secousse, clampf((impact - 4.0) * 0.015, 0.0, 0.14))
		if choc_sol:
			_secousse = maxf(_secousse, 0.06)
	else:
		_secousse = 0.0
	son.actualiser(sim, delta)
	if sim.turbo:
		vibrer(0.16, 0.0, 0.06)
	_afficher(delta, clampf(_reste / Sim.PAS, 0.0, 1.0))


## Effets et sons d'un pas déjà calculé, en jeu comme pendant un replay. Vrai si la voiture retombe d'assez haut pour secouer la vue.
func _suivre_pas(avant_pas: Vector3, delais_prec: PackedFloat32Array, demolie: bool) -> bool:
	var choc := false
	var vu := _sujet()
	if sim.demolie and not demolie:
		decor._sillage.exploser(sim.position, decor.COULEURS[0], 0.45)
		Audio.jouer("demolition")
	if sim.au_sol and not _au_sol_prec and not sim.sur_ballon:
		# Vitesse vers la surface touchée, sol comme mur.
		var chute := -avant_pas.dot(sim.axes.y)
		decor._sillage.poser(sim.position - sim.axes.y * 0.17, sim.axes.y, chute)
		if vu == sim:
			son.receptionner(chute)
			vibrer(0.0, clampf(chute / 16.0, 0.0, 0.8), 0.10)
		choc = _vy_prec < -7.0
	if not sim.contact:
		son.rebondir(sim.impact, vu.position.distance_to(sim.ballon))
	for k in sim.delais.size():
		if sim.delais[k] > 0.0 and delais_prec[k] == 0.0:
			var ecart: float = sim.dalles[k].distance_to(vu.position)
			if ecart < 3.2:
				son.jouer("sphere" if sim.dalles[k].y > 0.0 else "dalle", -4.0)
				vibrer(0.35, 0.0, 0.08)
	_au_sol_prec = sim.au_sol
	_vy_prec = sim.vitesse.y
	return choc


func _memoriser_poses() -> void:
	_auto_prec = Transform3D(sim.axes, sim.position)
	_balle_prec = Transform3D(sim.rotation_ballon, sim.ballon)
	for v in sim.autres:
		v.pose_prec = Transform3D(v.axes, v.position)


func _axe_brut(negatif: StringName, positif: StringName) -> float:
	return Input.get_action_raw_strength("arene_" + positif) - Input.get_action_raw_strength("arene_" + negatif)


func _axe(negatif: StringName, positif: StringName, sensibilite := 1.0) -> float:
	var brut := _axe_brut(negatif, positif)
	var morte := float(reglages.commandes["zone_morte"])
	var utile := clampf((absf(brut) - morte) / maxf(1.0 - morte, 0.01), 0.0, 1.0)
	return signf(brut) * clampf(utile * sensibilite, 0.0, 1.0)


func _pivot_manette(stick: Vector2) -> Vector2:
	var seuil := float(reglages.commandes["zone_camera"])
	var amplitude := clampf((stick.length() - seuil) / (1.0 - seuil), 0.0, 1.0)
	return stick.normalized() * amplitude


func fov_vertical(fov_horizontal: float) -> float:
	var taille := get_viewport().get_visible_rect().size if is_inside_tree() else Jeu.ECRAN
	var aspect := taille.x / taille.y if taille.y > 0.0 else (16.0 / 9.0)
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(fov_horizontal * 0.5)) / aspect))


# Lois de la caméra de Rocket League, mesurées image par image sur deux vidéos de jeu et leurs
# replays (docs/camera.md). L'œil est au bout d'un bras droit qui part d'un pivot
# placé à la hauteur réglée au-dessus de la voiture, et il regarde dans l'axe de ce bras.
# Caméra ballon, en degrés : la vue reste à l'angle réglé tant que la balle est à moins
# d'une vingtaine de degrés de l'horizon. VUE_BALLON est donnée pour l'angle de -3° de la vidéo.
const ELEVATIONS: Array[float] = [-85, -70, -60, -50, -40, -35, -30, -25, -20, -10, 0, 10, 20, 25, 30, 35, 40, 45, 60, 85]
const VUE_BALLON: Array[float] = [-77.3, -61.3, -50.6, -42.9, -33.6, -18.3, -13, -5.7, -3.3, -3, -3, -3, -2, 1.4, 8.3, 15.7, 26.3, 35.5, 47.8, 68.6]
# Le pivot monte de 53 cm par radian d'écart entre le ballon et l'horizon, au-dessus comme en dessous.
const MONTEE_PIVOT := 0.53
# Retard de la caméra ballon, le même en cap et en pente : 63 % du chemin en un neuvième de seconde.
const SUITE_BALLON := 9.0
# Vue voiture : le pivot passe de la verticale à la normale du mur, et retour, en une bonne demi-seconde.
const SUITE_PIVOT := 1.8


func _courbe(reperes: Array[float], valeurs: Array[float], angle: float) -> float:
	var e := clampf(rad_to_deg(angle), reperes[0], reperes[-1])
	var i := 1
	while e > reperes[i]:
		i += 1
	return deg_to_rad(remap(e, reperes[i-1], reperes[i], valeurs[i-1], valeurs[i]))


# L'œil s'arrête à 12 cm du sol, sans à-coup.
func _butee(y: float) -> float:
	var marge := 0.12
	var u := clampf(y / (2.0 * marge), 0.0, 1.0)
	return y if u >= 1.0 else marge + marge * u * u


# Allongement du bras, proportionnel à la vitesse vers l'avant de la vue, le même dans les deux
# caméras. Il raccourcit, en plus doux, quand la voiture vient vers la caméra.
func _allonge(v: float, souplesse: float) -> float:
	var course := 0.0447 * souplesse * absf(v)
	return course if v >= 0.0 else -minf(0.6 * course, 0.5)


func _cap_de(v: Vector3) -> float:
	return atan2(-v.x, -v.z)


func _axe_vue(cap: float, pente: float) -> Vector3:
	return Vector3(-sin(cap) * cos(pente), sin(pente), -cos(cap) * cos(pente))


# Direction que vise la caméra voiture. Au sol elle suit le nez, sur un mur la trajectoire,
# en vol la vitesse. `chute` est l'angle réglé, ramené à la longueur courante du bras.
func _cible_auto(voiture: Transform3D, chute: float) -> Vector3:
	var vu := _sujet()
	var v: Vector3 = vu.vitesse
	var vitesse := v.length()
	if not vu.au_sol:
		if vitesse < 0.05:
			return _axe_auto
		return Vector3(v.x, v.y * 0.51, v.z).normalized()
	var n := voiture.basis.y
	var nez := -voiture.basis.z
	var glisse := (v - n * v.dot(n)).normalized()
	var avance := v.dot(nez) > 0.0
	if n.y > 0.95:
		var poids := 0.64 * pow(minf(vitesse / 14.0, 1.2), 2.0) if avance else 0.0
		var d := nez.lerp(glisse, poids)
		d.y = 0.0
		d = d.normalized()
		d.y = chute
		return d
	var direction := glisse if avance and vitesse > 1.5 else nez
	# En montant ou en descendant un mur, la vue garde un peu de recul sur la pente.
	var mur := 1.0 - absf(n.y)
	direction -= n * (0.37 * direction.y * mur)
	direction.y += 0.041 * mur
	return (direction + n * chute * absf(n.y)).normalized()


func _afficher(delta: float, fraction := 1.0) -> void:
	# La voiture, la balle et la caméra observent le même instant entre deux pas à 120 Hz.
	var voiture := _auto_prec.interpolate_with(Transform3D(sim.axes, sim.position), fraction)
	var ballon := _balle_prec.interpolate_with(Transform3D(sim.rotation_ballon, sim.ballon), fraction)
	var vu := _sujet()
	var suivie := voiture if vu == sim else (vu.pose_prec as Transform3D).interpolate_with(Transform3D(vu.axes, vu.position), fraction)
	var elan: Vector3 = vu.vitesse
	var au_sol: bool = vu.au_sol
	var supersonique: bool = vu.supersonique
	var centre := suivie.origin
	_franchissement = maxf(0.0, _franchissement - delta)
	if supersonique and not _etait_super and delta > 0.0:
		_franchissement = 0.30
		son.passer()
		vibrer(0.5, 0.3, 0.16)
	_etait_super = supersonique
	var cam: Dictionary = reglages.camera
	var dist_base := float(cam["distance"]) / 100.0
	var haut_base := float(cam["hauteur"]) / 100.0
	var angle_rad := deg_to_rad(float(cam["angle"]))
	var rigidite := float(cam["rigidite"])
	var pivot_vit := float(cam["pivot"])
	var trans_vit := float(cam["transition"])
	var vitesse := elan.length()

	# Lissage des états d'accélération et de vitesse supersonique (effets visuels + caméra).
	var cible_boost := 1.0 if vu.turbo else 0.0
	var cible_super := 1.0 if supersonique else 0.0
	var amorti := 1.0 if delta <= 0.0 else 1.0 - exp(-lerpf(6.5, 15.0, rigidite) * delta)
	_boost_lisse = lerpf(_boost_lisse, cible_boost, amorti)
	_super_lisse = lerpf(_super_lisse, cible_super, amorti)

	# Recul : il dépend de la vitesse vers l'avant de la vue, pas de la vitesse totale.
	var souplesse := (1.0 - rigidite) / 0.65
	var axe_b := Vector3.FORWARD.rotated(Vector3.UP, _cap_balle)
	if delta <= 0.0:
		_reprise = 40.0 if au_sol else 0.0
		_vit_axe = Vector3.ZERO
		_elan_axe = Vector3.ZERO
		_appui = 0 if not au_sol else (1 if suivie.basis.y.y > 0.95 else 2)
		# Sans élan, la vue part dans l'axe de la suivie et non dans celui d'avant la remise en place.
		_axe_auto = -suivie.basis.z
		_axe_auto = _cible_auto(suivie, sin(angle_rad))
		_normale = suivie.basis.y if au_sol else Vector3.UP
		_vue_auto = _axe_auto
		_suite_vue = 300.0
		_traine = 0.0
		_centre_prec = centre
		_ballon_prec = ballon.origin
		_recul_auto = _allonge(elan.dot(_axe_auto), souplesse)
	elif not suivi and _suivi_prec and _poids_ballon > 0.9:
		# En quittant le ballon, la caméra suivie repart de la trajectoire, vue à plat.
		# Si la vue n'avait pas fini d'arriver sur le ballon, elle part de là où elle en était.
		_cap_balle = wrapf(_cap_de(_axe_auto) + _ecart_caps * _poids_ballon, -PI, PI)
		_vue_balle = lerpf(asin(clampf(_vue_auto.y, -1.0, 1.0)) - angle_rad, _vue_balle, _poids_ballon)
		_montee *= _poids_ballon
		_recul_balle = lerpf(_recul_auto, _recul_balle, _poids_ballon)
		_poids_ballon = 1.0
		axe_b = Vector3.FORWARD.rotated(Vector3.UP, _cap_balle)
		_axe_auto = _cible_auto(suivie, sin(angle_rad))
		if not au_sol:
			_axe_auto.y = 0.0
			# Saut sur place : aucune trajectoire à plat, garder le cap de la vue.
			_axe_auto = _axe_auto.normalized() if _axe_auto.length() > 0.05 else axe_b
		_vue_auto = _axe_auto
		_traine = 0.0
		_recul_auto = _recul_balle
		_ecart_caps = angle_difference(_cap_de(_axe_auto), _cap_balle)
	_suivi_prec = suivi
	# Les sous-pas rendent le mouvement identique quel que soit le nombre d'images par seconde.
	var pas := maxi(1, ceili(delta / Sim.PAS))
	var h := delta / pas
	for i in pas:
		var u := float(i + 1) / pas
		var c := _centre_prec.lerp(centre, u)
		var vers := _ballon_prec.lerp(ballon.origin, u) - c - Vector3(0, haut_base, 0)
		var plat := Vector2(vers.x, vers.z).length()
		var cap_cible := _cap_de(vers) if plat > 0.05 else _cap_balle
		var elevation := atan2(vers.y - 0.31, plat + 0.17)
		var vue_cible := _courbe(ELEVATIONS, VUE_BALLON, elevation) + deg_to_rad(3.0)
		var montee_cible := MONTEE_PIVOT * absf(atan2(vers.y, plat))
		# En caméra voiture, la vue ballon reste pointée sans retard : la bascule part droit vers lui.
		if delta <= 0.0 or (_poids_ballon == 0.0 and not suivi):
			_cap_balle = cap_cible
			_vue_balle = vue_cible
			_montee = montee_cible
			axe_b = _axe_vue(_cap_balle, _vue_balle + angle_rad)
			_recul_balle = _allonge(elan.dot(axe_b), souplesse)
		if delta <= 0.0:
			break
		# Caméra ballon. Le retard ne s'installe qu'une fois la bascule presque finie. Mesuré sans
		# plafond de vitesse jusqu'à 66° de retard ; au-delà, 12 rad/s étalent le demi-tour quand
		# le ballon passe pile à la verticale.
		var suite := lerpf(60.0, SUITE_BALLON, smoothstep(0.5, 1.0, _poids_ballon))
		var tour := angle_difference(_cap_balle, cap_cible) * (1.0 - exp(-suite * h))
		_cap_balle = wrapf(_cap_balle + clampf(tour, -12.0 * h, 12.0 * h), -PI, PI)
		_vue_balle = lerpf(_vue_balle, vue_cible, 1.0 - exp(-SUITE_BALLON * h))
		# Le pivot, lui, réagit aussitôt à l'angle du ballon.
		_montee = lerpf(_montee, montee_cible, 1.0 - exp(-80.0 * h))
		# Le recul suit la vitesse dans l'axe du regard, montée et chute comprises.
		axe_b = _axe_vue(_cap_balle, _vue_balle + angle_rad)
		_recul_balle = lerpf(_recul_balle, _allonge(elan.dot(axe_b), souplesse), 1.0 - exp(-3.7 * h))
		# Caméra suivie : vive au sol, lente en vol, et d'autant plus que la suivie est lente.
		var plat_sol := au_sol and suivie.basis.y.y > 0.95
		var taux := 4.48
		# À chaque nouvel appui des roues, la poursuite repart de zéro : sans cela, un wavedash ou une
		# montée au mur donne un coup de caméra (mesuré, docs/camera.md, « Appuis et murs »).
		var appui := 0 if not au_sol else (1 if plat_sol else 2)
		if appui != _appui and appui > 0 and not (appui == 1 and _appui == 2):
			_reprise = 0.0
			# En montant au mur roues braquées, la vue finit son virage au lieu de s'arrêter net.
			_elan_axe = _vit_axe if _appui == 1 else Vector3.ZERO
		elif appui != 2:
			_elan_axe = Vector3.ZERO
		_appui = appui
		if not au_sol:
			taux = 3.6 * pow(vitesse / 14.0, 1.25)
			_reprise = minf(taux, 40.0)
		elif plat_sol:
			_reprise = lerpf(_reprise, 40.0 + 2.0 * vitesse, 1.0 - exp(-0.7 * h))
			taux = _reprise
		else:
			_reprise = lerpf(_reprise, taux, 1.0 - exp(-13.5 * h))
			taux = _reprise
		var cible := _cible_auto(suivie, sin(angle_rad) * dist_base / (dist_base + _recul_auto))
		var suivante := _axe_auto.lerp(cible, 1.0 - exp(-taux * h)) + _elan_axe * h
		_elan_axe *= exp(-h / 0.10)
		var axe_avant := _axe_auto
		var cap_avant := _cap_de(_axe_auto)
		if suivante.length() > 0.05:
			_axe_auto = suivante.normalized()
		_vit_axe = (_axe_auto - axe_avant) / h
		# En vol, la vue rattrape le bras avec retard : la suivie monte dans l'image au décollage
		# et y plonge à la réception. Au sol, les deux se rejoignent peu à peu.
		_suite_vue = lerpf(_suite_vue, 300.0, 1.0 - exp(-0.65 * h)) if au_sol else 6.0
		var vue := _vue_auto.lerp(_axe_auto, 1.0 - exp(-_suite_vue * h))
		_vue_auto = vue.normalized() if vue.length() > 0.05 else _axe_auto
		# En virage, le bras traîne derrière la vue : la suivie glisse vers l'extérieur.
		var lacet := angle_difference(cap_avant, _cap_de(_axe_auto)) / h if plat_sol else 0.0
		_traine = lerpf(_traine, lacet * maxf(0.0345 - 0.0013 * vitesse, 0.0), 1.0 - exp(-h / 0.143))
		_recul_auto = lerpf(_recul_auto, _allonge(elan.dot(_axe_auto), souplesse), 1.0 - exp(-3.7 * h))
		_normale = _normale.lerp(suivie.basis.y if au_sol else Vector3.UP, 1.0 - exp(-SUITE_PIVOT * h))
	_centre_prec = centre
	_ballon_prec = ballon.origin

	# Bascule entre les deux caméras : approche exponentielle, presque finie en 0,4 s.
	var cible_poids := 1.0 if suivi else 0.0
	if delta <= 0.0:
		_poids_ballon = cible_poids
	else:
		_poids_ballon = lerpf(_poids_ballon, cible_poids, 1.0 - exp(-5.8 * trans_vit * delta))
		if absf(_poids_ballon - cible_poids) < 0.004:
			_poids_ballon = cible_poids
	var t_balle := _poids_ballon

	# Stick droit (Swivel Speed) et vue arrière 180°.
	var stick := Vector2.ZERO
	if not Jeu.commandes_simulees and not pause and not Input.get_connected_joypads().is_empty():
		var id := Input.get_connected_joypads()[0]
		stick = Vector2(Input.get_joy_axis(id, JOY_AXIS_RIGHT_X), Input.get_joy_axis(id, JOY_AXIS_RIGHT_Y))
		stick = _pivot_manette(stick)
	var signe_y := -1.0 if bool(cam["inverser_pivot"]) else 1.0
	var taux_pivot := lerpf(5.0, 26.0, (pivot_vit - 1.0) / 9.0)
	if delta <= 0.0:
		_regard_x = -stick.x * PI
		_regard_y = stick.y * signe_y * 0.72
	else:
		_regard_x = lerpf(_regard_x, -stick.x * PI, 1.0 - exp(-taux_pivot * delta))
		_regard_y = lerpf(_regard_y, stick.y * signe_y * 0.72, 1.0 - exp(-taux_pivot * delta))
	vue_arriere = not pause and InputMap.has_action("arene_arriere") and Input.is_action_pressed("arene_arriere")
	var cible_arr := PI if vue_arriere else 0.0
	_arriere = cible_arr if delta <= 0.0 else lerpf(_arriere, cible_arr, 1.0 - exp(-28.0 * delta))

	# Garder le même côté pendant une bascule si le ballon franchit l'axe arrière.
	var cap_auto := _cap_de(_axe_auto)
	var ecart := angle_difference(cap_auto, _cap_balle)
	if t_balle > 0.0 and t_balle < 1.0:
		_ecart_caps += angle_difference(_ecart_caps, ecart)
	else:
		_ecart_caps = ecart
	var cap_commun := cap_auto + _ecart_caps * t_balle + _regard_x + _arriere
	var cap_final := cap_commun + angle_difference(cap_auto, _cap_de(_vue_auto)) * (1.0 - t_balle)
	var cap_bras := cap_commun - clampf(_traine, -0.3, 0.3) * (1.0 - t_balle)
	var pente_auto := asin(clampf(_axe_auto.y, -1.0, 1.0))
	var pente_vue := asin(clampf(_vue_auto.y, -1.0, 1.0))
	var elev_final := clampf(lerpf(pente_vue, _vue_balle + angle_rad, t_balle) - _regard_y, -1.5, 1.5)
	var elev_bras := clampf(lerpf(pente_auto, _vue_balle + angle_rad, t_balle) - _regard_y, -1.5, 1.5)
	var dist_eff := lerpf(dist_base + _recul_auto, dist_base + _recul_balle, t_balle)
	# Sans normalisation : en quittant le plafond, le pivot traverse la suivie sans saut.
	# Sur un mur, le pivot s'écarte le long de la normale et l'horizon penche légèrement.
	var pivot := centre + _normale.lerp(Vector3.UP, t_balle) * haut_base + Vector3.UP * _montee * t_balle
	var droite := _axe_auto.cross(Vector3.UP).normalized()
	var roulis_cible := -deg_to_rad(8.5) * (suivie.basis.y.dot(droite) if au_sol else 0.0) * cos(pente_auto)
	_roulis = roulis_cible if delta <= 0.0 else lerpf(_roulis, roulis_cible, 1.0 - exp(-5.0 * delta))
	# Au sol, seule la hauteur de l'œil est retenue : la voiture grossit un peu. Le filet des murs et
	# du plafond, lui, se traverse : un vol sous le toit garde le même cadrage (mesuré, docs/camera.md).
	var oeil_y := _butee(pivot.y - sin(elev_bras) * dist_eff)
	var rayon := cos(elev_bras) * dist_eff
	var oeil := Vector3(pivot.x + sin(cap_bras) * rayon, oeil_y, pivot.z + cos(cap_bras) * rayon)
	# Au passage en supersonique, le champ s'élargit d'un coup : tout rapetisse de 10,5 %.
	_elargi = cible_super if delta <= 0.0 else lerpf(_elargi, cible_super, 1.0 - exp(-delta / 0.07))
	camera.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(fov_vertical(float(cam["fov"])) * 0.5)) / (1.0 - 0.105 * _elargi)))

	# Secousses éventuelles (désactivées par défaut).
	if _secousse > 0.0005 and delta > 0.0:
		_phase_secousse += delta * 58.0
		_secousse = maxf(0.0, _secousse - delta * 0.55)
		var base_cam := Basis.from_euler(Vector3(elev_final, cap_final, 0.0))
		oeil += (base_cam.x * sin(_phase_secousse) + base_cam.y * cos(_phase_secousse * 1.37)) * _secousse

	camera.position = oeil
	camera.rotation = Vector3(elev_final, cap_final, _roulis * (1.0 - t_balle) * cos(_regard_x + _arriere))

	if partie and (partie.phase == &"but" or rejeu.marque):
		ballon.origin = Vector3(0, -60, 0) # le ballon a explosé, sa caméra reste sur le but
	decor.auto.visible = not sim.demolie
	decor.placer_bots(sim.autres, fraction, _temps, delta)
	decor.placer(sim, voiture, ballon, _temps, _volant, delta, _franchissement, centre)
	# Le souffle suit la trajectoire à l'écran, même en caméra ballon de profil.
	var v_locale := camera.basis.transposed() * elan.normalized()
	var vitesse_ecran := Vector2(v_locale.x, -v_locale.y)
	var intensite_vit := smoothstep(10.0, 22.0, vitesse) * (0.12 + _boost_lisse * 0.22 + _super_lisse * 0.34)
	_voile_vitesse.visible = not pause and (intensite_vit > 0.005 or _franchissement > 0.0)
	_mat_vitesse.set_shader_parameter("intensite", intensite_vit)
	_mat_vitesse.set_shader_parameter("direction", vitesse_ecran)
	_mat_vitesse.set_shader_parameter("passage", _franchissement / 0.30)
	_mat_vitesse.set_shader_parameter("temps", _temps)
	compteur.actualiser(delta)
