class_name Mirror
extends Boss
## Boss: a dark copy of the player's ship that plays by the player's rules. Its dash has the
## same sweet spot (bright lane on the ground), costs a charge, and it can run dry.
##  - Its charges float above it. Bait them out: with none left it is WINDED, and hits
##    deal double damage while it refills.
##  - It spends part of a charge to sidestep a dash aimed at it.
##  - Meeting its dash in the bright part is a CLASH: both bounce, you get half a charge.
##    Hitting it while its dash is weak (the dim ends) deals extra damage.
##  - At 65% and 30% health it copies the player's strongest upgrade types (see _gain_power).

enum State { DUEL, AIM, DASH, DODGE, WINDED, CLASHED, COPYING }

const BULLET_SCENE: PackedScene = preload("res://scenes/enemies/enemy_bullet.tscn")
const DASH_LAYER := 1 << 4        ## the player's dash finds it here, but hulls don't shove
const SHIP_LAYER := 1 << 2
const RAMP_END := 0.2             ## same sweet spot as the player's starting dash
const FADE_START := 0.7
const WEAK := 0.45
const TINT := Color(1.0, 0.3, 0.75)
const LOCK_TIME := 0.24           ## the lane stops turning this long before the dash

@export var hull_length: float = 4.9
@export var hull_width: float = 3.1
@export var hull_height: float = 0.8
@export var cruise_speed: float = 11.0
@export var duel_distance: float = 8.5
@export var aim_time: float = 0.75
@export var dash_speed: float = 46.0
@export var dash_time: float = 0.3
@export var dash_damage: float = 26.0
@export var winded_time: float = 2.6
@export var dodge_cost: float = 0.34
@export var dodge_cooldown: float = 3.0
@export var guard_multiplier: float = 0.7    ## hits while it is ready for you
@export var fading_multiplier: float = 1.5   ## hits during the weak part of its dash
@export var winded_multiplier: float = 2.0
@export var other_damage_multiplier: float = 0.5   ## missiles, blasts, wingmen, arcs
@export var echo_delay: float = 0.6
@export var barrier_time: float = 9.0

var state: State = State.DUEL
var phase: int = 1
var powers: Array[int] = []       ## Upgrades.Type values it has copied
var max_charges: int = 2
var energy: float = 2.0
var dash_dir: Vector3 = Vector3.FORWARD

var _state_left: float = 1.2
var _dash_start_tip: Vector3
var _dash_hit: bool = false
var _dash_path: Array[Vector3] = []
var _echo: Dictionary = {}        ## {path, index, wait, hit} while a ghost repeats a dash
var _dodge_wait: float = 1.0
var _dodge_dir: Vector3 = Vector3.RIGHT
var _strafe: float = 1.0
var _player_was_dashing: bool = false
var _barrier_up: bool = false
var _own_ram: bool = false        ## the hit about to land is the player's ship itself
var _barrier_wait: float = 0.0
var _age: float = 0.0
var _hull: MeshInstance3D
var _glow_mats: Array[StandardMaterial3D] = []
var _trail: DashTrail
var _lane: MeshInstance3D
var _lane_mesh := ImmediateMesh.new()
var _pip_root: Node3D
var _pips: Array[MeshInstance3D] = []
var _bubble: MeshInstance3D


func _ready() -> void:
	super._ready()
	var shape := ConvexPolygonShape3D.new()
	shape.points = ShipMeshes.wedge_points(hull_length, hull_width, hull_height)
	$CollisionShape3D.shape = shape
	linear_damp = 1.0
	energy = float(max_charges)
	_trail = DashTrail.new()
	_trail.ship = self
	_trail.hull_length = hull_length
	_trail.weak = WEAK
	_trail.core = hull_width * 0.5
	_trail.weak_color = Color(0.5, 0.12, 0.45)
	_trail.strong_color = Color(1.0, 0.35, 0.75)
	add_child(_trail)
	_build_lane()
	_build_pips()


