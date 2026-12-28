class_name Player
extends CharacterBody3D
## The player's wedge warship.
## Movement is screen-relative (absolute) at full speed in every direction. The prow turns toward the aim point at a
## limited rate. The dash goes where the prow points.
## The dash passes through enemies, hitting each once and flinging it aside; only
## shields and rocks stop it. Out of a dash, touching an enemy with the side or rear hurts you.
## Thrusters (Shift) spend a third of a charge for a sidestep in the movement direction,
## then leave the ship faster for a moment.
## Dash charges are scarce at first: they refill slowly and only swarm drones refund some.
## The first upgrade of each type opens its own supply (see Upgrades.DRIVE_DESC).

signal health_changed(current: float, maximum: float)
signal dash_changed(energy: float, max_charges: int)
signal chain_changed(chain: int)
signal died
## A dash was pressed without a full charge.
signal dash_denied
## Charge gained from something other than the slow refill.
signal dash_refunded
## First upgrade of a type owned: its charge supply is now active (Upgrades.Type).
signal type_started(type: int)
## Three upgrades of one type owned (Upgrades.Type).
signal type_mastered(type: int)
## Both upgrades of a combo owned (Upgrades.COMBOS).
signal combo_made(combo: StringName)

const ENEMY_LAYER := 1 << 2
const BASE_DASH_DAMAGE := 60.0
## The most charge that hits and kills can give back per dash, so no dash is ever free.
const REFUND_PER_DASH := 0.75
const MINE_SCENE: PackedScene = preload("res://scenes/enemies/mine.tscn")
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
@export_range(0.0, 1.0) var side_thrust: float = 1.0     ## speed share when moving sideways to the prow
@export_range(0.0, 1.0) var reverse_thrust: float = 1.0  ## speed share when moving away from the prow

@export_group("Dash")
@export var dash_speed: float = 44.0
@export var dash_duration: float = 0.24
@export var max_dash_charges: int = 2
@export var dash_recharge_time: float = 2.4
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
var _boost_hits: Dictionary = {}
var _boost_cutting: bool = false
var _resolving_side: bool = false
var _dash_slows: bool = false   ## this dash landed a perfect hit on something bigger than a drone
var _dash_path: Array[Vector3] = []
var _arsenal: Arsenal
var _adrenaline: int = 0
var _adrenaline_left: float = 0.0
var _barrier_wait: float = 0.0       ## seconds until the Barrier is up again
var _last_stand_used: bool = false
var _near_miss_wait: float = 0.0
var _bullet_time_wait: float = 0.0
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
	var gauge := ShipGauge.new()
	gauge.player = self
	add_child(gauge)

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


## True once enough upgrades of a type are owned for its mastery bonus.
func mastered(type: int) -> bool:
	return Upgrades.count_of_type(upgrades, type) >= Upgrades.MASTERY_AT


## True from the first upgrade of a type on: its dash charge supply is active.
func has_drive(type: int) -> bool:
	return Upgrades.count_of_type(upgrades, type) >= 1


func arsenal_multiplier() -> float:
	return Upgrades.ARSENAL_MASTERY if mastered(Upgrades.Type.ARSENAL) else 1.0


func barrier_ready() -> bool:
	return has_upgrade(&"barrier") > 0 and _barrier_wait <= 0.0


## Movement speed factor: focus (slow motion), Adrenaline and Reflex mastery.
func pace() -> float:
	var f := 1.0 + 0.05 * _adrenaline * has_upgrade(&"adrenaline")
	if mastered(Upgrades.Type.REFLEX):
		f *= 1.1
	if Game.is_focused():
		f *= Game.FOCUS_HASTE
	return f


## Starts slow motion from a Reflex upgrade.
func _focus(duration: float, time_scale: float = Game.FOCUS_SCALE) -> void:
	Game.focus(duration * (1.4 if mastered(Upgrades.Type.REFLEX) else 1.0), time_scale)
	Fx.ring(self, global_position, Color(0.8, 0.6, 1.0), 6.0, 0.25)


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


