class_name Player
extends CharacterBody3D
## The player's wedge warship.
## Movement is screen-relative (absolute) at full speed in every direction. The prow turns toward the aim point at a
## limited rate. The dash goes where the prow points.
## The dash passes through enemies, hitting each once and flinging it aside; only
## shields and rocks stop it. Out of a dash, touching an enemy with the side or rear hurts you.
## Thrusters (Shift) spend a third of a charge for a sidestep in the movement direction,
## then leave the ship faster for a moment.
## Dash charges are scarce: every use stops the refill for a moment, so spending in one go and
## then pausing pays more than spending all the time. Upgrades open other supplies.

signal health_changed(current: float, maximum: float)
signal dash_changed(energy: float, max_charges: int)
signal chain_changed(chain: int)
signal died
## A dash was pressed without a full charge.
signal dash_denied
## Charge gained from something other than the slow refill.
signal dash_refunded
signal upgrades_changed

const ENEMY_LAYER := 1 << 2
const BASE_DASH_DAMAGE := 60.0
## The most charge that hits and kills can give back per dash, so no dash is ever free.
const REFUND_PER_DASH := 0.5
const BROADSIDE_SPEED := 34.0
const NEAR_MISS_WAIT := 3.0
const ADRENALINE_TIME := 4.0
const ADRENALINE_MAX := 5
const NOVA_CHAIN := 5
const ENDING := 1.0           ## effects that last seconds blink this long before they end
const ENDING_SHORT := 0.35    ## and the ones that last about one second this long
const BOLT_TIME := 5.0        ## seconds a stolen bolt lasts
const BOLT_DAMAGE := 45.0
const DEFLECT_SPEED := 64.0
const CHARGE_LAYER := 1 << 4   ## the boss while it charges
const WORLD_LAYER := 1 << 0

@export_group("Hull")
@export var hull_length: float = 4.2
@export var hull_width: float = 2.7
@export var hull_height: float = 0.7

@export_group("Movement")
@export var max_speed: float = 13.0
@export var acceleration: float = 42.0
@export var deceleration: float = 18.0
@export var turn_speed: float = 6.0          ## radians per second
@export var agile_turn: float = 3.5          ## turn rate multiplier while the world is slow
@export_range(0.0, 1.0) var side_thrust: float = 1.0     ## speed share when moving sideways to the prow
@export_range(0.0, 1.0) var reverse_thrust: float = 1.0  ## speed share when moving away from the prow

@export_group("Dash")
@export var dash_speed: float = 44.0
@export var dash_duration: float = 0.24
@export var max_dash_charges: int = 2
@export var dash_recharge_time: float = 1.2     ## seconds per charge once it refills
@export var refill_pause: float = 0.6           ## seconds without refill after every use
@export var dash_exit_speed: float = 16.0     ## speed kept after a dash ends

@export_group("Thrusters")
@export var boost_speed: float = 34.0
@export var boost_duration: float = 0.18
@export var boost_cost: float = 0.333        ## in dash charges
@export var slip_time: float = 1.0           ## seconds of extra speed after thrusters
@export var slip_bonus: float = 0.4          ## extra cruise speed at the start, fading out
@export var boost_exit_speed: float = 18.0

@export_group("Ramming")
@export var dash_ram_damage: float = BASE_DASH_DAMAGE       ## one dash kills a basic ship; armored ships lose a plate
@export var cruise_ram_damage: float = 14.0
@export var dash_knockback: float = 30.0
@export var dash_overrun_max: float = 0.15     ## seconds a dash may run on to clear a ship it ends inside

@export_group("Dash sweet spot")
## The dash hits hardest in the middle of its path and on its center line.
@export_range(0.0, 1.0) var dash_ramp_end: float = 0.2     ## fraction of the dash where full strength starts
@export_range(0.0, 1.0) var dash_fade_start: float = 0.7   ## fraction where it starts to fade
@export var dash_min_strength: float = 0.45                ## strength at the very start/end of the dash
@export var dash_core_half: float = 1.2                    ## half-width of the full-strength center line (m)
@export var dash_side_strength: float = 0.55               ## strength for a ship clipped by the hull's flank
@export var dash_side_reach: float = 0.8                   ## how far past the hull edge a clip still counts (m)
@export var cruise_knockback: float = 9.0
@export_range(0.0, 90.0) var prow_half_angle: float = 50.0  ## degrees from the nose that count as a prow hit
@export var side_hit_damage: float = 12.0

@export_group("Tether")
@export var tether_speed_multiplier: float = 0.55   ## cruise and thruster speed while tethered
@export var tether_dash_multiplier: float = 0.6     ## dashes not aimed at the tether ship
@export var tether_pull: float = 9.0

@export_group("Health")
@export var max_health: float = 80.0
@export var hurt_invulnerability: float = 0.6
@export var chain_timeout: float = 2.0

var health: float
var _refund_left: float = REFUND_PER_DASH
var _salvaged: int = 0
var dash_energy: float                        ## dash charges, fractional (0..max_dash_charges)
var chain: int = 0
var is_dashing: bool = false
var is_boosting: bool = false
var is_dead: bool = false

var _dash_time_left: float = 0.0
var _dash_dir: Vector3 = Vector3.FORWARD
var _boost_time_left: float = 0.0
var _slip_left: float = 0.0            ## seconds of thruster after-speed left
var _dash_speed_now: float = 44.0
var _dash_sure: Dictionary = {}        # instance_id -> true, ships that glowed blue when the dash began
var _dash_hits: Dictionary = {}        # instance_id -> true, enemies hit by the current dash
var _dash_overrun: float = 0.0
var _dash_query: PhysicsShapeQueryParameters3D
var _normal_layer: int = 0
var _normal_mask: int = 0
var _collision_shape: CollisionShape3D
var _dash_length_total: float = 0.0
var _dash_start_tip: Vector3 = Vector3.ZERO
var _dash_trail: DashTrail
var _bow_shock: MeshInstance3D        ## glowing cone on the prow while the dash is at full strength
var _bow_shock_mat: StandardMaterial3D
var _was_full: bool = false
var _engine_light: OmniLight3D
## Upgrades taken this run: id -> stacks (see Upgrades).
var upgrades: Dictionary = {}
var _burn_trail: BurnTrail
var _burn_timer: float = 0.0
var _bolt_left: float = 0.0
var _spark_wait: float = 0.0
var _refill_wait: float = 0.0
var _over_left: float = 0.0      ## Overrun: seconds this dash can still be held on
var _dash_over: bool = false     ## Overrun: this dash flies past its normal end
var _follow_left: float = 0.0    ## Follow-Up: seconds in which a thrust is free
var _follow_pressed: bool = false
var _ramming: bool = false       ## Ramjet: the thrusters burn on
var _primed_left: float = 0.0    ## Running Start: seconds in which a dash still hits harder
var _dash_primed: bool = false   ## this dash started in time
## The special state shown on the ship and around it, see StateLook.
var look: StringName = &""
var _resolving_side: bool = false
var _limpets: int = 0           ## Limpet Charges planted by this dash
var _dash_slows: bool = false   ## this dash destroyed something bigger than a drone with a perfect hit
var _dash_slung: bool = false   ## this dash went through a sling web
var _arsenal: Arsenal
var _gauge: ShipGauge
var _adrenaline: int = 0
var _adrenaline_left: float = 0.0
var _barrier_wait: float = 0.0       ## seconds until the Barrier is up again
var _last_stand_used: bool = false
var _near_miss_wait: float = 0.0
var _slow_by: StringName = &""       ## the upgrade that slows time right now
var _slow_total: float = 0.0
var _look_seen: Dictionary = {}      ## look -> when it last showed, so a blink is not a new state
var _tether_source: Node3D = null
var _tether_left: float = 0.0
var _boost_dir: Vector3 = Vector3.BACK
var _invulnerable_until: float = 0.0
var _chain_timer: float = 0.0
var _hit_cooldowns: Dictionary = {}  # instance_id -> seconds left
var _afterimage_timer: float = 0.0
var _aim_point: Vector3 = Vector3.FORWARD * 10.0
var _use_stick_aim: bool = false
## Set by automated playtests to aim at a world point instead of the mouse.
var aim_override: Variant = null
## Counters for automated playtests and balancing.
var stats: Dictionary = {"full_hits": 0, "dashes": 0, "boosts": 0, "prow_hits": 0, "dash_kills": 0, "side_hits": 0, "shield_blocks": 0, "damage_taken": 0.0}
var _time: float = 0.0

var _visual: Node3D
var _hull: MeshInstance3D
var _hull_material: StandardMaterial3D
var _thruster: CPUParticles3D


func _ready() -> void:
	add_to_group("player")
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	collision_layer = 1 << 1               # player
	collision_mask = (1 << 0) | (1 << 2)   # world + enemies
	health = max_health
	dash_energy = float(max_dash_charges)

	var shape := ConvexPolygonShape3D.new()
	shape.points = ShipMeshes.wedge_points(hull_length, hull_width, hull_height)
	$CollisionShape3D.shape = shape
	_collision_shape = $CollisionShape3D
	_normal_layer = collision_layer
	_normal_mask = collision_mask
	_dash_query = PhysicsShapeQueryParameters3D.new()
	_dash_query.shape = shape
	_dash_query.collision_mask = ENEMY_LAYER | CHARGE_LAYER

	_visual = $Visual
	_hull = ShipMeshes.build_player_ship(_visual, hull_length, hull_width, hull_height)
	_hull_material = _hull.material_override
	_build_thruster()
	_engine_light = OmniLight3D.new()
	_engine_light.light_color = Color(0.45, 0.85, 1.0)
	_engine_light.omni_range = 5.0
	_engine_light.light_energy = 0.6
	_engine_light.position = Vector3(0.0, 0.8, hull_length * 0.55)
	add_child(_engine_light)
	_dash_trail = DashTrail.new()
	_dash_trail.ship = self
	_dash_trail.hull_length = hull_length
	_dash_trail.weak = dash_min_strength
	add_child(_dash_trail)
	_build_bow_shock()
	_arsenal = Arsenal.new()
	_arsenal.player = self
	add_child(_arsenal)
	_gauge = ShipGauge.new()
	_gauge.player = self
	add_child(_gauge)

	Game.player = self
	Game.enemy_killed.connect(_on_enemy_killed)
	_emit_all()


