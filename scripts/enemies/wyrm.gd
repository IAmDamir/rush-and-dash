class_name Wyrm
extends Boss
## Sector 2 boss: an armored engine pulling a long train of cars. Every car can be dashed at
## any time, and one dash along the body cuts through many of them.
## Its jaws guard the front: a head-on dash is bitten and thrown back.
##  - HUNT: it winds after the player. Its cars fire to both sides, one after another.
##  - COIL: it circles the player and tightens. The way out is a dash through its body.
##  - RUN: it marks a lane, races down it, then lies stretched out in a straight line for a
##    moment: the time to dash along it.
##  - With all cars gone the engine loses its armor and races alone, stopping to cool down.
## The train closes up when a car is lost, and gets faster.
## This node sits on the engine. The cars follow the engine's own path.

const BULLET_SCENE: PackedScene = preload("res://scenes/enemies/enemy_bullet.tscn")
const CARS := 9
const HEAD := 9                 ## point index of the engine
const GAP := 2.35               ## distance between cars
const STEP := 0.2               ## distance between two saved points of the path
const FIRE := Color(1.0, 0.5, 0.18)

enum State { ARRIVE, HUNT, COIL, AIM, RUN, STRETCH, COOL, DYING }

@export var car_health: float = 235.0
@export var head_health: float = 1100.0
@export var hunt_speed: float = 11.0
@export var run_speed: float = 33.0
@export var run_damage: float = 20.0
@export var touch_damage: float = 10.0
@export var bullet_damage: float = 8.0
@export var bite_damage: float = 14.0
@export var armored_multiplier: float = 0.5   ## on the engine while it still has cars
@export var stretch_multiplier: float = 1.2
@export var cool_multiplier: float = 1.5
@export var other_damage_multiplier: float = 0.6

var state: State = State.ARRIVE
var phase: int = 1
var run_dir: Vector3 = Vector3.FORWARD

var _path: Array[Vector3] = []             ## where the engine was, newest first, STEP apart
var _cars: Array[Dictionary] = []          ## {node, mat, core, hp, pos, back}: back = distance behind the engine
var _head: Node3D
var _head_hp: float = 0.0
var _core_mat: StandardMaterial3D
var _heading: Vector3 = Vector3.FORWARD
var _speed: float = 0.0
var _state_left: float = 1.6
var _attacks: int = 0
var _runs_left: int = 0
var _coil_center: Vector3 = Vector3.ZERO
var _coil_radius: float = 7.0
var _coil_sign: float = 1.0
var _ripple: float = 2.5
var _touch_wait: float = 0.0
var _trail_wait: float = 0.0
var _age: float = 0.0
var _lane: MeshInstance3D
var _lane_mat: StandardMaterial3D


func _ready() -> void:
	car_health *= health_multiplier
	head_health *= health_multiplier
	super._ready()
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	freeze = true
	collision_layer = 0
	collision_mask = 0
	_head_hp = head_health
	for c in _cars:
		c.hp = car_health
	max_health = head_health + car_health * CARS
	health = max_health


func _build_visual() -> void:
	_head = Node3D.new()
	_head.top_level = true
	_visual.add_child(_head)
	var parts := ShipMeshes.build_wyrm_head(_head)
	_hull_material = parts.hull_mat
	_core_mat = parts.core_mat
	for i in CARS:
		var node := Node3D.new()
		node.top_level = true
		_visual.add_child(node)
		var car := ShipMeshes.build_wyrm_car(node, i == CARS - 1)
		_cars.append({"node": node, "mat": car.hull_mat, "core": car.core_mat, "hp": 1.0, "pos": Vector3.ZERO,
			"back": GAP * (i + 1) + 0.7, "alive": true})
	_lane = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(2.6, 0.02, 1.0)
	_lane.mesh = bm
	_lane_mat = StandardMaterial3D.new()
	_lane_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_lane_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_lane.material_override = _lane_mat
	_lane.top_level = true
	_lane.visible = false
	_lane.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_lane)


# --- What the player and HUD ask ----------------------------------------------------

func is_huge() -> bool:
	return true


func hit_radius() -> float:
	return 1.4


func cars_left() -> int:
	var n := 0
	for c in _cars:
		if c.alive:
			n += 1
	return n


func exposed_points() -> Array[int]:
	var out: Array[int] = []
	if is_dead or state == State.ARRIVE or state == State.DYING:
		return out
	for i in CARS:
		if _cars[i].alive:
			out.append(i)
	out.append(HEAD)
	return out


func point_position(i: int) -> Vector3:
	return Vector3(global_position.x, 0.0, global_position.z) if i == HEAD else _cars[i].pos


