extends Node
## Parcourt le jeu comme un joueur et enregistre des images. Lancé par outils/capturer.sh :
## godot --path . res://tests/capture.tscn -- --scenario=garage --dossier=C:/chemin
const SCENARIOS := ["jeu_libre", "bots", "match", "garage", "vignettes"]
var _dossier := "user://captures"
var _nom := ""


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--dossier="):
			_dossier = arg.trim_prefix("--dossier=")
		elif arg.begins_with("--scenario="):
			_nom = arg.trim_prefix("--scenario=")
	if _nom not in SCENARIOS:
		printerr("Scénarios possibles : ", ", ".join(SCENARIOS))
		get_tree().quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_dossier)
	Jeu.commandes_simulees = true
	get_window().unfocusable = true
	for action in InputMap.get_actions():
		for e in InputMap.action_get_events(action):
			InputMap.action_erase_event(action, e)
	_lancer.call_deferred()


func _lancer() -> void:
	# Rester en vie quand la scène principale change.
	reparent(get_tree().root)
	get_tree().current_scene = null
	await call("_" + _nom)
	print("scénario terminé")
	get_tree().quit()


func _attendre_que(condition: Callable, secondes: float) -> void:
	var fin := Time.get_ticks_msec() + int(secondes * 1000)
	while not condition.call() and Time.get_ticks_msec() < fin:
		await get_tree().process_frame


func _menus_arene(scene: Node) -> void:
	var menu: Control = scene.menu
	var d: Dictionary = scene.reglages.divers
	scene.manette = true
	scene.definir_pause(true)
	await _attendre(0.2)
	for i in 2:
		await _appuyer("ui_down")
	await _attendre(0.4)
	await _photo("16_pause")
	await _appuyer("ui_accept")
	assert(menu.onglet == "entrainement")
	for i in 2:
		await _appuyer("ui_left")
	assert(is_equal_approx(d["vitesse"], 90.0), "Le curseur avance d'un cran par appui")
	d["vitesse"] = 100.0
	menu._rafraichir()
	await _attendre(0.4)
	await _photo("16_entrainement")
	await _appuyer("ui_down")
	await _appuyer("ui_accept")
	await _appuyer("ui_down")
	await _photo("16_liste")
	await _appuyer("ui_accept")
	assert(d["aide_commandes"] == false)
	d["aide_commandes"] = true
	for i in 2:
		await _appuyer("ui_down")
	await _appuyer("ui_accept")
	assert(d["hitbox"] and scene._hitbox.visible)
	scene.definir_pause(false)
	await _attendre(0.1)
	await _photo("16_hitbox")
	scene.definir_pause(true, "camera")
	await _attendre(0.1)
	await _photo("16_camera_reglages")
	for i in 30:
		await _appuyer("ui_down")
	await _attendre(0.5)
	assert(menu._choix == menu._lignes.size() - 1 or menu._choix == 0)
	await _photo("16_camera_bas")
	menu.afficher_onglet("commandes")
	await _attendre(0.1)
	await _photo("17_commandes_reglages")
	menu.afficher_onglet("video")
	await _attendre(0.1)
	await _photo("17_video")
	menu.afficher_onglet("touches")
	await _attendre(0.1)
	await _photo("18_touches")
	scene.manette = false
	menu.afficher_onglet("touches")
	await _attendre(0.1)
	await _photo("18_touches_clavier")
	# Réassigner le saut sur J, sans que la touche n'agisse ailleurs.
	menu._choix = 6
	await _appuyer("ui_accept")
	assert(not menu._attente.is_empty())
	var touche := InputEventKey.new()
	touche.physical_keycode = KEY_J
	touche.pressed = true
	assert(menu.gerer_entree(touche) and menu._attente.is_empty())
	assert(int(scene.reglages.liaisons["saut"]["clavier"][0]["c"]) == KEY_J)
	scene.reglages.reinitialiser_liaisons()
	scene.reglages.appliquer_input_map()
	# Souris : tirer la distance à mi-course, puis annuler la remise par défaut.
	menu.afficher_onglet("camera")
	var y: float = menu._y_ecran(4)
	var bouton := InputEventMouseButton.new()
	bouton.button_index = MOUSE_BUTTON_LEFT
	bouton.position = Vector2(1000, y) * 0.3
	bouton.pressed = true
	menu.gerer_entree(bouton)
	var trajet := InputEventMouseMotion.new()
	trajet.position = Vector2(1060, y) * 0.3
	trajet.relative = Vector2(18, 0)
	menu.gerer_entree(trajet)
	bouton.pressed = false
	menu.gerer_entree(bouton)
	assert(is_equal_approx(scene.reglages.camera["distance"], 250.0), "Distance tirée à la souris")
	menu._demander_defaut()
	await _attendre(0.2)
	await _photo("18_par_defaut")
	menu._retour()
	assert(menu.onglet == "camera" and is_equal_approx(scene.reglages.camera["distance"], 250.0))
	menu._retour()
	assert(menu.onglet == "pause")
	d["hitbox"] = false
	scene.actualiser_divers()
	scene.reglages.appliquer_prereglage_camera("auteur")
	scene.definir_pause(false)


