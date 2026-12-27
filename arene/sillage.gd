extends MeshInstance3D
## Foyers aux tuyères, bouffées, filets de roues et souffle des sauts dans le repère du terrain.
const MENTHE := Color("19ffaf")
const FILET := Color("6bff86")
const DUREE := 0.17 ## traits des roues en supersonique
const INTERVALLE := 0.0095 ## secondes entre deux bouffées d'une même sortie
const DUREE_DISQUE := 0.18
## Contact avec le ballon, relevé sur le match du 18 décembre (docs/technique.md, « Impacts ») : la même braise pour une touche
## de dribble et pour un tir, accrochée à la voiture. Couleurs à 0, 33, 67 et 100 ms.
const DUREE_BRAISE := 0.13
const BRAISE: Array[Color] = [Color(1.0, 0.63, 0.20), Color(0.86, 0.38, 0.18), Color(0.70, 0.28, 0.15), Color(0.55, 0.18, 0.10)]
const RAYON_DISQUE := 0.82 # carré dessiné ; le bord lumineux reste à l'intérieur

var _rubans := ImmediateMesh.new()
var _traces: Array[Array] = [[], []]
var _bouffees: Array[Dictionary] = []
var _etincelles: Array[Dictionary] = []
var _trainee: Array[Dictionary] = []
var _duree_tir := 0.0
var _braises: Array[Dictionary] = []
var _precedent := Transform3D.IDENTITY
var _en_emission := false
var _vue := Basis.IDENTITY
var _rng := RandomNumberGenerator.new()
var _emission := 0.0
var _poussee := 0.0
var _feux := 0.0
var _accrochees: Array[Dictionary] = [] ## bouffées de l'accélérateur, dans le repère de la voiture
var _attente: Array[float] = [0.0, 0.0]
var _salve := 0.0 ## temps qui reste à la salve de flammèches, négatif pendant le repos
var _repos := 1.0
var _oeil := Vector3.ZERO
var _dessin := false
var _bulle := MeshInstance3D.new()
var _age_bulle := 1.0
var _centre_bulle := Vector3.ZERO
var _onde := MeshInstance3D.new()
var _age_onde := 1.0
var _duree_onde := 0.85
var _centre_onde := Vector3.ZERO
var _ampleur_onde := 1.0
var _teinte_onde := Color.WHITE
var _genre := &""
var _a_lancer := &""
var _age_jet := 1.0
var _reste_jet := 0.0
var _jets: Array[Dictionary] = []
var _prechauffe := 3
## Flamme du turbo. Les bots ont celle de leur équipe et des bouffées plus rares au loin.
var flamme := MENTHE
var filet := FILET ## traînée des roues en supersonique
var teinte_tir := Color(0.14, 0.56, 1.0) ## couleur d'équipe de la traînée du ballon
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
const DUREE_FILET := 0.62
const CLARTE_FILET := 0.075 ## 15 niveaux sur 255 au-dessus de la pelouse, comme sur la vidéo du match
## Arrière de la Fennec, relevé sur les vidéos : le turbo sort des deux grands feux, qui s'allument avec les bouts d'échappement.
## Les tuyaux du centre ne crachent que les flammèches de l'accélérateur.
const POTS: Array[Vector3] = [Vector3(-0.127, -0.112, 0.735), Vector3(0.127, -0.112, 0.735)]
const ECHAPPEMENTS: Array[Vector3] = [Vector3(-0.174, -0.287, 0.719), Vector3(0.174, -0.287, 0.719)]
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
	mat.set_shader_parameter("volutes", preload("res://arene/volutes.png"))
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
	var choc := SphereMesh.new()
	choc.radius = 1.0
	choc.height = 2.0
	choc.radial_segments = 40
	choc.rings = 20
	var mat_choc := ShaderMaterial.new()
	mat_choc.shader = preload("res://arene/onde.gdshader")
	choc.material = mat_choc
	_onde.mesh = choc
	_onde.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_onde.visible = false
	add_child(_onde)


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
	_age_onde = 1.0
	_onde.visible = false
	_age_disque = 1.0
	for trace in _traces + _filets + _ondes:
		trace.clear()
	_airs.clear()
	_bouffees.clear()
	_accrochees.clear()
	_feux = 0.0
	_en_emission = false
	_emission = 0.0
	_poussee = 0.0
	_rubans.clear_surfaces()


