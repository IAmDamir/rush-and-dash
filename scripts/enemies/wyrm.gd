class_name Wyrm
extends TornBoss
## A pack of trains that hunt from beyond the edge of the arena.
##  CLASH  They lunge across in marked lanes, a few times in a row. The last one to come shows the
##         blue light and follows the player with its lane: dash into it head-on. The others only
##         come close, their lanes stay where they were laid, and their jaws bite.
##  RUN    The train it hits derails, and its cars scatter over the floor. Dash from wreck to wreck.
##  Parts  Three cars and the engine, per train.
## Every stage costs it one train. Those that lunge never shoot.
##  1  Three side by side, then two that cross and the blue one after them. Two more run through
##     the arena beside the player.
##  2  A long one cuts through the arena three times, one lane after the other, and its body stays
##     there as a wall (WyrmCoil). The blue one comes down the lane that is left. Others pass
##     outside and fire rows of shots along the floor.
##  3  The last one, burning, comes three times, blue the third time. One more fires from outside.
##     Once it lies open every dash tears a part off: one good run ends it.
## Whoever only dodges sees the marked train run hot and stall now and then.

const TRAINS := 3
const CARS := 3
const PER_TRAIN := CARS + 1
const CAR_GAP := 4.1             ## meters between two cars
const NOSE := 3.6                ## from the middle of an engine to the tips of its jaws
const BEYOND := 13.0             ## how far outside the arena a lunge starts
const HALF_WIDTH := 1.7
const NEAR := 3.4                ## the others pass the player at least this far off, ...
const FAR := 6.5                 ## ... and at most this far
const LOCK := 0.6                ## seconds before the blue one leaves its lane stands still
const COILS := 3                 ## passes of the long train, ...
const COIL_BEAT := 0.95          ## ... this many seconds apart
const COIL_NEAR := 4.2           ## distance of its walls from where the player is
const COIL_FAR := 7.0
const PASSES := [2, 2, 3]        ## lunges in a row, by stage
const LAST_HULL := 85.0          ## of each part of the last train: one dash

const STRAINED := 90          ## as many dodges as this: it stalls even after a bite

enum State { REST, COIL, MARK, LUNGE }

@export var mark_time: Array[float] = [1.4, 1.3, 1.05]     ## warning before a lunge, by stage
@export var lunge_speed: Array[float] = [34.0, 37.0, 41.0]
@export var rest_time: Array[float] = [1.3, 1.0, 1.0]
@export var lane_gap: float = 9.5
@export var bite_damage: float = 16.0
@export var clash_reach: float = 2.7
@export var dodges_to_stall: int = 2


class Train:
	var on: Array[Node3D] = []         ## holders: the cars from front to back, then the engine
	var body: Array[Node3D] = []       ## the meshes on them
	var chevrons: Array[Node3D] = []
	var lane: WarningLane
	var from := Vector3.ZERO           ## where its lunge starts
	var dir := Vector3.FORWARD
	var gone: float = 0.0              ## meters of the lunge behind it
	var delay: float = 0.0
	var runs: bool = false             ## takes part in this lunge
	var met: bool = false
	var shown: StringName = &""
	var goals: Array[Vector3] = []
	var spins: Array[float] = []


var state: State = State.REST
var lit: Train = null            ## the one that shows the blue light
var trains: Array[Train] = []
var outriders: Array[WyrmOutrider] = []
var coils: Array[WyrmCoil] = []

var _state_left: float = 1.5
var _mark_total: float = 1.5
var _dodged: int = 0
var _in_row: int = 0             ## lunges since it rested
var _way: Vector3 = Vector3.FORWARD    ## the last lunges of a row run along it
var _coils_left: int = 0
var _fire_wait: float = 0.0
var _scattered: bool = false
var _leaving: bool = false
var _last_torn: int = 0


func _init() -> void:
	rallies = false
	guard_layers = [1, 1, 2]
	run_time = 1.8
	run_gap = 1.25
	stun_time = 2.8
	far_view = 1.45


