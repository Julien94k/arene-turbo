extends RefCounted
## elan : vitesse de la voiture qui touche, l'éclat du contact part avec elle.
## place : 0 pour le joueur. Dans Rocket League, deux touches ne marquent jamais à moins de 0,16 s (docs/technique.md, « Impacts »).
signal frappe(point: Vector3, normale: Vector3, force: float, elan: Vector3, place: int)
signal propulsion(genre: StringName) ## saut, double, flip ou reset (les roues ont repris appui sur le ballon), au pas où il part
signal touche(place: int) ## voiture qui vient de toucher le ballon, 0 pour le joueur
## Adaptateur Godot de la simulation CPU. Le moteur conserve l'état complet entre les pas.
const Terrain := preload("res://arene/terrain.gd")
const EXTENSION := "res://turbo/bin/turbo.gdextension"
const PAS := 1.0 / 120.0
const LARGEUR := Terrain.LARGEUR
const LONGUEUR := Terrain.LONGUEUR
const HAUTEUR := Terrain.HAUTEUR
const RAMPE := Terrain.RAMPE
const RAYON := 0.9125
# Repère de CarConfig converti en mètres Godot (avant sur -Z), marge comprise.
const CENTRE_CAISSE := Vector3(0,0.20754988,-0.1387566)
const DEMI_CAISSE := Vector3(0.8669941,0.38659073,1.2050738) / 2
# Boîte de la Fennec publiée par Psyonix (118,01 × 84,20 × 36,16). Bullet y ajoute une marge :
# les chocs rejoués depuis RocketGPU ne tombent juste qu'avec DEMI_CAISSE, l'affichage montre celle-ci.
const DEMI_BOITE := Vector3(0.8419941, 0.36159073, 1.1800738) / 2
const VITESSE_MAX := 23.0
const DELAI_RESET := 0.30 # un rebond des suspensions sur le ballon ne compte pas deux fois
const TOUCHE := 0.3 ## m/s donnés au ballon : en dessous, un contact ne se voit ni ne s'entend
const DELAI_TOUCHE := 18 ## pas entre deux petites touches marquées
const VITESSE_SUPERSONIQUE := 22.0
const VITESSE_MAINTIEN_SUPERSONIQUE := 21.0
const DUREE_MAINTIEN_SUPERSONIQUE := 1.0
const DEPART := Vector3(0, 0.17, 46.08)
const CENTRE := Vector3(0, 0.9275, 0)
# Positions Godot de l'équipe bleue et caps dans le repère du moteur natif.
const ENGAGEMENTS := [
	[DEPART, PI / 2],
	[Vector3(-2.56, 0.17, 38.40), PI / 2],
	[Vector3(2.56, 0.17, 38.40), PI / 2],
	[Vector3(-20.48, 0.17, 25.60), 3 * PI / 4],
	[Vector3(20.48, 0.17, 25.60), PI / 4],
]

const RESEAUX := ["res://arene/bots/kilobyte.bin", "res://arene/bots/megabyte.bin"]
const ADAPTATIF := 0.0
const NIVEAU_MAX := 23.0


## Voiture pilotée par un bot. Mêmes noms que l'état du joueur : le sillage lit l'un ou l'autre.
class Voiture extends RefCounted:
	var equipe := 1
	var nom := ""
	var position: Vector3
	var vitesse: Vector3
	var axes := Basis.IDENTITY
	var au_sol := true
	var turbo := false
	var reserve := 0.0
	var flip := false
	var supersonique := false
	var demolie := false
	var accelerateur := 0.0
	var volant := 0.0
	var maintien := false
	var tir := Vector3.ZERO # la traînée du ballon est dessinée une seule fois, par le sillage du joueur
	var propulse := false
	var depart := &"" # saut, double, flip ou reset à dessiner, effacé par le décor
	var delai_reset := 0.0
	var pose_prec := Transform3D.IDENTITY


