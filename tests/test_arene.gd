extends SceneTree
## godot --headless --path . --script res://tests/test_arene.gd
const Sim := preload("res://arene/simulation.gd")
var sim := Sim.new()
var erreurs := 0


func _initialize() -> void:
	if not sim.disponible():
		quit(1)
		return
	_terrain()
	_dalles()
	_frappe()
	sim.replacer(Vector3(0, 0.17, 12))
	for i in 120:
		sim.avancer(1,0,0,0,false,false,true,false)
	verifier(absf(sim.reserve - 67) < 0.6, "Consommation du turbo sur une seconde")
	verifier(absf(sim.vitesse.length() - 16.14) < 0.05, "Accélération sur une seconde")
	for i in 30:
		sim.avancer(1,0,0,0,false,false,true,false)
	verifier(sim.tir.z < -20 and sim.tir.y > 4, "Frappe et envol du ballon")
	sim.replacer(Vector3(7,0.17,6),PI/2,Sim.CENTRE,28)
	for i in 340:
		sim.avancer(0,0,0,0,false,false,false,false)
	verifier(is_equal_approx(sim.reserve,28), "Aucune recharge passive hors des dalles")
	sim.replacer()
	sim.definir_boost_infini(true)
	for i in 480:
		sim.avancer(1,0,0,0,false,false,true,false)
	verifier(sim.turbo and absf(sim.reserve - 100.0) < 0.01, "Boost infini maintient le turbo à 100 sur 4 s")
	sim.definir_boost_infini(false)
	sim.replacer()
	for i in 90:
		sim.avancer(-1,0,0,0,false,false,false,false)
	verifier(sim.position.z > Sim.DEPART.z + 3.5, "Marche arrière")
	for i in 35:
		sim.avancer(-1,1,0,0,false,false,false,true)
	verifier(absf(sim.axes.z.x) > 0.5 and absf(sim.vitesse.dot(sim.axes.x)) > 2.0, "Braquage en dérapage")
	_sauts()
	_murs()
	_cages()
	_ballon()
	_endurance()
	_commandes.call_deferred()


func _terrain() -> void:
	var terrain := Sim.Terrain
	verifier(absf(sim.position.z - 46.08) < 0.01 and sim.ballon.distance_to(Sim.CENTRE) < 0.01,
		"Engagement axial à 46,08 m")
	var contour := terrain.anneau(terrain.ETAGES)
	var limites := Vector3.ZERO
	for point in contour:
		limites = limites.max(Vector3(absf(point.x), absf(point.z), absf(point.x) + absf(point.z)))
	verifier(limites.distance_to(Vector3(40.96, 51.20, 80.64)) < 0.001 and
			is_equal_approx(terrain.HAUTEUR, 20.48), "Plans des côtés, fonds, diagonales et plafond")
	verifier(is_equal_approx(2.0 * terrain.POTEAU, 17.8551) and
			is_equal_approx(terrain.BARRE, 6.42775) and is_equal_approx(terrain.PROFONDEUR, 8.8),
			"Ouverture et profondeur des buts")
	var correct := true
	for i in contour.size():
		var milieu := (contour[i-1] + contour[i]) * 0.5
		milieu.y = 4.0
		if absf(milieu.x) < terrain.POTEAU:
			continue
		var normale := (contour[i] - contour[i-1]).cross(Vector3.UP).normalized()
		correct = correct and terrain.place_libre(milieu + normale * (Sim.RAYON + 0.03), Sim.RAYON)
		correct = correct and not terrain.place_libre(milieu + normale * (Sim.RAYON - 0.03), Sim.RAYON)
	verifier(correct, "Placements sur le contour des collisions, raccords compris")


func _dalles() -> void:
	var grandes := 0
	for p in sim.dalles:
		grandes += int(p.y > 0.0)
	verifier(sim.dalles.size() == 34 and grandes == 6, "28 petites dalles et 6 grandes sphères")
	for indice in [0,28]:
		var grande := sim.dalles[indice].y > 0
		var depart := sim.dalles[indice] + Vector3.BACK*4.0
		depart.y = Sim.DEPART.y
		sim.replacer(depart,PI/2,Sim.CENTRE,33.3)
		var prise := -1
		var retour := -1
		var duree := 1200 if grande else 480
		for i in duree + 110:
			sim.avancer(1 if i < 90 else 0,0,0,0,false,false,false,false)
			if prise < 0 and sim.delais[indice] > 0:
				prise = i
				verifier(is_equal_approx(sim.reserve,100.0 if grande else 45.3), "Gain dalle %d" % indice)
			elif prise >= 0 and sim.delais[indice] == 0:
				retour = i
				break
		verifier(prise > 0 and absi(retour-prise-duree) <= 2, "Réapparition dalle %d" % indice)
		sim.replacer(depart,PI/2,Sim.CENTRE,97)
		for i in 100:
			sim.avancer(1,0,0,0,false,false,false,false)
		verifier(sim.reserve == 100 and sim.delais[indice] > 0, "Plafond de 100 et extinction dalle %d" % indice)
		sim.replacer(depart)
		verifier(sim.delais[indice] == 0, "Réactivation au nouvel engagement")
		for i in 100:
			sim.avancer(1,0,0,0,false,false,false,false)
		verifier(sim.delais[indice] == 0, "Jauge pleine, dalle laissée en place")
		sim.definir_boost_infini(true)
		sim.replacer(depart)
		for i in 100:
			sim.avancer(1,0,0,0,false,false,true,false)
		verifier(sim.reserve == 100 and sim.delais[indice] == 0, "Dalle intacte en boost infini")
		sim.definir_boost_infini(false)


## Impacts mesurés sur Rocket League (docs/technique.md) : la même braise et presque le même son pour une touche et pour un tir.
func _impacts(son: Node, sillage: Node3D) -> void:
	var niveau := func(force: float) -> float:
		var total := 0.0
		for i in 60:
			son.frapper(force)
			total += son._coups[posmod(son._tour - 1, son._coups.size())].volume_db
		return total / 60.0
	son._creux = 0.0
	verifier(absf(niveau.call(2.0) - niveau.call(8.0)) < 1.2 and niveau.call(30.0) < niveau.call(2.0) + 2.0, "Volume presque égal d'une touche à un tir")
	son._creux = 0.0
	son.frapper(1.0)
	verifier(son._creux == 0.0, "Le moteur ne baisse pas derrière une simple touche")
	son.frapper(20.0)
	verifier(son._creux > 0.8, "Les boucles s'effacent derrière une frappe")
	var braise := func(force: float) -> Array:
		sillage.effacer_frappe()
		sillage.frapper(Vector3(0, 1, 0), Vector3.UP, force, Vector3(0, 0, -10))
		return [sillage._braises.size(), sillage._etincelles.size()]
	var touche: Array = braise.call(0.5)
	verifier(touche[0] == 1 and touche == braise.call(28.0), "Même braise et mêmes étincelles à 0,5 et à 28 m/s")
	sillage._rubans.clear_surfaces()
	sillage._dessin = false
	for i in 9:
		sillage._frappe(1.0 / 60.0)
	if sillage._dessin:
		sillage._rubans.surface_end()
	verifier(sillage._braises.is_empty(), "La braise s'éteint en moins de 0,15 s")
	sillage.effacer_frappe()


func _frappe() -> void:
	# Deux petites touches trop proches n'en marquent qu'une ; une vraie frappe marque toujours ; chaque voiture a son délai.
	var marques := []
	var compter := func(_p: Vector3, _n: Vector3, force: float, _elan: Vector3, place: int): marques.append([force, place])
	sim.frappe.connect(compter)
	for cas: Array in [[0.2, 0, 0], [1.0, 0, 0], [1.0, 5, 0], [1.0, 1, 1], [9.0, 1, 0], [1.0, sim.DELAI_TOUCHE, 0]]:
		sim._pas += cas[1]
		sim.impact = cas[0]
		sim._marquer(Vector3.ZERO, Vector3.UP, Vector3.ZERO, cas[2])
	sim.frappe.disconnect(compter)
	sim.impact = 0.0
	verifier(marques == [[1.0, 0], [1.0, 1], [9.0, 0], [1.0, 0]], "Seuil et délai des touches marquées : %s" % [marques])
	var frappes := []
	var noter := func(p: Vector3, n: Vector3, force: float, _elan: Vector3, _place: int):
		frappes.append([p, n, force, sim.ballon])
	sim.frappe.connect(noter)
	sim.replacer(Vector3(0,0.17,12))
	for i in 150:
		sim.avancer(1,0,0,0,false,false,true,false)
	verifier(frappes.size() == 1, "Une seule émission au début de la frappe")
	if not frappes.is_empty():
		var f: Array = frappes[0]
		verifier(f[2] > 15.0 and f[1].is_normalized() and f[1].z < -0.75 and
			f[0].distance_to(f[3]) < 1.25, "Point, normale et intensité du choc")
	frappes.clear()
	sim.replacer()
	sim._moteur.lancer(Vector3(0,18,0), Vector3.UP*18, Vector3.ZERO)
	for i in 24:
		sim.avancer(0,0,0,0,false,false,false,false)
	verifier(frappes.is_empty() and sim.tir.y < 0, "Rebond au plafond sans effet de frappe")
	sim.frappe.disconnect(noter)


