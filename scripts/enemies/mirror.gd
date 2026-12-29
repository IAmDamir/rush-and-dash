class_name Mirror
extends TornBoss
## A dark copy of the player's ship. It dashes like the player does.
##  CLASH  Meet its dash with yours, prow to prow, when its lane turns blue. A dash at any other
##         moment it sidesteps, as long as it has its tail.
##  RUN    A chase: after every hit it slides away, and you turn and go after it.
##  Parts  Two wings (each fires after a dash) and the tail (sidesteps). Three crystals, each
##         with an upgrade path copied from the player; a broken crystal takes its power along.
##         The heart.
## Dodge its dashes until it has no charge left, and it is winded: half open for a moment.

const DASH_LAYER := 1 << 4        ## the player's dash finds it here, but hulls don't shove
const SHIP_LAYER := 1 << 2
const TINT := Color(1.0, 0.3, 0.75)
enum Part { WING_L, WING_R, TAIL, CRYSTAL_A, CRYSTAL_B, CRYSTAL_C, HEART }
enum State { DUEL, AIM, DASH, DODGE, SET }

@export var hull_length: float = 6.6
@export var hull_width: float = 4.3
@export var hull_height: float = 1.05
@export var cruise_speed: float = 11.0
@export var duel_distance: float = 9.5
@export var lock_time: float = 0.6           ## the lane stands still, and is blue, this long before the dash
@export var dash_speed: float = 44.0
@export var dash_time: float = 0.34
@export var dash_damage: float = 19.0
@export var dodge_cooldown: float = 2.2
@export var clash_reach: float = 2.5
@export var echo_delay: float = 0.6
@export var flee_distance: float = 8.0
@export var set_time: float = 0.8            ## after a clash it first takes its distance, in plain sight
## By stage:
@export var aim_time: Array[float] = [1.2, 1.1, 1.0]
@export var charges: Array[int] = [3, 3, 4]            ## dashes in a row before it is winded
@export var duel_time: Array[float] = [1.3, 1.0, 0.7]

var state: State = State.DUEL
var powers: Array[int] = [-1, -1, -1]        ## Upgrades.Type held by each crystal, -1 = none
var dash_dir: Vector3 = Vector3.FORWARD

var _state_left: float = 1.2
var _dashes_left: int = 2
var _met: bool = false
var _dash_path: Array[Vector3] = []
var _echo: Dictionary = {}        ## {path, index, wait, hit, dir} while a ghost repeats a dash
var _dodge_wait: float = 1.0
var _dodge_dir: Vector3 = Vector3.RIGHT
var _strafe: float = 1.0
var _player_was_dashing: bool = false
var _flee_to: Vector3 = Vector3.ZERO
var _ghost_wait: float = 0.0
var _hull: MeshInstance3D
var _glow_mats: Array[StandardMaterial3D] = []
var _trail: DashTrail
var _lane: MeshInstance3D
var _chevrons: Array[MeshInstance3D] = []


func _init() -> void:
	color = TINT
	core_health = 360.0
	run_time = 1.8
	run_gap = 1.35
	far_view = 1.2
	stun_time = 1.9


func _ready() -> void:
	super._ready()
	var shape := ConvexPolygonShape3D.new()
	shape.points = ShipMeshes.wedge_points(hull_length, hull_width, hull_height)
	$CollisionShape3D.shape = shape
	linear_damp = 1.0
	_trail = DashTrail.new()
	_trail.ship = self
	_trail.hull_length = hull_length
	_trail.core = hull_width * 0.5
	_trail.weak_color = Color(0.5, 0.12, 0.45)
	_trail.strong_color = Color(1.0, 0.35, 0.75)
	add_child(_trail)
	_lane = _new_lane()
	_dashes_left = charges[0]


