class_name DroneBay
extends PlayerPart
## Crossfire upgrade: every thrust leaves a drone where it started. A dash calls all of them to
## where it lands, and they cut through everything on their way.

const TIME := 0.24             ## seconds a drone needs, wherever it stands

var drones: Array[Wingman] = []


## Two more drones for every level.
func add_pair() -> void:
	for side: float in [-1.0, 1.0]:
		var w := Wingman.new()
		w.player = player
		w.side = side
		w.rank = drones.size() / 2
		drones.append(w)
		get_tree().current_scene.add_child(w)
		w.global_position = player.global_position
		w.reset_physics_interpolation()


func placed() -> int:
	return drones.filter(func(w: Wingman) -> bool: return w.is_placed()).size()


## The next drone stays here. With none left at the ship, the one that has waited longest moves.
func thrust_started() -> void:
	var pick: Wingman = null
	for w in drones:
		if not w.is_placed():
			pick = w
			break
		if pick == null or w.placed_at < pick.placed_at:
			pick = w
	if pick != null:
		pick.place(player.global_position)


func dash_started() -> void:
	var goal := player.global_position + player.dash.direction * player.strength.reach()
	for w in drones:
		if w.is_placed():
			w.strike(goal, TIME)