func _sauts() -> void:
	var sommets := PackedFloat32Array()
	for n in [1,2,3]:
		sim.replacer()
		var haut := 0.0
		for i in 310:
			var saut: bool = i == 0 or (n >= 2 and i == 28) or (n == 3 and i == 72)
			sim.avancer(0,0,0,0,saut,i < 24,false,false)
			haut = maxf(haut, sim.position.y)
		sommets.append(haut)
	verifier(sommets[0] > 2.2 and sommets[0] < 2.5 and sommets[1] > 4.5, "Hauteurs simple et double saut")
	verifier(absf(sommets[1] - sommets[2]) < 0.01, "Pas de troisième saut")
	var axe := Vector3.ZERO
	for annuler in [false,true]:
		sim.replacer()
		var duree := 0
		for i in 195:
			var tangage := -1 if i == 28 else (1 if annuler and i > 28 and i < 80 else 0)
			sim.avancer(0,0,tangage,0,i == 0 or i == 28,i < 22,false,false)
			duree += int(sim.flip)
			if i == 80:
				if not annuler:
					axe = sim.axes.y
				else:
					verifier(axe.distance_to(sim.axes.y) > 1, "Contre-commande pendant le flip")
		if not annuler:
			verifier(duree in [78,79] and axe.y < -0.95 and sim.au_sol, "Durée de poussée et réception du flip")
	sim.replacer()
	for i in 60:
		sim.avancer(0,0,1,1,i == 0,true,true,false)
	verifier(absf(sim.axes.x.y) > 0.2 and sim.position.y > 1.8, "Roulis et poussée en vol")


func _murs() -> void:
	sim.replacer(Vector3(16,0.17,12))
	for i in 466:
		sim.avancer(1,0,0,0,false,false,true,false)
	verifier(sim.position.y > 4 and sim.au_sol and sim.axes.y.z > 0.9, "Passage sol / mur")
	for i in 14:
		sim.avancer(0,0,0,0,i == 0,true,false,false)
	verifier(not sim.au_sol and sim.vitesse.z > 3, "Saut depuis le mur")
	for sx in [-1,1]:
		for sz in [-1,1]:
			sim.replacer(Vector3(sx*29,0.17,sz*33),atan2(-sz,-sx))
			for i in 175:
				sim.avancer(1,0,0,0,false,false,true,false)
			var normale := Vector3(-sx,0,-sz).normalized()
			verifier(sim.position.y > 4 and sim.axes.y.dot(normale) > 0.98, "Pan diagonal %s" % normale)


func _cages() -> void:
	for sx in [-1,1]:
		var angle := Vector3(sx*(Sim.Terrain.POTEAU-0.1),Sim.Terrain.BARRE-0.1,Sim.LONGUEUR+0.5)
		verifier(not Sim.Terrain.dans_cage(angle) and not Sim.Terrain.place_libre(angle,0.05),
				"Angle supérieur arrondi du but, côté %d" % sx)
		angle.y -= Sim.Terrain.ARRONDI_BUT
		verifier(Sim.Terrain.place_libre(angle,0.05), "Ouverture sous l'arrondi, côté %d" % sx)
		for sz in [-1,1]:
			sim.replacer()
			sim._moteur.lancer(Vector3(sx*7.98,5.50,sz*50.5),Vector3.BACK*sz*12,Vector3.ZERO)
			for i in 12:
				sim.avancer(0,0,0,0,false,false,false,false)
			verifier(sim.tir.x*sx < -1 and sim.tir.y < -2 and sim.tir.z*sz < 10.0,
					"Déviation près de la lucarne (%d, %d)" % [sx,sz])
	for sens: int in [-1,1]:
		sim.replacer(Vector3(0,0.17,sens*46),-sens*PI/2)
		for i in 206:
			sim.avancer(1,0,0,0,false,false,true,false)
			if i == 160:
				verifier(sim.au_sol and sim.axes.y.z*sens < -0.95 and absf(sim.position.z) > 59.6,
						"Appui au fond arrondi %d" % sens)
		verifier(sim.au_sol and sim.axes.y.y < -0.95 and sim.position.y > 6, "Appui sous la barre %d" % sens)
		verifier(not Sim.Terrain.place_libre(Vector3(0,0.93,58.8*sens),Sim.RAYON) and
			Sim.Terrain.place_libre(Vector3(0,3.21,58.8*sens),Sim.RAYON), "Placement dans le filet courbe %d" % sens)
		sim.replacer(Vector3(0,0.17,sens*12),sens*PI/2)
		var profondeur := 0.0
		for i in 490:
			sim.avancer(1,0,0,0,false,false,true,false)
			profondeur = maxf(profondeur,absf(sim.ballon.z)-Sim.LONGUEUR)
		verifier(Sim.Terrain.dans_cage(sim.position) and profondeur > 7.7 and
			profondeur < 8.0 and sim.tir.z*sens > 0,"Entrée et rebond au fond, côté %d" % sens)


func _ballon() -> void:
	sim.replacer()
	for i in 70:
		sim.avancer(1,0.5,0,0,false,false,true,false)
	var avant := sim.position
	var reserve := sim.reserve
	verifier(sim.placer_ballon("capot") and sim.tir == sim.vitesse and sim.position == avant and
		sim.reserve == reserve and sim.effet.is_zero_approx(),"Dribble en mouvement sans réinitialiser la voiture")
	for i in 15:
		sim.avancer(1,0,0,0,false,false,false,false)
	var local := sim.axes.transposed()*(sim.ballon-sim.position)
	verifier(local.y > 1.27 and local.y < 1.44 and local.z < 0.4 and local.z > -0.3,"Appui sur le haut de la caisse")
	verifier(sim.placer_ballon("devant") and absf((sim.position-sim.ballon).dot(sim.axes.z)-2.45) < 0.01
		and sim.tir == sim.vitesse,"Placement dans le sens de la voiture en virage")
	sim.replacer()
	for i in 60:
		sim.avancer(0,0,0,0,false,false,false,false)
	sim.placer_ballon("capot")
	verifier(sim.ballon.y > 1.57 and sim.ballon.y < 1.63, "Dribble lâché au-dessus du toit")
	for i in 40:
		sim.avancer(0,0,0,0,false,false,false,false)
	verifier(sim.ballon.y > 1.44 and sim.ballon.y < 1.52, "Ballon posé sur le toit à l'arrêt, %.2f m" % sim.ballon.y)
	sim.replacer()
	var depart := sim.ballon
	verifier(sim.placer_ballon("air") and sim.tir.y == 10 and sim.ballon == depart, "Lancement depuis la place du ballon")
	for i in 180:
		sim.avancer(0,0,0,0,false,false,false,false)
	verifier(sim.ballon.y > 7.8 and sim.ballon.y < 8.8,"Trajectoire libre après lancement, %.1f m" % sim.ballon.y)
	for cas in [[Vector3(20,0.93,-20),0.0],[Vector3(-12,6,10),0.0],[Vector3(3,0.93,-30),1.0],[Vector3(-25,0.93,25),1.0]]:
		sim.replacer(Vector3(0,0.17,15))
		for i in 60:
			sim.avancer(cas[1],0,0,0,false,false,false,false)
		sim.ballon = cas[0]
		verifier(sim.placer_ballon("passe") and sim.ballon == cas[0], "Passe depuis la place du ballon")
		var proche := 1e9
		for i in 420:
			sim.avancer(cas[1]*0.3,0,0,0,false,false,false,false)
			proche = minf(proche, sim.ballon.distance_to(sim.position))
		verifier(proche < 3.5, "La passe arrive sur la voiture, %.1f m" % proche)
	sim.replacer(Vector3(16,0.17,-48))
	verifier(not sim.placer_ballon("devant") and sim.ballon.is_equal_approx(Sim.CENTRE),"Placement bloqué près de la rampe")


func _garage(scene: Node) -> void:
	var accueil: Control = scene.accueil
	var Garage: GDScript = accueil.Garage
	scene.reglages.garage = Garage.DEFAUT.duplicate()
	accueil.ouvrir("garage")
	var laque: ShaderMaterial = scene.decor._laque_joueur
	verifier(laque.get_shader_parameter("sticker_id") == 1, "Sticker Éclats par défaut")
	accueil._selectionner(6)
	verifier(laque.get_shader_parameter("sticker_id") == 6 and scene.reglages.garage["sticker"] == 1, "Sticker montré sans être équipé")
	accueil._retour()
	verifier(accueil.etat == "menu" and laque.get_shader_parameter("sticker_id") == 1, "Retour sans équiper : rien ne change")
	accueil.ouvrir("garage")
	for voulu in [["sticker", 4], ["peinture", 50], ["turbo", 4]]:
		accueil._ouvrir_onglet(voulu[0])
		accueil._selectionner(voulu[1])
		accueil._valider()
	var choix: Dictionary = scene.reglages.garage
	verifier(choix["sticker"] == 4 and choix["turbo"] == 4 and choix["principal"] == Garage.teinte(2, 4).to_html(false) and
		choix["accent"] == Garage.DEFAUT["accent"], "Sticker, peinture et turbo équipés")
	verifier(scene.decor._sillage.flamme == Garage.couleur_turbo(4), "Couleurs portées par la voiture")
	var relu: Dictionary = Garage.valider(JSON.parse_string(JSON.stringify(choix)))
	verifier(relu == choix, "Garage relu à l'identique")
	verifier(Garage.valider({"sticker": 99, "turbo": "x", "principal": "rouge", "accent": 3}) ==
		{"sticker": 11, "principal": "07171c", "accent": "52dfd4", "turbo": 0}, "Réglages abîmés corrigés")
	var egarees := 0
	for nom in ["sticker", "peinture", "turbo"]:
		accueil._ouvrir_onglet(nom)
		for i in accueil._nombre():
			if accueil._element_sous(accueil._rect_element(i).get_center()) != i:
				egarees += 1
		for d in ["haut", "gauche", "bas", "droite"]:
			for k in 13:
				accueil._aller(d)
				if accueil._choix < 0 or accueil._choix >= accueil._nombre():
					egarees += 1
	verifier(egarees == 0, "Garage navigable à la souris et à la manette")
	accueil._ouvrir_onglet("turbo")
	accueil._retour()
	verifier(not scene.sim.turbo and scene.decor._sillage.tirage == 0.0, "Flamme de démonstration éteinte")
	scene.reglages.divers["format"] = 2.0
	scene.lancer_match()
	var bot: ShaderMaterial = scene.decor._laque(1)
	verifier(not accueil.actif and not scene.pause and bot.get_shader_parameter("equipe").a > 0.5, "Match lancé, bots aux couleurs d'équipe")
	scene.ouvrir_accueil()
	verifier(accueil.actif and scene.pause and scene.partie == null and scene.decor.bots.is_empty(), "Retour du match à l'accueil")


