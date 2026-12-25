extends Node3D
## Recharges de turbo : 28 petits socles et 6 grands sous leur boule. Cotes, couleurs, rythmes et
## effets de prise relevés sur les vidéos de Rocket League (docs/technique.md, « Recharges »).

const DUREE_PETITE := 4.0
const DUREE_GRANDE := 10.0
const HAUTEUR_BOULE := 0.80 # à l'image ; la prise suit le moteur, à 0,73 m
const FIN_PRISE := 0.36 # tout a disparu, gouttes comprises
const FIN_RETOUR := 0.30
const EXTINCTION := 0.07 # le grand socle reste allumé pendant l'éclat
const BLANC := Color(0.68, 0.78, 0.82, 0.34)
const ACIER := Color(0.27, 0.42, 0.57, 0.34)
const NUIT := Color(0.09, 0.15, 0.23, 0.30)
const NOIR := Color(0.022, 0.026, 0.034, 0.10)
const BRONZE := Color(0.20, 0.18, 0.18, 0.16)
enum { LENTILLE, DISQUE, PANNEAU, BOUT, PETIT_PANNEAU }
enum { LUEUR, COLONNE, GOUTTE, BILLE, BOULE }

# Demi-contours d'une branche vers +x, du creux (60°) à la pointe, et leur semelle.
const PETIT := [Vector2(0.193, 0.333), Vector2(0.271, 0.301), Vector2(0.351, 0.256), Vector2(0.46, 0.222), Vector2(0.50, 0.13), Vector2(0.512, 0.0)]
const PETITE_SEMELLE := [Vector2(0.199, 0.344), Vector2(0.279, 0.311), Vector2(0.361, 0.268), Vector2(0.496, 0.238), Vector2(0.556, 0.130), Vector2(0.572, 0.0)]
const GRAND := [Vector2(0.180, 0.312), Vector2(0.251, 0.279), Vector2(0.330, 0.250), Vector2(0.480, 0.212), Vector2(0.640, 0.200), Vector2(0.700, 0.207),
		Vector2(0.745, 0.216), Vector2(0.810, 0.238), Vector2(0.862, 0.243), Vector2(0.898, 0.195), Vector2(0.914, 0.10), Vector2(0.920, 0.0)]
const GRANDE_SEMELLE := [Vector2(0.186, 0.323), Vector2(0.258, 0.290), Vector2(0.336, 0.261), Vector2(0.483, 0.224), Vector2(0.641, 0.212), Vector2(0.702, 0.218),
		Vector2(0.748, 0.226), Vector2(0.814, 0.248), Vector2(0.870, 0.252), Vector2(0.909, 0.200), Vector2(0.925, 0.102), Vector2(0.931, 0.0)]

var coeurs := ShaderMaterial.new()
var flammes := ShaderMaterial.new()
var effets: Array[MeshInstance3D] = []
var _durees := PackedFloat32Array()
var _avant := PackedFloat32Array()
var _retours := PackedFloat32Array()
var _pleins := PackedFloat32Array()
var _prises := PackedFloat32Array()
var _lots := SurfaceTool.new()
var _repere := Transform3D.IDENTITY
var _grande := false


func installer(points: PackedVector3Array, metal: Material) -> void:
	var n := points.size()
	for i in n:
		_durees.append(DUREE_GRANDE if points[i].y > 0 else DUREE_PETITE)
	_avant.resize(n)
	_retours.resize(n)
	_retours.fill(-1.0)
	_pleins.resize(n)
	_prises.resize(n)
	coeurs.shader = preload("res://arene/dalles.gdshader")
	flammes.shader = preload("res://arene/halo.gdshader")
	_socles(points, metal)
	_coeurs(points)
	_flammes(points)
	var petit := _formes(false)
	var grand := _formes(true)
	for i in n:
		var objet := MeshInstance3D.new()
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://arene/recharges.gdshader")
		mat.set_shader_parameter("graine", float(i) * 7.31)
		mat.set_shader_parameter("hauteur", HAUTEUR_BOULE if points[i].y > 0 else 0.0)
		objet.mesh = grand if points[i].y > 0 else petit
		objet.material_override = mat
		objet.position = Vector3(points[i].x, 0, points[i].z)
		objet.custom_aabb = AABB(Vector3(-2.2, -0.2, -2.2), Vector3(4.4, 4.0, 4.4))
		objet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		effets.append(objet)
		add_child(objet)