func effacer_frappe() -> void:
	_etincelles.clear()
	_trainee.clear()
	_duree_tir = 0.0
	_braises.clear()


func frapper(point: Vector3, normale: Vector3, force: float, elan := Vector3.ZERO, _place := 0) -> void:
	_duree_tir = 0.9 * clampf(force / 24.0, 0.0, 1.0)
	_braises.append({"p": point, "v": elan, "age": 0.0})
	# Une pincée d'étincelles fines : la moitié suit la voiture, l'autre retombe sur place.
	for i in 16:
		var dir := Vector3(_rng.randfn(), _rng.randfn(), _rng.randfn()).normalized()
		_etincelles.append({"p": point + dir * _rng.randf_range(0.08, 0.30), "v": dir * _rng.randf_range(0.8, 2.6) - normale * _rng.randf_range(0.5, 3.5) + elan * float(i % 2),
				"vie": _rng.randf_range(0.10, 0.22), "age": 0.0})


## But ou démolition : onde de choc, boule de feu, éclats à la couleur de l'équipe et fumée en volutes.
func exploser(p: Vector3, couleur: Color, ampleur := 1.0) -> void:
	_age_onde = 0.0
	_duree_onde = 0.95 if ampleur > 1.0 else 0.42
	_centre_onde = p
	_ampleur_onde = ampleur
	_teinte_onde = couleur
	for i in roundi(85 * ampleur):
		var dir := Vector3(_rng.randfn(), _rng.randfn() + 0.35, _rng.randfn()).normalized()
		_eclats.append({"p": p, "v": dir * _rng.randf_range(8, 34) * ampleur, "age": 0.0, "vie": _rng.randf_range(0.45, 1.25),
			"taille": _rng.randf_range(0.032, 0.095) * ampleur, "long": _rng.randf_range(0.055, 0.095),
			"c": couleur.lerp(Color.WHITE, _rng.randf_range(0.10, 0.65))})
	for i in roundi(38 * ampleur):
		var dir := Vector3(_rng.randfn(), _rng.randfn() + 0.35, _rng.randfn()) * 0.62
		var sombre := i % 3 == 0
		_fumees.append({"p": p + dir * ampleur, "v": dir * (5.8 if not sombre else 3.8) * ampleur, "age": 0.0,
			"vie": _rng.randf_range(0.55, 1.35), "taille": _rng.randf_range(0.95, 2.4) * ampleur,
			"angle": _rng.randf_range(0, TAU), "c": couleur, "sombre": sombre, "u": 60.0 + 2.0 * _rng.randi_range(0, 7)})