func _preferences(scene: Node) -> void:
	var r: RefCounted = scene.Reglages.new()
	var defaut: Dictionary = r.liaisons_defaut()
	r._restaurer({"camera": {"fov": null, "distance": 310.0}, "commandes": {"vibrations": "non"},
		"divers": {"volume": -5.0}, "liaisons": {"accelerer": {"clavier": [null]},
		"freiner": {"manette": [{"t": "joy_axis", "a": 99, "s": 1.0}]},
		"saut": {"clavier": []}, "boost": {"clavier": [{"t": "key", "c": KEY_P}]}}})
	verifier(r.camera.fov == 110.0 and r.camera.distance == 310.0 and not r.commandes.vibrations and r.divers.volume == 0.0,
		"Préférences abîmées ignorées et valeurs valides conservées")
	verifier(r.liaisons.accelerer == defaut.accelerer and r.liaisons.freiner == defaut.freiner,
		"Liaisons nulles ou hors limites remplacées par les touches par défaut")
	verifier(r.liaisons.saut.clavier.is_empty() and r.liaisons.boost.clavier[0].c == KEY_P,
		"Touche effacée et touche personnalisée conservées")
	var perso: Dictionary = r.liaisons_competitif()
	r._restaurer(JSON.parse_string(JSON.stringify({"liaisons": perso})))
	verifier(r.liaisons == perso, "Profil manette relu depuis le JSON")


func _commandes() -> void:
	change_scene_to_file("res://arene/arene.tscn")
	await scene_changed
	var scene := current_scene
	scene.reglages.persister = false
	_preferences(scene)
	verifier(scene.accueil.actif and scene.pause, "L'arène s'ouvre sur l'accueil")
	verifier(not scene.son.moteur.playing, "Pas de boucle moteur au démarrage")
	await _garage(scene)
	scene.jeu_libre()
	scene.son.pauser(false)
	verifier(scene.son.moteur.playing, "Moteur démarré en jeu libre")
	scene.ouvrir_accueil()
	verifier(not scene.son.moteur.playing, "Arrêt du moteur au retour à l'accueil")
	scene.jeu_libre()
	scene.reglages.reinitialiser_tout()
	scene.reglages.appliquer_input_map()
	scene.actualiser_commandes()
	scene._replacer()
	verifier(roundi(scene.sim.reserve) == 33 and scene.decor.parc.recharges.effets.size() == 34,
			"Engagement à 33 et 34 recharges en jeu")
	_camera(scene)
	_suivi_replays(scene)
	_reglages_camera(scene)
	_frequences_camera(scene)
	_lois_mesurees(scene)
	_receptions(scene)
	_bascules_camera(scene)
	_souffles(scene)
	_recharges(scene)
	var stick := InputEventJoypadMotion.new()
	stick.axis = JOY_AXIS_LEFT_X
	stick.axis_value = 0.18
	Input.parse_input_event(stick)
	await process_frame
	var correction: float = scene._axe("gauche", "droite")
	verifier(correction > 0.08 and correction < 0.12, "Petite correction au stick")
	stick.axis_value = 0.0
	Input.parse_input_event(stick)
	var touche := InputEventKey.new()
	touche.physical_keycode = KEY_W
	touche.pressed = true
	Input.parse_input_event(touche)
	await process_frame
	verifier(Input.is_action_pressed("arene_accelerer"), "Clavier physique AZERTY / QWERTY")
	touche.pressed = false
	Input.parse_input_event(touche)
	var gachette := InputEventJoypadMotion.new()
	gachette.axis = JOY_AXIS_TRIGGER_RIGHT
	gachette.axis_value = 0.6
	Input.parse_input_event(gachette)
	await process_frame
	var gaz := Input.get_action_strength("arene_accelerer")
	verifier(gaz > 0.4 and gaz < 0.8, "Gâchette analogique")
	for commande in [[JOY_BUTTON_A, "saut"], [JOY_BUTTON_B, "boost"], [JOY_BUTTON_Y, "camera"],
			[JOY_BUTTON_X, "deraper"], [JOY_BUTTON_LEFT_SHOULDER, "roulis_g"],
			[JOY_BUTTON_RIGHT_SHOULDER, "roulis_d"], [JOY_BUTTON_BACK, "replacer"],
			[JOY_BUTTON_DPAD_UP, "devant"], [JOY_BUTTON_DPAD_RIGHT, "capot"],
			[JOY_BUTTON_DPAD_LEFT, "passe"], [JOY_BUTTON_DPAD_DOWN, "air"], [JOY_BUTTON_START, "pause"]]:
		var bouton := InputEventJoypadButton.new()
		bouton.button_index = commande[0]
		bouton.pressed = true
		Input.parse_input_event(bouton)
		await process_frame
		verifier(Input.is_action_pressed("arene_" + commande[1]), "Manette " + commande[1])
		if commande[1] in ["capot","devant","passe","air"]:
			verifier(scene._axe("gauche","droite") == 0 and scene._axe("haut","bas") == 0,
				"Croix sans effet sur la direction, %s" % commande[1])
		bouton.pressed = false
		Input.parse_input_event(bouton)
		await process_frame
	verifier(scene.pause and not scene.suivi, "Bascule de la caméra et pause")
	await _reglages_commandes(scene)
	scene.queue_free()
	# Laisser le dernier son de validation du menu se terminer avant de quitter.
	await create_timer(0.5).timeout
	verifier(not InputMap.has_action("arene_saut"), "Nettoyage des commandes")
	print("Fin des tests de l'arène, erreurs = ", erreurs)
	quit(1 if erreurs else 0)


func _suivi_replays(scene: Node) -> void:
	scene.reglages.appliquer_prereglage_camera("auteur")
	scene.suivi = true
	scene._replacer()
	var largeur := _largeur_projetee(scene)
	verifier(absf(largeur - 0.107) < 0.004, "Largeur à l'engagement en caméra ballon %.2f %%" % (largeur * 100))
	var engagements := {}
	for index in Sim.ENGAGEMENTS.size():
		scene._replacer(index)
		var p: Vector3 = scene.sim.position
		var nez: Vector3 = -scene.sim.axes.z
		var cible := Vector3(-signf(p.x), 0, -1) if absf(p.x) > 10 else Vector3.FORWARD
		var balle: Vector2 = scene.camera.unproject_position(scene.sim.ballon)
		engagements[Vector2(p.x, p.z).snapped(Vector2.ONE * 0.01)] = true
		verifier(nez.dot(cible.normalized()) > 0.999 and absf(balle.x - root.get_visible_rect().size.x * 0.5) < 0.1
			and scene.sim.ballon.distance_to(Sim.CENTRE) < 0.01, "Cap et ballon à l'engagement %d" % index)
	verifier(engagements.size() == 5, "Cinq départs d'équipe distincts")
	scene.suivi = false
	for cote in [-1, 1]:
		scene._replacer()
		scene.sim.position = Vector3(cote * 40.79, 8, 0)
		scene.sim.axes = Basis(Vector3.BACK, cote * PI / 2)
		scene.sim.vitesse = Vector3.FORWARD * 14
		scene.sim.au_sol = true
		for i in 240:
			scene._afficher(Sim.PAS)
		var angles: Vector3 = scene.camera.rotation_degrees
		verifier(absf(angles.z - cote * 8.5) < 0.5 and absf(angles.x) < 2.5,
			"Horizon en conduite le long du mur %d" % cote)
		scene.sim.au_sol = false
		for i in 120:
			scene._afficher(Sim.PAS)
		verifier(absf(scene.camera.rotation_degrees.z) < 0.1, "Horizon rétabli en vol côté %d" % cote)
	for direction in [Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]:
		scene._replacer()
		scene.sim.au_sol = false
		scene.sim.vitesse = direction * 5.0
		for i in 132:
			scene.sim.flip = i < 80
			scene._afficher(Sim.PAS)
		var cap: float = scene.camera.rotation_degrees.y
		if direction == Vector3.BACK:
			verifier(absf(cap) < 1.0, "Flip arrière sans demi-tour au relâchement")
		else:
			verifier(absf(cap + direction.x * 36.0) < 8.0, "Rotation progressive du flip latéral %.1f°" % cap)
	scene.suivi = true
	scene._replacer()
	scene.sim.ballon = scene.sim.position + Vector3(0, 10, -5)
	scene._afficher(0.0)
	var hauteur: float = scene.camera.unproject_position(scene.sim.ballon).y / root.get_visible_rect().size.y
	verifier(hauteur > 0.30 and hauteur < 0.46, "Chandelle éloignée à %.1f %% du haut" % (hauteur * 100.0))
	scene.reglages.reinitialiser_tout()
	scene._replacer()


func _camera(scene: Node) -> void:
	for suivi in [false, true]:
		scene.suivi = suivi
		scene._replacer()
		var ecart := 0.0
		for i in 190:
			scene.sim.avancer(0,0,-1 if i == 28 else 0,0,i==0 or i==28,i<22,false,false)
			scene._afficher(Sim.PAS)
			ecart = maxf(ecart,absf(scene.camera.rotation.y))
		verifier(ecart < 0.02, "Cap stable en flip, suivi ballon = %s" % suivi)
		_sensations(scene)
		_camera_mur(scene)
	_colle_au_mur(scene)
	scene._replacer()
	# Franchir le point de visée pour tester le cas limite du suivi à 180°.
	scene.sim.replacer(Vector3(0,0.17,4.0),PI/2,Vector3(0,7.0,0))
	var maximum := 0.0
	for i in 150:
		var precedent: float = scene.camera.rotation.y
		scene.sim.avancer(1,0,-1 if i == 38 else 0,0,i == 18 or i == 38,i >= 18 and i < 36,true,false)
		scene._afficher(Sim.PAS)
		maximum = maxf(maximum,absf(angle_difference(precedent,scene.camera.rotation.y)))
	# 12 rad/s au plus : la vidéo monte à environ 10 sans plafond visible.
	verifier(scene.sim.position.z < 0 and maximum < 12.05 * Sim.PAS, "Passage sous le ballon sans demi-tour brusque")
	scene._replacer()
	_loi_ballon(scene)