func _build_visual() -> void:
	_hull = ShipMeshes.build_player_ship(_visual, hull_length, hull_width, hull_height,
		Color(0.42, 0.18, 0.4), Color(0.16, 0.08, 0.18), TINT)
	_hull_material = _hull.material_override
	for c in _visual.get_children():
		var mat := (c as MeshInstance3D).material_override as StandardMaterial3D
		if mat != null and mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED and not mat in _glow_mats:
			_glow_mats.append(mat)
	_bubble = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 2.95
	torus.outer_radius = 3.12
	torus.rings = 40
	torus.ring_segments = 4
	_bubble.mesh = torus
	_bubble.material_override = ShipMeshes.make_glow_material(Color(0.5, 1.0, 0.65), 1.4)
	_bubble.visible = false
	_visual.add_child(_bubble)


# --- What the player and HUD ask ----------------------------------------------------

func hit_radius() -> float:
	return 1.4


## Strength of its dash at a fraction of the path, like Player._strength_along_path.
static func strength_at(f: float) -> float:
	if f < 0.0 or f > 1.0:
		return WEAK
	if f < RAMP_END:
		return lerpf(WEAK, 1.0, f / RAMP_END)
	if f > FADE_START:
		return lerpf(1.0, WEAK, (f - FADE_START) / (1.0 - FADE_START))
	return 1.0


func dash_length() -> float:
	return dash_speed * dash_time


func _tip_fraction() -> float:
	var tip := global_position + dash_dir * hull_length * 0.5
	return (tip - _dash_start_tip).dot(dash_dir) / dash_length()


func is_clashing() -> bool:
	return state == State.DASH and strength_at(_tip_fraction()) >= 0.99


func blocks_ram(_ram_dir: Vector3) -> bool:
	return is_clashing() or _barrier_up


## Asked right before the player's own ram lands (never for missiles, blasts or wingmen).
func ram_damage_multiplier(_ram_dir: Vector3) -> float:
	_own_ram = true
	match state:
		State.WINDED:
			return winded_multiplier
		State.DASH:
			return fading_multiplier
	return guard_multiplier


## The player's ram was stopped: by the barrier, or by our own dash at full strength.
func on_shield_hit(contact: Vector3, was_dash: bool) -> void:
	if not was_dash:
		return
	if is_clashing():
		_clash(contact)
	elif _barrier_up:
		_barrier_up = false
		_barrier_wait = barrier_time
		Fx.ring(self, global_position, Color(0.5, 1.0, 0.65), 5.0, 0.3)
		Fx.burst(self, contact, Color(0.5, 1.0, 0.65), 22, 14.0, 0.18)


func status_text() -> String:
	if is_dead:
		return "SHATTERED"
	match state:
		State.WINDED:
			return "WINDED  ·  STRIKE NOW FOR DOUBLE DAMAGE"
		State.COPYING:
			return "COPYING YOU"
	if _barrier_up:
		return "THE MIRROR  ·  A DASH BREAKS ITS BARRIER"
	return "THE MIRROR  ·  MAKE IT WASTE ITS CHARGES"


# --- Damage --------------------------------------------------------------------------

func take_ram(damage: float, knockback: Vector3, cause: StringName = &"ram") -> bool:
	if is_dead:
		return false
	# Only a winded Mirror gets thrown around; otherwise it holds its line.
	if state == State.WINDED:
		linear_velocity = knockback * 0.35
	return take_damage(damage, cause)


func take_damage(amount: float, _cause: StringName = &"damage") -> bool:
	if is_dead or amount <= 0.0:
		return false
	if not _own_ram:
		amount *= other_damage_multiplier
	_own_ram = false
	health = maxf(health - amount, 0.0)
	_flash()
	status_changed.emit()
	if health <= 0.0:
		_shatter()
		return true
	return false


func shown_damage(amount: float) -> float:
	return amount * other_damage_multiplier


func _next_phase_due() -> bool:
	return (phase == 1 and health <= max_health * 0.65) or (phase == 2 and health <= max_health * 0.3)


