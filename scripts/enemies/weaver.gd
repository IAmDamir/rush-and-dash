class_name Weaver
extends TornBoss
## Three ships strung together with burning beams.
##  WEB    Everything outside the triangle burns. The fight is inside.
##  ROUNDS Before every clash it goes through the other attacks of its stage (ROUNDS): burning
##         threads across the arena, then shots; from the second stage both at once. Threads stand
##         still until it has been hurt in the second stage. From then on they sweep.
##  CLASH  The triangle closes in around the player. Dash out through a beam at the last moment,
##         when the beams turn blue, and the thread snaps. Out too early, and they just let go.
##  RUN    Long leaps from ship to ship around the triangle. From the second stage it turns.
##  Parts  One of each per ship: hoop (its guns), spool (a beam strung across the arena), heart.
##  ESCORT At the start of a stage, and after a run, ships come in to shield it (BossEscort). The
##         triangle opens to the rim, the web is gone, and it fires from there until they are down.
## A thrust passes through the beams unharmed. Slip out that way often enough and the ships
## tangle in their own thread: half open for a moment.
## This node itself sits on the ship nearest to the player, so weapons that aim at "the enemy"
## aim at a real ship.

const SHIPS := 3
const THREAD := Color(1.0, 0.3, 0.42)
const HULL_COLOR := Color(0.86, 0.8, 0.7)
const WIDE := 12.5
const RIM := 8.0                 ## its middle stays this far from the edge of the arena
const CATCH := 20.0              ## speed at which the triangle comes to a player who is outside
const TIGHT := 1.0
const LEAP := 5.4                ## distance of the ships from the middle during a run

## THREADS: beams across the arena. BARRAGE: shots. BOTH: at the same time. TIGHTEN: the clash.
## ESCORT: other ships shield it.
enum State { WEAVE, THREADS, BARRAGE, BOTH, TIGHTEN, ESCORT }

const ROUNDS := [
	[State.THREADS, State.BARRAGE, State.TIGHTEN],
	[State.BOTH, State.BOTH, State.TIGHTEN],
	[State.BOTH, State.BARRAGE, State.BOTH, State.TIGHTEN],
]
const ESCORTS: Array[Dictionary] = [
	{"drone": 6, "gunboat": 2},
	{"drone": 6, "gunboat": 1, "tether": 1, "mines": 1},
	{"drone": 6, "gunboat": 2, "frigate": 1},
]
const OPEN_WIDE := 23.5          ## the triangle while its escort flies
const ESCORT_FIRE := 1.5         ## seconds between two ships firing
const ESCORT_THREADS := 5.0      ## and between two sets of threads
const WARN_TIME := 1.0           ## a thread flickers this long before it burns
const SWEEP_FROM := 8.0          ## a moving thread starts this far beside the player

@export var beam_damage: float = 15.0
@export var thread_damage: float = 9.0
@export var shot_damage: float = 5.0
@export var follow_speed: float = 7.0
@export var slips_to_tangle: int = 2
@export var burn_time: float = 1.3             ## of a thread that stands still
@export var sweep_time: float = 2.6            ## and of one that moves
## By stage:
@export var close_time: Array[float] = [1.7, 1.5, 1.3]
@export var weave_time: Array[float] = [0.8, 0.7, 0.6]         ## breath between two attacks
@export var barrage_time: Array[float] = [2.7, 0.0, 2.2]
@export var fire_gap: Array[float] = [0.95, 1.1, 0.95]          ## between two ships firing
@export var run_spin: Array[float] = [0.0, 0.4, 0.65]

var state: State = State.WEAVE
var links: Array[EnergyBeam] = []             ## link i joins ship i and ship (i + 1) % 3
var ships: Array[Node3D] = []

var _pos: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _threads: Array[EnergyBeam] = []
var _center: Vector3 = Vector3.ZERO
var _angle: float = 0.0
var _radius: float = 4.0
var _spin: float = 0.8
var _state_left: float = 1.8
var _close_total: float = 1.5
var _step: int = 0                            ## in the round of its stage
var _sets: int = 0                            ## threads strung in this attack
var _drift: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]   ## speed of each thread
var _slips: int = 0
var _thread_wait: float = 0.0
var _fire_wait: float = 1.2
var _fire_ship: int = 0
var _burn_wait: float = 0.0
var _player_prev: Vector3 = Vector3.INF
var _knots: Array[MeshInstance3D] = []        ## on the threads, one row per layer of guard
var _knot_mat: StandardMaterial3D
var _hoops: Array[Node3D] = []

