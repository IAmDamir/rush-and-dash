class_name Dreadnought
extends Boss
## Sector boss, fought in three phases. The player's dash cuts straight through its
## hull and hits every weak point on the dash line, from any direction.
##  1. GUNS: turns its batteries on the player and lobs shells. Break both batteries and
##     both engines (one well-aimed dash can cut two at once).
##  2. CHARGE: the core is open. It lines up and charges like the player does. Dodge and it
##     crashes into the arena edge, stunned: core hits deal double damage.
##  3. MELTDOWN: two charges in a row, with a ring of shots at every crash.
## Drones refill dash charges and can be flung into it, but are never needed to win.

const BULLET_SCENE: PackedScene = preload("res://scenes/enemies/enemy_bullet.tscn")
const DRONE_PATH := "res://data/enemies/drone.tres"
## Layer used while charging: the player's dash still finds the hull, but the hull does
## not shove the player around (the charge does its own hit test).
const CHARGE_LAYER := 1 << 4
const CORE := 4

enum State { DRIFT, AIM, CHARGE, STUNNED, BREAKING, DYING }

@export var hull_length: float = 13.0
@export var hull_width: float = 7.5
@export var hull_height: float = 1.4
@export var part_health: float = 180.0       ## each battery and engine
@export var core_health: float = 1300.0
@export_range(0.0, 1.0) var meltdown_at: float = 0.45   ## core share where phase 3 starts
@export var move_speed: float = 4.0
@export var turn_rate: float = 0.8
@export var broadside_interval: float = 2.4
@export var mortar_interval: float = 3.8
@export var drone_interval: float = 9.0
@export var max_drones: int = 3
@export var aim_time: float = 1.15
@export var charge_speed: float = 36.0
@export var charge_damage: float = 24.0
@export var stun_time: float = 2.8
@export var drift_time: float = 2.2          ## pause between charges
@export var core_multiplier: float = 0.6     ## the core is still guarded unless stunned or charging
@export var stunned_multiplier: float = 2.0
@export var clash_multiplier: float = 1.5    ## dashing through it while it charges
@export var other_damage_multiplier: float = 0.6   ## crashes, blasts, wingmen

var state: State = State.DRIFT
var phase: int = 1
## Where shells are about to land (for the autopilot).
var pending_zones: Array[Vector3] = []

var _points: Array[Dictionary] = []   # {pos, radius, hp, max, mat, ring, ring_mat}
var _gun_mats: Array[StandardMaterial3D] = []
var _turret_mat: StandardMaterial3D
var _core_mat: StandardMaterial3D
var _shell: Array = []
var _broadside_timer: float = 1.4
var _mortar_timer: float = 2.5
var _drone_timer: float = 5.0
var _burst_timer: float = 0.6
var _state_left: float = 0.0
var _charges_left: int = 0
var _charge_hit_player: bool = false
var _charge_hits: Dictionary = {}
var _lane: MeshInstance3D
var _lane_mat: StandardMaterial3D
var _age: float = 0.0


func _ready() -> void:
	part_health *= health_multiplier
	core_health *= health_multiplier
	super._ready()
	var shape := ConvexPolygonShape3D.new()
	shape.points = ShipMeshes.wedge_points(hull_length, hull_width, hull_height, 0.78)
	$CollisionShape3D.shape = shape
	linear_damp = 2.0
	angular_damp = 4.0
	max_health = part_health * 4.0 + core_health
	health = max_health
	_build_lane()


func _build_visual() -> void:
	var parts := ShipMeshes.build_dreadnought(_visual, hull_length, hull_width, hull_height)
	_hull_material = parts.hull_mat
	_gun_mats.assign(parts.gun_mats)
	_turret_mat = parts.turret_mat
	_core_mat = parts.core_mat
	_shell = parts.shell
	for i in 5:
		var is_core := i == CORE
		var hp := core_health if is_core else part_health
		var radius := 1.6 if is_core else 1.2
		var pos: Vector3 = parts.points[i]
		# A pulsing ring floats over every weak point that can be hit right now.
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = radius - 0.16
		torus.outer_radius = radius
		torus.rings = 28
		torus.ring_segments = 4
		ring.mesh = torus
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.no_depth_test = true
		mat.albedo_color = Color(2.0, 1.3, 0.4, 0.9)
		ring.material_override = mat
		ring.position = Vector3(pos.x, hull_height * 1.9, pos.z)
		_visual.add_child(ring)
		_points.append({"pos": pos, "radius": radius, "hp": hp, "max": hp, "mat": parts.point_mats[i],
			"ring": ring, "ring_mat": mat})


