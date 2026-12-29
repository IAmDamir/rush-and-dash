class_name FireVent
extends Node3D
## Sector 2 hazard: a crack that glows, then erupts. The place never changes during a fight,
## so it can be learned and used: ships over it burn too, and a dash through it rolls its fire
## on ahead and leaves the vent empty for a while.

enum Phase { REST, WARN, BURN }

const RADIUS := 2.7
const WARN_TIME := 1.1
const BURN_TIME := 1.0
const PLAYER_DAMAGE := 12.0
const SHIP_DAMAGE := 42.0
const EMPTY_TIME := 7.0      ## seconds without fire after a dash took it

var rest_time: float = 3.6
var phase: Phase = Phase.REST
var _left: float = 2.0
var _hit: Dictionary = {}
var _empty_left: float = 0.0
var _crack_mat: StandardMaterial3D
var _rim_mat: StandardMaterial3D
var _flames: Array[MeshInstance3D] = []
var _age: float = randf() * 9.0
var _removing: bool = false


func _ready() -> void:
	add_to_group("sector_hazards")
	add_to_group("vents")
	add_to_group("dashables")
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_left = randf_range(1.5, 1.5 + rest_time)
	_crack_mat = _mat(Color(1.0, 0.35, 0.08, 0.3))
	for i in 5:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.16, 0.04, RADIUS * randf_range(0.8, 1.15))
		mi.mesh = bm
		mi.material_override = _crack_mat
		var turn := TAU * float(i) / 5.0 + randf_range(-0.25, 0.25)
		mi.rotation.y = turn
		mi.position = Vector3(sin(turn), 0.0, cos(turn)) * bm.size.z * 0.5 + Vector3(0.0, -0.45, 0.0)
		add_child(mi)
	_rim_mat = _mat(Color(1.0, 0.45, 0.15, 0.35))
	var rim := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = RADIUS - 0.12
	tm.outer_radius = RADIUS
	tm.rings = 36
	tm.ring_segments = 4
	rim.mesh = tm
	rim.scale.y = 0.3
	rim.position.y = -0.45
	rim.material_override = _rim_mat
	add_child(rim)
	for k in 3:
		var f := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.bottom_radius = RADIUS * (1.0 - 0.27 * k)
		cone.top_radius = cone.bottom_radius * 0.55
		cone.height = 1.6 + 1.5 * k
		cone.radial_segments = 14
		cone.cap_bottom = false
		f.mesh = cone
		f.material_override = _mat([Color(1.6, 0.4, 0.08, 0.5), Color(2.1, 0.85, 0.2, 0.55), Color(2.6, 1.9, 0.9, 0.7)][k])
		f.position.y = cone.height * 0.5 - 0.5
		f.visible = false
		add_child(f)
		_flames.append(f)


func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = color
	return m


## The player's dash is here: it takes the fire along.
func on_dash(player: Player, dir: Vector3) -> void:
	if _removing or _empty_left > 0.0 or not player.dash_touches(global_position, RADIUS - 0.9):
		return
	_empty_left = EMPTY_TIME
	phase = Phase.REST
	_left = EMPTY_TIME + randf_range(0.3, 1.5)
	player.stats["fire_waves"] = int(player.stats.get("fire_waves", 0)) + 1
	Sound.play(&"fire")
	FireWave.roll(self, global_position, dir)
	Fx.burst(self, global_position, Color(1.0, 0.6, 0.2), 20, 13.0, 0.24)
	Fx.ring(self, global_position, Color(1.0, 0.6, 0.25), RADIUS + 1.5, 0.3)
	Fx.flash(self, global_position, Color(1.0, 0.5, 0.2), 7.0, 11.0, 0.4)
	Fx.warp(global_position, 6.0, 1.6, 0.4)
	Game.shake(0.25)


## The Furnace makes it erupt now. An empty vent stays quiet.
func stoke() -> void:
	if phase == Phase.REST and has_fire():
		phase = Phase.WARN
		_left = WARN_TIME


func has_fire() -> bool:
	return _empty_left <= 0.0 and not _removing


## About to burn or burning (for the bot).
func is_dangerous() -> bool:
	return phase != Phase.REST and not _removing


func _process(delta: float) -> void:
	_age += delta
	var heat := (0.55 + 0.08 * sin(_age * 2.0)) * (0.3 + 0.7 * smoothstep(1.5, 0.0, _empty_left))
	if phase == Phase.WARN:
		heat = lerpf(0.8, 2.0, 1.0 - _left / WARN_TIME) * (0.8 + 0.2 * sin(_age * 34.0))
	elif phase == Phase.BURN:
		heat = 2.2
	_crack_mat.albedo_color = Color(1.3 * heat, 0.42 * heat, 0.1 * heat, clampf(heat, 0.45, 1.0))
	_rim_mat.albedo_color = Color(1.2 * heat, 0.45 * heat, 0.14 * heat, clampf(heat * 0.6, 0.22, 0.95))
	for k in _flames.size():
		var f := _flames[k]
		f.visible = phase == Phase.BURN
		if f.visible:
			var grow := smoothstep(0.0, 0.12, BURN_TIME - _left) * smoothstep(0.0, 0.25, _left)
			var w := grow * (1.0 + 0.07 * sin(_age * 30.0 + k * 2.0))
			f.scale = Vector3(maxf(w, 0.02), maxf(grow, 0.02), maxf(w, 0.02))
			f.rotation.y = _age * (5.0 - 2.0 * k)


func _physics_process(delta: float) -> void:
	if _removing:
		return
	_empty_left = maxf(_empty_left - delta, 0.0)
	_left -= delta
	if _left <= 0.0:
		match phase:
			Phase.REST:
				phase = Phase.WARN
				_left = WARN_TIME
			Phase.WARN:
				phase = Phase.BURN
				_left = BURN_TIME
				_hit.clear()
				Fx.burst(self, global_position, Color(1.0, 0.6, 0.2), 22, 14.0, 0.22)
				Fx.flash(self, global_position, Color(1.0, 0.5, 0.2), 7.0, 11.0, 0.7)
				Game.shake(0.15)
			Phase.BURN:
				phase = Phase.REST
				_left = rest_time * randf_range(0.8, 1.2)
	if phase == Phase.BURN and _left > 0.2:
		_burn()


func _burn() -> void:
	var player := Game.player as Player
	if is_instance_valid(player) and not player.is_dead and _covers(player.global_position, 0.5):
		player.take_damage(PLAYER_DAMAGE, player.global_position)
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or e.is_dead or e.is_huge() or _hit.has(e.get_instance_id()) or not _covers(e.global_position, 0.4):
			continue
		_hit[e.get_instance_id()] = true
		var off := e.global_position - global_position
		off.y = 0.0
		Fx.number(self, e.global_position, e.shown_damage(SHIP_DAMAGE), Color(1.0, 0.65, 0.3))
		e.take_ram(SHIP_DAMAGE, off.normalized() * 7.0, &"vent")


func _covers(p: Vector3, extra: float) -> bool:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length() < RADIUS + extra


func remove() -> void:
	if _removing:
		return
	_removing = true
	phase = Phase.REST
	remove_from_group("vents")
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3(0.05, 1.0, 0.05), 0.4)
	tw.tween_callback(queue_free)