func _explosion(delta: float) -> void:
	if _age_onde < _duree_onde or _prechauffe > 0:
		_onde.visible = true
		if _age_onde < _duree_onde:
			_age_onde += delta
			var t_onde := clampf(_age_onde / _duree_onde, 0.0, 1.0)
			var r_onde := (0.6 + (11.5 if _ampleur_onde > 1.0 else 4.2) * pow(t_onde, 0.55)) * _ampleur_onde * 0.55
			_onde.transform = Transform3D(Basis.from_scale(Vector3.ONE * r_onde), _centre_onde)
			_onde.mesh.material.set_shader_parameter("couleur", _teinte_onde)
			_onde.mesh.material.set_shader_parameter("progres", t_onde)
			# Anneau lumineux balayant le sol ou l'entrée de la cage.
			var r_anneau := (0.8 + 13.0 * pow(t_onde, 0.60)) * _ampleur_onde * 0.55
			var alpha_a := (1.0 - smoothstep(0.15, 0.95, t_onde)) * 0.95
			if _ampleur_onde > 1.0:
				_plaque(_centre_onde, Vector3.RIGHT * r_anneau, Vector3.UP * r_anneau, Color(_teinte_onde, alpha_a), 104.0)
			else:
				_plaque(_centre_onde + Vector3.UP * 0.15, Vector3.RIGHT * r_anneau, Vector3.BACK * r_anneau, Color(_teinte_onde, alpha_a), 104.0)
		else:
			_onde.transform = Transform3D(Basis.from_scale(Vector3.ONE * 0.01), Vector3.ZERO)
			_onde.mesh.material.set_shader_parameter("progres", 1.0)
	else:
		_onde.visible = false
	for i in range(_fumees.size() - 1, -1, -1):
		var e := _fumees[i]
		e.age += delta
		var t: float = e.age / e.vie
		if t >= 1.0:
			_fumees.remove_at(i)
			continue
		var p: Vector3 = e.p + e.v * e.age * (1.0 - 0.45 * t)
		if e.sombre:
			var gris: Color = e.c.lerp(Color(0.16, 0.15, 0.18), 0.72)
			_nuage(p, e.taille * (0.55 + 1.15 * t), Color(gris, 0.52 * smoothstep(0.0, 0.15, t) * (1.0 - smoothstep(0.35, 1.0, t))), e.angle + t * 0.5, e.u)
		else:
			_nuage(p, e.taille * (0.45 + 1.05 * t), Color(Color.WHITE.lerp(e.c, minf(1.0, t * 4.5)), 0.58 * pow(1.0 - t, 1.5)), e.angle + t * 0.6)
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
	# Relevé sur neuf départs des vidéos : un saut du sol gonfle un dôme saumon pendant deux images, plie encore l'air
	# un dixième de seconde, et ne laisse pas de fumée. Un flip fait une boule orange de deux images, puis un nuage brun.
	var haut := rep.basis.y
	var dessous := rep * Vector3(0, -0.29, 0.10)
	if _a_lancer != &"":
		_genre = _a_lancer
		_a_lancer = &""
		_age_jet = 0.0
		_reste_jet = 0.0
		if _genre == &"saut": # un double saut n'a que la boule
			_age_bulle = 0.0
			_centre_bulle = dessous
	else:
		_age_jet += delta
		_age_bulle += delta
	_bulle.visible = _age_bulle < 0.15 or _prechauffe > 0
	if _prechauffe > 0: # compile le shader au chargement et non au premier saut
		_prechauffe -= 1
	if _bulle.visible:
		var rayon := 0.20 + 0.46 * (1.0 - exp(-_age_bulle / 0.012))
		# Un dôme aplati, posé sous la caisse : il ne passe jamais devant la voiture.
		_bulle.transform = Transform3D(rep.basis.scaled_local(Vector3(rayon, rayon * 0.50, rayon)), _centre_bulle)
		_bulle.mesh.material.set_shader_parameter("age", _age_bulle)
	if _genre != &"saut" and _age_jet < 0.09:
		_reste_jet += delta if _age_jet < 0.05 else 0.0
		while _reste_jet > 0.0:
			_reste_jet -= 0.008
			var cote := rep.basis.x * _rng.randf_range(-0.14, 0.14) + rep.basis.z * _rng.randf_range(-0.14, 0.14)
			_jets.append({"p": dessous + cote, "age": 0.0, "angle": _rng.randf_range(0, TAU), "u": 60.0 + 2.0 * _rng.randi_range(0, 7),
				"v": sim.vitesse * 0.08 - haut * _rng.randf_range(1.6, 4.2) + cote * 2.5,
				"vie": _rng.randf_range(0.30, 0.50), "taille": _rng.randf_range(0.26, 0.40)})
		_nuage(dessous - haut * 0.12, 0.38, Color(1.0, 0.34, 0.16, 1.0 - smoothstep(0.020, 0.050, _age_jet)), 0.0, 14.0)
	for i in range(_jets.size() - 1, -1, -1):
		var e := _jets[i]
		e.age += delta
		var t: float = e.age / e.vie
		if t >= 1.0:
			_jets.remove_at(i)
			continue
		# L'air freine le nuage : la voiture le laisse derrière elle, il se défait sur place.
		_nuage(e.p + e.v * (1.0 - exp(-9.0 * e.age)) / 9.0, e.taille * (0.7 + 0.8 * t),
			Color(0.29, 0.135, 0.092, 0.40 * smoothstep(0.08, 0.26, t) * (1.0 - smoothstep(0.28, 1.0, t))), e.angle + t * 0.5, e.u)


