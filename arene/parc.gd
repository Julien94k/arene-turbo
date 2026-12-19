extends Node3D
## Stade de plein jour. Les positions des mâts, arbres et
## bannières sont mesurées sur des vidéos de jeu ; les murs suivent exactement les collisions.
const Sim := preload("res://arene/simulation.gd")
const Terrain := Sim.Terrain
const IMAGES := "res://arene/parc/"
# Alpha : poli du métal, de mat (0) à chromé (1).
const ACIER := Color(0.76, 0.81, 0.80, 0.9)
const SOMBRE := Color(0.17, 0.20, 0.23, 0.35)
const CHROME := Color(0.80, 0.83, 0.80, 1.0)
const BLEU := Color(0.20, 0.50, 0.93, 0.55)
const ORANGE := Color(0.95, 0.48, 0.20, 0.55)
const OCRE := Color(0.71, 0.61, 0.31, 0.45)
const SOL_DEHORS := 1.62
# Genres de surface lus par parois.gdshader.
enum { METAL, LUMIERE, BANNIERE, ABORDS }

var parois := ShaderMaterial.new()
var filet := ShaderMaterial.new()
var piste := ShaderMaterial.new()
var dalles := ShaderMaterial.new()
var halo := ShaderMaterial.new()
var feuilles := ShaderMaterial.new()
var spheres := {}
var ombres := preload("res://arene/ombres.gd").new()
var _masquer := false
var _lots := SurfaceTool.new()
var _repere := Transform3D.IDENTITY
var _hasard := RandomNumberGenerator.new()
var _arbres: Array[Transform3D] = []
var _reglages: Array[Color] = []


func _ready() -> void:
	_hasard.seed = 1812
	piste.shader = preload("res://arene/piste.gdshader")
	parois.shader = preload("res://arene/parois.gdshader")
	for mat: ShaderMaterial in [piste, parois]:
		mat.set_shader_parameter("metal", load(IMAGES + "metal.png"))
		mat.set_shader_parameter("herbe", load(IMAGES + "herbe.png"))
		mat.set_shader_parameter("images", load(IMAGES + "affiches.png"))
	piste.set_shader_parameter("plan_sol", load(IMAGES + "sol.png"))
	piste.set_shader_parameter("limites", Vector2(Sim.LARGEUR, Sim.LONGUEUR))
	feuilles.shader = preload("res://arene/feuillage.gdshader")
	feuilles.set_shader_parameter("feuilles", load(IMAGES + "feuillage.png"))
	_sol()
	_filets()
	_lots.begin(Mesh.PRIMITIVE_TRIANGLES)
	_lots.set_uv2(Vector2.ZERO)
	_pourtour()
	# Les deux moitiés sont la même, tournée d'un demi-tour. Le but orange est en -z.
	for teinte: Color in [ORANGE, BLEU]:
		_repere = Transform3D(Basis(Vector3.UP, 0.0 if teinte == ORANGE else PI), Vector3.ZERO)
		_cage(teinte)
		_arceaux()
		_gradins()
		_projecteurs(teinte == ORANGE)
	_repere = Transform3D.IDENTITY
	_exterieur()
	var fixe := _fin(parois)
	_lots.begin(Mesh.PRIMITIVE_TRIANGLES)
	_genre(METAL)
	_cables()
	_fin(parois)
	var arbres := _plantations()
	ombres.materiaux.append_array([piste, parois])
	add_child(ombres)
	ombres.preparer(fixe, arbres, load(IMAGES + "feuillage.png"))


# --- Outils de maillage -----------------------------------------------------

func _genre(g: int) -> void:
	_lots.set_uv(Vector2(g, 0))


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, couleur: Color) -> void:
	_lots.set_color(couleur)
	_lots.set_normal(_repere.basis * ((b-a).cross(d-a) + (c-b).cross(c-d)).normalized())
	for point: Vector3 in [a, b, c, a, c, d]:
		_lots.add_vertex(_repere * point)


func _bloc(centre: Vector3, taille: Vector3, couleur: Color) -> void:
	for axe in 3:
		for s: float in [-0.5, 0.5]:
			var n := Vector3.ZERO
			var u := Vector3.ZERO
			var v := Vector3.ZERO
			n[axe] = taille[axe] * s
			u[(axe+1) % 3] = taille[(axe+1) % 3] * 0.5
			v[(axe+2) % 3] = taille[(axe+2) % 3] * 0.5
			_quad(centre+n-u-v, centre+n+u-v, centre+n+u+v, centre+n-u+v, couleur)


## Tube lisse le long d'un chemin, fermé aux bouts.
func _tube(chemin: PackedVector3Array, rayon: float, couleur: Color, cotes := 10) -> void:
	_lots.set_color(couleur)
	var avant := PackedVector3Array()
	var normales := PackedVector3Array()
	var u := Vector3.ZERO
	for i in chemin.size():
		var axe := (chemin[mini(i+1, chemin.size()-1)] - chemin[maxi(i-1, 0)]).normalized()
		if u == Vector3.ZERO:
			u = axe.cross(Vector3.UP if absf(axe.y) < 0.9 else Vector3.RIGHT)
		u = (u - axe * u.dot(axe)).normalized()
		var v := axe.cross(u)
		var anneau := PackedVector3Array()
		var n := PackedVector3Array()
		for j in cotes:
			var a := TAU * j / cotes
			n.append(u*cos(a) + v*sin(a))
			anneau.append(chemin[i] + n[j]*rayon)
		for j in cotes:
			var k := (j+1) % cotes
			if i > 0:
				for q: Array in [[avant[j], normales[j]], [avant[k], normales[k]], [anneau[k], n[k]],
						[avant[j], normales[j]], [anneau[k], n[k]], [anneau[j], n[j]]]:
					_lots.set_normal(_repere.basis * q[1])
					_lots.add_vertex(_repere * q[0])
			if i == 0 or i == chemin.size()-1:
				_lots.set_normal(_repere.basis * (axe if i else -axe))
				for q: Vector3 in [chemin[i], anneau[j], anneau[k]]:
					_lots.add_vertex(_repere * q)
		avant = anneau
		normales = n


