extends MeshInstance3D
## Foyers aux tuyères, bouffées, filets de roues et souffle des sauts dans le repère du terrain.
const MENTHE := Color("19ffaf")
const FILET := Color("6bff86")
const DUREE := 0.24
const INTERVALLE := 0.0045
const DUREE_DISQUE := 0.18
const RAYON_DISQUE := 0.82 # carré dessiné ; le bord lumineux reste à l'intérieur

var _rubans := ImmediateMesh.new()
var _traces: Array[Array] = [[], []]
var _bouffees: Array[Dictionary] = []
var _etincelles: Array[Dictionary] = []
var _trainee: Array[Dictionary] = []
var _duree_tir := 0.0
var _contact := Vector3.ZERO
var eclat := 0.0
var _precedent := Transform3D.IDENTITY
var _en_emission := false
var _vue := Basis.IDENTITY
var _rng := RandomNumberGenerator.new()
var _emission := 0.0
var _poussee := 0.0
var _oeil := Vector3.ZERO
var _dessin := false
var _bulle := MeshInstance3D.new()
var _age_bulle := 1.0
var _centre_bulle := Vector3.ZERO
var _derive := Vector3.ZERO
var _genre := &""
var _a_lancer := &""
var _age_jet := 1.0
var _reste_jet := 0.0
var _jets: Array[Dictionary] = []
var _prechauffe := 3
## Flamme du turbo. Les bots ont celle de leur équipe et des bouffées plus rares au loin.
var flamme := MENTHE
var filet := FILET ## traînée des roues en supersonique
var tirage := 0.0 ## vitesse ajoutée aux bouffées pour montrer le turbo à l'arrêt, au garage
var intervalle := INTERVALLE
var _eclats: Array[Dictionary] = []
var _fumees: Array[Dictionary] = []
## Mottes et brins arrachés par les roues arrière, sur la pelouse seulement.
var _mottes: Array[Dictionary] = []
var _poussieres: Array[Dictionary] = []
var _arrachage := 0.0
var _age_disque := 1.0
## Vent : filets aux coins en flip, filets ondulés et traits d'air en supersonique.
const COINS: Array[Vector3] = [Vector3(-0.37, 0.0, -0.62), Vector3(0.37, 0.0, -0.62), Vector3(-0.37, 0.04, 0.68), Vector3(0.37, 0.04, 0.68)]
const DUREE_FILET := 0.48
var vent_autour := false ## les traits d'air ne sont dessinés qu'autour de la voiture du joueur
var _filets: Array[Array] = [[], [], [], []]
var _ondes: Array[Array] = [[], []]
var _airs: Array[Dictionary] = []
var _reste_air := 0.0
var _nez_prec := Vector3.ZERO


func _ready() -> void:
	mesh = _rubans
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://arene/sillage.gdshader")
	mat.render_priority = 1 # par-dessus la bulle
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rng.seed = 4209
	var boule := SphereMesh.new()
	boule.radius = 1.0
	boule.height = 2.0
	boule.radial_segments = 48
	boule.rings = 24
	var onde := ShaderMaterial.new()
	onde.shader = preload("res://arene/bulle.gdshader")
	boule.material = onde
	_bulle.mesh = boule
	_bulle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_bulle)


func effacer() -> void:
	effacer_frappe()
	_eclats.clear()
	_fumees.clear()
	_mottes.clear()
	_poussieres.clear()
	_arrachage = 0.0
	_nez_prec = Vector3.ZERO
	_jets.clear()
	_a_lancer = &""
	_age_jet = 1.0
	_age_bulle = 1.0
	_age_disque = 1.0
	for trace in _traces + _filets + _ondes:
		trace.clear()
	_airs.clear()
	_bouffees.clear()
	_en_emission = false
	_emission = 0.0
	_poussee = 0.0
	_rubans.clear_surfaces()


func effacer_frappe() -> void:
	_etincelles.clear()
	_trainee.clear()
	_duree_tir = 0.0
	eclat = 0.0