func _trace_ballon(centre: Vector3, vitesse: float, delta: float) -> void:
	# Traînée lumineuse aux couleurs du camp qui vient de frapper le ballon, en double ruban (halo + cœur).
	const DUREE_TIR := 0.30
	_duree_tir = maxf(0.0, _duree_tir - delta)
	for point in _trainee:
		point.age += delta
	while not _trainee.is_empty() and _trainee[0].age >= DUREE_TIR:
		_trainee.pop_front()
	if _duree_tir > 0.0 and vitesse > 13.5:
		if not _trainee.is_empty() and centre.distance_to(_trainee.back().p) > 4.0:
			_trainee.clear()
		_trainee.append({"p": centre, "age": 0.0, "c": teinte_tir,
			"alpha": smoothstep(13.5, 22.0, vitesse) * smoothstep(0.0, 0.25, _duree_tir)})
	for i in range(1, _trainee.size()):
		var a := _trainee[i - 1]
		var b := _trainee[i]
		var fa: float = pow(1.0 - a.age / DUREE_TIR, 1.25)
		var fb: float = pow(1.0 - b.age / DUREE_TIR, 1.25)
		var axe: Vector3 = (b.p - a.p).cross(_oeil - a.p).normalized()
		var ca: Color = a.c
		var cb: Color = b.c
		# Halo coloré large autour de la trajectoire.
		_segment(a.p, b.p, axe * 0.84 * fa, axe * 0.84 * fb,
			Color(ca, 0.34 * fa * a.alpha), Color(cb, 0.34 * fb * b.alpha), -1.5)
		# Ruban central plus vif à cœur clair.
		_segment(a.p, b.p, axe * 0.42 * fa, axe * 0.42 * fb,
			Color(ca.lerp(Color.WHITE, 0.28), 0.56 * fa * a.alpha),
			Color(cb.lerp(Color.WHITE, 0.28), 0.56 * fb * b.alpha))


func _frappe(delta: float) -> void:
	for i in range(_braises.size() - 1, -1, -1):
		var b := _braises[i]
		var t: float = b.age / DUREE_BRAISE
		if t >= 1.0:
			_braises.remove_at(i)
			continue
		var x: float = b.age * 30.0
		var teinte: Color = BRAISE[mini(int(x), 3)].lerp(BRAISE[mini(int(x) + 1, 3)], fposmod(x, 1.0))
		teinte.a = 1.0 - smoothstep(0.12, 0.95, t)
		_nuage(b.p + b.v * b.age, 0.37 * (1.0 - 0.38 * t), teinte, 0.0, 14)
		b.age += delta
	for i in range(_etincelles.size()-1, -1, -1):
		var e := _etincelles[i]
		e.age += delta
		var t: float = e.age / e.vie
		if t >= 1.0:
			_etincelles.remove_at(i)
			continue
		var pointe: Vector3 = e.p + e.v * e.age + Vector3.DOWN * 5.0 * e.age * e.age
		var sens: Vector3 = (e.v + Vector3.DOWN * 10.0 * e.age).normalized() * 0.055
		var r: Vector3 = sens.cross(_oeil - pointe).normalized() * 0.0075
		var teinte := Color(1, 0.80, 0.22).lerp(Color(1, 0.38, 0.10), t)
		teinte.a = 1.0 - t * t
		_segment(pointe - sens, pointe, r, r, teinte, teinte)