# Caméra ballon mesurée sur les vidéos : bras dans l'axe du regard, pivot qui monte avec l'angle du
# ballon, même retard de 9/s en cap et en pente, recul selon la vitesse dans l'axe du regard.
func _loi_ballon(scene: Node) -> void:
	scene.reglages.appliquer_prereglage_camera("auteur")
	scene.suivi = true
	for degres: float in [-40.0, 0.0, 35.0]:
		var angle := deg_to_rad(degres)
		scene.sim.replacer(Vector3(0, 10, 10), PI / 2, Vector3(0, 11.1 + 6.0 * sin(angle), 10 - 6.0 * cos(angle)))
		scene.sim.vitesse = Vector3.ZERO
		scene._memoriser_poses()
		scene._afficher(0.0)
		var tete: Vector3 = scene.sim.position + Vector3(0, 1.1, 0)
		var vers: Vector3 = scene.sim.ballon - tete
		var pivot := tete + Vector3(0, 0.5222 * absf(atan2(vers.y, Vector2(vers.x, vers.z).length())), 0)
		var bras: Vector3 = pivot - scene.camera.position
		verifier(absf(bras.length() - 2.7) < 0.002 and bras.normalized().dot(-scene.camera.basis.z) > 0.99999,
			"Bras de la caméra ballon dans l'axe du regard, ballon à %d° : %.3f m, écart %.2f°" % [degres, bras.length(), rad_to_deg(bras.angle_to(-scene.camera.basis.z))])
	scene.sim.replacer(Vector3(0, 10, 10), PI / 2, Vector3(0, 11.1, -10))
	scene._memoriser_poses()
	scene._afficher(0.0)
	scene.sim.ballon = Vector3(0, 11.1, 10) + Vector3(-sin(0.5), 0, -cos(0.5)) * 20.0
	scene._memoriser_poses()
	for i in 40:
		scene._afficher(1.0 / 360.0)
	verifier(absf(angle_difference(scene.camera.rotation.y, 0.5) / 0.5 - exp(-8.5 / 9.0)) < 0.02, "Retard de la caméra ballon de 8,5/s")
	# Balle au-dessus : monter vers elle allonge le bras, retomber le raccourcit.
	var longueurs := PackedFloat32Array()
	for vy: float in [10.0, -10.0]:
		scene.sim.replacer(Vector3(0, 8, 10), PI / 2, Vector3(0, 14, 4))
		scene.sim.vitesse = Vector3(0, vy, 0)
		scene._memoriser_poses()
		for i in 120:
			scene._afficher(Sim.PAS if i > 0 else 0.0)
		longueurs.append(scene.camera.position.distance_to(scene.sim.position))
	verifier(longueurs[0] > longueurs[1] + 0.14, "Recul selon la montée ou la chute : %.2f m et %.2f m" % [longueurs[0], longueurs[1]])
	scene.sim.vitesse = Vector3.ZERO
	scene.reglages.reinitialiser_tout()
	scene._replacer()


func _largeur_projetee(scene: Node) -> float:
	# La silhouette du rendu inclut les roues, indépendamment de la boîte de collision.
	var gauche := INF
	var droite := -INF
	for piece: MeshInstance3D in scene.decor.auto.find_children("*", "MeshInstance3D", true, false):
		if not piece.visible:
			continue
		for sommet in piece.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var x: float = scene.camera.unproject_position(piece.global_transform * sommet).x
			gauche = minf(gauche, x)
			droite = maxf(droite, x)
	return (droite - gauche) / scene.get_viewport().get_visible_rect().size.x


func _reglages_camera(scene: Node) -> void:
	# Conversion FOV horizontal RL -> FOV vertical Godot (16:9).
	scene.reglages.reinitialiser_camera()
	scene.suivi = false
	scene._replacer()
	verifier(absf(scene.camera.fov - 77.55) < 0.6, "FOV horizontal 110° -> vertical ~77.5°")
	scene.reglages.camera["fov"] = 90.0
	scene.actualiser_camera_apercu()
	verifier(absf(scene.camera.fov - 58.72) < 0.6, "FOV horizontal 90° -> vertical ~58.7°")

	# Distance, Hauteur et Angle modifient directement la géométrie de la caméra.
	var z_proche: float = scene.camera.position.z
	var y_bas: float = scene.camera.position.y
	scene.reglages.camera["distance"] = 360.0
	scene.reglages.camera["hauteur"] = 160.0
	scene.reglages.camera["angle"] = -10.0
	scene.actualiser_camera_apercu()
	verifier(scene.camera.position.z > z_proche + 0.8 and scene.camera.position.y > y_bas + 0.7
		and scene.camera.rotation.x < deg_to_rad(-8.5), "Distance, hauteur et angle caméra RL")

	# Mesures de la voiture en ligne droite, profil de la vidéo de référence.
	scene.reglages.appliquer_prereglage_camera("auteur")
	scene.suivi = false
	scene._replacer()
	scene.sim.replacer(Vector3(-8,0.17,36),PI/2,Vector3(0,0.9275,-24))
	scene._afficher(0.0)
	var largeur_depart := _largeur_projetee(scene)
	verifier(absf(largeur_depart - 0.107) < 0.004, "Largeur visible à l'arrêt %.2f %%" % (100 * largeur_depart))
	var fov_depart: float = scene.camera.fov
	var passages := 0
	for i in 270:
		var precedent: float = scene._franchissement
		scene.sim.avancer(1, 0, 0, 0, false, false, true, false)
		scene._afficher(Sim.PAS)
		passages += int(scene._franchissement > precedent)
	var largeur_max := _largeur_projetee(scene)
	verifier(absf(largeur_max - 0.067) < 0.003, "Largeur visible à 23 m/s %.2f %%" % (100 * largeur_max))
	verifier(largeur_max > 0.60 * largeur_depart and largeur_max < 0.66 * largeur_depart,
		"Largeur projetée à pleine vitesse %.1f %% du départ" % (100 * largeur_max / largeur_depart))
	var zoom := tan(deg_to_rad(fov_depart * 0.5)) / tan(deg_to_rad(scene.camera.fov * 0.5))
	verifier(absf(zoom - 0.8245) < 0.005, "Champ élargi en supersonique (110° -> 120°), image réduite à %.1f %%" % (100 * zoom))
	verifier(scene.decor._sillage._bouffees.size() > 8, "Panache actif pendant la poussée")
	verifier(passages == 1 and scene._franchissement == 0.0, "Impulsion unique au passage en supersonique (%d, reste %.3f s)" % [passages, scene._franchissement])
	for i in 18:
		scene.sim.avancer(1, 0, 0, 0, false, false, false, false)
		scene._afficher(Sim.PAS)
	verifier(not scene.sim.turbo and scene.sim.supersonique and scene.decor._sillage._poussee == 0.0
		and scene.decor._sillage._traces[0].size() > 1, "Traînées de roues sans jets après relâchement")
	verifier(scene.sim.supersonique, "Détection vitesse supersonique (22 m/s)")
	scene.reglages.camera["rigidite"] = 0.0
	scene._afficher(0.0)
	var dist_souple: float = scene.camera.position.distance_to(scene.sim.position)
	scene.reglages.camera["rigidite"] = 1.0
	scene._afficher(0.0)
	var dist_rigide: float = scene.camera.position.distance_to(scene.sim.position)
	verifier(dist_souple - dist_rigide > 1.00 and dist_souple - dist_rigide < 1.20, "Rigidité : recul borné (souple %.2f > rigide %.2f)" % [dist_souple, dist_rigide])

	# Caméra ballon : centre bien un ballon en hauteur tout en gardant la voiture cadrée.
	scene.reglages.reinitialiser_camera()
	scene.suivi = true
	scene._replacer()
	scene.sim.replacer(Vector3(0, 0.17, 12), PI / 2, Vector3(0, 6.5, 0))
	scene._afficher(0.0)
	var proj_balle: Vector3 = scene.camera.global_transform.affine_inverse() * scene.sim.ballon
	var proj_auto: Vector3 = scene.camera.global_transform.affine_inverse() * scene.decor.auto.position
	# La vue reste presque à plat : le ballon monte dans l'image, comme sur la vidéo de référence.
	verifier(absf(proj_balle.x) < 0.15 and scene.camera.is_position_in_frustum(scene.sim.ballon)
		and scene.camera.is_position_in_frustum(scene.decor.auto.position) and proj_auto.y < 0.0,
		"Caméra ballon : ballon en hauteur et voiture dans le cadre")

	scene._replacer()
	verifier(scene.decor._sillage._traces[0].is_empty() and scene.decor._sillage._bouffees.is_empty() and scene._franchissement == 0.0, "Remise en place sans traînée")
	scene.sim.placer_ballon("air")
	var cadre := true
	for i in 150:
		scene.sim.avancer(0,0,0,0,false,false,false,false)
		scene._afficher(Sim.PAS)
		# Dans Rocket League, la voiture passe sous l'image quand le ballon dépasse environ 55°.
		var vers: Vector3 = scene.sim.ballon - scene.sim.position - Vector3(0, 1.1, 0)
		if atan2(vers.y, Vector2(vers.x, vers.z).length()) < deg_to_rad(55.0):
			cadre = cadre and scene.camera.is_position_in_frustum(scene.decor.auto.position)
		cadre = cadre and scene.camera.is_position_in_frustum(scene.sim.ballon)
	verifier(cadre, "Ballon lancé en l'air : toujours visible, voiture aussi jusqu'à 55°")
	scene.sim.replacer(Vector3(0,0.17,0), PI/2, Vector3(0,7,0))
	scene._afficher(0.0)
	# À la verticale, les deux sujets dépassent le champ de vision : la caméra ballon garde le ballon.
	verifier(scene.camera.is_position_in_frustum(scene.sim.ballon), "Ballon au zénith dans le champ")
	scene._replacer()
	scene.sim.avancer(1,0,0,0,false,false,true,false)
	scene._afficher(Sim.PAS * 0.5, 0.5)
	var milieu: Vector3 = scene._auto_prec.origin.lerp(scene.sim.position, 0.5)
	var affiche: Vector3 = scene.decor.auto.transform * (-Sim.CENTRE_CAISSE)
	verifier(affiche.distance_to(milieu) < 0.00001 and not affiche.is_equal_approx(scene.sim.position),
		"Interpolation à mi-pas sans modifier la simulation")

	# Vitesse de transition (1.0 vs 2.0) entre caméra voiture et caméra ballon.
	scene.reglages.reinitialiser_camera()
	scene.sim.replacer(Vector3(10, 0.17, 10), PI / 2, Vector3(-10, 0.9275, 0))
	var angles := PackedFloat32Array()
	for vit in [1.0, 2.0]:
		scene.reglages.camera["transition"] = vit
		scene.suivi = false
		scene._afficher(0.0)
		scene.suivi = true
		for i in 12:
			scene._afficher(Sim.PAS)
		angles.append(absf(scene.camera.rotation.y))
	verifier(angles[1] > angles[0] + 0.15, "Vitesse de transition caméra ballon (2.0 plus rapide que 1.0)")
	scene.reglages.reinitialiser_camera()
	scene.suivi = true
	scene._replacer()