func _emit_all() -> void:
	health_changed.emit(health, max_health)
	dash_changed.emit(dash_energy, max_dash_charges)
	chain_changed.emit(chain)


## Stacks of an upgrade the player has (0 if none).
func has_upgrade(id: StringName) -> int:
	return int(upgrades.get(id, 0))


func has_combo(combo: StringName) -> bool:
	return Upgrades.has_combo(upgrades, combo)


## How many crashes a ship thrown by Ricochet causes in a row.
func ricochet_crashes() -> int:
	var n := has_upgrade(&"ricochet")
	return n + 1 if n > 0 else 0


## Damage of one hit of an upgrade, at the level owned.
func power(id: StringName) -> float:
	return Upgrades.hit_damage(id, upgrades)


func barrier_time() -> float:
	return 16.0 if has_upgrade(&"barrier") == 1 else 11.0


## Every ability that has a state right now, for the signs under the ship (AbilityRow).
## share: of the time left, or of the recharge done. count: stacks, 0 = none.
func ability_states() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var slow := _slow_by if Game.is_focused() else &""
	if has_upgrade(&"near_miss") > 0 and slow != &"near_miss":
		out.append(_ability(&"near_miss", _near_miss_wait <= 0.0, 1.0 - _near_miss_wait / NEAR_MISS_WAIT))
	if has_upgrade(&"barrier") > 0:
		out.append(_ability(&"barrier", barrier_ready(), 1.0 - _barrier_wait / barrier_time()))
	if has_upgrade(&"last_stand") > 0 and not _last_stand_used and slow != &"last_stand":
		out.append(_ability(&"last_stand", true, 1.0))
	if slow != &"":
		var left := Game.focus_left()
		_slow_total = maxf(_slow_total, left)
		out.append(_running(slow, left, _slow_total, ENDING_SHORT))
	if _adrenaline > 0:
		out.append(_running(&"adrenaline", _adrenaline_left, ADRENALINE_TIME, ENDING, _adrenaline, ADRENALINE_MAX))
	if has_upgrade(&"nova") > 0 and chain > 0:
		out.append(_running(&"nova", _chain_timer, chain_timeout, 0.6, (chain - 1) % NOVA_CHAIN + 1, NOVA_CHAIN))
	if _primed_left > 0.0 and not is_boosting:
		out.append(_running(&"running_start", _primed_left, Upgrades.PRIMED_TIME, ENDING_SHORT))
	if _follow_left > 0.0:
		out.append(_running(&"follow_up", _follow_left, Upgrades.FOLLOW_TIME, 0.0))
	if _bolt_left > 0.0:
		out.append(_running(&"charged", _bolt_left, BOLT_TIME, ENDING))
	return out


func _ability(id: StringName, is_ready: bool, share: float) -> Dictionary:
	return {"id": id, "ready": is_ready, "active": false, "share": share, "ending": false, "count": 0, "max": 0}


func _running(id: StringName, left: float, total: float, warn: float, count: int = 0, most: int = 0) -> Dictionary:
	return {"id": id, "ready": false, "active": true, "share": left / total, "ending": left < warn, "count": count, "max": most}


func follow_ready() -> bool:
	return _follow_left > 0.0


func gauge_shown() -> bool:
	return _gauge.visible


func chain_left() -> float:
	return _chain_timer


## An ability with a cooldown can be used again: heard, and seen on the ship and the floor.
func _announce_ready(id: StringName) -> void:
	var tint: Color = Upgrades.TYPE_COLORS[Upgrades.type_of(id)]
	Sound.play(&"ready", null, -2.0, 1.35)
	Fx.ring(self, global_position, tint, 4.2, 0.35)
	Fx.flash(self, global_position, tint, 2.5, 6.0, 0.35)


func barrier_ready() -> bool:
	return has_upgrade(&"barrier") > 0 and _barrier_wait <= 0.0


## Movement speed factor: focus (slow motion), Adrenaline.
func pace() -> float:
	var f := 1.0 + Upgrades.ADRENALINE_PACE * _adrenaline
	if Game.is_focused():
		f *= Game.FOCUS_HASTE
	return f


## Starts slow motion from a Reflex upgrade.
func _focus(duration: float, by: StringName, time_scale: float = Game.FOCUS_SCALE) -> void:
	slow_world(duration, true, time_scale)
	_slow_by = by
	_slow_total = Game.focus_left()
	Fx.ring(self, global_position, Color(0.8, 0.6, 1.0), 6.0, 0.25)


## The world crawls while this ship stays quick, until the next dash.
func slow_world(duration: float, heard: bool = true, time_scale: float = Game.FOCUS_SCALE) -> void:
	_slow_by = &""
	Game.focus(duration, time_scale)
	if heard:
		Sound.play(&"slow")


func dash_direction() -> Vector3:
	return _dash_dir


## How much of the dash the prow has flown, 0 to 1.
func dash_progress() -> float:
	var tip := global_position + _dash_dir * hull_length * 0.5
	return (tip - _dash_start_tip).dot(_dash_dir) / maxf(_dash_length_total, 0.01)


## A sling web throws the dash on: further, and at full strength from here.
func sling_dash(share: float) -> void:
	if not is_dashing or _dash_slung:
		return
	_dash_slung = true
	_dash_time_left += dash_duration * share
	_dash_length_total += _dash_speed_now * dash_duration * share
	stats["slings"] = int(stats.get("slings", 0)) + 1


## Something stopped the dash.
func stop_dash(new_velocity: Vector3) -> void:
	if is_dashing:
		_end_dash()
	velocity = new_velocity


func hull_mesh() -> Mesh:
	return _hull.mesh


## Breaking a boss part gives a dash charge back, so attacks keep flowing.
func on_part_destroyed() -> void:
	refund_dash(1.0)


## Re-sends hull and charge values after an upgrade changed them.
func refresh_signals() -> void:
	health = minf(health, max_health)
	dash_energy = minf(dash_energy, float(max_dash_charges))
	_emit_all()


## Wing Formation: one drone on each side for every stack.
func add_wingmen() -> void:
	var rank := get_tree().get_nodes_in_group("wingmen").size() / 2
	for side: float in [-1.0, 1.0]:
		var w := Wingman.new()
		w.add_to_group("wingmen")
		w.player = self
		w.side = side
		w.rank = rank
		get_tree().current_scene.add_child(w)
		w.global_position = global_position
		w.reset_physics_interpolation()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_use_stick_aim = false


func _physics_process(delta: float) -> void:
	if is_dead:
		return
	_time += delta
	_update_cooldowns(delta)
	_update_tether(delta)
	_update_aim()

	if Input.is_action_just_pressed("dash") and not is_dashing:
		if dash_energy >= 1.0:
			_start_dash()
		else:
			dash_denied.emit()
			Sound.play(&"empty")
	elif Input.is_action_just_pressed("boost") and not is_boosting:
		if _follow_left > 0.0:
			_follow_pressed = true
		elif not is_dashing and dash_energy >= boost_cost:
			_start_boost()

	# A Follow-Up pressed inside a ship waits until the dash is out of it.
	if _follow_pressed and not (is_dashing and _inside_a_ship()):
		if is_dashing:
			_end_dash()
		_start_boost(true)

	if is_dashing:
		_process_dash(delta)
	elif is_boosting:
		_process_steering(delta)
		_process_boost(delta)
	else:
		_process_steering(delta)
		_process_thrust(delta)

	_keep_in_arena(delta)

	var pre_velocity := velocity
	move_and_slide()
	global_position.y = 0.0
	if is_dashing:
		_show_dash_strength()
		_dash_through_things()
		_dash_sweep()
	_handle_collisions(pre_velocity)
	_update_thruster()
	_update_look()


# --- Aim and movement ---------------------------------------------------------

func _update_aim() -> void:
	if aim_override != null:
		_aim_point = aim_override
		return
	var stick := Input.get_vector("aim_left", "aim_right", "aim_up", "aim_down")
	if stick.length() > 0.3:
		_use_stick_aim = true
		_aim_point = global_position + Vector3(stick.x, 0.0, stick.y).normalized() * 10.0
		return
	if _use_stick_aim:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var mouse := get_viewport().get_mouse_position()
	var origin := cam.project_ray_origin(mouse)
	var dir := cam.project_ray_normal(mouse)
	var hit: Variant = Plane(Vector3.UP, 0.0).intersects_ray(origin, dir)
	if hit != null:
		_aim_point = hit


func get_forward() -> Vector3:
	return -global_basis.z


## In slow motion and on the deck of a broken boss the ship whips around, and a dash goes
## straight at the aim point, whatever way the prow still faces.
func is_agile() -> bool:
	if Game.is_focused():
		return true
	for n in get_tree().get_nodes_in_group("boss"):
		if (n as Enemy).lets_land():
			return true
	return false