func point_radius(i: int) -> float:
	return 0.8 if i == HEAD else 0.6


func dash_bonus() -> float:
	if state == State.COOL:
		return cool_multiplier
	return stretch_multiplier if state == State.STRETCH else 1.0


func point_bonus(i: int) -> float:
	return dash_bonus() * (armored_multiplier if i == HEAD and cars_left() > 0 else 1.0)


## Only while it cools down do the jaws hang open.
func guards_point(i: int, dir: Vector3, lateral: float) -> bool:
	return i == HEAD and state != State.COOL and lateral < 1.7 and dir.dot(_heading) < -0.45


func on_guarded(player: Player, dir: Vector3) -> void:
	var at := global_position + _heading * 1.8
	Fx.burst(self, at, Color(1.0, 0.7, 0.35), 24, 15.0, 0.2)
	Fx.ring(self, at, FIRE, 4.0, 0.3)
	Fx.flash(self, at, FIRE, 7.0, 10.0, 0.3)
	Fx.warp(at, 6.0, 1.7, 0.4)
	Game.shake(0.5)
	Game.hitstop(0.07)
	player.stats["bitten"] = int(player.stats.get("bitten", 0)) + 1
	player.take_damage(bite_damage, at)
	player.apply_push(-dir * 14.0)
	announced.emit("BITTEN: STRIKE FROM THE SIDE OR BEHIND")


func status_text() -> String:
	match state:
		State.DYING:
			return "DERAILED"
		State.STRETCH:
			return "STRETCHED OUT  ·  DASH ALONG IT"
		State.COOL:
			return "COOLING DOWN  ·  STRIKE"
		State.COIL:
			return "IT COILS  ·  DASH OUT THROUGH ITS BODY"
	return "CUT THE TRAIN  ·  CARS: %d" % cars_left() if cars_left() > 0 else "THE ENGINE IS BARE"


func _current_look() -> StringName:
	if state == State.COOL or state == State.STRETCH:
		return &"overheated"
	if state == State.AIM or state == State.COIL:
		return &"stoked"
	return super._current_look()


# --- Damage --------------------------------------------------------------------------

func hit_point(i: int, amount: float) -> bool:
	if is_dead or state == State.ARRIVE or state == State.DYING:
		return false
	if i == HEAD:
		_flash()
		_head_hp = maxf(_head_hp - amount, 0.0)
		_sum_health()
		if _head_hp <= 0.0:
			_derail()
			return true
		return false
	var c := _cars[i]
	if not c.alive:
		return false
	c.hp = maxf(float(c.hp) - amount, 0.0)
	var m: StandardMaterial3D = c.mat
	m.albedo_color = Color(0.62, 0.56, 0.52).lerp(Color(1.3, 0.42, 0.14), 1.0 - float(c.hp) / car_health)
	m.emission_enabled = true
	m.emission = Color.WHITE
	m.emission_energy_multiplier = 2.5
	create_tween().tween_property(m, "emission_energy_multiplier", 0.0, 0.16)
	if c.hp > 0.0:
		_sum_health()
		return false
	_lose_car(i)
	return true


func _sum_health() -> void:
	var sum := _head_hp
	for c in _cars:
		if c.alive:
			sum += float(c.hp)
	health = sum
	status_changed.emit()


func _lose_car(i: int) -> void:
	var c := _cars[i]
	c.alive = false
	(c.node as Node3D).visible = false
	_burst_at(c.pos, 5.0)
	Game.shake(0.45)
	Game.hitstop(0.05)
	var player := Game.player as Player
	if is_instance_valid(player):
		player.refund_dash(0.4)
	_sum_health()
	var due := 3 if cars_left() == 0 else (2 if cars_left() <= 5 else 1)
	if due > phase:
		phase = due
		announced.emit("IT COILS: DASH OUT THROUGH ITS BODY" if phase == 2 else "THE ENGINE RUNS WILD")
		if phase == 3:
			_lane.visible = false
			_runs_left = 3
			_enter(State.HUNT, 1.0)
		else:
			_attacks = 1   # the new attack comes first


func _burst_at(at: Vector3, size: float) -> void:
	Fx.burst(self, at, Color(1.0, 0.65, 0.3), 26, 15.0, 0.28)
	Fx.ring(self, at, FIRE, size, 0.35)
	Fx.flash(self, at, FIRE, 6.0, 11.0, 0.4)
	Fx.warp(at, size + 1.5, 1.4, 0.4)


func burn_point(i: int, amount: float) -> void:
	hit_point(i, amount * (armored_multiplier if i == HEAD and cars_left() > 0 else 1.0))


