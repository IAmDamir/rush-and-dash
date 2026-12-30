class_name Boss
extends Enemy
## What every boss shares: a health bar in the HUD with one line that says what to do, and weak
## points. A dash hits those instead of the hull.

## Health, phase or state changed (for the HUD).
signal status_changed
## A short message for the player, e.g. what a new phase does.
signal announced(text: String)


static func all(from: Node) -> Array[Boss]:
	var out: Array[Boss] = []
	out.assign(from.get_tree().get_nodes_in_group("boss"))
	return out


func _ready() -> void:
	super._ready()
	add_to_group("boss")


func can_fall() -> bool:
	return false


# --- For the HUD ------------------------------------------------------------------------------

## Override: what is going on and what to do about it.
func status_text() -> String:
	return ""


## Override for a boss that is taken apart: the share of hull left in every part, grouped by
## stage. The HUD then shows one block per part instead of one long bar.
func bar_parts() -> Array:
	return []


func bar_stage() -> int:
	return 0


## Override: for every part of its stage, whether a dash can still hit it in this opening.
func bar_targets() -> Array[bool]:
	return []


## Override: true while its parts can be torn off.
func is_open() -> bool:
	return false


## Override: how close everything but the dash is to making it buckle, 0 to 1.
func bar_strain() -> float:
	return 0.0


# --- Weak points --------------------------------------------------------------------------------

## Indexes that can be damaged right now.
func exposed_points() -> Array[int]:
	return []


## The ones the dash in progress can hit.
func dash_points(_player: Player) -> Array[int]:
	return exposed_points()


func point_position(_i: int) -> Vector3:
	return global_position


func point_radius(_i: int) -> float:
	return 1.0


## Damage multiplier for a dash landing on a weak point right now.
func point_bonus(_i: int) -> float:
	return 1.0


## Override: the most a hit on weak point `_i` can take off right now.
func most_damage(_i: int) -> float:
	return INF


## The player starts a dash.
func on_dash_start(_player: Player) -> void:
	pass


## Override: true if a dash along `dir` that reaches point `i` is stopped there. `lateral` is how
## far off the dash's center line the point lies.
func guards_point(_i: int, _dir: Vector3, _lateral: float) -> bool:
	return false


## Override: what happens to a player whose dash was stopped by a guarded point.
func on_guarded(_player: Player, _dir: Vector3) -> void:
	pass


## The player's dash cut weak point `i`. Returns true if that destroyed it.
func hit_point(_i: int, _amount: float) -> bool:
	return false


## Override: the player's dash has just hit weak point `_i`, after hit_point().
func on_dash_hit(_i: int, _perfect: bool, _player: Player) -> void:
	pass


## Weak points that rolled fire can burn, whatever the player is doing.
func burnable_points() -> Array[int]:
	return exposed_points()


## Fire the player rolled out of a vent reached weak point `i`.
func burn_point(_i: int, amount: float) -> void:
	take_damage(amount, &"vent")


func chain_worth() -> float:
	return 2.0