func _frequences_camera(scene: Node) -> void:
	# Même passage sous un ballon haut, en changeant uniquement la cadence du rendu.
	scene.reglages.appliquer_prereglage_camera("auteur")
	var reference := Vector3.ZERO
	var dispersion := 0.0
	var tangage := 0.0
	var rayon := 0.0
	Input.action_press("arene_boost")
	for hz: int in [30, 60, 120, 144, 240]:
		scene._replacer()
		scene.sim.replacer(Vector3(0,0.17,10), PI/2, Vector3(0,10,0))
		scene._memoriser_poses()
		scene._afficher(0.0)
		for i in 2 * hz:
			var avant: float = scene.camera.position.distance_to(scene.decor.auto.position)
			var angle: float = scene.camera.rotation.x
			scene._process(1.0 / hz)
			var apres: float = scene.camera.position.distance_to(scene.decor.auto.position)
			rayon = maxf(rayon, absf(apres - avant) * hz)
			tangage = maxf(tangage, absf(scene.camera.rotation.x - angle) * hz)
		if hz == 30:
			reference = scene.camera.position
		dispersion = maxf(dispersion, reference.distance_to(scene.camera.position))
	Input.action_release("arene_boost")
	# L’œil retenu par le sol se rapproche vite de la voiture, comme dans la vidéo, où la pente
	# tourne jusqu'à 4,6 rad/s sous un ballon proche.
	verifier(dispersion < 0.01 and rayon < 7.5 and tangage < 5.5,
		"Caméra de 30 à 240 Hz, écart final %.4f m, rayon %.2f m/s, tangage %.2f rad/s" % [dispersion, rayon, tangage])
	scene.reglages.reinitialiser_tout()
	scene._replacer()


# Lois mesurées sur les vidéos de Rocket League (docs/camera.md).
func _lois_mesurees(scene: Node) -> void:
	scene.reglages.appliquer_prereglage_camera("auteur")
	scene.reglages.camera.secousses = false
	# Ni le turbo ni la frappe n'ajoutent de mouvement propre à la caméra.
	for suivi in [true, false]:
		scene.suivi = suivi
		var vues: Array[Transform3D] = []
		for turbo in [false, true]:
			scene._replacer()
			scene.sim.vitesse = Vector3(0, 0, -10)
			scene._recaler()
			for i in 20:
				scene.sim.turbo = turbo
				if turbo and i == 5:
					scene.sim.impact = 24.0
					scene.sim.frappe.emit(scene.sim.position, Vector3.UP, 24.0, Vector3.ZERO, 0)
				scene._afficher(Sim.PAS)
			vues.append(scene.camera.transform)
		verifier(vues[0].is_equal_approx(vues[1]), "Turbo et frappe sans à-coup de caméra, vue ballon %s" % suivi)
	# Saut : la voiture monte dans l'image au décollage, puis y plonge à la réception.
	scene.suivi = false
	scene._replacer()
	var repos := _hauteur_ecran(scene)
	var haut := repos
	var bas := repos
	var saut := 0.0
	var prec := repos
	for i in 260:
		scene.sim.avancer(0, 0, 0, 0, i == 0, i < 24, false, false)
		scene._afficher(Sim.PAS)
		var y := _hauteur_ecran(scene)
		haut = minf(haut, y)
		bas = maxf(bas, y)
		saut = maxf(saut, absf(y - prec))
		prec = y
	verifier(repos - haut > 0.01 and bas - repos > 0.015, "Saut, la voiture monte de %.1f %% puis plonge de %.1f %%" % [100*(repos-haut), 100*(bas-repos)])
	verifier(saut < 0.02 and absf(prec - repos) < 0.005, "Saut sans saccade, %.2f %% par image au plus" % (100*saut))
	# Virage : la voiture se décale vers l'extérieur, d'autant de chaque côté.
	var decalages: Array[float] = []
	for sens in [-1.0, 1.0]:
		scene._replacer()
		for i in 150:
			scene.sim.avancer(1, sens, 0, 0, false, false, false, false)
			scene._afficher(Sim.PAS)
		var tourne: float = scene.sim.axes.y.dot(Vector3.UP) * sens
		decalages.append((scene.camera.unproject_position(scene.sim.position).x / scene.get_viewport().get_visible_rect().size.x - 0.5) * signf(tourne))
	verifier(absf(decalages[0] + decalages[1]) > 0.0 and absf(decalages[0]) > 0.005 and absf(absf(decalages[0]) - absf(decalages[1])) < 0.004,
		"Virages, décalage de %.1f %% et %.1f %% de la largeur" % [100*decalages[0], 100*decalages[1]])
	scene._replacer()
	scene.reglages.reinitialiser_tout()


func _hauteur_ecran(scene: Node) -> float:
	return scene.camera.unproject_position(scene.sim.position).y / scene.get_viewport().get_visible_rect().size.y


func _souffles(scene: Node) -> void:
	# Un souffle par saut réel : sol, double, flip, et rien pour un troisième appui.
	var genres: Array[StringName] = []
	var noter := func(genre: StringName) -> void: genres.append(genre)
	scene.sim.propulsion.connect(noter)
	scene._replacer()
	for i in 90:
		scene.sim.avancer(0, 0, 0, 0, i in [0, 40, 60], i < 12, false, false)
	verifier(genres == [&"saut", &"double"], "Souffles du saut et du double saut : %s" % [genres])
	genres.clear()
	scene._replacer()
	for i in 60:
		var flip: bool = i >= 40
		scene.sim.avancer(0, 0, -1 if flip else 0, 0, i in [0, 40], i < 12, false, false)
	verifier(genres == [&"saut", &"flip"], "Souffles du saut et du flip : %s" % [genres])
	scene.sim.propulsion.disconnect(noter)
	var sillage: Node3D = scene.decor._sillage
	scene._replacer()
	scene.sim.avancer(0, 0, 0, 0, true, true, false, false)
	scene._afficher(Sim.PAS)
	verifier(sillage._bulle.visible and sillage._age_bulle < 0.05, "Onde visible au départ du saut")
	for i in 120:
		scene._afficher(Sim.PAS)
	verifier(not sillage._bulle.visible and sillage._jets.is_empty(), "Onde et fumée dissipées en une seconde")
	scene._replacer()