## Where a dash started now would go.
func dash_aim() -> Vector3:
	var to_aim := _aim_point - global_position
	to_aim.y = 0.0
	if to_aim.length() > 0.5:
		var off := absf(angle_difference(rotation.y, atan2(-to_aim.x, -to_aim.z)))
		if off < deg_to_rad(25.0) or is_agile():
			return to_aim.normalized()
	return get_forward()


func aim_point() -> Vector3:
	return _aim_point


func _process_steering(delta: float) -> void:
	var to_aim := _aim_point - global_position
	to_aim.y = 0.0
	if to_aim.length() < 0.5:
		return
	var target_yaw := atan2(-to_aim.x, -to_aim.z)
	rotation.y = rotate_toward(rotation.y, target_yaw, turn_speed * (agile_turn if is_agile() else 1.0) * pace() * delta)


func _process_thrust(delta: float) -> void:
	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var dir := Vector3(input.x, 0.0, input.y)
	if dir.length() > 0.05:
		var along := dir.normalized().dot(get_forward())
		var efficiency: float
		if along >= 0.0:
			efficiency = lerpf(side_thrust, 1.0, along)
		else:
			efficiency = lerpf(side_thrust, reverse_thrust, -along)
		var haste := pace() * (1.0 + slip_bonus * _slip_left / slip_time)
		var speed_cap := max_speed * haste * (tether_speed_multiplier if is_tethered() else 1.0)
		var target := dir.limit_length(1.0) * speed_cap * efficiency
		# Above cruise speed (right after a dash) bleed off speed more gently: momentum.
		var rate := (acceleration if velocity.length() <= max_speed * haste else deceleration) * haste
		velocity = velocity.move_toward(target, rate * delta)
	else:
		velocity = velocity.move_toward(Vector3.ZERO, deceleration * delta)


func _keep_in_arena(delta: float) -> void:
	var flat := Vector3(global_position.x, 0.0, global_position.z)
	var limit := Game.ARENA_RADIUS - 1.5
	var dist := flat.length()
	if dist > limit:
		var outward := flat / dist
		var push := (dist - limit) * 60.0
		velocity -= outward * push * delta
		var out_speed := velocity.dot(outward)
		if dist > Game.ARENA_RADIUS and out_speed > 0.0:
			velocity -= outward * out_speed


# --- Dash ------------------------------------------------------------------------

func _start_dash() -> void:
	# Snap the remaining turn so the dash goes exactly where the player is aiming,
	# as long as the prow is already close to it. Larger turns stay limited (see dash_aim).
	var way := dash_aim()
	rotation.y = atan2(-way.x, -way.z)
	is_boosting = false  # a dash can cancel thrusters: sidestep, then ram
	_dash_primed = _primed_left > 0.0
	_primed_left = 0.0
	is_dashing = true
	Game.end_focus()   # a dash snaps time back to full speed
	_check_near_miss()
	_dash_slows = false
	_dash_slung = false
	_dash_over = false
	_over_left = dash_duration if has_upgrade(&"overrun") > 0 else 0.0
	_follow_left = 0.0
	_follow_pressed = false
	_dash_time_left = dash_duration
	for n in get_tree().get_nodes_in_group("boss"):
		(n as Enemy).on_dash_start(self)
	_dash_dir = get_forward()
	_dash_speed_now = dash_speed
	if is_tethered():
		# Dashing at the tether ship is full power; anywhere else is dragged back.
		var to_src := _tether_source.global_position - global_position
		to_src.y = 0.0
		if _dash_dir.dot(to_src.normalized()) < 0.6:
			_dash_speed_now = dash_speed * tether_dash_multiplier
	velocity = _dash_dir * _dash_speed_now
	_dash_hits.clear()
	_dash_sure.clear()
	for n in get_tree().get_nodes_in_group("enemies"):
		if (n as Enemy).is_flying():
			_dash_sure[n.get_instance_id()] = true
	_limpets = 0
	_dash_overrun = 0.0
	_dash_start_tip = global_position + _dash_dir * hull_length * 0.5
	_dash_length_total = _dash_speed_now * dash_duration
	_was_full = false
	_dash_trail.core = dash_core_half
	_dash_trail.begin_leg()
	_dash_trail.add_point(_dash_start_tip, _dash_dir, dash_min_strength)
	if has_combo(&"double_boom"):
		_dash_shockwave()
	_burn_timer = 0.0
	# Pass through ships: collide with the world (rocks) only, and be invisible to
	# enemies and their bullets. Hits come from _dash_sweep instead.
	collision_layer = 0
	collision_mask = WORLD_LAYER
	_spend(1.0)
	_refund_left = REFUND_PER_DASH
	stats.dashes += 1
	Sound.play(&"dash")
	_afterimage_timer = 0.0
	Game.shake(0.12)
	Fx.ring(self, global_position, Color(0.4, 0.85, 1.0), 2.0, 0.2)
	Fx.flash(self, global_position, Color(0.4, 0.8, 1.0), 2.5, 7.0, 0.2)
	_emit_dash()


func _process_dash(delta: float) -> void:
	_dash_time_left -= delta
	velocity = _dash_dir * _dash_speed_now
	if has_upgrade(&"burn_trail") > 0:
		_leave_fire(delta)
	_afterimage_timer -= delta
	if _afterimage_timer <= 0.0:
		_afterimage_timer = 0.025
		# The trail is bright where the dash is at full strength and dim elsewhere.
		var full := dash_tip_strength() >= 0.99
		var trail := Color(0.55, 1.0, 1.0) if full else Color(0.25, 0.45, 0.8)
		Fx.afterimage(self, _hull.mesh, _hull.global_transform, trail, 0.22 if full else 0.14)
	if _dash_time_left <= 0.0:
		if _holds_on():
			_fly_on(delta)
			return
		# Never stop inside a ship: run on briefly until clear.
		if _dash_overrun < _overrun_limit():
			_dash_overrun += delta
			return
		_end_dash()


## Overrun: the dash button is still down and there is charge to burn.
func _holds_on() -> bool:
	return is_dashing and _over_left > 0.0 and dash_energy > 0.0 and Input.is_action_pressed("dash")


func _fly_on(delta: float) -> void:
	if not _dash_over:
		_dash_over = true
		stats["overruns"] = int(stats.get("overruns", 0)) + 1
		Sound.play(&"thrust", null, 0.0, 1.3)
		Fx.ring(self, global_position, Color(0.55, 1.0, 1.0), 4.0, 0.25)
		Fx.flash(self, global_position, Color(0.5, 0.95, 1.0), 4.0, 9.0, 0.25)
		Game.shake(0.15)
	_over_left -= delta
	_dash_length_total += _dash_speed_now * delta
	_spend(delta / dash_duration)


func _leave_fire(delta: float) -> void:
	_burn_timer -= delta
	if _burn_timer > 0.0:
		return
	_burn_timer = 0.035
	leave_fire_at(global_position)


func leave_fire_at(at: Vector3) -> void:
	if not is_instance_valid(_burn_trail):
		_burn_trail = BurnTrail.new()
		get_tree().current_scene.add_child(_burn_trail)
	_burn_trail.add_patch(at)


## How long this dash may run on: until clear of the ships it is inside of.
func _overrun_limit() -> float:
	var limit := 0.0
	for e in _overlapping_enemies():
		if e.lets_land():
			continue
		limit = maxf(limit, 0.4 if e.is_huge() else dash_overrun_max)
	return limit


func _end_dash() -> void:
	is_dashing = false
	_dash_trail.finish()
	_set_bow_shock(0.0)
	if _dash_slows and has_upgrade(&"bullet_time") > 0:
		_focus(Upgrades.BULLET_TIME, &"bullet_time", Upgrades.BULLET_TIME_SCALE)
		stats["bullet_times"] = int(stats.get("bullet_times", 0)) + 1
	velocity = _dash_dir * dash_exit_speed
	collision_layer = _normal_layer
	collision_mask = _normal_mask
	if _dash_hits.is_empty() and has_upgrade(&"fast_recharge") >= 2:
		refund_dash(0.5)
	_dash_shockwave()


func _dash_shockwave() -> void:
	var waves := has_upgrade(&"shockwave")
	if waves > 0:
		var reach := 3.5 + 1.0 * waves
		_blast(global_position, reach, power(&"shockwave"), Color(0.6, 0.9, 1.0))
		if waves >= 2:
			for n in get_tree().get_nodes_in_group("enemy_bullets"):
				var b := n as EnemyBullet
				if b != null and b.global_position.distance_to(global_position) < reach + 1.0:
					Fx.burst(self, b.global_position, Color(0.6, 0.9, 1.0), 5, 6.0, 0.1)
					b.queue_free()


## A ship set to explode by Chain Reaction went off.
func chain_blast(at: Vector3, radius: float, damage: float) -> void:
	_blast(at, radius, damage, Color(1.0, 0.65, 0.95))


## Damage of a Chain Reaction explosion. Powder Keg makes crash kills hit harder.
func _reaction_damage(crash: bool) -> float:
	var damage := power(&"chain_reaction")
	if crash and has_combo(&"powder_keg"):
		damage = maxf(damage, float(Upgrades.COMBO_DAMAGE[&"powder_keg"]))
	return damage


