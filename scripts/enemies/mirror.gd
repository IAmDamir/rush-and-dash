class_name Mirror
extends TornBoss
## A dark copy of the player's ship. It dashes like the player does.
##  ROW    It dashes at the player again and again with hardly a pause. Each lane shows only when its
##         dash is next, and every one starts red. The row ends with the one that turns blue, and
##         nobody can count down to it: the number of red ones before it changes (reds).
##  CLASH  Meet that dash with yours, prow to prow, when its lane turns blue. While it circles, it
##         sidesteps a dash, as long as it has its tail.
##  RUN    A chase: after every hit it slides away, and you turn and go after it.
##  Parts  Two wings (each fires after a dash) and the tail (sidesteps). Three crystals, each
##         with an upgrade path copied from the player; a broken crystal takes its power along.
##         The heart.
## Dodge its blue dashes until it has no charge left, and it is winded: half open for a moment.

const DASH_LAYER := 1 << 4        ## the player's dash finds it here, but hulls don't shove
const SHIP_LAYER := 1 << 2
const TINT := Color(1.0, 0.3, 0.75)
enum Part { WING_L, WING_R, TAIL, CRYSTAL_A, CRYSTAL_B, CRYSTAL_C, HEART }
enum State { DUEL, AIM, DASH, DODGE, SET }

@export var hull_length: float = 6.6
@export var hull_width: float = 4.3
@export var hull_height: float = 1.05
@export var cruise_speed: float = 11.0
@export var duel_distance: float = 14.0
@export var glide_speed: float = 26.0        ## how fast it gets there while it aims
@export var closest: float = 9.5            ## where the screen or the arena ends sooner, it comes this close
@export var lock_time: float = 0.6           ## the lane stands still, and is blue, this long before the dash
@export var dash_speed: float = 44.0
@export var blue_follow: float = 0.2         ## a blue lane still follows the player, slowly, until this close to it
@export var red_lock_time: float = 0.26      ## the same for a red one, which only has to be dodged
@export var past_player: float = 10.0         ## a dash goes this far beyond the player
@export var dash_damage: float = 19.0
@export var red_damage: float = 12.0
@export var dodge_cooldown: float = 2.2
@export var clash_reach: float = 2.5
@export var echo_delay: float = 0.6
@export var flee_distance: float = 8.0
@export var set_time: float = 0.6            ## after a clash it first takes its distance, in plain sight
## By stage:
@export var first_aim: Array[float] = [0.7, 0.6, 0.55]     ## it follows the player this long before a row
@export var next_aim: Array[float] = [0.42, 0.37, 0.32]    ## and before every next dash of it
@export var charges: Array[int] = [2, 2, 3]            ## blue dashes in a row before it is winded
@export var reds: Array[Vector2i] = [Vector2i(1, 3), Vector2i(1, 4), Vector2i(2, 5)]   ## red dashes before each blue one
@export var duel_time: Array[float] = [1.3, 1.0, 0.7]

var state: State = State.DUEL
var powers: Array[int] = [-1, -1, -1]        ## Upgrades.Type held by each crystal, -1 = none
var dash_dir: Vector3 = Vector3.FORWARD

var _state_left: float = 1.2
var _dashes_left: int = 2
var _met: bool = false
var _reds_left: int = 0
var _is_blue: bool = false                  ## this dash is the one to meet
var _is_first: bool = true                  ## of its row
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
var _lane: WarningLane
var _chevrons: Array[Node3D] = []


func _init() -> void:
	color = TINT
	run_time = 1.8
	run_gap = 1.35
	far_view = 1.2
	stun_time = 1.9


func _ready() -> void:
	super._ready()
	wing.waves = [{}, {"drone": 2}, {"drone": 2}]
	wing.once_a_stage = true
	var shape := ConvexPolygonShape3D.new()
	shape.points = ShipMeshes.wedge_points(hull_length, hull_width, hull_height)
	$CollisionShape3D.shape = shape
	linear_damp = 1.0
	_trail = DashTrail.new()
	_trail.ship = self
	_trail.hull_length = hull_length
	_trail.core = hull_width * 0.5
	_trail.paint(Color(0.5, 0.12, 0.45), Color(1.0, 0.35, 0.75))
	add_child(_trail)
	_lane = WarningLane.put_on(self)
	_dashes_left = charges[0]


