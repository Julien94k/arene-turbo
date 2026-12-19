extends Node
## Réglages communs : taille de base de l'écran et actions des menus.

## Taille logique (project.godot), agrandie à celle de la fenêtre.
const ECRAN := Vector2(576, 324)

## Vrai pendant les captures : les vraies touches et la sauvegarde sont ignorées.
var commandes_simulees := false


func _ready() -> void:
	# Les menus utilisent les actions ui_* : on y ajoute ZQSD, E et le bouton A de la manette.
	for lien: Array in [["ui_up", KEY_W], ["ui_down", KEY_S], ["ui_left", KEY_A], ["ui_right", KEY_D], ["ui_accept", KEY_E]]:
		var touche := InputEventKey.new()
		touche.physical_keycode = lien[1]
		InputMap.action_add_event(lien[0], touche)
	var bouton := InputEventJoypadButton.new()
	bouton.button_index = JOY_BUTTON_A
	InputMap.action_add_event("ui_accept", bouton)
