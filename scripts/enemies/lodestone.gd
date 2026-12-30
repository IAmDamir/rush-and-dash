class_name Lodestone
extends TornBoss
## A magnet ship that fights with rocks. Every stage uses the magnet in another way:
##  PUSH   It throws. Red hot rocks come out of it, and the player is pushed away.
##  PULL   The magnet flips. Rocks fall into it from the arena rim, through whoever is in between, and
##         the player is dragged along.
##  BOTH   It switches between the two.
##  CLASH  A rally with one big boulder. It shines blue from just before it flies until it is over.
##         Dash into it, and it flies into the ship and breaks a layer of the guard. Then the next one
##         comes, a little faster, and in the third stage from the other side. From the second stage a
##         red rock comes in between. Miss one, and the rally starts over after its next attacks.
##  RUN    The magnet flips and drags the ship to the player. Go inward: from pylon to pylon,
##         then the coils, then the core.
##  Parts  Four pylons, three coils, the core.
## Its other attacks (ROUNDS): red rocks aimed at the player, thrown (SLAG) or falling in (FALL), and
## its ring of rocks, swinging wide (SPREAD) or closing in from outside (CRUSH). A dash breaks red
## rocks, but sends nothing back.
## At the start of a stage, and after a run, ships come in to shield it (BossEscort): until they are
## down there is no rally.
## A thrown rock that misses breaks on the arena rim, and its shards fly back in: dodging is not free.
## Any other rock knocked into it only stuns it: half open for a moment.

const ROCK_SCENE: PackedScene = preload("res://scenes/hazards/floating_rock.tscn")
const TINT := Color(0.72, 0.45, 1.0)
const OUTER := 6.0            ## distance of the pylons from the core
const INNER := 3.0            ## and of the coils
const RING := 8.6             ## and of the rocks it holds
const WIDE := 19.0
const SPREAD_TIME := 3.0
const SPREAD_ROCKS := 6
const ESCORT_ROCKS := 4         ## fewer while its escort flies: there has to be room to fight
const SHARDS := 5
const LOCK := 0.4             ## seconds the lane of a rock stands still before it flies
const VOLLEY := [12, 16, 20]      ## shots after its last rock, by stage
const CORE := 7
const CORE_RADIUS := 1.9

## The rally:
const BOULDER := 2.3          ## its radius
const ABOVE := 3.2            ## it hangs over the core before it is thrown
const TUCKED := 3.2           ## its ring of rocks waits under the hull meanwhile
const BEHIND := 14.0          ## a falling rock starts this far behind the player
const LIT := 0.25             ## the least time it shines before it flies
const BLUE := TornBoss.MIN_BLUE + 0.1     ## and altogether, before it arrives
const RED_FIRST := 0.55       ## seconds the boulder waits for the red rock before it
const FASTER := 2.5           ## m/s for each time it came back
const PUSH_TO := 20.0         ## how far the magnet pushes the player
const PULL_TO := 10.0         ## and how close it drags them
const FORCE := 32.0
const FORCE_SPEED := 8.0
const CRUSH_TIME := 3.4
const CRUSH_ROCKS := 8

enum State { ORBIT, HURL, SPREAD, CRUSH, RALLY }
enum Attack { SLAG, FALL, SPREAD, CRUSH, RALLY }

const ROUNDS := [
	[Attack.SLAG, Attack.SPREAD, Attack.RALLY],
	[Attack.FALL, Attack.CRUSH, Attack.RALLY],
	[Attack.SLAG, Attack.FALL, Attack.SPREAD, Attack.RALLY],
]
const SHIELDED := [
	[Attack.SLAG, Attack.SPREAD],
	[Attack.FALL, Attack.CRUSH],
	[Attack.SLAG, Attack.FALL],
]

const ESCORTS: Array[Dictionary] = [
	{"drone": 8, "gunboat": 1},
	{"drone": 5, "gunboat": 1, "tether": 1},
	{"drone": 6, "gunboat": 1, "cruiser": 1},
]
const ESCORT_BREATH := 3.0       ## seconds between its attacks while they fly

