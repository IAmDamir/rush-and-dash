class_name FireVent
extends Node3D
## Sector 2 hazard: cracks in the ground that glow, then erupt (the ground draws them, see
## GroundMark). While it warns, a disc fills it from the middle: full means fire. The place never changes during a fight, so it can be learned and used: ships over
## it burn too, and a dash through it rolls its fire on ahead and leaves the vent empty for a while.

enum Phase { REST, WARN, BURN }

const RADIUS := 2.7
const WARN_TIME := 1.1
const BURN_TIME := 1.0
const PLAYER_DAMAGE := 12.0
const SHIP_DAMAGE := 42.0
const LAST_CALL := 0.3       ## the end of the warning, when it blinks white
const WARN_COLOR := Color(1.0, 0.86, 0.35)   ## no shot and no ship has this color
const EMPTY_TIME := 7.0      ## seconds without fire after a dash took it

var rest_time: float = 3.6
var phase: Phase = Phase.REST
var _left: float = 2.0
var _hit: Dictionary = {}
var _empty_left: float = 0.0
var _rim_mat: StandardMaterial3D
var _disc: MeshInstance3D        ## how far the warning is
var _disc_mat: StandardMaterial3D
var _front: MeshInstance3D
var _front_mat: StandardMaterial3D
var _spark_wait: float = 0.0
var _flames: Array[MeshInstance3D] = []
var _age: float = randf() * 9.0
var _removing: bool = false
var _mark: GroundMark


func _ready() -> void:
	add_to_group("sector_hazards")
	add_to_group("vents")
	add_to_group("fires")
	add_to_group("dashables")
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_left = randf_range(1.5, 1.5 + rest_time)
	_mark = GroundMark.put_on(self, GroundMark.Kind.VENT, RADIUS)
	_rim_mat = MeshKit.light(Color(1.0, 0.45, 0.15, 0.35))
	var rim := MeshKit.ring(RADIUS, 0.12, _rim_mat, 36, 0.3)
	rim.position.y = -0.45
	add_child(rim)
	_disc_mat = MeshKit.light(WARN_COLOR)
	_disc = MeshKit.cylinder(self, RADIUS, RADIUS, 0.02, Vector3(0.0, -0.6, 0.0), _disc_mat, 36)
	_front_mat = MeshKit.light(WARN_COLOR)
	_front = MeshKit.ring(RADIUS, 0.22, _front_mat, 36, 0.3)
	_front.position.y = -0.5
	add_child(_front)
	for k in 3:
		var f := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.bottom_radius = RADIUS * (1.0 - 0.27 * k)
		cone.top_radius = cone.bottom_radius * 0.55
		cone.height = 1.6 + 1.5 * k
		cone.radial_segments = 14
		cone.cap_bottom = false
		f.mesh = cone
		f.material_override = MeshKit.light([Color(1.6, 0.4, 0.08, 0.5), Color(2.1, 0.85, 0.2, 0.55), Color(2.6, 1.9, 0.9, 0.7)][k])
		f.position.y = cone.height * 0.5 - 0.5
		f.visible = false
		add_child(f)
		_flames.append(f)


## The player's dash is here: it takes the fire along.
func on_dash(player: Player, dir: Vector3) -> void:
	if _removing or _empty_left > 0.0 or not player.things.touches(global_position, RADIUS - 0.9):
		return
	_empty_left = EMPTY_TIME
	phase = Phase.REST
	_left = EMPTY_TIME + randf_range(0.3, 1.5)
	player.count("fire_waves")
	Sound.play(&"fire")
	FireWave.roll(self, global_position, dir, FireWave.DAMAGE)
	Fx.burst(self, global_position, Color(1.0, 0.6, 0.2), 20, 13.0, 0.24)
	Fx.ring(self, global_position, Color(1.0, 0.6, 0.25), RADIUS + 1.5, 0.3)
	Fx.flash(self, global_position, Color(1.0, 0.5, 0.2), 7.0, 11.0, 0.4)
	Fx.warp(global_position, 6.0, 1.6, 0.4)
	Game.shake(0.25)