func _ready() -> void:
	super._ready()
	wing.waves = [{"drone": 3}, {"drone": 3}, {"drone": 3, "gunboat": 1}]
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = true
	collision_layer = 0
	collision_mask = 0
	for t in trains:
		t.lane = WarningLane.put_on(self)
		_put_away(t)
	for i in 2:
		var rider := WyrmOutrider.new()
		add_child(rider)
		outriders.append(rider)
	for i in COILS:
		var coil := WyrmCoil.new()
		add_child(coil)
		coils.append(coil)


func _build_visual() -> void:
	for k in TRAINS:
		var t := Train.new()
		for i in PER_TRAIN:
			var on := Node3D.new()
			on.top_level = true
			add_child(on)
			var body := Node3D.new()
			body.scale = Vector3.ONE * 1.35
			on.add_child(body)
			var model := BossMeshes.build_wyrm_head(body) if i == CARS else BossMeshes.build_wyrm_car(body, i == CARS - 1)
			t.on.append(on)
			t.body.append(body)
			t.goals.append(Vector3.ZERO)
			t.spins.append(0.0)
			parts.add(on, Vector3.ZERO, 1.6 if i == CARS else 1.35, LAST_HULL if k == TRAINS - 1 else part_health, [body], model.core_mat, 1.7)
		for c in TRAINS:
			t.chevrons.append(BossMeshes.guard_chevron(t.body[CARS], -2.75 - 0.75 * c, 0.75))
		trains.append(t)


# --- What the player and HUD ask --------------------------------------------------------------

func stages() -> Array:
	return [[0, 1, 2, 3], [4, 5, 6, 7], [8, 9, 10, 11]]


## The train that is taken apart in this stage.
func prey() -> Train:
	return trains[phase]


## The last train falls apart in one run.
func share_a_hit() -> float:
	return 1.0 if phase == TRAINS - 1 else hit_share


## Its other wrecks are gone: the last dashes go through the one that is left.
func wreck_points() -> Array[int]:
	return [_last_torn]


func _tear(i: int) -> void:
	_last_torn = i
	super._tear(i)


func hit_radius() -> float:
	return 2.4


## Trains that have left stay hidden where they were last seen: only what is visible is there.
func covers(at: Vector3, margin: float) -> bool:
	for t in trains:
		for i in PER_TRAIN:
			if _has(t, i) and t.on[i].visible and Vector2(t.on[i].global_position.x - at.x, t.on[i].global_position.z - at.z).length() < 2.0 + margin:
				return true
	return false


func body_point() -> Vector3:
	var t := prey()
	var i := randi() % PER_TRAIN
	if not _has(t, i):
		i = CARS
	return t.on[i].global_position


func view_point() -> Vector3:
	var player := Game.player as Player
	if mode != Mode.FIGHT:
		var at := prey().on[CARS].global_position
		if lies_low() and parts.target >= 0:
			at = point_position(parts.target)
		return at.limit_length(Game.ARENA_RADIUS)
	if not is_instance_valid(player):
		return Vector3.ZERO
	var from := Vector3.ZERO
	if state != State.REST:
		# Toward where they all come from, so it does not give the marked one away.
		for t in trains:
			if t.runs:
				from -= t.dir * 13.0
	return player.global_position + from


func hint() -> String:
	return "Dodge the red trains, and dash head-on into the one that shows blue lights"


func fight_text() -> String:
	return ["THREE TRAINS  ·  BLUE COMES LAST", "THE LONG TRAIN  ·  BLUE COMES LAST", "LAST TRAIN  ·  BLUE COMES LAST"][phase]


## Between two attacks.
func is_resting() -> bool:
	return state == State.REST


func current_look() -> StringName:
	if mode == Mode.FIGHT:
		return lit.shown if lit != null and state != State.REST else &""
	return super.current_look()


func _has(t: Train, i: int) -> bool:
	return has_part(trains.find(t) * PER_TRAIN + i)


func cars_left(t: Train) -> int:
	var n := 0
	for i in CARS:
		n += int(_has(t, i))
	return n


# --- Lunges --------------------------------------------------------------------------------------