func _sommet(p: Vector3, couleur: Color, u: float, v := -1.0) -> void:
	if not _dessin:
		_rubans.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		_dessin = true
	_rubans.surface_set_uv(Vector2(u, v))
	_rubans.surface_set_color(couleur)
	_rubans.surface_add_vertex(p)


## genre : -1 trait à cœur blanc, -1,5 trait de roue, -2 filet de vent.
func _segment(a: Vector3, b: Vector3, ra: Vector3, rb: Vector3, ca: Color, cb: Color, genre := -1.0) -> void:
	_sommet(a-ra, ca, 0, genre)
	_sommet(a+ra, ca, 1, genre)
	_sommet(b+rb, cb, 1, genre)
	_sommet(a-ra, ca, 0, genre)
	_sommet(b+rb, cb, 1, genre)
	_sommet(b-rb, cb, 0, genre)


## Disque ou ovale posé à plat sur l'arrière de la voiture.
func _plaque(p: Vector3, x: Vector3, y: Vector3, couleur: Color, u: float) -> void:
	for coin: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
		_sommet(p + x * (coin.x * 2.0 - 1.0) + y * (1.0 - coin.y * 2.0), couleur, u + coin.x, coin.y)


## u choisit l'aspect : 0 nuage lumineux, 2 fumée qui couvre le décor, 4 à 10 motte de terre aux bords nets, 14 braise d'un contact, 20 disque du flip reset,
## 30 à 44 bouffée de turbo (l'alpha porte alors son usure, de 0 à 1), 60 à 74 fumée en volutes, 80 à 94 flammèche.
func _nuage(p: Vector3, taille: float, couleur: Color, angle: float, u := 0.0) -> void:
	var c := cos(angle) * taille
	var d := sin(angle) * taille
	var x := _vue.x * c + _vue.y * d
	var y := _vue.y * c - _vue.x * d
	# Des centaines de carrés par image : la couleur n'est donnée qu'une fois pour les six sommets.
	_sommet(p-x-y, couleur, u, 0)
	_rubans.surface_set_uv(Vector2(u+1, 0))
	_rubans.surface_add_vertex(p+x-y)
	_rubans.surface_set_uv(Vector2(u+1, 1))
	_rubans.surface_add_vertex(p+x+y)
	_rubans.surface_set_uv(Vector2(u, 0))
	_rubans.surface_add_vertex(p-x-y)
	_rubans.surface_set_uv(Vector2(u+1, 1))
	_rubans.surface_add_vertex(p+x+y)
	_rubans.surface_set_uv(Vector2(u, 1))
	_rubans.surface_add_vertex(p-x+y)


## Mesuré sur les deux vidéos : chaque sortie laisse des bouffées qui gonflent jusqu'à 18 cm en un
## dixième de seconde, restent où elles sont, puis s'effilochent entre 0,7 et 1 s. En l'air, elles dessinent la trajectoire.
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
					"angle": _rng.randf_range(0, TAU), "taille": _rng.randf_range(0.120, 0.200),
					"age": -_emission, "vie": _rng.randf_range(0.92, 1.04) if tirage == 0.0 else _rng.randf_range(0.24, 0.33),
					"frein": 10.0 if tirage == 0.0 else 0.0, "u": 30.0 + 2.0 * _rng.randi_range(0, 7)})
			_emission += intervalle * _rng.randf_range(0.3, 1.7)
		_emission -= delta
	_precedent = rep
	_en_emission = actif
	for i in range(_bouffees.size()-1, -1, -1):
		var e := _bouffees[i]
		e.age += delta
		var age: float = e.age
		if age >= e.vie:
			_bouffees.remove_at(i)
			continue
		# L'air arrête la bouffée en un dixième de seconde. Au garage, elle file pour montrer le jet.
		var course: float = (1.0 - exp(-e.frein * age)) / e.frein if e.frein > 0.0 else age
		# Juste derrière la voiture, la bouffée gonfle en 0,09 s puis s'élargit légèrement en se dissipant.
		var naissance := smoothstep(0.0, 0.09, age) if tirage == 0.0 else 1.0
		var vie_t: float = age / e.vie
		_nuage(e.p + e.v * course, e.taille * (0.30 + 0.72 * naissance + 0.24 * vie_t),
			Color(flamme, maxf(0.45 * (1.0 - naissance), smoothstep(0.26, 1.0, vie_t))), e.angle + 0.35 * vie_t, e.u)


