extends RefCounted
## Feuille de match : buts, passes décisives, arrêts, tirs et points de chaque voiture, comme dans Rocket League.
## Le barème et sa vérification sur 811 lignes de vrais matchs sont dans docs/technique.md, « Points et tableau des scores ».
## Rocket League ne publie pas ses seuils (à partir d'où un ballon est « cadré ») : ceux d'ici sont réglés sur les mêmes matchs.
const Terrain := preload("res://arene/terrain.gd")
const PAS := 1.0 / 120.0
const RAYON := 0.9125
const POINTS := {
	&"but": 100, &"passe": 50, &"arret": 50, &"arret_exceptionnel": 75, &"tir": 10, &"centre": 10, &"degagement": 20, &"touche": 2,
	&"prolongation": 25, &"triple": 25, &"meneur": 25, &"sauveur": 25,
	&"aerien": 20, &"lointain": 20, &"arriere": 20, &"bicyclette": 20, &"tortue": 20,
	&"demolition": 0, &"extermination": 20, &"tape_basse": 5, &"tape_haute": 20,
}
const LIBELLES := {
	&"but": "BUT", &"passe": "PASSE DÉCISIVE", &"arret": "ARRÊT", &"arret_exceptionnel": "ARRÊT EXCEPTIONNEL", &"tir": "TIR CADRÉ",
	&"centre": "CENTRE", &"degagement": "DÉGAGEMENT", &"prolongation": "BUT EN PROLONGATION", &"triple": "COUP DU CHAPEAU",
	&"meneur": "MENEUR DE JEU", &"sauveur": "SAUVEUR", &"aerien": "BUT AÉRIEN", &"lointain": "BUT DE LOIN", &"arriere": "BUT EN MARCHE ARRIÈRE",
	&"bicyclette": "BICYCLETTE", &"tortue": "BUT DE LA TORTUE", &"demolition": "DÉMOLITION", &"extermination": "EXTERMINATION",
	&"tape_basse": "TAPE M'EN CINQ", &"tape_haute": "TAPE EN VOL",
}
## Trajectoire du ballon sans personne pour y toucher.
const GRAVITE := 6.5
const FREIN := 0.0305 # par seconde
const REBOND := 0.6
const PAS_PREVU := 1.0 / 30.0
const HORIZON := 3.0 # secondes : au-delà, un ballon qui finirait au but n'est pas un tir
const IMMINENT := 0.35 # secondes avant la ligne : l'arrêt devient exceptionnel
const FENETRE_PASSE := 3.0
const REPOS_TOUCHE := 1.0
const REPOS_JEU := 3.0 # entre deux centres ou deux dégagements d'une même voiture
const FIN_CONTACT := 4 # pas sans contact avant de juger une touche
const CONTACT_LONG := 30

signal evenement(place: int, cle: StringName, points: int)

var lignes: Array[Dictionary] = [] # une par place : score, buts, passes, arrets, tirs, demolitions
var passeur := -1 # du dernier but
var _sim: RefCounted
var _camps: Array[int] = []
var _pas := 0
var _contact := {} # place, debut, fin, menace, tir
var _menace := {} # ballon qui va entrer si personne n'y touche : camp qui marque, place, arrivee (en pas)
var _touches: Array[Dictionary] = [] # place, pas : les dix dernières séries
var _repos := {} # [place, clé] → pas de la dernière fois
var _demolies: Array[bool] = []
var _dernier_tir := {} # place → tir ou non à la dernière touche
var _geste := {} # état de la voiture à sa dernière touche, pour les buts spéciaux
var _tape := false


func _init(sim: RefCounted) -> void:
	_sim = sim
	for i in sim.autres.size() + 1:
		_camps.append(0 if i == 0 else sim.autres[i - 1].equipe)
		lignes.append({"score": 0, "buts": 0, "passes": 0, "arrets": 0, "tirs": 0, "demolitions": 0})
		_demolies.append(false)


func camp_de(place: int) -> int:
	return _camps[place]


## Nouvel engagement : plus aucune action en cours, les totaux restent.
func engager() -> void:
	_contact = {}
	_menace = {}
	_touches.clear()
	_dernier_tir.clear()
	_geste.clear()
	_demolies.fill(false)
	_tape = false


func _voiture(place: int) -> RefCounted:
	return _sim if place == 0 else _sim.autres[place - 1]


func _donner(place: int, cle: StringName) -> void:
	var valeur: int = POINTS[cle]
	lignes[place].score += valeur
	evenement.emit(place, cle, valeur)


func _repose(place: int, cle: StringName, secondes: float) -> bool:
	var id := [place, cle]
	if _pas - int(_repos.get(id, -100000)) < roundi(secondes / PAS):
		return false
	_repos[id] = _pas
	return true


