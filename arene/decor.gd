extends Node3D
## Ciel, lumière, ballon et voiture. Le stade est construit par parc.gd.
const Sim := preload("res://arene/simulation.gd")
const PANORAMA := preload("res://arene/parc/panorama.jpg")
# Rayons des roues avant et arrière, puis sorties du turbo dans le repère de la boîte.
const ROUES := [0.122, 0.137]
const Garage := preload("res://arene/garage.gd")
const Vehicule := preload("res://arene/vehicule.gd")
const COULEURS: Array[Color] = [Color("2f9bff"), Color("ff7a1c")] # bleus, oranges
const LAQUES: Array[Color] = [Color("0f55d6"), Color("e8560a")]
const TUYERES: Array[Vector3] = [Vector3(-0.127, -0.112, 0.725), Vector3(0.127, -0.112, 0.725)]

var auto := Node3D.new()
var balle := MeshInstance3D.new()
var parc := preload("res://arene/parc.gd").new()
var spheres: Dictionary:
	get: return parc.spheres
var roues: Array[Node3D] = []
var _roues_arriere: Array[Node3D] = []
var _sillage := preload("res://arene/sillage.gd").new()
var _angles := Vector2.ZERO
var bots: Array[Node3D] = []
var _laques := {}
var _laque_joueur: ShaderMaterial
var _turbo := 0


func _ready() -> void:
	var monde := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	var ciel := ShaderMaterial.new()
	ciel.shader = preload("res://arene/ciel.gdshader")
	ciel.set_shader_parameter("panorama", PANORAMA)
	env.sky.sky_material = ciel
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("a9c8e8")
	env.ambient_light_energy = 0.36
	monde.environment = env
	add_child(monde)
	# Soleil devant et à droite depuis le but bleu, comme l'ombre de la voiture à l'engagement.
	var soleil := DirectionalLight3D.new()
	soleil.basis = Basis.looking_at(Vector3(-0.57, -0.77, 0.30))
	soleil.light_color = Color("fff0d0")
	soleil.light_energy = 1.02
	soleil.shadow_enabled = true
	# Seules la voiture et les sphères passent ici ; le stade est dans ombres.gd.
	soleil.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	soleil.directional_shadow_max_distance = 36.0
	soleil.directional_shadow_split_1 = 0.2
	soleil.directional_shadow_fade_start = 0.95
	# En dessous, l'ombre de la caisse sur elle-même trame les peintures claires.
	soleil.shadow_bias = 0.06
	soleil.shadow_normal_bias = 1.4
	soleil.shadow_opacity = 0.96
	add_child(soleil)
	add_child(parc)
	_voiture()
	_sillage.vent_autour = true
	add_child(_sillage)
	var sphere := SphereMesh.new()
	sphere.radial_segments = 96
	sphere.rings = 48
	sphere.radius = Sim.RAYON
	sphere.height = Sim.RAYON * 2
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://arene/ballon.gdshader")
	sphere.material = mat
	balle.mesh = sphere
	balle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF # calculée dans soleil.gdshaderinc
	parc.ombres.materiaux.append(mat)
	add_child(balle)


func installer_dalles(points: PackedVector3Array) -> void:
	parc.installer_dalles(points)


func _voiture() -> void:
	add_child(auto)
	var modele: Node3D = preload("res://arene/fennec.glb").instantiate()
	auto.add_child(modele)
	for nom: String in ["Carrosserie", "Vitres"]:
		var laque := ShaderMaterial.new()
		laque.shader = preload("res://arene/peinture.gdshader")
		laque.set_shader_parameter("panorama", PANORAMA)
		laque.set_shader_parameter("est_vitre", nom == "Vitres")
		if nom == "Carrosserie":
			_laque_joueur = laque
		(modele.find_child(nom, true, false) as MeshInstance3D).material_override = laque
		parc.ombres.materiaux.append(laque)
	_fondre(modele)
	for nom: String in ["Roue_AV_G", "Roue_AV_D", "Roue_AR_G", "Roue_AR_D"]:
		roues.append(modele.find_child(nom, true, false))
	_roues_arriere = roues.slice(2)
	# La caisse est une coque ouverte dessous : ses deux faces portent l'ombre.
	for piece: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED


## Réunit les petites pièces en un maillage, et chaque roue en un autre : un dessin par objet.
func _fondre(modele: Node3D) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://arene/piece.gdshader")
	mat.set_shader_parameter("panorama", PANORAMA)
	parc.ombres.materiaux.append(mat)
	var caisse := SurfaceTool.new()
	caisse.begin(Mesh.PRIMITIVE_TRIANGLES)
	for piece: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		if piece.name in ["Carrosserie", "Vitres"]:
			continue
		var roue := piece.name.begins_with("Roue")
		var lot := caisse
		if roue:
			lot = SurfaceTool.new()
			lot.begin(Mesh.PRIMITIVE_TRIANGLES)
		var pose := Transform3D.IDENTITY if roue else modele.global_transform.affine_inverse() * piece.global_transform
		for i in piece.mesh.get_surface_count():
			var d: BaseMaterial3D = piece.mesh.surface_get_material(i)
			var lueur := d.emission.r / d.albedo_color.r if d.emission_enabled else 0.0
			var t := piece.mesh.surface_get_arrays(i)
			var rangs: PackedInt32Array = t[Mesh.ARRAY_INDEX]
			lot.set_color(Color(d.albedo_color, d.metallic))
			lot.set_uv(Vector2(d.roughness, lueur))
			for k in rangs:
				lot.set_normal((pose.basis * t[Mesh.ARRAY_NORMAL][k]).normalized())
				lot.add_vertex(pose * t[Mesh.ARRAY_VERTEX][k])
		if roue:
			lot.index()
			piece.mesh = lot.commit()
			piece.material_override = mat
		else:
			piece.get_parent().remove_child(piece)
			piece.queue_free()
	var reste := MeshInstance3D.new()
	reste.name = "Pieces"
	caisse.index()
	reste.mesh = caisse.commit()
	reste.material_override = mat
	modele.add_child(reste)


## Peinture, sticker et turbo choisis au garage (voir garage.gd).
func habiller(perso: Dictionary) -> void:
	_laque_joueur.set_shader_parameter("sticker_id", int(perso["sticker"]))
	_laque_joueur.set_shader_parameter("principal", Color(perso["principal"]))
	_laque_joueur.set_shader_parameter("accent", Color(perso["accent"]))
	_turbo = int(perso["turbo"])
	_teindre_turbo(0.0)


func _teindre_turbo(temps: float) -> void:
	var c := Garage.couleur_turbo(_turbo, temps)
	_sillage.flamme = c
	_sillage.filet = _sillage.FILET if _turbo == 0 else c.lerp(Color.WHITE, 0.15)
	var sol := c.srgb_to_linear()
	parc.piste.set_shader_parameter("couleur_turbo", Vector3(0.12, 0.80, 0.55) if _turbo == 0 else Vector3(sol.r, sol.g, sol.b) * 0.8)


## Au garage, les flammes sortent de la voiture arrêtée.
func demontrer_turbo(sim: RefCounted, actif: bool) -> void:
	sim.turbo = actif
	_sillage.tirage = 3.2 if actif else 0.0


func reinitialiser_effets() -> void:
	_sillage.effacer()
	_angles = Vector2.ZERO


## Une Fennec par bot, aux couleurs de son équipe. Les maillages sont partagés avec celle du joueur.
func installer_bots(voitures: Array) -> void:
	for bot in bots:
		bot.queue_free()
	bots.clear()
	for v in voitures:
		var bot := Vehicule.new()
		add_child(bot)
		bot.installer(auto.get_child(0), _laque(v.equipe), COULEURS[v.equipe])
		bots.append(bot)