func _barre(a: Vector3, b: Vector3, rayon: float, couleur: Color, cotes := 8) -> void:
	_tube(PackedVector3Array([a, b]), rayon, couleur, cotes)


func _fin(mat: Material) -> MeshInstance3D:
	var objet := MeshInstance3D.new()
	_lots.index()
	objet.mesh = _lots.commit()
	objet.material_override = mat
	objet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF # voir ombres.gd
	add_child(objet)
	return objet


## Distance cumulée le long du contour, calée sur un nombre entier de panneaux.
static func _mesures(tour: PackedVector3Array) -> PackedFloat32Array:
	var cumul := PackedFloat32Array([0.0])
	for j in range(1, tour.size() + 1):
		cumul.append(cumul[j-1] + tour[j-1].distance_to(tour[j % tour.size()]))
	var ajuste := roundf(cumul[-1] / 5.12) * 5.12 / cumul[-1]
	for j in cumul.size():
		cumul[j] *= ajuste
	return cumul


# --- Surfaces jouées ----------------------------------------------------------

func _sol() -> void:
	_lots.begin(Mesh.PRIMITIVE_TRIANGLES)
	_lots.set_normal(Vector3.UP)
	_lots.set_uv(Vector2.ZERO)
	var bas := Terrain.anneau(0)
	var n := bas.size()
	for j in n:
		for p: Vector3 in [Vector3.ZERO, bas[j-1], bas[j]]:
			_lots.add_vertex(p)
	for sens: int in [-1, 1]:
		var seuil := Vector3.BACK * Sim.LONGUEUR * sens
		var fond := seuil + Vector3.BACK * Terrain.DEBUT_FOND * sens
		var cote := Vector3.RIGHT * Terrain.POTEAU
		for p: Vector3 in [seuil-cote, seuil+cote, fond+cote, seuil-cote, fond+cote, fond-cote]:
			_lots.add_vertex(p)
	# La rampe reçoit une mesure le long du mur et un angle, avec des normales continues.
	var mesure := _mesures(Terrain.contour(0.0))
	var anneaux: Array[PackedVector3Array] = []
	for i in Terrain.ETAGES + 1:
		anneaux.append(Terrain.anneau(i))
	for i in range(1, Terrain.ETAGES + 1):
		for j in n:
			for q: Vector2i in [Vector2i(i-1,j), Vector2i(i-1,j+1), Vector2i(i,j+1), Vector2i(i-1,j), Vector2i(i,j+1), Vector2i(i,j)]:
				var c := q.y % n
				var long := anneaux[q.x][(c+1) % n] - anneaux[q.x][posmod(c-1, n)]
				var haut := anneaux[mini(q.x+1, Terrain.ETAGES)][c] - anneaux[maxi(q.x-1, 0)][c]
				_lots.set_normal(haut.cross(long).normalized())
				# Zéro désigne la pelouse dans le shader.
				_lots.set_uv(Vector2(mesure[q.y], maxf(0.0002, float(q.x) / Terrain.ETAGES)))
				_lots.add_vertex(anneaux[q.x][c])
	# Au fond, la rampe plus courte laisse un pan vertical jusqu'au haut des panneaux.
	var haut_mur := Terrain.contour(0.0)
	for j in n:
		var k := (j+1) % n
		var a := anneaux[Terrain.ETAGES][j]
		var b := anneaux[Terrain.ETAGES][k]
		if minf(a.y, b.y) > 2.49 or (maxf(absf(a.x), absf(b.x)) <= Terrain.POTEAU + 0.3 and absf(a.z) > 50):
			continue
		var c := haut_mur[k] + Vector3.UP*2.5
		var d := haut_mur[j] + Vector3.UP*2.5
		_lots.set_normal((b-a).cross(d-a).normalized())
		for q: Array in [[a, mesure[j]], [b, mesure[j+1]], [c, mesure[j+1]], [a, mesure[j]], [c, mesure[j+1]], [d, mesure[j]]]:
			_lots.set_uv(Vector2(q[1], 1.0))
			_lots.add_vertex(q[0])
	_fin(piste)


