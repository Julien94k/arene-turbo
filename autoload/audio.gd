extends Node
## Sons des menus et du match (audio/). Ceux de la voiture et du ballon sont dans arene/bruitage.gd.
const DOSSIER := "res://audio/"
const VOIX := 8

var _lecteurs: Array[AudioStreamPlayer] = []
var _suivant := 0
var _derniers := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in VOIX:
		var p := AudioStreamPlayer.new()
		p.bus = &"SFX"
		add_child(p)
		_lecteurs.append(p)


## variation : écart de hauteur tiré au hasard. intervalle_ms : durée minimale entre deux lectures du même son.
func jouer(nom: String, db := 0.0, variation := 0.0, intervalle_ms := 0) -> void:
	var maintenant := Time.get_ticks_msec()
	if maintenant - int(_derniers.get(nom, -intervalle_ms)) < intervalle_ms:
		return
	_derniers[nom] = maintenant
	var p := _lecteurs[_suivant]
	_suivant = (_suivant + 1) % VOIX
	p.stream = load(DOSSIER + nom + ".wav")
	p.volume_db = db
	p.pitch_scale = 1.0 + randf_range(-variation, variation)
	p.play()


func ui_survol() -> void:
	jouer("ui_survol", -13.0, 0.04, 45)


func ui_valider() -> void:
	jouer("ui_valider", -7.0, 0.03, 50)


func ui_retour() -> void:
	jouer("ui_retour", -8.0, 0.03, 50)
