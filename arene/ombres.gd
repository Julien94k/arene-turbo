extends Node
## Le stade et le soleil ne bougent pas : leurs ombres sont calculées une fois au chargement.
## Une vue depuis le soleil donne la profondeur du décor, puis une vue de dessus l'ombre du sol.
## La voiture garde une ombre en direct (decor.gd) et celle du ballon est calculée dans les shaders.
const VERS_SOLEIL := Vector3(0.56779, 0.76701, -0.29884)
const COTE := 4096
const ETENDUE_SOL := Vector2(84, 120)

var materiaux: Array[ShaderMaterial] = []
var pretes := false
var _vers := Transform3D.IDENTITY


func preparer(decor_fixe: MeshInstance3D, arbres: MultiMeshInstance3D, feuilles: Texture2D) -> void:
	if DisplayServer.get_name() == "headless":
		return
	# Cadrer le terrain, les tribunes et les mâts, pas la prairie.
	var axes := Basis.looking_at(-VERS_SOLEIL)
	var boite := AABB()
	for i in 8:
		var coin := Vector3(58.0 if i & 1 else -58.0, 24.0 if i & 2 else 0.0, 66.0 if i & 4 else -66.0)
		var p := axes.inverse() * coin
		boite = AABB(p, Vector3.ZERO) if i == 0 else boite.expand(p)
	var portee := boite.size.z + 60.0
	var vue := SubViewport.new()
	vue.own_world_3d = true
	vue.use_hdr_2d = true
	vue.size = Vector2i(COTE, roundi(COTE * boite.size.y / boite.size.x))
	vue.render_target_update_mode = SubViewport.UPDATE_ONCE
	var oeil := Camera3D.new()
	oeil.projection = Camera3D.PROJECTION_ORTHOGONAL
	oeil.keep_aspect = Camera3D.KEEP_WIDTH
	oeil.size = boite.size.x
	oeil.near = 0.1
	oeil.far = portee
	var milieu := boite.get_center()
	oeil.transform = Transform3D(axes, axes * Vector3(milieu.x, milieu.y, boite.end.z + 50.0))
	vue.add_child(oeil)
	_vers = Transform3D(Basis.from_scale(Vector3(1.0/boite.size.x, -1.0/boite.size.y, -1.0/portee)), Vector3(0.5, 0.5, 0.0)) * oeil.transform.affine_inverse()
	var fond := WorldEnvironment.new()
	fond.environment = Environment.new()
	fond.environment.background_mode = Environment.BG_COLOR
	fond.environment.background_color = Color(0.95, 0.95, 0.95)
	vue.add_child(fond)
	for objet: GeometryInstance3D in [decor_fixe, arbres]:
		var copie: GeometryInstance3D = MeshInstance3D.new() if objet is MeshInstance3D else MultiMeshInstance3D.new()
		if objet is MeshInstance3D:
			(copie as MeshInstance3D).mesh = (objet as MeshInstance3D).mesh
		else:
			(copie as MultiMeshInstance3D).multimesh = (objet as MultiMeshInstance3D).multimesh
			copie.custom_aabb = objet.custom_aabb
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://arene/cuisson.gdshader")
		mat.set_shader_parameter("vers_soleil", _vers)
		mat.set_shader_parameter("arbres", objet is MultiMeshInstance3D)
		mat.set_shader_parameter("feuilles", feuilles)
		copie.material_override = mat
		vue.add_child(copie)
	add_child(vue)
	var dessus := SubViewport.new()
	dessus.disable_3d = true
	dessus.size = Vector2i(roundi(COTE * ETENDUE_SOL.x / ETENDUE_SOL.y), COTE)
	dessus.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var page := ColorRect.new()
	page.size = dessus.size
	var masque := ShaderMaterial.new()
	masque.shader = preload("res://arene/masque_sol.gdshader")
	masque.set_shader_parameter("profondeur", vue.get_texture())
	masque.set_shader_parameter("vers_soleil", _vers)
	masque.set_shader_parameter("etendue", ETENDUE_SOL)
	page.material = masque
	dessus.add_child(page)
	add_child(dessus)
	await RenderingServer.frame_post_draw
	if not is_inside_tree():
		return
	dessus.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	if not is_inside_tree():
		return
	# Garder de simples images et rendre la mémoire des deux vues.
	var image := vue.get_texture().get_image()
	image.convert(Image.FORMAT_RGH)
	var profondeur := ImageTexture.create_from_image(image)
	image = dessus.get_texture().get_image()
	image.convert(Image.FORMAT_R8)
	image.generate_mipmaps()
	var sol := ImageTexture.create_from_image(image)
	vue.queue_free()
	dessus.queue_free()
	for mat in materiaux:
		mat.set_shader_parameter("profondeur", profondeur)
		mat.set_shader_parameter("vers_soleil", _vers)
		mat.set_shader_parameter("ombres_sol", sol)
		mat.set_shader_parameter("ombres_pretes", true)
	pretes = true


func suivre_ballon(centre: Vector3) -> void:
	for mat in materiaux:
		mat.set_shader_parameter("balle_soleil", centre)