# --- What the player and HUD ask ----------------------------------------------------

func is_huge() -> bool:
	return true


func hit_radius() -> float:
	return 3.6


## Weak points that a hit can damage right now.
func exposed_points() -> Array[int]:
	var out: Array[int] = []
	if state == State.BREAKING or state == State.DYING or is_dead:
		return out
	for i in _points.size():
		if _points[i].hp > 0.0 and (i == CORE) == (phase >= 2):
			out.append(i)
	return out


func point_position(i: int) -> Vector3:
	var p := global_transform * (_points[i].pos as Vector3)
	p.y = 0.0
	return p


func point_radius(i: int) -> float:
	return _points[i].radius


## Damage bonus for a dash landing now: stunned after a crash, or met head-on mid-charge.
func dash_bonus() -> float:
	if state == State.STUNNED:
		return stunned_multiplier
	if state == State.CHARGE:
		return clash_multiplier
	return core_multiplier if phase >= 2 else 1.0


func parts_left() -> int:
	var n := 0
	for i in CORE:
		if _points[i].hp > 0.0:
			n += 1
	return n


func status_text() -> String:
	match state:
		State.STUNNED:
			return "STUNNED  ·  HIT THE CORE FOR DOUBLE DAMAGE"
		State.BREAKING:
			return "ARMOR BREAKING"
		State.DYING:
			return "DESTROYED"
	if phase == 1:
		return "BREAK ITS GUNS AND ENGINES  ·  %d LEFT" % parts_left()
	return ("MELTDOWN" if phase == 3 else "CORE OPEN") + "  ·  BAIT THE CHARGE, THEN STRIKE"


# --- Damage --------------------------------------------------------------------------

## The player's dash cut weak point `i`. Returns true if that destroyed it.
func hit_point(i: int, amount: float) -> bool:
	if not i in exposed_points():
		return false
	var p := _points[i]
	p.hp = maxf(p.hp - amount, 0.0)
	health = _total_health()
	_flash()
	var broke: bool = p.hp <= 0.0
	if broke:
		_break_point(i)
	elif i == CORE and phase == 2 and p.hp <= core_health * meltdown_at:
		phase = 3
		Game.shake(0.6)
		Fx.ring(self, point_position(CORE), Color(1.0, 0.4, 0.2), 9.0, 0.5)
	status_changed.emit()
	return broke


func _total_health() -> float:
	var sum := 0.0
	for p in _points:
		sum += p.hp
	return sum


func take_ram(damage: float, _knockback: Vector3, cause: StringName = &"ram") -> bool:
	return take_damage(damage, cause)


## Anything other than the dash (crashing ships, blasts, wingmen) chips the weakest
## exposed point.
func take_damage(amount: float, _cause: StringName = &"damage") -> bool:
	var idx := -1
	for i in exposed_points():
		if idx < 0 or _points[i].hp < _points[idx].hp:
			idx = i
	if idx < 0 or amount <= 0.0:
		return false
	hit_point(idx, amount * other_damage_multiplier * minf(dash_bonus(), 1.5))
	return false


func shown_damage(amount: float) -> float:
	return amount * other_damage_multiplier * minf(dash_bonus(), 1.5)