## Une recharge dont le délai vient d'expirer revient avec son éclat ; une remise en place
## collective les rallume toutes d'un coup, sans effet.
func afficher(delais: PackedFloat32Array, temps: float, delta: float) -> void:
	for i in effets.size():
		var delai := delais[i]
		if delai == 0.0 and _avant[i] > 0.0:
			_retours[i] = 0.0 if _avant[i] < 0.1 else -1.0
		elif _retours[i] >= 0.0:
			_retours[i] = _retours[i] + delta if delai == 0.0 and _retours[i] + delta <= FIN_RETOUR else -1.0
		_avant[i] = delai
		var prise := _durees[i] - delai if delai > 0.0 else -1.0
		var retour := _retours[i]
		var grande := _durees[i] == DUREE_GRANDE
		_prises[i] = prise
		if delai > 0.0:
			_pleins[i] = 1.0 if grande and prise < EXTINCTION else 0.0
		else:
			_pleins[i] = 1.0 if grande or retour < 0.0 else clampf(retour / 0.13, 0.05, 1.0)
		var objet := effets[i]
		objet.visible = (prise >= 0.0 and prise < FIN_PRISE) or retour >= 0.0 or (grande and delai == 0.0)
		if objet.visible:
			var mat: ShaderMaterial = objet.material_override
			mat.set_shader_parameter("prise", prise)
			mat.set_shader_parameter("retour", retour)
			mat.set_shader_parameter("temps", temps)
	coeurs.set_shader_parameter("pleins", _pleins)
	coeurs.set_shader_parameter("prises", _prises)
	coeurs.set_shader_parameter("temps", temps)
	flammes.set_shader_parameter("pleins", _pleins)
	flammes.set_shader_parameter("temps", temps)


## Vrai pendant l'éclat de prise ou de retour.
func en_effet(i: int) -> bool:
	return (_prises[i] >= 0.0 and _prises[i] < FIN_PRISE) or _retours[i] >= 0.0


## Nouvel engagement : toutes les recharges sont là, sans éclat.
func oublier() -> void:
	_avant.fill(0.0)
	_retours.fill(-1.0)


## Direction d'une branche, relevée socle par socle : vers le mur pour les grands et la ligne
## des côtés, vers le milieu du terrain pour les autres, sauf les deux du rond central.
static func orientation(p: Vector3) -> float:
	var x := absf(p.x)
	var z := absf(p.z)
	if p.y > 0:
		return atan2(signf(p.z) if z > 1.0 else 0.0, signf(p.x))
	if z < 1.0 or (x > 15.0 and x < 19.0 and z > 20.0 and z < 26.0):
		return 0.0 if p.x > 0 else PI
	return PI * 0.5 * signf(p.z) * (1.0 if x < 1.0 and z < 12.0 else -1.0)


# --- Maillages ----------------------------------------------------------------

func _placer(p: Vector3, branche := 0) -> void:
	_repere = Transform3D(Basis(Vector3.UP, -orientation(p) - TAU * branche / 3.0), Vector3(p.x, 0, p.z))


func _haut(p: Vector2) -> float:
	var r := p.length()
	if _grande:
		return lerpf(0.082, 0.062, smoothstep(0.33, 0.70, r)) if r < 0.70 else lerpf(0.062, 0.030, pow((r - 0.70) / 0.22, 2.0))
	return lerpf(0.066, 0.038, smoothstep(0.32, 0.51, r))


func _triangle(a: Vector3, b: Vector3, c: Vector3, couleur: Color) -> void:
	var n := (b - a).cross(c - a).normalized()
	if n.y < 0.0:
		n = -n
	_lots.set_color(couleur)
	_lots.set_normal(_repere.basis * n)
	for p: Vector3 in [a, b, c]:
		_lots.add_vertex(_repere * p)