func _bascules_camera(scene: Node) -> void:
	scene.reglages.appliquer_prereglage_camera("auteur")
	# Saut sur place : sans vitesse à plat, quitter le ballon garde un cap défini.
	scene.suivi = true
	scene._replacer()
	scene.sim.au_sol = false
	scene.sim.vitesse = Vector3(0, 3, 0)
	scene._afficher(Sim.PAS)
	scene.suivi = false
	for i in 60:
		scene._afficher(Sim.PAS)
	verifier(absf(scene._axe_auto.length() - 1.0) < 0.01 and absf(scene.camera.rotation.y) < 0.02,
		"Bascule pendant un saut sur place")
	# Ballon dépassé à pleine vitesse : la vue ballon, suivie en cachette, n'a pas de retard.
	scene.suivi = false
	scene._replacer()
	scene.sim.position = Vector3(0, 0.17, 1)
	scene.sim.ballon = Vector3(2, 0.93, 0)
	scene.sim.vitesse = Vector3(0, 0, -23)
	scene._memoriser_poses()
	scene._afficher(0.0)
	for i in 12:
		scene.sim.position.z -= 23 * Sim.PAS
		scene._memoriser_poses()
		scene._afficher(Sim.PAS)
	var vers: Vector3 = scene.sim.ballon - scene.sim.position
	verifier(absf(angle_difference(scene._cap_balle, atan2(-vers.x, -vers.z))) < 0.01, "Bascule droit vers un ballon dépassé")
	# La voiture a tourné pendant la vue ballon : rebasculer avant la fin du mouvement ne fait pas sauter la vue.
	scene._replacer()
	scene.sim.position = Vector3(0, 0.17, 10)
	scene.sim.ballon = scene.sim.position + Vector3(0, 0.76, -40).rotated(Vector3.UP, deg_to_rad(10))
	scene.sim.vitesse = Vector3(0, 0, -15)
	scene._memoriser_poses()
	scene._afficher(0.0)
	var pas_cap := PackedFloat32Array()
	for i in 35:
		scene.suivi = i < 25
		scene.sim.vitesse = Vector3(0, 0, -15).rotated(Vector3.UP, PI / 2 * minf(1.0, (i + 1) / 25.0))
		var avant: float = scene.camera.rotation.y
		scene._afficher(1.0 / 60.0)
		pas_cap.append(rad_to_deg(absf(angle_difference(avant, scene.camera.rotation.y))))
	verifier(pas_cap[25] < pas_cap[26] * 1.5, "Bascules rapprochées sans à-coup (%.1f° puis %.1f°)" % [pas_cap[25], pas_cap[26]])
	# En vol, la caméra voiture repart dans le sens de la trajectoire.
	scene.suivi = true
	scene._replacer()
	scene.sim.au_sol = false
	scene.sim.vitesse = Vector3(15, 0, 0)
	scene._afficher(Sim.PAS)
	scene.suivi = false
	for i in 60:
		scene._afficher(Sim.PAS)
	verifier(absf(angle_difference(scene.camera.rotation.y, -PI / 2)) < deg_to_rad(6.0), "Bascule en vol vers la trajectoire")
	# Décoller du plafond : le pivot change de côté sans saut.
	scene._replacer()
	scene.sim.position = Vector3(0, Sim.HAUTEUR - 0.17, 0)
	scene.sim.axes = Basis(Vector3.BACK, PI)
	scene.sim.vitesse = Vector3.FORWARD * 14
	scene.sim.au_sol = true
	for i in 120:
		scene._afficher(Sim.PAS)
	scene.sim.au_sol = false
	var saut := 0.0
	for i in 120:
		var avant: Vector3 = scene.camera.position
		scene._afficher(Sim.PAS)
		saut = maxf(saut, avant.distance_to(scene.camera.position))
	verifier(saut < 0.25, "Décollage du plafond sans saut de caméra (%.2f m par pas)" % saut)
	# Distance minimale et rigidité nulle en reculant : l'œil reste derrière le pivot.
	scene.reglages.camera["distance"] = 100.0
	scene.reglages.camera["rigidite"] = 0.0
	scene._replacer()
	scene.sim.vitesse = Vector3.BACK * 23
	for i in 120:
		scene._afficher(Sim.PAS)
	verifier(scene.camera.position.is_finite() and scene.camera.position.z - scene.sim.position.z > 0.4,
		"Marche arrière rapide avec la distance minimale")
	scene.reglages.reinitialiser_tout()
	scene.suivi = true
	scene._replacer()


func _receptions(scene: Node) -> void:
	# Chute libre de six mètres. Mesurer la variation de vitesse par seconde,
	# puis le rattrapage du cap à la sortie d'un dérapage simulé.
	scene.reglages.appliquer_prereglage_camera("auteur")
	for ballon in [false, true]:
		scene.suivi = ballon
		for hz: int in [30, 60, 120, 240]:
			scene._replacer()
			scene.sim.replacer(Vector3(0,6.17,12), PI/2, Sim.CENTRE)
			scene._memoriser_poses()
			scene._afficher(0.0)
			var vy := 0.0
			var pic := 0.0
			var vy_auto := 0.0
			var pic_auto := 0.0
			var cadre := true
			for i in 2 * hz:
				var avant: float = scene.camera.position.y
				var avant_auto: float = scene.decor.auto.position.y
				scene._process(1.0 / hz)
				var vitesse: float = (scene.camera.position.y - avant) * hz
				var vitesse_auto: float = (scene.decor.auto.position.y - avant_auto) * hz
				if i >= hz:
					pic = maxf(pic, absf(vitesse - vy) * hz)
					pic_auto = maxf(pic_auto, absf(vitesse_auto - vy_auto) * hz)
				vy = vitesse
				vy_auto = vitesse_auto
				cadre = cadre and scene.camera.is_position_in_frustum(scene.decor.auto.position)
			var fin: float = scene.camera.position.y
			scene._afficher(0.0)
			# Dans Rocket League, la caméra suit la voiture sans à-coup ajouté (amorti 4/s du décalage vertical).
			verifier(cadre and scene.sim.au_sol and pic < 1.15 * pic_auto + 20.0 and absf(fin - scene.camera.position.y) < 0.015,
				"Réception %d Hz, ballon %s, pic %.1f m/s² (voiture %.1f), cadre %s" % [hz, ballon, pic, pic_auto, cadre])
	scene.suivi = false
	scene._replacer()
	var vitesse_cap := 0.0
	var pic_cap := 0.0
	for i in 180:
		# Un quart de tour en une demi-seconde, comme un dérapage.
		scene.sim.axes = Basis(Vector3.UP, PI/2 * minf(1.0, i / 60.0))
		var avant: float = scene.camera.rotation.y
		scene._afficher(Sim.PAS)
		var vitesse := angle_difference(avant, scene.camera.rotation.y) / Sim.PAS
		pic_cap = maxf(pic_cap, absf(vitesse - vitesse_cap) / Sim.PAS)
		vitesse_cap = vitesse
	verifier(pic_cap < 150.0 and absf(scene.camera.rotation.y - PI/2) < 0.002,
		"Pic de rotation sur un quart de tour %.1f rad/s²" % pic_cap)
	scene.suivi = true
	scene._replacer()
	scene.sim.placer_ballon("air")
	scene._memoriser_poses()
	var visibles := true
	var frappe := false
	for i in 200:
		if i == 49:
			scene._saut_demande = true
			Input.action_press("arene_saut")
			Input.action_press("arene_bas")
		if i == 63:
			Input.action_release("arene_saut")
			Input.action_release("arene_bas")
			Input.action_press("arene_boost")
		if i == 83:
			Input.action_release("arene_boost")
		scene._process(1.0/60)
		frappe = frappe or scene.sim.impact > 0
		var cam: Camera3D = scene.camera
		visibles = visibles and cam.is_position_in_frustum(scene.decor.auto.position)
		visibles = visibles and cam.is_position_in_frustum(scene.decor.balle.position)
	verifier(frappe and visibles, "Frappe aérienne, ballon et voiture visibles jusqu’à la réception")
	scene.reglages.reinitialiser_tout()
	scene.suivi = true
	scene._replacer()