func _break_point(i: int) -> void:
	var pos := point_position(i)
	(_points[i].ring as Node3D).visible = false
	(_points[i].mat as StandardMaterial3D).albedo_color = Color(0.1, 0.09, 0.1)
	Fx.burst(self, pos, Color(1.0, 0.55, 0.2), 34, 16.0, 0.3)
	Fx.ring(self, pos, Color(1.0, 0.6, 0.3), 6.0, 0.4)
	Fx.flash(self, pos, Color(1.0, 0.55, 0.25), 9.0, 14.0, 0.5)
	Game.shake(0.7)
	Game.hitstop(0.1)
	var player := Game.player as Player
	if is_instance_valid(player):
		player.on_part_destroyed()
	if i == CORE:
		_start_death()
	elif parts_left() == 0:
		_open_core()


# --- Phases and attacks ----------------------------------------------------------------

## End of phase 1: the deck armor blows off and the core lies open.
func _open_core() -> void:
	state = State.BREAKING
	status_changed.emit()
	Game.slowmo(0.7)
	for k in 4:
		await get_tree().create_timer(0.2, false).timeout
		var p := global_transform * Vector3(randf_range(-2.0, 2.0), 0.5, randf_range(-3.0, 5.0))
		Fx.burst(self, p, Color(1.0, 0.6, 0.25), 18, 12.0, 0.22)
		Fx.flash(self, p, Color(1.0, 0.6, 0.3), 5.0, 10.0, 0.3)
	_break_armor_layer(_shell)
	Fx.shockwave(self, global_position, 13.0, 22.0, self)
	Fx.ring(self, global_position, Color(1.0, 0.5, 0.25), 12.0, 0.5)
	Game.shake(0.8)
	phase = 2
	_enter_drift(1.0)
	status_changed.emit()


func _ai(delta: float) -> void:
	_age += delta
	_update_look()
	var player := Game.player as Player
	if state == State.BREAKING or state == State.DYING or not is_instance_valid(player) or player.is_dead:
		_lane.visible = false
		_steer(Vector3.ZERO, 2.0)
		angular_velocity.y = 0.0
		return
	match state:
		State.DRIFT:
			_drift(delta, player)
		State.AIM:
			_aim_charge(delta, player)
		State.CHARGE:
			_charge(player)
		State.STUNNED:
			_steer(Vector3.ZERO, 4.0)
			angular_velocity.y = 0.0
			_state_left -= delta
			if _state_left <= 0.0:
				_enter_drift(drift_time)


func _enter_drift(duration: float) -> void:
	state = State.DRIFT
	_state_left = duration
	_charges_left = 2 if phase == 3 else 1
	status_changed.emit()


func _drift(delta: float, player: Player) -> void:
	var to_player := player.global_position - global_position
	to_player.y = 0.0
	var dist := to_player.length()
	var dir := to_player / maxf(dist, 0.001)
	var flat := Vector3(global_position.x, 0.0, global_position.z)
	var speed := move_speed * (0.6 + 0.2 * float((1 if _points[2].hp > 0.0 else 0) + (1 if _points[3].hp > 0.0 else 0)))
	var desired := Vector3.ZERO
	if phase == 1:
		if dist > 14.0:
			desired = dir * speed
		elif dist < 9.0:
			desired = -dir * speed
		if flat.length() > Game.ARENA_RADIUS - 9.0:
			desired = -flat.normalized() * speed * 1.5
	else:
		# Back toward the middle, so the next charge has room.
		desired = -flat.limit_length(1.0) * move_speed * 2.2
	_steer(desired, 1.6)

	_mortar_timer -= delta
	if _mortar_timer <= 0.0:
		_mortar_timer = mortar_interval * (1.0 if phase == 1 else 0.7)
		_mortars(player)
	_drone_timer -= delta
	if _drone_timer <= 0.0:
		_drone_timer = drone_interval
		_launch_drones()

	if phase == 1:
		_gun_ai(delta, player, dir)
		return
	_face(player.global_position, turn_rate * 2.0)
	# Between charges the bow guns keep the player moving.
	_burst_timer -= delta
	if _burst_timer <= 0.0:
		_burst_timer = 0.75 if phase == 2 else 0.55
		var from := global_position + _forward() * (hull_length * 0.5 + 0.6)
		var aim := player.global_position - from
		for k in 3:
			_fire_bullet(from, aim.rotated(Vector3.UP, deg_to_rad(-12.0 + 12.0 * k)), 13.0, 8.0)
	_state_left -= delta
	if _state_left <= 0.0:
		_begin_aim()


