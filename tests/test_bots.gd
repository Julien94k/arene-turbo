extends SceneTree
## Bots de l'arène et règles du match.
## godot --headless --path . --script res://tests/test_bots.gd              # ~20 s
## godot --headless --path . --script res://tests/test_bots.gd -- tournoi 60 # minutes simulées par affiche
const Sim := preload("res://arene/simulation.gd")
const Partie := preload("res://arene/partie.gd")
var erreurs := 0


func _initialize() -> void:
	seed(12)
	var args := OS.get_cmdline_user_args()
	if "tournoi" in args:
		_tournoi(float(args[-1]) if args[-1].is_valid_float() else 60.0)
		quit()
		return
	_reseaux()
	_formats()
	_regles()
	_points()
	_adaptatif()
	_scene.call_deferred()


func verifier(ok: bool, nom: String) -> void:
	if ok:
		print("OK ", nom)
	else:
		erreurs += 1
		push_error(nom)


## Joue un match sans affichage, un bot au volant de la place 0.
func _duel(a: float, b: float, minutes: float, format := 1) -> Dictionary:
	var sim := Sim.new()
	var p := Partie.new(sim, format, b, 0.0)
	var bilan := {"buts": [0, 0], "touches": [0, 0], "demolitions": 0, "premiere": -1.0, "pas": 0}
	var compter := func(place: int):
		bilan.touches[p.camp_de(place)] += 1
		if bilan.premiere < 0.0:
			bilan.premiere = bilan.pas * Sim.PAS
	sim.touche.connect(compter)
	p.engager()
	var prec := {}
	for i in roundi(minutes * 7200):
		# Les réglages suivent l'engagement : former_equipes() les remet à zéro.
		if i == 0:
			for place in sim.autres.size() + 1:
				sim.regler_bot(place, a if p.camp_de(place) == 0 else b)
		while not p.joue():
			p.patienter(Sim.PAS)
		bilan.pas = i
		sim.avancer(0, 0, 0, 0, false, false, false, false)
		p.avancer()
		for v in sim.autres:
			if v.demolie and not prec.get(v, false):
				bilan.demolitions += 1
			prec[v] = v.demolie
	bilan.buts = p.score
	sim.touche.disconnect(compter)
	p.quitter()
	return bilan


func _reseaux() -> void:
	var t := Time.get_ticks_usec()
	var d := _duel(23.0, 23.0, 2.0)
	var cout := (Time.get_ticks_usec() - t) / 14400.0
	verifier(d.premiere > 0.5 and d.premiere < 4.0, "Megabyte touche le ballon à l'engagement (%.2f s)" % d.premiere)
	verifier(d.touches[0] > 15 and d.touches[1] > 15, "Les deux Megabyte jouent le ballon %s" % [d.touches])
	print("   ", "%.0f µs par pas de 8333 µs en 1 contre 1" % cout)
	var fort := _duel(2.0, 23.0, 6.0)
	verifier(fort.buts[1] > fort.buts[0] + 5, "Légende + domine Bronze %s" % [fort.buts])
	var inverse := _duel(23.0, 2.0, 6.0)
	verifier(inverse.buts[0] > inverse.buts[1] + 5, "Même chose côté bleu %s" % [inverse.buts])


func _formats() -> void:
	for format in [2, 3]:
		var t := Time.get_ticks_usec()
		var d := _duel(23.0, 23.0, 2.0, format)
		verifier(d.touches[0] > 10 and d.touches[1] > 10, "%d contre %d : touches %s, buts %s, %d démolitions, %.0f µs par pas" %
			[format, format, d.touches, d.buts, d.demolitions, (Time.get_ticks_usec() - t) / 14400.0])