## Damages and throws back every ship around a point. Never hurts the player.
func _blast(at: Vector3, radius: float, damage: float, color: Color, skip: Enemy = null) -> void:
	Sound.play(&"blast", at)
	Fx.ring(self, at, color, radius, 0.3)
	Fx.flash(self, at, color, 5.0, radius * 2.5, 0.3)
	Game.shake(0.25)
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or e.is_dead or e == skip:
			continue
		var d := e.global_position - at
		d.y = 0.0
		if d.length() < radius + e.hit_radius():
			Fx.number(self, e.global_position, e.shown_damage(damage), color)
			e.take_ram(damage, d.normalized() * 14.0, &"blast")


## Near Miss upgrade: a dash or sidestep right next to an enemy shot slows time.
func _check_near_miss() -> void:
	if has_upgrade(&"near_miss") == 0 or _near_miss_wait > 0.0:
		return
	for n in get_tree().get_nodes_in_group("enemy_bullets"):
		if (n as Node3D).global_position.distance_to(global_position) < 4.0:
			_near_miss_wait = NEAR_MISS_WAIT
			refund_dash(0.34)
			_focus(0.9, &"near_miss")
			return


## Dash strength at a fraction of its path: weak at the start, full in the middle, fading
## at the end. Anything before the prow tip or past the end is weak.
func _strength_along_path(f: float) -> float:
	if f > dash_ramp_end and (_holds_on() or is_dashing and _dash_over):
		return 1.0   # an Overrun does not fade
	if f < 0.0 or f > 1.0:
		return dash_min_strength
	return _strength_along(f)


func _strength_along(f: float) -> float:
	if f < dash_ramp_end:
		return lerpf(dash_min_strength, 1.0, f / maxf(dash_ramp_end, 0.001))
	if f > dash_fade_start:
		return lerpf(1.0, dash_min_strength, clampf((f - dash_fade_start) / maxf(1.0 - dash_fade_start, 0.001), 0.0, 1.0))
	return 1.0


## Strength from how far a ship is from the dash's center line.
func dash_lateral_strength(lateral: float) -> float:
	if lateral <= dash_core_half:
		return 1.0
	var edge := hull_width * 0.5 + dash_side_reach
	return lerpf(1.0, dash_side_strength, clampf((lateral - dash_core_half) / maxf(edge - dash_core_half, 0.01), 0.0, 1.0))


## How far the prow tip would travel in a dash started now.
func predicted_dash_length() -> float:
	var speed := dash_speed
	if is_tethered():
		var to_src := _tether_source.global_position - global_position
		to_src.y = 0.0
		if get_forward().dot(to_src.normalized()) < 0.6:
			speed *= tether_dash_multiplier
	return speed * dash_duration


## Strength with which a dash started now and aimed at `at` would hit it, 0 if it falls short.
## `on_deck`: during a boss run the dash is strong from its first meter.
func dash_strength_at(at: Vector3, on_deck: bool) -> float:
	var to := at - global_position
	to.y = 0.0
	var along := (to.length() - hull_length * 0.5) / maxf(predicted_dash_length(), 0.01)
	if along > 1.0:
		return 0.0
	return _strength_on_deck(along) if on_deck else _strength_along_path(along)


## True if a dash started now would touch a boss part at `at`.
func dash_would_touch(at: Vector3, radius: float) -> bool:
	var to := at - global_position
	to.y = 0.0
	var way := dash_aim()
	var ahead := to.dot(way)
	return ahead > 0.0 and ahead < predicted_dash_length() + hull_length * 0.5 + 0.4 \
		and (to - way * ahead).length() <= hull_width * 0.5 + dash_side_reach + radius


## True if a dash started now would run into a rock or a mine at `at`.
func dash_hits_now(at: Vector3, radius: float) -> bool:
	return not is_dead and dash_energy >= 1.0 and dash_would_touch(at, radius - dash_side_reach)


## On the deck of a broken boss nothing is too close, as long as it lies ahead of the ship.
func _strength_on_deck(along: float) -> float:
	if along > dash_ramp_end or along * predicted_dash_length() < -hull_length * 0.5:
		return _strength_along_path(along)
	return 1.0


func _inside_a_ship() -> bool:
	return _overlapping_enemies().any(func(e: Enemy) -> bool: return not e.lets_land())


func _overlapping_enemies() -> Array[Enemy]:
	var out: Array[Enemy] = []
	_dash_query.transform = _collision_shape.global_transform
	for r in get_world_3d().direct_space_state.intersect_shape(_dash_query, 16):
		var e := r.collider as Enemy
		if e != null and not e.is_dead:
			out.append(e)
	return out


## Hits every ship the dashing hull overlaps that this dash hasn't hit yet.
func _dash_sweep() -> void:
	for n in get_tree().get_nodes_in_group("boss"):
		_dash_weak_points(n as Enemy)
	if not is_dashing:
		return   # landed on a boss's deck
	for enemy in _overlapping_enemies():
		var id := enemy.get_instance_id()
		if enemy.is_huge():
			if not _dash_hits.has(id):
				# Cutting into the hull: sparks, even where there is no weak point.
				_dash_hits[id] = true
				Fx.burst(self, global_position, Color(1.0, 0.8, 0.5), 14, 12.0, 0.14)
				Sound.play(&"crash")
				Game.shake(0.2)
			continue
		if _dash_hits.has(id):
			continue
		_dash_hits[id] = true
		var to_enemy := enemy.global_position - global_position
		to_enemy.y = 0.0
		to_enemy = to_enemy.normalized() if to_enemy.length() > 0.01 else _dash_dir
		_dash_ram(enemy, to_enemy, global_position.lerp(enemy.global_position, 0.5))
		if not is_dashing:
			return  # a shield stopped us


## Hits every open weak point of the boss that the dashing hull reaches this frame. The
## strength is measured at the weak point itself.
func _dash_weak_points(boss: Enemy) -> void:
	for i in boss.dash_points(self):
		var key := "point%d" % i
		if _dash_hits.has(key):
			continue
		var pos := boss.point_position(i)
		var rel := pos - global_position
		rel.y = 0.0
		var ahead := rel.dot(_dash_dir)
		if absf(ahead) > hull_length * 0.5 + 0.4:
			continue
		var radius := boss.point_radius(i)
		var lateral := (rel - _dash_dir * ahead).length()
		if lateral > hull_width * 0.5 + dash_side_reach + radius:
			continue
		_dash_hits[key] = true
		if boss.guards_point(i, _dash_dir, lateral):
			var dir := _dash_dir
			_end_dash()
			velocity = -dir * 18.0
			boss.on_guarded(self, dir)
			return
		var along := (pos - _dash_start_tip).dot(_dash_dir) / maxf(_dash_length_total, 0.01)
		var strength := (_strength_on_deck(along) if boss.lets_land() else _strength_along_path(along)) * dash_lateral_strength(maxf(lateral - radius, 0.0))
		if boss.use_lock():
			strength = 1.0
		var bonus := boss.point_bonus(i)
		var damage := _dash_damage(strength, bonus)
		var broke := boss.hit_point(i, damage)
		boss.on_dash_hit(i, strength >= 0.99, self)
		_dash_hit_feedback(pos, damage, strength >= 0.99, bonus, broke)
		_drop_bolt(pos)
		if strength >= 0.99:
			_fire_broadside(boss)


func _dash_damage(strength: float, bonus: float) -> float:
	var damage := dash_ram_damage * strength * bonus
	if strength >= 0.99:
		damage *= 1.0 + Upgrades.OVERCHARGE_BONUS * has_upgrade(&"overcharge")
		if _adrenaline >= 5 and has_upgrade(&"adrenaline") >= 2:
			damage *= Upgrades.ADRENALINE_BONUS
	if _dash_primed:
		damage *= Upgrades.PRIMED_BONUS
	return damage


func broadside_damage() -> float:
	return power(&"broadside")


## Broadside: a perfect hit fires three shots straight out of each side of the ship.
func _fire_broadside(struck: Enemy) -> void:
	if has_upgrade(&"broadside") == 0:
		return
	var right := Vector3(-_dash_dir.z, 0.0, _dash_dir.x)
	for side: float in [-1.0, 1.0]:
		for k in 3:
			var at := global_position + right * side * hull_width * 0.45 + _dash_dir * (float(k) - 1.0) * 1.3
			PlayerShot.fire(self, at, right * side * BROADSIDE_SPEED, broadside_damage(), Color(1.0, 0.75, 0.4), struck)
		Fx.flash(self, global_position + right * side * 2.0, Color(1.0, 0.7, 0.35), 3.5, 7.0, 0.2)
		if has_upgrade(&"broadside") >= 2:
			PlayerShot.fire(self, global_position + _dash_dir * side * 2.4, _dash_dir * side * BROADSIDE_SPEED * (1.7 if side > 0.0 else 1.0), broadside_damage(), Color(1.0, 0.75, 0.4), struck)
	Fx.warp(global_position, 5.0, 1.2, 0.35)
	stats["broadsides"] = int(stats.get("broadsides", 0)) + 1
	Sound.play(&"broadside")


## Everything the dashing hull sets off on its way that isn't a ship.
func _dash_through_things() -> void:
	for n in get_tree().get_nodes_in_group("dashables"):
		n.call("on_dash", self, _dash_dir)
	var right := Vector3(-_dash_dir.z, 0.0, _dash_dir.x)
	if has_upgrade(&"deflector") > 0:
		var reach := hull_width * 0.5 + 0.9 + 0.7 * has_upgrade(&"deflector")
		for n in get_tree().get_nodes_in_group("enemy_bullets"):
			var b := n as EnemyBullet
			if b == null or b.is_queued_for_deletion():
				continue
			var rel := b.global_position - global_position
			if absf(rel.dot(_dash_dir)) < hull_length * 0.6 and absf(rel.dot(right)) < reach:
				_deflect(b)
	# Mines answer the dash like rocks do: they fly off ahead and are yours from then on.
	for n in get_tree().get_nodes_in_group("mines"):
		var m := n as Mine
		if m == null or m.exploded or m.is_kicked():
			continue
		var rel := m.global_position - global_position
		var ahead := rel.dot(_dash_dir)
		if ahead > 0.0 and ahead < hull_length * 0.62 + 0.9 and absf(rel.dot(right)) < hull_width * 0.5 + 0.9:
			m.kick(_aimed(m.global_position, _dash_dir, 16.0, 22.0))
			stats["kicks"] = int(stats.get("kicks", 0)) + 1