var autres: Array[Voiture] = []
var demolie := false
var position: Vector3
var vitesse: Vector3
var axes: Basis
var rotation: Vector3
var au_sol: bool
var ballon: Vector3
var tir: Vector3
var rotation_ballon: Basis
var effet: Vector3
var turbo: bool
var reserve: float
var maintien: bool:
	get: return _saut_en_cours
var dalles: PackedVector3Array # Y est la hauteur de la sphère, zéro sur une petite dalle.
var delais: PackedFloat32Array
var boost_infini := false
var impact := 0.0
var _pas := 0
var _marques := {}
var bond := false
var flip := false
var supersonique := false
var accelerateur := 0.0
var _temps_maintien_super := 0.0
var _saut_en_cours := false
var _propulse := false
var sur_ballon := false ## les roues s'appuient sur le ballon et non sur le terrain
var _delai_reset := 0.0
var contact := false ## une voiture a touché le ballon pendant le dernier pas
var brut: Array = [] ## dernier pas rendu par le moteur, tel quel : c'est ce que garde le replay (rejeu.gd)
var _moteur: RefCounted
var _reseaux_prets := false


## rejeu : une copie sans moteur, qui déroule des pas déjà calculés avec rejouer().
func _init(rejeu := false) -> void:
	if rejeu:
		return
	if not GDExtensionManager.is_extension_loaded(EXTENSION):
		if GDExtensionManager.load_extension(EXTENSION) != GDExtensionManager.LOAD_STATUS_OK:
			push_error("Extension manquante. Voir turbo/README.md pour la compilation.")
			return
	_moteur = ClassDB.instantiate("PiloteTurbo")
	if not _moteur.configurer(Terrain.collisions(), Terrain.arrondis_buts(), HAUTEUR):
		_moteur = null
		return
	dalles = _moteur.emplacements()
	replacer()


func disponible() -> bool:
	return is_instance_valid(_moteur)


func definir_boost_infini(actif: bool) -> void:
	boost_infini = actif
	if _moteur and _moteur.has_method("definir_boost_infini"):
		_moteur.definir_boost_infini(actif)
		if actif:
			reserve = 100.0


## Compose les équipes d'un match. camps : 0 bleu, 1 orange, le joueur en premier.
func former_equipes(camps: PackedInt32Array) -> bool:
	if not _moteur.has_method("former_equipes") or not _charger_reseaux() or not _moteur.former_equipes(camps):
		return false
	autres.clear()
	for i in range(1, camps.size()):
		var v := Voiture.new()
		v.equipe = camps[i]
		autres.append(v)
	return true


func _charger_reseaux() -> bool:
	if _reseaux_prets:
		return true
	for i in RESEAUX.size():
		if not _moteur.charger_reseau(i, FileAccess.get_file_as_bytes(RESEAUX[i])):
			return false
	_reseaux_prets = true
	return true


## 1 à 21 : du bronze I au grand champion III, 22 : Kilobyte entier, 23 : Megabyte, 0 : sans pilote.
func regler_bot(place: int, niveau: float) -> void:
	_moteur.regler_bot(place, niveau)


## Remet toutes les voitures en place. spots : indices d'ENGAGEMENTS, un par joueur de chaque équipe.
func engager(spots: Array, charge := 33.3) -> void:
	var departs := PackedVector3Array()
	var caps := PackedFloat32Array()
	var rangs := [0, 0]
	for i in autres.size() + 1:
		var camp := 0 if i == 0 else autres[i - 1].equipe
		var spot: Array = ENGAGEMENTS[spots[rangs[camp]]]
		rangs[camp] += 1
		var p: Vector3 = spot[0]
		departs.append(p if camp == 0 else Vector3(-p.x, p.y, -p.z))
		caps.append(spot[1] + (0.0 if camp == 0 else PI))
	_moteur.semer(randi())
	var etat: PackedFloat32Array = _moteur.engager(departs, caps, CENTRE, charge)
	_repartir(etat, _moteur.voitures())