func _fight(delta: float, player: Player) -> void:
	_state_left -= delta
	match state:
		State.REST:
			if _state_left <= 0.0:
				_mark(player)
		State.COIL:
			_coil_up(player)
		State.MARK:
			_aim(player)
			if _state_left <= 0.0:
				_enter(State.LUNGE, 0.0)
				Sound.play(&"thunder", null, -7.0, 0.8)
				Game.shake(0.3)
		State.LUNGE:
			_aim(player)
			_lunge(delta, player)


func _enter(next: State, duration: float) -> void:
	state = next
	_state_left = duration
	status_changed.emit()


func _resume() -> void:
	lit = null
	_in_row = 0
	for t in trains:
		_put_away(t)
	_let_go()
	_enter(State.REST, rest_time[phase])


## The long train leaves the arena.
func _let_go() -> void:
	_coils_left = 0
	for coil in coils:
		coil.leave()


## Chooses the lanes of the next lunge. Only the last one of a row has a blue train.
func _mark(player: Player) -> void:
	if _in_row == 0:
		_way = Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
		if phase == 1:
			_send_outriders(player)
			_coils_left = COILS
			_enter(State.COIL, 0.3)
			Sound.play(&"warn")
			return
	var is_blue: bool = _in_row == PASSES[phase] - 1
	_mark_total = mark_time[phase] * (1.0 if _in_row == 0 or is_blue else 0.85)
	lit = prey() if is_blue else null
	if phase == 2 and _in_row > 0:
		_way = _way.rotated(Vector3.UP, randf_range(1.0, 2.2) * (1.0 if randf() < 0.5 else -1.0))
	var reds: Array[Train] = []
	for t in trains.slice(phase):
		if t != lit and phase != 1:   # in the second stage the long train was all the red there is
			reds.append(t)
	reds.shuffle()
	var shift := randf_range(-4.0, 4.0)
	var side := 1.0 if randf() < 0.5 else -1.0
	for k in reds.size():
		if phase == 0 and _in_row == 0:
			_set_off(reds[k], _way, 0.0, player, lane_gap * (k - 1) + shift)    # side by side
		elif reds.size() > 1:
			# They cross, one after the other, and pass the player on both sides.
			_set_off(reds[k], _way.rotated(Vector3.UP, side * randf_range(1.0, 1.5)), 0.45 * k, player, side * randf_range(NEAR, FAR) if k > 0 else 0.0)
			side = -side
		else:
			_set_off(reds[k], _way, 0.0, player, side * randf_range(0.0, FAR))
	if lit != null:
		_set_off(lit, _way, 0.45 * reds.size() + (0.4 if not reds.is_empty() else 0.0), player, 0.0)
	_send_outriders(player)
	_enter(State.MARK, _mark_total)
	Sound.play(&"warn")


func _set_off(t: Train, way: Vector3, delay: float, player: Player, aside: float) -> void:
	t.runs = true
	t.met = false
	t.gone = 0.0
	t.dir = way
	t.delay = delay
	_lay(t, player.global_position + Geo.right_of(way) * aside)


## Its lane leads through this point.
func _lay(t: Train, through: Vector3) -> void:
	through = Geo.flat(through).limit_length(Game.ARENA_RADIUS - 5.0)
	t.from = through - t.dir * (Geo.to_edge(through, -t.dir) + BEYOND)


## The long train cuts off one side after the other: always the one with more room.
func _coil_up(player: Player) -> void:
	if _state_left > 0.0:
		return
	if _coils_left <= 0:
		_in_row += 1
		_mark(player)
		return
	var at := player.global_position
	var across := Geo.right_of(_way)
	var room: Array[float] = [Geo.to_edge(at, -across), Geo.to_edge(at, across)]    # to its left and right
	for coil in coils:
		if coil.is_shown():
			var off := -coil.aside_of(at).dot(across)
			room[int(off > 0.0)] = minf(room[int(off > 0.0)], absf(off))
	var side := 1.0 if room[1] > room[0] else -1.0
	var gap := minf(randf_range(COIL_NEAR, COIL_FAR), maxf(room.max() - 1.5, COIL_NEAR))
	var way := _way.rotated(Vector3.UP, randf_range(-0.1, 0.1)) * (1.0 if _coils_left % 2 == 0 else -1.0)
	coils[COILS - _coils_left].strike(at + across * side * gap, way, 0.0)
	_coils_left -= 1
	_enter(State.COIL, COIL_BEAT)
	Sound.play(&"warn")


