class_name Weaver
extends TornBoss
## Three ships strung together with burning beams.
##  WEB    Everything outside the triangle burns. The fight is inside.
##  CLASH  The triangle closes in around the player. Dash out through a beam at the last moment,
##         when the beams turn blue, and the thread snaps. Out too early, and they just let go.
##  RUN    Long leaps from ship to ship around the triangle. From the second stage it turns.
##  Parts  One of each per ship: hoop (its guns), spool (a beam strung across the arena), heart.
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

enum State { WEAVE, TIGHTEN, THREADS }

@export var beam_damage: float = 17.0
@export var thread_damage: float = 16.0
@export var follow_speed: float = 7.0
@export var slips_to_tangle: int = 3
## By stage:
@export var close_time: Array[float] = [1.7, 1.5, 1.3]
@export var weave_time: Array[float] = [2.2, 1.9, 1.6]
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
var _attacks: int = 0
var _slips: int = 0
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
	core_health = 390.0      # shared by the three hearts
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
	return "Stay inside the triangle, and dash out when its beams turn blue"


func fight_text() -> String:
	return ["THE WEAVER", "SPOOLS OPEN", "HEARTS OPEN"][phase] + "  ·  DASH OUT AT THE LAST MOMENT"


func current_look() -> StringName:
	if mode == Mode.FIGHT:
		var player := Game.player as Player
		return &"dash_now" if is_instance_valid(player) and clash_now(player) else &""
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
			_shoot(delta, player)
			if _state_left <= 0.0 and web.is_live:
				_attack(at)
		State.THREADS:
			_follow(at, follow_speed, delta)
			_turn(_spin * delta)
			if _state_left <= 0.0:
				for t in _threads:
					t.mode = EnergyBeam.Mode.OFF
				_enter(State.WEAVE, weave_time[phase] * 0.5)
			elif _state_left < 1.1:
				for t in _threads:
					if t.mode == EnergyBeam.Mode.WARN:
						t.mode = EnergyBeam.Mode.ON
		State.TIGHTEN:
			_tighten(delta, player, at)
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


func _attack(at: Vector3) -> void:
	_attacks += 1
	var spools := parts_left([3, 4, 5])
	if _attacks % 3 == 0 and spools > 0:
		_string_threads(at, spools if phase > 0 else 1)
		return
	_close_in(close_time[phase])


func _close_in(duration: float) -> void:
	_close_total = duration
	_enter(State.TIGHTEN, duration)
	_radius = maxf(_radius, WIDE * 0.8)
	_spin = -_spin
	Sound.play(&"warn")
	for l in links:
		l.mode = EnergyBeam.Mode.ON


func _resume() -> void:
	_enter(State.WEAVE, weave_time[phase])


func _again() -> void:
	var player := Game.player as Player
	_center = Geo.flat(player.global_position).limit_length(Game.ARENA_RADIUS - RIM)
	_radius = WIDE * 0.85
	_close_in(1.1)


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
	rally = 0
	web.drop()
	_unstring()
	_enter(State.WEAVE, weave_time[phase])


func _unstring() -> void:
	for l in links:
		l.mode = EnergyBeam.Mode.OFF


func clash_now(player: Player) -> bool:
	if mode != Mode.FIGHT or state != State.TIGHTEN or _state_left > MIN_BLUE or _state_left < 0.02:
		return false
	return web.holds(player.global_position)


## Beams across the whole arena, one for every spool that still turns.
func _string_threads(at: Vector3, count: int) -> void:
	_enter(State.THREADS, 2.1)
	Sound.play(&"warn")
	for i in count:
		var dir := Vector3.RIGHT.rotated(Vector3.UP, _angle + PI * i / 3.0 + randf_range(-0.2, 0.2))
		var through := at + Vector3(randf_range(-2.5, 2.5), 0.0, randf_range(-2.5, 2.5))
		through = through.limit_length(Game.ARENA_RADIUS - 2.0)
		_threads[i].set_ends(through - dir * Geo.to_edge(through, -dir), through + dir * Geo.to_edge(through, dir))
		_threads[i].mode = EnergyBeam.Mode.WARN


## Hoops fire in turn. In the last stage the bare hearts spit rings.
func _shoot(delta: float, player: Player) -> void:
	_fire_wait -= delta
	if _fire_wait > 0.0 or guns.is_quiet():
		return
	_fire_ship = (_fire_ship + 1) % SHIPS
	var from := _pos[_fire_ship]
	if from.distance_to(player.global_position) < 5.0:
		return
	if has_part(_fire_ship):
		_fire_wait = 0.55
		for k in 3:
			var aim := (player.global_position - from).rotated(Vector3.UP, 0.2 * (k - 1))
			guns.fire(from + aim.normalized() * 2.2, aim, 11.0, 8.0)
	elif phase == 2 and has_part(6 + _fire_ship):
		_fire_wait = 0.7
		guns.ring_volley(8, from, 8.5, 8.0)


# --- Leaps --------------------------------------------------------------------------------------------------

func _on_open(player: Player) -> void:
	_unstring()
	for t in _threads:
		t.mode = EnergyBeam.Mode.OFF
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
		Mode.RUN:
			_radius = lerpf(_radius, LEAP, 1.0 - exp(-9.0 * delta))
			_turn(run_spin[phase] * delta)
		Mode.STAGGER:
			_radius = move_toward(_radius, WIDE * 0.8, 22.0 * delta)
		Mode.REEL:
			_radius = move_toward(_radius, WIDE, 20.0 * delta)


func _on_stage(_player: Player) -> void:
	_slips = 0
	_attacks = 0
	for t in _threads:
		t.mode = EnergyBeam.Mode.OFF


# --- What it looks like ----------------------------------------------------------------------------------------

func _show(delta: float) -> void:
	var player := Game.player as Player
	var blue := is_instance_valid(player) and clash_now(player)
	for i in SHIPS:
		var a := _angle + TAU * i / SHIPS
		var goal := _center + Vector3(cos(a), 0.0, sin(a)) * _radius
		_pos[i] = goal if mode == Mode.FIGHT and state == State.TIGHTEN else _pos[i].lerp(goal, 1.0 - exp(-12.0 * delta))
		ships[i].global_transform = Transform3D(Basis(Vector3.UP, -a + (PI if mode == Mode.RUN else 0.0) + _age * (0.6 if mode == Mode.STAGGER else 0.0)), _pos[i])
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
		web.tick(delta, _pos, mode == Mode.FIGHT, player)
		var near := _pos[0]
		for p in _pos:
			if p.distance_to(player.global_position) < near.distance_to(player.global_position):
				near = p
		global_position = near


func _on_dying() -> void:
	_unstring()
	web.drop()
	web.hide()
	for t in _threads:
		t.mode = EnergyBeam.Mode.OFF