func _garage() -> void:
	await get_tree().process_frame
	get_tree().change_scene_to_file("res://arene/arene.tscn")
	await get_tree().scene_changed
	var scene := get_tree().current_scene
	var accueil: Control = scene.accueil
	scene.manette = true
	await _attendre(0.5)
	await _photo("01_accueil")
	await _appuyer("ui_down")
	await _appuyer("ui_accept")
	assert(accueil.etat == "garage" and accueil.onglet == "sticker")
	await _attendre(0.8)
	await _photo("02_stickers")
	await _appuyer("ui_right")
	assert(accueil._apercu["sticker"] == 2 and scene.reglages.garage["sticker"] == 1, "Le survol ne fait que montrer")
	await _appuyer("ui_accept")
	assert(scene.reglages.garage["sticker"] == 2, "Valider équipe")
	accueil._changer_onglet(1)
	await _attendre(0.3)
	accueil._equiper({"sticker": 2, "principal": "0b1030", "accent": "ff5a1f", "turbo": 0})
	await _photo("03_peinture")
	accueil._changer_onglet(1)
	for i in accueil.Garage.TURBOS.size():
		accueil._selectionner(i)
		await _attendre(0.5)
		if i in [3, 7, 8, 11]:
			await _photo("04_turbo_%02d" % i)
	accueil._selectionner(3)
	accueil._valider()
	accueil._changer_onglet(1)
	accueil._tourner(Vector2(1.9, 0.15))
	await _attendre(0.8)
	for i in accueil.Garage.STICKERS.size():
		accueil._selectionner(i)
		await _attendre(0.15)
		await _photo("05_sticker_%02d" % i)
	accueil._retour()
	await _attendre(0.2)
	await _appuyer("ui_down")
	await _appuyer("ui_accept")
	assert(scene.menu.visible and not accueil.visible)
	await _attendre(0.4)
	await _photo("06_parametres")
	scene.menu._retour()
	assert(accueil.visible and not scene.menu.visible)
	accueil.ouvrir("jouer")
	await _attendre(0.4)
	await _photo("07_jouer")
	await _appuyer("ui_right")
	await _appuyer("ui_accept")
	assert(scene.menu.onglet == "match")
	await _attendre(0.4)
	await _photo("08_match")
	scene.menu._retour()
	assert(accueil.etat == "jouer")
	await _attendre(0.2)
	await _appuyer("ui_left")
	await _appuyer("ui_accept")
	assert(not accueil.actif and not scene.pause and scene.partie == null)
	await _attendre(0.3)
	Input.action_press("arene_accelerer")
	Input.action_press("arene_boost")
	await _attendre(0.7)
	await _photo("09_en_jeu")
	Input.action_release("arene_accelerer")
	Input.action_release("arene_boost")