func _regles() -> void:
	var sim := Sim.new()
	var p := Partie.new(sim, 2, 23.0, 3.0, ["Ami", "Rival A", "Rival B"])
	var recu := []
	p.but.connect(func(camp, place): recu.append([camp, place]))
	p.fin.connect(func(g): recu.append(["fin", g]))
	p.engager()
	verifier(p.phase == &"decompte" and sim.autres.size() == 3 and sim.autres[0].equipe == 0 and sim.autres[1].equipe == 1,
		"Deux équipes de deux")
	verifier(sim.position.z > 20 and sim.autres[0].position.z > 20 and sim.autres[1].position.z < -20
		and sim.autres[1].position.distance_to(Vector3(-sim.position.x, sim.position.y, -sim.position.z)) < 0.05
		and sim.position.distance_to(sim.autres[0].position) > 2.0, "Engagement en miroir, sans chevauchement")
	for i in 361:
		p.patienter(Sim.PAS)
	verifier(p.phase == &"jeu" and p.horloge() == "3:00", "Décompte de trois secondes")
	_tirer(sim, p, -1)
	verifier(p.score == [1, 0] and recu[0][0] == 0 and p.phase == &"but", "But des bleus dans la cage du fond")
	_jouer(sim, p, 3.1)
	verifier(p.phase == &"decompte" and sim.ballon.distance_to(Sim.CENTRE) < 0.01 and absf(sim.reserve - 33.3) < 0.1,
		"Nouvel engagement après la célébration")
	_passer(p)
	_tirer(sim, p, 1)
	verifier(p.score == [1, 1] and recu[1][0] == 1, "But des oranges")
	_jouer(sim, p, 3.1)
	_passer(p)
	p.temps = 0.0
	p._lance = true
	sim.ballon.y = 5.0
	p.avancer()
	verifier(not p.prolongation and p.phase == &"jeu", "L'action continue tant que le ballon est en l'air")
	sim.ballon.y = Sim.RAYON
	p.avancer()
	verifier(p.prolongation and p.phase == &"decompte", "Égalité au coup de sifflet : prolongation")
	_passer(p)
	_tirer(sim, p, 1)
	_jouer(sim, p, 3.1)
	verifier(p.phase == &"fin" and recu[-1] == ["fin", 1], "But en or")
	p.quitter()


## Barème et attribution, avec des touches posées à la main.
func _points() -> void:
	var Stats := Partie.Statistiques
	var sim := Sim.new()
	var p := Partie.new(sim, 2, 23.0, 5.0, ["Ami", "Rival A", "Rival B"])
	var s := p.stats
	p.engager()
	_passer(p)
	# L'ami passe, le joueur cadre, le ballon entre : passe, tir et but.
	_toucher(p, 1, Vector3(20, 1, -20), Vector3(-12, 2, -4))
	_toucher(p, 0, Vector3(4, 1, -35), Vector3(-2, 1, -28))
	verifier(s.lignes[0].tirs == 1 and s._menace.camp == 0 and s._menace.place == 0, "Un ballon qui file dans la cage est un tir")
	_tirer(sim, p, -1)
	verifier(s.lignes[0].buts == 1 and s.lignes[1].passes == 1 and s.passeur == 1 and p.but_marque.place == 0 and p.but_marque.passeur == 1, "But et passe décisive")
	verifier(s.lignes[0].score == 100 + 10 + 2 and s.lignes[1].score >= 52, "Points : 100 le but, 50 la passe, 10 le tir, 2 la touche")
	verifier(s.classement(0) == [0, 1] and s.meilleur(0) == 0, "Le meilleur score en tête")
	p.engager()
	_passer(p)
	# Tir adverse détourné : arrêt. Au ras de la ligne : arrêt exceptionnel.
	_toucher(p, 2, Vector3(0, 1, 0), Vector3(0, 3, 25))
	verifier(s.lignes[2].tirs == 1 and s._menace.camp == 1, "Tir des oranges")
	_toucher(p, 0, Vector3(1, 1, 30), Vector3(20, 4, -15))
	verifier(s.lignes[0].arrets == 1 and s.lignes[0].score == 112 + 50, "Arrêt : 50 points")
	_toucher(p, 2, Vector3(0, 1.5, 38), Vector3(0, 1, 30))
	_attendre(p, 40)
	_toucher(p, 1, Vector3(0, 1.5, 49), Vector3(15, 6, -12))
	verifier(s.lignes[1].arrets == 1 and s.lignes[1].score >= 52 + 75, "Arrêt sur la ligne : 75 points")
	# Le dribble cadré d'un même joueur reste un seul tir.
	var tirs: int = s.lignes[0].tirs
	for k in 4:
		_toucher(p, 0, Vector3(0, 1.2, -20 - 5 * k), Vector3(0, 0, -20))
	verifier(s.lignes[0].tirs == tirs + 1, "Un dribble vers la cage ne compte qu'un tir")
	# But contre son camp : crédité au dernier du camp qui marque, sans tir de plus.
	_toucher(p, 3, Vector3(0, 1, -40), Vector3(0, 0, -20))
	_tirer(sim, p, -1)
	verifier(s.lignes[0].buts == 2 and s.lignes[0].tirs == tirs + 1, "But contre son camp crédité sans tir")
	p.engager()
	_passer(p)
	_tirer(sim, p, 1)
	verifier(p.but_marque.place == -1 and p.score == [2, 1], "But sans touche du camp : personne n'est crédité")
	verifier(Stats.prevoir(Vector3(0, 1, -30), Vector3(0, 0, -25)).camp == 0 and Stats.prevoir(Vector3(20, 1, -30), Vector3(0, 0, -25)).camp == -1
		and Stats.prevoir(Vector3(0, 9, -30), Vector3(0, 12, -25)).camp == -1, "Trajectoires : cadré, à côté, au-dessus")
	for cle in Stats.POINTS:
		if cle != &"touche":
			verifier(Stats.LIBELLES.has(cle), "Nom de l'action « %s »" % cle)
	p.quitter()


