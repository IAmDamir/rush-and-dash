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


## Override for a boss that is taken apart: the share of hull left in every part, grouped by
## stage. The HUD then shows one block per part instead of one long bar.
func bar_parts() -> Array:
	return []


func bar_stage() -> int:
	return 0


## Weak points that rolled fire can burn, whatever the player is doing.
func burnable_points() -> Array[int]:
	return exposed_points()


## Fire the player rolled out of a vent reached weak point `i`.
func burn_point(_i: int, amount: float) -> void:
	take_damage(amount, &"vent")


func can_fall() -> bool:
	return false