func _build_visual() -> void:
	_hull = ShipMeshes.build_player_ship(visual, hull_length, hull_width, hull_height,
		Color(0.42, 0.18, 0.4), Color(0.16, 0.08, 0.18), TINT)
	look.hull_material = _hull.material_override
	for c in visual.get_children():
		var mat := (c as MeshInstance3D).material_override as StandardMaterial3D
		if mat != null and mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED and not mat in _glow_mats:
			_glow_mats.append(mat)
	for part in BossMeshes.build_mirror_parts(visual, hull_length, hull_width, hull_height, TINT):
		var heart := parts.list.size() == Part.HEART
		if heart:
			parts.add_core(visual, part.pos, 1.45, core_health, part.glow, 2.1, 0.8)
		else:
			parts.add(visual, part.pos, 1.15, part_health, part.nodes, part.glow, 2.1)
	for k in 4:
		_chevrons.append(BossMeshes.guard_chevron(visual, -hull_length * 0.5 - 0.5 - 0.85 * k, 0.85))


# --- What the player and HUD ask ----------------------------------------------------------------

func stages() -> Array:
	return [[Part.WING_L, Part.WING_R, Part.TAIL], [Part.CRYSTAL_A, Part.CRYSTAL_B, Part.CRYSTAL_C], [Part.HEART, Part.HEART + 1, Part.HEART + 2]]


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
	return k >= 0 and has_part(Part.CRYSTAL_A + k)


## Between two attacks.
func is_resting() -> bool:
	return state == State.DUEL


func current_look() -> StringName:
	if mode == Mode.FIGHT and state == State.AIM or state == State.DASH and mode == Mode.FIGHT:
		var blue := blue_look()
		return blue if blue != &"" else &"charging"
	return super.current_look()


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
				_next_dash(first_aim[2])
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
	_reds_left = randi_range(0, 1)
	_is_first = false
	_enter(State.SET, set_time)


## Glides to where its dash and the player's both reach, and turns to the player. The next
## clash always starts from there.
func _take_distance(delta: float, player: Player) -> void:
	var at := Geo.flat(player.global_position)
	var out := Geo.flat(global_position) - at
	out = out.normalized() if out.length() > 0.5 else -player.get_forward()
	var spot := _post(at, out)
	linear_velocity = linear_velocity.lerp(((spot - Geo.flat(global_position)) * 5.0).limit_length(24.0), 1.0 - exp(-9.0 * delta))
	_face(player.global_position, 9.0)


## Where it takes its place to dash at a player at `at`: `out` from them, as far as duel_distance, but
## inside the arena and in sight. If there is no room it goes further around them.
func _post(at: Vector3, out: Vector3) -> Vector3:
	for k in 7:
		var way := out.rotated(Vector3.UP, 0.45 * k * _strafe)
		var dist := duel_distance
		while dist >= closest:
			if _is_good_post(at + way * dist):
				return at + way * dist
			dist -= 1.5
	return at + out * closest


func _is_good_post(spot: Vector3) -> bool:
	if spot.length() > Game.ARENA_RADIUS - 3.0:
		return false
	var cam := get_viewport().get_camera_3d()
	var view := get_viewport().get_visible_rect().grow(-40.0)
	return cam == null or view.has_point(cam.unproject_position(spot))


## Circles at the distance from which its dash reaches the player.
func _duel(player: Player) -> void:
	var to := Geo.to(global_position, player.global_position)
	var dist := to.length()
	var dir := to / maxf(dist, 0.001)
	if randf() < 0.008:
		_strafe = -_strafe
	var move := Geo.right_of(dir) * _strafe + dir * clampf((dist - duel_distance) * 0.45, -1.5, 1.5)
	if Geo.flat(global_position).length() > Game.ARENA_RADIUS - 6.0:
		move -= Geo.flat(global_position).normalized() * 1.5
	_steer(move.limit_length(1.0) * cruise_speed, 4.0)
	_face(player.global_position, 6.0)
	if _try_dodge(player):
		return
	if _state_left <= 0.0:
		_reds_left = randi_range(reds[phase].x, reds[phase].y)
		_is_first = true
		_next_dash(first_aim[phase])


