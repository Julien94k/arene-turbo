extends RefCounted
## Une coupe du stade pour le rendu, la caméra et les contacts. Quatre pans à
## 45 degrés, chaque pan se raccorde aux lignes droites par deux arcs tangents.
# Demi-dimensions en mètres, depuis le centre. Plans mesurés dans les replays Park_P.
const LARGEUR := 40.96
const LONGUEUR := 51.20
const HAUTEUR := 20.48
# Largeur utile entre les montants, divisée par deux.
const POTEAU := 8.92755
const BARRE := 6.42775
const PROFONDEUR := 8.8
# Congé mesuré sur des vues de face du jeu, commun au filet, au cadre et aux collisions.
const ARRONDI_BUT := 1.02
const SEGMENTS_BUT := 8
const RAYON_FOND := BARRE * 0.5
const DEBUT_FOND := PROFONDEUR - RAYON_FOND
const SEGMENTS_FOND := 24
const RACCORD_SOL := 5
const RAMPE := 2.56
const RAMPE_FOND := 1.6
const VOUTE := 5.12
const ETAGES := 8
const DIAGONALE := 80.64 # |x| + |z| sur le pan à 45°.
const PAN := LARGEUR + LONGUEUR - DIAGONALE
const COIN_X0 := 25.61071
const COIN_S3 := 2.56355
const COIN_K1 := 0.636754
const COIN_K2 := 0.682620
const COIN_SEG := 8
const POTEAU_RX := 0.15
const POTEAU_RZ := 0.15
const BARRE_RY := 0.092
const BARRE_RZ := 0.072
const COUPES_Y := [5.12, 7.68, 10.24, 12.8]