func add_wingmen(count: int) -> void:
	var existing := get_tree().get_nodes_in_group("wingmen").size()
	for i in count:
		var w := Wingman.new()
		w.add_to_group("wingmen")
		w.player = self
		w.angle = TAU * float(existing + i) / float(existing + count)
		get_tree().current_scene.add_child(w)
		w.global_position = global_position
	# Spread everyone evenly.
	var all := get_tree().get_nodes_in_group("wingmen")
	for i in all.size():
		(all[i] as Wingman).angle = TAU * float(i) / float(all.size())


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
	elif Input.is_action_just_pressed("boost") and not is_dashing and not is_boosting and dash_energy >= boost_cost:
		_start_boost()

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
		_dash_sweep()
	_handle_collisions(pre_velocity)
	_update_thruster()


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


## True for a ship in the lane the next dash would take. Automatic weapons leave those to
## the player, so they never steal a kill that was being lined up. Bosses don't count.
func is_lining_up(enemy: Enemy) -> bool:
	if not enemy.can_fall():
		return false
	var dir := _dash_dir if is_dashing else (_aim_point - global_position)
	dir.y = 0.0
	dir = dir.normalized()
	var to := enemy.global_position - global_position
	to.y = 0.0
	var along := to.dot(dir)
	if along < 0.0 or along > dash_speed * dash_duration + 4.0:
		return false
	return (to - dir * along).length() < enemy.hit_radius() + 1.8


func get_forward() -> Vector3:
	return -global_basis.z


func _process_steering(delta: float) -> void:
	var to_aim := _aim_point - global_position
	to_aim.y = 0.0
	if to_aim.length() < 0.5:
		return
	var target_yaw := atan2(-to_aim.x, -to_aim.z)
	rotation.y = rotate_toward(rotation.y, target_yaw, turn_speed * pace() * delta)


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
	# as long as the prow is already close to it. Larger turns stay limited.
	var to_aim := _aim_point - global_position
	to_aim.y = 0.0
	if to_aim.length() > 0.5:
		var target_yaw := atan2(-to_aim.x, -to_aim.z)
		if absf(angle_difference(rotation.y, target_yaw)) < deg_to_rad(25.0):
			rotation.y = target_yaw
	is_boosting = false  # a dash can cancel thrusters: sidestep, then ram
	_boost_cutting = false   # the dash sets its own pass-through collision below
	is_dashing = true
	Game.end_focus()   # a dash snaps time back to full speed
	_check_near_miss()
	_dash_slows = false
	_dash_path.clear()
	_dash_time_left = dash_duration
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
	dash_energy -= 1.0
	_refund_left = REFUND_PER_DASH
	stats.dashes += 1
	_afterimage_timer = 0.0
	Game.shake(0.12)
	Fx.ring(self, global_position, Color(0.4, 0.85, 1.0), 2.0, 0.2)
	Fx.flash(self, global_position, Color(0.4, 0.8, 1.0), 2.5, 7.0, 0.2)
	_emit_dash()


func _process_dash(delta: float) -> void:
	_dash_time_left -= delta
	velocity = _dash_dir * _dash_speed_now
	_dash_path.append(global_position)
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
		# Never stop inside a ship: run on briefly until clear.
		if _dash_overrun < _overrun_limit():
			_dash_overrun += delta
			return
		_end_dash()


func _leave_fire(delta: float) -> void:
	_burn_timer -= delta
	if _burn_timer > 0.0:
		return
	_burn_timer = 0.035
	if not is_instance_valid(_burn_trail):
		_burn_trail = BurnTrail.new()
		get_tree().current_scene.add_child(_burn_trail)
	_burn_trail.add_patch(global_position)


## How long this dash may run on: until clear of the ships it is inside of.
func _overrun_limit() -> float:
	var limit := 0.0
	for e in _overlapping_enemies():
		limit = maxf(limit, 0.4 if e.is_huge() else dash_overrun_max)
	return limit