## Sidesteps a dash that is about to hit, like the player would with a thrust.
func _try_dodge(player: Player) -> bool:
	if not has_part(Part.TAIL) or not player.is_dashing or _player_was_dashing or _dodge_wait > 0.0:
		return false
	var rel := Geo.flat(global_position - player.global_position)
	var f := player.get_forward()
	var ahead := rel.dot(f)
	var off := rel - f * ahead
	if ahead < 3.0 or off.length() > 3.4:
		return false
	_dodge_dir = off.normalized() if off.length() > 0.2 else Geo.right_of(f) * _strafe
	if (global_position + _dodge_dir * 6.0).length() > Game.ARENA_RADIUS - 2.0:
		_dodge_dir = -_dodge_dir
	_dodge_wait = dodge_cooldown
	Fx.afterimage(self, _hull.mesh, _hull.global_transform, TINT, 0.3)
	Fx.burst(self, global_position, TINT, 10, 8.0, 0.12)
	_enter(State.DODGE, 0.18)
	return true


## `follow`: seconds it turns with the player, the same for red and blue. Then its lane stands still,
## and only now it shows which one it is.
func _next_dash(follow: float) -> void:
	_is_blue = _reds_left <= 0
	_reds_left -= 1
	_enter(State.AIM, follow * (0.82 if has_power(Upgrades.Type.REFLEX) else 1.0) + _lock())
	Sound.play(&"warn", global_position)


func _lock() -> float:
	return lock_time if _is_blue else red_lock_time


func _aim(player: Player) -> void:
	# It glides into place while it aims, so its lane always reaches the player.
	var to := Geo.to(global_position, player.global_position)
	if _state_left > _lock() * 0.5:
		var way := _post(Geo.flat(player.global_position), -to.normalized()) - Geo.flat(global_position)
		_steer((way * 5.0).limit_length(glide_speed) if way.length() > 1.0 else Vector3.ZERO, 7.0)
	else:
		_steer(Vector3.ZERO, 7.0)
	angular_velocity.y = 0.0
	var follows := _state_left > _lock()
	if follows or _is_blue and _state_left > blue_follow:
		var lead := player.velocity.limit_length(13.0) * (0.2 if follows else 0.0)
		rotation.y = lerp_angle(rotation.y, Geo.yaw(to + lead), 1.0 - exp((-14.0 if follows else -5.0) * get_physics_process_delta_time()))
	# A dash that was blue may arrive before its own dash has left.
	if _is_blue and _began_blue and striking(player):
		dash_dir = _forward()
		_met = false
		_meet(player)
		if mode != Mode.FIGHT:
			return
	if _state_left <= 0.0:
		_start_dash(player)


## How far a dash goes from here: through the player and on, but not out of the arena.
func _length(player: Player) -> float:
	var far := Geo.to(global_position, player.global_position).length() + past_player
	return minf(clampf(far, 13.0, 27.0), maxf(Geo.to_edge(Geo.flat(global_position), _forward()) - 2.5, 4.0))


func _start_dash(player: Player) -> void:
	_enter(State.DASH, _length(player) / dash_speed)
	angular_velocity = Vector3.ZERO
	dash_dir = _forward()
	_dashes_left -= int(_is_blue)
	_met = false
	_dash_path.clear()
	_solid(false)
	_trail.begin_leg()
	Game.shake(0.2 if _is_blue else 0.12)
	Sound.play(&"thrust", global_position, 0.0, 0.7 if _is_blue else 0.85)
	Fx.ring(self, global_position, TINT, 3.4, 0.2)
	Fx.flash(self, global_position, TINT, 3.0, 8.0, 0.2)


func _dash(player: Player) -> void:
	linear_velocity = dash_dir * dash_speed
	angular_velocity.y = 0.0
	_dash_path.append(global_position)
	_trail.add_point(_tip(), dash_dir, 1.0)
	if not _met:
		if _is_blue and striking(player):
			_meet(player)
			if mode != Mode.FIGHT:
				return
		elif not player.is_invulnerable() and _touches(global_position, dash_dir, player.global_position):
			_met = true
			player.take_damage(dash_damage if _is_blue else red_damage, player.global_position)
			player.apply_push(_aside(player, global_position, dash_dir) * 20.0)
	if _state_left <= 0.0:
		_end_dash()
		_dash_done(player)


## Prow against prow. A dash from the side just passes.
func _meet(player: Player) -> void:
	var way := player.dash.direction
	if way.dot(dash_dir) > -0.5:
		return
	var rel := Geo.flat(player.global_position + way * player.hull_length * 0.5 - _tip())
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
	_let_powers_go(player)
	_is_first = false
	if not _is_blue:
		_next_dash(next_aim[phase])
		return
	rally = 0
	if _dashes_left <= 0:
		announced.emit("WINDED")
		Fx.burst(self, global_position, Color(0.6, 0.5, 0.65), 14, 6.0, 0.2)
		_stun()
	else:
		_enter(State.DUEL, 0.15 if has_power(Upgrades.Type.REFLEX) else 0.45)


