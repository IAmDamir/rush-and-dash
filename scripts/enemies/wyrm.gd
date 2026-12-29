class_name Wyrm
extends TornBoss
## A pack of three short trains that hunt from beyond the edge of the arena.
##  CLASH  They lunge across in marked lanes. Only one shows the blue light: dash into that one
##         head-on. The jaws of the others bite.
##  RUN    The train it hits derails, and its cars scatter over the floor. Dash from wreck to
##         wreck; with the last car gone the engine lies open.
##  Parts  Three cars (each fires to both sides as the train goes by) and the engine, per train.
## Every stage costs it one train. Three come side by side. Two cross, and the light jumps from
## one to the other. The last comes three times in a row and shows the light only once.
## Whoever only dodges sees the marked train run hot and stall now and then.

const TRAINS := 3
const CARS := 3
const PER_TRAIN := CARS + 1
const CAR_GAP := 4.1             ## meters between two cars
const NOSE := 3.6                ## from the middle of an engine to the tips of its jaws
const BEYOND := 13.0             ## how far outside the arena a lunge starts
const HALF_WIDTH := 1.7

enum State { REST, MARK, LUNGE }

@export var mark_time: Array[float] = [1.7, 1.75, 1.35]     ## warning before a lunge, by stage
@export var lunge_speed: Array[float] = [34.0, 37.0, 41.0]
@export var rest_time: Array[float] = [1.3, 1.0, 1.0]
@export var lane_gap: float = 8.5
@export var bite_damage: float = 14.0
@export var clash_reach: float = 2.7
@export var rally_haste: float = 0.12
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
	var fired: int = 0
	var shown: StringName = &""
	var goals: Array[Vector3] = []
	var spins: Array[float] = []


var state: State = State.REST
var lit: Train = null            ## the one that shows the blue light
var trains: Array[Train] = []

var _state_left: float = 1.5
var _mark_total: float = 1.5
var _dodged: int = 0
var _in_row: int = 0             ## lunges of the last train since it rested
var _blue_in_row: int = 0
var _fire_wait: float = 0.0
var _scattered: bool = false
var _leaving: bool = false


func _init() -> void:
	core_health = 140.0
	run_time = 1.8
	run_gap = 1.25
	stun_time = 2.8
	far_view = 1.45


func _ready() -> void:
	super._ready()
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = true
	collision_layer = 0
	collision_mask = 0
	for t in trains:
		t.lane = WarningLane.put_on(self)
		_put_away(t)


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
			parts.add(on, Vector3.ZERO, 1.6 if i == CARS else 1.35, core_health if i == CARS else part_health, [body], model.core_mat, 1.7)
		for c in TRAINS:
			t.chevrons.append(BossMeshes.guard_chevron(t.body[CARS], -2.75 - 0.75 * c, 0.75))
		trains.append(t)


# --- What the player and HUD ask --------------------------------------------------------------

func stages() -> Array:
	return [[0, 1, 2, 3], [4, 5, 6, 7], [8, 9, 10, 11]]


## The train that is taken apart in this stage.
func prey() -> Train:
	return trains[phase]


## The engine lies open once its cars are gone.
func exposed_points() -> Array[int]:
	var out := super.exposed_points()
	if out.size() > 1:
		out.erase(phase * PER_TRAIN + CARS)
	return out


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
		if mode == Mode.RUN and parts.target >= 0:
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
	return "Only one of them shows blue lights: dash into it head-on"


func fight_text() -> String:
	return ["THREE TRAINS  ·  DASH INTO THE BLUE ONE", "TWO TRAINS  ·  THE BLUE LIGHT JUMPS", "LAST TRAIN  ·  ONE LUNGE IN THREE IS BLUE"][phase]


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
				_mark(player, false)
		State.MARK:
			_aim(player)
			if _state_left <= 0.0:
				_enter(State.LUNGE, 0.0)
				Sound.play(&"thunder", null, -7.0, 0.8)
				Game.shake(0.3)
		State.LUNGE:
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
	_enter(State.REST, rest_time[phase])


## Thrown back: it turns around beyond the edge and comes straight back, alone.
func _again() -> void:
	var player := Game.player as Player
	for t in trains:
		_put_away(t)
	_mark(player, true)


## Chooses the lanes of the next lunge.
func _mark(player: Player, alone: bool) -> void:
	_mark_total = 0.95 if alone else mark_time[phase]
	lit = prey()
	var way := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
	var places: Array[float] = [0.0]
	var turn := 0.0
	var pack: Array[Train] = [prey()]
	if not alone and phase == 0:
		places = [-lane_gap, 0.0, lane_gap]
		places.shuffle()
		pack = trains.duplicate()
	elif not alone and phase == 1:
		places = [0.0, 0.0]
		turn = randf_range(1.2, 1.9) * (1.0 if randf() < 0.5 else -1.0)
		pack = [trains[1], trains[2]]
		if randf() < 0.65:
			lit = trains[2]   # a feint: the light jumps over halfway through the warning
	elif not alone:
		if _in_row == 0:
			_blue_in_row = randi() % 3
		if _in_row != _blue_in_row:
			lit = null
	for k in pack.size():
		var t := pack[k]
		t.runs = true
		t.met = false
		t.gone = 0.0
		t.fired = 0
		t.dir = way.rotated(Vector3.UP, turn * k)
		t.delay = 0.0
		t.goals[0] = Geo.right_of(t.dir) * places[k]   # its offset from the player
	if pack.size() == 2:
		pack[randi() % 2].delay = 0.4   # they cross one after the other
	_aim(player)
	_enter(State.MARK, _mark_total)
	Sound.play(&"warn")


