extends Node
## Sons de l'arène, fabriqués par outils/construire_sons_arene.py. Chaque fichier garde le niveau relevé sur
## un entraînement libre filmé : à NIVEAU, tous ont donc le même équilibre que dans Rocket League
## (docs/technique.md, « Sons »).
const DOSSIER := "res://arene/sons/"
const BUS := &"Arene"
const NIVEAU := -5.0
const MUET := -80.0
const COUPS: Array[String] = ["turbo_depart", "frappe_douce_1", "frappe_douce_2", "frappe_douce_3",
	"frappe_moyenne_1", "frappe_moyenne_2", "frappe_moyenne_3", "frappe_forte_1", "frappe_forte_2", "frappe_forte_3", "rebond", "reception", "saut", "double_saut", "flip", "reset", "passage", "dalle", "sphere", "decompte", "engagement"]
## Régime au ralenti et régime de chacune des trois boucles, en Hz.
const RALENTI := 17.0
const CHARGE := 45.0
const LACHE := 32.0
## Les vitesses s'enchaînent comme sur la vidéo. x : régime d'entrée, y : régime maximal, z : montée en Hz par seconde.
const RAPPORTS: Array[Vector3] = [Vector3(17, 48, 10), Vector3(40, 49, 4.3), Vector3(42, 50, 2.4), Vector3(42, 47, 1.2)]
const PASSAGE := 0.18

var moteur: AudioStreamPlayer
var souffle: AudioStreamPlayer
var _ralenti: AudioStreamPlayer
var _lache: AudioStreamPlayer
var _derapage: AudioStreamPlayer
var _vent: AudioStreamPlayer
var _boucles: Array[AudioStreamPlayer] = []
var _en_pause := true
var _coups: Array[AudioStreamPlayer] = []
var _sons := {}
var _tour := 0
var _variante := 0
var _pousse := false
var _charge := 0.0
var _creux := 0.0 # les boucles s'effacent un instant derrière une frappe
var _regime := RALENTI
var _rapport := 0
var _embrayage := 0.0
var _rafale := 0.0 # bouffée au passage supersonique


func _ready() -> void:
	# Bus propre à la scène, indépendant des sons des menus.
	if AudioServer.get_bus_index(BUS) < 0:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, BUS)
		AudioServer.set_bus_send(i, &"SFX")
		var limite := AudioEffectHardLimiter.new()
		limite.ceiling_db = -0.5
		AudioServer.add_bus_effect(i, limite)
	moteur = _boucle("moteur_charge")
	_lache = _boucle("moteur_lache")
	_ralenti = _boucle("moteur_ralenti")
	souffle = _boucle("turbo")
	_derapage = _boucle("derapage")
	_vent = _boucle("vent")
	for i in 12:
		_coups.append(_piste(null, 0.0))
	for nom in COUPS:
		_sons[nom] = load(DOSSIER + nom + ".wav")


func regler_volume(ratio: float) -> void:
	var i := AudioServer.get_bus_index(BUS)
	AudioServer.set_bus_mute(i, ratio <= 0.0)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(ratio, 0.001)))


func pauser(actif: bool) -> void:
	if actif == _en_pause:
		return
	_en_pause = actif
	for piste in _boucles:
		if not actif and not piste.playing:
			piste.play()
		piste.stream_paused = actif
	for piste in _coups:
		piste.stream_paused = actif


## Le garage peut rester ouvert longtemps. Libérer les lectures en pause.
func arreter() -> void:
	_en_pause = true
	for piste in _boucles + _coups:
		piste.stream_paused = false
		piste.stop()


## Remise en place : le moteur repart du ralenti et les bruits en cours s'arrêtent.
func taire() -> void:
	for piste in _coups:
		piste.stop()
	_regime = RALENTI
	_rapport = 0
	_embrayage = 0.0
	_creux = 0.0


func _piste(onde: AudioStream, db: float) -> AudioStreamPlayer:
	var piste := AudioStreamPlayer.new()
	piste.bus = BUS
	piste.stream = onde
	piste.volume_db = db
	add_child(piste)
	return piste


func _boucle(nom: String) -> AudioStreamPlayer:
	var onde: AudioStreamWAV = load(DOSSIER + nom + ".wav").duplicate()
	onde.loop_mode = AudioStreamWAV.LOOP_FORWARD
	onde.loop_end = roundi(onde.get_length() * onde.mix_rate)
	var piste := _piste(onde, MUET)
	_boucles.append(piste)
	return piste


## db : écart avec le niveau relevé sur la vidéo.
func jouer(nom: String, db := 0.0, hauteur := 1.0) -> void:
	var piste := _coups[_tour]
	_tour = (_tour + 1) % _coups.size()
	piste.stream = _sons[nom]
	piste.volume_db = NIVEAU + db
	piste.pitch_scale = hauteur
	piste.play()


func passer() -> void:
	jouer("passage")
	_rafale = 1.0


func propulser(genre: StringName) -> void:
	if genre == &"reset":
		jouer("reset", 1.5)
		_creux = maxf(_creux, 0.7)
	else:
		jouer("double_saut" if genre == &"double" else String(genre), 0.0, randf_range(0.97, 1.03))