func frapper(point: Vector3, normale: Vector3, force: float) -> void:
	# Une gerbe tangentielle au ballon, même pour une frappe sur le toit.
	if force < 0.65:
		return
	var puissance := clampf(force / 24.0, 0.0, 1.0)
	_duree_tir = 0.9 * puissance
	_contact = point
	eclat = 0.28 + 0.72 * puissance
	var rayon := normale.cross(Vector3.UP if absf(normale.y) < 0.9 else Vector3.RIGHT).normalized()
	for i in 6 + roundi(18 * puissance):
		var dir := rayon.rotated(normale, i * 2.4 + _rng.randf_range(-0.15, 0.15))
		dir += normale * _rng.randf_range(-0.24, 0.65)
		_etincelles.append({"p": point, "v": dir * _rng.randf_range(6, 18) * (0.53 + puissance),
				"vie": _rng.randf_range(0.10, 0.26), "age": 0.0, "taille": _rng.randf_range(0.014, 0.034)})


## But ou démolition : boule de feu, éclats à la couleur de l'équipe et fumée.
func exploser(p: Vector3, couleur: Color, ampleur := 1.0) -> void:
	for i in roundi(70 * ampleur):
		var dir := Vector3(_rng.randfn(), _rng.randfn() + 0.35, _rng.randfn()).normalized()
		_eclats.append({"p": p, "v": dir * _rng.randf_range(7, 30) * ampleur, "age": 0.0, "vie": _rng.randf_range(0.45, 1.1),
			"taille": _rng.randf_range(0.03, 0.09) * ampleur, "c": couleur.lerp(Color.WHITE, _rng.randf_range(0.0, 0.55))})
	for i in roundi(34 * ampleur):
		var dir := Vector3(_rng.randfn(), _rng.randfn() + 0.3, _rng.randfn()) * 0.6
		_fumees.append({"p": p + dir * ampleur, "v": dir * 5.0 * ampleur, "age": 0.0, "vie": _rng.randf_range(0.5, 1.2),
			"taille": _rng.randf_range(0.9, 2.2) * ampleur, "angle": _rng.randf_range(0, TAU), "c": couleur})


func _explosion(delta: float) -> void:
	for i in range(_fumees.size() - 1, -1, -1):
		var e := _fumees[i]
		e.age += delta
		var t: float = e.age / e.vie
		if t >= 1.0:
			_fumees.remove_at(i)
			continue
		var p: Vector3 = e.p + e.v * e.age * (1.0 - 0.4 * t)
		_nuage(p, e.taille * (0.5 + t), Color(Color.WHITE.lerp(e.c, minf(1.0, t * 5.0)), 0.5 * pow(1.0 - t, 1.6)), e.angle + t * 0.6)
	for i in range(_eclats.size() - 1, -1, -1):
		var e := _eclats[i]
		e.age += delta
		var t: float = e.age / e.vie
		if t >= 1.0:
			_eclats.remove_at(i)
			continue
		var pointe: Vector3 = e.p + e.v * e.age * (1.0 - 0.4 * t) + Vector3.DOWN * 4.0 * e.age * e.age
		var segment: Vector3 = (e.v * (1.0 - 0.8 * t) + Vector3.DOWN * 8.0 * e.age) * minf(e.age, e.get("long", 0.05))
		var r: Vector3 = segment.cross(_oeil - pointe).normalized() * e.taille
		_segment(pointe - segment, pointe, r * 0.1, r, Color(e.c, 0.05), Color(e.c, 1.0 - t * t))


## Les roues reprennent contact : un nuage de poussière rasant, plus large quand la chute est rapide.
func poser(p: Vector3, normale: Vector3, chute: float) -> void:
	if chute < 2.5 or p.y > 0.35:
		return
	var ampleur := clampf(chute / 13.0, 0.2, 1.0)
	for i in 5 + roundi(9 * ampleur):
		var dir := normale.cross(Vector3.RIGHT.rotated(Vector3.UP, i * 2.4)).normalized() if absf(normale.y) < 0.9 else Vector3.RIGHT.rotated(Vector3.UP, i * 2.4)
		_poussieres.append({"p": p + dir * 0.35, "v": dir * _rng.randf_range(1.2, 3.4) * ampleur + normale * _rng.randf_range(0.2, 0.8),
			"age": 0.0, "vie": _rng.randf_range(0.28, 0.55), "taille": _rng.randf_range(0.16, 0.34) * (0.6 + 0.6 * ampleur),
			"angle": _rng.randf_range(0, TAU), "a": 0.30 * ampleur})


