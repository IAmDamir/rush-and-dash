class_name Teamwork
extends RefCounted
## Orders ships give each other. Which ships help each other is listed in Encounters.TEAMWORK; the
## ships' own scripts act on it from threat level II on.

const FROM_THREAT := 1        ## 0-based


static func is_on() -> bool:
	return Game.threat >= FROM_THREAT


## Counts how often ships help each other, for automated playtests.
static func note(what: String) -> void:
	var player := Game.player as Player
	if is_instance_valid(player):
		var team: Dictionary = player.stats.get_or_add("team", {})
		team[what] = int(team.get(what, 0)) + 1


## `caller` orders up to `count` of the nearest drones around `at` to dive at the player.
static func call_drones(caller: Enemy, at: Vector3, reach: float, count: int, wait: float, gap: float, color: Color) -> void:
	var near: Array[Drone] = []
	for n in caller.get_tree().get_nodes_in_group("drones"):
		var d := n as Drone
		if d != null and not d.is_dead and d.global_position.distance_to(at) < reach:
			near.append(d)
	near.sort_custom(func(a: Drone, b: Drone) -> bool:
		return a.global_position.distance_squared_to(at) < b.global_position.distance_squared_to(at))
	for i in mini(count, near.size()):
		near[i].rally(wait + gap * i)
		Fx.beam(caller, caller.global_position, near[i].global_position, color, 0.3)