@onready var web: WeaverWeb = $Web


func _init() -> void:
	color = THREAD
	rallies = false
	guard_layers = [1, 1, 2]
	run_time = 1.8
	run_gap = 1.3


func _ready() -> void:
	super._ready()
	# Dashes find the ships by distance, so no physics is needed.
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	freeze = true
	collision_layer = 0
	collision_mask = 0
	_center = global_position
	escort.waves = ESCORTS


func _build_visual() -> void:
	var models: Array[Dictionary] = []
	for i in SHIPS:
		var holder := Node3D.new()
		holder.top_level = true
		add_child(holder)
		var model := BossMeshes.build_spindle(holder, 5.4, 2.3, HULL_COLOR, THREAD)
		models.append(model)
		_hoops.append(model.hoop)
		ships.append(holder)
	for m in models:
		parts.add(ships[models.find(m)], Vector3.ZERO, 1.45, part_health, [m.hoop], m.hoop_glow, 1.9)
	for m in models:
		parts.add(ships[models.find(m)], Vector3.ZERO, 1.45, part_health, [m.spool], m.spool_glow, 1.9)
	for m in models:
		parts.add(ships[models.find(m)], Vector3.ZERO, 1.45, core_health / 3.0, [m.eye], m.core_mat, 1.9)
	_knot_mat = MeshKit.glow(Color(1.0, 0.75, 0.5), 2.0)
	for i in SHIPS:
		for list: Array in [links, _threads]:
			var beam := EnergyBeam.new()
			beam.color = THREAD
			add_child(beam)
			list.append(beam)
		for k in 3:
			var knot := MeshInstance3D.new()
			var bead := BoxMesh.new()
			bead.size = Vector3.ONE * 0.6
			knot.mesh = bead
			knot.material_override = _knot_mat
			knot.top_level = true
			knot.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			add_child(knot)
			_knots.append(knot)


# --- What the player and HUD ask ----------------------------------------------------------------

func stages() -> Array:
	return [[0, 1, 2], [3, 4, 5], [6, 7, 8]]


func hit_radius() -> float:
	return 1.6


## Between two attacks.
func is_resting() -> bool:
	return state == State.WEAVE


func covers(at: Vector3, margin: float) -> bool:
	for p in _pos:
		if Vector2(p.x - at.x, p.z - at.z).length() < 1.8 + margin:
			return true
	return false


func body_point() -> Vector3:
	return _pos[randi() % SHIPS] + Vector3(randf_range(-0.8, 0.8), 0.0, randf_range(-1.2, 1.2))


func view_point() -> Vector3:
	return _center


func hint() -> String:
	return "Destroy its escort to break its shield"


func clash_hint() -> String:
	return "Stay inside the triangle, and dash out when its beams turn blue"


func fight_text() -> String:
	return ["THE WEAVER", "SPOOLS OPEN", "HEARTS OPEN"][phase] + "  ·  DASH OUT AT THE LAST MOMENT"


func current_look() -> StringName:
	if mode == Mode.FIGHT and state != State.ESCORT:
		return blue_look()
	return super.current_look()


# --- The fight ----------------------------------------------------------------------------------------

func _fight(delta: float, player: Player) -> void:
	_state_left -= delta
	_burn_wait -= delta
	var at := Geo.flat(player.global_position)
	match state:
		State.WEAVE:
			_follow(at, follow_speed, delta)
			_radius = move_toward(_radius, WIDE, 14.0 * delta)
			_turn(_spin * (1.0 + 0.25 * phase) * delta)
			if _state_left <= 0.0 and escort.is_wanted():
				_open_wide()
			elif _state_left <= 0.0 and web.is_live:
				_attack(at)
		State.THREADS, State.BOTH:
			_follow(at, follow_speed, delta)
			_turn(_spin * delta)
			_burn_threads(delta, at)
			if state == State.BOTH:
				_shoot(delta, player)
		State.BARRAGE:
			_follow(at, follow_speed, delta)
			_turn(_spin * delta)
			_shoot(delta, player)
			if _state_left <= 0.0:
				_enter(State.WEAVE, weave_time[phase])
		State.TIGHTEN:
			_tighten(delta, player, at)
		State.ESCORT:
			_stand_back(delta, player, at)
	for t in _threads:
		if t.mode == EnergyBeam.Mode.ON and _burn_wait <= 0.0 and t.burn_player(thread_damage):
			_burn_wait = 0.8
	_player_prev = at