## Lanes follow the player for the first half of the warning, then stay.
func _aim(player: Player) -> void:
	var left := _state_left / _mark_total if state == State.MARK else 1.0
	if left > 0.45:
		for t in trains:
			if not t.runs:
				continue
			var through := player.global_position + t.goals[0]
			through.y = 0.0
			through = through.limit_length(Game.ARENA_RADIUS - 5.0)
			t.from = through - t.dir * (Geo.to_edge(through, -t.dir) + BEYOND)
	elif lit != null and lit != prey():
		lit = prey()
		Sound.play(&"refund", null, -2.0, 0.7)
		Fx.flash(self, player.global_position - lit.dir * 9.0, OPEN, 4.0, 10.0, 0.3)


func _lunge(delta: float, player: Player) -> void:
	var speed := lunge_speed[phase] * (1.0 + rally_haste * rally)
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
		_side_shots(t, player)
		if phase == 2:
			_drop_fire(t, delta)
	if lit != null and lit.runs and not lit.met and _dodged >= dodges_to_stall and lit.gone > _length_of(lit) * 0.62:
		_stall()
		return
	if not busy:
		_after_lunge()


func _after_lunge() -> void:
	if lit != null:
		_dodged += 1
	rally = 0
	if phase == 2 and _in_row < 2:
		_in_row += 1
		_mark(Game.player as Player, false)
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
		t.met = true
		player.take_damage(bite_damage, player.global_position)
		player.apply_push(_aside(player, head, t.dir) * 22.0)


## Every car that still runs fires to both sides as it goes by.
func _side_shots(t: Train, player: Player) -> void:
	if t.fired >= CARS or guns.is_quiet():
		return
	var i := t.fired
	if not _has(t, i):
		t.fired += 1
		return
	var at := t.on[i].global_position
	var side := Geo.right_of(t.dir)
	if (at - player.global_position).dot(t.dir) < -3.0 + 2.0 * i:
		return
	t.fired += 1
	for s: float in [-1.0, 1.0]:
		for k in 1 + mini(phase, 1):
			var from := at + side * s * 2.2
			if from.distance_to(player.global_position) < 5.0:
				continue
			guns.fire(from, side.rotated(Vector3.UP, (float(k) - mini(phase, 1) * 0.5) * 0.3) * s, 8.5, 7.0)
	Sound.play(&"broadside", at, -8.0, 1.3)


## The last train burns: it leaves blasts in its lane.
func _drop_fire(t: Train, delta: float) -> void:
	_fire_wait -= delta
	var at := t.from + t.dir * (t.gone - 2.0)
	if _fire_wait > 0.0 or at.length() > Game.ARENA_RADIUS - 2.0:
		return
	_fire_wait = 0.24
	guns.shell_at(at, 0.85, 2.2, 8.0)


## Dodged often enough, it runs hot and stops in the middle of the arena.
func _stall() -> void:
	_dodged = 0
	for t in trains:
		if t != lit:
			_put_away(t)
	Fx.burst(self, lit.on[CARS].global_position, Color(0.8, 0.8, 0.85), 30, 9.0, 0.3)
	Sound.play(&"power_down", lit.on[CARS].global_position)
	announced.emit("IT STALLS")
	_stun()


func clash_now(player: Player) -> bool:
	if mode != Mode.FIGHT or state == State.REST or lit == null or lit.met:
		return false
	var rel := player.global_position - lit.from - lit.dir * (lit.gone + NOSE)
	rel.y = 0.0
	var gap := rel.dot(lit.dir) - player.hull_length * 0.5
	if gap < 0.0 or (rel - lit.dir * rel.dot(lit.dir)).length() > clash_reach - 0.3:
		return false
	var speed := lunge_speed[phase] * (1.0 + rally_haste * rally)
	var wait := maxf(lit.delay, 0.0) + (_state_left if state == State.MARK else 0.0)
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


func _show(_delta: float) -> void:
	var player := Game.player as Player
	if not is_instance_valid(player):
		return
	var spot := prey() if lit == null else lit
	if spot.on[CARS].visible:
		global_position = Vector3(spot.on[CARS].global_position.x, 0.0, spot.on[CARS].global_position.z)
	elif mode == Mode.FIGHT and state != State.REST:
		global_position = spot.from
	var now := clash_now(player)
	for t in trains:
		var look: StringName = &""
		if mode == Mode.FIGHT and t.runs:
			var len := _length_of(t) - t.gone - 6.0
			if len > 0.5 and state != State.REST:
				t.lane.lay(t.from + t.dir * t.gone, t.dir, len, HALF_WIDTH * 2.0 + 1.2,
					state == State.LUNGE or _state_left < _mark_total * 0.45, (1.0 if now else 0.5) if t == lit else 0.0)
			else:
				t.lane.visible = false
			look = (&"dash_now" if now else &"dashable") if t == lit else &""
		elif mode != Mode.FIGHT:
			t.lane.visible = false
			look = super.current_look() if t == prey() else &""
		if look != t.shown:
			t.shown = look
			for i in PER_TRAIN:
				if _has(t, i):
					StateLook.apply(t.body[i], look)
		# The lights themselves: blue on the marked one, dark on the others.
		for i in PER_TRAIN:
			var blue := t == lit and mode == Mode.FIGHT and state != State.REST
			parts.list[trains.find(t) * PER_TRAIN + i].lit = Color(0.5, 2.2, 3.2) if blue else Color(1.5, 0.6, 0.2)


func _on_dying() -> void:
	_scattered = false
	for t in trains:
		t.lane.visible = false


## The lanes on the ground already show where a train comes from.
func is_marked_offscreen() -> bool:
	return false