## True if the dashing hull is over a spot this frame, `reach` meters to its sides included.
func dash_touches(at: Vector3, reach: float) -> bool:
	var rel := at - global_position
	rel.y = 0.0
	var ahead := rel.dot(_dash_dir)
	return ahead > -hull_length * 0.4 and ahead < hull_length * 0.62 + reach * 0.5 \
		and (rel - _dash_dir * ahead).length() < hull_width * 0.5 + reach


## A storm's bolt taken along by a dash: it strikes the next ship this ship dashes.
func take_bolt() -> void:
	_bolt_left = BOLT_TIME
	stats["bolts_taken"] = int(stats.get("bolts_taken", 0)) + 1
	Sound.play(&"deflect", null, 0.0, 0.7)
	Fx.burst(self, global_position, Color(0.8, 0.85, 1.0), 14, 10.0, 0.13)
	Game.shake(0.2)


## Sparks jump around the hull and to the floor while it carries a bolt.
func _crackle(delta: float) -> void:
	_spark_wait -= delta
	if _spark_wait > 0.0:
		return
	_spark_wait = 0.09
	var a := randf() * TAU
	var from := global_position + get_forward() * randf_range(-1.6, 1.8)
	Fx.beam(self, from, from + Vector3(cos(a), 0.0, sin(a)) * randf_range(1.6, 2.8), Color(0.75, 0.82, 1.0), 0.12, true)


func _drop_bolt(at: Vector3) -> void:
	if _bolt_left <= 0.0:
		return
	_bolt_left = 0.0
	stats["bolts_used"] = int(stats.get("bolts_used", 0)) + 1
	StormCell.bolt.call_deferred(get_tree().current_scene, Vector3(at.x, 0.0, at.z), 3.0, BOLT_DAMAGE)


## Deflector: throws an enemy shot forward, at a ship near its path if there is one.
func _deflect(b: EnemyBullet) -> void:
	var at := b.global_position
	b.queue_free()
	var dir := _aimed(at, _dash_dir, 22.0, 24.0)
	var shot := PlayerShot.fire(self, at, dir * DEFLECT_SPEED, power(&"deflector"), Color(0.55, 1.0, 1.0))
	shot.pierce = has_upgrade(&"deflector") >= 2
	if has_combo(&"return_to_sender"):
		shot.homing = _locked_ship(at)
	stats["deflects"] = int(stats.get("deflects", 0)) + 1
	Sound.play(&"deflect", at)
	Fx.ring(self, at, Color(0.55, 1.0, 1.0), 1.8, 0.18)
	Fx.flash(self, at, Color(0.55, 1.0, 1.0), 3.0, 6.0, 0.2)
	Fx.warp(at, 2.4, 0.8, 0.25)
	Game.shake(0.08)


func _locked_ship(at: Vector3) -> Enemy:
	var best: Enemy = null
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e != null and e.is_locked() and (best == null
				or e.global_position.distance_squared_to(at) < best.global_position.distance_squared_to(at)):
			best = e
	return best


## True for a ship in this dash's own lane, or already hit by it.
func dash_reaches(e: Enemy) -> bool:
	var rel := e.global_position - global_position
	rel.y = 0.0
	var lateral := (rel - _dash_dir * rel.dot(_dash_dir)).length()
	return _dash_hits.has(e.get_instance_id()) or lateral < hull_width * 0.5 + e.hit_radius() * 0.6


func _dash_ram(enemy: Enemy, to_enemy: Vector3, contact: Vector3) -> void:
	if enemy.blocks_ram(to_enemy):
		_shield_bounce(enemy, to_enemy, contact)
		return
	var bonus := enemy.ram_damage_multiplier(to_enemy)
	var offset := enemy.global_position - global_position
	offset.y = 0.0
	var lateral := (offset - _dash_dir * offset.dot(_dash_dir)).length()
	# Strength depends on where the ship sits on the dash path, exactly as the wake shows.
	var along := (enemy.global_position - _dash_start_tip).dot(_dash_dir) / maxf(_dash_length_total, 0.01)
	var strength := _strength_along_path(along) * dash_lateral_strength(lateral)
	if enemy.is_flying() or _dash_sure.has(enemy.get_instance_id()):
		strength = 1.0   # it shows the blue light, so any dash at it is a perfect one
		stats["juggles"] = int(stats.get("juggles", 0)) + 1
	if _dash_slung:
		strength = 1.0
	if enemy.use_lock():
		strength = 1.0   # Target Lock: this one always lands perfectly
	var full := strength >= 0.99
	var damage := _dash_damage(strength, bonus)
	if full and has_upgrade(&"overcharge") >= 2:
		enemy.uncover()
	var shown := damage * enemy.cover_factor()
	if enemy.is_covered():
		stats["covered_hits"] = int(stats.get("covered_hits", 0)) + 1
	# Fling the ship aside, away from the dash line, and a little forward: bowling pins.
	var side := to_enemy - _dash_dir * to_enemy.dot(_dash_dir)
	var aimed := side.normalized() if side.length() >= 0.15 else Vector3.ZERO
	if aimed == Vector3.ZERO:
		side = Vector3(-_dash_dir.z, 0.0, _dash_dir.x) * (1.0 if randf() < 0.5 else -1.0)
	var push_dir := (side.normalized() * 0.75 + _dash_dir * 0.5).normalized()
	if has_upgrade(&"drop_charges") > 0 and (_limpets == 0 or (has_upgrade(&"drop_charges") >= 2 and _limpets < 4)):
		_limpets += 1
		enemy.plant_charge(power(&"drop_charges"))
		if has_combo(&"event_horizon"):
			GravityWell.open(self, enemy.global_position)
		stats["limpets"] = int(stats.get("limpets", 0)) + 1
	var killed := enemy.take_ram(damage, push_dir * dash_knockback * lerpf(0.6, 1.0, strength))
	var thrown := enemy.ricochet(ricochet_crashes(), null, push_dir if aimed != Vector3.ZERO else Vector3.ZERO)
	if killed:
		stats.dash_kills += 1
		if has_upgrade(&"chain_reaction") > 0:
			if thrown:
				_arm_blast(enemy)   # the wreck goes off where it crashes
			else:
				chain_blast(enemy.global_position, 4.0, _reaction_damage(false))
		if has_upgrade(&"singularity") > 0:
			GravityWell.open(self, enemy.global_position)
	_dash_hit_feedback(contact, shown, full, bonus, killed)
	_drop_bolt(enemy.global_position)
	if full:
		_dash_slows = _dash_slows or (killed and not enemy is Drone)
		if has_upgrade(&"heavy_prow") >= 2 and not enemy is Drone:
			enemy.stagger(1.5)
		_fire_broadside(enemy)


## Chain Reaction on a ship destroyed by a crash, or about to crash as a wreck.
func _arm_blast(ship: Enemy) -> void:
	ship.blast_on_explode = _reaction_damage(true)
	ship.blast_radius = 5.0 if has_combo(&"powder_keg") else 4.0


func _dash_hit_feedback(contact: Vector3, damage: float, full: bool, bonus: float, killed: bool) -> void:
	stats.prow_hits += 1
	if has_upgrade(&"follow_up") > 0:
		_follow_left = Upgrades.FOLLOW_TIME
	if full:
		stats.full_hits += 1
		Sound.play(&"perfect", contact)
		if has_upgrade(&"clean_cut") > 0:
			_earn_refund(Upgrades.HIT_REFUND)
		var col := Color(1.0, 0.85, 0.3) if bonus > 1.0 else Color(0.75, 1.0, 1.0)
		Fx.number(self, contact, damage, col, true)
		Fx.ring(self, contact, Color(0.5, 0.95, 1.0), 4.0, 0.3)
		Fx.burst(self, contact, Color(0.7, 1.0, 1.0), 18, 16.0, 0.16)
		Fx.flash(self, contact, Color(0.55, 0.9, 1.0), 6.0, 9.0, 0.25)
		Game.hitstop(0.085 if killed else 0.06)
		Game.shake(0.5 if killed else 0.35)
	else:
		# A weak hit: duller, smaller feedback so the difference is felt.
		Sound.play(&"hit", contact)
		Fx.number(self, contact, damage, Color(0.6, 0.68, 0.8), false)
		Fx.burst(self, contact, Color(0.45, 0.55, 0.75), 8, 8.0, 0.12)
		Fx.flash(self, contact, Color(0.4, 0.55, 0.9), 2.0, 5.0, 0.15)
		Game.hitstop(0.04 if killed else 0.025)
		Game.shake(0.3 if killed else 0.15)


# --- Thrusters ------------------------------------------------------------------