## Habillage d'un match : décompte, annonces, points, étiquettes, tableau des scores, replay et résultat.
func _match() -> void:
	await get_tree().process_frame
	get_tree().change_scene_to_file("res://arene/arene.tscn")
	await get_tree().scene_changed
	var scene := get_tree().current_scene
	seed(7)
	scene.manette = true
	scene.reglages.divers.merge({"format": 2.0, "niveau_bots": 23.0, "duree": 5.0}, true)
	scene.reglages.appliquer_prereglage_camera("auteur")
	scene.jeu_libre()
	await _attendre(0.2)
	await _photo("00_jeu_libre")
	scene.lancer_match()
	scene.set_process(false)
	scene.affichage.set_process(false)
	scene.sim.regler_bot(0, 23.0)
	var avancer := func(images: int) -> void:
		for i in images:
			scene._process(1.0 / 60.0)
			scene.affichage._process(1.0 / 60.0)
			scene.scores._process(1.0 / 60.0)
	avancer.call(3)
	await _photo("01_trois_arrive")
	avancer.call(22)
	await _photo("02_trois")
	avancer.call(60)
	await _photo("03_deux")
	avancer.call(60)
	await _photo("04_un")
	avancer.call(50)
	assert(scene.partie.phase == &"jeu")
	await _photo("05_go")
	avancer.call(260)
	await _photo("06_etiquettes")
	# Un arrêt de chaque camp et un tir du joueur, annoncés comme en jeu.
	var stats: RefCounted = scene.partie.stats
	stats._donner(0, &"tir")
	stats._donner(2, &"arret_exceptionnel")
	stats._donner(1, &"passe")
	avancer.call(20)
	await _photo("07_points")
	scene.partie.temps = 30.4
	avancer.call(60)
	await _photo("08_trente_secondes")
	Input.action_press("arene_scores")
	avancer.call(8)
	assert(scene.scores.visible)
	await _photo("09_tableau")
	Input.action_release("arene_scores")
	avancer.call(8)
	assert(not scene.scores.visible)
	# Jusqu'au prochain but, un bot au volant.
	for i in 30000:
		if scene.partie.phase == &"but":
			break
		scene.partie.temps = 124.0
		avancer.call(1)
	assert(scene.partie.phase == &"but")
	avancer.call(14)
	await _photo("10_a_marque")
	for i in 260:
		if scene.rejeu.actif:
			break
		avancer.call(1)
	assert(scene.rejeu.actif and scene.sim != scene.partie.sim)
	avancer.call(4)
	await _photo("11_replay_debut")
	avancer.call(200)
	await _photo("12_replay")
	while not scene.rejeu.marque:
		avancer.call(1)
		if scene.rejeu._but - scene.rejeu._i == 14:
			await _photo("13_replay_tir")
	avancer.call(10)
	await _photo("14_replay_but")
	for i in 200:
		if not scene.rejeu.actif:
			break
		avancer.call(1)
	assert(not scene.rejeu.actif and scene.sim == scene.partie.sim and scene.partie.phase == &"decompte")
	avancer.call(30)
	await _photo("15_nouvel_engagement")
	scene.partie.phase = &"jeu"
	scene.partie.score = [10, 9]
	scene.partie.prolongation = true
	scene.partie.temps = 47.0
	avancer.call(90)
	await _photo("16_prolongation")
	scene.partie._finir()
	assert(scene.pause and scene.menu.onglet == "fin")
	scene.affichage._process(1.0 / 60.0)
	for i in 20:
		scene.scores._process(1.0 / 60.0)
	await _attendre(0.2)
	await _photo("17_resultat")