@export var drift_speed: float = 3.4
@export var touch_damage: float = 9.0
@export var stun_wait: float = 9.0            ## seconds before a stray rock can stun it again
@export var rallies_to_tire: int = 2           ## lost ones, before its magnet fails
## By stage:
@export var hurl_speed: Array[float] = [30.0, 34.0, 38.0]
@export var aim_time: Array[float] = [0.9, 0.8, 0.7]
@export var step_time: Array[float] = [0.7, 0.56, 0.46]       ## between two rocks
@export var orbit_time: Array[float] = [1.5, 1.2, 0.9]
@export var boulder_speed: Array[float] = [21.0, 23.0, 24.0]
@export var boulder_aim: Array[float] = [1.1, 1.05, 0.95]

var state: State = State.ORBIT

var _held: Array[Dictionary] = []             ## {rock, a, r}: angle and distance on the ring
var _aimed: Array[Dictionary] = []            ## {rock, left, dir, lane}: about to be thrown
var _spare_lanes: Array[WarningLane] = []
var _state_left: float = 1.8
var _turn: float = 0.0
var _spin: float = 0.5
var _to_throw: int = 0
var _falls: bool = false                       ## this volley comes from the rim
var _boulder: FloatingRock = null
var _boulder_left: float = 0.0                 ## until it flies
var _boulder_dir: Vector3 = Vector3.FORWARD
var _boulder_falls: bool = false
var _boulder_lane: WarningLane
var _throws: int = 0                           ## boulders of this rally
var _force_wait: float = 0.0
var _lean: Vector3 = Vector3.ZERO              ## of the camera, away from the ship
var _throw_wait: float = 0.0
var _step: int = 0                             ## in the round of its stage
var _lost: int = 0                             ## rallies in a row
var _raise_wait: float = 0.0
var _stun_ready: float = 0.0
var _touch_wait: float = 0.0
var _drag_to: Vector3 = Vector3.ZERO
var _frame: Node3D
var _poles: Node3D
var _hoops: Array[MeshInstance3D] = []
var _hoop_mat: StandardMaterial3D


func _init() -> void:
	color = TINT
	far_clash = true
	rallies = false
	guard_layers = [2, 2, 3]
	run_time = 2.0
	run_gap = 1.25
	far_view = 1.4


func _ready() -> void:
	super._ready()
	escort.waves = ESCORTS
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	freeze = true
	collision_layer = 0
	collision_mask = 0
	_boulder_lane = WarningLane.put_on(self)


func _build_visual() -> void:
	var model := BossMeshes.build_lodestone(visual, CORE_RADIUS)
	look.hull_material = model.hull_mat
	_poles = model.poles
	_frame = Node3D.new()
	visual.add_child(_frame)
	for part in BossMeshes.build_lodestone_parts(_frame, OUTER, INNER, TINT):
		parts.add(_frame, part.pos, 1.35 if parts.list.size() < 4 else 1.25, part_health, part.nodes, part.glow, 1.7)
	parts.add_core(visual, Vector3.ZERO, 1.6, core_health, model.core_mat, 1.9, 1.3)
	_hoop_mat = MeshKit.glow(TINT, 1.6)
	for k in 3:
		_hoops.append(BossMeshes.guard_hoop(visual, 2.3 + 0.4 * k, 1.0 - 0.25 * k, _hoop_mat))


# --- What the player and HUD ask ----------------------------------------------------------------

func stages() -> Array:
	return [[0, 1, 2, 3], [4, 5, 6], [CORE, CORE + 1, CORE + 2]]


func hit_radius() -> float:
	return [OUTER, INNER + 0.6, CORE_RADIUS][phase]


func body_point() -> Vector3:
	var a := randf() * TAU
	return global_position + Vector3(cos(a), 0.0, sin(a)) * randf_range(0.4, hit_radius())


func hint() -> String:
	return "Destroy its escort to break its shield"


func clash_hint() -> String:
	return "Dash into the big boulder while it shines blue"


func fight_text() -> String:
	return ["THE LODESTONE PUSHES  ·  DASH THE BOULDER BACK", "THE LODESTONE PULLS  ·  BOULDER FROM BEHIND",
		"THE LODESTONE PUSHES AND PULLS"][phase]