## En virage, la roue arrière extérieure jette des mottes brunes
## jusqu'à la hauteur du toit. Une accélération franche à basse vitesse en arrache aussi quelques-unes.
func _arracher(sim: RefCounted, rep: Transform3D, roues: Array[Node3D], delta: float) -> void:
	var nez := -rep.basis.z
	var virage := 0.0
	if _nez_prec != Vector3.ZERO:
		virage = _nez_prec.cross(nez).dot(rep.basis.y) / delta # rad/s, positif vers la gauche
	_nez_prec = nez
	var vitesse: float = sim.vitesse.length()
	if sim.au_sol and rep.origin.y < 0.45:
		var lateral := clampf((absf(virage) * vitesse - 7.0) / 16.0, 0.0, 1.0)
		var glisse := clampf((absf(sim.vitesse.dot(rep.basis.x)) - 1.5) / 6.0, 0.0, 1.0)
		var elan := 0.45 * clampf(1.0 - vitesse / 7.0, 0.0, 1.0) if (sim.turbo or sim.accelerateur > 0.6) and vitesse > 0.4 else 0.0
		_arrachage += delta * 34.0 * maxf(maxf(lateral, glisse), elan)
		while _arrachage >= 1.0:
			_arrachage -= 1.0
			var cote := (1 if virage > 0.0 else 0) if maxf(lateral, glisse) > elan else _rng.randi_range(0, 1)
			var roue := 0 if (roues[0].position.x < 0.0) == (cote == 0) else 1
			var p := rep * (roues[roue].position + Vector3(0, -0.11, 0.08))
			var dehors := rep.basis.x * (1.0 if cote == 1 else -1.0)
			var v: Vector3 = sim.vitesse * _rng.randf_range(0.25, 0.55) + dehors * _rng.randf_range(0.4, 2.6) + Vector3.UP * _rng.randf_range(1.6, 3.9)
			var brin := _rng.randf() < 0.3
			_mottes.append({"p": p, "v": v, "age": 0.0, "vie": _rng.randf_range(0.6, 1.1), "angle": _rng.randf_range(0, TAU), "tourne": _rng.randf_range(-9, 9),
				"taille": _rng.randf_range(0.035, 0.06) if brin else _rng.randf_range(0.05, 0.11),
				"c": Color(0.10, 0.17, 0.05) if brin else Color(0.115, 0.066, 0.040) * _rng.randf_range(0.75, 1.3), "graine": _rng.randf()})
			if _rng.randf() < 0.5:
				_poussieres.append({"p": p, "v": v * 0.35, "age": 0.0, "vie": _rng.randf_range(0.25, 0.45), "taille": _rng.randf_range(0.10, 0.2),
					"angle": _rng.randf_range(0, TAU), "a": 0.16})
	for i in range(_poussieres.size() - 1, -1, -1):
		var e := _poussieres[i]
		e.age += delta
		var t: float = e.age / e.vie
		if t >= 1.0:
			_poussieres.remove_at(i)
			continue
		_nuage(e.p + e.v * e.age * (1.0 - 0.45 * t), e.taille * (0.6 + 1.2 * t), Color(0.27, 0.21, 0.13, e.a * (1.0 - t)), e.angle + t * 0.8, 2.0)
	for i in range(_mottes.size() - 1, -1, -1):
		var e := _mottes[i]
		e.age += delta
		var p: Vector3 = e.p + e.v * e.age + Vector3.DOWN * 3.25 * e.age * e.age
		if e.age >= e.vie or p.y < 0.02:
			_mottes.remove_at(i)
			continue
		_nuage(p, e.taille, Color(e.c, 1.0 - smoothstep(0.8, 1.0, e.age / e.vie)), e.angle + e.tourne * e.age, 4.0 + 2.0 * floorf(e.graine * 4.0))


## Saut, double saut ou flip : le souffle part à l'image suivante, sous la voiture affichée.
func propulser(genre: StringName) -> void:
	if genre == &"reset":
		_age_disque = 0.0
		return
	_a_lancer = genre