func _enter(next: State, duration: float) -> void:
	state = next
	_state_left = duration
	status_changed.emit()


func _follow(at: Vector3, speed: float, delta: float) -> void:
	if not web.is_live and state != State.TIGHTEN:
		speed = CATCH
	_center = _center.move_toward(at, speed * delta).limit_length(Game.ARENA_RADIUS - RIM)


func _turn(by: float) -> void:
	_angle = wrapf(_angle + by, -PI, PI)


## Its ships go to the rim, the web comes off, and the escort flies in.
func _open_wide() -> void:
	_cut_threads()
	_unstring()
	web.drop()
	_thread_wait = ESCORT_THREADS * 0.6
	_fire_wait = 2.0
	_enter(State.ESCORT, 0.0)
	escort.call_in()


## It fires from the rim, one ship at a time, and strings a thread now and then.
func _stand_back(delta: float, player: Player, at: Vector3) -> void:
	_center = _center.move_toward(Vector3.ZERO, CATCH * delta)
	_radius = move_toward(_radius, OPEN_WIDE, 22.0 * delta)
	_turn(_spin * 0.35 * delta)
	_shoot(delta, player)
	_thread_wait -= delta
	if _threads[0].mode == EnergyBeam.Mode.OFF:
		if _thread_wait <= 0.0:
			_thread_wait = ESCORT_THREADS
			_string_threads(State.ESCORT, at)
	else:
		_burn_threads(delta, at)
	if not escort.is_out():
		_cut_threads()
		_step = ROUNDS[phase].size() - 1 - int(phase > 0)   # nearly straight to the clash
		_enter(State.WEAVE, weave_time[phase])


func _attack(at: Vector3) -> void:
	var next: State = ROUNDS[phase][_step]
	_step = (_step + 1) % ROUNDS[phase].size()
	match next:
		State.TIGHTEN:
			_close_in(close_time[phase])
		State.BARRAGE:
			_enter(next, barrage_time[phase])
			_fire_wait = 0.4
			Sound.play(&"warn")
		_:
			_sets = 0
			_fire_wait = WARN_TIME * 0.7
			_string_threads(next, at)


## Its threads move once it has been hurt in the second stage.
func sweeps() -> bool:
	return phase == 2 or phase == 1 and [3, 4, 5].any(func(i: int) -> bool: return parts.list[i].hp < parts.list[i].max_hp * 0.75)


func _close_in(duration: float) -> void:
	_close_total = duration
	_enter(State.TIGHTEN, duration)
	_radius = maxf(_radius, WIDE * 0.8)
	_spin = -_spin
	Sound.play(&"warn")
	for l in links:
		l.mode = EnergyBeam.Mode.ON


func _resume() -> void:
	_step = 0
	_cut_threads()
	_enter(State.WEAVE, weave_time[phase])


