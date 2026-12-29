class_name StormCell
extends Node3D
## Drifting storm. Its wind swirls ships around the center, and lightning strikes
## random spots inside it after a visible warning, hurting whatever is underneath. A dash through
## a marked spot takes the bolt along: it comes down on the next ship the player dashes.

@export var radius: float = 7.0
@export var drift_speed: float = 1.2
@export var wind_strength: float = 7.0
@export var strike_interval: float = 1.6
@export var warning_time: float = 0.9
@export var strike_radius: float = 2.4
@export var player_damage: float = 16.0
@export var enemy_damage: float = 45.0

## Positions of pending strikes, for the autopilot to avoid.
var pending_strikes: Array[Vector3] = []

var _marks: Array[Dictionary] = []   ## {pos, ring, taken}
var _drift: Vector3 = Vector3.ZERO
var _strike_timer: float = 1.0
var _disc: MeshInstance3D
var _disc_mat: StandardMaterial3D
var _age: float = 0.0
var _removing: bool = false


func _ready() -> void:
	add_to_group("hazards")
	add_to_group("storms")
	add_to_group("dashables")
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var a := randf() * TAU
	_drift = Vector3(cos(a), 0.0, sin(a)) * drift_speed
	_disc = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = 0.05
	cm.radial_segments = 48
	_disc.mesh = cm
	_disc_mat = StandardMaterial3D.new()
	_disc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_disc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_disc_mat.albedo_color = Color(0.12, 0.1, 0.22, 0.0)
	_disc.material_override = _disc_mat
	_disc.position.y = -0.4
	add_child(_disc)
	var rim := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = radius - 0.15
	tm.outer_radius = radius + 0.15
	tm.rings = 64
	tm.ring_segments = 4
	rim.mesh = tm
	rim.scale = Vector3(1.0, 0.3, 1.0)
	rim.position.y = -0.35
	rim.material_override = ShipMeshes.make_glow_material(Color(0.6, 0.55, 1.0), 1.4)
	add_child(rim)
	var tw := create_tween()
	tw.tween_property(_disc_mat, "albedo_color:a", 0.55, 0.6)


func _process(delta: float) -> void:
	_age += delta
	_disc.rotation.y = _age * 0.8
	if not _removing:
		_disc_mat.albedo_color.a = 0.5 + sin(_age * 2.3) * 0.06


func _physics_process(delta: float) -> void:
	if _removing:
		return
	global_position += _drift * delta
	var limit := Game.ARENA_RADIUS - radius * 0.6
	var flat := Vector3(global_position.x, 0.0, global_position.z)
	if flat.length() > limit and _drift.dot(flat) > 0.0:
		_drift = _drift.bounce(flat.normalized())
	_apply_wind(delta)
	_strike_timer -= delta
	if _strike_timer <= 0.0:
		_strike_timer = strike_interval * randf_range(0.7, 1.3)
		_start_strike()


func _apply_wind(delta: float) -> void:
	var player := Game.player as Player
	if is_instance_valid(player) and not player.is_dead and not player.is_dashing:
		var t := _swirl(player.global_position)
		player.velocity += t * wind_strength * delta
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e != null and not e.is_dead:
			e.apply_central_force(_swirl(e.global_position) * wind_strength * e.mass)


## Tangential wind direction at `p`, zero outside the storm.
func _swirl(p: Vector3) -> Vector3:
	var d := p - global_position
	d.y = 0.0
	var l := d.length()
	if l > radius or l < 0.01:
		return Vector3.ZERO
	return Vector3(-d.z, 0.0, d.x) / l * (1.0 - l / radius * 0.5)


func _start_strike() -> void:
	var a := randf() * TAU
	var r := sqrt(randf()) * (radius - 1.0)
	var target := global_position + Vector3(cos(a) * r, 0.0, sin(a) * r)
	target.y = 0.0
	pending_strikes.append(target)
	var mark := {"pos": target, "ring": _warning(target), "taken": false}
	_marks.append(mark)
	await get_tree().create_timer(warning_time, false).timeout
	pending_strikes.erase(target)
	_marks.erase(mark)
	if mark.taken or _removing or not is_inside_tree():
		return
	_strike(target)


func on_dash(player: Player, _dir: Vector3) -> void:
	if _removing:
		return
	for m in _marks:
		if m.taken or not player.dash_touches(m.pos, strike_radius * 0.5):
			continue
		m.taken = true
		pending_strikes.erase(m.pos)
		if is_instance_valid(m.ring):
			(m.ring as Node).queue_free()
		Fx.beam(self, m.pos, player.global_position, Color(0.8, 0.85, 1.0), 0.2, true)
		player.take_bolt()


func _warning(at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.9
	tm.outer_radius = 1.0
	tm.rings = 32
	tm.ring_segments = 4
	mi.mesh = tm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.8, 1.8, 2.4, 0.3)
	mi.material_override = mat
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	get_tree().current_scene.add_child(mi)
	mi.global_position = at + Vector3(0, 0.05, 0)
	mi.scale = Vector3(strike_radius * 1.6, 0.2, strike_radius * 1.6)
	var tw := mi.create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(strike_radius, 0.2, strike_radius), warning_time)
	tw.tween_property(mat, "albedo_color:a", 0.95, warning_time)
	tw.chain().tween_callback(mi.queue_free)
	return mi


func _strike(at: Vector3) -> void:
	_disc_mat.albedo_color = Color(0.55, 0.5, 0.9, 0.75)
	var flash := create_tween()
	flash.tween_property(_disc_mat, "albedo_color", Color(0.12, 0.1, 0.22, 0.5), 0.3)
	bolt(self, at, strike_radius, enemy_damage)
	var player := Game.player as Player
	if is_instance_valid(player) and not player.is_dead:
		var d := Vector2(player.global_position.x - at.x, player.global_position.z - at.z).length()
		if d < strike_radius:
			player.take_damage(player_damage, player.global_position)


## Lightning from above: a tall bright column that fades quickly, and damage to ships under it.
static func bolt(from: Node, at: Vector3, reach: float, damage: float) -> void:
	var column := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.35, 30.0, 0.35)
	column.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(3.0, 3.0, 4.0, 1.0)
	column.material_override = mat
	column.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	from.get_tree().current_scene.add_child(column)
	column.global_position = at + Vector3(0, 15.0, 0)
	var tw := column.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.18)
	tw.tween_callback(column.queue_free)
	Fx.ring(from, at, Color(0.8, 0.8, 1.0), reach * 1.3, 0.25)
	Sound.play(&"thunder", at)
	Fx.burst(from, at, Color(0.85, 0.85, 1.0), 16, 12.0, 0.15)
	Fx.flash(from, at, Color(0.75, 0.8, 1.0), 12.0, 16.0, 0.35)
	Fx.warp(at, reach * 2.0, 1.4, 0.35)
	Game.shake(0.3)
	for n in from.get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or e.is_dead:
			continue
		var off := e.global_position - at
		off.y = 0.0
		if off.length() < reach + maxf(e.hit_radius() - 0.8, 0.0):
			Fx.number(from, e.global_position, e.shown_damage(damage), Color(0.85, 0.85, 1.0))
			e.take_ram(damage, off.normalized() * 8.0, &"bolt")


func remove() -> void:
	_removing = true
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3(0.05, 1.0, 0.05), 0.4)
	tw.tween_callback(queue_free)
