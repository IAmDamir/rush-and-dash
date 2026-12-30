class_name Crosscut
extends PlayerPart
## Crosscut: every dash leaves a thin line for a while. A dash that crosses an older line sets off a
## cut there.

const LIFE := 2.0
const REACH := 4.0
const WIDTH := 0.22
const ALONG := 0.94            ## less than 20 degrees between two lines is no crossing
const FRESH_END := 1.6        ## the next dash starts at the end of the last line: that is no crossing

var _lines: Array[Dictionary] = []    ## {a, b, until, node, mat}
var _open: Array[Dictionary] = []     ## the lines this dash has not crossed yet
var _from: Vector3 = Vector3.ZERO
var _last: Vector3 = Vector3.ZERO


func tick(_delta: float) -> void:
	for i in range(_lines.size() - 1, -1, -1):
		var left: float = float(_lines[i].until) - Game.time
		if left <= 0.0:
			(_lines[i].node as Node).queue_free()
			_lines.remove_at(i)
			continue
		(_lines[i].mat as StandardMaterial3D).albedo_color.a = 0.75 * minf(left / (LIFE * 0.5), 1.0)


func lines() -> int:
	return _lines.size()


## Seconds the newest line stays.
func time_left() -> float:
	return maxf(float(_lines[-1].until) - Game.time, 0.0) if not _lines.is_empty() else 0.0


func dash_started() -> void:
	_from = Geo.flat(player.global_position)
	_last = _from
	_open = _lines.duplicate()


## Has the ship crossed a line since the last look?
func sweep() -> void:
	if _open.is_empty():
		return
	var now := Geo.flat(player.global_position) + player.dash.direction * player.hull_length * 0.5
	for i in range(_open.size() - 1, -1, -1):
		var a: Vector3 = _open[i].a
		var b: Vector3 = _open[i].b
		if absf((b - a).normalized().dot(player.dash.direction)) > ALONG:
			continue   # it flies along the line, not across it
		var hit: Variant = Geometry2D.segment_intersects_segment(Vector2(_last.x, _last.z), Vector2(now.x, now.z), Vector2(a.x, a.z), Vector2(b.x, b.z))
		if hit == null:
			continue
		var at := Vector3((hit as Vector2).x, 0.0, (hit as Vector2).y)
		_open.remove_at(i)
		if at.distance_to(b) > FRESH_END:
			_cut(at, (b - a).normalized())
	_last = now


func dash_ended() -> void:
	if player.has_upgrade(&"crosscut") == 0:
		return
	sweep()
	_open.clear()
	var to := Geo.flat(player.global_position)
	if _from.distance_to(to) < 3.0:
		return
	var mat := MeshKit.light(StateLook.DASH_BLUE * 1.5)
	var node := MeshKit.floor_plane(Vector2(WIDTH, _from.distance_to(to)), mat)
	node.top_level = true
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	get_tree().current_scene.add_child(node)
	node.global_position = _from.lerp(to, 0.5) + Vector3.DOWN * 0.45
	node.rotation.y = Geo.yaw(to - _from)
	_lines.append({"a": _from, "b": to, "until": Game.time + LIFE, "node": node, "mat": mat})


func _cut(at: Vector3, along: Vector3) -> void:
	player.count("crosscuts")
	Fx.slash(player, at, along, PlayerWeapons.WAVE_COLOR, REACH * 2.4, 1.3, 0.3)
	Fx.slash(player, at, player.dash.direction, PlayerWeapons.WAVE_COLOR, REACH * 2.4, 1.3, 0.3)
	Fx.warp(at, REACH + 1.5, 1.6, 0.35)
	player.weapons.blast(at, REACH, player.power(&"crosscut"), PlayerWeapons.WAVE_COLOR)
