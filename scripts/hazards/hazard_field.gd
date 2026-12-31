class_name HazardField
extends Node
## Puts the traps of a fight in place and takes them away. Rocks and the hazard of the sector stay for
## the whole fight, storms change with every wave. Every wave of a normal fight also brings a few loose
## things to dash into. They add up from sector to sector.

const ROCK_SCENE: PackedScene = preload("res://scenes/hazards/floating_rock.tscn")
const STORM_SCENE: PackedScene = preload("res://scenes/hazards/storm_cell.tscn")
const HOT_SCENE: PackedScene = preload("res://scenes/hazards/hot_rock.tscn")
const CLEAR_OF_PLAYER := 8.0
const VENTS := 5
const WEBS := 3


const LOOSE_A_WAVE := 2
const LOOSE_MOST := 6          ## at once

enum Loose { HOT_ROCK, STORM_BUOY, WILD_ORB, ELASTIC_KNOT }

## What each sector adds.
const LOOSE_FROM := [[Loose.STORM_BUOY], [Loose.HOT_ROCK], [Loose.ELASTIC_KNOT]]

const ORB_FROM := 3            ## the fourth stop of a run
const ORB_EVERY := 3           ## waves, beginning with the second

var _is_fresh: bool = true     ## no wave has begun yet


## The first wave finds its rocks in place. Later ones only bring what is missing, from the edge.
func set_up_wave(wave: WaveData) -> void:
	_remove_group("storms")
	var placed: Array[Vector3] = []
	for r in get_tree().get_nodes_in_group("rocks"):
		placed.append((r as Node3D).global_position)
	var there := get_tree().get_nodes_in_group("rocks").filter(func(r: Node) -> bool: return not r is HotRock).size()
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


## The loose things of one wave. `number` counts the waves of a fight from 1. Those in `certain` always
## come (see DebugPicks), and chance only fills up the rest.
func bring_loose(stop: int, number: int, certain: Array[Loose] = []) -> void:
	var kinds: Array[Loose] = []
	for s in Encounters.sector_of(stop) + 1:
		kinds.append_array(LOOSE_FROM[s])
	kinds.shuffle()
	var placed: Array[Vector3] = []
	for group: String in ["rocks", "vents", "loose"]:
		for n in get_tree().get_nodes_in_group(group):
			placed.append((n as Node3D).global_position)
	if stop >= ORB_FROM and number % ORB_EVERY == 2 and not get_tree().get_nodes_in_group("loose").any(func(n: Node) -> bool: return n is WildOrb):
		kinds.push_front(Loose.WILD_ORB)
	var there := get_tree().get_nodes_in_group("loose").size()
	var left := LOOSE_A_WAVE
	for kind in certain:
		kinds.erase(kind)
		if not _has(kind) or (there < LOOSE_MOST and kind != Loose.WILD_ORB):
			_bring(kind, placed, number == 1)
			there += 1
			left -= 1
	if kinds.is_empty():
		return
	for i in mini(left, LOOSE_MOST - there):
		_bring(kinds[i % kinds.size()], placed, number == 1)


func _has(kind: Loose) -> bool:
	for n in get_tree().get_nodes_in_group("loose"):
		if (kind == Loose.HOT_ROCK and n is HotRock) or (kind == Loose.STORM_BUOY and n is StormBuoy) \
				or (kind == Loose.WILD_ORB and n is WildOrb) or (kind == Loose.ELASTIC_KNOT and n is ElasticKnot):
			return true
	return false


func _bring(kind: Loose, placed: Array[Vector3], in_place: bool) -> void:
	match kind:
		Loose.HOT_ROCK:
			var rock: HotRock = HOT_SCENE.instantiate()
			rock.radius = randf_range(1.2, 1.6)
			var vents := get_tree().get_nodes_in_group("vents")
			get_parent().add_child(rock)
			if vents.is_empty():
				rock.come_from_edge(_free_point(placed, 5.0, Game.ARENA_RADIUS * 0.75))
				rock.reset_physics_interpolation()
			else:
				var vent := vents.pick_random() as FireVent
				var way := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
				if vent.global_position.length() > Game.ARENA_RADIUS * 0.5:
					way = (way - vent.global_position.normalized() * 1.2).normalized()
				vent.spit(rock, vent.global_position + way * randf_range(5.0, 7.5))
		Loose.STORM_BUOY:
			_float(StormBuoy.new(), _free_point(placed, 5.0, Game.ARENA_RADIUS * 0.75), in_place)
		Loose.WILD_ORB:
			_float(WildOrb.new(), _free_point(placed, 5.0, Game.ARENA_RADIUS * 0.6), in_place)
		Loose.ELASTIC_KNOT:
			_float(ElasticKnot.new(), _free_point(placed, 5.0, Game.ARENA_RADIUS * 0.6), in_place)


func _float(thing: LooseHazard, at: Vector3, in_place: bool) -> void:
	get_parent().add_child(thing)
	thing.global_position = at
	if not in_place:
		thing.come_from_edge(at)
	thing.reset_physics_interpolation()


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
