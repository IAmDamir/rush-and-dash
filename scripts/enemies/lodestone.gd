class_name Lodestone
extends Boss
## Sector 3 boss, built around rocks: a magnet ship that wears a turning ring of them.
##  - The ring is its armor: a rock in the way stops the dash. But a dash sends that rock flying,
##    and any rock that hits the core hurts far more than the dash does and stuns the ship.
## Rocks that glow hurt. Dark ones only push the player aside.
##  - HURL: it throws rocks at the player. A dash into one sends it straight back.
##  - RECALL: every loose rock is dragged back to the ring, through whoever is in the way.
##  - SPREAD (from 66%): the ring opens wide across the arena, then snaps shut.
##  - STUNNED: the ring stands still and the core takes extra damage.

const ROCK_SCENE: PackedScene = preload("res://scenes/hazards/floating_rock.tscn")
const TINT := Color(0.62, 0.5, 1.0)
const RING := 5.4
const WIDE := 14.0
const CORE_RADIUS := 1.9
const STEP_TIME := 0.5        ## between two thrown rocks

enum State { ARRIVE, ORBIT, HURL, RECALL, SPREAD, STUNNED, DYING }

@export var rock_damage: float = 170.0        ## a rock sent into the core
@export var stun_time: float = 2.0
@export var stun_wait: float = 5.0            ## seconds before it can be stunned again
@export var stunned_multiplier: float = 1.5
@export var other_damage_multiplier: float = 0.6
@export var hurl_speed: float = 27.0
@export var aim_time: float = 0.75
@export var drift_speed: float = 3.6
@export var touch_damage: float = 9.0

var state: State = State.ARRIVE
var phase: int = 1

var _held: Array[Dictionary] = []             ## {rock, a, r}: angle and distance on the ring
var _aimed: Array[Dictionary] = []            ## {rock, left, dir, lane}: about to be thrown
var _state_left: float = 1.4
var _spin: float = 0.0
var _spin_sign: float = 1.0
var _to_throw: int = 0
var _throw_wait: float = 0.0
var _attacks: int = 0
var _raise_wait: float = 0.0
var _stun_ready: float = 0.0
var _touch_wait: float = 0.0
var _pull_wait: float = 0.0
var _age: float = 0.0
var _core_mat: StandardMaterial3D
var _poles: Node3D
var _field: MeshInstance3D
var _field_mat: StandardMaterial3D


func _ready() -> void:
	super._ready()
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	freeze = true
	collision_layer = 0
	collision_mask = 0


func _build_visual() -> void:
	var parts := ShipMeshes.build_lodestone(_visual, CORE_RADIUS)
	_hull_material = parts.hull_mat
	_core_mat = parts.core_mat
	_poles = parts.poles
	# The magnetic field: a thin ring on the floor where the rocks turn.
	_field = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.985
	torus.outer_radius = 1.0
	torus.rings = 64
	torus.ring_segments = 4
	_field.mesh = torus
	_field_mat = StandardMaterial3D.new()
	_field_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_field_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_field.material_override = _field_mat
	_field.position.y = -0.5
	add_child(_field)


# --- What the player and HUD ask ----------------------------------------------------

func is_huge() -> bool:
	return true


func hit_radius() -> float:
	return CORE_RADIUS


func exposed_points() -> Array[int]:
	if is_dead or state == State.ARRIVE or state == State.DYING:
		return []
	return [0]


func point_radius(_i: int) -> float:
	return 1.1


func dash_bonus() -> float:
	return stunned_multiplier if state == State.STUNNED else 1.0


func rocks_wanted() -> int:
	return 4 + phase


func status_text() -> String:
	match state:
		State.DYING:
			return "BROKEN"
		State.STUNNED:
			return "STUNNED  ·  HIT THE CORE"
		State.HURL:
			return "DASH ITS ROCKS BACK AT IT"
		State.RECALL:
			return "IT CALLS ITS ROCKS BACK"
	return "KNOCK ITS ROCKS INTO THE CORE"


func _current_look() -> StringName:
	if state == State.STUNNED:
		return &"overheated"
	if state == State.HURL or state == State.RECALL or state == State.SPREAD:
		return &"magnetized"
	return super._current_look()


# --- Damage --------------------------------------------------------------------------

func hit_point(_i: int, amount: float) -> bool:
	if exposed_points().is_empty():
		return false
	_flash()
	return _lose(amount)


func take_ram(damage: float, _knockback: Vector3, cause: StringName = &"ram") -> bool:
	return take_damage(damage, cause)