func replacer(depart := DEPART, cap := PI/2, balle := CENTRE, charge := 100.0) -> void:
	autres.clear()
	_repartir(_moteur.replacer(depart, cap, balle, clampf(charge, 0, 100)))


func _repartir(etat: PackedFloat32Array, voitures := PackedFloat32Array()) -> void:
	_saut_en_cours = false
	_propulse = false
	demolie = false
	_lire(etat)
	if not autres.is_empty():
		_lire_voitures(voitures)
		for v in autres:
			v.depart = &""
			v.pose_prec = Transform3D(v.axes, v.position)
	bond = false
	impact = 0
	supersonique = false
	accelerateur = 0.0
	_temps_maintien_super = 0.0


func placer_ballon(mode: StringName) -> bool:
	var destination: Vector3
	match mode:
		&"devant":
			destination = Vector3(0, 1.0 - DEPART.y, -2.45)
		&"capot":
			# 12 cm au-dessus du toit, un peu en arrière : le ballon s'y pose tout seul.
			destination = Vector3(0, CENTRE_CAISSE.y + DEMI_CAISSE.y + RAYON + 0.12, 0.15)
		&"passe":
			# Vers l'endroit où sera la voiture, depuis là où se trouve le ballon.
			var ecart := position - ballon
			var duree := clampf(Vector2(ecart.x, ecart.z).length() / 20.0, 0.5, 3.0)
			tir = ecart / duree + vitesse
			tir.y = clampf(ecart.y / duree + 3.25 * duree, -8.0, 4.0)
			tir = tir.limit_length(35.0)
			impact = 0
			_moteur.lancer(ballon, tir, effet)
			return true
		&"air":
			tir.y = 10.0
			impact = 0
			_moteur.lancer(ballon, tir, effet)
			return true
		_:
			return false
	destination = position + axes * destination
	# Le nez plonge légèrement à l'arrêt. Garder la balle au-dessus du sol.
	destination.y = maxf(destination.y,CENTRE.y)
	var local := axes.transposed() * (destination-position) - CENTRE_CAISSE
	if local.distance_to(local.clamp(-DEMI_CAISSE,DEMI_CAISSE)) < RAYON or not Terrain.place_libre(destination,RAYON):
		return false
	ballon = destination
	tir = vitesse
	effet = Vector3.ZERO
	rotation_ballon = Basis.IDENTITY
	impact = 0
	_moteur.lancer(ballon,tir,effet)
	return true


func avancer(gaz: float, volant: float, tangage: float, roulis: float,
		sauter: bool, maintenir: bool, pousser: bool, glisser: bool, lacet := INF) -> void:
	# Un bouton déjà tenu à la remise en place ne déclenche pas un nouveau saut.
	var tenu := sauter or (_saut_en_cours and maintenir)
	var etat: PackedFloat32Array = _moteur.avancer(gaz, volant, tangage,
			volant if is_inf(lacet) else lacet, roulis, tenu, pousser, glisser)
	brut = [etat, PackedFloat32Array() if autres.is_empty() else _moteur.voitures(), gaz, volant, sauter, tenu]
	rejouer(brut)


## Applique un pas du moteur et envoie ses signaux. Un pas gardé redonne donc les mêmes effets et les mêmes sons.
func rejouer(donnees: Array) -> void:
	var etat: PackedFloat32Array = donnees[0]
	var precedent := tir
	_pas += 1
	contact = false
	accelerateur = donnees[2]
	_saut_en_cours = donnees[5]
	# Un appui sans effet (troisième saut) laisse l'état « déjà propulsé » inchangé.
	var pose := au_sol
	var flip_prec := flip
	var part := etat[35] != 0.0 and not _propulse
	_propulse = etat[35] != 0.0
	_lire(etat)
	part = part or (flip and not flip_prec)
	bond = donnees[4] and part
	if bond:
		propulsion.emit(&"flip" if flip else (&"saut" if pose else &"double"))
	_delai_reset -= PAS
	if sur_ballon and not pose and _delai_reset <= 0.0:
		_delai_reset = DELAI_RESET
		propulsion.emit(&"reset")
	impact = tir.distance_to(precedent)
	if etat[36] != 0.0:
		contact = true
		_marquer(_vecteur(etat, 37), _vecteur(etat, 40), vitesse, 0)
		touche.emit(0)
	if not autres.is_empty():
		_lire_voitures(donnees[1])
	var vit_apres := vitesse.length()
	if vit_apres >= VITESSE_SUPERSONIQUE:
		supersonique = true
		_temps_maintien_super = 0.0
	elif supersonique:
		if vit_apres >= VITESSE_MAINTIEN_SUPERSONIQUE:
			_temps_maintien_super += PAS
			if _temps_maintien_super >= DUREE_MAINTIEN_SUPERSONIQUE:
				supersonique = false
		else:
			supersonique = false