func _filets() -> void:
	# Relier les mêmes anneaux que les collisions, en laissant les cages ouvertes.
	_lots.begin(Mesh.PRIMITIVE_TRIANGLES)
	_lots.set_uv(Vector2.ZERO)
	var bas := Terrain.anneau(Terrain.ETAGES)
	for i in range(Terrain.ETAGES + 1, 2 * Terrain.ETAGES + 2):
		if i == Terrain.ETAGES + 1 + (Terrain.ETAGES >> 1):
			_lots.set_uv(Vector2.RIGHT)
		var haut := Terrain.anneau(i)
		for j in bas.size():
			var a := bas[j-1]
			var b := bas[j]
			if maxf(absf(a.x), absf(b.x)) <= Terrain.POTEAU + 0.001:
				a.y = maxf(a.y, Terrain.BARRE)
				b.y = maxf(b.y, Terrain.BARRE)
			_quad(a, b, haut[j], haut[j-1], Color.WHITE)
		bas = haut
	# Fermer le dernier anneau au niveau du plan physique, y compris au centre.
	var sommet := Vector3.UP * Sim.HAUTEUR
	for j in bas.size():
		_quad(sommet, bas[j-1], bas[j], sommet, Color.WHITE)
	_lots.set_uv(Vector2(2, 0))
	for sens: int in [-1, 1]:
		_repere = Transform3D(Basis(Vector3.UP, PI if sens > 0 else 0.0), Vector3.BACK * Sim.LONGUEUR * sens)
		for point in Terrain.interieur_but():
			_lots.add_vertex(_repere * point)
		for s: int in [-1, 1]:
			var bord := _profil_but(s, 0, 0)
			var coin := Vector3(s*Terrain.POTEAU, Terrain.BARRE, 0)
			for i in range(1, bord.size()-2):
				_quad(coin, bord[i], bord[i+1], coin, Color.WHITE)
	_repere = Transform3D.IDENTITY
	filet.shader = preload("res://arene/filet.gdshader")
	filet.set_shader_parameter("centre_fond", Vector2(Sim.LONGUEUR+Terrain.DEBUT_FOND, Terrain.RAYON_FOND))
	_fin(filet)


# --- Buts ---------------------------------------------------------------------

# Demi-portique, du pied à l'axe de la barre. Le bord intérieur suit la collision.
func _profil_but(s: int, marge: float, z: float) -> PackedVector3Array:
	var points := PackedVector3Array([Vector3(s * (Terrain.POTEAU+marge), 0, z)])
	for i in Terrain.SEGMENTS_BUT + 1:
		var p := Terrain.arc_but(i)
		p += Vector2.from_angle(PI * 0.5 * i / Terrain.SEGMENTS_BUT) * marge
		points.append(Vector3(s*p.x, p.y, z))
	points.append(Vector3(0, Terrain.BARRE + marge, z))
	return points


## Cage du but en -z. Le profil du cadre alterne acier, filets de couleur et gorges.
func _cage(teinte: Color) -> void:
	var origine := _repere
	_repere = _repere * Transform3D(Basis.IDENTITY, Vector3.FORWARD * Sim.LONGUEUR)
	var nuit := Color(0.10, 0.20, 0.34, 0.5)
	for s: int in [-1, 1]:
		for section: Array in [
				[0.0, -0.52, 0.0, -0.13, CHROME], [0.0, -0.13, 0.05, -0.03, teinte], [0.05, -0.03, 0.11, 0.01, teinte],
				[0.11, 0.01, 0.14, -0.05, nuit], [0.14, -0.05, 0.17, 0.01, nuit], [0.17, 0.01, 0.23, 0.03, CHROME],
				[0.23, 0.03, 0.31, 0.02, teinte], [0.31, 0.02, 0.37, -0.07, CHROME], [0.37, -0.07, 0.37, -0.46, ACIER],
				[0.37, -0.46, 0.0, -0.52, SOMBRE]]:
			_genre(LUMIERE if section[4] == teinte else METAL)
			var a := _profil_but(s, section[0], section[1])
			var b := _profil_but(s, section[2], section[3])
			for i in range(1, a.size()):
				_quad(a[i-1], a[i], b[i], b[i-1], section[4])
		_flanc_but(s, teinte)
	# Barrettes au pied du fond, comme sur les rampes.
	_genre(LUMIERE)
	for i in range(-1, 2):
		_bloc(Vector3(i*5.1, 0.36, 0.78 - Terrain.PROFONDEUR), Vector3(1.5, 0.05, 0.05), teinte)
	_genre(METAL)
	_repere = origine