func take_ram(damage: float, _knockback: Vector3, cause: StringName = &"ram") -> bool:
	return take_damage(damage, cause)


## Blasts, wingmen and shots hit whatever part is closest to the player.
func take_damage(amount: float, _cause: StringName = &"damage") -> bool:
	var player := Game.player as Player
	if amount <= 0.0 or not is_instance_valid(player):
		return false
	var best := -1
	for i in exposed_points():
		if best < 0 or point_position(i).distance_squared_to(player.global_position) < point_position(best).distance_squared_to(player.global_position):
			best = i
	if best >= 0:
		hit_point(best, shown_damage(amount))
	return false


func shown_damage(amount: float) -> float:
	return amount * other_damage_multiplier


# --- Behaviour --------------------------------------------------------------------------

func _enter(next: State, duration: float) -> void:
	state = next
	_state_left = duration
	status_changed.emit()


func _ai(delta: float) -> void:
	if state == State.DYING:
		return
	_age += delta
	_state_left -= delta
	_touch_wait -= delta
	if _path.is_empty():
		_lay_first_path()
	var player := Game.player as Player
	if not is_instance_valid(player) or player.is_dead:
		_lane.visible = false
		_move(_heading.rotated(Vector3.UP, 1.2 * delta), 6.0, delta)
		_place_cars(delta)
		return
	var at := Vector3(global_position.x, 0.0, global_position.z)
	var to := player.global_position - at
	to.y = 0.0
	var pace := hunt_speed * (1.0 + 0.16 * (phase - 1)) * (1.0 + 0.03 * float(CARS - cars_left()))
	match state:
		State.ARRIVE:
			_move(_turned(to, 1.4, delta), pace, delta)
			if _state_left <= 0.0:
				_enter(State.HUNT, 2.6)
		State.HUNT:
			# Winding, never quite at the player: it steers past them.
			var sway := to.normalized().rotated(Vector3.UP, 0.55 * sin(_age * 1.7))
			_move(_turned(sway, 1.5 + 0.35 * phase, delta), pace, delta)
			_fire_ripple(delta)
			if _state_left <= 0.0:
				_attack(player, at)
		State.COIL:
			_coil(delta, player, at, pace)
			_fire_ripple(delta)
		State.AIM:
			# It turns to the lane while the body draws in behind it.
			_move(_turned(run_dir, 6.0, delta), 2.5, delta)
			_show_lane(at)
			if _state_left <= 0.0:
				_lane.visible = false
				_enter(State.RUN, 2.4)
				Game.shake(0.4)
				Fx.flash(self, at, FIRE, 7.0, 12.0, 0.4)
				Fx.warp(at, 8.0, 1.8, 0.5)
		State.RUN:
			_move(run_dir, run_speed, delta)
			_run_trail(delta)
			var r := Vector3(global_position.x, 0.0, global_position.z)
			if _state_left <= 0.0 or (r.length() > Game.ARENA_RADIUS - 2.5 and r.dot(run_dir) > 0.0):
				_end_run()
		State.STRETCH, State.COOL:
			_speed = 0.0
			if _state_left <= 0.0:
				_runs_left = 3
				_enter(State.HUNT, 2.4 - 0.4 * phase)
	_place_cars(delta)
	_touch(player)


func _lay_first_path() -> void:
	var at := Vector3(global_position.x, 0.0, global_position.z)
	_heading = -at.normalized() if at.length() > 1.0 else Vector3.FORWARD
	# Curled up behind the engine, so the whole train starts inside the arena.
	var p := at
	var back := -_heading
	for i in roundi((GAP * (CARS + 2)) / STEP):
		_path.append(p)
		back = back.rotated(Vector3.UP, STEP / 5.0)
		p += back * STEP
	for c in _cars:
		c.pos = _path_point(c.back)
		(c.node as Node3D).global_position = c.pos
		(c.node as Node3D).reset_physics_interpolation()
	_head.global_position = at
	_head.reset_physics_interpolation()


func _turned(to: Vector3, rate: float, delta: float) -> Vector3:
	if to.length_squared() < 0.01:
		return _heading
	var angle := _heading.signed_angle_to(to.normalized(), Vector3.UP)
	return _heading.rotated(Vector3.UP, clampf(angle, -rate * delta, rate * delta))