## The triangle closes, slowly at first, then all at once.
func _tighten(delta: float, player: Player, at: Vector3) -> void:
	var done := clampf(1.0 - _state_left / _close_total, 0.0, 1.0)
	_follow(at, follow_speed * lerpf(1.8, 0.8, done), delta)
	_radius = lerpf(WIDE, TIGHT, pow(done, 1.9))
	_turn(_spin * (0.7 + 0.3 * phase) * delta)
	if player.is_dashing and _player_prev != Vector3.INF:
		for l in links:
			if not l.crossed_by(_player_prev, at + player.dash.direction * player.hull_length * 0.5):
				continue
			var way := player.dash.direction
			if _began_blue:
				_slips = 0
				_unstring()
				_land_clash(player, l.closest(at), -way)
			else:
				announced.emit("TOO EARLY")
				_let_go()
			return
	if _state_left <= 0.0 and _began_blue and striking(player):
		# The dash was on blue but ended inside: the beams close on its prow.
		_slips = 0
		_unstring()
		_land_clash(player, at, -player.dash.direction)
		return
	if _state_left <= 0.0:
		var hit := false
		for l in links:
			l.mode = EnergyBeam.Mode.ON
			hit = hit or l.closest(at).distance_to(at) < 2.2
		if hit and not player.is_invulnerable():
			player.take_damage(beam_damage, player.global_position)
			player.apply_push(Vector3(randf() - 0.5, 0.0, randf() - 0.5).normalized() * 20.0)
			Fx.flash(self, at, THREAD, 5.0, 10.0, 0.3)
		else:
			_slips += 1
		_let_go()
		if _slips >= slips_to_tangle:
			_slips = 0
			announced.emit("TANGLED")
			_radius = 5.0
			_stun()
		return
	# A thrust slips through; just flying into a beam burns.
	if _burn_wait <= 0.0 and _state_left > 0.12:
		for l in links:
			if l.burn_player(beam_damage * 0.6):
				_burn_wait = 0.9
				return


func _let_go() -> void:
	web.drop()
	_unstring()
	_enter(State.WEAVE, weave_time[phase])


func _unstring() -> void:
	for l in links:
		l.mode = EnergyBeam.Mode.OFF


func clash_ready(_player: Player) -> bool:
	return mode == Mode.FIGHT and state == State.TIGHTEN and _state_left <= MIN_BLUE and _state_left >= 0.02


func clash_now(player: Player) -> bool:
	return clash_ready(player) and web.holds(player.global_position)


func clash_point() -> Vector3:
	return _center


## Beams across the whole arena: two in the first stage, then one for every spool left. When they
## sweep there are two: they start beside the player and move over to the other side.
func _string_threads(next: State, at: Vector3) -> void:
	var moving := sweeps()
	_sets += 1
	_enter(next, WARN_TIME + (sweep_time if moving else burn_time))
	Sound.play(&"warn")
	var count := 2 if phase == 0 or moving else maxi(parts_left(stages()[phase]), 1)
	for i in count:
		var dir := Vector3.RIGHT.rotated(Vector3.UP, _angle + PI * i / count + randf_range(-0.2, 0.2))
		var across := Geo.right_of(dir)
		var aside := randf_range(-1.5, 1.5) if i == 0 else randf_range(3.0, 5.0) * (1.0 if i == 1 else -1.0)
		_drift[i] = Vector3.ZERO
		if moving:
			var side := 1.0 if randf() < 0.5 else -1.0
			aside = -SWEEP_FROM * side
			_drift[i] = across * side * SWEEP_FROM * 2.0 / sweep_time
		_lay_thread(i, at + across * aside, dir)
		_threads[i].mode = EnergyBeam.Mode.WARN


func _lay_thread(i: int, through: Vector3, dir: Vector3) -> void:
	through = through.limit_length(Game.ARENA_RADIUS - 2.0)
	_threads[i].set_ends(through - dir * Geo.to_edge(through, -dir), through + dir * Geo.to_edge(through, dir))


## They flicker, then burn. One that will sweep already creeps the way it is going to go.
func _burn_threads(delta: float, at: Vector3) -> void:
	var burns := _state_left < (sweep_time if sweeps() else burn_time)
	for i in SHIPS:
		var t := _threads[i]
		if t.mode == EnergyBeam.Mode.OFF:
			continue
		if burns and t.mode == EnergyBeam.Mode.WARN:
			t.mode = EnergyBeam.Mode.ON
		if _drift[i] != Vector3.ZERO:
			var dir := (t.b - t.a).normalized()
			_lay_thread(i, t.a.lerp(t.b, 0.5) + _drift[i] * (1.0 if burns else 0.2) * delta, dir)
	if _state_left > 0.0:
		return
	_cut_threads()
	if state == State.ESCORT:
		return
	if state == State.THREADS and _sets < 2:
		_string_threads(state, at)
	else:
		_enter(State.WEAVE, weave_time[phase])


func _cut_threads() -> void:
	for t in _threads:
		t.mode = EnergyBeam.Mode.OFF