func _build_visual() -> void:
	_hull = ShipMeshes.build_player_ship(_visual, hull_length, hull_width, hull_height,
		Color(0.42, 0.18, 0.4), Color(0.16, 0.08, 0.18), TINT)
	_hull_material = _hull.material_override
	for c in _visual.get_children():
		var mat := (c as MeshInstance3D).material_override as StandardMaterial3D
		if mat != null and mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED and not mat in _glow_mats:
			_glow_mats.append(mat)
	for part in ShipMeshes.build_mirror_parts(_visual, hull_length, hull_width, hull_height, TINT):
		var heart := _parts.size() == Part.HEART
		_add_part(_visual, part.pos, 1.45 if heart else 1.15, core_health if heart else part_health, part.nodes, part.glow, 2.1)
	for k in 4:
		_chevrons.append(_new_chevron(_visual, -hull_length * 0.5 - 0.5 - 0.85 * k, 0.85))


# --- What the player and HUD ask ----------------------------------------------------------------

func stages() -> Array:
	return [[Part.WING_L, Part.WING_R, Part.TAIL], [Part.CRYSTAL_A, Part.CRYSTAL_B, Part.CRYSTAL_C], [Part.HEART]]


func hit_radius() -> float:
	return 2.3


func body_point() -> Vector3:
	return global_transform * Vector3(randf_range(-1.2, 1.2), 0.0, randf_range(-2.4, 2.6))


func hint() -> String:
	return "Meet its dash with yours when its lane turns blue"


func fight_text() -> String:
	if phase == 1:
		var names: PackedStringArray = []
		for k in 3:
			if has_power(powers[k]):
				names.append(Upgrades.TYPE_NAMES[powers[k]])
		return "IT COPIES YOU: %s  ·  MEET ITS DASH" % ", ".join(names)
	return ["THE MIRROR", "", "HEART OPEN"][phase] + "  ·  MEET ITS DASH"


## True while a crystal that holds this path is whole.
func has_power(type: int) -> bool:
	if phase != 1 or type < 0:
		return false
	var k := powers.find(type)
	return k >= 0 and alive(Part.CRYSTAL_A + k)


func _current_look() -> StringName:
	if mode == Mode.FIGHT and state == State.AIM or state == State.DASH and mode == Mode.FIGHT:
		var player := Game.player as Player
		if is_instance_valid(player) and clash_now(player):
			return &"dash_now"
		return &"charging"
	return super._current_look()


# --- The fight ------------------------------------------------------------------------------------

func _fight(delta: float, player: Player) -> void:
	_state_left -= delta
	_dodge_wait -= delta
	_update_echo(delta, player)
	match state:
		State.DUEL:
			_duel(player)
		State.AIM:
			_aim(player)
		State.DASH:
			_dash(player)
		State.SET:
			_take_distance(delta, player)
			if _state_left <= 0.0:
				_enter(State.AIM, aim_time[2])
				Sound.play(&"warn", global_position)
		State.DODGE:
			linear_velocity = _dodge_dir * 30.0
			_face(player.global_position, 8.0)
			if _state_left <= 0.0:
				linear_velocity = _dodge_dir * 8.0
				_enter(State.DUEL, 0.25)
	_player_was_dashing = player.is_dashing


func _enter(next: State, duration: float) -> void:
	state = next
	_state_left = duration
	status_changed.emit()


func _solid(on: bool) -> void:
	collision_layer = SHIP_LAYER if on else DASH_LAYER
	collision_mask = (1 << 0) | (1 << 1) | (1 << 2) if on else 0


func _resume() -> void:
	_solid(true)
	_dashes_left = charges[phase]
	_enter(State.DUEL, duel_time[phase])


func _again() -> void:
	_solid(true)
	_dashes_left = maxi(_dashes_left, 1)
	_enter(State.SET, set_time)