## Grand ruban latéral en dehors de la cage : il part du cadre, descend puis revient au sol.
func _flanc_but(s: int, teinte: Color) -> void:
	_genre(METAL)
	var x := s * (Terrain.POTEAU + 0.03)
	var chemin := PackedVector3Array([Vector3(x, 6.62, -0.4), Vector3(x, 6.56, -1.5), Vector3(x, 6.34, -2.3), Vector3(x, 4.86, -6.1)])
	for j in 13:
		var a := lerpf(deg_to_rad(68), deg_to_rad(-90), j / 12.0)
		chemin.append(Vector3(x, 2.58 + 2.05*sin(a), -6.95 - 1.75*cos(a)))
	chemin.append(Vector3(x, 0.50, -4.0))
	chemin.append(Vector3(x, 0.50, -0.4))
	var large := Vector3.RIGHT * s * 1.15
	var dessous := teinte.lerp(Color(0.30, 0.30, 0.52), 0.45)
	dessous.a = 0.7
	for j in range(1, chemin.size()):
		var a := chemin[j-1]
		var b := chemin[j]
		var ta := (b - chemin[maxi(j-2, 0)]).normalized()
		var tb := (chemin[mini(j+1, chemin.size()-1)] - a).normalized()
		var na := Vector3(0, -ta.z, ta.y)
		var nb := Vector3(0, -tb.z, tb.y)
		# Cinq bandes : deux lisières de couleur, deux rails polis, une gouttière dorée.
		for bande: Array in [[0.0, 0.16, 0.10, teinte], [0.16, 0.32, 0.16, CHROME], [0.32, 0.83, 0.07, Color(0.60, 0.60, 0.48, 0.9)],
				[0.83, 0.96, 0.16, CHROME], [0.96, 1.0, 0.10, teinte]]:
			var u: Vector3 = large * bande[0]
			var v: Vector3 = large * bande[1]
			var e: float = bande[2]
			_quad(a+u+na*e, b+u+nb*e, b+v+nb*e, a+v+na*e, bande[3])
		_quad(a-na*0.10, b-nb*0.10, b-nb*0.10+large, a-na*0.10+large, dessous)
		_quad(a-na*0.10, b-nb*0.10, b+nb*0.13, a+na*0.13, ACIER)
		_quad(a+large-na*0.10, b+large-nb*0.10, b+large+nb*0.13, a+large+na*0.13, teinte)
	# Quatre projecteurs cylindriques posés sur la pente, un peu ouverts vers l'extérieur.
	for i in 4:
		var p := chemin[2].lerp(chemin[3], 0.10 + i*0.28) + large*0.62
		var axe := Vector3(s * 0.14, 1.0, -0.16 - 0.10*i).normalized() * (1.28 - 0.17*i)
		_barre(p, p + axe*0.28, 0.40 - 0.035*i, Color(0.10, 0.11, 0.13, 0.5), 14)
		_barre(p + axe*0.94, p + axe, 0.36 - 0.03*i, SOMBRE, 14)
		_genre(LUMIERE)
		_barre(p + axe*0.28, p + axe*0.94, 0.345 - 0.03*i,
				Color(1.0, 0.80, 0.55) if teinte == ORANGE else Color(0.52, 0.93, 1.0), 14)
		_genre(METAL)
	# Hauban blanc du coin du cadre vers la lisse du mur.
	_barre(Vector3(s*(Terrain.POTEAU+0.35), 6.3, -0.3), Vector3(s*(Terrain.POTEAU+3.7), 3.1, -0.3), 0.055, Color(0.88, 0.88, 0.86, 0.8))
	for z: float in [-2.6, -5.0]:
		_barre(Vector3(x + s*0.6, 0.4, z), Vector3(x + s*0.6, 5.2 if z < -4 else 6.1, z), 0.05, SOMBRE)


# --- Murs et mâts -------------------------------------------------------------

func _pourtour() -> void:
	var tour := Terrain.contour(-0.02)
	var derriere := Terrain.contour(-0.32)
	var dehors := Terrain.contour(-0.36)
	var h := Vector3.UP
	_genre(METAL)
	for j in tour.size():
		var k := (j+1) % tour.size()
		var a := tour[j]
		var b := tour[k]
		if maxf(absf(a.x), absf(b.x)) <= Terrain.POTEAU + 0.3 and absf(a.z) > 50.0:
			continue
		var teinte := ORANGE if a.z + b.z < 0 else BLEU
		# Lisse au-dessus des panneaux, qui sont peints sur le haut de la rampe.
		var c := derriere[j]
		var d := derriere[k]
		var rail := teinte.lightened(0.35)
		rail.a = 0.9
		_quad(a+h*2.49, b+h*2.49, b+h*2.56, a+h*2.56, SOMBRE)
		_quad(a+h*2.56, b+h*2.56, b.lerp(d,0.25)+h*2.63, a.lerp(c,0.25)+h*2.63, teinte)
		_quad(a.lerp(c,0.25)+h*2.63, b.lerp(d,0.25)+h*2.63, b.lerp(d,0.8)+h*2.63, a.lerp(c,0.8)+h*2.63, rail)
		_quad(a.lerp(c,0.8)+h*2.63, b.lerp(d,0.8)+h*2.63, d+h*2.52, c+h*2.52, teinte.darkened(0.25))
		_quad(c+h*2.52, d+h*2.52, dehors[k]+h*1.2, dehors[j]+h*1.2, Color(0.22, 0.30, 0.42, 0.3))


## Direction qui sort du terrain au point p du contour.
static func _sortie(p: Vector3) -> Vector3:
	if absf(p.z) > Sim.LONGUEUR - 0.5:
		return Vector3(0, 0, signf(p.z))
	if absf(p.x) + absf(p.z) > Terrain.DIAGONALE - 0.5:
		return Vector3(signf(p.x), 0, signf(p.z)).normalized()
	return Vector3(signf(p.x), 0, 0)


## Mât en crosse planté derrière le mur, recourbé de cinq mètres au-dessus du terrain.
func _crosse(p: Vector3) -> void:
	var n := _sortie(p)
	var pied := p + n*0.42
	var chemin := PackedVector3Array([pied + Vector3.UP*1.2, pied + Vector3.UP*15.6])
	for j in range(1, 11):
		var a := PI * 0.5 * j / 10
		chemin.append(pied + Vector3.UP*(15.6 + 5.05*sin(a)) - n*5.2*(1.0-cos(a)))
	_tube(chemin, 0.17, ACIER, 12)
	for h: float in [3.3, 6.4, 9.5, 12.6, 15.6]:
		_barre(pied + Vector3.UP*h, pied + Vector3.UP*(h+0.16), 0.205, SOMBRE, 12)
	_barre(chemin[-1] + Vector3.DOWN*0.16, chemin[-1] + Vector3.UP*0.2, 0.12, SOMBRE)