## Turns a working battery toward the player and fires it.
func _gun_ai(delta: float, player: Player, dir: Vector3) -> void:
	var right := global_basis.x
	var side := 1 if right.dot(dir) >= 0.0 else 0        # index of the battery facing the player
	var other := 1 - side
	if _points[side].hp <= 0.0 and _points[other].hp > 0.0:
		side = other
	if _points[side].hp <= 0.0:
		_face(player.global_position, turn_rate)
		return
	# Heading that puts that side toward the player.
	var heading := Vector3(dir.z, 0.0, -dir.x) * (1.0 if side == 1 else -1.0)
	_face(global_position + heading * 10.0, turn_rate)
	_broadside_timer -= delta
	var charge_up := clampf(1.0 - _broadside_timer / 0.8, 0.0, 1.0)
	_gun_mats[side].albedo_color = Color(1.0, 0.4, 0.2) * lerpf(0.6, 5.0, charge_up)
	_gun_mats[other].albedo_color = Color(1.0, 0.4, 0.2) * 0.6
	if _broadside_timer <= 0.0:
		_broadside_timer = broadside_interval
		var out := right * (1.0 if side == 1 else -1.0)
		for k in 7:
			var spread := deg_to_rad(-39.0 + 13.0 * k)
			_fire_bullet(point_position(side) + out * 1.2, out.rotated(Vector3.UP, spread), 11.0, 9.0)
		Fx.flash(self, point_position(side), Color(1.0, 0.5, 0.25), 5.0, 11.0, 0.25)
		Game.shake(0.2)


## Shells land where the player is heading, after a clear warning.
func _mortars(player: Player) -> void:
	var lead := player.global_position + player.velocity.limit_length(14.0) * 0.55
	for k in 3:
		var at := lead
		if k > 0:
			var a := randf() * TAU
			at = player.global_position + Vector3(cos(a), 0.0, sin(a)) * randf_range(3.5, 6.5)
		at.y = 0.0
		_shell_at(at.limit_length(Game.ARENA_RADIUS - 2.0), 1.0 + 0.15 * k)


func _shell_at(at: Vector3, delay: float) -> void:
	const RADIUS := 2.6
	pending_zones.append(at)
	Fx.danger_zone(self, at, RADIUS, delay)
	await get_tree().create_timer(delay, false).timeout
	pending_zones.erase(at)
	if is_dead or state == State.DYING:
		return
	Fx.burst(self, at, Color(1.0, 0.6, 0.25), 18, 12.0, 0.2)
	Fx.ring(self, at, Color(1.0, 0.55, 0.25), RADIUS * 1.2, 0.3)
	Fx.flash(self, at, Color(1.0, 0.55, 0.25), 6.0, 9.0, 0.3)
	Game.shake(0.15)
	var player := Game.player as Player
	if is_instance_valid(player) and player.global_position.distance_to(at) < RADIUS:
		player.take_damage(14.0, player.global_position)
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e != null and e != self and not e.is_dead and e.global_position.distance_to(at) < RADIUS:
			e.take_ram(40.0, (e.global_position - at).normalized() * 10.0)


## Up to max_drones at a time, thrown out sideways from the hangars by the engines.
func _launch_drones() -> void:
	var arena := get_tree().current_scene as Arena
	if arena == null:
		return
	var alive := 0
	for n in get_tree().get_nodes_in_group("enemies"):
		if n != self and not (n as Enemy).is_dead:
			alive += 1
	for i in max_drones - alive:
		var out := global_basis.x * (1.0 if i % 2 == 0 else -1.0)
		var p := global_position + out * (5.5 + 0.8 * i) + global_basis.z * 3.0
		p.y = 0.0
		var drone := arena.spawn_enemy_now(load(DRONE_PATH), p.limit_length(Game.ARENA_RADIUS - 2.0))
		drone.linear_velocity = out * 9.0


