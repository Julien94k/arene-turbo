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

var _axe_auto := Vector3.FORWARD  # direction du regard en caméra voiture
var _decal_auto := Vector3.ZERO   # décalage 3D du foyer par rigidité (car cam)
var _normale := Vector3.UP        # normale lissée du pivot (sol / mur / plafond)
var _poids_sol := 1.0             # transition air <-> sol (InterpToGroundRate / InterpToAirRate)
var _roulis := 0.0
var _cap_balle := 0.0
var _vue_balle := 0.0
var _montee := 0.0                # le pivot monte avec l'élévation du ballon, en caméra ballon
var _recul_balle := 0.0
var _fov_h := 110.0               # champ horizontal actif (lissé vers +5° vitesse / +10° supersonique)
var _centre_prec := Vector3.ZERO
var _ballon_prec := Vector3.ZERO
var _suivi_prec := true
var _trans_duree := 0.0           # durée de la bascule VTBlend_EaseOut en cours
var _trans_reste := 0.0
var _snap_foyer := Vector3.ZERO
var _snap_dist := 2.7
var _snap_cap := 0.0
var _snap_pente := 0.0
var _snap_fov := 110.0
var _dernier_foyer := Vector3.ZERO
var _dernier_dist := 2.7
var _dernier_cap := 0.0
var _dernier_pente := 0.0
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
	_cap_balle = 0.0
	_trans_duree = 0.0
	_trans_reste = 0.0
	_suivi_prec = suivi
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
	var camp := 0 if place <= 0 or place - 1 >= sim.autres.size() else int(sim.autres[place - 1].equipe)
	decor._sillage.teinte_tir = decor.COULEURS[camp]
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


# Lois de la caméra de Rocket League, calibrées sur 16 941 images exactes enregistrées en jeu
# libre via BakkesMod + constantes internes CameraStateCarWrapper / CameraWrapper (docs/camera.md).
# Caméra ballon, en degrés : la vue reste à l'angle réglé tant que la balle est à moins d'une
# vingtaine de degrés de l'horizon. VUE_BALLON est donnée pour l'angle de -3° de référence.
const ELEVATIONS: Array[float] = [-85, -70, -60, -50, -40, -35, -30, -25, -20, -10, 0, 10, 20, 25, 30, 35, 40, 45, 60, 85]
const VUE_BALLON: Array[float] = [-77.3, -61.3, -50.6, -42.9, -33.6, -18.3, -13, -5.7, -3.3, -3, -3, -3, -2, 1.4, 8.3, 15.7, 26.3, 35.5, 47.8, 68.6]
# Montée du pivot en vue ballon (0,5222 m/rad d'élévation depuis car + hauteur ; écart médian 0,5 mm).
const MONTEE_PIVOT := 0.5222
# Retard de la caméra ballon en cap et en pente (8,5/s ; écart médian 0,013° en cap).
const SUITE_BALLON := 8.5
# Stiffness / rigidité : décalage 0,05 * (1 - rigidité) * v à 4,0/s (écart médian 1,1 mm).
const COEF_RIGIDITE := 0.05
const SUITE_RIGIDITE := 4.0
# Constantes internes CameraState_Car_TA (InterpToGroundRate = 2, InterpToAirRate = 4, FOV = 25 / 40°/s).
const TAUX_SOL := 2.0
const TAUX_AIR := 4.0
const TAUX_FOV := 25.0
const TAUX_FOV_SUPER := 40.0
# Laisse aérienne en caméra voiture (mètres) et limite de tangage sur mur/en l'air (±65°).
const LAISSE_AIR_H := 8.0
const LAISSE_AIR_V := 7.5
const LIMITE_PENTE := deg_to_rad(65.0)
# Part de la normale du mur retenue par le pivot et sa vitesse d'approche.
const PART_NORMALE_MUR := 0.45
const SUITE_PIVOT := 2.5


func _courbe(reperes: Array[float], valeurs: Array[float], angle: float) -> float:
	var e := clampf(rad_to_deg(angle), reperes[0], reperes[-1])
	var i := 1
	while e > reperes[i]:
		i += 1
	return deg_to_rad(remap(e, reperes[i-1], reperes[i], valeurs[i-1], valeurs[i]))


# L'œil s'arrête à 15 cm du sol (constante exacte Rocket League : 15 uu).
func _butee(y: float) -> float:
	var marge := 0.15
	var u := clampf(y / (2.0 * marge), 0.0, 1.0)
	return y if u >= 1.0 else marge + marge * u * u


func _cap_de(v: Vector3) -> float:
	return atan2(-v.x, -v.z)


func _axe_vue(cap: float, pente: float) -> Vector3:
	return Vector3(-sin(cap) * cos(pente), sin(pente), -cos(cap) * cos(pente))