## Une voiture touche le ballon, qui repart avec la vitesse donnée.
func _toucher(p: Partie, place: int, ballon: Vector3, vitesse: Vector3) -> void:
	p.sim.ballon = ballon
	p.sim.tir = vitesse
	# La voiture est derrière le ballon et le regarde, roues au sol.
	var v: RefCounted = p.stats._voiture(place)
	v.position = Vector3(ballon.x, 0.17, ballon.z) - Vector3(vitesse.x, 0, vitesse.z).normalized() * 1.5
	v.axes = Basis.looking_at(Vector3(vitesse.x, 0, vitesse.z).normalized())
	v.au_sol = true
	p._sur_touche(place)
	_attendre(p, 6)


func _attendre(p: Partie, pas: int) -> void:
	for i in pas:
		p.stats.avancer()


func _passer(p: Partie) -> void:
	while p.phase == &"decompte":
		p.patienter(Sim.PAS)


func _jouer(sim: Sim, p: Partie, secondes: float) -> void:
	for i in roundi(secondes * 120):
		if p.joue():
			sim.avancer(0, 0, 0, 0, false, false, false, false)
			p.avancer()


## Pose le ballon dans une cage, comme s'il venait d'y entrer.
func _tirer(sim: Sim, p: Partie, sens: int) -> void:
	p._lance = true
	sim.ballon = Vector3(0, 1.5, sens * 52.5)
	p.avancer()


func _adaptatif() -> void:
	var sim := Sim.new()
	var p := Partie.new(sim, 1, 0.0, 5.0)
	var depart := p.force
	p.camp_but = 0
	p.score = [1, 0]
	p._adapter()
	var monte := p.force
	p.score = [2, 0]
	p._adapter()
	verifier(monte > depart and p.force - monte > monte - depart, "Le niveau grimpe de plus en plus vite quand le joueur mène")
	p.camp_but = 1
	for i in 20:
		p.score[1] += 1
		p._adapter()
	verifier(is_equal_approx(p.force, 1.0), "Il redescend jusqu'au plus facile")
	p.quitter()