func take_damage(amount: float, cause: StringName = &"damage") -> bool:
	if amount <= 0.0 or exposed_points().is_empty():
		return false
	_flash()
	if cause == &"rock":
		_struck_by_rock()
		return _lose(rock_damage)
	return _lose(amount * other_damage_multiplier)


func shown_damage(amount: float) -> float:
	return rock_damage if is_equal_approx(amount, FloatingRock.SHIP_DAMAGE) else amount * other_damage_multiplier


func _lose(amount: float) -> bool:
	health = maxf(health - amount, 0.0)
	status_changed.emit()
	if health <= 0.0:
		_break_apart()
		return true
	return false


func _struck_by_rock() -> void:
	Fx.warp(global_position, 11.0, 2.2, 0.5)
	Fx.flash(self, global_position, Color(1.0, 0.85, 0.6), 9.0, 15.0, 0.4)
	Game.shake(0.6)
	Game.hitstop(0.08)
	if Game.time < _stun_ready or state == State.DYING:
		return
	_stun_ready = Game.time + stun_time + stun_wait
	_drop_aim()
	_enter(State.STUNNED, stun_time)
	var player := Game.player as Player
	if is_instance_valid(player):
		player.refund_dash(1.0)
	announced.emit("STUNNED: HIT THE CORE")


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
	global_rotation = Vector3.ZERO
	_forget_lost_rocks()
	var player := Game.player as Player
	if not is_instance_valid(player) or player.is_dead:
		_drop_aim()
		_turn_ring(delta, 0.5, RING)
		return
	var to := player.global_position - global_position
	to.y = 0.0
	match state:
		State.ARRIVE:
			_raise_rocks(delta, 0.16)
			_turn_ring(delta, 1.2, RING)
			if _state_left <= 0.0:
				_enter(State.ORBIT, 1.8)
		State.ORBIT:
			var speed := drift_speed * (0.85 + 0.15 * phase) * smoothstep(4.0, 9.0, to.length())
			global_position = (global_position + to.normalized() * speed * delta).limit_length(Game.ARENA_RADIUS - 8.0)
			_turn_ring(delta, 0.75 + 0.15 * phase, RING)
			if _state_left <= 0.0 and not _next_phase_due():
				_attack()
		State.HURL:
			_turn_ring(delta, 0.15, RING)
			_hurl(delta, player)
		State.RECALL:
			_turn_ring(delta, 1.1, RING)
			_raise_rocks(delta, 0.35)
			_pull_wait -= delta
			if _pull_wait <= 0.0:
				_pull_wait = 0.3
				Fx.warp(global_position, 15.0, -1.4, 0.4)
				Fx.flash(self, global_position, TINT, 3.0, 11.0, 0.3)
			if _state_left <= 0.0:
				_enter(State.ORBIT, 1.7 - 0.2 * phase)
		State.SPREAD:
			# Out in the first half, back in the second.
			_turn_ring(delta, 0.95, WIDE if _state_left > 1.7 else RING)
			if _state_left <= 0.0:
				_enter(State.ORBIT, 1.6)
		State.STUNNED:
			_turn_ring(delta, 0.0, RING)
			if _state_left <= 0.0:
				_enter(State.ORBIT, 0.6)
				Fx.ring(self, global_position, TINT, 7.0, 0.4)
	_touch(player, to)


func _attack() -> void:
	_attacks += 1
	var step := _attacks % (3 if phase >= 2 else 2)
	if step == 1 and _held.size() >= 2:
		_to_throw = 1 + phase
		_throw_wait = 0.0
		_enter(State.HURL, 9.0)
	elif step == 2:
		_spin_sign = -_spin_sign
		_enter(State.SPREAD, 3.6)
		Fx.ring(self, global_position, TINT, WIDE, 0.8)
		Fx.warp(global_position, WIDE, 1.8, 0.8)
		Game.shake(0.3)
	else:
		_call_rocks_back()


func _next_phase_due() -> bool:
	var due := 3 if health <= max_health * 0.33 else (2 if health <= max_health * 0.66 else 1)
	if due <= phase:
		return false
	phase = due
	_attacks = 1 if phase == 2 else 0
	announced.emit("THE RING OPENS WIDE" if phase == 2 else "OVERCHARGED: MORE ROCKS")
	Fx.ring(self, global_position, TINT, 10.0, 0.5)
	Fx.warp(global_position, 13.0, 2.0, 0.6)
	Game.shake(0.5)
	_enter(State.ORBIT, 1.0)
	return true


# --- Rocks -----------------------------------------------------------------------------------