## `free`: a Follow-Up. It costs nothing, and the world almost stands still while the ship glides.
func _start_boost(free: bool = false) -> void:
	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var dir := Vector3(input.x, 0.0, input.y)
	if dir.length() < 0.2:
		# No direction held: boost along current drift, or straight back from the prow.
		dir = velocity if velocity.length() > 2.0 else -get_forward()
	dir.y = 0.0
	_boost_dir = dir.normalized()
	is_boosting = true
	_boost_time_left = boost_duration
	_ramming = false
	_follow_pressed = false
	_follow_left = 0.0
	if has_upgrade(&"running_start") > 0:
		_primed_left = boost_duration + Upgrades.PRIMED_TIME
	_arsenal.watch_thrust(_boost_dir)
	velocity = _boost_dir * _boost_speed_now()
	if free:
		_focus(boost_duration / Game.FOCUS_SCALE, &"follow_up")
		stats["follow_ups"] = int(stats.get("follow_ups", 0)) + 1
	else:
		_spend(boost_cost)
	stats.boosts += 1
	Sound.play(&"thrust")
	_check_near_miss()
	_burn_timer = 0.0
	_afterimage_timer = 0.0
	Game.shake(0.06)
	Fx.burst(self, global_position - _boost_dir * 1.2, Color(0.7, 0.9, 1.0), 10, 8.0, 0.12)
	_emit_dash()


## A Limpet Charge went off on `carrier`: it hits every other ship around it.
func limpet_blast(carrier: Enemy, damage: float) -> void:
	var at := carrier.global_position
	Fx.burst(self, at, Color(1.0, 0.75, 0.35), 24, 15.0, 0.22)
	Fx.warp(at, 6.5, 1.6, 0.4)
	Game.hitstop(0.03)
	_blast(at, 5.5, damage, Color(1.0, 0.7, 0.3), carrier)
	if has_combo(&"scorched_edge"):
		for i in 7:
			leave_fire_at(at + Vector3(cos(TAU * i / 7.0), 0.0, sin(TAU * i / 7.0)) * 2.2)


func _process_boost(delta: float) -> void:
	_boost_time_left -= delta
	velocity = _boost_dir * _boost_speed_now()
	_afterimage_timer -= delta
	if _afterimage_timer <= 0.0:
		_afterimage_timer = 0.04
		Fx.afterimage(self, _hull.mesh, _hull.global_transform, Color(0.8, 0.9, 1.0), 0.15)
	if _boost_time_left <= 0.0:
		if has_upgrade(&"ramjet") > 0 and dash_energy > 0.0 and Input.is_action_pressed("boost"):
			_burn_on(delta)
			return
		is_boosting = false
		velocity = _boost_dir * boost_exit_speed
		_slip_left = slip_time


## Ramjet: the thrusters keep burning and the ship can be steered. Shots can hit it now.
func _burn_on(delta: float) -> void:
	if not _ramming:
		_ramming = true
		stats["ramjets"] = int(stats.get("ramjets", 0)) + 1
		Sound.play(&"thrust", null, 0.0, 0.75)
	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if input.length() > 0.2:
		var now := atan2(_boost_dir.x, _boost_dir.z)
		var turn := angle_difference(now, atan2(input.x, input.y))
		now += clampf(turn, -Upgrades.RAMJET_TURN * delta, Upgrades.RAMJET_TURN * delta)
		_boost_dir = Vector3(sin(now), 0.0, cos(now))
	velocity = _boost_dir * _boost_speed_now() * Upgrades.RAMJET_SPEED
	stats["ram_seconds"] = snappedf(float(stats.get("ram_seconds", 0.0)) + delta, 0.01)
	_spend(delta * Upgrades.RAMJET_BURN)


## A ship touched while thrusting with a Ramjet, by any side of the hull.
func _ram_touch(enemy: Enemy, to_enemy: Vector3, contact: Vector3) -> void:
	_hit_cooldowns[enemy.get_instance_id()] = 0.6   # one touch, one hit
	var damage := power(&"ramjet")
	Fx.number(self, contact, enemy.shown_damage(damage), Color(1.0, 0.75, 0.35))
	Fx.burst(self, contact, Color(1.0, 0.7, 0.3), 14, 12.0, 0.14)
	Fx.flash(self, contact, Color(1.0, 0.65, 0.3), 3.5, 7.0, 0.2)
	enemy.take_ram(damage, (to_enemy * 0.7 + _boost_dir * 0.5).normalized() * 18.0)
	stats["ram_touches"] = int(stats.get("ram_touches", 0)) + 1
	Sound.play(&"hit", contact)
	Game.hitstop(0.03)
	Game.shake(0.2)


func _boost_speed_now() -> float:
	return boost_speed * (tether_speed_multiplier if is_tethered() else 1.0)


# --- Tether -------------------------------------------------------------------------

func is_tethered() -> bool:
	return _tether_left > 0.0 and is_instance_valid(_tether_source) and not (_tether_source as Enemy).is_dead


func is_tethered_to(source: Node3D) -> bool:
	return is_tethered() and _tether_source == source


func apply_tether(source: Node3D, duration: float) -> void:
	if is_dead:
		return
	_tether_source = source
	_tether_left = duration
	Sound.play(&"hooked")
	Game.shake(0.2)
	_flash_hull(Color(0.4, 1.0, 0.35))


func clear_tether(source: Node3D) -> void:
	if _tether_source == source:
		_tether_source = null
		_tether_left = 0.0
		Fx.ring(self, global_position, Color(0.5, 1.0, 0.4), 2.5, 0.25)


func _update_tether(delta: float) -> void:
	if _tether_left <= 0.0:
		return
	_tether_left -= delta
	if not is_tethered():
		_tether_source = null
		return
	if is_dashing:
		return
	var to_src := _tether_source.global_position - global_position
	to_src.y = 0.0
	if to_src.length() > 4.0:
		velocity += to_src.normalized() * tether_pull * delta


func _emit_dash() -> void:
	dash_changed.emit(dash_energy, max_dash_charges)


## Every use of charge also stops the refill for a moment.
func _spend(amount: float) -> void:
	dash_energy = maxf(dash_energy - amount, 0.0)
	_refill_wait = refill_pause
	_emit_dash()


func is_refilling() -> bool:
	return _refill_wait <= 0.0


func _add_energy(amount: float) -> void:
	var full := int(dash_energy)
	dash_energy = minf(dash_energy + amount, float(max_dash_charges))
	if int(dash_energy) > full:
		Sound.play(&"ready")   # one more whole charge
	_emit_dash()


## Charge earned by playing well, on top of the slow refill.
func refund_dash(amount: float) -> void:
	if amount <= 0.0 or is_dead or dash_energy >= float(max_dash_charges):
		return
	_add_energy(amount)
	stats["refunded"] = snappedf(float(stats.get("refunded", 0.0)) + amount, 0.01)
	Sound.play(&"refund", null, -4.0)
	Fx.ring(self, global_position, Color(0.4, 0.95, 1.0), 2.4, 0.18)
	dash_refunded.emit()


## The gauge shows itself again as soon as the ship flies.
func show_gauge(on: bool) -> void:
	_gauge.visible = on


## Seconds one charge takes to refill, as the build stands.
func refill_time() -> float:
	return dash_recharge_time


## Refunds from hits and kills share one budget per dash.
func _earn_refund(amount: float) -> void:
	var paid := minf(amount, _refund_left)
	_refund_left -= paid
	refund_dash(paid)


func _update_cooldowns(delta: float) -> void:
	_slip_left = maxf(_slip_left - delta, 0.0)
	_primed_left = maxf(_primed_left - delta, 0.0)
	if _bolt_left > ENDING and _bolt_left - delta <= ENDING:
		Sound.play(&"ready", null, -6.0, 0.7)
	_bolt_left = maxf(_bolt_left - delta, 0.0)
	if _bolt_left > 0.0:
		_crackle(delta)
	if not is_dashing:
		_follow_left = maxf(_follow_left - delta, 0.0)
	_refill_wait = maxf(_refill_wait - delta, 0.0)
	if is_refilling() and dash_energy < float(max_dash_charges):
		var rate := pace()
		if Game.is_focused():
			rate /= Game.FOCUS_HASTE   # slow motion makes the ship faster, not its refill
		if Game.is_focused() and has_combo(&"borrowed_time"):
			rate *= 2.0
		_add_energy(delta * rate / dash_recharge_time)
	if _near_miss_wait > 0.0:
		_near_miss_wait = maxf(_near_miss_wait - delta, 0.0)
		if _near_miss_wait <= 0.0:
			_announce_ready(&"near_miss")
	if _barrier_wait > 0.0:
		_barrier_wait = maxf(_barrier_wait - delta, 0.0)
		if _barrier_wait <= 0.0:
			_announce_ready(&"barrier")
	if _adrenaline > 0:
		if _adrenaline_left > ENDING and _adrenaline_left - delta <= ENDING:
			Sound.play(&"ready", null, -6.0, 0.7)
		_adrenaline_left -= delta
		if _adrenaline_left <= 0.0:
			_adrenaline = 0

	for id: int in _hit_cooldowns.keys():
		_hit_cooldowns[id] -= delta
		if _hit_cooldowns[id] <= 0.0:
			_hit_cooldowns.erase(id)

	if chain > 0:
		_chain_timer -= delta
		if _chain_timer <= 0.0:
			chain = 0
			chain_changed.emit(chain)


# --- Ramming -----------------------------------------------------------------------