func _reglages_commandes(scene: Node) -> void:
	scene.definir_pause(false)
	scene.reglages.reinitialiser_tout()
	scene.reglages.appliquer_input_map()

	# Vue arrière retourne la caméra de ~180°.
	scene.suivi = false
	scene._replacer()
	var ev_arr := InputEventKey.new()
	ev_arr.physical_keycode = KEY_V
	ev_arr.pressed = true
	Input.parse_input_event(ev_arr)
	await process_frame
	scene._afficher(0.0)
	verifier(scene.vue_arriere and absf(absf(scene.camera.rotation.y) - PI) < 0.08, "Vue arrière 180°")
	ev_arr.pressed = false
	Input.parse_input_event(ev_arr)
	await process_frame

	# Zone morte d'esquive (Dodge Deadzone) : faible inclinaison -> double saut sans flip, forte -> flip.
	scene.set_process(false)
	scene.reglages.appliquer_prereglage_camera("auteur")
	for essai in [[-0.45, false], [-0.54, false], [-0.56, true], [-0.85, true]]:
		scene._replacer()
		var s1 := InputEventKey.new()
		s1.physical_keycode = KEY_SPACE
		s1.pressed = true
		Input.parse_input_event(s1)
		await process_frame
		for i in 12:
			scene._process(Sim.PAS)
		var s1_rel := InputEventKey.new()
		s1_rel.physical_keycode = KEY_SPACE
		s1_rel.pressed = false
		Input.parse_input_event(s1_rel)
		await process_frame
		for i in 16:
			scene._process(Sim.PAS)
		var stick_y := InputEventJoypadMotion.new()
		stick_y.axis = JOY_AXIS_LEFT_Y
		stick_y.axis_value = float(essai[0])
		var s2 := InputEventKey.new()
		s2.physical_keycode = KEY_SPACE
		s2.pressed = true
		Input.parse_input_event(stick_y)
		Input.parse_input_event(s2)
		await process_frame
		for i in 4:
			scene._process(Sim.PAS)
		var attendu: bool = essai[1]
		verifier(scene.sim.flip == attendu,
			"Zone morte esquive (stick %.2f -> flip %s)" % [float(essai[0]), attendu])
		var s2_rel := InputEventKey.new()
		s2_rel.physical_keycode = KEY_SPACE
		s2_rel.pressed = false
		var stick_z := InputEventJoypadMotion.new()
		stick_z.axis = JOY_AXIS_LEFT_Y
		stick_z.axis_value = 0.0
		Input.parse_input_event(s2_rel)
		Input.parse_input_event(stick_z)
		await process_frame

	# Tonneau libre (Free Air Roll) : maintenir Maj + droite fait tourner en roulis dans les airs.
	scene._replacer()
	var saut_t := InputEventKey.new()
	saut_t.physical_keycode = KEY_SPACE
	saut_t.pressed = true
	Input.parse_input_event(saut_t)
	await process_frame
	for i in 18:
		scene._process(Sim.PAS)
	var saut_t_rel := InputEventKey.new()
	saut_t_rel.physical_keycode = KEY_SPACE
	saut_t_rel.pressed = false
	var tonneau := InputEventKey.new()
	tonneau.physical_keycode = KEY_SHIFT
	tonneau.pressed = true
	var droite := InputEventKey.new()
	droite.physical_keycode = KEY_D
	droite.pressed = true
	Input.parse_input_event(saut_t_rel)
	Input.parse_input_event(tonneau)
	Input.parse_input_event(droite)
	await process_frame
	for i in 55:
		scene._process(Sim.PAS)
	verifier(absf(scene.sim.axes.x.y) > 0.25 and absf(scene.sim.axes.z.x) < 0.15,
		"Tonneau libre convertit la direction en roulis aérien")
	var tonneau_rel := InputEventKey.new()
	tonneau_rel.physical_keycode = KEY_SHIFT
	tonneau_rel.pressed = false
	var droite_rel := InputEventKey.new()
	droite_rel.physical_keycode = KEY_D
	droite_rel.pressed = false
	Input.parse_input_event(tonneau_rel)
	Input.parse_input_event(droite_rel)
	scene.set_process(true)
	await process_frame

	# Personnalisation des touches + préréglage Compétitif.
	scene.reglages.definir_liaison("boost", "clavier", {"t": "key", "c": KEY_F})
	var f_ev := InputEventKey.new()
	f_ev.physical_keycode = KEY_F
	f_ev.pressed = true
	Input.parse_input_event(f_ev)
	await process_frame
	verifier(Input.is_action_pressed("arene_boost"), "Réassignation dynamique d'une touche (Turbo -> F)")
	f_ev.pressed = false
	Input.parse_input_event(f_ev)
	scene.reglages.reinitialiser_liaisons(true)
	scene.reglages.appliquer_input_map()
	verifier(scene.reglages.texte_liaison("boost", "manette") == "RB"
		and scene.reglages.texte_liaison("deraper", "manette") == "LB",
		"Préréglage touches Compétitif (LB/RB)")

	# Bouton A de la manette sélectionne le bouton focalisé dans le menu pause / options.
	scene.definir_pause(true, "pause")
	await process_frame
	await process_frame
	var btn_a := InputEventJoypadButton.new()
	btn_a.button_index = JOY_BUTTON_A
	btn_a.pressed = true
	Input.parse_input_event(btn_a)
	await process_frame
	var btn_a_rel := InputEventJoypadButton.new()
	btn_a_rel.button_index = JOY_BUTTON_A
	btn_a_rel.pressed = false
	Input.parse_input_event(btn_a_rel)
	await process_frame
	verifier(not scene.pause, "Bouton A manette valide le bouton focalisé (Reprendre)")

	# Préréglage Auteur : applique la config extraite du replay sans changer les défauts.
	scene.reglages.reinitialiser_tout()
	verifier(absf(float(scene.reglages.camera["hauteur"]) - 100.0) < 0.01
		and absf(float(scene.reglages.commandes["sens_direction"]) - 1.0) < 0.01,
		"Réglages par défaut inchangés")
	scene.reglages.appliquer_prereglage_camera("auteur")
	verifier(absf(float(scene.reglages.camera["fov"]) - 110.0) < 0.01
		and absf(float(scene.reglages.camera["distance"]) - 270.0) < 0.01
		and absf(float(scene.reglages.camera["hauteur"]) - 110.0) < 0.01
		and absf(float(scene.reglages.camera["angle"]) + 3.0) < 0.01
		and absf(float(scene.reglages.camera["rigidite"]) - 0.35) < 0.01
		and absf(float(scene.reglages.camera["pivot"]) - 4.0) < 0.01
		and absf(float(scene.reglages.camera["transition"]) - 1.2) < 0.01
		and absf(float(scene.reglages.commandes["sens_direction"]) - 1.4) < 0.01,
		"Préréglage Auteur (caméra + sensibilité 1.40)")
	verifier(is_equal_approx(scene.reglages.commandes.sens_air,1.45)
		and is_equal_approx(scene.reglages.commandes.zone_morte,0.10)
		and is_equal_approx(scene.reglages.commandes.zone_esquive,0.55)
		and is_equal_approx(scene.reglages.commandes.zone_camera,0.10), "Profil Auteur complet")
	verifier(scene._pivot_manette(Vector2(0.09,0)).is_zero_approx()
		and scene._pivot_manette(Vector2(0.11,0)).x > 0.0
		and scene._pivot_manette(Vector2.ONE).is_normalized(), "Stick droit progressif à partir de 0,10")

	scene.reglages.reinitialiser_tout()
	scene.reglages.appliquer_input_map()


func _vent(scene: Node) -> void:
	var sim: RefCounted = scene.sim
	var sillage: Node = scene.decor._sillage
	var rouler := func(n: int, gaz: float, boost: bool, haut := 0.0, sauter := false) -> void:
		for i in n:
			scene._memoriser_poses()
			sim.avancer(gaz, 0, haut, 0, sauter and i == 0, sauter and i < 12, boost, false)
			scene._afficher(1.0 / 120.0)
			scene.son.actualiser(sim, 1.0 / 120.0)
	scene._replacer()
	sim.replacer(Vector3(0, 0.17, 44), PI / 2, Vector3(25, 0.93, -30), 100.0)
	rouler.call(150, 1.0, false)
	verifier(not sim.supersonique and sillage._airs.is_empty() and sillage._ondes[0].is_empty() and scene.son._vent.volume_db < -30.0,
		"Pas de vent aux gaz seuls")
	verifier(sillage._feux == 1.0 and not sillage._accrochees.is_empty() and sillage._bouffees.is_empty(), "Gaz seuls : feux allumés, bouffées accrochées, aucune traînée")
	rouler.call(160, 1.0, true)
	var airs := 0
	for i in 40:
		rouler.call(1, 1.0, true)
		airs = maxi(airs, sillage._airs.size())
	verifier(sim.supersonique and airs > 0 and airs < 9 and sillage._ondes[0].size() > 3, "Traits d'air et filets en supersonique (%d)" % airs)
	verifier(sillage._accrochees.is_empty() and sillage._bouffees.size() > 40, "Turbo : la traînée remplace les bouffées accrochées")
	verifier(scene.son._vent.volume_db > -7.0, "Le vent s'entend en supersonique (%.0f dB)" % scene.son._vent.volume_db)
	# Sur la vidéo du match, une voiture supersonique en vol ne laisse ni trait de roue ni trait d'air.
	rouler.call(45, 1.0, true, 0.0, true)
	verifier(sim.supersonique and not sim.au_sol and sillage._traces[0].is_empty() and sillage._ondes[0].is_empty() and sillage._airs.is_empty(),
		"Supersonique en vol sans trait de roue ni d'air (sol %s, traits %d, filets %d, air %d)" % [sim.au_sol, sillage._traces[0].size(), sillage._ondes[0].size(), sillage._airs.size()])
	scene._replacer()
	verifier(sillage._airs.is_empty() and sillage._ondes[0].is_empty(), "Vent effacé à la remise en place")
	sim.replacer(Vector3(0, 0.17, 10))
	rouler.call(30, 0.0, false, 0.0, true)
	verifier(sillage._filets[0].is_empty(), "Aucun filet pendant un simple saut")
	rouler.call(40, 0.0, false, -1.0, true)
	verifier(sillage._filets.all(func(f: Array) -> bool: return f.size() > 4), "Quatre filets de vent pendant le flip %s" % [sillage._filets.map(func(f: Array) -> int: return f.size())])
	rouler.call(160, 0.0, false)
	verifier(sillage._filets[0].is_empty(), "Les filets s'effacent après le flip")


func _flip_reset(scene: Node) -> void:
	var sim: RefCounted = scene.sim
	var genres: Array[StringName] = []
	var noter := func(genre: StringName) -> void: genres.append(genre)
	sim.propulsion.connect(noter)
	scene._replacer()
	sim.replacer(Vector3(0, 0.17, 10))
	var pas := func(n: int, haut: float, sauter: bool) -> void:
		for i in n:
			scene._memoriser_poses()
			sim.avancer(0, 0, haut, 0, sauter and i == 0, sauter and i < 12, false, false)
			scene._afficher(1.0 / 120.0)
	pas.call(40, 0.0, true)
	pas.call(40, 0.0, true) # le double saut dépense le flip
	verifier(genres == [&"saut", &"double"] and not sim.au_sol, "Flip dépensé avant le reset : %s" % [genres])
	var disque: float = scene.decor._sillage._age_disque
	genres.clear()
	pas.call(4, -1.0, true)
	var refuse := genres.is_empty()
	sim._moteur.lancer(sim.position - sim.axes.y * 1.2, sim.vitesse + sim.axes.y * 4.0, Vector3.ZERO)
	pas.call(12, 0.0, false)
	sim._moteur.lancer(Vector3(25, 0.93, -30), Vector3.ZERO, Vector3.ZERO)
	pas.call(30, 0.0, false)
	pas.call(4, -1.0, true)
	verifier(refuse and genres == [&"reset", &"flip"], "Le ballon rend un flip déjà dépensé (%s)" % [genres])
	scene._replacer()
	# Le ballon arrive sous les roues, dans l'axe du châssis.
	sim.replacer(Vector3(0, 0.17, 10))
	genres.clear()
	pas.call(60, 0.0, true)
	sim._moteur.lancer(sim.position - sim.axes.y * 1.32, sim.vitesse + sim.axes.y * 2.5, Vector3.ZERO)
	pas.call(6, 0.0, false)
	verifier(genres.count(&"reset") == 1 and disque >= 0.18 and scene.decor._sillage._age_disque < 0.1,
		"Flip reset : les roues reprennent appui sur le ballon (%s)" % [genres])
	pas.call(30, 0.0, false)
	verifier(genres.count(&"reset") == 1, "Un seul signal par reset")
	scene._replacer()
	sim.replacer(Vector3(0, 0.17, 10))
	genres.clear()
	pas.call(200, 0.0, true)
	verifier(sim.au_sol and not genres.has(&"reset"), "Retomber sur l'herbe n'est pas un flip reset")
	sim.propulsion.disconnect(noter)


