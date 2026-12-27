extends RefCounted
## Replay de but : les derniers pas du moteur, déroulés dans une copie de la simulation. Voitures, ballon, effets et sons
## repassent donc par le même code qu'en jeu. Durées relevées sur les vidéos de Rocket League (docs/technique.md, « Replay de but »).
const Sim := preload("res://arene/simulation.gd")
const AVANT := 7.0 # secondes montrées avant le but
const APRES := 1.2
const MINIMUM := 1.0 # en dessous, il n'y a rien à revoir

var actif := false
var temps := 0.0 # secondes depuis le début du replay
var marque := false # le ballon est entré
var _pas: Array[Array] = []
var _but := -1 # nombre de pas gardés quand le ballon est entré
var _i := 0
var _sim: Sim


func vider() -> void:
	_pas.clear()
	_but = -1


func garder(brut: Array) -> void:
	if _but < 0:
		if _pas.size() > roundi(2.0 * AVANT / Sim.PAS):
			_pas = _pas.slice(-roundi(AVANT / Sim.PAS))
	elif _pas.size() - _but >= roundi(APRES / Sim.PAS):
		return
	_pas.append(brut)


func noter_but() -> void:
	_but = _pas.size()


func pret() -> bool:
	return _but * Sim.PAS >= MINIMUM


## Rend la simulation à afficher, posée au premier pas du replay.
func ouvrir(match_joue: Sim) -> Sim:
	_sim = Sim.new(true)
	_sim.dalles = match_joue.dalles
	for v in match_joue.autres:
		var copie := Sim.Voiture.new()
		copie.equipe = v.equipe
		copie.nom = v.nom
		_sim.autres.append(copie)
	_i = maxi(0, _but - roundi(AVANT / Sim.PAS))
	_sim.reprendre(_pas[_i])
	actif = true
	marque = false
	temps = 0.0
	return _sim


## Déroule un pas. Vrai quand le ballon vient d'entrer.
func avancer() -> bool:
	_i += 1
	temps += Sim.PAS
	_sim.rejouer(_pas[_i])
	if not marque and _i >= _but - 1:
		marque = true
		return true
	return false


func fini() -> bool:
	return _i >= _pas.size() - 1


func volant() -> float:
	return _pas[_i][3]


func fermer() -> void:
	actif = false
	marque = false
	_sim = null
	vider()