func _arceaux() -> void:
	for s: float in [-1.0, 1.0]:
		for z: float in [5.1, 20.2, 35.9]:
			_crosse(Vector3(s*Sim.LARGEUR, 0, -z))
		_crosse(Vector3(s*38.6, 0, -42.04))
		_crosse(Vector3(s*25.7, 0, -Sim.LONGUEUR))
		_crosse(Vector3(s*11.1, 0, -Sim.LONGUEUR))


func _cables() -> void:
	var y := Sim.HAUTEUR + 0.10
	var gris := Color(0.42, 0.42, 0.36, 0.1)
	for s: float in [-1.0, 1.0]:
		for z: float in [5.1, 20.2, 35.9]:
			_barre(Vector3(-35.4, y, z*s), Vector3(35.4, y, z*s), 0.015, gris, 5)
		_barre(Vector3(s*11.1, y, -45.5), Vector3(s*11.1, y, 45.5), 0.015, gris, 5)
		_barre(Vector3(s*35.4, y, -35.9), Vector3(s*35.4, y, 35.9), 0.015, gris, 5)
	# Filins horizontaux qui tiennent le filet des murs.
	var tour := Terrain.contour(-0.2)
	for h: float in [5.7, 9.4]:
		for j in tour.size():
			if h > 9 or maxf(absf(tour[j].x), absf(tour[j-1].x)) > Terrain.POTEAU + 0.5 or absf(tour[j].z) < 50:
				_barre(tour[j-1] + Vector3.UP*h, tour[j] + Vector3.UP*h, 0.016, Color(0.62, 0.66, 0.66, 0.4), 5)


func _banniere(centre: Vector3, droite: Vector3, large: float, haut: float, orange: bool) -> void:
	var l := droite * large * 0.5
	var h := Vector3.UP * haut * 0.5
	_genre(BANNIERE)
	_lots.set_color(Color.WHITE)
	_lots.set_normal(_repere.basis * droite.cross(Vector3.UP).normalized())
	for q: Vector2 in [Vector2(0,1), Vector2(1,1), Vector2(1,0), Vector2(0,1), Vector2(1,0), Vector2(0,0)]:
		_lots.set_uv2(Vector2((0.25 if orange else 0.0) + 0.25*lerpf(0.004, 0.996, q.x), 0.5 + 0.5*lerpf(0.002, 0.998, q.y)))
		_lots.add_vertex(_repere * (centre + l*(q.x*2-1) + h*(1-q.y*2)))
	_genre(METAL)
	for s: float in [-1.0, 1.0]:
		_barre(centre + h*s - l*1.08, centre + h*s + l*1.08, 0.05, SOMBRE, 6)


## Deux rampes de huit projecteurs, tournées vers le terrain.
func _lampes(sommet: Vector3) -> void:
	var axe := (Vector3(-sommet.x, 0, -sommet.z*0.35).normalized() + Vector3.DOWN*0.42).normalized()
	var droite := axe.cross(Vector3.UP).normalized()
	var haut := droite.cross(axe)
	for r in 2:
		var ligne := sommet - haut * r * 1.75
		_barre(ligne - droite*4.35, ligne + droite*4.35, 0.07, SOMBRE, 6)
		for i in 8:
			var p := ligne + droite * (i*1.16 - 4.06)
			_barre(p - axe*0.10, p + axe*0.34, 0.40, Color(0.45, 0.45, 0.40, 0.6), 14)
			_barre(p + axe*0.33, p + axe*0.40, 0.44, Color(0.86, 0.85, 0.76, 0.7), 16)
			_genre(LUMIERE)
			_barre(p + axe*0.38, p + axe*0.42, 0.31, Color(0.50, 0.49, 0.43), 14)
			_genre(METAL)
	for i: float in [-2.9, 0.0, 2.9]:
		_barre(sommet + droite*i, sommet + droite*i - haut*1.75, 0.05, SOMBRE, 6)


func _projecteurs(orange: bool) -> void:
	for s: float in [-1.0, 1.0]:
		_pylone(Vector3(s*47.6, 26.2, -24.4), orange)
		_pylone(Vector3(s*18.4, 27.2, -57.4), orange)
	# Mât simple à hauteur du rond central, avec une bannière par camp.
	var x := 48.6
	_barre(Vector3(x, 0.6, 0), Vector3(x, 25.0, 0), 0.30, ACIER, 14)
	for h: float in [6.0, 11.2, 18.2]:
		_barre(Vector3(x, h, 0), Vector3(x, h+0.25, 0), 0.35, SOMBRE, 14)
	_lampes(Vector3(x, 25.4, 0))
	for s: float in [-1.0, 1.0]:
		var d := Vector3(-0.55, 0, s).normalized()
		_banniere(Vector3(x, 14.4, 0) + d*1.75, d*s, 2.3, 5.6, (_repere.basis * d).z < 0)


