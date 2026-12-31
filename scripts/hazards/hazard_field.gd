class_name HazardField
extends Node
## Puts the traps of a fight in place and takes them away. Rocks and the hazard of the sector stay for
## the whole fight, storms change with every wave.

const ROCK_SCENE: PackedScene = preload("res://scenes/hazards/floating_rock.tscn")
const STORM_SCENE: PackedScene = preload("res://scenes/hazards/storm_cell.tscn")
const CLEAR_OF_PLAYER := 8.0
const VENTS := 5
const WEBS := 3


var _is_fresh: bool = true     ## no wave has begun yet


## The first wave finds its rocks in place. Later ones only bring what is missing, from the edge.
func set_up_wave(wave: WaveData) -> void:
	_remove_group("storms")
	var placed: Array[Vector3] = []
	for r in get_tree().get_nodes_in_group("rocks"):
		placed.append((r as Node3D).global_position)
	var there := placed.size()
	for v in get_tree().get_nodes_in_group("vents"):
		placed.append((v as Node3D).global_position)
	for i in maxi(wave.rocks - there, 0):
		var at := _free_point(placed, 6.0, Game.ARENA_RADIUS * 0.8)
		var rock: FloatingRock = ROCK_SCENE.instantiate()
		rock.radius = randf_range(1.2, 2.2)
		get_parent().add_child(rock)
		rock.global_position = at
		if not _is_fresh:
			rock.come_from_edge(at)
		rock.reset_physics_interpolation()
	for i in wave.storms:
		var at := _free_point(placed, 9.0, Game.ARENA_RADIUS * 0.55)
		var storm: StormCell = STORM_SCENE.instantiate()
		get_parent().add_child(storm)
		storm.global_position = at
	_is_fresh = false


func set_up_sector(hazard: Sectors.Hazard) -> void:
	var placed: Array[Vector3] = []
	match hazard:
		Sectors.Hazard.JET:
			var jet := JetStream.new()
			var a := randf() * TAU
			jet.dir = Vector3(cos(a), 0.0, sin(a))
			jet.position = Geo.right_of(jet.dir) * randf_range(4.0, 10.0) * (1.0 if randf() < 0.5 else -1.0)
			get_parent().add_child(jet)
		Sectors.Hazard.VENTS:
			for i in VENTS:
				_place(FireVent.new(), _free_point(placed, 10.0, Game.ARENA_RADIUS * 0.75))
		Sectors.Hazard.WEBS:
			for i in WEBS:
				_place(SlingWeb.new(), _free_point(placed, 13.0, Game.ARENA_RADIUS * 0.65))


func clear() -> void:
	_is_fresh = true
	_remove_group("hazards")
	_remove_group("sector_hazards")


func _place(trap: Node3D, at: Vector3) -> void:
	trap.position = at
	get_parent().add_child(trap)


func _remove_group(group: String) -> void:
	for h in get_tree().get_nodes_in_group(group):
		h.call("remove")


## A point away from the player and from what is already in `placed`. Adds itself to that list.
func _free_point(placed: Array[Vector3], spacing: float, max_r: float) -> Vector3:
	var p := Vector3.ZERO
	for attempt in 30:
		var a := randf() * TAU
		var r := sqrt(randf()) * max_r
		p = Vector3(cos(a) * r, 0.0, sin(a) * r)
		if p.distance_to(Game.player.global_position) >= CLEAR_OF_PLAYER \
				and placed.all(func(q: Vector3) -> bool: return p.distance_to(q) >= spacing):
			break
	placed.append(p)
	return p