func _laque(camp: int) -> ShaderMaterial:
	if not _laques.has(camp):
		var modele := (auto.get_child(0).find_child("Carrosserie", true, false) as MeshInstance3D).material_override
		_laques[camp] = modele.duplicate()
		_laques[camp].set_shader_parameter("equipe", LAQUES[camp])
		parc.ombres.materiaux.append(_laques[camp])
	return _laques[camp]


func placer_bots(voitures: Array, fraction: float, temps: float, delta: float) -> void:
	var ombres := PackedVector4Array()
	for i in mini(bots.size(), voitures.size()):
		var v: RefCounted = voitures[i]
		if v.demolie and bots[i].visible:
			_sillage.exploser(bots[i].position, COULEURS[v.equipe], 0.45)
		bots[i].placer(v, fraction, temps, delta)
		var b := bots[i].global_transform
		ombres.append(Vector4(b.origin.x, b.origin.z, b.origin.y if bots[i].visible else 99.0, atan2(b.basis.z.x, b.basis.z.z)))
	parc.piste.set_shader_parameter("nombre_bots", ombres.size())
	if not ombres.is_empty():
		ombres.resize(5)
		parc.piste.set_shader_parameter("bots", ombres)


func placer(sim: Sim, voiture: Transform3D, ballon: Transform3D, temps: float, volant: float,
		delta: float, passage: float) -> void:
	auto.transform = voiture.translated_local(Sim.CENTRE_CAISSE)
	# Un mur ne peut cacher la voiture que si l'œil est sorti de l'enceinte
	# ou si le segment de visée traverse le seuil d'une cage.
	var oeil := get_viewport().get_camera_3d().position
	var seuil := (absf(oeil.z) >= Sim.LONGUEUR) != (absf(auto.position.z) >= Sim.LONGUEUR)
	var proche := absf(oeil.x) > Sim.LARGEUR-Sim.Terrain.VOUTE or absf(oeil.z) > Sim.LONGUEUR-Sim.Terrain.VOUTE
	proche = proche or absf(oeil.x)+absf(oeil.z) > Sim.Terrain.DIAGONALE-8.0
	var masquer := seuil or (proche and not Sim.Terrain.place_libre(oeil, 0.06))
	parc.masquer(masquer, auto.position, ballon.origin)
	balle.transform = ballon
	parc.ombres.suivre_ballon(ballon.origin)
	parc.dalles.set_shader_parameter("delais", sim.delais)
	parc.halo.set_shader_parameter("delais", sim.delais)
	for i: int in spheres:
		var sphere: MeshInstance3D = spheres[i]
		sphere.visible = sim.delais[i] == 0.0
		sphere.position.y = sim.dalles[i].y + 0.045*sin(temps*3.2+i)
		sphere.rotation.y = temps*1.7 + i
	var parcours := -sim.vitesse.dot(voiture.basis.z) * delta
	for i in 2:
		_angles[i] = wrapf(_angles[i] - parcours / ROUES[i], -PI, PI)
	for roue in roues:
		var avant := roue.position.z < 0
		roue.rotation = Vector3(_angles[0 if avant else 1], -volant * 0.42 if avant else 0.0, 0)
	if Garage.TURBOS[_turbo][1] == "":
		_teindre_turbo(temps)
	_sillage.actualiser(sim, auto.transform, TUYERES, _roues_arriere, temps, delta, passage, balle.position)
	balle.mesh.material.set_shader_parameter("eclat", _sillage.eclat)
	parc.piste.set_shader_parameter("axe_auto", Vector2(voiture.basis.z.x, voiture.basis.z.z))
	parc.piste.set_shader_parameter("turbo", 1.0 if sim.turbo else 0.0)
	for cle in ["auto", "balle"]:
		var p := auto.position if cle == "auto" else balle.position
		parc.piste.set_shader_parameter(cle + "_xz", Vector2(p.x, p.z))
		parc.piste.set_shader_parameter("hauteur_" + cle, p.y)