## Mât planté dans une tour en treillis habillée de quatre bannières.
func _pylone(sommet: Vector3, orange: bool) -> void:
	var pied := Vector3(sommet.x, 0.8, sommet.z)
	_barre(pied, sommet, 0.33, ACIER, 14)
	var coins := PackedVector3Array()
	for q: Vector2 in [Vector2(-1,-1), Vector2(1,-1), Vector2(1,1), Vector2(-1,1)]:
		coins.append(pied + Vector3(q.x, 0, q.y)*1.75)
		_barre(coins[-1], coins[-1] + Vector3.UP*12.2, 0.15, ACIER)
		_barre(coins[-1] + Vector3.UP*12.1, coins[-1] + Vector3.UP*12.5, 0.2, SOMBRE)
	for i in 4:
		var a := coins[i]
		var b := coins[(i+1) % 4]
		for h: float in [8.4, 10.3, 12.2]:
			_barre(a + Vector3.UP*h, b + Vector3.UP*h, 0.07, SOMBRE, 6)
			if h < 12:
				_barre(a + Vector3.UP*h, b + Vector3.UP*(h+1.9), 0.06, SOMBRE, 6)
				_barre(b + Vector3.UP*h, a + Vector3.UP*(h+1.9), 0.06, SOMBRE, 6)
		var milieu := (a+b) * 0.5
		_banniere(milieu + (milieu-pied).normalized()*0.2 + Vector3.UP*4.6, (a-b).normalized(), 2.9, 6.9, orange)
	_lampes(sommet)


# --- Tribunes et abords -------------------------------------------------------

## Points du mur du côté s, décalés de recul vers l'extérieur, du centre vers le fond.
func _trace(s: float, depart: float, coin: bool, recul: float) -> PackedVector3Array:
	var liste := Array(Terrain.contour(-recul)).filter(func(p: Vector3) -> bool:
		return signf(p.x) == s and -p.z >= depart and (coin or -p.z <= 22.0) and absf(p.x) > 17.0)
	liste.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.z + absf(a.x) > b.z + absf(b.x))
	if -liste[0].z > depart + 0.1:
		liste.push_front(Vector3(liste[0].x, 0, -depart))
	return PackedVector3Array(liste)


## Bancs en aluminium. La tribune tourne avec le coin droit ; les autres s'arrêtent avant le pylône.
func _gradins() -> void:
	var banc := Color(0.74, 0.82, 0.84, 0.75)
	var base := Vector3.UP * (SOL_DEHORS - 0.5)
	for lot: Array in [[1.0, 28.4, true], [1.0, 3.2, false], [-1.0, 3.2, false]]:
		for rang in 6:
			var recul := 1.75 + rang*0.98
			var h := Vector3.UP * (2.05 + rang*0.50)
			var avant := _trace(lot[0], lot[1], lot[2], recul)
			var arriere := _trace(lot[0], lot[1], lot[2], recul + 0.46)
			var e := Vector3.DOWN * 0.10
			for j in range(1, avant.size()):
				var a := avant[j-1] + h
				var b := avant[j] + h
				var c := arriere[j] + h
				var d := arriere[j-1] + h
				_quad(a, b, c, d, banc)
				_quad(a+e, b+e, b, a, banc.darkened(0.12))
				_quad(a+e, b+e, c+e, d+e, SOMBRE)
				_quad(d+e, c+e, c, d, SOMBRE)
				if j % 2 == 1 or not lot[2]:
					var p := avant[j-1].lerp(arriere[j-1], 0.5)
					_barre(p + h + e, p + base, 0.045, SOMBRE, 5)
				if rang == 5: # garde-corps, lisse ocre
					_barre(d + Vector3.UP*1.15, c + Vector3.UP*1.15, 0.05, OCRE, 6)
					_barre(d + Vector3.UP*0.62, c + Vector3.UP*0.62, 0.032, SOMBRE, 6)
					_barre(c, c + Vector3.UP*1.15, 0.04, SOMBRE, 5)
		# Rampes d'escalier aux deux bouts.
		var pied := _trace(lot[0], lot[1], lot[2], 1.2)
		var fin := _trace(lot[0], lot[1], lot[2], 7.2)
		for i: int in [0, pied.size()-1]:
			var a := pied[i] + Vector3.UP*2.95
			var b := fin[i] + Vector3.UP*5.75
			_barre(a, b, 0.055, OCRE)
			_barre(a + Vector3.DOWN*0.5, b + Vector3.DOWN*0.5, 0.035, SOMBRE, 6)
			for k in 4:
				_barre(a.lerp(b, k/3.0), pied[i].lerp(fin[i], k/3.0) + base, 0.045, SOMBRE, 6)


func _exterieur() -> void:
	# Dalles au pied du mur, puis prairie jusqu'à l'horizon peint. Le rouge mêle l'herbe à la pierre.
	_genre(ABORDS)
	var h := Vector3.UP * SOL_DEHORS
	var l := Vector3.UP * (SOL_DEHORS - 0.35)
	var a := Terrain.contour(-0.34)
	var b := Terrain.contour(-4.6)
	var c := Terrain.contour(-6.2)
	for j in a.size():
		var loin1 := c[j-1].normalized()*420.0 + l
		var loin2 := c[j].normalized()*420.0 + l
		if maxf(absf(a[j].x), absf(a[j-1].x)) < Terrain.POTEAU + 0.01 and absf(a[j].z) > 50:
			# La cage occupe cette place : l'herbe reprend derrière elle.
			var fond := Vector3.BACK * signf(a[j].z) * (Sim.LONGUEUR + Terrain.PROFONDEUR + 0.3)
			var d := fond + Vector3.RIGHT*c[j-1].x + l
			var e := fond + Vector3.RIGHT*c[j].x + l
			_quad(d, e, loin2, loin1, Color.RED)
			_quad(c[j-1]+l, d, loin1, loin1, Color.RED)
			_quad(e, c[j]+l, loin2, loin2, Color.RED)
			continue
		_quad(a[j-1]+h, a[j]+h, b[j]+h, b[j-1]+h, Color.BLACK)
		_lots.set_normal(Vector3.UP)
		for q: Array in [[b[j-1]+h, 0.0], [b[j]+h, 0.0], [c[j]+l, 1.0], [b[j-1]+h, 0.0], [c[j]+l, 1.0], [c[j-1]+l, 1.0]]:
			_lots.set_color(Color(q[1], 0, 0))
			_lots.add_vertex(q[0])
		_quad(c[j-1]+l, c[j]+l, loin2, loin1, Color.RED)