# --- Behaviour --------------------------------------------------------------------------

func _ai(delta: float) -> void:
	_age += delta
	_state_left -= delta
	_dodge_wait -= delta
	var player := Game.player as Player
	if not is_instance_valid(player) or player.is_dead:
		if state == State.DASH:
			_end_dash()
		_lane.visible = false
		_steer(Vector3.ZERO, 2.0)
		angular_velocity.y = 0.0
		return
	_update_echo(delta, player)
	if Upgrades.Type.HULL in powers and not _barrier_up:
		_barrier_wait -= delta
		if _barrier_wait <= 0.0 and state == State.DUEL:
			_barrier_up = true
			status_changed.emit()
	match state:
		State.DUEL:
			_duel(player)
		State.AIM:
			_aim(player)
		State.DASH:
			_dash(player)
		State.DODGE:
			linear_velocity = _dodge_dir * 30.0
			_face(player.global_position, 8.0)
			if _state_left <= 0.0:
				linear_velocity = _dodge_dir * 10.0
				_after_spending(0.35)
		State.WINDED:
			_steer(Vector3.ZERO, 2.5)
			angular_velocity.y = 0.6 * _strafe
			energy = clampf(float(max_charges) * (1.0 - _state_left / winded_time), 0.0, float(max_charges))
			if _state_left <= 0.0:
				energy = float(max_charges)
				_enter(State.DUEL, 0.6)
		State.CLASHED:
			_steer(Vector3.ZERO, 1.5)
			_face(player.global_position, 4.0)
			if _state_left <= 0.0:
				_after_spending(0.3)
		State.COPYING:
			_steer(Vector3.ZERO, 5.0)
			angular_velocity.y = 9.0
			if _state_left <= 0.0:
				angular_velocity.y = 0.0
				_enter(State.DUEL, 0.6)
	_player_was_dashing = player.is_dashing


func _enter(next: State, duration: float) -> void:
	state = next
	_state_left = duration
	_lane.visible = false
	status_changed.emit()


## After a dash, sidestep or clash: next phase, out of breath, or back to the duel.
func _after_spending(pause: float) -> void:
	if _next_phase_due():
		_copy_player()
	elif energy < 1.0:
		_enter(State.WINDED, winded_time)
		Fx.burst(self, global_position, Color(0.6, 0.5, 0.65), 14, 6.0, 0.2)
	else:
		_enter(State.DUEL, pause)


## Circles at the distance where the middle of its dash would land on the player.
func _duel(player: Player) -> void:
	if _next_phase_due():
		_copy_player()
		return
	var to := player.global_position - global_position
	to.y = 0.0
	var dist := to.length()
	var dir := to / maxf(dist, 0.001)
	if randf() < 0.008:
		_strafe = -_strafe
	var move := Vector3(-dir.z, 0.0, dir.x) * _strafe + dir * clampf((dist - duel_distance) * 0.45, -1.5, 1.5)
	var flat := Vector3(global_position.x, 0.0, global_position.z)
	if flat.length() > Game.ARENA_RADIUS - 5.0:
		move -= flat.normalized() * 1.5
	_steer(move.limit_length(1.0) * cruise_speed, 4.0)
	_face(player.global_position, 6.0)
	if _try_dodge(player):
		return
	if _state_left <= 0.0 and dist < duel_distance + 5.0:
		_enter(State.AIM, aim_time * (0.75 if Upgrades.Type.REFLEX in powers else 1.0))


## Sidesteps a dash that is about to hit, for part of a charge: just like the player.
func _try_dodge(player: Player) -> bool:
	if not player.is_dashing or _player_was_dashing or _dodge_wait > 0.0 or energy < dodge_cost:
		return false
	var rel := global_position - player.global_position
	rel.y = 0.0
	var f := player.get_forward()
	var ahead := rel.dot(f)
	var off := rel - f * ahead
	if ahead < 3.0 or off.length() > 3.2:
		return false
	_dodge_dir = off.normalized() if off.length() > 0.2 else Vector3(-f.z, 0.0, f.x) * _strafe
	if (global_position + _dodge_dir * 5.0).length() > Game.ARENA_RADIUS - 2.0:
		_dodge_dir = -_dodge_dir
	_dodge_wait = dodge_cooldown
	energy -= dodge_cost
	Fx.afterimage(self, _hull.mesh, _hull.global_transform, TINT, 0.3)
	Fx.burst(self, global_position, TINT, 10, 8.0, 0.12)
	_enter(State.DODGE, 0.17)
	return true