func _end_dash() -> void:
	is_dashing = false
	_dash_trail.finish()
	_set_bow_shock(0.0)
	if has_upgrade(&"echo") > 0 and _dash_path.size() > 3:
		var echo := DashEcho.new()
		echo.player = self
		echo.path = _dash_path.duplicate()
		echo.damage = _dash_damage(1.0, 1.0) * Upgrades.ECHO_SHARE
		get_tree().current_scene.add_child(echo)
	if _dash_slows and has_upgrade(&"bullet_time") > 0 and _bullet_time_wait <= 0.0:
		_bullet_time_wait = Upgrades.BULLET_TIME_WAIT
		_focus(Upgrades.bullet_time_length(has_upgrade(&"bullet_time")), Upgrades.BULLET_TIME_SCALE)
		stats["bullet_times"] = int(stats.get("bullet_times", 0)) + 1
	velocity = _dash_dir * dash_exit_speed
	collision_layer = _normal_layer
	collision_mask = _normal_mask
	_dash_shockwave()


func _dash_shockwave() -> void:
	var waves := has_upgrade(&"shockwave")
	if waves > 0:
		_blast(global_position, 3.5 + 1.0 * waves, float(Upgrades.DAMAGE[&"shockwave"]) * waves, Color(0.6, 0.9, 1.0))


## A ship set to explode by Chain Reaction went off.
func chain_blast(at: Vector3, radius: float, damage: float) -> void:
	_blast(at, radius, damage, Color(1.0, 0.65, 0.95))


## Damage of a Chain Reaction explosion. Powder Keg makes crash kills hit harder.
func _reaction_damage(crash: bool) -> float:
	var damage := float(Upgrades.DAMAGE[&"chain_reaction"]) * has_upgrade(&"chain_reaction")
	if crash and has_combo(&"powder_keg"):
		damage = maxf(damage, float(Upgrades.COMBO_DAMAGE[&"powder_keg"]))
	return damage


## Damages and throws back every ship around a point. Never hurts the player.
func _blast(at: Vector3, radius: float, damage: float, color: Color) -> void:
	Fx.ring(self, at, color, radius, 0.3)
	Fx.flash(self, at, color, 5.0, radius * 2.5, 0.3)
	Game.shake(0.25)
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or e.is_dead:
			continue
		var d := e.global_position - at
		d.y = 0.0
		if d.length() < radius + e.hit_radius():
			Fx.number(self, e.global_position, e.shown_damage(damage), color)
			e.take_ram(damage, d.normalized() * 14.0)


## Near Miss upgrade: a dash or sidestep right next to an enemy shot slows time.
func _check_near_miss() -> void:
	if has_upgrade(&"near_miss") == 0 or _near_miss_wait > 0.0:
		return
	for n in get_tree().get_nodes_in_group("enemy_bullets"):
		if (n as Node3D).global_position.distance_to(global_position) < 4.0:
			_near_miss_wait = 1.5
			refund_dash(0.34)
			_focus(0.9)
			return


## Dash strength at a fraction of its path: weak at the start, full in the middle, fading
## at the end. Anything before the prow tip or past the end is weak.
func _strength_along_path(f: float) -> float:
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
	for enemy in _overlapping_enemies():
		var id := enemy.get_instance_id()
		if enemy.is_huge():
			if not _dash_hits.has(id):
				# Cutting into the hull: sparks, even where there is no weak point.
				_dash_hits[id] = true
				Fx.burst(self, global_position, Color(1.0, 0.8, 0.5), 14, 12.0, 0.14)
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
	for i in boss.exposed_points():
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
		var along := (pos - _dash_start_tip).dot(_dash_dir) / maxf(_dash_length_total, 0.01)
		var strength := _strength_along_path(along) * dash_lateral_strength(maxf(lateral - radius, 0.0))
		var bonus := boss.dash_bonus()
		var damage := _dash_damage(strength, bonus)
		var broke := boss.hit_point(i, damage)
		_dash_hit_feedback(pos, damage, strength >= 0.99, bonus, broke)
		if strength >= 0.99:
			_dash_slows = true
			_launch_seekers(boss)