func _planter(x: float, z: float, large: float, haut: float, image: int) -> void:
	_arbres.append(Transform3D(Basis.from_scale(Vector3(large, haut, large)), Vector3(x, SOL_DEHORS - 0.6, z)))
	_reglages.append(Color(image, _hasard.randf(), _hasard.randi() % 2, 0))


## Peuplier à peu près à cet endroit, entre deux hauteurs.
func _peuplier(x: float, z: float, ecart: float, mini_h: float, maxi_h: float) -> void:
	var h := _hasard.randf_range(mini_h, maxi_h)
	_planter(x + _hasard.randf_range(-ecart, ecart), z + _hasard.randf_range(-ecart, ecart),
			h * _hasard.randf_range(0.235, 0.29), h, _hasard.randi() % 4)


func _plantations() -> MultiMeshInstance3D:
	# Rideaux serrés sur les côtés, bosquets aux deux bouts, comme dans les vidéos.
	for s: float in [-1.0, 1.0]:
		for i in 24:
			_peuplier(s*52.5, -50.5 + i*4.4, 1.1, 19.5, 25.5)
		for i in 18:
			_peuplier(s*61.0, -58.0 + i*6.8, 1.9, 17.0, 24.0)
	for i in 9:
		_peuplier(-17.0 + i*2.75, -67.0, 0.4, 17.0, 21.0)
	for i in 8:
		_peuplier(-28.0 - i*4.1, -64.0 + i*1.2, 0.8, 19.0, 24.0)
		_peuplier(-6.5 - i*4.6, 66.0 - i*0.8, 0.8, 18.0, 23.0)
	for i in 3:
		_peuplier(29.0 + i*6.5, -66.0 + i*2, 0.5, 18.0, 22.0)
	for x: float in [44.0, 49.0]:
		_peuplier(x, 64.0, 0.5, 19.0, 21.0)
	# Taillis au pied des arbres, plus loin derrière les buts.
	var tour := Terrain.contour(-1.0)
	for i in 260:
		var p := tour[_hasard.randi() % tour.size()]
		var d := _hasard.randf_range(8.0, 15.0) if i % 3 else _hasard.randf_range(16.0, 44.0)
		if absf(p.x) < 17 and absf(p.z) > 50:
			d += 9.0
		p += _sortie(p)*d + Vector3(_hasard.randf_range(-3, 3), 0, _hasard.randf_range(-3, 3))
		var t := _hasard.randf_range(2.2, 4.6)
		_planter(p.x, p.z, t * _hasard.randf_range(1.1, 1.6), t, 4 + _hasard.randi() % 4)
	var carte := SurfaceTool.new()
	carte.begin(Mesh.PRIMITIVE_TRIANGLES)
	for q: Vector2 in [Vector2(0,0), Vector2(1,0), Vector2(1,1), Vector2(0,0), Vector2(1,1), Vector2(0,1)]:
		carte.set_uv(Vector2(q.x, 1.0 - q.y))
		carte.add_vertex(Vector3(q.x - 0.5, q.y, 0))
	var lot := MultiMesh.new()
	lot.transform_format = MultiMesh.TRANSFORM_3D
	lot.use_custom_data = true
	lot.mesh = carte.commit()
	lot.instance_count = _arbres.size()
	for i in _arbres.size():
		lot.set_instance_transform(i, _arbres[i])
		lot.set_instance_custom_data(i, _reglages[i])
	var objet := MultiMeshInstance3D.new()
	objet.multimesh = lot
	objet.material_override = feuilles
	objet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	objet.custom_aabb = AABB(Vector3(-130, 0, -130), Vector3(260, 40, 260))
	add_child(objet)
	return objet


# --- Dalles de turbo ----------------------------------------------------------