func _handle_collisions(pre_velocity: Vector3) -> void:
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		if col.get_collider() is FloatingRock and (is_dashing or is_boosting):
			_bounce_off_rock(col)
			continue
		var enemy := col.get_collider() as Enemy
		if enemy == null or enemy.is_dead or enemy.is_huge():   # the boss's hull is just a wall
			continue
		var id := enemy.get_instance_id()
		if _hit_cooldowns.has(id):
			continue
		_hit_cooldowns[id] = 0.25
		var to_enemy := -col.get_normal()
		to_enemy.y = 0.0
		_resolve_contact(enemy, to_enemy.normalized(), col.get_position(), pre_velocity.length())


func _send_rock(rock: FloatingRock, dir: Vector3, at: Vector3) -> void:
	# A rock the boss threw or carries goes back to it more readily.
	rock.punt(_aimed(rock.global_position, dir, 38.0 if rock.hostile or rock.held else 16.0, 24.0))
	stats["rocks_punted"] = int(stats.get("rocks_punted", 0)) + 1
	Sound.play(&"rock")
	Fx.ring(self, at, Color(0.95, 0.9, 1.0), 3.2, 0.25)
	Game.hitstop(0.05)
	Game.shake(0.4)


## A thrown rock meets the prow right after a dash.
func strike_rock(rock: FloatingRock) -> void:
	var way := rock.global_position - global_position
	way.y = 0.0
	_send_rock(rock, way.normalized(), rock.global_position - way.normalized() * rock.radius)
	velocity = -way.normalized() * 3.0


func _bounce_off_rock(col: KinematicCollision3D) -> void:
	var n := col.get_normal()
	n.y = 0.0
	n = n.normalized()
	var dir := _dash_dir if is_dashing else _boost_dir
	if dir.dot(-n) < 0.5:
		return  # glancing contact: just slide along it
	Fx.burst(self, col.get_position(), Color(0.85, 0.8, 0.9), 10, 8.0, 0.14)
	if is_dashing:
		# Like a cue ball: the ship stops, the rock flies.
		_send_rock(col.get_collider() as FloatingRock, dir * 0.6 - n * 0.4, col.get_position())
		_end_dash()
		velocity = n * 3.0
	else:
		velocity = n * 10.0
		Game.shake(0.25)
	is_boosting = false


## Where a rock, mine or shot sent off along `dir` really goes: its path bends to a ship that
## is nearly on it already, within `degrees` and `reach`.
func _aimed(at: Vector3, dir: Vector3, degrees: float, reach: float) -> Vector3:
	var out := dir.normalized()
	var best := cos(deg_to_rad(degrees))
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or e.is_dead or _dash_hits.has(e.get_instance_id()):
			continue
		var to := e.global_position - at
		to.y = 0.0
		var facing := to.normalized().dot(dir.normalized())
		if to.length() < reach and facing > best:
			best = facing
			out = to.normalized()
	return out


## Called by enemies that fly into us (the player may be standing still).
func receive_contact(enemy: Enemy) -> void:
	if is_dead or enemy.is_dead or enemy.is_huge():
		return
	var id := enemy.get_instance_id()
	if _hit_cooldowns.has(id):
		return
	_hit_cooldowns[id] = 0.25
	var to_enemy := enemy.global_position - global_position
	to_enemy.y = 0.0
	var contact := global_position + to_enemy * 0.5
	var rel_speed := (velocity - enemy.linear_velocity).length()
	_resolve_contact(enemy, to_enemy.normalized(), contact, maxf(velocity.length(), rel_speed * 0.5))


func _resolve_contact(enemy: Enemy, to_enemy: Vector3, contact: Vector3, speed: float) -> void:
	if is_dashing:
		if not _dash_hits.has(enemy.get_instance_id()):
			_dash_hits[enemy.get_instance_id()] = true
			_dash_ram(enemy, to_enemy, contact)
		return
	var forward := get_forward()
	var is_prow := forward.dot(to_enemy) >= cos(deg_to_rad(prow_half_angle))

	if is_prow and enemy.blocks_ram(to_enemy):
		_shield_bounce(enemy, to_enemy, contact)
		return

	if enemy.is_crippled():
		# One touch finishes it, whichever side it meets, and it can no longer hurt us.
		Fx.number(self, contact, enemy.health, Color(1.0, 0.75, 0.35))
		Game.hitstop(0.03)
		Game.shake(0.15)
		stats["finishers"] = int(stats.get("finishers", 0)) + 1
		Sound.play(&"hit", contact)
		enemy.take_ram(enemy.health / enemy.cover_factor() + 1.0, to_enemy * cruise_knockback)
		return
	if is_boosting and has_upgrade(&"ramjet") > 0:
		_ram_touch(enemy, to_enemy, contact)
		return
	if is_prow:
		var speed_factor := clampf(speed / max_speed, 0.0, 1.0)
		var damage := cruise_ram_damage * speed_factor
		var knock := cruise_knockback * maxf(speed_factor, 0.3)
		var bonus := enemy.ram_damage_multiplier(to_enemy)
		damage *= bonus
		if has_combo(&"battering_ram"):
			damage *= 2.0
			knock *= 2.4
		var push_dir := (to_enemy * 0.6 + forward * 0.4).normalized()
		if damage >= 1.0:
			var col := Color(1.0, 0.85, 0.3) if bonus > 1.0 else Color(0.7, 0.95, 1.0)
			Fx.number(self, contact, damage * enemy.cover_factor(), col, bonus > 1.0)
		enemy.take_ram(damage, push_dir * knock)
		stats.prow_hits += 1
		Game.shake(0.08)
	else:
		# Side or rear contact: we take the hit.
		var rel_speed := maxf(speed, (velocity - enemy.linear_velocity).length())
		var factor := clampf(rel_speed / max_speed, 0.5, 1.5)
		var base := enemy.contact_damage if enemy.contact_damage > 0.0 else side_hit_damage
		stats.side_hits += 1
		var by: Dictionary = stats.get("side_by", {})
		var key: String = str(enemy.data.id) if enemy.data != null else str(enemy.name)
		by[key] = int(by.get(key, 0)) + 1
		stats["side_by"] = by
		_resolving_side = true
		if has_upgrade(&"momentum_plating") > 0:
			if rel_speed > max_speed * 0.7:
				# Plating turns a fast sideswipe into our hit.
				var plating := float(Upgrades.DAMAGE[&"momentum_plating"])
				Fx.number(self, contact, enemy.shown_damage(plating), Color(0.7, 0.95, 1.0))
				enemy.take_ram(plating, to_enemy * 10.0)
				Fx.burst(self, contact, Color(0.7, 0.95, 1.0), 10, 10.0, 0.12)
			else:
				take_damage(base * factor * 0.5, contact)
		else:
			take_damage(base * factor, contact)
		_resolving_side = false
		enemy.take_ram(4.0, to_enemy * 6.0)
		velocity = -to_enemy * 8.0
		is_boosting = false


func _shield_bounce(enemy: Enemy, to_enemy: Vector3, contact: Vector3) -> void:
	stats.shield_blocks += 1
	Sound.play(&"shield", contact)
	enemy.on_shield_hit(contact, is_dashing)
	# A small shove only: a blocked ram must not stagger the ship like a real hit.
	enemy.apply_central_impulse(to_enemy * (5.0 if is_dashing else 2.0) * enemy.mass / enemy.knockback_resistance)
	if is_dashing:
		_end_dash()
	is_boosting = false
	velocity = -to_enemy * 16.0
	Fx.ring(self, contact, Color(0.5, 0.8, 1.0), 2.5, 0.25)
	Game.shake(0.3)
	Game.hitstop(0.04)


func _on_enemy_killed(enemy: Node3D, cause: StringName) -> void:
	if is_dead:
		return
	chain += 1
	_chain_timer = chain_timeout
	stats["best_chain"] = maxi(int(stats.get("best_chain", 0)), chain)
	if chain >= 2:
		Sound.play(&"chain", null, 0.0, 1.0 + 0.08 * mini(chain, 12))   # a chain climbs in pitch
	chain_changed.emit(chain)
	var ship := enemy as Enemy
	if ship != null and has_upgrade(&"chain_reaction") > 0 and (cause == &"collision" or (cause == &"blast" and has_upgrade(&"chain_reaction") >= 2)):
		_arm_blast(ship)
	if Game.is_focused() and has_upgrade(&"bullet_time") >= 2:
		Game.extend_focus(0.4)
	_earn_refund((ship.dash_refund() if ship != null else 0.0)
		+ (Upgrades.HIT_REFUND if has_upgrade(&"siphon") > 0 else 0.0))
	if has_upgrade(&"salvager") > 0:
		_salvaged += 1
		if _salvaged % 5 == 0:
			heal(1.0)
	if has_upgrade(&"adrenaline") > 0:
		_adrenaline = mini(_adrenaline + 1, ADRENALINE_MAX)
		_adrenaline_left = ADRENALINE_TIME
	var novas := has_upgrade(&"nova")
	if novas > 0 and chain % NOVA_CHAIN == 0:
		_nova()


func _nova() -> void:
	_blast.call_deferred(global_position, 8.0, power(&"nova"), Color(0.85, 0.6, 1.0))
	if has_upgrade(&"nova") >= 2:
		heal(3.0)


# --- Health ---------------------------------------------------------------------------

func is_invulnerable() -> bool:
	return is_dashing or (is_boosting and not _ramming) or _time < _invulnerable_until


func make_safe(duration: float) -> void:
	_invulnerable_until = maxf(_invulnerable_until, _time + duration)