func _forget_lost_rocks() -> void:
	for i in range(_held.size() - 1, -1, -1):
		var rock: Variant = _held[i].rock
		if not is_instance_valid(rock) or not (rock as FloatingRock).held:
			_held.remove_at(i)


## New rocks appear in the biggest gap of the ring, one at a time.
func _raise_rocks(delta: float, every: float) -> void:
	_raise_wait -= delta
	if _raise_wait > 0.0 or _held.size() >= rocks_wanted():
		return
	_raise_wait = every
	var a := _free_angle()
	var rock: FloatingRock = ROCK_SCENE.instantiate()
	rock.radius = randf_range(1.3, 1.7)
	get_tree().current_scene.add_child(rock)
	rock.global_position = global_position + Vector3(cos(a), 0.0, sin(a)) * RING
	rock.reset_physics_interpolation()
	rock.hold()
	_held.append({"rock": rock, "a": a, "r": RING})
	Fx.burst(self, rock.global_position, TINT, 8, 7.0, 0.16)


func _free_angle() -> float:
	if _held.is_empty():
		return randf() * TAU
	var angles: Array[float] = []
	for h in _held:
		angles.append(fposmod(float(h.a), TAU))
	angles.sort()
	var best := 0.0
	var gap := -1.0
	for i in angles.size():
		var next := angles[(i + 1) % angles.size()] + (TAU if i == angles.size() - 1 else 0.0)
		if next - angles[i] > gap:
			gap = next - angles[i]
			best = angles[i] + gap * 0.5
	return best


func _call_rocks_back() -> void:
	_enter(State.RECALL, 2.4)
	announced.emit("LOOSE ROCKS FLY BACK")
	for n in get_tree().get_nodes_in_group("rocks"):
		var rock := n as FloatingRock
		if rock == null or rock.held or _held.size() >= rocks_wanted():
			continue
		var rel := rock.global_position - global_position
		rock.hold()
		Fx.beam(self, global_position, rock.global_position, TINT, 0.5, true)
		_held.append({"rock": rock, "a": atan2(rel.z, rel.x), "r": Vector2(rel.x, rel.z).length()})


func _turn_ring(delta: float, spin: float, wanted: float) -> void:
	_spin = move_toward(_spin, spin * _spin_sign, 2.2 * delta)
	var n := _held.size()
	for i in n:
		var h := _held[i]
		# Rocks keep their distance from each other: a soft push along the ring.
		var push := 0.0
		for j in n:
			if j != i:
				var d := angle_difference(float(_held[j].a), float(h.a))
				push += signf(d) * maxf(TAU / float(maxi(n, 3)) - absf(d), 0.0)
		h.a = float(h.a) + (_spin + clampf(push, -1.0, 1.0) * 0.9) * delta
		h.r = move_toward(float(h.r), wanted, (13.0 if state != State.SPREAD else 9.0) * delta)
		if not _is_aimed(h.rock):
			(h.rock as FloatingRock).hot = state == State.SPREAD or float(h.r) > RING + 1.0
			(h.rock as FloatingRock).carry_to(global_position + Vector3(cos(h.a), 0.0, sin(h.a)) * float(h.r))


func _is_aimed(rock: FloatingRock) -> bool:
	return _aimed.any(func(x: Dictionary) -> bool: return x.rock == rock)


## Marks one rock after another, shows its lane, throws it.
func _hurl(delta: float, player: Player) -> void:
	_throw_wait -= delta
	if _to_throw > 0 and _throw_wait <= 0.0:
		var pick := _closest_rock(player.global_position)
		if pick == null:
			_to_throw = 0
		else:
			_to_throw -= 1
			_throw_wait = STEP_TIME
			var lane := _make_lane()
			_aimed.append({"rock": pick, "left": aim_time, "dir": Vector3.ZERO, "lane": lane})
			StateLook.apply(pick.visual(), &"magnetized")
			Fx.flash(self, pick.global_position, TINT, 4.0, 8.0, 0.3)
	for i in range(_aimed.size() - 1, -1, -1):
		var x := _aimed[i]
		if not is_instance_valid(x.rock) or not (x.rock as FloatingRock).held:
			(x.lane as Node).queue_free()
			_aimed.remove_at(i)
			continue
		var rock := x.rock as FloatingRock
		x.left = float(x.left) - delta
		if float(x.left) > 0.22 or x.dir == Vector3.ZERO:   # the last moment is fixed: time to react
			var lead := player.global_position + player.velocity.limit_length(13.0) * 0.3 - rock.global_position
			lead.y = 0.0
			x.dir = lead.normalized()
		_show_lane(x.lane, rock.global_position, x.dir)
		if float(x.left) <= 0.0:
			(x.lane as Node).queue_free()
			_aimed.remove_at(i)
			rock.throw_at_player(x.dir, hurl_speed + 2.0 * phase)
			Fx.beam(self, global_position, rock.global_position, TINT, 0.2, true)
			Fx.warp(rock.global_position, 4.0, 1.3, 0.3)
			Game.shake(0.2)
	if _to_throw <= 0 and _aimed.is_empty():
		_enter(State.ORBIT, 2.2)


