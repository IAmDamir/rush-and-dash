class_name WyrmCoil
extends Node3D
## One pass of the long train of the second stage. Its head runs through the arena, and the body
## behind it has no end: it stays in its lane like a moving wall, and the arena gets smaller. The
## lane shows only shortly before the head comes.

const GAP := 4.1
const CARS := 34                 ## long enough to fill the lane until the marked train comes
const SCALE := 1.35
const BEYOND := 13.0             ## how far outside the arena it starts
const NOSE := 3.6
const HALF_WIDTH := 1.7
const WARN := 0.95               ## seconds its lane shows before it comes
const CREEP := 6.0               ## speed of the body once the head is through
const SINK := 26.0               ## it goes down into the clouds this fast
const DEEP := -14.0

@export var speed: float = 40.0
@export var bite_damage: float = 14.0
@export var rub_damage: float = 9.0      ## for touching the body

var is_out: bool = false
var from := Vector3.ZERO
var dir := Vector3.FORWARD

var _wait: float = 0.0
var _gone: float = 0.0
var _total: float = 1.0
var _sinks: bool = false
var _hurt_wait: float = 0.0
var _lane: WarningLane

static var _car: ArrayMesh = null
static var _head: ArrayMesh = null


func _ready() -> void:
	top_level = true
	visible = false
	_lane = WarningLane.put_on(self)
	prepare()
	var head := MeshInstance3D.new()
	head.scale = Vector3.ONE * SCALE
	head.mesh = _head
	add_child(head)
	var body := MultiMeshInstance3D.new()
	body.multimesh = MultiMesh.new()
	body.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	body.multimesh.mesh = _car
	body.multimesh.instance_count = CARS
	for i in CARS:
		body.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * SCALE), Vector3(0.0, 0.0, GAP * (i + 1))))
	add_child(body)


## The head and a car of the Wyrm as one mesh each, so a whole body is drawn in one go. That takes a
## while, so WarmUp does it before the first fight.
static func prepare() -> void:
	if _car != null:
		return
	var car := Node3D.new()
	BossMeshes.build_wyrm_car(car, false)
	_car = _merged(car)
	var head := Node3D.new()
	BossMeshes.build_wyrm_head(head)
	_head = _merged(head)


static func _merged(model: Node3D) -> ArrayMesh:
	var tools := {}
	for m: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var at := m.transform
		var above := m.get_parent()
		while above != model:
			at = (above as Node3D).transform * at
			above = above.get_parent()
		if not tools.has(m.material_override):
			tools[m.material_override] = SurfaceTool.new()
			(tools[m.material_override] as SurfaceTool).begin(Mesh.PRIMITIVE_TRIANGLES)
		(tools[m.material_override] as SurfaceTool).append_from(m.mesh, 0, at)
	var out := ArrayMesh.new()
	for mat: Material in tools:
		(tools[mat] as SurfaceTool).commit(out)
		out.surface_set_material(out.get_surface_count() - 1, mat)
	model.free()
	return out


## Through `through` along `way`, after `wait` seconds plus the warning.
func strike(through: Vector3, way: Vector3, wait: float) -> void:
	dir = way
	from = through - way * (Geo.to_edge(through, -way) + BEYOND)
	_total = BEYOND * 2.0 + Geo.to_edge(from + way * BEYOND, way)
	_wait = wait + WARN
	_gone = 0.0
	_hurt_wait = 0.0
	_sinks = false
	is_out = true
	visible = false
	_place()
	reset_physics_interpolation()


## It lets go of the arena.
func leave() -> void:
	if is_out and _gone <= 0.0:
		_stop()
	_sinks = true


func _stop() -> void:
	is_out = false
	visible = false
	_lane.visible = false


## How far a point lies beside its lane.
func aside_of(at: Vector3) -> Vector3:
	var rel := Geo.to(from, at)
	return rel - dir * rel.dot(dir)


## True once its lane shows: there is something to keep away from.
func is_shown() -> bool:
	return is_out and not _sinks and _wait <= WARN


func tick(delta: float, attacks: bool, player: Player) -> void:
	if not is_out:
		return
	_hurt_wait -= delta
	_wait -= delta
	if _sinks:
		_lane.visible = false
		global_position += (dir * speed * 0.5 + Vector3.DOWN * SINK) * delta
		if global_position.y < DEEP:
			_stop()
		return
	var left := _total - BEYOND - maxf(_gone, BEYOND)
	if attacks and _wait <= WARN and left > 1.0:
		_lane.lay(from + dir * maxf(_gone, BEYOND), dir, left, HALF_WIDTH * 2.0 + 1.2, _wait < 0.35)
	else:
		_lane.visible = false
	if _wait > 0.0:
		return
	if not visible:
		visible = true
		Sound.play(&"thunder", null, -9.0, 0.9)
		Game.shake(0.2)
	_gone += (speed if _gone < _total else CREEP) * delta
	_place()
	if attacks:
		_touch(player)


func _place() -> void:
	global_transform = Transform3D(Basis(Vector3.UP, Geo.yaw(dir)), from + dir * _gone)


func _touch(player: Player) -> void:
	if _hurt_wait > 0.0 or player.is_dead or player.is_invulnerable():
		return
	var off := aside_of(player.global_position)
	var ahead := Geo.to(from, player.global_position).dot(dir) - _gone
	if off.length() > HALF_WIDTH + 0.8 or ahead > NOSE:
		return
	_hurt_wait = 0.8
	player.take_damage(bite_damage if ahead > -NOSE * 2.0 else rub_damage, player.global_position)
	player.apply_push((off.normalized() if off.length() > 0.2 else Geo.right_of(dir)) * 20.0)


## For the arrows at the edge of the screen.
func arrival() -> Dictionary:
	return {"at": from + dir * maxf(_gone, BEYOND - 4.0), "dir": dir, "blue": false} if is_shown() and _gone < BEYOND + 4.0 else {}