func _sensations(scene: Node) -> void:
	var son: Node = scene.son
	var tour := func(gaz: float, volant: float, boost: bool, images: int) -> void:
		for i in images:
			for pas in 2:
				scene._memoriser_poses()
				scene.sim.avancer(gaz, volant, 0, 0, false, false, boost, false)
			scene._afficher(1.0 / 60.0)
			son.actualiser(scene.sim, 1.0 / 60.0)
	scene._replacer()
	scene.sim.replacer(Vector3(0, 0.17, 40))
	tour.call(0.0, 0.0, false, 20)
	var ralenti: float = son.moteur.volume_db
	tour.call(1.0, 0.0, false, 120)
	verifier(son.moteur.volume_db > ralenti + 20.0 and son.moteur.volume_db > -8.0 and son._regime > 40.0,
		"Le moteur force à l'accélération (%.0f dB, %.0f Hz)" % [son.moteur.volume_db, son._regime])
	verifier(scene.decor._sillage._mottes.is_empty(), "Aucune motte en ligne droite lancée")
	tour.call(1.0, 1.0, false, 30)
	var mottes: Array = scene.decor._sillage._mottes
	verifier(mottes.size() > 3, "Mottes arrachées en virage : %d" % mottes.size())
	# La dernière partie seulement : les autres sont restées derrière, dans la courbe.
	verifier(not mottes.is_empty() and (mottes[-1].p - scene.sim.position).dot(scene.sim.axes.x) < 0.0, "Elles partent de la roue extérieure au virage")
	tour.call(1.0, 0.0, true, 10)
	verifier(son.souffle.volume_db - son.moteur.volume_db < 6.0 and son._pousse, "Le turbo ne couvre pas le moteur")
	_impacts(son, scene.decor._sillage)
	scene._replacer()
	scene.sim.replacer(Vector3(0, 0.17, 44))
	var baisses := 0
	for i in 420:
		var avant: float = son._regime
		tour.call(1.0, 0.0, false, 1)
		baisses += 1 if son._regime < avant and son._embrayage > 0.0 and son._embrayage > son.PASSAGE - 0.03 else 0
	verifier(baisses >= 2 and son._rapport >= 2, "Le moteur passe ses vitesses (%d, régime %.0f Hz)" % [son._rapport + 1, son._regime])
	_flip_reset(scene)
	_vent(scene)
	scene._replacer()
	verifier(scene.decor._sillage._mottes.is_empty(), "Mottes effacées à la remise en place")
	verifier(not scene.reglages.COMMANDES_DEFAUT["vibrations"], "Vibrations désactivées par défaut")


func _camera_mur(scene: Node) -> void:
	for cote: int in [-1,1]:
		scene._replacer()
		scene.sim.replacer(Vector3(cote*16,0.17,12))
		var distance := 10.0
		var saut := 0.0
		var cadre := true
		var balle := true
		for i in 502:
			var avant: Vector3 = scene.camera.position
			scene.sim.avancer(1,0,0,0,i == 469,i >= 469,true,false)
			scene._afficher(Sim.PAS)
			if i > 387:
				saut = maxf(saut,avant.distance_to(scene.camera.position))
				distance = minf(distance,scene.camera.position.distance_to(scene.sim.position))
				cadre = cadre and scene.camera.is_position_in_frustum(scene.decor.auto.position)
				balle = balle and scene.camera.is_position_in_frustum(scene.sim.ballon)
		verifier(cadre and (not scene.suivi or balle) and saut < 0.42 and distance > 1.7,
			"Caméra au mur %d, ballon %s, pas %.2f m, recul min %.2f m, cadre %s, balle %s" %
			[cote,scene.suivi,saut,distance,cadre,balle])


## Quitter le mur d'un saut, le retrouver au wavedash : la voiture ne doit pas tressauter à l'écran.
## Avant le 25 décembre, elle sautait de 58 px (sur 1920) au départ et de 49 px au contact.
## Prise, extinction et retour des recharges (docs/technique.md, « Recharges »).
func _recharges(scene: Node) -> void:
	var parc: Node3D = scene.decor.parc.recharges
	scene.sim.definir_boost_infini(false)
	scene._replacer()
	scene._afficher(Sim.PAS)
	verifier(range(34).all(func(i): return not parc.en_effet(i) and parc._pleins[i] == 1.0 and parc.effets[i].visible == (scene.sim.dalles[i].y > 0)),
			"Recharges allumées sans éclat à l'engagement, boules visibles")
	for indice: int in [0, 28]:
		var grande := indice == 28
		var depart: Vector3 = scene.sim.dalles[indice] + Vector3.BACK * 4.0
		depart.y = Sim.DEPART.y
		scene.sim.replacer(depart, PI / 2, Vector3(0, 0.93, 20), 33.3)
		scene._recaler()
		scene._afficher(Sim.PAS)
		var eclats := [0, 0]
		var lueur := 0
		var montre := []
		for i in (1200 if grande else 480) + 200:
			scene.sim.avancer(1 if i < 90 else 0, 0, 0, 0, false, false, false, false)
			scene._afficher(Sim.PAS)
			var pris: bool = scene.sim.delais[indice] > 0.0
			if parc.en_effet(indice):
				eclats[0 if pris else 1] += 1
			if pris:
				lueur += int(parc._pleins[indice] > 0.0)
				montre.append(scene.compteur._montre)
		verifier(absf(eclats[0] * Sim.PAS - parc.FIN_PRISE) < 0.03 and absf(eclats[1] * Sim.PAS - parc.FIN_RETOUR) < 0.03,
				"Recharge %d : éclat de prise %.2f s, de retour %.2f s" % [indice, eclats[0] * Sim.PAS, eclats[1] * Sim.PAS])
		verifier(absf(lueur * Sim.PAS - (parc.EXTINCTION if grande else 0.0)) < 0.02 and parc._pleins[indice] == 1.0, "Recharge %d : éteinte après la prise, rallumée au retour" % indice)
		var but := 100.0 if grande else 45.3
		verifier(montre[0] < but - 8.0 and montre[12] > montre[0] + 6.0 and is_equal_approx(montre[60], but), "Le chiffre de la jauge grimpe jusqu'à %d" % but)
	# Un autre joueur ramasse : son éclat se voit, notre jauge ne bouge pas.
	scene._replacer()
	scene._afficher(Sim.PAS)
	var delais: PackedFloat32Array = scene.sim.delais
	delais[31] = 9.99
	scene.sim.delais = delais
	scene._afficher(Sim.PAS)
	verifier(parc.en_effet(31) and scene.compteur._eclat > 1.0, "Prise d'un autre : éclat sur le terrain, pas sur notre jauge")
	# Une remise en place rallume tout sans éclat.
	scene._replacer()
	scene._afficher(Sim.PAS)
	verifier(not range(34).any(func(i): return parc.en_effet(i)), "Aucun éclat à la remise en place")
	verifier(absf(angle_difference(parc.orientation(Vector3(-31, 0.73, -41)), -PI * 0.75)) < 0.01 and is_zero_approx(parc.orientation(Vector3(36, 0.73, 0))),
			"Une branche des grands socles vise le mur ou le coin")


func _colle_au_mur(scene: Node) -> void:
	var sim: RefCounted = scene.sim
	for suivi in [true, false]:
		scene._replacer()
		scene.reglages.reinitialiser_camera()
		scene.suivi = suivi
		sim.replacer(Vector3(-22, 0.17, 25), 0.6, Vector3(10, 0.93, -10), 100.0)
		scene._recaler()
		var ecran := []
		var contacts := 0
		var sol := true
		var tenu := false
		for i in 420:
			var t: float = i * Sim.PAS
			var dash: bool = t >= 2.19 and t < 2.23
			var saut: bool = dash or (t >= 2.0 and t < 2.025)
			var volant := 0.8 if t >= 1.35 and t < 1.75 else (-1.0 if dash else 0.0)
			scene._memoriser_poses()
			sim.avancer(1, volant, 0, 0, saut and not tenu, saut, t < 1.75, false, volant)
			contacts += int(sim.au_sol and not sol)
			sol = sim.au_sol
			tenu = saut
			if i % 2 == 1:
				scene._afficher(Sim.PAS * 2.0)
				ecran.append(scene.camera.unproject_position(scene._auto_prec.origin.lerp(sim.position, 1.0)) / scene.get_viewport().get_visible_rect().size * Vector2(1920, 1080))
		var pire := 0.0
		for i in range(20, ecran.size()):
			pire = maxf(pire, (ecran[i] - 2.0 * ecran[i - 1] + ecran[i - 2]).length())
		verifier(contacts == 1 and pire < 36.0, "Collé au mur, ballon %s : pas d'à-coup (%.0f px, %d retours au contact)" % [suivi, pire, contacts])


func verifier(ok: bool, nom: String) -> void:
	if not ok:
		erreurs += 1
		push_error(nom + " : " + str([sim.position,sim.vitesse,sim.axes,sim.ballon,sim.tir]))
	else:
		print("OK ", nom)


func _endurance() -> void:
	sim.replacer()
	var rng := RandomNumberGenerator.new()
	rng.seed = 871
	for serie in 600:
		var virage := rng.randf_range(-1,1)
		var tangage := rng.randf_range(-1,1)
		var saut := rng.randf() < 0.24
		var turbo := rng.randf() < 0.61
		for i in 36:
			sim.avancer(1,virage,tangage,0,saut and i == 0,saut,turbo,serie%5 == 0)
			for p in [sim.position, sim.ballon]:
				if not p.is_finite() or absf(p.x) > Sim.LARGEUR or (absf(p.z) > Sim.LONGUEUR and not Sim.Terrain.dans_cage(p)) or p.y < 0 or p.y > Sim.HAUTEUR:
					verifier(false, "Sortie de piste à la série %d" % serie)
					return
	verifier(true, "Trois minutes de conduite simulée")