## The first stage: two through the arena, one on each side of the player, while the others cross.
## Later: along the outside, in opposite directions. The last stage has only one left.
func _send_outriders(player: Player) -> void:
	if outriders.any(func(o: WyrmOutrider) -> bool: return o.is_out):
		return
	if phase == 0:
		if lit == null:
			return
		var across := _way.rotated(Vector3.UP, randf_range(-0.4, 0.4))
		var at := player.global_position.dot(Geo.right_of(across))
		for i in 2:
			var aside := at + (9.0 if i == 0 else -9.0) + randf_range(-1.5, 1.5)
			if absf(aside) < Game.ARENA_RADIUS - 5.0:
				outriders[i].flank(across if i == 0 else -across, aside if i == 0 else -aside, 1.1 + 0.5 * i)
		return
	# Their shots fly along the lanes, so they do not hide behind the walls of the long train.
	var side := 1.0 if randf() < 0.5 else -1.0
	var shift := randf() * outriders[0].column
	var beside := Geo.right_of(_way)
	for i in (2 if phase == 1 else 1):
		outriders[i].curtain(beside if i == 0 else -beside, side, 1.2 * i, beside, shift)


## The blue one stays on the player until it is about to leave.
func _aim(player: Player) -> void:
	if lit != null and lit.runs and _leaves_in(lit) > LOCK:
		_lay(lit, player.global_position)


## Seconds until a train starts to move.
func _leaves_in(t: Train) -> float:
	return maxf(t.delay, 0.0) + (_state_left if state == State.MARK else 0.0)


func _lunge(delta: float, player: Player) -> void:
	var speed := lunge_speed[phase]
	var busy := false
	for t in trains:
		if not t.runs:
			continue
		t.delay -= delta
		if t.delay > 0.0:
			busy = true
			continue
		t.gone += speed * delta
		_line_up(t)
		if t.gone < _length_of(t) + CAR_GAP * PER_TRAIN:
			busy = true
		else:
			_put_away(t)
			continue
		_meet(t, player)
		if mode != Mode.FIGHT:
			return
		if phase == 2:
			_drop_fire(t, delta)
	if lit != null and lit.runs and _dodged >= (STRAINED if lit.met else dodges_to_stall) and lit.gone > _length_of(lit) * 0.62:
		_stall()
		return
	if not busy:
		_after_lunge()


func _after_lunge() -> void:
	if lit != null:
		_dodged += 1
		_let_go()
	if _in_row < PASSES[phase] - 1:
		_in_row += 1
		_mark(Game.player as Player)
		return
	_in_row = 0
	lit = null
	_enter(State.REST, rest_time[phase])


## The whole way of a lunge, from start to the far edge.
func _length_of(t: Train) -> float:
	return BEYOND + Geo.to_edge(t.from + t.dir * BEYOND, t.dir) + 6.0


## Engine first, cars in a row behind it.
func _line_up(t: Train) -> void:
	var head := t.from + t.dir * t.gone
	var yaw := Geo.yaw(t.dir)
	var row := 0
	for k in PER_TRAIN:
		var i := CARS if k == 0 else k - 1
		if not _has(t, i):
			continue
		var fresh := not t.on[i].visible
		t.on[i].visible = true
		t.on[i].global_transform = Transform3D(Basis(Vector3.UP, yaw), head - t.dir * CAR_GAP * row)
		if fresh:
			t.on[i].reset_physics_interpolation()
		row += 1