## Between two attacks.
func is_resting() -> bool:
	return state == State.ORBIT


func current_look() -> StringName:
	if mode == Mode.FIGHT and state != State.ORBIT and not is_shielded():
		return &"magnetized"
	return super.current_look()


## A boulder from behind is in the picture too.
func frame_point() -> Vector3:
	return global_position + _lean


## The boulder shows the light, not the ship: a dash into the ship breaks nothing.
func clash_ready(player: Player) -> bool:
	return mode == Mode.FIGHT and is_instance_valid(_boulder) and _boulder.dash_ready(player)


func clash_point() -> Vector3:
	return _boulder.global_position if is_instance_valid(_boulder) else global_position


## Layers of guard: every rally starts from the full number.
func guard_again() -> int:
	return guard_layers[phase]


## True while a dash would meet the boulder.
func clash_now(player: Player) -> bool:
	return clash_ready(player) and _boulder.dash_meets(player)


## Its own boulder comes back: that is the clash. Any other rock only rattles it.
func on_rock(rock: FloatingRock, dir: Vector3) -> bool:
	var player := Game.player as Player
	if not is_instance_valid(player) or mode == Mode.BREAKING or mode == Mode.DYING:
		return true
	var at := rock.global_position
	player.count("rock_hits")
	Fx.burst(self, at, Color(0.9, 0.85, 0.8), 30, 16.0, 0.3)
	Fx.warp(at, 9.0, 1.6, 0.4)
	Game.shake(0.5)
	if mode != Mode.FIGHT:
		return true
	if rock.returned:
		_get_back(player, rock, at, dir)
	elif is_shielded():
		escort.ring_out(at)
	elif _stun_ready <= 0.0 and state != State.RALLY:
		_stun_ready = stun_wait
		_drop_aim()
		_stun()
	return true


# --- The fight ----------------------------------------------------------------------------------------

func _rocks_wanted() -> int:
	return [maxi(parts_left([0, 1, 2, 3]), 3), 4, 4][phase]


func _fight(delta: float, player: Player) -> void:
	_state_left -= delta
	_stun_ready -= delta
	var to := Geo.to(global_position, player.global_position)
	_take_back()
	match state:
		State.ORBIT:
			var want := 17.0
			var way := to.normalized() * clampf((to.length() - want) * 0.4, -1.0, 1.0)
			global_position = (global_position + way * drift_speed * (3.0 if to.length() < 13.0 else 1.0) * delta).limit_length(Game.ARENA_RADIUS - 9.0)
			_raise(delta)
			if _state_left <= 0.0 and escort.is_wanted():
				escort.call_in()
				_step = 0
				_enter(State.ORBIT, ESCORT_BREATH)
			elif _state_left <= 0.0 and _held.size() >= 1:
				_attack()
		State.HURL:
			_hurl(delta, player)
		State.RALLY:
			_rally(delta, player)
		State.SPREAD, State.CRUSH:
			if state == State.CRUSH:
				_force(false, player, delta)
			if _state_left <= 0.0:
				for h in _held:
					if not is_instance_valid(h.rock):
						continue
					(h.rock as FloatingRock).hot = false
					(h.rock as FloatingRock).slag = false
				_enter(State.ORBIT, _breath())


## Seconds until its next attack.
func _breath() -> float:
	return ESCORT_BREATH if is_shielded() else orbit_time[phase]


func _enter(next: State, duration: float) -> void:
	state = next
	_state_left = duration
	status_changed.emit()


func _resume() -> void:
	_step = 0
	_enter(State.ORBIT, orbit_time[phase])