## Glides to where its dash and the player's both reach, and turns to the player. The next
## clash always starts from there.
func _take_distance(delta: float, player: Player) -> void:
	var at := _flat(player.global_position)
	var out := _flat(global_position) - at
	out = out.normalized() if out.length() > 0.5 else -player.get_forward()
	var spot := at + out * duel_distance
	for k in 6:   # not outside the arena: further around the player instead
		if spot.length() < Game.ARENA_RADIUS - 4.0:
			break
		spot = at + out.rotated(Vector3.UP, 0.5 * (k + 1) * _strafe) * duel_distance
	linear_velocity = linear_velocity.lerp(((spot - _flat(global_position)) * 5.0).limit_length(24.0), 1.0 - exp(-9.0 * delta))
	_face(player.global_position, 9.0)


## Circles at the distance from which its dash reaches the player.
func _duel(player: Player) -> void:
	var to := player.global_position - global_position
	to.y = 0.0
	var dist := to.length()
	var dir := to / maxf(dist, 0.001)
	if randf() < 0.008:
		_strafe = -_strafe
	var move := Vector3(-dir.z, 0.0, dir.x) * _strafe + dir * clampf((dist - duel_distance) * 0.45, -1.5, 1.5)
	if _flat(global_position).length() > Game.ARENA_RADIUS - 6.0:
		move -= _flat(global_position).normalized() * 1.5
	_steer(move.limit_length(1.0) * cruise_speed, 4.0)
	_face(player.global_position, 6.0)
	if _try_dodge(player):
		return
	if _state_left <= 0.0 and dist < duel_distance + 4.0:
		_enter(State.AIM, aim_time[phase] * (0.82 if has_power(Upgrades.Type.REFLEX) else 1.0))
		Sound.play(&"warn", global_position)


## Sidesteps a dash that is about to hit, like the player would with a thrust.
func _try_dodge(player: Player) -> bool:
	if not alive(Part.TAIL) or not player.is_dashing or _player_was_dashing or _dodge_wait > 0.0:
		return false
	var rel := _flat(global_position - player.global_position)
	var f := player.get_forward()
	var ahead := rel.dot(f)
	var off := rel - f * ahead
	if ahead < 3.0 or off.length() > 3.4:
		return false
	_dodge_dir = off.normalized() if off.length() > 0.2 else Vector3(-f.z, 0.0, f.x) * _strafe
	if (global_position + _dodge_dir * 6.0).length() > Game.ARENA_RADIUS - 2.0:
		_dodge_dir = -_dodge_dir
	_dodge_wait = dodge_cooldown
	Fx.afterimage(self, _hull.mesh, _hull.global_transform, TINT, 0.3)
	Fx.burst(self, global_position, TINT, 10, 8.0, 0.12)
	_enter(State.DODGE, 0.18)
	return true


func _aim(player: Player) -> void:
	# Thrown back too far, it closes in while it aims, so its lane always reaches the player.
	var to := _flat(player.global_position - global_position)
	var near := (to.length() > duel_distance or to.length() < duel_distance - 2.0) and _state_left > lock_time * 0.5
	_steer(to.normalized() * (to.length() - duel_distance) * 5.0 if near else Vector3.ZERO, 7.0)
	if _state_left > lock_time:
		_face(player.global_position + player.velocity.limit_length(13.0) * 0.25, 8.0)
	else:
		angular_velocity.y = 0.0
	# A dash that was blue may arrive before its own dash has left.
	if _began_blue and striking(player):
		dash_dir = _forward()
		_met = false
		_meet(player)
		if mode != Mode.FIGHT:
			return
	if _state_left <= 0.0:
		_start_dash()


func _start_dash() -> void:
	_enter(State.DASH, dash_time)
	angular_velocity = Vector3.ZERO
	dash_dir = _forward()
	_dashes_left -= 1
	_met = false
	_dash_path.clear()
	_solid(false)
	_trail.begin_leg()
	Game.shake(0.2)
	Sound.play(&"thrust", global_position, 0.0, 0.7)
	Fx.ring(self, global_position, TINT, 3.4, 0.2)
	Fx.flash(self, global_position, TINT, 3.0, 8.0, 0.2)