func _dash_damage(strength: float, bonus: float) -> float:
	var damage := dash_ram_damage * strength * bonus
	if strength >= 0.99:
		damage *= 1.0 + Upgrades.OVERCHARGE_BONUS * has_upgrade(&"overcharge")
	if mastered(Upgrades.Type.DASH):
		damage *= Upgrades.DASH_MASTERY
	return damage


func _launch_seekers(from: Enemy) -> void:
	for i in has_upgrade(&"seekers"):
		var side := Vector3(-_dash_dir.z, 0.0, _dash_dir.x) * (1.0 if i % 2 == 0 else -1.0)
		Seeker.launch(self, global_position, side + _dash_dir * 0.3, from)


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
	var full := strength >= 0.99
	var damage := _dash_damage(strength, bonus)
	var shown := damage * enemy.cover_factor()
	if enemy.is_covered():
		stats["covered_hits"] = int(stats.get("covered_hits", 0)) + 1
	# Fling the ship aside, away from the dash line, and a little forward: bowling pins.
	var side := to_enemy - _dash_dir * to_enemy.dot(_dash_dir)
	if side.length() < 0.15:
		side = Vector3(-_dash_dir.z, 0.0, _dash_dir.x) * (1.0 if randf() < 0.5 else -1.0)
	var push_dir := (side.normalized() * 0.75 + _dash_dir * 0.5).normalized()
	var killed := enemy.take_ram(damage, push_dir * dash_knockback * lerpf(0.6, 1.0, strength))
	var thrown := enemy.ricochet(ricochet_crashes())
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
	if full:
		_dash_slows = _dash_slows or not enemy is Drone
		_launch_seekers(enemy)


## Chain Reaction on a ship destroyed by a crash, or about to crash as a wreck.
func _arm_blast(ship: Enemy) -> void:
	ship.blast_on_explode = _reaction_damage(true)
	ship.blast_radius = 5.0 if has_combo(&"powder_keg") else 4.0


func _dash_hit_feedback(contact: Vector3, damage: float, full: bool, bonus: float, killed: bool) -> void:
	stats.prow_hits += 1
	if full:
		stats.full_hits += 1
		if has_drive(Upgrades.Type.DASH):
			_earn_refund(Upgrades.DRIVE_REFUND)
		var col := Color(1.0, 0.85, 0.3) if bonus > 1.0 else Color(0.75, 1.0, 1.0)
		Fx.number(self, contact, damage, col, true)
		Fx.ring(self, contact, Color(0.5, 0.95, 1.0), 4.0, 0.3)
		Fx.burst(self, contact, Color(0.7, 1.0, 1.0), 18, 16.0, 0.16)
		Fx.flash(self, contact, Color(0.55, 0.9, 1.0), 6.0, 9.0, 0.25)
		Game.hitstop(0.085 if killed else 0.06)
		Game.shake(0.5 if killed else 0.35)
	else:
		# A weak hit: duller, smaller feedback so the difference is felt.
		Fx.number(self, contact, damage, Color(0.6, 0.68, 0.8), false)
		Fx.burst(self, contact, Color(0.45, 0.55, 0.75), 8, 8.0, 0.12)
		Fx.flash(self, contact, Color(0.4, 0.55, 0.9), 2.0, 5.0, 0.15)
		Game.hitstop(0.04 if killed else 0.025)
		Game.shake(0.3 if killed else 0.15)


# --- Thrusters ------------------------------------------------------------------