func take_damage(amount: float, at: Vector3) -> void:
	if is_dead or is_invulnerable():
		return
	if barrier_ready():
		_barrier_wait = barrier_time()
		Sound.play(&"barrier")
		_invulnerable_until = _time + 0.4
		Fx.ring(self, global_position, Color(0.5, 1.0, 0.65), 4.0, 0.3)
		Fx.burst(self, at, Color(0.5, 1.0, 0.65), 14, 11.0, 0.14)
		if has_upgrade(&"barrier") >= 2:
			Fx.shockwave(self, global_position, 8.0, 30.0)
		if has_combo(&"reactive_shield"):
			_nova()
		Game.shake(0.2)
		return
	amount *= Game.threat_damage
	var src: Dictionary = stats.get("damage_by", {})
	var key := "side" if _resolving_side else "other"
	src[key] = snappedf(float(src.get(key, 0.0)) + amount, 0.1)
	stats["damage_by"] = src
	health = maxf(health - amount, 0.0)
	stats.damage_taken += amount
	_invulnerable_until = _time + hurt_invulnerability
	health_changed.emit(health, max_health)
	Fx.number(self, at, amount, Color(1.0, 0.4, 0.3))
	Sound.play(&"hurt")
	if health > 0.0 and health <= max_health * ShipGauge.LOW_HULL:
		Sound.play(&"low_hull")
	Fx.burst(self, at, Color(1.0, 0.5, 0.3), 10, 9.0, 0.14)
	Fx.flash(self, at, Color(1.0, 0.3, 0.2), 3.0, 7.0, 0.25)
	Game.shake(0.35)
	Game.hitstop(0.04)
	_flash_hull(Color(1.0, 0.3, 0.2))
	if health <= 0.0:
		if has_upgrade(&"last_stand") > 0 and not _last_stand_used:
			_last_stand_used = true
			health = max_health * 0.25
			_invulnerable_until = _time + 1.5
			health_changed.emit(health, max_health)
			_blast(global_position, 9.0, 60.0, Color(0.5, 1.0, 0.65))
			_focus(1.4, &"last_stand")
		else:
			_die()


## External shove, e.g. a mine blast. Ignored mid-dash so dashes stay reliable.
func apply_push(v: Vector3) -> void:
	if is_dead or is_dashing:
		return
	v.y = 0.0
	velocity += v


## Hull loss from events (not combat): ignores invulnerability and never kills.
func lose_hull(amount: float) -> void:
	if is_dead:
		return
	health = maxf(health - amount, 1.0)
	stats.damage_taken += amount
	health_changed.emit(health, max_health)


func heal(amount: float) -> void:
	if is_dead:
		return
	stats["healed"] = snappedf(float(stats.get("healed", 0.0)) + minf(amount, max_health - health), 0.1)
	health = minf(health + amount, max_health)
	health_changed.emit(health, max_health)


func _flash_hull(color: Color) -> void:
	if _hull_material == null:
		return
	_hull_material.emission_enabled = true
	_hull_material.emission = color
	_hull_material.emission_energy_multiplier = 2.5
	var tw := create_tween()
	tw.tween_property(_hull_material, "emission_energy_multiplier", 0.0, 0.25)


func _die() -> void:
	is_dead = true
	is_dashing = false
	Sound.play(&"explosion")
	_dash_trail.finish()
	_set_bow_shock(0.0)
	is_boosting = false
	velocity = Vector3.ZERO
	collision_layer = 0
	collision_mask = 0
	Fx.burst(self, global_position, Color(0.6, 0.9, 1.0), 40, 18.0, 0.3)
	Fx.burst(self, global_position, Color(1.0, 0.6, 0.3), 30, 12.0, 0.25)
	Fx.ring(self, global_position, Color(1.0, 0.7, 0.4), 7.0, 0.5)
	Fx.flash(self, global_position, Color(1.0, 0.6, 0.35), 5.0, 14.0, 0.6)
	Game.shake(0.9)
	Game.slowmo(0.6)
	_visual.visible = false
	_thruster.emitting = false
	died.emit()
	Game.player_died.emit()


# --- Visual helpers -----------------------------------------------------------------

func _build_thruster() -> void:
	_thruster = CPUParticles3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.35, 0.35)
	_thruster.mesh = quad
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.vertex_color_use_as_albedo = true
	_thruster.material_override = mat
	_thruster.amount = 40
	_thruster.lifetime = 0.35
	_thruster.local_coords = false
	_thruster.direction = Vector3(0, 0, 1)
	_thruster.spread = 12.0
	_thruster.gravity = Vector3.ZERO
	_thruster.initial_velocity_min = 4.0
	_thruster.initial_velocity_max = 7.0
	var grad := Gradient.new()
	grad.set_color(0, Color(0.7, 0.95, 1.0, 0.9))
	grad.set_color(1, Color(0.2, 0.5, 1.0, 0.0))
	_thruster.color_ramp = grad
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 1.0))
	curve.add_point(Vector2(1.0, 0.2))
	_thruster.scale_amount_curve = curve
	_thruster.position = Vector3(0.0, 0.0, hull_length * 0.42)
	_visual.add_child(_thruster)


## Dash strength where the prow tip is right now: what a ship there would take.
func dash_tip_strength() -> float:
	return _strength_along_path(dash_progress())


## Dash visuals that follow its strength: the wake, the cone on the prow, and a pop when
## the prow enters and leaves the full-strength zone.
func _show_dash_strength() -> void:
	var strength := dash_tip_strength()
	var tip := global_position + _dash_dir * hull_length * 0.5
	_dash_trail.add_point(tip, _dash_dir, strength)
	_set_bow_shock(clampf((strength - 0.8) / 0.2, 0.0, 1.0))
	var full := strength >= 0.99
	if full and not _was_full:
		Fx.ring(self, tip, Color(0.6, 1.0, 1.0), 2.3, 0.2)
		Fx.flash(self, tip, Color(0.5, 0.95, 1.0), 4.0, 8.0, 0.22)
		Game.shake(0.1)
	elif _was_full and not full:
		Fx.burst(self, tip, Color(0.5, 0.75, 1.0), 10, 7.0, 0.1)
	_was_full = full


func _build_bow_shock() -> void:
	# A thin V wrapped around the nose.
	var z := -hull_length * 0.5
	var points: Array[Vector3] = [Vector3(0, 0, z - 1.1), Vector3(0, 0, z - 0.45),
		Vector3(1.75, 0, z + 2.5), Vector3(1.1, 0, z + 1.6)]
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [-1.0, 1.0]:
		for k: int in [0, 1, 2, 1, 3, 2]:
			var p := points[k]
			# Bright at the nose, gone at the ends of the V.
			im.surface_set_color(Color(1, 1, 1, 1.0 if k < 2 else 0.0))
			im.surface_add_vertex(Vector3(p.x * side, 0.0, p.z))
	im.surface_end()
	_bow_shock_mat = StandardMaterial3D.new()
	_bow_shock_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_bow_shock_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_bow_shock_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_bow_shock_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_bow_shock_mat.vertex_color_use_as_albedo = true
	_bow_shock = MeshInstance3D.new()
	_bow_shock.mesh = im
	_bow_shock.material_override = _bow_shock_mat
	_bow_shock.position.y = 0.25
	_bow_shock.visible = false
	_visual.add_child(_bow_shock)


func _set_bow_shock(amount: float) -> void:
	_bow_shock.visible = amount > 0.01
	_bow_shock_mat.albedo_color = Color(1.2, 2.6, 2.8, amount)
	_bow_shock.scale = Vector3.ONE * lerpf(0.8, 1.1, amount)


## The one special state the ship shows right now. What endangers the player comes first.
func _current_look() -> StringName:
	if is_tethered():
		return &"hooked"
	if _bolt_left > 0.0:
		return _blink(&"charged", _bolt_left, ENDING)
	if is_boosting and _ramming:
		return &"ramming"
	if is_dashing and _dash_over:
		return &"overrun"
	if is_dashing and _dash_primed:
		return &"primed"
	if _primed_left > 0.0:
		return _blink(&"primed", _primed_left, ENDING_SHORT)
	if Game.is_focused():
		return _blink(&"timeless", Game.focus_left(), ENDING_SHORT)
	if health <= max_health * 0.25:
		return &"failing"
	if _adrenaline >= 3:
		return _blink(&"haste", _adrenaline_left, ENDING)
	return &""


## A state about to end flickers on the hull.
func _blink(state: StringName, left: float, warn: float) -> StringName:
	return &"" if left < warn and fmod(left, 0.16) < 0.07 else state


func _update_look() -> void:
	var now := _current_look()
	var is_new := _time - float(_look_seen.get(now, -9.0)) > 0.3
	_look_seen[now] = _time
	if now == look:
		return
	look = now
	StateLook.apply(_visual, now)
	_engine_light.light_color = StateLook.tint(now) if now != &"" else Color(0.45, 0.85, 1.0)
	if now != &"" and is_new:
		# The world feels the change too: a flash on the floor and a ripple.
		Fx.flash(self, global_position, StateLook.tint(now), 2.5, 7.0, 0.3)
		Fx.warp(global_position, 14.0 if now == &"timeless" else 3.5, 1.4 if now == &"timeless" else 0.7, 0.5)


func _update_thruster() -> void:
	var speed_ratio := velocity.length() / max_speed
	_engine_light.light_energy = 2.5 if is_dashing else 1.8 if _slip_left > 0.0 else lerpf(0.4, 0.9, clampf(speed_ratio, 0.0, 1.0))
	_thruster.emitting = speed_ratio > 0.1 or is_dashing or is_boosting
	_thruster.speed_scale = 1.5 if (is_dashing or is_boosting or _slip_left > 0.0) else lerpf(0.6, 1.0, clampf(speed_ratio, 0.0, 1.0))