## Flip reset : un disque blanc s'ouvre entre les roues et le ballon
## jusqu'à 1,6 fois la largeur de la voiture en 0,13 s, puis un anneau fin, plus petit, s'efface à 0,18 s.
func _disque(rep: Transform3D, delta: float) -> void:
	if _age_disque >= DUREE_DISQUE:
		return
	var centre := rep * Vector3(0, -0.38, 0.02)
	if _age_disque == 0.0:
		for i in 18:
			var dir := rep.basis.x.rotated(rep.basis.y, i * 2.4 + _rng.randf_range(-0.3, 0.3))
			_eclats.append({"p": centre + dir * _rng.randf_range(0.1, 0.3), "v": dir * _rng.randf_range(2.6, 4.8) - rep.basis.y * _rng.randf_range(-0.2, 0.5),
				"age": 0.0, "vie": _rng.randf_range(0.12, 0.22), "taille": _rng.randf_range(0.010, 0.017), "long": 0.026, "c": Color.WHITE})
	_age_disque += delta
	var x := rep.basis.x * RAYON_DISQUE
	var z := rep.basis.z * RAYON_DISQUE
	var c := Color(minf(1.0, _age_disque / DUREE_DISQUE), 1, 1, 1)
	for coin: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
		_sommet(centre + x * (coin.x * 2.0 - 1.0) + z * (coin.y * 2.0 - 1.0), c, 20.0 + coin.x, coin.y)


func _souffle_saut(sim: RefCounted, rep: Transform3D, delta: float) -> void:
	# Mesuré sur les vidéos : la sphère naît sous le châssis, atteint 50 cm en 40 ms, perd sa
	# couleur en 85 ms et plie encore l'image jusqu'à 190 ms. Un flip n'a que la flamme et la fumée.
	var haut := rep.basis.y
	var dessous := rep * Vector3(0, -0.29, 0.10)
	if _a_lancer != &"":
		_genre = _a_lancer
		_a_lancer = &""
		_age_jet = 0.0
		_reste_jet = 0.0
		if _genre != &"flip":
			_age_bulle = 0.012
			_centre_bulle = dessous
			_derive = Vector3.ZERO if _genre == &"saut" else -haut * 4.0
	else:
		_age_jet += delta
		_age_bulle += delta
	_bulle.visible = _age_bulle < 0.19 or _prechauffe > 0
	if _prechauffe > 0: # compile le shader au chargement et non au premier saut
		_prechauffe -= 1
	if _bulle.visible:
		var rayon := 0.14 + 0.48 * (1.0 - exp(-_age_bulle / 0.035))
		_bulle.transform = Transform3D(Basis.from_scale(Vector3.ONE * rayon), _centre_bulle + _derive * _age_bulle)
		_bulle.mesh.material.set_shader_parameter("age", _age_bulle)
	# Le jet dure le temps de l'appui pour un saut du sol, un dixième de seconde sinon.
	var actif: bool = _age_jet < 0.10 or (_genre == &"saut" and sim.maintien and _age_jet < 0.2)
	if actif:
		_reste_jet += delta
		while _reste_jet > 0.0:
			_reste_jet -= 0.011
			var cote := rep.basis.x * _rng.randf_range(-0.16, 0.16) + rep.basis.z * _rng.randf_range(-0.2, 0.2)
			var sol := _genre == &"saut"
			_jets.append({"p": dessous + cote, "age": 0.0, "angle": _rng.randf_range(0, TAU),
				"v": sim.vitesse * (0.55 if sol else 0.25) - haut * _rng.randf_range(1.0, 2.2) * (1.0 if sol else 3.2) + cote * 2.5,
				"vie": _rng.randf_range(0.24, 0.36) if sol else _rng.randf_range(0.13, 0.20), "taille": _rng.randf_range(0.15, 0.24)})
		var lueur := 1.0 - smoothstep(0.04, 0.2 if _genre == &"saut" else 0.12, _age_jet)
		if _genre != &"flip":
			lueur *= lerpf(0.3, 1.0, smoothstep(0.05, 0.10, _age_bulle)) # cachée par la sphère
		_nuage(dessous - haut * 0.10, 0.26, Color(1.0, 0.42, 0.13, 0.85 * lueur), _age_jet * 20.0)
		_nuage(dessous - haut * 0.06, 0.15, Color(1.0, 0.74, 0.36, 0.75 * lueur), -_age_jet * 14.0)
	for i in range(_jets.size() - 1, -1, -1):
		var e := _jets[i]
		e.age += delta
		var t: float = e.age / e.vie
		if t >= 1.0:
			_jets.remove_at(i)
			continue
		var p: Vector3 = e.p + e.v * e.age * (1.0 - 0.35 * t)
		var taille: float = e.taille * (0.7 + 1.1 * t)
		if t < 0.35:
			_nuage(p, taille * 0.8, Color(1.0, 0.42, 0.14, 0.45 * (1.0 - t / 0.35)), e.angle)
		var fumee := (Color(0.52, 0.29, 0.17) if _genre == &"saut" else Color(0.36, 0.17, 0.11)).lerp(Color(0.30, 0.18, 0.11), t)
		_nuage(p, taille, Color(fumee, 0.42 * smoothstep(0.0, 0.25, t) * (1.0 - smoothstep(0.45, 1.0, t))), e.angle + t, 2.0)