func _dash(player: Player) -> void:
	linear_velocity = dash_dir * dash_speed
	angular_velocity.y = 0.0
	_dash_path.append(global_position)
	var tip := _tip()
	_trail.add_point(tip, dash_dir, 1.0)
	if not _met:
		if striking(player):
			_meet(player)
			if mode != Mode.FIGHT:
				return
		elif not player.is_invulnerable() and _touches(global_position, dash_dir, player.global_position):
			_met = true
			player.take_damage(dash_damage, player.global_position)
			player.apply_push(_aside(player, global_position, dash_dir) * 20.0)
	var at_edge := tip.length() > Game.ARENA_RADIUS and tip.dot(dash_dir) > 0.0
	if _state_left <= 0.0 or at_edge:
		_end_dash()
		_dash_done(player)


## Prow against prow. A dash from the side just passes.
func _meet(player: Player) -> void:
	var way := player.dash_direction()
	if way.dot(dash_dir) > -0.5:
		return
	var rel := _flat(player.global_position + way * player.hull_length * 0.5 - _tip())
	var ahead := rel.dot(dash_dir)
	if ahead > 1.6 or ahead < -hull_length or (rel - dash_dir * ahead).length() > clash_reach:
		return
	_met = true
	if state == State.DASH:
		_end_dash()
	linear_velocity = -dash_dir * (26.0 if guard > 1 else 4.0)
	_solid(false)
	_land_clash(player, _tip(), dash_dir)


func _end_dash() -> void:
	_trail.finish()
	_solid(true)
	linear_velocity = dash_dir * 9.0


func _dash_done(player: Player) -> void:
	rally = 0
	var aim := player.global_position - global_position
	for w: int in [Part.WING_L, Part.WING_R]:
		if alive(w) and _quiet <= 0.0:
			for k in 3:
				_shoot(point_position(w), aim.rotated(Vector3.UP, (-0.42 if w == Part.WING_L else 0.42) + 0.16 * (k - 1)), 10.0)
	if has_power(Upgrades.Type.DASH) and _dash_path.size() > 3:
		_echo = {"path": _dash_path.duplicate(), "index": 0, "wait": echo_delay, "hit": false, "dir": dash_dir}
	if has_power(Upgrades.Type.ARSENAL):
		for k in 5:
			_shoot(global_position, aim.rotated(Vector3.UP, deg_to_rad(-28.0 + 14.0 * k)), 12.0)
	if _dashes_left <= 0:
		announced.emit("WINDED")
		Fx.burst(self, global_position, Color(0.6, 0.5, 0.65), 14, 6.0, 0.2)
		_stun()
	else:
		_enter(State.DUEL, 0.15 if has_power(Upgrades.Type.REFLEX) else 0.45)


func _shoot(from: Vector3, dir: Vector3, speed: float) -> void:
	_fire_bullet(_flat(from) + _flat(dir).normalized() * 2.5, dir, speed, 8.0)


func clash_now(player: Player) -> bool:
	if mode != Mode.FIGHT or (state != State.AIM or _state_left > lock_time) and (state != State.DASH or _met):
		return false
	var f := _forward()
	var rel := _flat(player.global_position - _tip())
	var ahead := rel.dot(f)
	return ahead > player.hull_length * 0.5 and ahead < player.predicted_dash_length() + 3.0 and (rel - f * ahead).length() < clash_reach - 0.2


# --- The chase ---------------------------------------------------------------------------------------

func _on_open(player: Player) -> void:
	_echo = {}
	_flee_to = _flat(player.global_position + player.dash_direction() * (flee_distance + 1.0)).limit_length(Game.ARENA_RADIUS - 5.0)


## It slides away, out of the player's path but never out of reach of the next dash.
func _on_run_hit(_i: int, player: Player) -> void:
	var from := _flat(player.global_position)
	var way := player.dash_direction()
	var side := 1.0 if randf() < 0.5 else -1.0
	for tries in 8:
		var goal := from + way.rotated(Vector3.UP, side * randf_range(0.6, 1.9 + 0.15 * tries)) * (flee_distance + 0.3 * phase)
		_flee_to = goal
		if goal.length() < Game.ARENA_RADIUS - 4.0:
			break
		side = -side
	Sound.play(&"thrust", global_position, -3.0, 0.8)