func _aim(player: Player) -> void:
	_steer(Vector3.ZERO, 5.0)
	if _state_left > LOCK_TIME:
		# Leads enough to hit someone who just keeps flying: turn or sidestep once it locks.
		_face(player.global_position + player.velocity.limit_length(13.0) * 0.3, 7.0)
	else:
		angular_velocity.y = 0.0
	_show_lane()
	if _state_left <= 0.0:
		_start_dash()


func _start_dash() -> void:
	_enter(State.DASH, dash_time)
	angular_velocity = Vector3.ZERO
	dash_dir = _forward()
	energy -= 1.0
	_dash_hit = false
	_dash_path.clear()
	_dash_start_tip = global_position + dash_dir * hull_length * 0.5
	collision_layer = DASH_LAYER
	collision_mask = 0
	_trail.begin_leg()
	Game.shake(0.2)
	Fx.ring(self, global_position, TINT, 2.6, 0.2)
	Fx.flash(self, global_position, TINT, 3.0, 8.0, 0.2)


func _dash(player: Player) -> void:
	linear_velocity = dash_dir * dash_speed
	angular_velocity.y = 0.0
	_dash_path.append(global_position)
	var tip := global_position + dash_dir * hull_length * 0.5
	_trail.add_point(tip, dash_dir, strength_at(_tip_fraction()))
	if not _dash_hit and not player.is_invulnerable() and _covers(global_position, dash_dir, player.global_position):
		_dash_hit = true
		var along := (player.global_position - _dash_start_tip).dot(dash_dir) / dash_length()
		var strength := strength_at(along)
		player.take_damage(dash_damage * strength, player.global_position)
		var off := player.global_position - global_position
		off.y = 0.0
		var side := off - dash_dir * off.dot(dash_dir)
		player.apply_push((side.normalized() + dash_dir * 0.6) * 18.0 * strength)
	tip.y = 0.0
	var at_edge := tip.length() > Game.ARENA_RADIUS and tip.dot(dash_dir) > 0.0
	if _state_left <= 0.0 or at_edge:
		_end_dash()
		_dash_done(player)


## Back to a solid ship. Also used when a clash or the player's death cuts the dash short.
func _end_dash() -> void:
	_trail.finish()
	collision_layer = SHIP_LAYER
	collision_mask = (1 << 0) | (1 << 1) | (1 << 2)
	linear_velocity = dash_dir * 9.0


func _dash_done(player: Player) -> void:
	if Upgrades.Type.DASH in powers and _dash_path.size() > 3:
		_echo = {"path": _dash_path.duplicate(), "index": 0, "wait": echo_delay, "hit": false, "dir": dash_dir}
	if Upgrades.Type.ARSENAL in powers:
		var aim := player.global_position - global_position
		for k in 5:
			_fire_bullet(aim.rotated(Vector3.UP, deg_to_rad(-30.0 + 15.0 * k)))
	# With the Reflex power it flows straight into the next dash.
	_after_spending(0.0 if Upgrades.Type.REFLEX in powers else 0.45)


func _clash(contact: Vector3) -> void:
	_end_dash()
	linear_velocity = -dash_dir * 15.0
	var player := Game.player as Player
	if is_instance_valid(player):
		player.refund_dash(0.5)
	Fx.ring(self, contact, Color.WHITE, 7.0, 0.35)
	Fx.ring(self, contact, TINT, 4.5, 0.25)
	Fx.burst(self, contact, Color(1.0, 0.85, 1.0), 40, 22.0, 0.22)
	Fx.flash(self, contact, Color(1.0, 0.7, 0.95), 9.0, 16.0, 0.4)
	Game.hitstop(0.1)
	Game.shake(0.7)
	announced.emit("CLASH")
	_enter(State.CLASHED, 0.5)


