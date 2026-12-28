class_name Boss
extends Enemy
## What every boss shares: a health bar in the HUD with one line that says what to do.

## Health, phase or state changed (for the HUD).
signal status_changed
## A short message for the player, e.g. what a new phase does.
signal announced(text: String)


func _ready() -> void:
	super._ready()
	add_to_group("boss")


## Override: what is going on and what to do about it.
func status_text() -> String:
	return ""


func can_fall() -> bool:
	return false