## Une voiture touche le ballon pendant ce pas.
func toucher(place: int) -> void:
	if not _contact.is_empty() and _contact.place != place:
		_juger()
	if _contact.is_empty():
		_contact = {"place": place, "debut": _pas, "fin": _pas, "depart": _sim.ballon}
	_contact.fin = _pas


## Après chaque pas de jeu.
func avancer() -> void:
	_pas += 1
	if not _contact.is_empty() and (_pas - _contact.fin >= FIN_CONTACT or _pas - _contact.debut >= CONTACT_LONG):
		_juger()
	_surveiller_demolitions()


## Le contact est fini : ce que le ballon va devenir dit ce que valait la touche.
func _juger() -> void:
	var c := _contact
	_contact = {}
	var place: int = c.place
	var camp := _camps[place]
	var v := _voiture(place)
	_touches.append({"place": place, "pas": c.debut})
	if _touches.size() > 10:
		_touches.pop_front()
	_geste[place] = {"p": v.position, "haut": v.axes.y, "avant": -v.axes.z, "vers": _sim.ballon - v.position, "sol": v.au_sol, "ballon": _sim.ballon}
	if _repose(place, &"touche", REPOS_TOUCHE):
		_donner(place, &"touche")
	var suite := prevoir(_sim.ballon, _sim.tir)
	var menace := _menace if not _menace.is_empty() and c.debut <= int(_menace.arrivee) + 6 else {}
	var arret: bool = not menace.is_empty() and menace.camp != camp and suite.camp != menace.camp
	if arret:
		lignes[place].arrets += 1
		_donner(place, &"arret_exceptionnel" if (int(menace.arrivee) - c.debut) * PAS <= IMMINENT else &"arret")
		if lignes[place].arrets == 3:
			_donner(place, &"sauveur")
	var tir: bool = suite.camp == camp
	if tir:
		# Un dribble qui file déjà au but reste le même tir.
		if menace.is_empty() or menace.camp != camp or menace.place != place:
			lignes[place].tirs += 1
			_donner(place, &"tir")
	elif not arret:
		_placer(place, camp, c.depart, suite.chemin)
	_dernier_tir[place] = tir
	if suite.camp < 0:
		_menace = {}
	else:
		_menace = {"camp": suite.camp, "place": place if tir else int(menace.get("place", -1)), "arrivee": _pas + roundi(suite.delai / PAS)}


## Centre : du bord vers le devant du but adverse. Dégagement : de devant son but vers l'autre moitié.
func _placer(place: int, camp: int, depart: Vector3, chemin: PackedVector3Array) -> void:
	var sens := -1.0 if camp == 0 else 1.0 # les bleus attaquent vers -Z
	var avance := depart.z * sens # de -51 (son but) à +51 (le but adverse)
	if avance > 15.0 and absf(depart.x) > 14.0:
		for i in mini(chemin.size(), roundi(2.0 / PAS_PREVU)):
			if absf(chemin[i].x) < 8.0 and chemin[i].z * sens > 28.0 and chemin[i].y < 9.0:
				if _repose(place, &"centre", REPOS_JEU):
					_donner(place, &"centre")
				return
	elif avance < -26.0 and absf(depart.x) < 24.0 and not chemin.is_empty():
		var i := mini(chemin.size(), roundi(1.6 / PAS_PREVU)) - 1
		if chemin[i].z * sens > -14.0 and _repose(place, &"degagement", REPOS_JEU):
			_donner(place, &"degagement")


## Le ballon est entré. Rend la voiture créditée du but, -1 si le camp n'avait pas touché le ballon.
func marquer(camp: int, prolongation: bool) -> int:
	if not _contact.is_empty():
		_juger()
	_menace = {}
	passeur = -1
	var i := _touches.size() - 1
	while i >= 0 and _camps[_touches[i].place] != camp:
		i -= 1
	if i < 0:
		return -1
	var buteur: int = _touches[i].place
	var contre := i < _touches.size() - 1 # dernière touche adverse : but contre son camp, sans tir
	if not contre and not _dernier_tir.get(buteur, false):
		lignes[buteur].tirs += 1
		_donner(buteur, &"tir")
	# Le coéquipier qui a touché le ballon moins de trois secondes avant l'action du buteur.
	var suivante := i
	while i >= 0:
		var t := _touches[i]
		if t.place == buteur:
			suivante = i
		elif _camps[t.place] == camp:
			if (_touches[suivante].pas - t.pas) * PAS <= FENETRE_PASSE:
				passeur = t.place
			break
		i -= 1
	lignes[buteur].buts += 1
	_donner(buteur, &"but")
	if passeur >= 0:
		lignes[passeur].passes += 1
		_donner(passeur, &"passe")
		if lignes[passeur].passes == 3:
			_donner(passeur, &"meneur")
	if lignes[buteur].buts == 3:
		_donner(buteur, &"triple")
	if prolongation:
		_donner(buteur, &"prolongation")
	if not contre:
		_gestes(buteur, camp)
	return buteur


