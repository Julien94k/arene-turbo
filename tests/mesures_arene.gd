extends SceneTree
## Une seconde en boucle ouverte par voiture et par départ. Aucune correction en cours de trajet.
const Sim := preload("res://arene/simulation.gd")


func _initialize() -> void:
	var sim := Sim.new()
	if not sim.disponible():
		quit(1)
		return
	var donnees: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	var essais: Array = donnees.voitures
	var total := 0
	var valides := 0
	var flips := 0
	var valides_flip := 0
	var pire := Vector3.ZERO
	var pires_axes := Vector2.ZERO
	for essai in essais:
		sim.replacer(_v(essai[0],0),essai[1])
		var tenu: bool = essai[3]
		for ligne in essai[2]:
			var saut: bool = ligne[5] > 0
			sim.avancer(ligne[0],ligne[1],ligne[2],ligne[4],saut and not tenu,saut,
				ligne[6] > 0,ligne[7] > 0,ligne[3])
			tenu = saut
			var ecart := Vector3(sim.position.distance_to(_v(ligne,8)),
				sim.vitesse.distance_to(_v(ligne,11)),sim.rotation.distance_to(_v(ligne,14)))
			var axes := Vector2((-sim.axes.z).distance_to(_v(ligne,17)),sim.axes.y.distance_to(_v(ligne,20)))
			pire = pire.max(ecart)
			pires_axes = pires_axes.max(axes)
			total += 1
			var ok := ecart.x <= 0.02 and ecart.y <= 0.03 and ecart.z <= 0.05 and axes[axes.max_axis_index()] <= 0.05
			valides += int(ok)
			if sim.flip:
				flips += 1
				valides_flip += int(ok)
	print("Départs ", essais.size(), " | conformes ", valides, "/", total,
		" | en flip ", valides_flip, "/", flips, " | maxima (m, m/s, rad/s) ", pire, " | axes ", pires_axes)
	var ok_ballon := _ballons(sim, donnees.ballons)
	quit(0 if total > 0 and valides >= total*0.99 and flips > 0 and valides_flip >= flips*0.99 and ok_ballon else 1)


func _ballons(sim: Sim, cas: Array) -> bool:
	var scores := {}
	var ok := true
	for cas_test in cas:
		var type: String = cas_test[0]
		var b: Array = cas_test[1]
		if not scores.has(type):
			scores[type] = Vector2i.ZERO
		# Stationner à l'opposé du milieu de la trajectoire pour exclure
		# toute interaction avec la voiture pendant les deux demi-secondes.
		var origine := _v(b[0],0)
		var milieu := _v(b[60],0)
		var parking := Vector3(-30 if milieu.x > 0 else 30,0.17,-44 if milieu.z > 0 else 44)
		sim.replacer(parking)
		sim._moteur.lancer(origine, _v(b[0],3), _v(b[0],6))
		for i in range(1, b.size()):
			sim.avancer(0,0,0,0,false,false,false,false)
			var passe := sim.ballon.distance_to(_v(b[i],0)) <= 0.02 and sim.tir.distance_to(_v(b[i],3)) <= 0.03 and sim.effet.distance_to(_v(b[i],6)) <= 0.05
			scores[type] += Vector2i(int(passe),1)
	for type in scores:
		print("Ballon ",type," ",scores[type].x,"/",scores[type].y)
		ok = ok and scores[type].x >= scores[type].y * 0.99
	return ok and scores.size() == 3


func _v(ligne: Array, i: int) -> Vector3:
	return Vector3(ligne[i], ligne[i+1], ligne[i+2])
