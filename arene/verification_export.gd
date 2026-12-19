extends RefCounted
## Contrôle du paquet final, y compris les ressources chargées à la demande.
## Arene-Turbo.exe --headless -- --test-export
static func verifier(scene: Node) -> void:
	var arbre := scene.get_tree()
	scene.reglages.persister = false
	if not scene.accueil.actif:
		arbre.quit(2)
		return
	scene.jeu_libre()
	await arbre.create_timer(0.3).timeout
	if scene.pause or not scene.son.moteur.playing:
		arbre.quit(3)
		return
	scene.reglages.divers.merge({"format": 3.0, "niveau_bots": 23.0}, true)
	scene.lancer_match()
	if not scene.partie or scene.decor.bots.size() != 5:
		arbre.quit(4)
		return
	# Attendre un engagement réel même si la compilation des shaders ralentit le démarrage.
	var limite := Time.get_ticks_msec() + 20000
	while scene.partie.phase == &"decompte" and Time.get_ticks_msec() < limite:
		await arbre.process_frame
	if scene.partie.phase != &"jeu":
		arbre.quit(5)
		return
	await arbre.create_timer(1.0).timeout
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		arbre.root.get_texture().get_image().save_png("user://match-export.png")
	scene.ouvrir_accueil()
	await arbre.create_timer(0.4).timeout
	print("Export OK - accueil, jeu libre, match 3v3, retour au menu")
	arbre.quit(0)