func _begin_aim() -> void:
	state = State.AIM
	_state_left = aim_time if phase == 2 else aim_time * 0.8
	status_changed.emit()


## Tracks the player, then locks for a moment: that is the cue to get out of the lane.
func _aim_charge(delta: float, player: Player) -> void:
	_steer(Vector3.ZERO, 4.0)
	_state_left -= delta
	if _state_left > 0.4:
		_face(player.global_position, 2.6)
	else:
		angular_velocity.y = 0.0
	_show_lane()
	if _state_left <= 0.0:
		state = State.CHARGE
		_lane.visible = false
		_charge_hit_player = false
		_charge_hits.clear()
		collision_layer = CHARGE_LAYER
		collision_mask = 0
		Game.shake(0.35)
		Fx.flash(self, global_position + global_basis.z * hull_length * 0.5, Color(1.0, 0.5, 0.2), 8.0, 14.0, 0.4)
		status_changed.emit()


func _charge(player: Player) -> void:
	var forward := _forward()
	linear_velocity = linear_velocity.move_toward(forward * charge_speed, 4.0)
	angular_velocity.y = 0.0
	# Whoever is in the way gets hit; dashing or thrusting through it is safe.
	if not _charge_hit_player and not player.is_dead and not player.is_invulnerable() and _hull_covers(player.global_position, 1.0):
		_charge_hit_player = true
		player.take_damage(charge_damage, player.global_position)
		var off := player.global_position - global_position
		var side := off - forward * off.dot(forward)
		side.y = 0.0
		player.apply_push((side.normalized() + forward * 0.6) * 22.0)
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or e == self or e.is_dead or _charge_hits.has(e.get_instance_id()) or not _hull_covers(e.global_position, 0.6):
			continue
		_charge_hits[e.get_instance_id()] = true
		e.take_ram(60.0, forward * 24.0)
	var nose := global_position + forward * hull_length * 0.5
	nose.y = 0.0
	if nose.length() > Game.ARENA_RADIUS - 0.5 and nose.dot(forward) > 0.0:
		_crash(nose)


func _crash(nose: Vector3) -> void:
	linear_velocity = -_forward() * 5.0
	collision_layer = 1 << 2
	collision_mask = (1 << 0) | (1 << 1) | (1 << 2)
	_charges_left -= 1
	Fx.burst(self, nose, Color(0.6, 0.85, 1.0), 40, 18.0, 0.3)
	Fx.ring(self, nose, Color(0.6, 0.85, 1.0), 8.0, 0.4)
	Fx.flash(self, nose, Color(0.6, 0.85, 1.0), 9.0, 16.0, 0.5)
	Game.shake(0.8)
	if phase == 3:
		_ring_volley()
	if _charges_left > 0:
		_begin_aim()
		return
	state = State.STUNNED
	_state_left = stun_time
	status_changed.emit()


func _ring_volley() -> void:
	const COUNT := 16
	var off := randf()
	for i in COUNT:
		var a := TAU * (float(i) + off) / float(COUNT)
		var dir := Vector3(cos(a), 0.0, sin(a))
		_fire_bullet(global_position + dir * 4.0, dir, 9.0, 9.0)
	Fx.flash(self, global_position, Color(1.0, 0.4, 0.2), 6.0, 16.0, 0.3)


func _fire_bullet(origin: Vector3, dir: Vector3, speed: float, damage: float) -> void:
	var bullet: EnemyBullet = BULLET_SCENE.instantiate()
	bullet.velocity = Vector3(dir.x, 0.0, dir.z).normalized() * speed
	bullet.damage = damage
	get_tree().current_scene.add_child(bullet)
	bullet.global_position = Vector3(origin.x, 0.0, origin.z)
	bullet.reset_physics_interpolation()


# --- Helpers -----------------------------------------------------------------------------

func _forward() -> Vector3:
	var f := -global_basis.z
	f.y = 0.0
	return f.normalized()