func _trace_ballon(centre: Vector3, vitesse: float, delta: float) -> void:
	# La traînée des tirs rapides garde la courbure du trajet sur un rebond.
	const DUREE_TIR := 0.14
	_duree_tir = maxf(0.0, _duree_tir-delta)
	for point in _trainee:
		point.age += delta
	while not _trainee.is_empty() and _trainee[0].age >= DUREE_TIR:
		_trainee.pop_front()
	if _duree_tir > 0.0 and vitesse > 15.0:
		if not _trainee.is_empty() and centre.distance_to(_trainee.back().p) > 4.0:
			_trainee.clear()
		_trainee.append({"p": centre, "age": 0.0, "alpha": smoothstep(15,23,vitesse)*smoothstep(0,0.25,_duree_tir)})
	for i in range(1, _trainee.size()):
		var a := _trainee[i-1]
		var b := _trainee[i]
		var fa: float = 1.0-a.age/DUREE_TIR
		var fb: float = 1.0-b.age/DUREE_TIR
		var cote: Vector3 = (b.p-a.p).cross(_oeil-a.p).normalized() * 0.74
		_segment(a.p,b.p,cote*fa,cote*fb,Color(0.07,0.28,1.0,0.38*fa*a.alpha),
				Color(0.07,0.28,1.0,0.38*fb*b.alpha))


func _frappe(delta: float) -> void:
	if eclat > 0.0:
		_nuage(_contact, 0.95 * eclat, Color(1, 0.62, 0.15, eclat), 0.0)
		eclat = maxf(0.0, eclat - delta * 8.0)
	for i in range(_etincelles.size()-1, -1, -1):
		var e := _etincelles[i]
		e.age += delta
		var t: float = e.age / e.vie
		if t >= 1.0:
			_etincelles.remove_at(i)
			continue
		var pointe: Vector3 = e.p + e.v * e.age * (1.0 - 0.38*t) + Vector3.DOWN * 5.0 * e.age * e.age
		var segment: Vector3 = (e.v * (1.0 - 0.76*t) + Vector3.DOWN * 10.0 * e.age) * minf(e.age, 0.021)
		var r: Vector3 = segment.cross(_oeil - pointe).normalized() * e.taille
		_segment(pointe-segment, pointe, r*0.15, r, Color(1,0.3,0.04,0.12), Color(1,0.72,0.2,1.0-t*t))


func _sommet(p: Vector3, couleur: Color, u: float, v := -1.0) -> void:
	if not _dessin:
		_rubans.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		_dessin = true
	_rubans.surface_set_uv(Vector2(u, v))
	_rubans.surface_set_color(couleur)
	_rubans.surface_add_vertex(p)


func _segment(a: Vector3, b: Vector3, ra: Vector3, rb: Vector3, ca: Color, cb: Color) -> void:
	_sommet(a-ra, ca, 0)
	_sommet(a+ra, ca, 1)
	_sommet(b+rb, cb, 1)
	_sommet(a-ra, ca, 0)
	_sommet(b+rb, cb, 1)
	_sommet(b-rb, cb, 0)