## It throws a hot rock out, to `goal`.
func spit(rock: HotRock, goal: Vector3) -> void:
	rock.spit(global_position, goal)
	rock.reset_physics_interpolation()
	Sound.play(&"fire", global_position, -4.0, 0.8)
	Fx.burst(self, global_position, HotRock.LAVA, 18, 12.0, 0.22)
	Fx.flash(self, global_position, HotRock.LAVA, 5.0, 9.0, 0.35)


## The Furnace makes it erupt now. An empty vent stays quiet.
func stoke() -> void:
	if phase == Phase.REST and has_fire():
		phase = Phase.WARN
		_left = WARN_TIME


## See FireHum.
func fire_heat() -> float:
	return 2.0 * smoothstep(0.0, 0.25, _left) * Sound.nearness(global_position) if phase == Phase.BURN and not _removing else 0.0


func has_fire() -> bool:
	return _empty_left <= 0.0 and not _removing


## About to burn or burning (for the bot).
func is_dangerous() -> bool:
	return phase != Phase.REST and not _removing


func _process(delta: float) -> void:
	_age += delta
	var heat := (0.2 + 0.04 * sin(_age * 2.0)) * (0.2 + 0.8 * smoothstep(1.5, 0.0, _empty_left))
	var full := 1.0 - clampf(_left / WARN_TIME, 0.0, 1.0)
	if phase == Phase.WARN:
		heat = lerpf(0.8, 2.0, full)
	elif phase == Phase.BURN:
		heat = 2.2
	_mark.heat = heat
	_show_warning(full, delta)
	if phase == Phase.REST:
		_rim_mat.albedo_color = Color(0.75, 0.34, 0.2, 0.4 if has_fire() else 0.15)
	elif phase == Phase.BURN:
		_rim_mat.albedo_color = Color(2.2, 0.9, 0.3, 0.95)
	else:
		_rim_mat.albedo_color = Color(WARN_COLOR * 1.6, 0.95)
	for k in _flames.size():
		var f := _flames[k]
		f.visible = phase == Phase.BURN
		if f.visible:
			var grow := smoothstep(0.0, 0.12, BURN_TIME - _left) * smoothstep(0.0, 0.25, _left)
			var w := grow * (1.0 + 0.07 * sin(_age * 30.0 + k * 2.0))
			f.scale = Vector3(maxf(w, 0.02), maxf(grow, 0.02), maxf(w, 0.02))
			f.rotation.y = _age * (5.0 - 2.0 * k)


## The disc grows to the rim, then blinks white: the fire is there.
func _show_warning(full: float, delta: float) -> void:
	_disc.visible = phase == Phase.WARN
	_front.visible = _disc.visible
	if not _disc.visible:
		return
	var size := maxf(full, 0.05)
	_disc.scale = Vector3(size, 1.0, size)
	_front.scale = _disc.scale
	var blink := _left < LAST_CALL and fmod(_left, 0.1) > 0.05
	_disc_mat.albedo_color = Color(2.0, 1.9, 1.6, 0.85) if blink else Color(WARN_COLOR, 0.34 + 0.3 * full)
	_front_mat.albedo_color = Color(WARN_COLOR * 1.8, 0.95)
	_spark_wait -= delta
	if _spark_wait <= 0.0:
		_spark_wait = 0.16
		Fx.burst(self, global_position, WARN_COLOR, 3, 5.0, 0.14)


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
	for e in Enemy.alive(self):
		if e.is_huge() or _hit.has(e.get_instance_id()) or not _covers(e.global_position, 0.4):
			continue
		_hit[e.get_instance_id()] = true
		var off := Geo.to(global_position, e.global_position)
		Fx.number(self, e.global_position, e.shown_damage(SHIP_DAMAGE), Color(1.0, 0.65, 0.3))
		e.take_ram(SHIP_DAMAGE, off.normalized() * 7.0, &"vent")


func _covers(p: Vector3, extra: float) -> bool:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length() < RADIUS + extra


func remove() -> void:
	if _removing:
		return
	_removing = true
	_mark.leave()
	phase = Phase.REST
	remove_from_group("vents")
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3(0.05, 1.0, 0.05), 0.4)
	tw.tween_callback(queue_free)