## The ships fire in turn: hoops straight at the player, spools past both sides, hearts in rings.
func _shoot(delta: float, player: Player) -> void:
	_fire_wait -= delta
	if _fire_wait > 0.0 or guns.is_quiet():
		return
	_fire_ship = (_fire_ship + 1) % SHIPS
	var from := _pos[_fire_ship]
	if from.distance_to(player.global_position) < 5.0:
		return
	_fire_wait = ESCORT_FIRE if state == State.ESCORT else fire_gap[phase] * (1.4 if state == State.BOTH and phase == 2 else 1.0)
	if has_part(_fire_ship):
		for k in 3:
			var aim := (player.global_position - from).rotated(Vector3.UP, 0.2 * (k - 1))
			guns.fire(from + aim.normalized() * 2.2, aim, 10.0, shot_damage)
	elif phase == 1 and has_part(3 + _fire_ship):
		for side: float in [-1.0, 1.0]:   # one past each side of the player
			var aim := (player.global_position - from).rotated(Vector3.UP, 0.16 * side)
			guns.fire(from + aim.normalized() * 2.2, aim, 9.5, shot_damage)
	elif phase == 2 and has_part(6 + _fire_ship):
		guns.ring_volley(8, from, 8.5, shot_damage)


# --- Leaps --------------------------------------------------------------------------------------------------

func _on_open(player: Player) -> void:
	_unstring()
	_cut_threads()
	# The nearest ship that still has its part lies right ahead.
	var way := player.dash.direction
	_center = (player.global_position + way * 2.0).limit_length(Game.ARENA_RADIUS - LEAP - 2.0)
	_center.y = 0.0
	for i in SHIPS:
		if stages()[phase][i] in exposed_points():
			_angle = atan2(way.z, way.x) - TAU * i / SHIPS
			break


func _hold(delta: float) -> void:
	match mode:
		Mode.RUN, Mode.FINISH:
			_radius = lerpf(_radius, LEAP, 1.0 - exp(-9.0 * delta))
			_turn(run_spin[phase] * delta)
		Mode.STAGGER:
			_radius = move_toward(_radius, WIDE * 0.8, 22.0 * delta)
		Mode.REEL:
			_radius = move_toward(_radius, WIDE, 20.0 * delta)


func _on_stage(_player: Player) -> void:
	_slips = 0
	_cut_threads()


# --- What it looks like ----------------------------------------------------------------------------------------

func _show(delta: float) -> void:
	var player := Game.player as Player
	var blue := is_instance_valid(player) and clash_ready(player)
	for i in SHIPS:
		var a := _angle + TAU * i / SHIPS
		var goal := _center + Vector3(cos(a), 0.0, sin(a)) * _radius
		_pos[i] = goal if mode == Mode.FIGHT and state == State.TIGHTEN else _pos[i].lerp(goal, 1.0 - exp(-12.0 * delta))
		ships[i].global_transform = Transform3D(Basis(Vector3.UP, -a + (PI if lies_low() else 0.0) + _age * (0.6 if mode == Mode.STAGGER else 0.0)), _pos[i])
		if has_part(i):
			_hoops[i].rotation.z += delta * 3.0 * power.level
	for i in SHIPS:
		var l := links[i]
		var b := _pos[(i + 1) % SHIPS]
		l.set_ends(_pos[i], b)
		l.color = OPEN if blue else THREAD
		l.power = 1.7 if blue else 1.0
		for k in 3:
			var knot := _knots[i * 3 + k]
			knot.visible = l.mode == EnergyBeam.Mode.ON and k < guard
			knot.global_position = _pos[i].lerp(b, 0.5 + (float(k) - (guard - 1) * 0.5) * 0.1) + Vector3.UP * 0.3
			knot.rotation.y = _age * 4.0
	if is_instance_valid(player):
		web.tick(delta, _pos, mode == Mode.FIGHT and state != State.ESCORT and not escort.is_wanted(), player)
		escort.tick(delta, _pos, 1.6)
		var near := _pos[0]
		for p in _pos:
			if p.distance_to(player.global_position) < near.distance_to(player.global_position):
				near = p
		global_position = near


func _on_dying() -> void:
	_unstring()
	web.drop()
	web.hide()
	_cut_threads()