## True if a world point lies on the wedge hull, with some margin.
func _hull_covers(at: Vector3, margin: float) -> bool:
	var p := global_transform.affine_inverse() * at
	if absf(p.z) > hull_length * 0.5 + margin:
		return false
	return absf(p.x) < hull_width * 0.5 * clampf(p.z / hull_length + 0.5, 0.0, 1.0) + margin


func _build_lane() -> void:
	_lane = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(1.0, 1.0)
	_lane.mesh = plane
	_lane_mat = StandardMaterial3D.new()
	_lane_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_lane_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_lane.material_override = _lane_mat
	_lane.visible = false
	add_child(_lane)


## Red lane on the ground from the nose to the arena edge.
func _show_lane() -> void:
	var f := _forward()
	var nose := global_position + f * hull_length * 0.5
	nose.y = 0.0
	# Distance along f from the nose to the arena circle.
	var b := nose.dot(f)
	var disc := b * b - (nose.length_squared() - Game.ARENA_RADIUS * Game.ARENA_RADIUS)
	var length := maxf(-b + sqrt(maxf(disc, 0.0)), 0.5)
	_lane.visible = true
	_lane.scale = Vector3(hull_width * 0.9, 1.0, length)
	_lane.position = Vector3(0.0, -0.55, -hull_length * 0.5 - length * 0.5)
	var locked := _state_left <= 0.4
	var blink := 0.5 + 0.5 * sin(_age * (40.0 if locked else 14.0))
	_lane_mat.albedo_color = Color(1.8, 0.35, 0.15, (0.4 if locked else 0.16) + 0.14 * blink)


func _update_look() -> void:
	var open := exposed_points()
	var pulse := 0.5 + 0.5 * sin(_age * 6.0)
	for i in _points.size():
		var ring := _points[i].ring as MeshInstance3D
		ring.visible = i in open
		if not ring.visible:
			continue
		ring.scale = Vector3.ONE * lerpf(0.95, 1.15, pulse)
		var left: float = _points[i].hp / _points[i].max
		var col := Color(2.0, 0.5, 0.25).lerp(Color(2.0, 1.4, 0.45), left)
		if state == State.STUNNED:
			col = Color(0.8, 2.2, 2.4)
		(_points[i].ring_mat as StandardMaterial3D).albedo_color = Color(col, lerpf(0.55, 1.0, pulse))
	if phase >= 2 and _points[CORE].hp > 0.0:
		var heat := 6.0 if state == State.STUNNED else (4.0 if phase == 3 else 2.5)
		_core_mat.albedo_color = Color(1.0, 0.45, 0.15) * heat * lerpf(0.7, 1.1, pulse)
	_turret_mat.albedo_color = Color(1.0, 0.35, 0.15) * (3.5 if _mortar_timer < 0.6 else 0.5)


## Core gone: a chain of explosions along the hull, then the kill.
func _start_death() -> void:
	state = State.DYING
	_lane.visible = false
	collision_layer = 0
	collision_mask = 1 << 0
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e != null and e != self and not e.is_dead:
			e.take_damage(9999.0, &"boss")
	Game.slowmo(1.2)
	for i in 7:
		await get_tree().create_timer(0.22, false).timeout
		var p := global_transform * Vector3(randf_range(-2.5, 2.5), 0.5, randf_range(-5.0, 5.0))
		Fx.burst(self, p, Color(1.0, 0.55, 0.2), 26, 14.0, 0.26)
		Fx.flash(self, p, Color(1.0, 0.55, 0.25), 6.0, 12.0, 0.4)
		Game.shake(0.5)
	is_dead = true
	Game.report_kill(self, &"boss")
	died.emit(self)
	Fx.burst(self, global_position, Color(1.0, 0.8, 0.5), 60, 22.0, 0.4)
	Fx.ring(self, global_position, Color(1.0, 0.7, 0.4), 14.0, 0.6)
	Fx.flash(self, global_position, Color(1.0, 0.7, 0.4), 9.0, 26.0, 0.9)
	Fx.shockwave(self, global_position, 14.0, 16.0, self)
	Game.shake(1.0)
	queue_free()