func _bots() -> void:
	await get_tree().process_frame
	get_tree().change_scene_to_file("res://arene/arene.tscn")
	await get_tree().scene_changed
	var scene := get_tree().current_scene
	scene.jeu_libre()
	var reglages: Dictionary = scene.reglages.divers
	seed(4)
	# Le menu, à la manette, comme un joueur.
	scene.manette = true
	scene.definir_pause(true)
	await _attendre(0.2)
	await _appuyer("ui_down")
	await _appuyer("ui_accept")
	assert(scene.menu.onglet == "mode")
	await _attendre(0.3)
	await _photo("01_mode")
	await _appuyer("ui_accept")
	assert(scene.menu.onglet == "match")
	await _attendre(0.3)
	await _photo("02_reglages")
	for i in 2:
		await _appuyer("ui_down")
	await _appuyer("ui_accept")
	await _attendre(0.2)
	await _photo("03_niveaux")
	scene.menu._retour()
	reglages.merge({"format": 3.0, "niveau_bots": 23.0, "duree": 5.0}, true)
	scene.reglages.appliquer_prereglage_camera("auteur")
	scene.menu.afficher_onglet("match")
	await _appuyer("ui_accept")
	assert(scene.partie != null and not scene.pause)
	await _attendre(0.4)
	await _photo("04_decompte")
	# La suite à pas fixes, un bot au volant pour voir du vrai jeu.
	scene.set_process(false)
	scene.sim.regler_bot(0, 23.0)
	var photos := {170: "05_coup_envoi", 330: "06_jeu", 700: "07_jeu", 1100: "08_jeu"}
	for i in 1101:
		scene._process(1.0 / 60.0)
		if photos.has(i):
			await _photo(photos[i])
	# But des oranges, ballon lancé dans la cage bleue. Un but a pu être marqué juste avant : son replay est passé.
	var buts: int = scene.partie.score[0] + scene.partie.score[1]
	for i in 2400:
		if scene.partie.score[0] + scene.partie.score[1] > buts:
			break
		scene.passer_rejeu()
		if scene.partie.phase == &"jeu" and i % 60 == 0:
			scene.sim._moteur.lancer(Vector3(0, 3, 46), Vector3(0, 0, 30), Vector3.ZERO)
		scene._process(1.0 / 60.0)
	assert(scene.partie.phase == &"but" and scene.partie.score[0] + scene.partie.score[1] > buts)
	for i in 9:
		scene._process(1.0 / 60.0)
	await _photo("09_but")
	for i in 60:
		scene._process(1.0 / 60.0)
	await _photo("10_apres_but")
	# Un bot vu de près.
	for i in 400:
		scene._process(1.0 / 60.0)
	for k in [0, 2]:
		var bot: Node3D = scene.decor.bots[k]
		scene.camera.position = bot.position + Vector3(1.43, 0.75, -1.67)
		scene.camera.look_at(bot.position)
		await _photo("11_bleu" if k == 0 else "11_orange")
	scene.partie.phase = &"jeu"
	scene.partie.score = [3, 2]
	scene.partie._finir()
	await _attendre(0.4)
	await _photo("12_fin")
	scene.jeu_libre()
	scene.set_process(true)
	await _attendre(0.3)
	assert(scene.partie == null and not scene.pause)
	await _photo("13_jeu_libre")


