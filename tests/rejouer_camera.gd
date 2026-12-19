extends SceneTree
## Mesure la caméra du jeu sur les états d'un replay solo converti par trajet_camera.py.
## Arguments : fichier JSON, sortie CSV, début et durée (secondes), fréquence.
var lignes: Array
var index := 0


func _initialize() -> void:
	_rejouer.call_deferred()


func _vecteur(ligne: Array, col: int) -> Vector3:
	return Vector3(-ligne[col], ligne[col+2], -ligne[col+1])


func _pose(ligne: Array, i: int) -> Transform3D:
	var q := Quaternion(ligne[i+6],ligne[i+7],ligne[i+8],ligne[i+9]).normalized()
	var nez := q * Vector3.RIGHT
	var haut := q * Vector3.BACK
	return Transform3D(Basis.looking_at(Vector3(-nez.x,nez.z,-nez.y),Vector3(-haut.x,haut.z,-haut.y)),
			_vecteur(ligne,i))


func _rejouer() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 5:
		push_error("Arguments attendus : trajet.json mesures.csv début durée fréquence")
		quit(1)
		return
	lignes = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var debut := float(args[2])
	var hz := int(args[4])
	var sortie := FileAccess.open(args[1],FileAccess.WRITE)
	if lignes.size() < 2 or not sortie or hz <= 0 or debut < 0:
		quit(1)
		return
	sortie.store_line("temps,auto_x,auto_y,balle_x,balle_y,angle,cap,distance,vitesse,hauteur,suivi,roulis")
	root.get_node("Jeu").commandes_simulees = true
	change_scene_to_file("res://arene/arene.tscn")
	await scene_changed
	var a := current_scene
	a.jeu_libre()
	a.set_process(false)
	a.reglages.appliquer_prereglage_camera("auteur")
	var cam: Camera3D = a.camera
	var taille := root.get_visible_rect().size
	var sim: RefCounted = a.sim
	var dt := 1.0/hz
	var prelude := mini(hz*2, floori(debut*hz))
	for image in range(-prelude,roundi(float(args[3])*hz)):
		var temps := debut + image*dt
		while index+1 < lignes.size() and lignes[index+1][0] <= temps:
			index += 1
		if index+1 == lignes.size():
			break
		var l: Array = lignes[index]
		var r: Array = lignes[index+1]
		var u := clampf((temps-l[0])/(r[0]-l[0]),0.0,1.0)
		var coupure := _vecteur(l,1).distance_to(_vecteur(r,1)) > 4
		if coupure:
			u = 0.0
		var auto := _pose(l,1).interpolate_with(_pose(r,1),u)
		var balle := _pose(l,11).interpolate_with(_pose(r,11),u)
		var saut := image == -prelude or auto.origin.distance_to(sim.position)>4.0
		sim.position = auto.origin
		sim.axes = auto.basis
		sim.vitesse = _vecteur(l,4).lerp(_vecteur(r,4),u)
		sim.ballon = balle.origin
		sim.rotation_ballon = balle.basis
		sim.tir = _vecteur(l,14).lerp(_vecteur(r,14),u)
		sim.au_sol = sim.position.y < 0.23 or (absf(auto.basis.y.y)<0.3 and
				(absf(sim.position.x)>40.6 or absf(sim.position.z)>50.9 or
				absf(sim.position.x)+absf(sim.position.z)>80.2))
		sim.turbo = l[22]
		sim.flip = l[23]
		sim.supersonique = sim.vitesse.length() >= 22.0
		a.suivi = l[21]
		a._temps = temps
		if saut:
			a.decor.reinitialiser_effets()
		a._afficher(0.0 if saut else dt)
		if image < 0:
			continue
		var v := cam.unproject_position(a.decor.auto.position)/taille
		var b := cam.unproject_position(sim.ballon)/taille
		sortie.store_line("%.5f,%.5f,%.5f,%.5f,%.5f,%.4f,%.4f,%.4f,%.3f,%.3f,%d,%.5f" % [
				temps,v.x,v.y,b.x,b.y,cam.rotation.x,cam.rotation.y,cam.position.distance_to(sim.position),
				sim.vitesse.length(),sim.position.y,int(a.suivi),cam.rotation.z])
		if DisplayServer.get_name() != "headless":
			await process_frame
	sortie.close()
	a.queue_free()
	await create_timer(0.5).timeout
	quit()