# --- Copied powers -------------------------------------------------------------------------

## Copies the player's strongest upgrade type that it doesn't have yet.
func _copy_player() -> void:
	phase += 1
	var player := Game.player as Player
	var best := -1
	var best_count := -1
	for t: int in Upgrades.TYPES:
		var n := Upgrades.count_of_type(player.upgrades, t)
		if not t in powers and n > best_count:
			best = t
			best_count = n
	powers.append(best)
	if phase == 3:
		max_charges = 3
		_build_pips()
	energy = float(max_charges)
	_enter(State.COPYING, 1.1)
	var color: Color = Upgrades.TYPE_COLORS[best]
	Fx.ring(self, global_position, color, 6.0, 0.5)
	Fx.flash(self, global_position, color, 7.0, 14.0, 0.7)
	Fx.beam(self, player.global_position, global_position, color, 0.6, true)
	Game.shake(0.5)
	const TEXT := {Upgrades.Type.DASH: "a ghost repeats its dash", Upgrades.Type.REFLEX: "faster, chained dashes",
		Upgrades.Type.ARSENAL: "it fires after every dash", Upgrades.Type.HULL: "a barrier that blocks one dash"}
	announced.emit("IT COPIED YOUR %s PATH: %s" % [Upgrades.TYPE_NAMES[best], TEXT[best]])


## Dash power: a ghost waits where the dash began, then repeats it.
func _update_echo(delta: float, player: Player) -> void:
	if _echo.is_empty():
		return
	var path: Array[Vector3] = _echo.path
	var dir: Vector3 = _echo.dir
	var facing := Basis(Vector3.UP, atan2(-dir.x, -dir.z))
	var ghost := Color(1.0, 0.35, 0.6)   # never blue: blue ghosts and wakes are the player's
	_echo.wait -= delta
	if _echo.wait > 0.0:
		if Engine.get_physics_frames() % 5 == 0:
			Fx.afterimage(self, _hull.mesh, Transform3D(facing, path[0]), ghost, 0.14)
		return
	if int(_echo.index) >= path.size():
		_echo = {}
		return
	var at := path[int(_echo.index)]
	_echo.index += 1
	if int(_echo.index) % 2 == 0:
		Fx.afterimage(self, _hull.mesh, Transform3D(facing, at), ghost, 0.22)
	if not _echo.hit and not player.is_invulnerable() and _covers(at, dir, player.global_position):
		_echo.hit = true
		player.take_damage(dash_damage * 0.5, player.global_position)


func _fire_bullet(dir: Vector3) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	var bullet: EnemyBullet = BULLET_SCENE.instantiate()
	bullet.velocity = d * 12.0
	bullet.damage = 8.0
	get_tree().current_scene.add_child(bullet)
	bullet.global_position = Vector3(global_position.x, 0.0, global_position.z) + d * 2.5
	bullet.reset_physics_interpolation()


# --- Helpers -------------------------------------------------------------------------------

func _forward() -> Vector3:
	var f := -global_basis.z
	f.y = 0.0
	return f.normalized()


## True if the player at `p` touches the dashing hull at `at`.
func _covers(at: Vector3, dir: Vector3, p: Vector3) -> bool:
	var rel := p - at
	rel.y = 0.0
	var ahead := rel.dot(dir)
	return absf(ahead) < hull_length * 0.5 + 0.8 and (rel - dir * ahead).length() < hull_width * 0.5 + 0.5


func _build_lane() -> void:
	_lane = MeshInstance3D.new()
	_lane.mesh = _lane_mesh
	_lane.top_level = true
	_lane.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_lane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	_lane.material_override = mat
	_lane.visible = false
	add_child(_lane)