func _attack() -> void:
	var round_now: Array = SHIELDED[phase] if is_shielded() else ROUNDS[phase]
	var next: Attack = round_now[_step % round_now.size()]
	_step = (_step + 1) % round_now.size()
	match next:
		Attack.SLAG, Attack.FALL:
			_falls = next == Attack.FALL
			_to_throw = mini(_held.size(), 2 + phase) if not _falls else (2 if is_shielded() else 3) + phase
			_throw_wait = 0.0
			_enter(State.HURL, 0.0)
		Attack.SPREAD, Attack.CRUSH:
			_call_back()
			var crush := next == Attack.CRUSH
			while _held.size() < (ESCORT_ROCKS if is_shielded() else (CRUSH_ROCKS if crush else SPREAD_ROCKS)):
				_lift_rock()
			_enter(State.CRUSH if crush else State.SPREAD, CRUSH_TIME if crush else SPREAD_TIME)
			Sound.play(&"warn", global_position)
			for h in _held:
				(h.rock as FloatingRock).hot = true
				(h.rock as FloatingRock).slag = true
		Attack.RALLY:
			_throws = 0
			_set_guard(guard_layers[phase])
			_enter(State.RALLY, 0.0)
			_next_boulder(null)


# --- The rally ------------------------------------------------------------------------------------

## The next boulder: the one it caught, or a new one. It falls in from behind the player in the second
## stage, and every other time in the third.
func _next_boulder(caught: FloatingRock) -> void:
	_boulder_falls = phase == 1 or phase == 2 and _throws % 2 == 1
	if caught == null:
		caught = ROCK_SCENE.instantiate()
		caught.radius = BOULDER
		caught.is_boulder = true
		caught.position = Geo.flat(global_position)
		get_tree().current_scene.add_child(caught)
	_boulder = caught
	_boulder.hold()
	_boulder.hot = true
	_boulder.throw_speed = boulder_speed[phase] + FASTER * _throws
	_boulder.falls_in = _boulder_falls
	if _boulder_falls:
		_boulder.carry_to(_behind(Game.player as Player, 0.0))
		_boulder.reset_physics_interpolation()
	_boulder_left = boulder_aim[phase] - 0.08 * _throws
	if phase > 0 and _throws > 0:
		# Something to dodge first, from the side the boulder does not come from.
		_boulder_left += RED_FIRST
		_falls = phase == 1 or not _boulder_falls
		_take_aim(Game.player as Player, 1.0, 0.7)
	_throws += 1
	Sound.play(&"warn", _boulder.global_position, 0.0, 0.7)


## Where a rock that falls in starts: behind the player, seen from the ship.
func _behind(player: Player, turn: float) -> Vector3:
	var out := Geo.to(global_position, player.global_position)
	out = out.normalized() if out.length() > 0.5 else Vector3.BACK
	var far := minf(BEHIND, Geo.to_edge(player.global_position, out) - 1.5)
	var reach := Geo.to(global_position, player.global_position).length() + maxf(far, 2.0)
	return global_position + out.rotated(Vector3.UP, turn) * reach


func _rally(delta: float, player: Player) -> void:
	_aim_rocks(delta, player)
	_force(not _boulder_falls, player, delta)
	if not is_instance_valid(_boulder) or _boulder._gone:
		_lose_rally()
		return
	if not _boulder.held:
		if _boulder.returned:
			_boulder_lane.visible = false
		elif _boulder.hostile:
			_lay_boulder_lane(player)
		return
	_boulder_left -= delta
	var gap := Geo.to(_boulder.global_position, player.global_position).length() - BOULDER - player.hull_length * 0.5
	var early := clampf(BLUE - gap / _boulder.throw_speed, LIT, BLUE)
	if _boulder_left > early:
		# It follows the player until the light comes on. From then on it stands still.
		if _boulder_falls:
			_boulder.carry_to(_boulder.global_position.lerp(_behind(player, 0.0), 1.0 - exp(-9.0 * delta)))
			_boulder_dir = Geo.to(_boulder.global_position, global_position).normalized()
		else:
			_boulder.carry_to(_boulder.global_position.lerp(global_position, 1.0 - exp(-10.0 * delta)))
			var lead := player.global_position + player.velocity.limit_length(12.0) * 0.2
			_boulder_dir = Geo.to(_boulder.global_position, lead).normalized()
	else:
		_boulder.is_lit = true
	_boulder.thrown_in = maxf(_boulder_left, 0.0)
	_lift_boulder(delta)
	_lay_boulder_lane(player)
	if _boulder_left <= 0.0:
		_boulder.throw_at_player(_boulder_dir, _boulder.throw_speed)
		Sound.play(&"kick", _boulder.global_position, 0.0, 0.55)
		Fx.ring(self, _boulder.global_position, TINT, 6.0, 0.3)
		Fx.warp(_boulder.global_position, 9.0, -1.6 if _boulder_falls else 1.6, 0.4)
		Game.shake(0.25)