## Socles en relief, cœurs ambrés et voiles. Le numéro en UV2 reprend l'ordre du moteur.
func installer_dalles(points: PackedVector3Array) -> void:
	var orbe := SphereMesh.new()
	orbe.radius = 0.36
	orbe.height = 0.72
	orbe.radial_segments = 32
	orbe.rings = 16
	orbe.material = ShaderMaterial.new()
	orbe.material.shader = preload("res://arene/orbe.gdshader")
	_lots.begin(Mesh.PRIMITIVE_TRIANGLES)
	_genre(METAL)
	for i in points.size():
		_repere = Transform3D(Basis.IDENTITY, Vector3(points[i].x, 0, points[i].z))
		if points[i].y > 0:
			var sphere := MeshInstance3D.new()
			sphere.mesh = orbe
			sphere.position = points[i]
			spheres[i] = sphere
			add_child(sphere)
			_socle_sphere()
		else:
			_socle_dalle()
	_fin(parois)
	_repere = Transform3D.IDENTITY
	_lots.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in points.size():
		var grande := points[i].y > 0
		var r := 0.40 if grande else 0.36
		var h := 0.30 if grande else 0.105
		_lots.set_uv2(Vector2(i, float(grande)))
		for uv: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.ZERO, Vector2.ONE, Vector2.DOWN]:
			_lots.set_uv(uv)
			_lots.add_vertex(Vector3(points[i].x + (uv.x*2-1)*r, h, points[i].z + (uv.y*2-1)*r))
	dalles.shader = preload("res://arene/dalles.gdshader")
	_fin(dalles)
	_lots.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in points.size():
		if points[i].y > 0:
			continue
		_lots.set_uv2(Vector2(i, 0))
		for j in 20:
			for q: Vector2 in [Vector2(0,1), Vector2(1,1), Vector2(1,0), Vector2(0,1), Vector2(1,0), Vector2(0,0)]:
				var a := TAU * (j + q.x) / 20
				_lots.set_uv(Vector2((j + q.x) / 20, q.y))
				_lots.add_vertex(Vector3(points[i].x + cos(a)*0.46, 0.07 + 0.30*(1-q.y), points[i].z + sin(a)*0.46))
	halo.shader = preload("res://arene/halo.gdshader")
	_fin(halo)


func _plaque(contour: PackedVector2Array, haut: float, couleur: Color) -> void:
	var centre := Vector2.ZERO
	for p in contour:
		centre += p / contour.size()
	for i in contour.size():
		var a := contour[i-1]
		var b := contour[i]
		_quad(Vector3(a.x,0,a.y), Vector3(b.x,0,b.y), Vector3(b.x,haut,b.y), Vector3(a.x,haut,a.y), couleur)
		_lots.set_normal(Vector3.UP)
		for p: Vector2 in [centre, a, b]:
			_lots.add_vertex(_repere * Vector3(p.x, haut, p.y))


## Petite dalle : couronne blanche étirée en quatre ailettes, semelle noire.
func _socle_dalle() -> void:
	var noir := Color(0.05, 0.06, 0.08, 0.2)
	var bord := PackedVector2Array()
	for i in 72:
		var a := TAU * i / 72
		var pointe := maxf(0.0, 1.0 - absf(absf(sin(a)) - 0.86) / 0.17)
		bord.append(Vector2(cos(a)*0.49, sin(a)*(0.50 + 0.30*pointe)))
	_plaque(bord, 0.045, noir)
	for i in 72:
		var a := bord[i-1] * 0.965
		var b := bord[i] * 0.965
		var c := a.normalized()
		var d := b.normalized()
		var teinte := Color(0.90, 0.96, 0.97, 0.55) if a.length() < 0.56 or i % 18 > 8 else Color(0.48, 0.68, 0.76, 0.6)
		_quad(Vector3(a.x,0.05,a.y), Vector3(b.x,0.05,b.y), Vector3(d.x*0.38,0.10,d.y*0.38), Vector3(c.x*0.38,0.10,c.y*0.38), teinte)
		_quad(Vector3(c.x*0.455,0.092,c.y*0.455), Vector3(d.x*0.455,0.092,d.y*0.455), Vector3(d.x*0.425,0.098,d.y*0.425), Vector3(c.x*0.425,0.098,c.y*0.425), noir)


## Grande dalle : trépied doré et sombre sous la sphère.
func _socle_sphere() -> void:
	var noir := Color(0.09, 0.10, 0.12, 0.4)
	var origine := _repere
	for i in 3:
		_repere = origine * Transform3D(Basis(Vector3.UP, TAU*i/3), Vector3.ZERO)
		_plaque(PackedVector2Array([Vector2(-0.30,0.25), Vector2(0.30,0.25), Vector2(0.20,0.98), Vector2(0.34,1.22),
				Vector2(0,1.08), Vector2(-0.34,1.22), Vector2(-0.20,0.98)]), 0.10, noir)
		_quad(Vector3(-0.20,0.27,0.36), Vector3(0.20,0.27,0.36), Vector3(0.12,0.12,1.02), Vector3(-0.12,0.12,1.02), Color(0.80, 0.62, 0.30, 0.8))
		for s: float in [-1.0, 1.0]:
			_quad(Vector3(0.20*s,0.27,0.36), Vector3(0.12*s,0.12,1.02), Vector3(0.17*s,0.08,1.02), Vector3(0.29*s,0.08,0.36), CHROME)
		_genre(LUMIERE)
		_bloc(Vector3(0, 0.13, 1.03), Vector3(0.22, 0.05, 0.05), Color(1.0, 0.62, 0.18))
		_genre(METAL)
	_repere = origine
	_barre(Vector3.ZERO, Vector3.UP*0.22, 0.52, noir, 20)
	_barre(Vector3.UP*0.22, Vector3.UP*0.285, 0.46, CHROME, 20)


## Ouvre le décor entre l'œil et la voiture quand la caméra passe derrière un mur.
func masquer(oui: bool, auto: Vector3, ballon: Vector3) -> void:
	if oui != _masquer:
		_masquer = oui
		for mat: ShaderMaterial in [filet, parois, piste, feuilles]:
			mat.set_shader_parameter("masquer", oui)
	filet.set_shader_parameter("voiture", auto)
	if oui:
		for mat: ShaderMaterial in [parois, feuilles]:
			mat.set_shader_parameter("voiture", auto)
	filet.set_shader_parameter("balle", ballon)