## Traits d'air immobiles que la voiture dépasse : ils naissent devant elle et s'étirent dans le sens de la course.
func _vent(sim: RefCounted, rep: Transform3D, delta: float) -> void:
	if vent_autour and sim.supersonique and sim.au_sol:
		_reste_air += delta * 17.0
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


## Filets des coins pendant un flip : presque de la même clarté sur toute leur longueur, posés dans l'air.
func _filet_flip(trace: Array, p: Vector3, actif: bool, delta: float) -> void:
	for point in trace:
		point.age += delta
	while not trace.is_empty() and trace[0].age >= DUREE_FILET:
		trace.pop_front()
	if actif and (trace.is_empty() or trace.back().age > 0.02 or p.distance_squared_to(trace.back().p) > 0.0064):
		if not trace.is_empty() and (trace.back().age > delta + 0.06 or p.distance_to(trace.back().p) > 2.5):
			trace.clear()
		trace.append({"p": p, "age": 0.0})
	for i in range(1, trace.size()):
		var a: Vector3 = trace[i-1].p
		var b: Vector3 = trace[i].p
		var ra := (b - a).cross(_oeil - a).normalized() * maxf(0.024, _oeil.distance_to(a) * 0.0050)
		var ca := Color(Color.WHITE * CLARTE_FILET, smoothstep(0.0, 0.05, trace[i-1].age) * (1.0 - smoothstep(0.6, 1.0, trace[i-1].age / DUREE_FILET)))
		var cb := Color(Color.WHITE * CLARTE_FILET, smoothstep(0.0, 0.05, trace[i].age) * (1.0 - smoothstep(0.6, 1.0, trace[i].age / DUREE_FILET)))
		_segment(a, b, ra, ra, ca, cb, -2.0)


## L'accélérateur seul allume les feux et lâche de petites bouffées qui avancent avec la voiture, au sol comme en l'air.
func _souffle_gaz(rep: Transform3D, sorties: Array[Vector3], actif: bool, delta: float) -> void:
	for i in 2:
		_attente[i] -= delta
		if actif and _attente[i] <= 0.0:
			_attente[i] = _rng.randf_range(0.09, 0.25)
			_accrochees.append({"p": sorties[i] + Vector3(_rng.randf_range(-0.02, 0.02), _rng.randf_range(-0.02, 0.02), 0.02),
				"v": Vector3(_rng.randf_range(-0.15, 0.15), _rng.randf_range(-0.15, 0.15), _rng.randf_range(1.0, 2.0)), "age": 0.0,
				"vie": _rng.randf_range(0.18, 0.28), "taille": _rng.randf_range(0.11, 0.17), "angle": _rng.randf_range(0, TAU), "u": 30.0 + 2.0 * _rng.randi_range(0, 7)})
	for i in range(_accrochees.size() - 1, -1, -1):
		var e := _accrochees[i]
		e.age += delta
		var t: float = e.age / e.vie
		if t >= 1.0:
			_accrochees.remove_at(i)
			continue
		_nuage(rep * (e.p + e.v * e.age * (1.0 - 0.3 * t)), e.taille * (0.40 + 0.60 * smoothstep(0.0, 0.6, t)), Color(flamme, smoothstep(0.45, 1.0, t)), e.angle + t * 0.7, e.u)


