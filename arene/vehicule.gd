extends Node3D
## Voiture d'un bot : copie de la Fennec du joueur, roues animées et sillage à la couleur de l'équipe.
const Sillage := preload("res://arene/sillage.gd")
const CENTRE_CAISSE := Vector3(0, 0.20754988, -0.1387566)
const RAYONS := [0.122, 0.137]
const TUYERES: Array[Vector3] = [Vector3(-0.203, -0.103, 0.705), Vector3(0.203, -0.103, 0.705)]

var sillage := Sillage.new()
var _roues: Array[Node3D] = []
var _arriere: Array[Node3D] = []
var _angles := Vector2.ZERO


func installer(modele: Node3D, laque: Material, couleur: Color) -> void:
	var copie := modele.duplicate() as Node3D
	add_child(copie)
	(copie.find_child("Carrosserie", true, false) as MeshInstance3D).material_override = laque
	for nom: String in ["Roue_AV_G", "Roue_AV_D", "Roue_AR_G", "Roue_AR_D"]:
		_roues.append(copie.find_child(nom, true, false))
	_arriere = _roues.slice(2)
	sillage.flamme = couleur
	sillage.filet = couleur.lerp(Color.WHITE, 0.15)
	sillage._prechauffe = 0
	sillage.top_level = true # dessiné dans le repère du terrain
	add_child(sillage)


func placer(v: RefCounted, fraction: float, temps: float, delta: float) -> void:
	if v.demolie:
		if visible:
			sillage.effacer()
		visible = false
		return
	visible = true
	var pose: Transform3D = v.pose_prec.interpolate_with(Transform3D(v.axes, v.position), fraction)
	transform = pose.translated_local(CENTRE_CAISSE)
	var parcours: float = -v.vitesse.dot(pose.basis.z) * delta
	for i in 2:
		_angles[i] = wrapf(_angles[i] - parcours / RAYONS[i], -PI, PI)
	for roue in _roues:
		var avant := roue.position.z < 0
		roue.rotation = Vector3(_angles[0 if avant else 1], -v.volant * 0.42 if avant else 0.0, 0)
	if v.depart != &"":
		sillage.propulser(v.depart)
		v.depart = &""
	sillage.intervalle = Sillage.INTERVALLE * (1.2 + position.distance_to(get_viewport().get_camera_3d().position) / 25.0)
	sillage.actualiser(v, transform, TUYERES, _arriere, temps, delta, 0.0, Vector3.ZERO)