## Jaws against prow, or the train against whoever stands in its lane.
func _meet(t: Train, player: Player) -> void:
	if t.met or player.is_dead:
		return
	var head := t.from + t.dir * (t.gone + NOSE)
	var side := Geo.right_of(t.dir)
	if player.is_dashing or (t == lit and striking(player)):
		var way := player.dash.direction
		var rel := player.global_position + way * player.hull_length * 0.5 - head
		var ahead := rel.dot(t.dir)
		if way.dot(t.dir) > -0.6 or ahead > 1.6 or ahead < -5.0 or absf(rel.dot(side)) > clash_reach:
			return
		t.met = true
		if t == lit:
			_dodged = 0
			for o in trains:   # the others pass, but their attack is over
				if o != t:
					_put_away(o)
			_let_go()
			_land_clash(player, head, t.dir)
			if mode == Mode.STAGGER:
				_leaving = true
				for i in PER_TRAIN:
					t.goals[i] = t.on[i].global_position - t.dir * 45.0
					t.spins[i] = 0.0
		else:
			_spoil_clash(player, head, "NOT THAT ONE", _aside(player, head, t.dir) * 24.0)
			Sound.play(&"crash", head, 0.0, 0.8)
		return
	if player.is_invulnerable():
		return
	var off := player.global_position - head
	var back := -off.dot(t.dir)
	if absf(off.dot(side)) < HALF_WIDTH + 0.9 and back > -1.5 and back < NOSE * 2.0 + CAR_GAP * cars_left(t):
		for o in trains:
			o.met = true   # one bite a lunge: the shove must not end in the next jaws
		player.take_damage(bite_damage, player.global_position)
		player.apply_push(_aside(player, head, t.dir) * 22.0)


## The last train burns: it leaves blasts in its lane.
func _drop_fire(t: Train, delta: float) -> void:
	_fire_wait -= delta
	var at := t.from + t.dir * (t.gone - 2.0)
	if _fire_wait > 0.0 or at.length() > Game.ARENA_RADIUS - 2.0:
		return
	_fire_wait = 0.24
	guns.shell_at(at, 0.85, 2.2, 8.0)


## Its trains are away while it rests: it stalls at the end of the next lunge instead.
func _on_buckle() -> void:
	_dodged = STRAINED


## Dodged often enough, it runs hot and stops in the middle of the arena.
func _stall() -> void:
	_dodged = 0
	for t in trains:
		if t != lit:
			_put_away(t)
	_let_go()
	Fx.burst(self, lit.on[CARS].global_position, Color(0.8, 0.8, 0.85), 30, 9.0, 0.3)
	Sound.play(&"power_down", lit.on[CARS].global_position)
	announced.emit("IT STALLS")
	if phase == TRAINS - 1:
		_set_guard(1)
	_stun()


func clash_now(player: Player) -> bool:
	return clash_ready(player) and Geo.lateral(Geo.to(lit.from, player.global_position), lit.dir) <= clash_reach - 0.3


func clash_point() -> Vector3:
	return Geo.flat(lit.on[CARS].global_position if lit.on[CARS].visible else lit.from + lit.dir * BEYOND)


func clash_ready(player: Player) -> bool:
	if mode != Mode.FIGHT or state != State.MARK and state != State.LUNGE or lit == null or lit.met:
		return false
	var rel := player.global_position - lit.from - lit.dir * (lit.gone + NOSE)
	rel.y = 0.0
	var gap := rel.dot(lit.dir) - player.hull_length * 0.5
	if gap < 0.0:
		return false
	var speed := lunge_speed[phase]
	var wait := _leaves_in(lit)
	return wait + gap / speed < MIN_BLUE \
		or wait <= 0.0 and gap < player.strength.reach() * (player.dash.speed + speed) / player.dash.speed * 0.92


# --- Derailed ------------------------------------------------------------------------------------------

## The cars tumble over the floor in a zigzag, each one a dash from the last, the engine at the end.
func _on_open(player: Player) -> void:
	var t := prey()
	var ahead := player.dash.direction
	var at := player.global_position + ahead * 2.0
	at.y = 0.0
	var turn := 1.0 if randf() < 0.5 else -1.0
	_scattered = true
	for i in PER_TRAIN:
		if not _has(t, i):
			continue
		var goal := at
		for tries in 8:
			goal = at + ahead.rotated(Vector3.UP, turn * (0.75 + 0.35 * tries)) * 7.2
			if goal.length() < Game.ARENA_RADIUS - 4.0:
				break
			turn = -turn
		t.on[i].visible = true
		ahead = (goal - at).normalized()
		turn = -turn
		t.goals[i] = goal
		t.spins[i] = randf_range(-2.5, 2.5)
		at = goal