func _borner_pente(v: Vector3, secours := Vector3.ZERO) -> Vector3:
	var p := asin(clampf(v.y, -1.0, 1.0))
	if absf(p) <= LIMITE_PENTE:
		return v
	var h := Vector2(v.x, v.z)
	if h.length() < 0.2 and secours.length() > 0.05:
		h = Vector2(secours.x, secours.z)
	if h.length() < 0.001:
		return v
	h = h.normalized()
	var pc := signf(p) * LIMITE_PENTE
	return Vector3(h.x * cos(pc), sin(pc), h.y * cos(pc))


func _axe_depart_auto(voiture: Transform3D, angle_rad: float, secours_cap: float) -> Vector3:
	var nez := -voiture.basis.z
	var vu := _sujet()
	if vu.au_sol:
		if voiture.basis.y.y > 0.90:
			var plat := Vector3(nez.x, 0.0, nez.z)
			if plat.length() > 0.05:
				return _axe_vue(_cap_de(plat), angle_rad)
			return _axe_vue(secours_cap, angle_rad)
		return _borner_pente(nez, voiture.basis.y)
	var v_plat := Vector2(vu.vitesse.x, vu.vitesse.z)
	if v_plat.length() > 1.5:
		return _borner_pente(vu.vitesse.normalized())
	return _axe_vue(secours_cap, 0.0)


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
	var fov_base := float(cam["fov"])
	var dist_base := float(cam["distance"]) / 100.0
	var haut_base := float(cam["hauteur"]) / 100.0
	var angle_rad := deg_to_rad(float(cam["angle"]))
	var rigidite := float(cam["rigidite"])
	var pivot_vit := float(cam["pivot"])
	var trans_vit := float(cam["transition"])
	var vitesse := elan.length()

	# Lissage des états d'accélération et de vitesse supersonique (effets visuels).
	var cible_boost := 1.0 if vu.turbo else 0.0
	var cible_super := 1.0 if supersonique else 0.0
	var amorti := 1.0 if delta <= 0.0 else 1.0 - exp(-lerpf(6.5, 15.0, rigidite) * delta)
	_boost_lisse = lerpf(_boost_lisse, cible_boost, amorti)
	_super_lisse = lerpf(_super_lisse, cible_super, amorti)

	var n := suivie.basis.y
	var nez := -suivie.basis.z
	var souple := 1.0 - rigidite

	# Champ de vision horizontal exact Rocket League :
	# +5° linéaire de 0 à 23 m/s (25°/s), +10° en supersonique (40°/s).
	var fov_cible := fov_base + (10.0 if supersonique else 5.0 * minf(vitesse / 23.0, 1.0))
	if delta <= 0.0:
		_fov_h = fov_cible
		_suivi_prec = suivi
		_trans_duree = 0.0
		_trans_reste = 0.0
		_decal_auto = -COEF_RIGIDITE * souple * elan
		_normale = Vector3.UP.lerp(n, PART_NORMALE_MUR) if au_sol else Vector3.UP
		_poids_sol = 1.0 if au_sol else 0.0
		_axe_auto = _axe_depart_auto(suivie, angle_rad, _cap_de(nez))
		_centre_prec = centre
		_ballon_prec = ballon.origin
	elif suivi != _suivi_prec:
		# Bascule VTBlend_EaseOut (exp = 2,0) sur (2,0 - transition) * 0,5 s (instantanée à 2,0).
		_suivi_prec = suivi
		_trans_duree = maxf(0.0, (2.0 - trans_vit) * 0.5)
		_trans_reste = _trans_duree
		_snap_foyer = _dernier_foyer
		_snap_dist = _dernier_dist
		_snap_cap = _dernier_cap
		_snap_pente = _dernier_pente
		_snap_fov = _fov_h
		if not suivi:
			_axe_auto = _axe_depart_auto(suivie, angle_rad, _cap_balle)

	# Les sous-pas à 120 Hz rendent le mouvement identique quelle que soit la cadence du rendu.
	var pas := maxi(1, ceili(delta / Sim.PAS)) if delta > 0.0 else 1
	var h := delta / pas
	for i in pas:
		var u := float(i + 1) / pas
		var c := _centre_prec.lerp(centre, u)
		var vers := _ballon_prec.lerp(ballon.origin, u) - c - Vector3(0.0, haut_base, 0.0)
		var plat := Vector2(vers.x, vers.z).length()
		var cap_cible := _cap_de(vers) if plat > 0.05 else _cap_balle
		var el_pb := atan2(vers.y, maxf(plat, 0.01))
		var elevation := atan2(vers.y - 0.31, plat + 0.17)
		var vue_cible := _courbe(ELEVATIONS, VUE_BALLON, elevation) + deg_to_rad(3.0)
		var montee_cible := MONTEE_PIVOT * absf(el_pb)

		if delta <= 0.0 or (not suivi and _trans_reste <= 0.0):
			_cap_balle = cap_cible
			_vue_balle = vue_cible
			_montee = montee_cible
			var axe_b0 := _axe_vue(_cap_balle, _vue_balle + angle_rad)
			_recul_balle = COEF_RIGIDITE * souple * elan.dot(axe_b0)
		if delta <= 0.0:
			break

		# Champ horizontal exact par sous-pas.
		var vit_fov := TAUX_FOV_SUPER if supersonique else TAUX_FOV
		_fov_h = move_toward(_fov_h, fov_cible, vit_fov * h)

		# Caméra ballon : suivi à 8,5/s en cap et en pente, recul 1D à 4,0/s.
		var tour := angle_difference(_cap_balle, cap_cible) * (1.0 - exp(-SUITE_BALLON * h))
		_cap_balle = wrapf(_cap_balle + clampf(tour, -12.0 * h, 12.0 * h), -PI, PI)
		_vue_balle = lerpf(_vue_balle, vue_cible, 1.0 - exp(-SUITE_BALLON * h))
		_montee = montee_cible
		var axe_b := _axe_vue(_cap_balle, _vue_balle + angle_rad)
		_recul_balle = lerpf(_recul_balle, COEF_RIGIDITE * souple * elan.dot(axe_b), 1.0 - exp(-SUITE_RIGIDITE * h))

		# Caméra voiture : décalage 3D du foyer par rigidité (4,0/s) et normale partielle du mur.
		var decal_cible := -COEF_RIGIDITE * souple * elan
		_decal_auto = _decal_auto.lerp(decal_cible, 1.0 - exp(-SUITE_RIGIDITE * h))
		var norm_cible := Vector3.UP.lerp(n, PART_NORMALE_MUR) if au_sol else Vector3.UP
		_normale = _normale.lerp(norm_cible, 1.0 - exp(-SUITE_PIVOT * h))

		if au_sol:
			_poids_sol = minf(1.0, _poids_sol + TAUX_SOL * h)
			if n.y > 0.90:
				# Sol plat : suit le nez de la voiture (même en marche arrière) avec rampe douce
				# à la réception, et léger relèvement d'angle proportionnel à la vitesse et souplesse.
				var v_avant := maxf(0.0, elan.dot(nez))
				var decal_pente := deg_to_rad((0.077 + 1.17 * souple) * minf(v_avant / 18.0, 1.0))
				var pente_cible := angle_rad + decal_pente
				var cap_cible_auto := _cap_de(nez)
				var cap_cur := _cap_de(_axe_auto)
				var pente_cur := asin(clampf(_axe_auto.y, -1.0, 1.0))
				var taux_cap := lerpf(0.0, 24.0, _poids_sol * _poids_sol)
				var taux_pente := lerpf(0.0, 12.0, _poids_sol * _poids_sol)
				var cap_suiv := wrapf(cap_cur + angle_difference(cap_cur, cap_cible_auto) * (1.0 - exp(-taux_cap * h)), -PI, PI)
				var pente_suiv := lerpf(pente_cur, pente_cible, 1.0 - exp(-taux_pente * h))
				_axe_auto = _axe_vue(cap_suiv, pente_suiv)
			else:
				# Mur / plafond : suivi 3D du nez borné à ±65°, sans blocage de cardan.
				var mur := 1.0 - maxf(0.0, n.y)
				var taux_mur := lerpf(12.0, 4.0, clampf(mur, 0.0, 1.0)) * lerpf(0.4, 1.0, _poids_sol)
				var cible_mur := _borner_pente(nez, n)
				var suiv := _axe_auto.lerp(cible_mur, 1.0 - exp(-taux_mur * h))
				if suiv.length() > 0.05:
					_axe_auto = _borner_pente(suiv.normalized(), n)
		else:
			_poids_sol = maxf(0.0, _poids_sol - TAUX_AIR * h)
			# En l'air : laisse arrière 3D qui suit la trajectoire, sans bascule à 180° en saut sur place.
			var dp := elan * h
			var suiv_air := _axe_auto + Vector3(dp.x / LAISSE_AIR_H, dp.y / LAISSE_AIR_V, dp.z / LAISSE_AIR_H)
			if suiv_air.length() > 0.05:
				_axe_auto = _borner_pente(suiv_air.normalized())
	_centre_prec = centre
	_ballon_prec = ballon.origin

	# Stick droit (Swivel : ±120° horizontal, -45°..+30° vertical, retour à 2 * pivot_vit) et vue arrière.
	var stick := Vector2.ZERO
	if not Jeu.commandes_simulees and not pause and not Input.get_connected_joypads().is_empty():
		var id := Input.get_connected_joypads()[0]
		stick = Vector2(Input.get_joy_axis(id, JOY_AXIS_RIGHT_X), Input.get_joy_axis(id, JOY_AXIS_RIGHT_Y))
		stick = _pivot_manette(stick)
	var signe_y := -1.0 if bool(cam["inverser_pivot"]) else 1.0
	var cible_rx := -stick.x * deg_to_rad(120.0)
	var cible_ry := stick.y * signe_y * (deg_to_rad(45.0) if stick.y * signe_y > 0.0 else deg_to_rad(30.0))
	var taux_pivot := lerpf(5.0, 26.0, (pivot_vit - 1.0) / 9.0) if stick.length() > 0.01 else (2.0 * pivot_vit)
	if delta <= 0.0:
		_regard_x = cible_rx
		_regard_y = cible_ry
	else:
		_regard_x = lerpf(_regard_x, cible_rx, 1.0 - exp(-taux_pivot * delta))
		_regard_y = lerpf(_regard_y, cible_ry, 1.0 - exp(-taux_pivot * delta))
	vue_arriere = not pause and InputMap.has_action("arene_arriere") and Input.is_action_pressed("arene_arriere")
	_arriere = PI if vue_arriere else 0.0

	# Pose de l'état actif (ballon ou voiture).
	var cap_etat: float
	var pente_etat: float
	var foyer_etat: Vector3
	var dist_etat: float
	if suivi:
		cap_etat = _cap_balle
		pente_etat = clampf(_vue_balle + angle_rad, -1.5, 1.5)
		foyer_etat = Vector3(0.0, haut_base + _montee, 0.0)
		dist_etat = maxf(dist_base + _recul_balle, 0.45 * dist_base)
	else:
		cap_etat = _cap_de(_axe_auto)
		pente_etat = clampf(asin(clampf(_axe_auto.y, -1.0, 1.0)), -1.5, 1.5)
		# Limiter l'avance du foyer en marche arrière rapide à faible distance pour rester derrière la voiture.
		var avant_decal := _decal_auto.dot(_axe_auto)
		var decal_eff := _decal_auto
		var max_avance := minf(0.55 * dist_base, 0.50)
		if avant_decal > max_avance:
			decal_eff -= _axe_auto * (avant_decal - max_avance)
		foyer_etat = _normale * haut_base + decal_eff
		dist_etat = dist_base

	# Transition VTBlend_EaseOut (exp = 2,0) entre caméra voiture et caméra ballon.
	var cap_base := cap_etat
	var pente_base := pente_etat
	var foyer_eff := foyer_etat
	var dist_eff := dist_etat
	var fov_eff := _fov_h
	var t_balle := 1.0 if suivi else 0.0
	if _trans_reste > 0.0 and _trans_duree > 0.0 and delta > 0.0:
		_trans_reste = maxf(0.0, _trans_reste - delta)
		var u_tr := 1.0 - (_trans_reste / _trans_duree)
		var alpha := 1.0 - (1.0 - u_tr) * (1.0 - u_tr)
		cap_base = wrapf(_snap_cap + angle_difference(_snap_cap, cap_etat) * alpha, -PI, PI)
		pente_base = lerpf(_snap_pente, pente_etat, alpha)
		foyer_eff = _snap_foyer.lerp(foyer_etat, alpha)
		dist_eff = lerpf(_snap_dist, dist_etat, alpha)
		fov_eff = lerpf(_snap_fov, _fov_h, alpha)
		t_balle = alpha if suivi else (1.0 - alpha)

	_dernier_foyer = foyer_eff
	_dernier_dist = dist_eff
	_dernier_cap = cap_base
	_dernier_pente = pente_base

	var cap_final := cap_base + _regard_x + _arriere
	var elev_final := clampf(pente_base - _regard_y, -1.5, 1.5)
	var droite := _axe_auto.cross(Vector3.UP).normalized()
	var pente_auto := asin(clampf(_axe_auto.y, -1.0, 1.0))
	var roulis_cible := -deg_to_rad(8.5) * (n.dot(droite) if au_sol else 0.0) * cos(pente_auto)
	_roulis = roulis_cible if delta <= 0.0 else lerpf(_roulis, roulis_cible, 1.0 - exp(-8.0 * delta))

	var pivot := centre + foyer_eff
	var oeil_y := _butee(pivot.y - sin(elev_final) * dist_eff)
	var rayon := cos(elev_final) * dist_eff
	var oeil := Vector3(pivot.x + sin(cap_final) * rayon, oeil_y, pivot.z + cos(cap_final) * rayon)
	camera.fov = fov_vertical(fov_eff)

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