func _hold(delta: float) -> void:
	angular_velocity.y = 0.0
	if mode != Mode.RUN:
		_steer(Vector3.ZERO, 3.0)
		return
	var to := _flat(_flee_to - global_position)
	linear_velocity = (to * 11.0).limit_length(48.0)
	if to.length() < 1.0:
		return
	rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), 1.0 - exp(-9.0 * delta))
	_ghost_wait -= delta
	if _ghost_wait <= 0.0:
		_ghost_wait = 0.035
		Fx.afterimage(self, _hull.mesh, _hull.global_transform, Color(0.7, 0.3, 0.6), 0.18)


## The second stage: it copies the three upgrade types the player owns most, one into each crystal.
func _on_stage(player: Player) -> void:
	_solid(false)
	if phase != 1 or player == null:
		return
	var types: Array = Upgrades.TYPES.duplicate()
	types.sort_custom(func(a: int, b: int) -> bool:
		return Upgrades.count_of_type(player.upgrades, a) > Upgrades.count_of_type(player.upgrades, b))
	for k in 3:
		powers[k] = types[k]
		var tint: Color = Upgrades.TYPE_COLORS[types[k]]
		_parts[Part.CRYSTAL_A + k].lit = tint * 2.0
		Fx.beam(self, player.global_position, point_position(Part.CRYSTAL_A + k), tint, 0.6, true)
	announced.emit("IT COPIES YOU: BREAK A CRYSTAL TO TAKE ITS POWER AWAY")


## Copied Hull upgrades are one more layer of guard.
func _set_guard(layers: int) -> void:
	super._set_guard(layers + int(has_power(Upgrades.Type.HULL)))


## Dash power: a ghost waits where the dash began, then repeats it.
func _update_echo(delta: float, player: Player) -> void:
	if _echo.is_empty():
		return
	var path: Array[Vector3] = _echo.path
	var dir: Vector3 = _echo.dir
	var facing := Basis(Vector3.UP, atan2(-dir.x, -dir.z))
	var ghost := Color(1.0, 0.35, 0.6)   # never blue: blue means dash into it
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
	if not _echo.hit and not player.is_invulnerable() and _touches(at, dir, player.global_position):
		_echo.hit = true
		player.take_damage(dash_damage * 0.5, player.global_position)


# --- Helpers --------------------------------------------------------------------------------------------

func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _forward() -> Vector3:
	return _flat(-global_basis.z).normalized()


func _tip() -> Vector3:
	return _flat(global_position + _forward() * hull_length * 0.5)


## True if the player at `p` touches the dashing hull at `at`.
func _touches(at: Vector3, dir: Vector3, p: Vector3) -> bool:
	var rel := _flat(p - at)
	var ahead := rel.dot(dir)
	return absf(ahead) < hull_length * 0.5 + 0.6 and (rel - dir * ahead).length() < hull_width * 0.5 + 0.2


func _show_guard() -> void:
	for k in _chevrons.size():
		_chevrons[k].visible = k < guard


func _show(_delta: float) -> void:
	var player := Game.player as Player
	_lane.visible = false
	if mode == Mode.FIGHT and is_instance_valid(player) and (state == State.AIM or state == State.DASH):
		var left := dash_speed * (dash_time if state == State.AIM else maxf(_state_left, 0.0))
		_lay_lane(_lane, _tip(), _forward(), maxf(left, 0.5), hull_width + 0.4, _state_left <= lock_time, 1.0 if clash_now(player) else 0.0)
	for m in _glow_mats:
		m.albedo_color = TINT * (1.9 if state == State.DASH else 1.25) * maxf(_power, 0.14)


func _on_dying() -> void:
	_lane.visible = false
	_echo = {}