## u choisit l'aspect : 0 nuage lumineux, 2 fumée qui couvre le décor, 4 à 10 motte de terre aux bords nets, 20 disque du flip reset.
func _nuage(p: Vector3, taille: float, couleur: Color, angle: float, u := 0.0) -> void:
	var x := _vue.x.rotated(_vue.z, angle) * taille
	var y := _vue.z.cross(x)
	_sommet(p-x-y, couleur, u, 0)
	_sommet(p+x-y, couleur, u+1, 0)
	_sommet(p+x+y, couleur, u+1, 1)
	_sommet(p-x-y, couleur, u, 0)
	_sommet(p+x+y, couleur, u+1, 1)
	_sommet(p-x+y, couleur, u, 1)


func _panache(rep: Transform3D, sorties: Array[Vector3], actif: bool, delta: float) -> void:
	# Dater chaque paire et interpoler son origine même à faible fréquence d'affichage.
	if actif:
		if not _en_emission:
			_precedent = rep
			_emission = 0.0
		while _emission < delta:
			var pose := _precedent.interpolate_with(rep, _emission / delta)
			for sortie in sorties:
				var dispersion := Vector3(_rng.randf_range(-0.44, 0.44),
					_rng.randf_range(-0.28, 0.58), _rng.randf_range(1.7, 3.1) + tirage)
				_bouffees.append({"p": pose * sortie, "v": pose.basis * dispersion,
					"angle": _rng.randf_range(0, TAU), "taille": _rng.randf_range(0.075, 0.145),
					"age": -_emission, "vie": _rng.randf_range(0.24,0.33)})
			_emission += intervalle * _rng.randf_range(0.7, 1.3)
		_emission -= delta
	_precedent = rep
	_en_emission = actif
	for i in range(_bouffees.size()-1, -1, -1):
		var e := _bouffees[i]
		e.age += delta
		var t: float = e.age / e.vie
		if t >= 1.0:
			_bouffees.remove_at(i)
			continue
		var p: Vector3 = e.p + e.v * e.age
		var densite := 0.33 * (1.0 - smoothstep(0.0, 0.88, t))
		_nuage(p, e.taille * (0.55 + 0.95 * t), Color(flamme, densite), e.angle + t * 1.7)


## Traits d'air immobiles que la voiture dépasse : ils naissent devant elle et s'étirent dans le sens de la course.
func _vent(sim: RefCounted, rep: Transform3D, delta: float) -> void:
	if vent_autour and sim.supersonique:
		_reste_air += delta * 42.0
		var sens: Vector3 = sim.vitesse.normalized()
		var haut := rep.basis.y if sim.au_sol else Vector3.UP
		var cote := sens.cross(haut).normalized()
		while _reste_air > 0.0:
			_reste_air -= 1.0
			var lateral := (0.8 + 5.2 * pow(_rng.randf(), 1.4)) * (1.0 if _rng.randf() < 0.5 else -1.0)
			var p := rep.origin + sens * _rng.randf_range(-3.0, 8.0) + cote * lateral + haut * _rng.randf_range(-0.2 if sim.au_sol else -3.0, 3.2)
			if absf(p.x) < 40.0 and absf(p.z) < 50.0 and p.y > 0.06 and p.y < 20.0:
				_airs.append({"p": p, "d": sens * _rng.randf_range(2.5, 8.0), "age": 0.0, "vie": _rng.randf_range(0.11, 0.22), "a": pow(_rng.randf(), 1.5)})
	else:
		_reste_air = 0.0
	for i in range(_airs.size() - 1, -1, -1):
		var e := _airs[i]
		e.age += delta
		var t: float = e.age / e.vie
		if t >= 1.0:
			_airs.remove_at(i)
			continue
		var bout: Vector3 = e.p + e.d * minf(1.0, 0.35 + t * 1.6)
		var r: Vector3 = e.d.cross(_oeil - e.p).normalized() * maxf(0.010, _oeil.distance_to(e.p) * 0.0028) # jamais plus fin qu'un pixel
		_segment(e.p, bout, r * 0.5, r, Color(0.8, 0.85, 0.9, 0.15), Color(0.8, 0.85, 0.9, (0.25 + 0.75 * e.a) * minf(1.0, 4.0 * t * (1.0 - t) * 1.4)))