func _face(contour: Array, couleur: Color, creux := 0.0) -> void:
	var plan := PackedVector2Array(contour)
	var ordre := Geometry2D.triangulate_polygon(plan)
	for i in range(0, ordre.size(), 3):
		var t: Array[Vector3] = []
		for j in 3:
			var p := plan[ordre[i+j]]
			t.append(Vector3(p.x, _haut(p) - creux, p.y))
		_triangle(t[0], t[1], t[2], couleur)


func _deux(contour: Array, couleur: Color, creux := 0.0) -> void:
	_face(contour, couleur, creux)
	_face(contour.map(func(p: Vector2) -> Vector2: return Vector2(p.x, -p.y)), couleur, creux)


## Bande entre deux lignes de même longueur, à des hauteurs données ou suivies.
func _bande(a: Array, b: Array, ha: float, hb: float, couleur: Color) -> void:
	for s: float in [1.0, -1.0]:
		for i in a.size() - 1:
			var p: Array[Vector3] = []
			for q: Array in [[a[i], ha], [a[i+1], ha], [b[i+1], hb], [b[i], hb]]:
				p.append(Vector3(q[0].x, _haut(q[0]) if q[1] < 0.0 else q[1], q[0].y * s))
			_triangle(p[0], p[1], p[2], couleur)
			_triangle(p[0], p[2], p[3], couleur)


func _arc(r: float, de: float, a: float, pas := 6) -> Array:
	var points := []
	for i in pas + 1:
		points.append(Vector2.from_angle(deg_to_rad(lerpf(de, a, float(i) / pas))) * r)
	return points


func _couronne(r1: float, h1: float, r2: float, h2: float, couleur: Color, lisse := 0.0) -> void:
	for i in 48:
		var u := Vector2.from_angle(TAU * i / 48)
		var v := Vector2.from_angle(TAU * (i+1) / 48)
		var p := [Vector3(u.x*r1, h1, u.y*r1), Vector3(v.x*r1, h1, v.y*r1), Vector3(v.x*r2, h2, v.y*r2), Vector3(u.x*r2, h2, u.y*r2)]
		_triangle(p[0], p[1], p[2], couleur.lightened(lisse))
		_triangle(p[0], p[2], p[3], couleur.lightened(lisse))


func _socles(points: PackedVector3Array, metal: Material) -> void:
	_lots.begin(Mesh.PRIMITIVE_TRIANGLES)
	_lots.set_uv(Vector2.ZERO) # métal dans parois.gdshader
	for p in points:
		_grande = p.y > 0
		for branche in 3:
			_placer(p, branche)
			if _grande:
				_grande_branche()
			else:
				_petite_branche()
		_placer(p)
		if _grande:
			_couronne(0.306, 0.082, 0.300, 0.089, BLANC)
			_couronne(0.300, 0.089, 0.256, 0.089, BLANC)
			_couronne(0.256, 0.089, 0.238, 0.058, NUIT)
		else:
			_couronne(0.320, 0.066, 0.314, 0.072, BLANC)
			_couronne(0.314, 0.072, 0.280, 0.072, BLANC)
			_couronne(0.280, 0.072, 0.254, 0.060, ACIER.darkened(0.35))
			_couronne(0.254, 0.060, 0.236, 0.047, NOIR)
	_fin(metal)