## Before a throw it hangs over the ship, and comes down as it flies.
func _lift_boulder(delta: float) -> void:
	var high := ABOVE if not _boulder_falls and _boulder_left > 0.12 else 0.0
	var shown := _boulder.visual()
	shown.position.y = move_toward(shown.position.y, high, delta * 26.0)


func _lay_boulder_lane(player: Player) -> void:
	_boulder.visual().position.y = move_toward(_boulder.visual().position.y, 0.0, 0.4) if _boulder.hostile else _boulder.visual().position.y
	var length := Geo.to(_boulder.global_position, global_position).length() if _boulder_falls else Geo.to_edge(_boulder.global_position, _boulder_dir)
	_boulder_lane.lay(_boulder.global_position, _boulder_dir, length, BOULDER * 2.0 + 0.4, _boulder.is_lit,
		WarningLane.NOW if _boulder.dash_meets(player) else (WarningLane.READY if _boulder.is_lit else WarningLane.MARKED))


## The boulder hit the ship.
func _get_back(player: Player, rock: FloatingRock, at: Vector3, dir: Vector3) -> void:
	_lost = 0
	rock.is_lit = false
	_boulder_lane.visible = false
	player.count("returns")
	if guard <= 1:
		_drop_aim()
		_land_clash(player, at, -dir)
		return
	guard -= 1
	_show_guard()
	player.energy.refund(DashEnergy.DASH)
	Sound.play(&"clash", null, -2.0, 1.0 + 0.12 * _throws)
	Fx.ring(self, at, Color.WHITE, 7.0, 0.3)
	Fx.flash(self, at, color, 4.0, 14.0, 0.3)
	Game.hitstop(0.08)
	Game.shake(0.6)
	guns.clear_shots(6.0)
	# It catches the boulder to throw it again. One that is to fall in from outside is a new one.
	var falls_next := phase == 1 or phase == 2 and _throws % 2 == 1
	if falls_next:
		rock.break_up.call_deferred()
		_next_boulder(null)
	else:
		_next_boulder(rock)


## It hit the player, or nobody.
func _lose_rally() -> void:
	_boulder_lane.visible = false
	_boulder = null
	_drop_aim()
	_set_guard(guard_layers[phase])
	_lost += 1
	if _lost >= rallies_to_tire:
		_lost = 0
		announced.emit("ITS MAGNET FAILS")
		Sound.play(&"power_down", global_position)
		_stun()
	else:
		_enter(State.ORBIT, _breath())


## The magnet pushes the player away or drags them in, up to a point.
func _force(pushes: bool, player: Player, delta: float) -> void:
	var to := Geo.to(global_position, player.global_position)
	var out := to.normalized()
	var way := out if pushes else -out
	var in_range := to.length() < PUSH_TO if pushes else to.length() > PULL_TO
	if in_range and not player.is_dashing and player.velocity.dot(way) < FORCE_SPEED and Geo.to_edge(player.global_position, way) > 3.0:
		player.velocity += way * FORCE * delta
	_force_wait -= delta
	if _force_wait <= 0.0:
		_force_wait = 0.3
		Fx.warp(global_position, 14.0, 1.1 if pushes else -1.3, 0.35)


## Lifts new rocks onto the ring, one after the other.
func _raise(delta: float) -> void:
	_raise_wait -= delta
	if _held.size() >= _rocks_wanted() or _raise_wait > 0.0:
		return
	_raise_wait = 0.35 if phase == 0 else 0.2
	_lift_rock()