func _jeu_libre() -> void:
	await get_tree().process_frame
	get_tree().change_scene_to_file("res://arene/arene.tscn")
	await get_tree().scene_changed
	var scene := get_tree().current_scene
	scene.jeu_libre()
	# Départ axial pour que le turbo seul frappe le ballon.
	scene._replacer(0)
	await _attendre(0.25)
	await _photo("01_depart")
	await _appuyer("arene_pause")
	assert(scene.pause)
	await _photo("02_commandes")
	await _appuyer("arene_pause")
	Input.action_press("arene_boost")
	await _attendre(0.48)
	assert(scene.sim.turbo and scene.sim.reserve < 100)
	await _photo("03_turbo")
	await _attendre_que(func(): return scene.sim.tir.length() > 15.0, 3.0)
	await _attendre(0.18)
	Input.action_release("arene_boost")
	assert(scene.sim.tir.length() > 15.0)
	await _photo("04_frappe")
	await _appuyer("arene_camera")
	assert(not scene.suivi)
	await _appuyer("arene_replacer")
	await _appuyer("arene_saut")
	Input.action_press("arene_bas")
	await _attendre(0.26)
	Input.action_release("arene_bas")
	Input.action_press("arene_boost")
	await _attendre(0.32)
	Input.action_release("arene_boost")
	assert(scene.sim.position.y > 1.0)
	await _photo("05_vol")
	await _appuyer("arene_camera")
	await _appuyer("arene_replacer")
	scene.sim.replacer(Vector3(16,0.17,12))
	Input.action_press("arene_boost")
	await _attendre_que(func(): return scene.sim.position.y > 5.0, 7)
	Input.action_release("arene_boost")
	assert(scene.sim.au_sol and scene.sim.position.y > 4)
	await _photo("06_mur")
	await _appuyer("arene_replacer")
	Input.action_press("arene_accelerer")
	await _attendre(0.52)
	Input.action_press("arene_droite")
	await _attendre(0.4)
	Input.action_release("arene_droite")
	Input.action_release("arene_accelerer")
	await _photo("07_angle")
	# Figurer le même instant quel que soit le taux de rafraîchissement.
	scene.set_process(false)
	scene.suivi = false
	scene._replacer()
	for i in 82:
		scene.sim.avancer(1,0,-1 if i == 28 else 0,0,i == 0 or i == 28,i < 22,false,false)
		scene._afficher(scene.Sim.PAS)
	assert(scene.sim.axes.y.y < -0.95 and absf(scene.camera.rotation.y) < 0.02)
	await _photo("08_flip")
	# Souffle sous la voiture : sphère puis fumée au saut, sphère au double saut, flamme au flip.
	for cas: Array in [["34_saut", 0, 0], ["34_fumee", 0, 0], ["35_double", 56, 0], ["35_flip", 56, -1]]:
		scene.suivi = cas[1] > 0
		scene._replacer()
		scene.sim.replacer(Vector3(6, 0.17, 10), PI / 2 - (0.5 if scene.suivi else 0.0), Vector3(0, 9, -6))
		scene._memoriser_poses()
		scene._afficher(0.0)
		var images: int = cas[1] + (9 if cas[0] == "34_fumee" else 3)
		for i in images:
			var second: bool = cas[1] > 0 and i >= cas[1]
			for k in 2:
				scene._memoriser_poses()
				scene.sim.avancer(1.0 if scene.suivi else 0.0, 0.0, float(cas[2]) if second else (-0.35 if i > 20 and i < 50 else 0.0),
						1.0 if i > 8 and i < 42 else 0.0, k == 0 and (i == 0 or i == cas[1]), i < 14 or second, scene.suivi and i > 14, false)
			scene._afficher(1.0 / 60.0)
		await _photo(cas[0])
	scene.sim.replacer(Vector3(29,0.17,33),-PI*0.75)
	for i in 100:
		scene.sim.avancer(1,0,0,0,false,false,true,false)
		scene._afficher(scene.Sim.PAS)
	await _photo("09_coin")
	scene.suivi = true
	scene._replacer()
	for choix in [["capot","10_capot"],["devant","11_devant"],["passe","11b_passe"],["air","12_air"]]:
		await _appuyer("arene_" + choix[0])
		for i in (84 if choix[0] == "air" else 45):
			scene.sim.avancer(0,0,0,0,false,false,false,false)
			scene._afficher(scene.Sim.PAS)
		await _photo(choix[1])
	scene._replacer()
	scene.sim.replacer(Vector3(0, 0.17, 12))
	scene._afficher(0.0)
	for i in 415:
		scene.sim.avancer(1,0,0,0,false,false,true,false)
		scene._afficher(scene.Sim.PAS)
	await _photo("13_but")
	scene._replacer()
	scene.camera.position = scene.sim.position + Vector3(1.43,0.68,-1.67)
	scene.camera.look_at(scene.decor.auto.position)
	await _photo("14_compacte")
	scene.suivi = false
	scene._replacer()
	scene.sim.replacer(Vector3(16,0.17,12))
	for i in 466:
		scene.sim.avancer(1,0,0,0,false,false,true,false)
		scene._afficher(scene.Sim.PAS)
	await _photo("15_mur_auto")
	scene.suivi = true
	scene.reglages.appliquer_prereglage_camera("auteur")
	scene._replacer()
	await _menus_arene(scene)
	# Profil Auteur, de la conduite à l’arrêt au maintien supersonique sans turbo.
	scene.suivi = false
	scene._replacer()
	scene.sim.replacer(Vector3(-8, 0.17, 36), PI / 2, Vector3(0, 0.9275, -24))
	scene._afficher(0.0)
	await _photo("19_arret")
	for i in 235:
		var braquage := 0.14 if i > 195 else 0.0
		scene.sim.avancer(1, braquage, 0, 0, false, false, true, false)
		scene._temps += scene.Sim.PAS
		var avant: float = scene._franchissement
		scene._afficher(scene.Sim.PAS)
		if avant > 0.22 and scene._franchissement <= 0.22:
			await _photo("19_passage")
	assert(scene.sim.supersonique)
	await _photo("19_supersonique")
	for i in 18:
		scene.sim.avancer(1, 0, 0, 0, false, false, false, false)
		scene._temps += scene.Sim.PAS
		scene._afficher(scene.Sim.PAS)
	assert(scene.sim.supersonique and not scene.sim.turbo)
	await _photo("20_sans_turbo")
	scene.suivi = true
	for index in scene.Sim.ENGAGEMENTS.size():
		scene._replacer(index)
		await _photo("21_engagement_%d" % index)
	scene._replacer()
	scene.sim.ballon = scene.sim.position + Vector3(0, 10, -5)
	scene._afficher(0.0)
	await _photo("22_chandelle")
	scene.suivi = false
	scene.sim.position = Vector3(-40.79, 8, 0)
	scene.sim.axes = Basis(Vector3.BACK, -PI / 2)
	scene.sim.vitesse = Vector3.FORWARD * 14
	scene.sim.ballon = scene.Sim.CENTRE
	scene._afficher(0.0)
	await _photo("23_roulis_mur")
	scene._replacer()
	scene.sim.replacer(Vector3(0,0.17,12))
	scene._afficher(0.0)
	for i in 135:
		scene.sim.avancer(1,0,0,0,false,false,true,false)
		scene._afficher(scene.Sim.PAS)
		if not scene.decor._sillage._braises.is_empty():
			for j in 3:
				scene.sim.avancer(1,0,0,0,false,false,true,false)
				scene._afficher(scene.Sim.PAS)
			break
	await _photo("24_contact")
	for i in 20:
		scene.sim.avancer(1,0,0,0,false,false,true,false)
		scene._afficher(scene.Sim.PAS)
	scene.camera.position = Vector3(6,2.4,1)
	scene.camera.look_at(scene.sim.ballon.lerp(scene.sim.position,0.4))
	scene.decor.placer(scene.sim, Transform3D(scene.sim.axes,scene.sim.position),
			Transform3D(scene.sim.rotation_ballon,scene.sim.ballon), scene._temps,0,scene.Sim.PAS,0)
	await _photo("24_tir")
	scene._replacer()
	scene.sim.position = Vector3(0,0.17,8)
	scene.sim.ballon = Vector3(0,3.8,0)
	scene._afficher(0.0)
	await _photo("25_ombre")
	scene.sim.position = Vector3(0,17.4,2)
	scene.sim.ballon = Vector3(0,19.5,-1)
	scene._afficher(0.0)
	await _photo("26_plafond")
	scene.sim.position = Vector3(0,scene.Sim.HAUTEUR-0.17,0)
	scene.sim.axes = Basis(Vector3.BACK,PI)
	scene.sim.au_sol = true
	scene.sim.ballon = scene.Sim.CENTRE
	scene._afficher(0.0)
	await _photo("26_appui")
	scene._replacer()
	scene.sim.position = Vector3(5,0.17,-37)
	scene.sim.ballon = Vector3(2,0.92,-50)
	scene._afficher(0.0)
	await _photo("27_cage")
	scene.sim.position = Vector3(29,0.17,33)
	scene.sim.ballon = Vector3(34,0.92,42)
	scene._afficher(0.0)
	scene.camera.position = Vector3(27,5,29)
	scene.camera.look_at(Vector3(34,2,43))
	await _photo("28_virage")
	scene._replacer()
	scene.sim.replacer(Vector3(35.84,0.17,6.0), PI/2, scene.Sim.CENTRE, 33.3)
	scene._afficher(0.0)
	await _photo("29_sphere")
	for i in 106:
		scene.sim.avancer(1,0,0,0,false,false,false,false)
		scene._afficher(scene.Sim.PAS)
	assert(scene.sim.reserve == 100)
	scene.camera.position = Vector3(32,2.1,3)
	scene.camera.look_at(Vector3(35.84,0,0))
	await _photo("30_collecte")
	for i in 1220:
		scene.sim.avancer(0,0,0,0,false,false,false,false)
	scene.decor.reinitialiser_effets()
	scene._afficher(0.0)
	scene.camera.position = Vector3(32,2.1,3)
	scene.camera.look_at(Vector3(35.84,0,0))
	await _photo("31_retour")
	scene.sim.replacer(Vector3(0,0.17,-46),PI/2)
	for i in 161:
		scene.sim.avancer(1,0,0,0,false,false,true,false)
		scene._afficher(scene.Sim.PAS)
	scene.camera.position = Vector3(-7.3,2.8,-52.2)
	scene.camera.look_at(Vector3(2,2.9,-58))
	scene.decor.placer(scene.sim, Transform3D(scene.sim.axes,scene.sim.position),
			Transform3D(scene.sim.rotation_ballon,scene.sim.ballon),scene._temps,0,0,0)
	await _photo("32_interieur")
	scene.definir_pause(true)
	await _attendre(0.2)
	for i in 3:
		await _appuyer("ui_down")
	await _appuyer("ui_accept")
	await _attendre(0.3)
	assert(scene.accueil.actif and scene.accueil.etat == "menu", "Quitter la partie mène à l'accueil de l'arène")