func _petite_branche() -> void:
	var f1 := Vector2(0.263, 0.236)
	_deux(_arc(0.318, 60, 41.9) + [f1, PETIT[2], PETIT[1], PETIT[0]], BLANC)
	_deux(_arc(0.318, 41.9, 0) + [Vector2(0.362, 0), Vector2(0.362, 0.146), Vector2(0.499, 0.132), PETIT[3], PETIT[2], f1], ACIER)
	_deux([Vector2(0.362, 0), Vector2(0.362, 0.146), Vector2(0.378, 0.130), Vector2(0.378, 0)], NOIR, 0.004)
	_deux([Vector2(0.362, 0.146), Vector2(0.499, 0.134), Vector2(0.498, 0.118), Vector2(0.378, 0.130)], NOIR, 0.004)
	_deux([Vector2(0.378, 0), Vector2(0.378, 0.130), Vector2(0.498, 0.118), Vector2(0.510, 0)], BRONZE, 0.012)
	# Arête claire au bout de la branche.
	_deux([PETIT[2], PETIT[3], PETIT[4], Vector2(0.488, 0.133), Vector2(0.452, 0.212)], BLANC, -0.002)
	_bande(PETIT, PETIT, -1.0, 0.020, NOIR)
	_bande(PETIT, PETITE_SEMELLE, 0.020, 0.012, NOIR)
	_bande(PETITE_SEMELLE, PETITE_SEMELLE, 0.012, 0.0, NOIR)


func _grande_branche() -> void:
	var bord := [Vector2(0.330, 0.200), Vector2(0.480, 0.186), Vector2(0.640, 0.181), Vector2(0.700, 0.188)]
	_deux(_arc(0.303, 60, 33) + [bord[0], GRAND[2], GRAND[1], GRAND[0]], BLANC)
	_deux([GRAND[2], GRAND[3], GRAND[4], GRAND[5], bord[3], bord[2], bord[1], bord[0]], BLANC)
	_deux(_arc(0.303, 33, 0) + [Vector2(0.335, 0), Vector2(0.335, 0.128), bord[0]], ACIER)
	_deux([Vector2(0.335, 0.128), Vector2(0.655, 0.150), bord[3], bord[2], bord[1], bord[0]], ACIER)
	_deux([Vector2(0.655, 0), Vector2(0.655, 0.150), bord[3], Vector2(0.700, 0)], ACIER)
	_deux([Vector2(0.335, 0), Vector2(0.335, 0.128), Vector2(0.350, 0.114), Vector2(0.350, 0)], NOIR, 0.005)
	_deux([Vector2(0.335, 0.128), Vector2(0.655, 0.150), Vector2(0.640, 0.134), Vector2(0.350, 0.114)], NOIR, 0.005)
	_deux([Vector2(0.350, 0), Vector2(0.350, 0.114), Vector2(0.640, 0.134), Vector2(0.655, 0.150), Vector2(0.655, 0)], BRONZE, 0.015)
	_deux([Vector2(0.700, 0)] + GRAND.slice(5), NOIR)
	_deux([Vector2(0.745, 0), Vector2(0.745, 0.085), Vector2(0.855, 0.095), Vector2(0.862, 0)], BRONZE.darkened(0.35), -0.002)
	_bande(GRAND, GRAND, -1.0, 0.024, NOIR)
	_bande(GRAND, GRANDE_SEMELLE, 0.024, 0.014, NOIR)
	_bande(GRANDE_SEMELLE, GRANDE_SEMELLE, 0.014, 0.0, NOIR)


# Plateau lumineux : dessus et flancs. Le rouge donne sa course, le vert distingue le dessus.
func _plateau(contour: Array, bas: float, course: float, i: int, genre: int) -> void:
	_lots.set_uv2(Vector2(i, genre))
	var centre := Vector2.ZERO
	for p: Vector2 in contour:
		centre += p / contour.size()
	for j in contour.size():
		var a: Vector2 = contour[j-1]
		var b: Vector2 = contour[j]
		for s: Array in [[centre, 1.0, 1.0], [a, 1.0, 1.0], [b, 1.0, 1.0], [a, 0.0, 0.0], [b, 0.0, 0.0], [b, 1.0, 0.0], [a, 0.0, 0.0], [b, 1.0, 0.0], [a, 1.0, 0.0]]:
			_lots.set_color(Color(course * 5.0 * s[1], s[2], 0.0))
			_lots.set_uv(s[0])
			_lots.add_vertex(_repere * Vector3(s[0].x, bas, s[0].y))