func _lire(e: PackedFloat32Array) -> void:
	position = _vecteur(e, 0)
	vitesse = _vecteur(e, 3)
	axes = Basis.looking_at(_vecteur(e, 6), _vecteur(e, 9))
	rotation = _vecteur(e, 12)
	ballon = _vecteur(e, 15)
	tir = _vecteur(e, 18)
	rotation_ballon = Basis.looking_at(_vecteur(e, 21), _vecteur(e, 24))
	effet = _vecteur(e, 27)
	au_sol = e[30] != 0
	sur_ballon = e[30] == 2.0
	turbo = e[31] != 0
	reserve = e[32]
	flip = e[33] != 0
	delais = e.slice(43)


## Place une copie sans moteur à l'instant d'un pas gardé, sans rejouer ce qui s'y passait.
func reprendre(donnees: Array) -> void:
	_repartir(donnees[0], donnees[1])
	_saut_en_cours = donnees[5]
	accelerateur = donnees[2]


func _lire_voitures(e: PackedFloat32Array) -> void:
	demolie = e[22] != 0.0
	for k in autres.size():
		var v := autres[k]
		var i := 32 * (k + 1)
		var etait_demolie := v.demolie
		var flip_prec := v.flip
		var pose := v.au_sol
		v.position = _vecteur(e, i)
		v.vitesse = _vecteur(e, i + 3)
		v.axes = Basis.looking_at(_vecteur(e, i + 6), _vecteur(e, i + 9))
		v.au_sol = e[i + 15] != 0.0
		v.turbo = e[i + 16] != 0.0
		v.reserve = e[i + 17]
		v.flip = e[i + 18] != 0.0
		v.maintien = e[i + 20] != 0.0
		v.supersonique = e[i + 21] != 0.0
		v.demolie = e[i + 22] != 0.0
		v.accelerateur = e[i + 23]
		v.volant = e[i + 24]
		if v.flip and not flip_prec:
			v.depart = &"flip"
		elif e[i + 19] != 0.0 and not v.propulse:
			v.depart = &"saut" if pose else &"double"
		v.delai_reset -= PAS
		if e[i + 15] == 2.0 and not pose and v.delai_reset <= 0.0:
			v.delai_reset = DELAI_RESET
			v.depart = &"reset"
		v.propulse = e[i + 19] != 0.0
		if etait_demolie and not v.demolie:
			v.pose_prec = Transform3D(v.axes, v.position)
		if e[i + 25] != 0.0:
			contact = true
			_marquer(_vecteur(e, i + 26), _vecteur(e, i + 29), v.vitesse, k + 1)
			touche.emit(k + 1)


## Une petite touche juste après une autre reste muette, une vraie frappe jamais.
func _marquer(point: Vector3, normale: Vector3, elan: Vector3, place: int) -> void:
	if impact < TOUCHE or (impact < 3.0 and _pas - _marques.get(place, -DELAI_TOUCHE) < DELAI_TOUCHE):
		return
	_marques[place] = _pas
	frappe.emit(point, normale, impact, elan, place)


static func _vecteur(e: PackedFloat32Array, i: int) -> Vector3:
	return Vector3(e[i], e[i+1], e[i+2])