func _lift_rock() -> void:
	var rock: FloatingRock = ROCK_SCENE.instantiate()
	rock.radius = randf_range(1.3, 1.6)
	get_tree().current_scene.add_child(rock)
	rock.hold()
	_held.append({"rock": rock, "a": _free_angle(), "r": 5.0})
	rock.carry_to(_ring_point(_held[-1]))
	rock.reset_physics_interpolation()


## The middle of the widest gap between the rocks it holds.
func _free_angle() -> float:
	var angles: Array[float] = []
	for h in _held:
		angles.append(wrapf(h.a, 0.0, TAU))
	if angles.is_empty():
		return randf() * TAU
	angles.sort()
	var best := 0.0
	var widest := -1.0
	for i in angles.size():
		var next := angles[(i + 1) % angles.size()] + (TAU if i == angles.size() - 1 else 0.0)
		if next - angles[i] > widest:
			widest = next - angles[i]
			best = angles[i] + widest * 0.5
	return best


func _ring_point(h: Dictionary) -> Vector3:
	return global_position + Vector3(cos(h.a), 0.0, sin(h.a)) * float(h.r)


## Loose rocks in the arena slide back to the ring, through whoever is in the way.
func _call_back() -> void:
	for n in get_tree().get_nodes_in_group("rocks"):
		var rock := n as FloatingRock
		if rock.held or rock.is_thrown() or _held.size() >= 6:
			continue
		var off := rock.global_position - global_position
		rock.hold()
		_held.append({"rock": rock, "a": atan2(off.z, off.x), "r": maxf(off.length(), RING)})


## Red rocks, one after the other or in pairs: a lane shows where each one goes, then it flies.
func _hurl(delta: float, player: Player) -> void:
	_throw_wait -= delta
	if _falls:
		_force(false, player, delta)
	elif _held.is_empty():
		_to_throw = 0   # the player knocked the rest away
	if _to_throw > 0 and _throw_wait <= 0.0:
		_to_throw -= 1
		_throw_wait = step_time[phase]
		var side := 1.0 if _to_throw % 2 == 0 else -1.0
		_take_aim(player, side, aim_time[phase])
		if phase > 0 and _to_throw > 0 and (_falls or not _held.is_empty()):
			_to_throw -= 1
			_take_aim(player, -side, aim_time[phase])
		Sound.play(&"warn", global_position)
	_aim_rocks(delta, player)
	if _to_throw <= 0 and _aimed.is_empty() and _throw_wait <= -0.5:
		if not _falls:
			guns.ring_volley(8 if is_shielded() else VOLLEY[phase], global_position)
		_enter(State.ORBIT, _breath())


func _aim_rocks(delta: float, player: Player) -> void:
	for a in _aimed.duplicate():
		if not is_instance_valid(a.rock) or not (a.rock as FloatingRock).held:
			_forget(a)   # it broke, or the player knocked it away
			continue
		var rock := a.rock as FloatingRock
		a.left -= delta
		if a.left > LOCK:
			if rock.falls_in:
				rock.carry_to(rock.global_position.lerp(_behind(player, float(a.side) * 0.13), 1.0 - exp(-9.0 * delta)))
				a.dir = Geo.to(rock.global_position, global_position).normalized()
			else:
				_swing_round(a, rock, player, delta)
		var length := Geo.to(rock.global_position, global_position).length() if rock.falls_in else Geo.to_edge(rock.global_position, a.dir)
		a.lane.lay(rock.global_position, a.dir, length, rock.radius * 2.0 + 0.6, a.left < LOCK)
		rock.thrown_in = maxf(a.left, 0.0)
		rock.throw_speed = hurl_speed[phase]
		if a.left <= 0.0:
			rock.throw_at_player(a.dir, hurl_speed[phase])
			Sound.play(&"kick", rock.global_position, 0.0, 0.7)
			Fx.flash(self, rock.global_position, TINT, 4.0, 9.0, 0.3)
			_forget(a)


