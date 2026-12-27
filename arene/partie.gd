extends RefCounted
## Règles d'un match contre les bots : décompte, chrono, buts, prolongation et niveau adaptatif.
## La scène appelle avancer() après chaque pas de physique.
const Sim := preload("res://arene/simulation.gd")
const Statistiques := preload("res://arene/statistiques.gd")
const LIGNE := 52.154873 # centre du ballon à un rayon derrière la ligne de but
const DECOMPTE := 3.0
const CELEBRATION := 3.0
## Rangs proposés : le palier du milieu de chaque rang, puis les deux réseaux entiers.
const NIVEAUX := [[0.0, "Adaptatif"], [2.0, "Bronze"], [5.0, "Argent"], [8.0, "Or"], [11.0, "Platine"],
	[14.0, "Diamant"], [17.0, "Champion"], [20.0, "Grand champion"], [22.0, "Légende"], [23.0, "Légende +"]]
const DEPART_ADAPTATIF := 11.0
const NOMS := ["Boulon", "Piston", "Cambouis", "Turbine", "Bielle", "Pistache", "Clé de 12", "Rustine", "Carbu", "Joint-Spi", "Durite", "Culasse"]

signal but(camp: int, place: int)
signal engagement
signal ralenti ## la célébration est finie : la scène montre le but, puis appelle reprendre()
signal fin(gagnant: int)

var sim: Sim
var format := 1
var niveau := 0.0      # réglage choisi, 0 pour adaptatif
var force := 11.0      # niveau réellement joué par les adversaires
var score := [0, 0]
var temps := 300.0     # secondes restantes, ou écoulées en prolongation
var illimite := false
var prolongation := false
var phase := &"decompte"
var attente := 0.0     # secondes restantes dans la phase en cours
var dernier := [-1, -1] # dernière voiture de chaque camp à avoir touché le ballon
var buteur := -1
var camp_but := -1
var dernier_spot := -1
var stats: Statistiques
var noms_joueurs: Array[String] = ["Vous"] # par place, gardés après le match pour le tableau des scores
var montrer_buts := false # vrai quand une scène sait rejouer le but
var but_marque := {}    # du dernier but : camp, place, passeur, vitesse (m/s) et horloge
var _lance := false    # le chrono part quand le ballon bouge
var _sens := 0
var _cran := 1.0


func _init(simulation: Sim, par_equipe: int, niveau_bots: float, minutes: float, noms: Array = []) -> void:
	sim = simulation
	format = clampi(par_equipe, 1, 3)
	niveau = niveau_bots
	force = niveau if niveau > 0.0 else DEPART_ADAPTATIF
	illimite = minutes <= 0.0
	temps = minutes * 60.0
	sim.definir_boost_infini(false)
	var camps := PackedInt32Array()
	for i in format * 2:
		camps.append(0 if i < format else 1)
	if not sim.former_equipes(camps):
		phase = &"impossible"
		return
	for i in sim.autres.size():
		sim.autres[i].nom = str(noms[i]) if i < noms.size() else "Bot %d" % (i + 1)
		noms_joueurs.append(sim.autres[i].nom)
	stats = Statistiques.new(sim)
	sim.touche.connect(_sur_touche)
	_regler()


func quitter() -> void:
	if sim.touche.is_connected(_sur_touche):
		sim.touche.disconnect(_sur_touche)


func camp_de(place: int) -> int:
	return 0 if place == 0 else sim.autres[place - 1].equipe


func nom_de(place: int) -> String:
	return noms_joueurs[place]


func _regler() -> void:
	# Les coéquipiers gardent un niveau fixe pour que l'adaptation joue vraiment.
	for i in sim.autres.size():
		sim.regler_bot(i + 1, force if sim.autres[i].equipe == 1 else (niveau if niveau > 0.0 else DEPART_ADAPTATIF))


func engager() -> void:
	var spots := range(Sim.ENGAGEMENTS.size())
	spots.shuffle()
	dernier_spot = spots[0]
	dernier = [-1, -1]
	buteur = -1
	_lance = false
	sim.engager(spots)
	stats.engager()
	phase = &"decompte"
	attente = DECOMPTE
	engagement.emit()


func _sur_touche(place: int) -> void:
	dernier[camp_de(place)] = place
	if phase == &"jeu":
		stats.toucher(place)


## Vrai si la physique doit avancer pendant ce pas.
func joue() -> bool:
	return phase == &"jeu" or phase == &"but"


## Décompte d'engagement, physique arrêtée.
func patienter(pas: float) -> void:
	if phase != &"decompte":
		return
	attente -= pas
	if attente <= 0.0:
		attente = 0.0
		phase = &"jeu"


## Après un pas de physique.
func avancer() -> void:
	if phase == &"but":
		attente -= Sim.PAS
		stats.celebrer(camp_but)
		if attente <= 0.0:
			if montrer_buts:
				phase = &"replay"
				ralenti.emit()
			else:
				reprendre()
		return
	if phase != &"jeu":
		return
	if not _lance:
		_lance = sim.ballon.distance_to(Sim.CENTRE) > 0.15
	elif prolongation or illimite:
		temps += Sim.PAS
	else:
		temps = maxf(0.0, temps - Sim.PAS)
	stats.avancer()
	if absf(sim.ballon.z) > LIGNE:
		# Les bleus attaquent vers -Z.
		camp_but = 0 if sim.ballon.z < 0.0 else 1
		score[camp_but] += 1
		stats.marquer(camp_but, prolongation)
		buteur = dernier[camp_but]
		but_marque = {"camp": camp_but, "place": buteur, "passeur": stats.passeur, "vitesse": sim.tir.length(), "horloge": horloge()}
		_adapter()
		phase = &"but"
		attente = CELEBRATION
		but.emit(camp_but, buteur)
	elif not prolongation and not illimite and temps <= 0.0 and sim.ballon.y < Sim.RAYON + 0.12:
		# Comme dans le jeu d'origine, l'action continue tant que le ballon n'est pas retombé.
		if score[0] == score[1]:
			prolongation = true
			engager()
		else:
			_finir()


## Le but est fêté et revu : nouvel engagement, prolongation ou fin du match.
func reprendre() -> void:
	if prolongation or (not illimite and temps <= 0.0 and score[0] != score[1]):
		_finir()
	else:
		if not illimite and temps <= 0.0 and not prolongation:
			prolongation = true
		engager()


func _finir() -> void:
	phase = &"fin"
	fin.emit(0 if score[0] > score[1] else 1)


## Le niveau monte quand les bots sont menés, descend quand ils mènent (contrôleur de ByteBotpack).
func _adapter() -> void:
	if niveau > 0.0:
		return
	var ecart: int = score[1] - score[0]
	var sens := signi(-ecart) if ecart != 0 else (-1 if camp_but == 1 else 1)
	_cran = minf(3.0, _cran * 1.25) if sens == _sens else maxf(0.5, _cran * 0.6)
	force = clampf(force + sens * _cran * (1.0 + 0.15 * mini(absi(ecart), 4)), 1.0, 22.0)
	_sens = sens
	_regler()


static func nom_niveau(valeur: float) -> String:
	var nom := "Adaptatif"
	for n in NIVEAUX:
		if n[0] <= valeur and (valeur > 0.0 or n[0] == 0.0):
			nom = n[1]
	return nom


func horloge() -> String:
	var s := ceili(temps) if not (prolongation or illimite) else floori(temps)
	return ("+" if prolongation else "") + "%d:%02d" % [s / 60, s % 60]