## Photos des deux modes pour l'écran Jouer (arene/accueil/), à recadrer en 1098 × 720.
func _vignettes() -> void:
	get_tree().change_scene_to_file("res://arene/arene.tscn")
	await get_tree().scene_changed
	var scene := get_tree().current_scene
	scene.jeu_libre()
	scene.set_process(false)
	for calque: CanvasItem in scene.find_children("*", "CanvasItem", true, false):
		calque.visible = false
	scene.sim.replacer(Vector3(-5, 0.17, 10), PI / 2 - 0.5, Vector3(0, 2.4, 0))
	for i in 62:
		scene.sim.avancer(1, 0, 0.0 if i < 20 else 0.35, 0, i == 20, i >= 20 and i < 44, true, false)
		scene._afficher(scene.Sim.PAS)
	var sim: RefCounted = scene.sim
	sim.ballon = sim.position - sim.axes.z * 2.6 + Vector3(0, 0.5, 0)
	scene._afficher(0.0)
	scene.camera.position = sim.position + sim.axes.x * 3.4 - sim.axes.z * 1.2 + Vector3(0, 0.1, 0)
	scene.camera.look_at(sim.position.lerp(sim.ballon, 0.5))
	await _photo("jeu_libre")
	scene.reglages.divers.merge({"format": 1.0, "niveau_bots": 23.0}, true)
	scene.lancer_match()
	for calque: CanvasItem in scene.find_children("*", "CanvasItem", true, false):
		calque.visible = false
	for i in 230:
		scene._process(1.0 / 60.0)
	var bot: Node3D = scene.decor.bots[0]
	sim.ballon = bot.position - bot.basis.z * 2.8 + Vector3(0, 0.9, 0)
	scene._afficher(0.0)
	scene.camera.position = bot.position - bot.basis.z * 1.3 + bot.basis.x * 3.6 + Vector3(0, 0.9, 0)
	scene.camera.look_at(bot.position.lerp(sim.ballon, 0.5))
	for calque: CanvasItem in scene.find_children("*", "CanvasItem", true, false):
		calque.visible = false
	await _photo("bots")


func _attendre(secondes: float) -> void:
	await get_tree().create_timer(secondes).timeout


func _appuyer(action: String) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	Input.parse_input_event(e)
	await get_tree().process_frame
	await get_tree().process_frame
	var r := InputEventAction.new()
	r.action = action
	r.pressed = false
	Input.parse_input_event(r)
	await get_tree().process_frame


func _photo(nom: String) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.save_png(_dossier.path_join(nom + ".png"))
	print("capture : ", nom)