## It swings the rock round to the player's side, so the throw never crosses its own hull.
func _swing_round(a: Dictionary, rock: FloatingRock, player: Player, delta: float) -> void:
	var side := player.global_position - global_position
	var goal := atan2(side.z, side.x) + float(a.side) * 0.45
	var off := rock.global_position - global_position
	var now := lerp_angle(atan2(off.z, off.x), goal, 1.0 - exp(-7.0 * delta))
	rock.carry_to(global_position + Vector3(cos(now), 0.0, sin(now)) * lerpf(off.length(), RING, 1.0 - exp(-7.0 * delta)))
	var aim := player.global_position + player.velocity.limit_length(12.0) * 0.25 - rock.global_position
	aim.y = 0.0
	a.dir = aim.normalized()


## Aims one red rock: the nearest one of its ring, or a new one at the rim.
func _take_aim(player: Player, side: float, time: float) -> void:
	if not _falls and _held.is_empty():
		_lift_rock()
	if _falls:
		_lift_rock()
		var new := _held[-1].rock as FloatingRock
		new.carry_to(_behind(player, side * 0.13))
		new.reset_physics_interpolation()
	var pick := _held.size() - 1
	if not _falls:
		for i in _held.size():
			if (_held[i].rock as Node3D).global_position.distance_to(player.global_position) < (_held[pick].rock as Node3D).global_position.distance_to(player.global_position):
				pick = i
	var lane: WarningLane = _spare_lanes.pop_back() if not _spare_lanes.is_empty() else WarningLane.put_on(self)
	var rock := _held.pop_at(pick).rock as FloatingRock
	rock.falls_in = _falls
	rock.parked = false
	rock.visual().position.y = 0.0
	rock.slag = true
	rock.hot = true
	_aimed.append({"rock": rock, "left": time, "dir": Vector3.FORWARD, "lane": lane, "side": side})


## Rocks that fell all the way in are its own again. A boulder that got there ends the rally.
func _take_back() -> void:
	for n in get_tree().get_nodes_in_group("rocks"):
		var rock := n as FloatingRock
		if not rock.hostile or not rock.falls_in:
			continue
		var off := Geo.to(global_position, rock.global_position)
		if off.length() > RING and rock.linear_velocity.dot(-off) > 0.0:
			continue
		rock.falls_in = false
		if rock.is_boulder or _held.size() >= _rocks_wanted():
			rock.break_up()
			continue
		rock.hold()
		rock.slag = false
		_held.append({"rock": rock, "a": atan2(off.z, off.x), "r": off.length()})


## A rock it threw got to the rim without hitting anyone.
func rock_missed(at: Vector3) -> void:
	var player := Game.player as Player
	if mode != Mode.FIGHT or not is_instance_valid(player):
		return
	var back := Geo.to(at, player.global_position).normalized()
	for k in SHARDS:
		guns.fire(at + back * 2.0, back.rotated(Vector3.UP, deg_to_rad(15.0 * (k - (SHARDS - 1) * 0.5))), 11.0, 8.0)


func _forget(a: Dictionary) -> void:
	(a.lane as Node3D).visible = false
	_spare_lanes.append(a.lane)
	_aimed.erase(a)


## Rocks it was about to throw go back to the ring.
func _drop_aim() -> void:
	_to_throw = 0
	for a in _aimed.duplicate():
		if is_instance_valid(a.rock) and (a.rock as FloatingRock).held:
			var rock := a.rock as FloatingRock
			rock.hot = false
			rock.slag = false
			rock.thrown_in = INF
			var off := rock.global_position - global_position
			_held.append({"rock": rock, "a": atan2(off.z, off.x), "r": off.length()})
		_forget(a)


# --- Open --------------------------------------------------------------------------------------------------

## The magnet flips: it lets go of its rocks and is dragged to the player, one part ahead.
func _on_open(player: Player) -> void:
	_let_rocks_go()
	var off := Geo.to(player.global_position, global_position)
	var way := off.normalized() if off.length() > 0.5 else Vector3.FORWARD
	var reach: float = [OUTER, INNER, 0.0][phase]
	_drag_to = player.global_position + way * (reach + 6.8)
	_drag_to.y = 0.0
	# The nearest part that still stands faces the player.
	for i in exposed_points():
		if i >= CORE:
			break
		var at: Vector3 = parts.list[i].pos
		_turn = atan2(-way.z, -way.x) - atan2(at.z, at.x)
		break