## Where the coming dash goes, exactly as strong as it is drawn: dim ends, bright middle.
func _show_lane() -> void:
	var f := _forward()
	var side := Vector3(-f.z, 0.0, f.x) * (hull_width * 0.5 + 0.3)
	var from := global_position + f * hull_length * 0.5
	from.y = -0.5
	var locked := _state_left <= LOCK_TIME
	var blink := 0.75 + 0.25 * sin(_age * (45.0 if locked else 14.0))
	_lane_mesh.clear_surfaces()
	_lane_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for stop: Vector2 in [Vector2(0.0, 0.16), Vector2(RAMP_END, 0.2), Vector2(RAMP_END, 0.62),
			Vector2(FADE_START, 0.62), Vector2(FADE_START, 0.2), Vector2(1.0, 0.1)]:
		var c := Color(1.0, 0.25, 0.65, stop.y * blink * (1.25 if locked else 0.8))
		for s: float in [-1.0, 1.0]:
			_lane_mesh.surface_set_color(c)
			_lane_mesh.surface_add_vertex(from + f * dash_length() * stop.x + side * s)
	_lane_mesh.surface_end()
	_lane.global_transform = Transform3D.IDENTITY
	_lane.visible = true


## Its dash charges, shown above it on screen.
func _build_pips() -> void:
	if _pip_root == null:
		_pip_root = Node3D.new()
		_pip_root.top_level = true
		_pip_root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(_pip_root)
	for c in _pip_root.get_children():
		c.queue_free()
	_pips.clear()
	for i in max_charges:
		for filled: bool in [false, true]:
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(1.0, 0.08, 0.3) if filled else Vector3(1.1, 0.05, 0.4)
			mi.mesh = bm
			mi.material_override = ShipMeshes.make_glow_material(TINT if filled else Color(0.12, 0.08, 0.16), 1.3 if filled else 1.0)
			mi.position = Vector3((float(i) - float(max_charges - 1) * 0.5) * 1.25, 0.06 if filled else 0.0, 0.0)
			_pip_root.add_child(mi)
			if filled:
				_pips.append(mi)


func _process(_delta: float) -> void:
	if is_dead:
		return
	_pip_root.global_position = get_global_transform_interpolated().origin + Vector3(0.0, 1.2, -3.6)
	for i in _pips.size():
		var fill := clampf(energy - float(i), 0.0, 1.0)
		_pips[i].visible = fill > 0.02
		_pips[i].scale.x = maxf(fill, 0.02)
	_bubble.visible = _barrier_up
	# Winded: the engines sputter.
	var level := 1.9 if state == State.DASH else (0.25 + 0.4 * absf(sin(_age * 17.0)) if state == State.WINDED else 1.25)
	for m in _glow_mats:
		m.albedo_color = TINT * level


func _shatter() -> void:
	is_dead = true
	if state == State.DASH:
		_end_dash()
	collision_layer = 0
	collision_mask = 0
	_lane.visible = false
	_pip_root.visible = false
	_bubble.visible = false
	status_changed.emit()
	Game.slowmo(1.0)
	Game.shake(0.8)
	for i in 5:
		Fx.burst(self, global_position + Vector3(randf_range(-1.2, 1.2), 0.3, randf_range(-1.8, 1.8)), Color(0.95, 0.8, 1.0), 16, 13.0, 0.22)
		Fx.flash(self, global_position, TINT, 5.0, 10.0, 0.25)
		await get_tree().create_timer(0.16, false).timeout
	Game.report_kill(self, &"boss")
	died.emit(self)
	Fx.burst(self, global_position, Color(1.0, 0.85, 1.0), 60, 22.0, 0.35)
	Fx.ring(self, global_position, Color.WHITE, 12.0, 0.6)
	Fx.ring(self, global_position, TINT, 8.0, 0.45)
	Fx.flash(self, global_position, Color(1.0, 0.7, 0.95), 9.0, 24.0, 0.9)
	Game.shake(1.0)
	queue_free()