func _move(dir: Vector3, speed: float, delta: float) -> void:
	_heading = dir.normalized()
	_speed = lerpf(_speed, speed, 1.0 - exp(-6.0 * delta)) if state != State.RUN else speed
	var next := Vector3(global_position.x, 0.0, global_position.z) + _heading * _speed * delta
	global_position = next.limit_length(Game.ARENA_RADIUS - 1.5)
	# Save the path at even steps, however fast the engine goes.
	var at := Vector3(global_position.x, 0.0, global_position.z)
	while at.distance_to(_path[0]) >= STEP:
		_path.push_front(_path[0].move_toward(at, STEP))
	var keep := roundi((GAP * (CARS + 2)) / STEP)
	if _path.size() > keep:
		_path.resize(keep)
	_head.global_position = at
	_head.rotation.y = atan2(-_heading.x, -_heading.z)


func _path_point(back: float) -> Vector3:
	var f := clampf(back / STEP, 0.0, float(_path.size() - 1))
	var i := mini(int(f), _path.size() - 2)
	return _path[i].lerp(_path[i + 1], f - float(i))


func _place_cars(delta: float) -> void:
	var slot := 0
	for c in _cars:
		if not c.alive:
			continue
		slot += 1
		# The rest of the train closes up after a loss.
		c.back = move_toward(float(c.back), GAP * slot + 0.7, 9.0 * delta)
		c.pos = _path_point(c.back)
		var ahead := _path_point(float(c.back) - 0.8) - (c.pos as Vector3)
		var node: Node3D = c.node
		node.global_position = c.pos
		if ahead.length() > 0.05:
			node.rotation.y = lerp_angle(node.rotation.y, atan2(-ahead.x, -ahead.z), 1.0 - exp(-16.0 * delta))


func _attack(player: Player, at: Vector3) -> void:
	_attacks += 1
	if phase == 2 and _attacks % 2 == 0:
		_coil_center = Vector3(player.global_position.x, 0.0, player.global_position.z)
		_coil_radius = 8.0
		var rel := at - _coil_center
		_coil_sign = 1.0 if rel.cross(_heading).y > 0.0 else -1.0
		_enter(State.COIL, 4.4)
		Fx.ring(self, _coil_center, FIRE, 8.0, 0.6)
		Fx.warp(_coil_center, 9.0, -1.0, 0.7)
		return
	_runs_left = maxi(_runs_left, 1) if phase == 3 else 1
	_aim_run(player, at)


func _aim_run(player: Player, at: Vector3) -> void:
	var lead := player.global_position + player.velocity.limit_length(13.0) * 0.25 - at
	lead.y = 0.0
	run_dir = lead.normalized() if lead.length() > 0.5 else _heading
	_enter(State.AIM, 1.0 if phase < 3 else 0.7)


func _show_lane(at: Vector3) -> void:
	var along := at.dot(run_dir)
	var length := -along + sqrt(maxf(along * along - at.length_squared() + Game.ARENA_RADIUS * Game.ARENA_RADIUS, 0.0))
	_lane.visible = true
	_lane.global_transform = Transform3D(Basis(Vector3.UP, atan2(run_dir.x, run_dir.z)), at + run_dir * length * 0.5 + Vector3(0.0, -0.45, 0.0)).scaled_local(Vector3(1.0, 1.0, maxf(length, 0.1)))
	_lane_mat.albedo_color = Color(1.8, 0.45, 0.14, 0.2 + 0.16 * sin(_age * 26.0))


func _end_run() -> void:
	Game.shake(0.45)
	Fx.burst(self, global_position, Color(1.0, 0.7, 0.4), 24, 14.0, 0.24)
	Fx.warp(global_position, 7.0, 1.6, 0.4)
	_runs_left -= 1
	var player := Game.player as Player
	if phase == 3 and _runs_left > 0 and is_instance_valid(player):
		_aim_run(player, Vector3(global_position.x, 0.0, global_position.z))
		return
	if phase == 3:
		_enter(State.COOL, 2.6)
	else:
		_enter(State.STRETCH, 2.1)
	Fx.flash(self, global_position, FIRE, 5.0, 10.0, 0.5)


func _run_trail(delta: float) -> void:
	_trail_wait -= delta
	if _trail_wait <= 0.0:
		_trail_wait = 0.05
		Fx.burst(self, global_position - run_dir * 1.5, FIRE, 5, 5.0, 0.22)
		Fx.flash(self, global_position, FIRE, 2.5, 8.0, 0.25)