func _on_closed(_player: Player) -> void:
	_scattered = false
	_leaving = true
	var t := prey()
	for i in PER_TRAIN:
		var out := t.on[i].global_position
		out.y = 0.0
		t.goals[i] = out + (out.normalized() if out.length() > 1.0 else Vector3.RIGHT) * 60.0


func _on_stage(_player: Player) -> void:
	_scattered = false
	_dodged = 0
	for t in trains:
		_put_away(t)


func _hold(delta: float) -> void:
	if not _scattered and not _leaving:
		return
	var t := prey()
	for i in PER_TRAIN:
		var on := t.on[i]
		if _scattered:
			on.global_position = on.global_position.lerp(t.goals[i], 1.0 - exp(-9.0 * delta))
			on.rotation.y += t.spins[i] * delta * clampf(on.global_position.distance_to(t.goals[i]), 0.0, 3.0)
		else:
			on.global_position = on.global_position.move_toward(t.goals[i], 48.0 * delta)


func _put_away(t: Train) -> void:
	t.runs = false
	t.shown = &""
	if t.lane != null:
		t.lane.visible = false
	for on in t.on:
		on.visible = false
	_leaving = false


# --- What it looks like ----------------------------------------------------------------------------------

func _show_guard() -> void:
	for t in trains:
		for k in t.chevrons.size():
			if is_instance_valid(t.chevrons[k]):
				t.chevrons[k].visible = k < guard


func _show(delta: float) -> void:
	var player := Game.player as Player
	if not is_instance_valid(player):
		return
	var spot := prey() if lit == null else lit
	if spot.on[CARS].visible:
		global_position = Vector3(spot.on[CARS].global_position.x, 0.0, spot.on[CARS].global_position.z)
	elif mode == Mode.FIGHT and state != State.REST:
		global_position = spot.from
	var blue := blue_look()
	if blue == &"":
		blue = &"dashable"
	for rider in outriders:
		rider.tick(delta, guns if mode == Mode.FIGHT else null, player)
	for coil in coils:
		coil.tick(delta, mode == Mode.FIGHT, player)
	for t in trains:
		var look: StringName = &""
		if mode == Mode.FIGHT and t.runs:
			var len := _length_of(t) - t.gone - 6.0
			if len > 0.5 and state != State.REST:
				t.lane.lay(t.from + t.dir * t.gone, t.dir, len, HALF_WIDTH * 2.0 + 1.2,
					_leaves_in(t) < LOCK, maxf(blue_lane(player), WarningLane.MARKED) if t == lit else 0.0)
			else:
				t.lane.visible = false
			look = blue if t == lit else &""
		elif mode != Mode.FIGHT:
			t.lane.visible = false
			look = super.current_look() if t == prey() else &""
		if look != t.shown:
			t.shown = look
			for i in PER_TRAIN:
				if _has(t, i):
					StateLook.apply(t.body[i], look)
		# The lights themselves: blue on the marked one, dark on the others. No rings on a train that
		# lunges.
		for i in PER_TRAIN:
			if mode == Mode.FIGHT:
				parts.list[trains.find(t) * PER_TRAIN + i].ring.visible = false
			var is_lit := t == lit and mode == Mode.FIGHT and state != State.REST
			parts.list[trains.find(t) * PER_TRAIN + i].lit = Color(0.5, 2.2, 3.2) if is_lit else Color(1.5, 0.6, 0.2)


func _on_dying() -> void:
	_scattered = false
	_let_go()
	for t in trains:
		t.lane.visible = false


## Its arrivals have arrows of their own.
func is_marked_offscreen() -> bool:
	return false


## Every train on its way in, from where, and which one takes a dash.
func arrivals() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if mode != Mode.FIGHT or state == State.REST:
		return out
	for t in trains:
		if t.runs and not t.met and t.gone < BEYOND + 4.0:
			out.append({"at": t.from + t.dir * maxf(t.gone, BEYOND - 4.0), "dir": t.dir, "blue": t == lit})
	for rider in outriders:
		if not rider.arrival().is_empty():
			out.append(rider.arrival())
	for coil in coils:
		if not coil.arrival().is_empty():
			out.append(coil.arrival())
	return out