## What goes off after each of its dashes: the wings, a ghost, a fan of embers, a shell of scrap.
func _let_powers_go(player: Player) -> void:
	var aim := player.global_position - global_position
	var fires := _is_blue or _is_first     # not after every dash of a row
	for w: int in [Part.WING_L, Part.WING_R]:
		if fires and has_part(w) and not guns.is_quiet():
			for k in 3:
				_shoot(point_position(w), aim.rotated(Vector3.UP, (-0.42 if w == Part.WING_L else 0.42) + 0.16 * (k - 1)), 10.0)
	if has_power(Upgrades.Type.DASH) and _dash_path.size() > 3:
		_echo = {"path": _dash_path.duplicate(), "index": 0, "wait": echo_delay, "hit": false, "dir": dash_dir}
	if fires and has_power(Upgrades.Type.FIRE):
		for k in 5:
			_shoot(global_position, aim.rotated(Vector3.UP, deg_to_rad(-28.0 + 14.0 * k)), 12.0)
	if fires and has_power(Upgrades.Type.WRECK):
		guns.shell_at(Geo.flat(player.global_position).limit_length(Game.ARENA_RADIUS - 1.0), 1.1, 2.6, 9.0)


func _shoot(from: Vector3, dir: Vector3, speed: float) -> void:
	guns.fire(Geo.flat(from) + Geo.flat(dir).normalized() * 2.5, dir, speed, 8.0)


func clash_ready(_player: Player) -> bool:
	return mode == Mode.FIGHT and _is_blue and (state == State.AIM and _state_left <= lock_time or state == State.DASH and not _met)


func clash_now(player: Player) -> bool:
	if not clash_ready(player):
		return false
	var f := _forward()
	var rel := Geo.flat(player.global_position - _tip())
	var ahead := rel.dot(f)
	return ahead > player.hull_length * 0.5 and ahead < player.strength.reach() + 3.0 and (rel - f * ahead).length() < clash_reach - 0.2


# --- The chase ---------------------------------------------------------------------------------------

func _on_open(player: Player) -> void:
	_echo = {}
	_flee_to = Geo.flat(player.global_position + player.dash.direction * (flee_distance + 1.0)).limit_length(Game.ARENA_RADIUS - 5.0)


## It slides away, out of the player's path but never out of reach of the next dash.
func _on_run_hit(_i: int, player: Player) -> void:
	var from := Geo.flat(player.dash.landing())
	var way := player.dash.direction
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
	var to := Geo.flat(_flee_to - global_position)
	linear_velocity = (to * 11.0).limit_length(48.0)
	if to.length() < 1.0:
		return
	rotation.y = lerp_angle(rotation.y, Geo.yaw(to), 1.0 - exp(-9.0 * delta))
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
		parts.list[Part.CRYSTAL_A + k].lit = tint * 2.0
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
	var facing := Basis(Vector3.UP, Geo.yaw(dir))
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

func _forward() -> Vector3:
	return Geo.flat(-global_basis.z).normalized()


func _tip() -> Vector3:
	return Geo.flat(global_position + _forward() * hull_length * 0.5)


## True if the player at `p` touches the dashing hull at `at`.
func _touches(at: Vector3, dir: Vector3, p: Vector3) -> bool:
	var rel := Geo.flat(p - at)
	var ahead := rel.dot(dir)
	return absf(ahead) < hull_length * 0.5 + 0.6 and (rel - dir * ahead).length() < hull_width * 0.5 + 0.2


func _show_guard() -> void:
	for k in _chevrons.size():
		_chevrons[k].visible = k < guard


func _show(_delta: float) -> void:
	var player := Game.player as Player
	_lane.visible = false
	if mode == Mode.FIGHT and is_instance_valid(player) and (state == State.AIM or state == State.DASH):
		var left := _length(player) - hull_length * 0.5 if state == State.AIM else dash_speed * maxf(_state_left, 0.0)
		_lane.lay(_tip(), _forward(), maxf(left, 0.5), hull_width + 0.4, state == State.DASH or _state_left <= _lock(), blue_lane(player))
	for m in _glow_mats:
		m.albedo_color = TINT * (1.9 if state == State.DASH else 1.25) * maxf(power.level, 0.14)


func _on_dying() -> void:
	_lane.visible = false
	_echo = {}