## Circles the player, ever closer, until they break out or it is over.
func _coil(delta: float, player: Player, at: Vector3, pace: float) -> void:
	var p := Vector3(player.global_position.x, 0.0, player.global_position.z)
	_coil_center = _coil_center.move_toward(p, 2.2 * delta).limit_length(Game.ARENA_RADIUS - 9.0)
	_coil_radius = move_toward(_coil_radius, 3.6, 1.15 * delta)
	var rel := at - _coil_center
	var angle := atan2(rel.z, rel.x) - _coil_sign * 0.7
	var goal := _coil_center + Vector3(cos(angle), 0.0, sin(angle)) * _coil_radius
	_move(_turned(goal - at, 7.0, delta), pace * 1.75, delta)
	var escaped := p.distance_to(_coil_center) > _coil_radius + 3.0 and _state_left < 3.0
	if _state_left <= 0.0 or escaped:
		_enter(State.HUNT, 1.6)


## Cars fire to both sides one after another, front to back.
func _fire_ripple(delta: float) -> void:
	_ripple -= delta
	if _ripple > 0.0 or cars_left() == 0:
		return
	_ripple = 1.9 if state == State.COIL else 3.0 - 0.5 * phase
	var wait := 0.35
	for i in CARS:
		if not _cars[i].alive:
			continue
		(_cars[i].core as StandardMaterial3D).albedo_color = Color(3.0, 2.0, 0.9)
		_fire_car(i, wait)
		wait += 0.09


func _fire_car(i: int, wait: float) -> void:
	await get_tree().create_timer(wait, false).timeout
	if is_dead or not _cars[i].alive or state == State.DYING:
		return
	var side := (_cars[i].node as Node3D).global_basis.x
	for s: float in [-1.0, 1.0]:
		var d := Vector3(side.x, 0.0, side.z).normalized() * s
		var bullet: EnemyBullet = BULLET_SCENE.instantiate()
		bullet.velocity = d * 11.0
		bullet.damage = bullet_damage
		get_tree().current_scene.add_child(bullet)
		bullet.global_position = (_cars[i].pos as Vector3) + d * 1.4
		bullet.reset_physics_interpolation()


func _touch(player: Player) -> void:
	if player.is_dashing:
		_touch_wait = maxf(_touch_wait, 0.45)
		return
	if _touch_wait > 0.0 or player.is_invulnerable() or state == State.ARRIVE:
		return
	for i in exposed_points():
		var off := player.global_position - point_position(i)
		off.y = 0.0
		if off.length() > (2.4 if i == HEAD else 2.0):
			continue
		_touch_wait = 0.9
		var out := off.normalized() if off.length() > 0.1 else Vector3(-_heading.z, 0.0, _heading.x)
		if state == State.RUN:
			# Thrown off the tracks to the side, not carried along.
			var side := out - run_dir * out.dot(run_dir)
			out = side.normalized() if side.length() > 0.2 else Vector3(-run_dir.z, 0.0, run_dir.x)
			player.take_damage(run_damage if i == HEAD else touch_damage, player.global_position)
			player.apply_push(out * 20.0)
		else:
			player.take_damage(touch_damage, player.global_position)
			player.apply_push(out * 13.0)
		return


func _process(delta: float) -> void:
	var hot := state in [State.STRETCH, State.COOL, State.AIM, State.RUN]
	var beat := 0.5 + 0.5 * sin(_age * (18.0 if hot else 5.0))
	_core_mat.albedo_color = Color(1.0, 0.5, 0.18) * lerpf(1.6, 3.0 if hot else 2.0, beat)
	for i in _cars.size():
		var m: StandardMaterial3D = _cars[i].core
		var glow := Color(1.0, 0.48, 0.16) * (1.3 + 0.5 * sin(_age * 5.0 - i * 0.7) + (1.2 * beat if hot else 0.0))
		m.albedo_color = m.albedo_color.lerp(glow, 1.0 - exp(-5.0 * delta))


func _derail() -> void:
	if state == State.DYING:
		return
	_enter(State.DYING, 0.0)
	_lane.visible = false
	Game.slowmo(1.2)
	for i in CARS:
		if _cars[i].alive:
			_cars[i].alive = false
			_burst_at(_cars[i].pos, 6.0)
			Game.shake(0.4)
			(_cars[i].node as Node3D).visible = false
			await get_tree().create_timer(0.14, false).timeout
	await get_tree().create_timer(0.5, false).timeout
	is_dead = true
	Fx.shockwave(self, global_position, 14.0, 20.0, self)
	Fx.burst(self, global_position, Color(1.0, 0.85, 0.6), 80, 24.0, 0.36)
	Fx.ring(self, global_position, FIRE, 10.0, 0.5)
	Fx.flash(self, global_position, FIRE, 10.0, 18.0, 0.7)
	Fx.warp(global_position, 18.0, 2.4, 0.8)
	Game.report_kill(self, &"boss")
	died.emit(self)
	Game.shake(1.0)
	queue_free()