func _roue(trace: Array, p: Vector3, actif: bool, delta: float, couleur := FILET, demi := 0.021, duree := DUREE, force := 1.0) -> void:
	for point in trace:
		point.age += delta
	while not trace.is_empty() and trace[0].age >= duree:
		trace.pop_front()
	if actif and delta > 0.0:
		# Ne pas relier deux accélérations séparées ni traverser la piste après un reset.
		if not trace.is_empty() and (trace.back().age > delta + 0.06 or p.distance_to(trace.back().p) > 2.5):
			trace.clear()
		if trace.is_empty() or trace.back().age > 0.03 or p.distance_squared_to(trace.back().p) > 0.0064:
			trace.append({"p": p, "age": 0.0})
	var rayon := Vector3.ZERO
	for i in range(1, trace.size()):
		var a: Vector3 = trace[i-1].p
		var b: Vector3 = trace[i].p
		var fa: float = 1.0 - trace[i-1].age / duree
		var fb: float = 1.0 - trace[i].age / duree
		var cote := (b - a).cross(_oeil - a).normalized()
		if i == 1:
			rayon = cote * demi * fa
		var suivant := cote * demi * fb
		_segment(a, b, rayon, suivant, Color(couleur, fa * force), Color(couleur, fb * force))
		rayon = suivant


func actualiser(sim: RefCounted, rep: Transform3D, sorties: Array[Vector3], roues: Array[Node3D],
		temps: float, delta: float, passage: float, centre_ballon: Vector3) -> void:
	if delta <= 0.0:
		return
	_rubans.clear_surfaces()
	_dessin = false
	var camera := get_viewport().get_camera_3d()
	_oeil = camera.position
	_vue = camera.basis
	var gaz: bool = sim.au_sol and sim.accelerateur > 0.1 and -sim.vitesse.dot(rep.basis.z) > 0.5
	var cible := 1.0 if sim.turbo else 0.0
	_poussee = move_toward(_poussee, cible, delta * (30.0 if sim.turbo else 12.0))
	for i in 2:
		var foyer := rep * sorties[i]
		if _poussee > 0.0:
			var pulse := sin(temps * 48.0 + i * 2.1)
			_nuage(foyer + rep.basis.z * 0.028, 0.095 + 0.012 * pulse, Color(flamme, _poussee), temps * 8.0)
		elif gaz:
			# Petit souffle à l'accélérateur seul, qui reste près de la sortie.
			var phase := fposmod(temps * 10.0 + i * 0.45, 1.0)
			var douceur: float = sim.accelerateur * (0.68 - 0.35 * phase)
			_nuage(foyer + rep.basis.z * 0.045, 0.088, Color(flamme, 0.8), temps * 8.0)
			_nuage(foyer + rep.basis.z * (0.10 + 0.22 * phase), 0.115, Color(flamme, douceur), -temps * 6.0)
		var roue := rep * (roues[i].position + Vector3(0, -0.074, 0.116))
		_roue(_traces[i], roue, sim.supersonique, delta, filet)
		# Presque droit, avec une pointe de temps en temps.
		var onde := roue + rep.basis.y * (0.075 + 0.10 * pow(_rng.randf(), 7.0))
		_roue(_ondes[i], onde, sim.supersonique, delta, Color(0.55, 0.62, 0.60), 0.010, DUREE * 0.85, 0.75)
		if passage > 0.0:
			_nuage(roue, 0.11, Color(filet, pow(passage / 0.30, 2.0)), temps)
	_arracher(sim, rep, roues, delta)
	_souffle_saut(sim, rep, delta)
	_disque(rep, delta)
	for i in COINS.size():
		_roue(_filets[i], rep * COINS[i], sim.flip, delta, Color(0.35, 0.38, 0.40), 0.010, DUREE_FILET, 0.55)
	_vent(sim, rep, delta)
	_panache(rep, sorties, sim.turbo, delta)
	_trace_ballon(centre_ballon, sim.tir.length(), delta)
	_frappe(delta)
	_explosion(delta)
	if _dessin:
		_rubans.surface_end()