func _start_boost() -> void:
	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var dir := Vector3(input.x, 0.0, input.y)
	if dir.length() < 0.2:
		# No direction held: boost along current drift, or straight back from the prow.
		dir = velocity if velocity.length() > 2.0 else -get_forward()
	dir.y = 0.0
	_boost_dir = dir.normalized()
	is_boosting = true
	_boost_time_left = boost_duration
	_boost_cutting = has_upgrade(&"thruster_blades") > 0
	if _boost_cutting:
		_boost_hits.clear()
		collision_layer = 0
		collision_mask = WORLD_LAYER
	velocity = _boost_dir * _boost_speed_now()
	dash_energy -= boost_cost
	stats.boosts += 1
	_check_near_miss()
	_burn_timer = 0.0
	if has_upgrade(&"drop_charges") > 0:
		drop_mine(global_position)
	_afterimage_timer = 0.0
	Game.shake(0.06)
	Fx.burst(self, global_position - _boost_dir * 1.2, Color(0.7, 0.9, 1.0), 10, 8.0, 0.12)
	_emit_dash()


## Drop Charges: a mine that only enemies set off.
func drop_mine(at: Vector3) -> void:
	var mine: Mine = MINE_SCENE.instantiate()
	mine.friendly = true
	mine.arm_time = 0.25
	mine.enemy_damage = float(Upgrades.DAMAGE[&"drop_charges"]) * has_upgrade(&"drop_charges") * arsenal_multiplier()
	get_tree().current_scene.add_child(mine)
	mine.global_position = Vector3(at.x, 0.0, at.z)


func _process_boost(delta: float) -> void:
	if has_combo(&"scorched_edge"):
		_leave_fire(delta)
	_boost_time_left -= delta
	velocity = _boost_dir * _boost_speed_now()
	_afterimage_timer -= delta
	if _afterimage_timer <= 0.0:
		_afterimage_timer = 0.04
		Fx.afterimage(self, _hull.mesh, _hull.global_transform, Color(1.0, 0.8, 0.5) if _boost_cutting else Color(0.8, 0.9, 1.0), 0.15)
	if _boost_cutting:
		for e in _overlapping_enemies():
			if _boost_hits.has(e.get_instance_id()) or e.is_huge():
				continue
			_boost_hits[e.get_instance_id()] = true
			var side := e.global_position - global_position
			side.y = 0.0
			var cut := float(Upgrades.DAMAGE[&"thruster_blades"]) * arsenal_multiplier()
			Fx.number(self, e.global_position, e.shown_damage(cut), Color(1.0, 0.8, 0.5))
			e.take_ram(cut, side.normalized() * 10.0)
			Fx.burst(self, e.global_position, Color(1.0, 0.8, 0.5), 10, 10.0, 0.12)
			Game.hitstop(0.03)
	if _boost_time_left <= 0.0:
		is_boosting = false
		velocity = _boost_dir * boost_exit_speed
		_slip_left = slip_time
		_end_boost_cutting()


func _end_boost_cutting() -> void:
	if _boost_cutting:
		_boost_cutting = false
		if not is_dashing:
			collision_layer = _normal_layer
			collision_mask = _normal_mask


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


func _add_energy(amount: float) -> void:
	dash_energy = minf(dash_energy + amount, float(max_dash_charges))
	_emit_dash()


## Charge earned by playing well, on top of the slow refill.
func refund_dash(amount: float) -> void:
	if amount <= 0.0 or is_dead or dash_energy >= float(max_dash_charges):
		return
	_add_energy(amount)
	stats["refunded"] = snappedf(float(stats.get("refunded", 0.0)) + amount, 0.01)
	Fx.ring(self, global_position, Color(0.4, 0.95, 1.0), 2.4, 0.18)
	dash_refunded.emit()


## Refunds from hits and kills share one budget per dash.
func _earn_refund(amount: float) -> void:
	var paid := minf(amount, _refund_left)
	_refund_left -= paid
	refund_dash(paid)