## force : saut de vitesse du ballon en m/s. eloignement : mètres entre la voiture du joueur et le ballon.
## Loi mesurée sur la vidéo : 0,13 dB de plus par m/s, avec 2 dB d'écart d'une frappe à l'autre. Une touche de dribble
## s'entend donc presque autant qu'un tir (docs/technique.md, « Impacts »).
func frapper(force: float, eloignement := 0.0) -> void:
	_variante = (_variante + randi_range(1, 2)) % 3
	var genre := "douce" if force < 5.0 else ("moyenne" if force < 18.0 else "forte")
	var repere := 1.5 if force < 5.0 else (8.5 if force < 18.0 else 27.5) # force moyenne des contacts mesurés
	var db := 0.13 * (force - repere) + randf_range(-1.5, 1.5) - 20.0 * log(1.0 + eloignement / 12.0) / log(10.0)
	jouer("frappe_%s_%d" % [genre, _variante + 1], db, randf_range(0.97, 1.03))
	# Le moteur baisse de 5 dB derrière une vraie frappe, pas derrière une touche.
	_creux = maxf(_creux, 1.1 * smoothstep(3.5, 6.5, force) / (1.0 + eloignement / 8.0))


func rebondir(force: float, eloignement: float) -> void:
	if force > 2.5:
		jouer("rebond", -8.0 + minf(8.0, force * 0.4) - 20.0 * log(1.0 + eloignement / 12.0) / log(10.0), randf_range(0.94, 1.06))


## chute : vitesse d'arrivée des roues, en m/s. Celle d'un simple saut, 3 à 4 m/s, donne le niveau de la vidéo.
func receptionner(chute: float) -> void:
	if chute > 1.0:
		jouer("reception", clampf(-6.0 + chute * 1.6, -5.0, 4.0), randf_range(0.96, 1.04))


func _monter(sim: RefCounted, vitesse: float, delta: float) -> void:
	if vitesse < 5.0:
		_rapport = 0
	var r := RAPPORTS[_rapport]
	if _embrayage > 0.0:
		_embrayage -= delta
		_regime = move_toward(_regime, r.x, delta * 9.0 / PASSAGE)
	elif _charge > 0.15:
		# Les premiers tours montent vite, puis le régime suit la vitesse.
		var haut := r.y + (4.0 if sim.turbo else 0.0)
		if _rapport == 0:
			haut = minf(haut, 30.0 + 2.6 * vitesse + (0.0 if sim.au_sol else 12.0))
		var montee := (36.0 if _regime < 37.0 else r.z) * (1.8 if sim.turbo else 1.0) * _charge
		_regime = move_toward(_regime, haut, delta * (montee if _regime < haut else 30.0))
		if _regime >= r.y - 0.05 and _rapport < RAPPORTS.size() - 1 and vitesse > 8.0:
			_rapport += 1
			_embrayage = PASSAGE
	else:
		_regime = move_toward(_regime, minf(_regime, RALENTI + vitesse), delta * 45.0)


func actualiser(sim: RefCounted, delta: float) -> void:
	if delta <= 0.0:
		return
	var vitesse: float = sim.vitesse.length()
	var cible: float = 0.0 if sim.demolie else (1.0 if sim.turbo else absf(sim.accelerateur))
	_charge = move_toward(_charge, cible, delta * (18.0 if cible > _charge else 8.0))
	_monter(sim, vitesse, delta)
	_creux = move_toward(_creux, 0.0, delta * 2.5)
	var fond := MUET if sim.demolie else NIVEAU - 5.0 * _creux
	var plein := sin(_charge * PI * 0.5)
	var repos := cos(_charge * PI * 0.5)
	var lent := 1.0 - smoothstep(20.0, 28.0, _regime)
	moteur.pitch_scale = _regime / CHARGE
	_lache.pitch_scale = _regime / LACHE
	_ralenti.pitch_scale = _regime / RALENTI
	# Le couple se relâche le temps de changer de rapport.
	moteur.volume_db = fond + _db(plein) - (4.0 if _embrayage > 0.0 else 0.0)
	_lache.volume_db = fond + _db(repos * sqrt(1.0 - lent))
	_ralenti.volume_db = fond + _db(repos * sqrt(lent))
	if sim.turbo and not _pousse:
		jouer("turbo_depart", 0.0, randf_range(0.97, 1.03))
	_pousse = sim.turbo
	# Le souffle s'installe derrière le claquement, puis s'éteint en un quart de seconde.
	souffle.volume_db = move_toward(souffle.volume_db, fond if _pousse else MUET, delta * (900.0 if _pousse else 130.0))
	var sol: float = clampf(vitesse / 23.0, 0.0, 1.0) if sim.au_sol and not sim.demolie else 0.0
	var glisse: float = clampf((absf(sim.vitesse.dot(sim.axes.x)) - 1.2) / 7.0, 0.0, 1.0) if sol > 0.0 else 0.0
	_derapage.volume_db = move_toward(_derapage.volume_db, fond + _db(glisse), delta * 400.0)
	_derapage.pitch_scale = 0.9 + 0.2 * sol
	_rafale = move_toward(_rafale, 0.0, delta * 2.0)
	var vent := 0.0 if sim.demolie else (1.0 if sim.supersonique else 0.35 * smoothstep(16.0, 22.0, vitesse))
	_vent.volume_db = move_toward(_vent.volume_db, fond + _db(vent) + 5.0 * _rafale, delta * (400.0 if vent > 0.0 else 120.0))
	_vent.pitch_scale = 0.85 + 0.2 * minf(1.3, vitesse / 23.0)


static func _db(gain: float) -> float:
	return linear_to_db(maxf(gain, 0.0002))