func _let_rocks_go() -> void:
	_drop_aim()
	_boulder = null
	_boulder_lane.visible = false
	for h in _held:
		if is_instance_valid(h.rock):
			(h.rock as FloatingRock).remove()
	_held.clear()
	for n in get_tree().get_nodes_in_group("rocks"):
		(n as FloatingRock).remove()   # nothing blocks the way in


func _on_stage(_player: Player) -> void:
	_lost = 0
	_let_rocks_go()


func _hold(delta: float) -> void:
	if lies_low():
		global_position = global_position.lerp(_drag_to, 1.0 - exp(-8.0 * delta))


# --- What it looks like ----------------------------------------------------------------------------------------

func _show_guard() -> void:
	for k in _hoops.size():
		_hoops[k].visible = k < guard


func _show(delta: float) -> void:
	_touch_wait -= delta
	if escort.tick(delta, [Geo.flat(global_position)], hit_radius()):
		_step = ROUNDS[phase].size() - 1   # straight to the clash
	global_rotation = Vector3.ZERO
	var speed := _spin * (0.35 if lies_low() else (1.0 if mode == Mode.FIGHT else 0.1))
	_turn = wrapf(_turn + speed * delta, -PI, PI)
	_frame.rotation.y = -_turn
	_poles.rotation.y += delta * 1.5 * power.level
	visual.position.y = move_toward(visual.position.y, -1.5 if lies_low() else 0.0, delta * (14.0 if lies_low() else 4.0))
	_hoop_mat.albedo_color = TINT * 1.6 * maxf(power.level, 0.14)
	var from_behind := mode == Mode.FIGHT and state == State.RALLY and _boulder_falls and is_instance_valid(_boulder) and not _boulder.returned
	var lean := Geo.to(global_position, _boulder.global_position) * 0.6 if from_behind else Vector3.ZERO
	_lean = _lean.lerp(lean, 1.0 - exp(-5.0 * delta))
	for h in _held.duplicate():
		if not is_instance_valid(h.rock) or not (h.rock as FloatingRock).held:
			_held.erase(h)
			continue
		var rock := h.rock as FloatingRock
		var tucked := mode == Mode.FIGHT and state == State.RALLY
		rock.parked = tucked
		rock.visual().position.y = move_toward(rock.visual().position.y, -1.6 if tucked else 0.0, 6.0 * delta)
		var wide := TUCKED if tucked else RING
		if mode == Mode.FIGHT and state == State.SPREAD:
			wide = lerpf(RING, WIDE, sin(PI * clampf(1.0 - _state_left / SPREAD_TIME, 0.0, 1.0)))
		elif mode == Mode.FIGHT and state == State.CRUSH:
			var gone := 1.0 - _state_left / CRUSH_TIME
			wide = WIDE + 3.0 if gone < 0.3 else lerpf(WIDE + 3.0, RING, (gone - 0.3) / 0.7)
			(h.rock as FloatingRock).hot = gone > 0.26   # on the way out it does no harm
		h.r = move_toward(h.r, wide, (24.0 if state == State.CRUSH else 13.0) * delta)
		h.a += delta * _spin * (1.7 if state == State.SPREAD or state == State.CRUSH else 1.0) * power.level
		rock.carry_to(_ring_point(h))
	var player := Game.player as Player
	if is_instance_valid(player) and (mode == Mode.FIGHT or mode == Mode.REEL):
		_touch(player)


## The hull is solid. A dash that ends inside only gets pushed out.
func _touch(player: Player) -> void:
	if player.is_dashing:
		_touch_wait = 0.55
		return
	var to := Geo.to(global_position, player.global_position)
	if to.length() > hit_radius() + 1.6:
		return
	var out := to.normalized() if to.length() > 0.2 else Vector3.BACK
	player.velocity += out * 1.8
	if _touch_wait <= 0.0 and not player.is_invulnerable():
		_touch_wait = 0.9
		player.take_damage(touch_damage, player.global_position)
		player.apply_push(out * 15.0)


func _on_dying() -> void:
	_let_rocks_go()