func _coeurs(points: PackedVector3Array) -> void:
	_lots.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in points.size():
		_grande = points[i].y > 0
		_placer(points[i])
		if _grande:
			_plateau(_arc(0.238, 0, 352.5, 47), 0.060, 0.0, i, LENTILLE)
			_plateau(_arc(0.205, 0, 352.5, 47), 0.054, 0.076, i, DISQUE)
		else:
			_plateau(_arc(0.236, 0, 352.5, 47), 0.056, 0.036, i, LENTILLE)
		for branche in 3:
			_placer(points[i], branche)
			if _grande:
				_plateau([Vector2(0.352, -0.104), Vector2(0.600, -0.122), Vector2(0.600, 0.122), Vector2(0.352, 0.104)], 0.054, 0.046, i, PANNEAU)
				_plateau([Vector2(0.748, -0.078), Vector2(0.846, -0.084), Vector2(0.846, 0.084), Vector2(0.748, 0.078)], 0.030, 0.042, i, BOUT)
			else:
				_plateau([Vector2(0.384, -0.120), Vector2(0.488, -0.110), Vector2(0.488, 0.110), Vector2(0.384, 0.120)], 0.030, 0.018, i, PETIT_PANNEAU)
	_fin(coeurs)


# Lueur qui monte du bord des plateaux allumés.
func _voile(contour: Array, bas: float, haut: float, force: float, i: int) -> void:
	var long := 0.0
	for j in contour.size():
		var a: Vector2 = contour[j-1]
		var b: Vector2 = contour[j]
		var suite := long + a.distance_to(b)
		_lots.set_uv2(Vector2(i, force))
		for s: Array in [[a, 0.0, long], [b, 0.0, suite], [b, 1.0, suite], [a, 0.0, long], [b, 1.0, suite], [a, 1.0, long]]:
			_lots.set_uv(Vector2(s[2], s[1]))
			_lots.add_vertex(_repere * Vector3(s[0].x, bas + haut * s[1], s[0].y))
		long = suite


func _flammes(points: PackedVector3Array) -> void:
	_lots.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in points.size():
		_grande = points[i].y > 0
		_placer(points[i])
		_voile(_arc(0.200 if _grande else 0.215, 0, 345, 23), 0.130 if _grande else 0.092, 0.20 if _grande else 0.15, 0.8 if _grande else 0.6, i)
		for branche in 3:
			_placer(points[i], branche)
			if _grande:
				_voile([Vector2(0.352, -0.104), Vector2(0.600, -0.122), Vector2(0.600, 0.122), Vector2(0.352, 0.104)], 0.100, 0.17, 0.8, i)
				_voile([Vector2(0.748, -0.078), Vector2(0.846, -0.084), Vector2(0.846, 0.084), Vector2(0.748, 0.078)], 0.072, 0.10, 0.7, i)
			else:
				_voile([Vector2(0.384, -0.120), Vector2(0.488, -0.110), Vector2(0.488, 0.110), Vector2(0.384, 0.120)], 0.048, 0.13, 0.7, i)
	_fin(flammes)


# Carrés tournés vers l'œil par recharges.gdshader : genre et numéro en UV2.
func _formes(grande: bool) -> ArrayMesh:
	_lots.begin(Mesh.PRIMITIVE_TRIANGLES)
	var suite := [[LUEUR, 1], [BOULE, 1], [BILLE, 6]] if grande else [[LUEUR, 1], [COLONNE, 1], [GOUTTE, 18]]
	for genre: Array in suite:
		for k: int in genre[1]:
			_lots.set_uv2(Vector2(genre[0], k))
			for coin: Vector2 in [Vector2(-1,-1), Vector2(1,-1), Vector2(1,1), Vector2(-1,-1), Vector2(1,1), Vector2(-1,1)]:
				_lots.set_uv(coin)
				_lots.add_vertex(Vector3(coin.x, coin.y, 0))
	return _lots.commit()


func _fin(mat: Material) -> void:
	var objet := MeshInstance3D.new()
	_lots.index()
	objet.mesh = _lots.commit()
	objet.material_override = mat
	objet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF # voir ombres.gd
	add_child(objet)