func _closest_rock(p: Vector3) -> FloatingRock:
	var best: FloatingRock = null
	for h in _held:
		var rock := h.rock as FloatingRock
		if _is_aimed(rock) or float(h.r) > RING + 1.5:
			continue
		if best == null or rock.global_position.distance_squared_to(p) < best.global_position.distance_squared_to(p):
			best = rock
	return best


func _drop_aim() -> void:
	for x in _aimed:
		(x.lane as Node).queue_free()
		if is_instance_valid(x.rock) and (x.rock as FloatingRock).held:
			StateLook.apply((x.rock as FloatingRock).visual(), &"")
	_aimed.clear()
	_to_throw = 0


func _make_lane() -> MeshInstance3D:
	var lane := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(2.2, 0.02, 1.0)
	lane.mesh = bm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lane.material_override = m
	lane.top_level = true
	lane.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(lane)
	return lane


func _show_lane(lane: MeshInstance3D, from: Vector3, dir: Vector3) -> void:
	var length := 24.0
	lane.global_transform = Transform3D(Basis(Vector3.UP, atan2(dir.x, dir.z)), from + dir * length * 0.5 + Vector3(0.0, -0.45, 0.0)).scaled_local(Vector3(1.0, 1.0, length))
	(lane.material_override as StandardMaterial3D).albedo_color = Color(1.5, 0.5, 1.4, 0.18 + 0.12 * sin(_age * 26.0))


func _touch(player: Player, to: Vector3) -> void:
	if player.is_dashing:
		_touch_wait = 0.55
		return
	if to.length() > CORE_RADIUS + 1.3 or state == State.ARRIVE:
		return
	var out := to.normalized() if to.length() > 0.2 else Vector3.BACK
	player.velocity += out * 1.6
	if _touch_wait <= 0.0 and state != State.STUNNED and not player.is_invulnerable():
		_touch_wait = 0.9
		player.take_damage(touch_damage, player.global_position)
		player.apply_push(out * 14.0)


func _process(delta: float) -> void:
	var busy := state in [State.HURL, State.RECALL, State.SPREAD]
	var beat := 0.5 + 0.5 * sin(_age * (20.0 if busy else 4.0))
	_core_mat.albedo_color = TINT * (0.5 if state == State.STUNNED else lerpf(1.5, 3.0 if busy else 2.0, beat))
	_poles.rotate_y(delta * (0.0 if state == State.STUNNED else (4.0 if busy else 0.9)) * _spin_sign)
	var reach := RING
	if not _held.is_empty():
		reach = 0.0
		for h in _held:
			reach += float(h.r) / float(_held.size())
	_field.scale = Vector3(reach, 1.0, reach)
	_field_mat.albedo_color = Color(TINT.r, TINT.g, TINT.b, 0.1 if state == State.STUNNED else 0.3 + 0.25 * beat)


func _break_apart() -> void:
	if state == State.DYING:
		return
	_enter(State.DYING, 0.0)
	_drop_aim()
	Game.slowmo(1.2)
	for h in _held:
		if is_instance_valid(h.rock):
			(h.rock as FloatingRock).punt(Vector3(cos(h.a), 0.0, sin(h.a)))
	_held.clear()
	for i in 3:
		await get_tree().create_timer(0.35, false).timeout
		var at := global_position + Vector3(randf_range(-1.5, 1.5), 0.0, randf_range(-1.5, 1.5))
		Fx.burst(self, at, Color(0.85, 0.8, 1.0), 40, 18.0, 0.3)
		Fx.ring(self, at, TINT, 8.0, 0.45)
		Fx.flash(self, at, TINT, 8.0, 16.0, 0.6)
		Game.shake(0.7)
	is_dead = true
	Fx.shockwave(self, global_position, 14.0, 20.0, self)
	Fx.burst(self, global_position, Color(0.9, 0.85, 1.0), 80, 24.0, 0.36)
	Fx.warp(global_position, 18.0, 2.4, 0.8)
	Game.report_kill(self, &"boss")
	died.emit(self)
	Game.shake(1.0)
	queue_free()