static func _bezier(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var u := 1.0 - t
	return p0 * (u * u * u) + p1 * (3.0 * u * u * t) + p2 * (3.0 * u * t * t) + p3 * (t * t * t)


static func _bezier_normale(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var u := 1.0 - t
	var d := (p1 - p0) * (3.0 * u * u) + (p2 - p1) * (6.0 * u * t) + (p3 - p2) * (3.0 * t * t)
	return Vector2(-d.y, d.x).normalized()


## Retourne les points du quadrant (+x, +z) : (pos_xz, normale_interieure_xz, rayon_rampe_bas).
static func _quadrant() -> Array:
	var liste := []
	var dx_t := (LARGEUR - PAN) - COIN_X0
	var z_coin := LONGUEUR - PAN - dx_t
	# Ligne droite latérale : z = 0 .. z_coin (7 pas de ~5.12 m).
	for j in 7:
		liste.append([Vector2(LARGEUR, z_coin * j / 7.0), Vector2(-1.0, 0.0), RAMPE])
	# Courbe latérale -> pan 45° en 8 segments de Bézier.
	var p0 := Vector2(LARGEUR, z_coin)
	var t0 := Vector2(LARGEUR, LONGUEUR - PAN)
	var p3 := Vector2(LARGEUR - COIN_S3, LONGUEUR - PAN + COIN_S3)
	var p1 := p0.lerp(t0, COIN_K1)
	var p2 := p3.lerp(t0, COIN_K2)
	for j in COIN_SEG + 1:
		var t := float(j) / COIN_SEG
		liste.append([_bezier(p0, p1, p2, p3, t), _bezier_normale(p0, p1, p2, p3, t), RAMPE])
	# Pan diagonal 45° en 6 segments.
	var q0 := Vector2(LARGEUR - PAN + COIN_S3, LONGUEUR - COIN_S3)
	var n_pan := Vector2(-1.0, -1.0).normalized()
	for j in range(1, 6):
		liste.append([p3.lerp(q0, j / 6.0), n_pan, RAMPE])
	# Courbe pan 45° -> fond en 8 segments de Bézier.
	var q3 := Vector2(COIN_X0, LONGUEUR)
	var t1 := Vector2(LARGEUR - PAN, LONGUEUR)
	var q1 := q0.lerp(t1, COIN_K2)
	var q2 := q3.lerp(t1, COIN_K1)
	for j in COIN_SEG + 1:
		var t := float(j) / COIN_SEG
		var r := lerpf(RAMPE, RAMPE_FOND, smoothstep(0.0, 1.0, t))
		liste.append([_bezier(q0, q1, q2, q3, t), _bezier_normale(q0, q1, q2, q3, t), r])
	# Ligne droite du fond : x = COIN_X0 -> x_raccord (5 segments).
	var x_raccord := POTEAU + 1.45
	for j in range(1, 6):
		liste.append([Vector2(lerpf(COIN_X0, x_raccord, j / 5.0), LONGUEUR), Vector2(0.0, -1.0), RAMPE_FOND])
	# Raccord courbe court vers le poteau de cage : la rampe reste pleine jusqu'à ~1,45 m du montant.
	for j in range(1, 7):
		var u := j / 6.0
		var x := lerpf(x_raccord, POTEAU, u)
		var r := RAMPE_FOND * pow(maxf(0.0, 1.0 - u * u), 0.65)
		liste.append([Vector2(x, LONGUEUR), Vector2(0.0, -1.0), r])
	return liste


## Distance signée au contour et rayon de la rampe au point le plus proche.
## Le seuil est traité séparément pour les placements à l'intérieur du but.
static func _coupe(p: Vector3) -> Vector2:
	var q := Vector2(absf(p.x), absf(p.z))
	var quad := _quadrant()
	quad.append([Vector2(0, LONGUEUR), Vector2.UP, 0.0])
	var distance := INF
	var rayon := 0.0
	for i in range(1, quad.size()):
		var a: Vector2 = quad[i-1][0]
		var segment: Vector2 = quad[i][0] - a
		var u := clampf((q - a).dot(segment) / segment.length_squared(), 0.0, 1.0)
		var d := q.distance_to(a + segment * u)
		if d < absf(distance):
			distance = d if segment.cross(q - a) >= 0.0 else -d
			rayon = lerpf(quad[i-1][2], quad[i][2], u)
	return Vector2(distance, rayon)


## Même nombre de points à chaque hauteur pour relier les bandes de la rampe.
static func contour(retrait: float) -> PackedVector3Array:
	var quad := _quadrant()
	var points := PackedVector3Array()
	for k in 4:
		var sx := 1.0 if k in [0, 3] else -1.0
		var sz := 1.0 if k in [0, 1] else -1.0
		var debut := 0 if k % 2 == 0 else quad.size() - 1
		var fin := quad.size() if k % 2 == 0 else -1
		var pas := 1 if k % 2 == 0 else -1
		var idx := debut
		while idx != fin:
			# Éviter de dupliquer les points sur l'axe z = 0 entre les quadrants 0/3 et 1/2.
			if idx == 0 and k in [1, 3]:
				idx += pas
				continue
			var p2: Vector2 = quad[idx][0]
			var n2: Vector2 = quad[idx][1]
			var q := p2 + n2 * retrait
			points.append(Vector3(q.x * sx, 0.0, q.y * sz))
			idx += pas
	return points


## Les mêmes anneaux servent aux triangles visibles et au moteur natif.
## Le sol, le plafond et les murs latéraux droits sont des plans natifs.
static func _courbe(t: float) -> float:
	return t * (3.0 * 0.551786 * (1.0-t)*(1.0-t) + t*(3.0-2.0*t))


static func anneau(i: int) -> PackedVector3Array:
	var haut := i > ETAGES
	var t := float(2 * ETAGES + 1 - i if haut else i) / ETAGES
	var decalage := 1.0 - _courbe(t)
	var elev := 1.0 - _courbe(1.0 - t)
	var quad := _quadrant()
	var points := PackedVector3Array()
	for k in 4:
		var sx := 1.0 if k in [0, 3] else -1.0
		var sz := 1.0 if k in [0, 1] else -1.0
		var debut := 0 if k % 2 == 0 else quad.size() - 1
		var fin := quad.size() if k % 2 == 0 else -1
		var pas := 1 if k % 2 == 0 else -1
		var idx := debut
		while idx != fin:
			if idx == 0 and k in [1, 3]:
				idx += pas
				continue
			var p2: Vector2 = quad[idx][0]
			var n2: Vector2 = quad[idx][1]
			var r: float = VOUTE if haut else quad[idx][2]
			var q := p2 + n2 * (r * decalage)
			var y := HAUTEUR - VOUTE * elev if haut else r * elev
			points.append(Vector3(q.x * sx, y, q.y * sz))
			idx += pas
	return points


static func arc_but(i: int) -> Vector2:
	var angle := PI * 0.5 * i / SEGMENTS_BUT
	return Vector2(POTEAU, BARRE) - Vector2.ONE * ARRONDI_BUT + Vector2.from_angle(angle) * ARRONDI_BUT


static func collisions() -> PackedVector3Array:
	var triangles := PackedVector3Array()
	var bas := anneau(0)
	for i in range(1, 2 * ETAGES + 2):
		var haut := anneau(i)
		if i == ETAGES + 1:
			for j in bas.size():
				if absf(bas[j].x) >= LARGEUR - 0.001 and is_equal_approx(bas[j-1].x, bas[j].x):
					continue
				var a0 := bas[j-1]
				var b0 := bas[j]
				var a1 := haut[j-1]
				var b1 := haut[j]
				if maxf(absf(a0.x), absf(b0.x)) <= POTEAU + 0.001:
					a0.y = BARRE + BARRE_RY
					b0.y = BARRE + BARRE_RY
				# Découpe au bord du poteau pour laisser place au biseau d'entrée de cage.
				if absf(a0.z) >= LONGUEUR - 0.001 and absf(b0.z) >= LONGUEUR - 0.001 and \
						minf(absf(a0.x), absf(b0.x)) <= POTEAU + 0.001 and maxf(absf(a0.x), absf(b0.x)) > POTEAU + 0.001:
					var sx := signf(a0.x + b0.x)
					var sz := signf(a0.z)
					var x_out := maxf(absf(a0.x), absf(b0.x))
					var x_mid := POTEAU + POTEAU_RX
					var y_barre := BARRE + BARRE_RY
					_paroi(triangles, Vector3(sx * (x_mid if (-sz * sx) > 0 else x_out), 0.0, sz * LONGUEUR),
						Vector3(0.0, y_barre, 0.0), Vector3((x_out - x_mid) * (-sz), 0.0, 0.0))
					_paroi(triangles, Vector3(sx * (POTEAU if (-sz * sx) > 0 else x_out), y_barre, sz * LONGUEUR),
						Vector3(0.0, a1.y - y_barre, 0.0), Vector3((x_out - POTEAU) * (-sz), 0.0, 0.0))
					continue
				var pts_a := [a0]
				var pts_b := [b0]
				for yc: float in COUPES_Y:
					if yc > maxf(a0.y, b0.y) + 0.01 and yc < minf(a1.y, b1.y) - 0.01:
						pts_a.append(Vector3(a0.x, yc, a0.z))
						pts_b.append(Vector3(b0.x, yc, b0.z))
				pts_a.append(a1)
				pts_b.append(b1)
				for s in pts_a.size() - 1:
					triangles.append_array([pts_a[s], pts_a[s+1], pts_b[s], pts_b[s], pts_a[s+1], pts_b[s+1]])
		else:
			for j in bas.size():
				var a := bas[j-1]
				var b := bas[j]
				if i <= ETAGES and maxf(absf(a.x), absf(b.x)) <= POTEAU + 0.001:
					continue
				if not a.is_equal_approx(haut[j-1]):
					triangles.append_array([a, haut[j-1], b])
				if not b.is_equal_approx(haut[j]):
					triangles.append_array([b, haut[j-1], haut[j]])
		bas = haut
	# Prolongement discret du dernier pan de rampe latérale derrière le mur vertical
	# pour reproduire le recouvrement des maillages à haute pénétration.
	var z_coin := LONGUEUR - PAN - ((LARGEUR - PAN) - COIN_X0)
	for sx: float in [-1.0, 1.0]:
		var p_bot := Vector3(sx * LARGEUR, RAMPE, -z_coin if sx > 0 else z_coin)
		var p_top := Vector3(sx * (LARGEUR + 0.085), 3.40, -z_coin if sx > 0 else z_coin)
		_paroi(triangles, p_bot, p_top - p_bot, Vector3(0.0, 0.0, 2.0 * z_coin * sx))
	# La surface de jeu se prolonge au fond des cages, avec poteaux et barre biseautés.
	# Le sol est fourni par le plan natif. L'ordre des faces tient compte du repère C++.
	for sens: int in [1, -1]:
		var sz := -float(sens)
		# Plans tangents extérieurs au filet, jusqu'au point le plus profond.
		var z_fond := sz * (LONGUEUR + PROFONDEUR)
		var z_poteau := sz * (LONGUEUR + POTEAU_RZ)
		var z_barre := sz * (LONGUEUR + BARRE_RZ)
		_paroi(triangles, Vector3(sz * POTEAU, 0.0, z_fond), Vector3(0.0, BARRE, 0.0), Vector3(-sz * 2.0 * POTEAU, 0.0, 0.0))
		for sx: float in [-1.0, 1.0]:
			var za := z_poteau if (z_fond - z_poteau) * sx > 0 else z_fond
			var zb := z_fond if (z_fond - z_poteau) * sx > 0 else z_poteau
			_paroi(triangles, Vector3(sx * POTEAU, 0.0, za), Vector3(0.0, BARRE, 0.0), Vector3(0.0, 0.0, zb - za))
			for k in 2:
				var a0 := k * PI * 0.25
				var a1 := (k + 1) * PI * 0.25
				var p_a := Vector3(sx * (POTEAU + POTEAU_RX - POTEAU_RX * sin(a0)), 0.0, sz * (LONGUEUR + POTEAU_RZ - POTEAU_RZ * cos(a0)))
				var p_b := Vector3(sx * (POTEAU + POTEAU_RX - POTEAU_RX * sin(a1)), 0.0, sz * (LONGUEUR + POTEAU_RZ - POTEAU_RZ * cos(a1)))
				if sx * sz > 0:
					_paroi(triangles, p_a, Vector3(0.0, BARRE, 0.0), p_b - p_a)
				else:
					_paroi(triangles, p_b, Vector3(0.0, BARRE, 0.0), p_a - p_b)
		var za_r := minf(z_barre, z_fond)
		var zb_r := maxf(z_barre, z_fond)
		_paroi(triangles, Vector3(-POTEAU, BARRE, za_r), Vector3(0.0, 0.0, zb_r - za_r), Vector3(2.0 * POTEAU, 0.0, 0.0))
		var b_a := Vector3(-POTEAU, BARRE + BARRE_RY, sz * LONGUEUR)
		var b_b := Vector3(-POTEAU, BARRE, z_barre)
		if sz > 0:
			_paroi(triangles, b_a, b_b - b_a, Vector3(2.0 * POTEAU, 0.0, 0.0))
		else:
			_paroi(triangles, b_b, b_a - b_b, Vector3(2.0 * POTEAU, 0.0, 0.0))
	return triangles


# Isoler les congés pour préserver l'ordre de résolution des contacts sur les rampes.
static func arrondis_buts() -> PackedVector3Array:
	var triangles := PackedVector3Array()
	for sz: float in [-1.0, 1.0]:
		var z_fond := sz * (LONGUEUR + DEBUT_FOND)
		for p in interieur_but(true):
			triangles.append(Vector3(-sz*p.x,p.y,sz*(LONGUEUR-p.z)))
		for sx: float in [-1.0, 1.0]:
			# Fermer les angles entre barre et montants et prolonger l'arc dans le filet.
			var coin := Vector3(sx * (POTEAU + POTEAU_RX), BARRE + BARRE_RY, sz * LONGUEUR)
			for i in SEGMENTS_BUT:
				var a := _biseau(i, sx, sz)
				var b := _biseau(i+1, sx, sz)
				var c := Vector3(a[1].x, a[1].y, z_fond)
				var d := Vector3(b[1].x, b[1].y, z_fond)
				# Même diagonale dans les quatre lucarnes, seul l'ordre des sommets change.
				var faces := PackedVector3Array([a[0], coin, b[0], a[0], b[0], a[1], a[1], b[0], b[1],
						a[1], b[1], c, c, b[1], d])
				if sx * sz < 0:
					for j in range(0, faces.size(), 3):
						var tmp := faces[j+1]
						faces[j+1] = faces[j+2]
						faces[j+2] = tmp
				triangles.append_array(faces)
	return triangles


# Coupe longitudinale, du seuil à la barre en suivant le sol, le fond et le toit.
# Aux extrémités, le rayon diminue pour raccorder le demi-cylindre aux lucarnes.
static func profil_fond(s: int, i: int) -> PackedVector3Array:
	var bord := arc_but(i) if i <= SEGMENTS_BUT else Vector2(0, BARRE)
	var x := bord.x * s
	var perte := BARRE - bord.y
	var rayon := RAYON_FOND - perte
	var points := PackedVector3Array()
	for j in RACCORD_SOL:
		var t := float(j) / RACCORD_SOL
		points.append(Vector3(x, perte*smoothstep(0,0.65,t), -DEBUT_FOND*t))
	for j in SEGMENTS_FOND + 1:
		var angle := PI * j / SEGMENTS_FOND
		points.append(Vector3(x, RAYON_FOND-rayon*cos(angle), -DEBUT_FOND-rayon*sin(angle)))
	points.append(Vector3(x, bord.y, 0))
	return points


static func interieur_but(physique := false) -> PackedVector3Array:
	var faces := PackedVector3Array()
	for s: int in [-1,1]:
		var a := profil_fond(s, 0)
		# Joues latérales. Les plans tangents ont déjà leur collision.
		if not physique:
			var centre := Vector3(s*POTEAU, RAYON_FOND, -DEBUT_FOND)
			for j in a.size():
				faces.append_array([centre, a[j-1], a[j]] if s > 0 else [centre, a[j], a[j-1]])
		for i in range(1, SEGMENTS_BUT+2):
			var b := profil_fond(s, i)
			var u := a if s > 0 else b
			var v := b if s > 0 else a
			for j in range(1, a.size()):
				# Le sol plat est un plan natif et la barre a son propre biseau.
				if (physique and j == a.size()-1) or (j <= RACCORD_SOL and i > SEGMENTS_BUT):
					continue
				faces.append_array([u[j-1],v[j-1],u[j],u[j],v[j-1],v[j]])
			a = b
	return faces


static func _biseau(i: int, sx: float, sz: float) -> PackedVector3Array:
	var p := arc_but(i)
	var n := Vector2.from_angle(PI * 0.5 * i / SEGMENTS_BUT)
	var recul := lerpf(POTEAU_RZ, BARRE_RZ, n.y)
	return PackedVector3Array([
		Vector3(sx*(p.x+POTEAU_RX*n.x), p.y+BARRE_RY*n.y, sz*LONGUEUR),
		Vector3(sx*p.x, p.y, sz*(LONGUEUR+recul))])


static func _paroi(t: PackedVector3Array, a: Vector3, u: Vector3, v: Vector3) -> void:
	t.append_array([a, a+u, a+v, a+v, a+u, a+u+v])


static func marge_but(p: Vector3) -> float:
	var q := Vector2(absf(p.x) - POTEAU, p.y - BARRE) + Vector2.ONE * ARRONDI_BUT
	return ARRONDI_BUT - q.max(Vector2.ZERO).length() - minf(maxf(q.x, q.y), 0.0)


static func dans_ouverture(p: Vector3, jeu := 0.0) -> bool:
	return marge_but(p) > jeu


static func dans_cage(p: Vector3, jeu := 0.0) -> bool:
	var profondeur := absf(p.z) - LONGUEUR
	if profondeur <= 0.0 or p.y < jeu:
		return false
	var rayon := Vector2(maxf(0,profondeur-DEBUT_FOND),p.y-RAYON_FOND).length()
	if p.y < RAYON_FOND and profondeur < DEBUT_FOND:
		var facteur := smoothstep(0,DEBUT_FOND*0.65,profondeur)
		var bord := maxf(0,absf(p.x)+jeu-POTEAU+ARRONDI_BUT)
		if bord > ARRONDI_BUT:
			return false
		var perte := ARRONDI_BUT - sqrt(maxf(0,ARRONDI_BUT*ARRONDI_BUT-bord*bord))
		return p.y >= jeu + perte*facteur
	return marge_but(Vector3(p.x, RAYON_FOND + rayon, 0)) >= jeu


## Distance de sécurité pour les placements de jeu libre, y compris au seuil.
static func place_libre(p: Vector3, r: float) -> bool:
	if p.y < r or p.y > HAUTEUR-r:
		return false
	var seuil := LONGUEUR - absf(p.z)
	if seuil < 0:
		return dans_cage(p, r)
	if seuil < r and dans_ouverture(p):
		var marge := marge_but(p)
		return Vector2(marge,seuil).length() >= r
	var coupe := _coupe(p)
	var distance := coupe.x
	if distance < r:
		return false
	var courbe := coupe.y
	if p.y > HAUTEUR-VOUTE:
		courbe = VOUTE
		p.y = HAUTEUR-p.y
	return maxf(p.y,distance) >= courbe or Vector2(courbe-distance,courbe-p.y).length() <= courbe-r