func _gestes(buteur: int, camp: int) -> void:
	var g: Dictionary = _geste.get(buteur, {})
	if g.is_empty():
		return
	var sens := -1.0 if camp == 0 else 1.0
	var renverse: bool = g.haut.y < -0.5
	if renverse:
		_donner(buteur, &"tortue" if g.sol or g.p.y < 0.9 else &"bicyclette")
	elif not g.sol and g.ballon.y > 5.0:
		_donner(buteur, &"aerien")
	if g.vers.normalized().dot(g.avant) < -0.6 and not renverse:
		_donner(buteur, &"arriere")
	if g.p.z * sens < 0.0:
		_donner(buteur, &"lointain")


## Le moteur dit qui est démoli, pas par qui : c'est l'adversaire lancé qui se trouve au contact.
func _surveiller_demolitions() -> void:
	for i in lignes.size():
		var v := _voiture(i)
		if v.demolie and not _demolies[i]:
			var auteur := -1
			var proche := 4.0
			for k in lignes.size():
				var a := _voiture(k)
				var d: float = a.position.distance_to(v.position)
				if _camps[k] != _camps[i] and not a.demolie and d < proche:
					proche = d
					auteur = k
			if auteur >= 0:
				lignes[auteur].demolitions += 1
				_donner(auteur, &"demolition")
				if lignes[auteur].demolitions == 7:
					_donner(auteur, &"extermination")
		_demolies[i] = v.demolie


## Pendant la célébration, deux coéquipiers qui se cognent se tapent dans la main.
func celebrer(camp: int) -> void:
	if _tape:
		return
	for i in lignes.size():
		for k in i:
			if _camps[i] != camp or _camps[k] != camp:
				continue
			var a := _voiture(i)
			var b := _voiture(k)
			if a.demolie or b.demolie or a.position.distance_to(b.position) > 1.45:
				continue
			_tape = true
			var cle := &"tape_haute" if not a.au_sol and not b.au_sol else &"tape_basse"
			_donner(i, cle)
			_donner(k, cle)
			return


## Meilleur score du camp gagnant.
func meilleur(camp: int) -> int:
	var place := -1
	for i in lignes.size():
		if _camps[i] == camp and (place < 0 or lignes[i].score > lignes[place].score):
			place = i
	return place


## Places d'un camp, du meilleur score au plus bas.
func classement(camp: int) -> Array[int]:
	var places: Array[int] = []
	for i in lignes.size():
		if _camps[i] == camp:
			places.append(i)
	places.sort_custom(func(a, b): return lignes[a].score > lignes[b].score if lignes[a].score != lignes[b].score else a < b)
	return places


## Suit le ballon jusqu'à ce qu'il entre dans une cage. camp : celui qui marque, -1 si personne.
static func prevoir(p: Vector3, v: Vector3, horizon := HORIZON) -> Dictionary:
	var chemin := PackedVector3Array()
	var frein := 1.0 - FREIN * PAS_PREVU
	for i in roundi(horizon / PAS_PREVU):
		v.y -= GRAVITE * PAS_PREVU
		v *= frein
		p += v * PAS_PREVU
		if p.y < RAYON:
			p.y = RAYON
			if v.y < 0.0:
				v.y = -v.y * REBOND if v.y < -0.8 else 0.0
				v.x *= 0.985
				v.z *= 0.985
		elif p.y > Terrain.HAUTEUR - RAYON:
			p.y = Terrain.HAUTEUR - RAYON
			v.y = minf(v.y, -v.y * REBOND)
		if absf(p.x) > Terrain.LARGEUR - RAYON:
			p.x = signf(p.x) * (Terrain.LARGEUR - RAYON)
			v.x = -v.x * REBOND
		var coin := absf(p.x) + absf(p.z) - (Terrain.DIAGONALE - RAYON * sqrt(2.0))
		if coin > 0.0 and absf(p.z) < Terrain.LONGUEUR:
			var n := Vector3(-signf(p.x), 0.0, -signf(p.z)) / sqrt(2.0)
			p += n * coin / sqrt(2.0)
			if v.dot(n) < 0.0:
				v -= n * v.dot(n) * (1.0 + REBOND)
		if absf(p.z) > Terrain.LONGUEUR - RAYON:
			if Terrain.dans_ouverture(p, RAYON * 0.55):
				if absf(p.z) > Terrain.LONGUEUR + RAYON:
					return {"camp": 0 if p.z < 0.0 else 1, "delai": (i + 1) * PAS_PREVU, "chemin": chemin}
			elif absf(p.z) < Terrain.LONGUEUR + 0.3:
				p.z = signf(p.z) * (Terrain.LONGUEUR - RAYON)
				v.z = -v.z * REBOND
		chemin.append(p)
	return {"camp": -1, "delai": INF, "chemin": chemin}