## Flammèches blanches et roses des tuyaux du centre : des salves de 0,1 à 1 s, un tiers du temps en roulant.
func _flammeches(rep: Transform3D, roule: bool, temps: float, delta: float) -> void:
	_salve -= delta
	if _salve < -_repos:
		_salve = _rng.randf_range(0.13, 1.1)
		_repos = _rng.randf_range(0.4, 2.0)
	if _salve <= 0.0 or not roule:
		return
	for i in 2:
		var image := int(temps * 30.0) * 2 + i # une forme par image de la vidéo
		var pot := rep * (POTS[i] + Vector3(sin(image * 3.7), sin(image * 5.1), 0.0) * 0.007)
		_nuage(pot, 0.050, Color(0.30, 0.10, 0.62, 0.8), image * 2.3, 80.0 + 2.0 * (image * 5 % 8))
		_nuage(pot, 0.052, Color(1.0, 0.72, 0.78, 1.0) if image % 5 else Color(1.0, 0.34, 0.20, 1.0), image * 1.7, 80.0 + 2.0 * (image * 3 % 8))


func _roue(trace: Array, p: Vector3, actif: bool, delta: float, couleur := FILET, demi := 0.021, duree := DUREE, force := 1.0, genre := -1.0) -> void:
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
		_segment(a, b, rayon, suivant, Color(couleur, fa * force), Color(couleur, fb * force), genre)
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
	var cible := 1.0 if sim.turbo else 0.0
	_poussee = move_toward(_poussee, cible, delta * (30.0 if sim.turbo else 12.0))
	var gaz: bool = sim.accelerateur > 0.1
	_feux = move_toward(_feux, 1.0 if gaz or sim.turbo else 0.0, delta * 20.0)
	_flammeches(rep, gaz or sim.vitesse.length() > 2.0, temps, delta)
	_souffle_gaz(rep, sorties, gaz and not sim.turbo, delta)
	var trace: bool = sim.supersonique and sim.au_sol # rien en vol, sur neuf passages de la vidéo du match
	for i in 2:
		var foyer := rep * sorties[i]
		if _feux > 0.0:
			_plaque(foyer, rep.basis.x * 0.036, rep.basis.y * 0.036, Color(flamme, _feux), 100.0)
			_plaque(rep * ECHAPPEMENTS[i], rep.basis.x * 0.029, rep.basis.y * 0.0095, Color(flamme, _feux), 102.0)
		if _poussee > 0.0:
			# Le dard du turbo change de longueur à chaque instant, entouré d'un halo plus doux vers les bouffées.
			var dard := rep.basis.z * (0.22 + 0.12 * sin(temps * 61.0 + i * 2.1) + 0.05 * sin(temps * 97.0 + i))
			var r := dard.cross(_oeil - foyer).normalized()
			_segment(foyer, foyer + dard * 1.25, r * 0.055, r * 0.016, Color(flamme, _poussee * 0.42), Color(flamme, 0.0), -1.5)
			_segment(foyer, foyer + dard, r * 0.025, r * 0.004, Color(flamme, _poussee), Color(flamme, 0.0))
		var roue := rep * (roues[i].position + Vector3(0, -0.074, 0.116))
		_roue(_traces[i], roue, trace, delta, filet, 0.021, DUREE, 0.8, -1.5)
		# Presque droit, avec une pointe de temps en temps.
		var onde := roue + rep.basis.y * (0.075 + 0.10 * pow(_rng.randf(), 7.0))
		_roue(_ondes[i], onde, trace, delta, Color(0.55, 0.62, 0.60), 0.010, DUREE * 0.85, 0.75)
		if passage > 0.0:
			_nuage(roue, 0.11, Color(filet, pow(passage / 0.30, 2.0)), temps)
	_arracher(sim, rep, roues, delta)
	_souffle_saut(sim, rep, delta)
	_disque(rep, delta)
	for i in COINS.size():
		_filet_flip(_filets[i], rep * COINS[i], sim.flip, delta)
	_vent(sim, rep, delta)
	_panache(rep, sorties, sim.turbo, delta)
	_trace_ballon(centre_ballon, sim.tir.length(), delta)
	_frappe(delta)
	_explosion(delta)
	if _dessin:
		_rubans.surface_end()