func _update_cooldowns(delta: float) -> void:
	_slip_left = maxf(_slip_left - delta, 0.0)
	if dash_energy < float(max_dash_charges):
		var rate := pace()
		if Game.is_focused():
			rate /= Game.FOCUS_HASTE   # slow motion makes the ship faster, not its refill
		if has_drive(Upgrades.Type.ARSENAL):
			rate *= 1.4
		if has_drive(Upgrades.Type.HULL):
			rate *= 1.15
		if Game.is_focused() and has_combo(&"borrowed_time"):
			rate *= 2.0
		_add_energy(delta * rate / dash_recharge_time)
	_near_miss_wait = maxf(_near_miss_wait - delta, 0.0)
	_bullet_time_wait = maxf(_bullet_time_wait - delta, 0.0)
	_barrier_wait = maxf(_barrier_wait - delta, 0.0)
	if _adrenaline > 0:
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


func _bounce_off_rock(col: KinematicCollision3D) -> void:
	var n := col.get_normal()
	n.y = 0.0
	n = n.normalized()
	var dir := _dash_dir if is_dashing else _boost_dir
	if dir.dot(-n) < 0.5:
		return  # glancing contact: just slide along it
	if is_dashing:
		_end_dash()
	is_boosting = false
	_end_boost_cutting()
	velocity = n * 10.0
	Fx.burst(self, col.get_position(), Color(0.85, 0.8, 0.9), 10, 8.0, 0.14)
	Game.shake(0.25)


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
		enemy.take_ram(enemy.health / enemy.cover_factor() + 1.0, to_enemy * cruise_knockback)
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
	chain_changed.emit(chain)
	var ship := enemy as Enemy
	if cause == &"collision" and ship != null and has_upgrade(&"chain_reaction") > 0:
		_arm_blast(ship)
	_earn_refund((ship.dash_refund() if ship != null else 0.0)
		+ (Upgrades.DRIVE_REFUND if has_drive(Upgrades.Type.REFLEX) else 0.0))
	if has_upgrade(&"salvager") > 0:
		_salvaged += 1
		if _salvaged % 5 == 0:
			heal(1.0)
	if has_upgrade(&"adrenaline") > 0:
		_adrenaline = mini(_adrenaline + 1, 5)
		_adrenaline_left = 4.0
	var novas := has_upgrade(&"nova")
	if novas > 0 and chain % 5 == 0:
		_nova()


func _nova() -> void:
	_blast.call_deferred(global_position, 8.0, float(Upgrades.DAMAGE[&"nova"]) * has_upgrade(&"nova"), Color(0.85, 0.6, 1.0))


# --- Health ---------------------------------------------------------------------------

func is_invulnerable() -> bool:
	return is_dashing or is_boosting or _time < _invulnerable_until


func take_damage(amount: float, at: Vector3) -> void:
	if is_dead or is_invulnerable():
		return
	if barrier_ready():
		_barrier_wait = 16.0 if has_upgrade(&"barrier") == 1 else 11.0
		_invulnerable_until = _time + 0.4
		Fx.ring(self, global_position, Color(0.5, 1.0, 0.65), 4.0, 0.3)
		Fx.burst(self, at, Color(0.5, 1.0, 0.65), 14, 11.0, 0.14)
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
			_focus(1.4)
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
	var tip := global_position + _dash_dir * hull_length * 0.5
	return _strength_along_path((tip - _dash_start_tip).dot(_dash_dir) / maxf(_dash_length_total, 0.01))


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


func _update_thruster() -> void:
	var speed_ratio := velocity.length() / max_speed
	_engine_light.light_energy = 2.5 if is_dashing else 1.8 if _slip_left > 0.0 else lerpf(0.4, 0.9, clampf(speed_ratio, 0.0, 1.0))
	_thruster.emitting = speed_ratio > 0.1 or is_dashing or is_boosting
	_thruster.speed_scale = 1.5 if (is_dashing or is_boosting or _slip_left > 0.0) else lerpf(0.6, 1.0, clampf(speed_ratio, 0.0, 1.0))