func _scene() -> void:
	root.size = Vector2i(1152, 648)
	var scene: Node = load("res://arene/arene.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.set_process(false)
	var divers: Dictionary = scene.reglages.divers
	divers.merge({"format": 3.0, "niveau_bots": 23.0, "duree": 5.0, "vitesse": 50.0}, true)
	scene.lancer_match()
	verifier(scene.partie != null and scene.decor.bots.size() == 5 and not scene.pause, "Match à trois contre trois lancé dans la scène")
	var pire := 0.0
	var immobile: Vector3 = scene.sim.position
	for i in 170:
		scene._process(1.0 / 60.0)
	verifier(scene.sim.position == immobile, "Voitures tenues pendant le décompte")
	var bouge := 0.0
	for i in 1200:
		var avant: Array = scene.decor.bots.map(func(b): return b.position)
		var t := Time.get_ticks_usec()
		scene._process(1.0 / 60.0)
		pire = maxf(pire, Time.get_ticks_usec() - t)
		if scene.partie.phase == &"jeu":
			for k in 5:
				if scene.decor.bots[k].visible:
					bouge = maxf(bouge, scene.decor.bots[k].position.distance_to(avant[k])) if not scene.sim.autres[k].demolie else bouge
	verifier(scene.partie.score[0] + scene.partie.score[1] > 0 or bouge > 0.3, "Vingt secondes de jeu, score %s" % [scene.partie.score])
	print("   pire image : %.1f ms" % (pire / 1000.0))
	_replay(scene)
	verifier(scene.mode_souris(false, true) == Input.MOUSE_MODE_CONFINED_HIDDEN and scene.mode_souris(false, false) == Input.MOUSE_MODE_CONFINED_HIDDEN
		and scene.mode_souris(true, true) == Input.MOUSE_MODE_HIDDEN and scene.mode_souris(true, false) == Input.MOUSE_MODE_VISIBLE
		and scene.mode_souris(false, false, false) == Input.MOUSE_MODE_VISIBLE, "Souris cachée en jeu et à la manette, rendue dans les menus et hors de la fenêtre")
	scene.jeu_libre()
	verifier(scene.partie == null and scene.decor.bots.is_empty() and scene.sim.autres.is_empty(), "Retour au jeu libre")
	scene._process(1.0 / 60.0)
	scene.queue_free()
	await process_frame
	print("Fin des tests des bots, erreurs = %d" % erreurs)
	quit(1 if erreurs else 0)


## Déroule le match sans but : le ballon repart du centre dès qu'il approche d'une cage.
func _jouer_sans_but(scene: Node, images: int) -> void:
	for i in images:
		if absf(scene.sim.ballon.z) > 36.0:
			scene.sim._moteur.lancer(Vector3(0, 3, 0), Vector3.ZERO, Vector3.ZERO)
		scene._process(1.0 / 60.0)


## Le replay repasse exactement par les positions du match, puis rend la main.
func _replay(scene: Node) -> void:
	scene.jeu_libre() # ferme un replay encore ouvert
	var vraie: Sim = scene.sim
	scene.lancer_match()
	_jouer_sans_but(scene, 620)
	var gardes: int = scene.rejeu._pas.size()
	verifier(gardes > 700 and gardes <= 1681, "Les derniers pas sont gardés, pas tout le match (%d)" % gardes)
	var p: Partie = scene.partie
	p._sur_touche(4)
	vraie.ballon = Vector3(0, 1.5, 52.5)
	var temps := p.temps
	p.avancer()
	verifier(p.phase == &"but" and p.but_marque.place == 4 and scene.rejeu._but > 0, "But marqué, instant noté")
	var but: int = scene.rejeu._but
	var attendu := Partie.Sim._vecteur(scene.rejeu._pas[but - 60][0], 15)
	var bot := Partie.Sim._vecteur(scene.rejeu._pas[but - 60][1], 128)
	for i in 200:
		if scene.rejeu.actif:
			break
		scene._process(1.0 / 60.0)
	verifier(scene.rejeu.actif and p.phase == &"replay" and scene.sim != vraie and scene._place_vue == 4 and scene.suivi, "Replay depuis la voiture du buteur, en vue ballon")
	var debut: int = scene.rejeu._i
	verifier(but - debut <= 841 and but - debut > 700, "Sept secondes avant le but (%d pas)" % (but - debut))
	var juste := false
	for i in 1200:
		if not scene.rejeu.actif:
			break
		scene._process(1.0 / 120.0)
		if scene.rejeu.actif and scene.rejeu._i == but - 60:
			juste = scene.sim.ballon.distance_to(attendu) < 0.001 and scene.sim.autres[3].position.distance_to(bot) < 0.001
	verifier(juste, "Ballon et voitures repassent aux mêmes endroits")
	verifier(not scene.rejeu.actif and scene.sim == vraie and p.phase == &"decompte" and scene._place_vue == 0 and absf(p.temps - temps) < 0.02,
		"Fin du replay : nouvel engagement, chrono intact")
	# Passer, et quitter le match en plein replay.
	for tour in 2:
		_jouer_sans_but(scene, 400)
		p._sur_touche(0)
		vraie.ballon = Vector3(0, 1.5, -52.5)
		p.avancer()
		for i in 200:
			if scene.rejeu.actif:
				break
			scene._process(1.0 / 60.0)
		verifier(scene.rejeu.actif, "Replay lancé")
		if tour == 0:
			scene.passer_rejeu()
			verifier(not scene.rejeu.actif and p.phase == &"decompte" and scene.sim == vraie, "Replay passé d'un bouton")
	scene.ouvrir_accueil()
	verifier(not scene.rejeu.actif and scene.sim == vraie and scene.partie == null and scene.accueil.actif, "Retour au menu en plein replay")


func _tournoi(minutes: float) -> void:
	var niveaux := Partie.NIVEAUX.slice(1)
	for i in niveaux.size() - 1:
		var bas: Array = niveaux[i]
		var haut: Array = niveaux[i + 1]
		var a := _duel(bas[0], haut[0], minutes * 0.5)
		var b := _duel(haut[0], bas[0], minutes * 0.5)
		print("%s – %s : %d – %d en %d min" % [bas[1], haut[1], a.buts[0] + b.buts[1], a.buts[1] + b.buts[0], roundi(minutes)])
