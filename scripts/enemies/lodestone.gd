class_name Lodestone
extends TornBoss
## A magnet ship that fights with rocks.
##  CLASH  It throws rocks at the player. Most are red hot, one is not: dash into it when it turns
##         blue and it flies straight back, and takes a layer of its guard. A dash breaks the red
##         ones, but sends nothing back.
##  RUN    The magnet flips and drags the ship to the player. Go inward: from pylon to pylon,
##         then the coils, then the core.
##  Parts  Four pylons (each holds one rock to throw), three coils (spread the ring of rocks and
##         call loose ones back), the core.
## Before every clash it goes through its other attacks (ROUNDS): a volley of nothing but red ones,
## and its ring of slag swinging wide.
## From the second stage it throws them in pairs, from both sides: in the last volley one of them
## is not red.
## A rock that misses breaks on the arena rim, and its shards fly back in: dodging is not free.
## Any other rock knocked into it only stuns it: half open for a moment.

const ROCK_SCENE: PackedScene = preload("res://scenes/hazards/floating_rock.tscn")
const TINT := Color(0.72, 0.45, 1.0)
const OUTER := 6.0            ## distance of the pylons from the core
const INNER := 3.0            ## and of the coils
const RING := 8.6             ## and of the rocks it holds
const WIDE := 19.0
const SPREAD_TIME := 3.0
const SPREAD_ROCKS := 6
const SHARDS := 5
const LOCK := 0.4             ## seconds the lane of a rock stands still before it flies
const VOLLEY := [12, 16, 20]      ## shots after its last rock, by stage
const CORE := 7
const CORE_RADIUS := 1.9

enum State { ORBIT, HURL, SPREAD }
enum Attack { SLAG, SPREAD, CLASH }

const ROUNDS := [
	[Attack.SLAG, Attack.CLASH],
	[Attack.SPREAD, Attack.SLAG, Attack.CLASH],
	[Attack.SLAG, Attack.SPREAD, Attack.CLASH],
]

@export var drift_speed: float = 3.4
@export var touch_damage: float = 9.0
@export var stun_wait: float = 9.0            ## seconds before a stray rock can stun it again
@export var volleys_to_tire: int = 2           ## that held a rock to send back
## By stage:
@export var hurl_speed: Array[float] = [30.0, 34.0, 38.0]
@export var aim_time: Array[float] = [0.9, 0.8, 0.7]
@export var step_time: Array[float] = [0.7, 0.56, 0.46]       ## between two rocks
@export var orbit_time: Array[float] = [1.5, 1.2, 0.9]

var state: State = State.ORBIT

var _held: Array[Dictionary] = []             ## {rock, a, r}: angle and distance on the ring
var _aimed: Array[Dictionary] = []            ## {rock, left, dir, lane}: about to be thrown
var _spare_lanes: Array[WarningLane] = []
var _state_left: float = 1.8
var _turn: float = 0.0
var _spin: float = 0.5
var _to_throw: int = 0
var _good_one: int = 0                         ## which of the rocks left to throw can be sent back
var _all_red: bool = false
var _throw_wait: float = 0.0
var _step: int = 0                             ## in the round of its stage
var _volleys: int = 0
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
	guard_layers = [1, 1, 2]
	run_time = 2.0
	run_gap = 1.25
	far_view = 1.4


func _ready() -> void:
	super._ready()
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	freeze = true
	collision_layer = 0
	collision_mask = 0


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
	return "Dash back the rock that is not red hot when it turns blue"


func fight_text() -> String:
	return ["THE LODESTONE", "COILS OPEN", "CORE OPEN"][phase] + "  ·  DASH THE BLUE ROCK BACK"


func current_look() -> StringName:
	if mode == Mode.FIGHT and state != State.ORBIT:
		return &"magnetized"
	return super.current_look()


## The rock that can be sent back shows the light, not the ship: a dash into the ship breaks nothing.
func clash_ready(player: Player) -> bool:
	return _blue_rock(player) != null


func clash_point() -> Vector3:
	var rock := _blue_rock(Game.player as Player)
	return rock.global_position if rock != null else global_position


func _blue_rock(player: Player) -> FloatingRock:
	if mode != Mode.FIGHT and mode != Mode.STAGGER:
		return null
	for n in get_tree().get_nodes_in_group("rocks"):
		var rock := n as FloatingRock
		if rock.dash_ready(player):
			return rock
	return null


## True while a rock it threw is in reach of a dash.
func clash_now(player: Player) -> bool:
	if mode != Mode.FIGHT and mode != Mode.STAGGER:
		return false
	for n in get_tree().get_nodes_in_group("rocks"):
		var rock := n as FloatingRock
		if (rock.hostile or rock.hot) and rock.dash_meets(player):
			return true
	return false


## Its own rock comes back: a clash. Any other rock only rattles it.
func on_rock(rock: FloatingRock, dir: Vector3) -> bool:
	var player := Game.player as Player
	if not is_instance_valid(player) or mode == Mode.BREAKING or mode == Mode.DYING:
		return true
	var at := rock.global_position
	player.count("rock_hits")
	Fx.burst(self, at, Color(0.9, 0.85, 0.8), 30, 16.0, 0.3)
	Fx.warp(at, 9.0, 1.6, 0.4)
	Game.shake(0.5)
	if mode != Mode.FIGHT and mode != Mode.STAGGER:
		return true
	if rock.returned:
		_volleys = 0
		_drop_aim()
		_land_clash(player, at, -dir)
	elif mode == Mode.FIGHT and _stun_ready <= 0.0:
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
	match state:
		State.ORBIT:
			var want := 17.0
			var way := to.normalized() * clampf((to.length() - want) * 0.4, -1.0, 1.0)
			global_position = (global_position + way * drift_speed * (3.0 if to.length() < 13.0 else 1.0) * delta).limit_length(Game.ARENA_RADIUS - 9.0)
			_raise(delta)
			if _state_left <= 0.0 and _held.size() >= 1:
				_attack()
		State.HURL:
			_hurl(delta, player)
		State.SPREAD:
			if _state_left <= 0.0:
				for h in _held:
					(h.rock as FloatingRock).hot = false
					(h.rock as FloatingRock).slag = false
				_enter(State.ORBIT, orbit_time[phase])


func _enter(next: State, duration: float) -> void:
	state = next
	_state_left = duration
	status_changed.emit()


func _resume() -> void:
	_step = 0
	_enter(State.ORBIT, orbit_time[phase])


func _attack() -> void:
	var next: Attack = ROUNDS[phase][_step]
	_step = (_step + 1) % ROUNDS[phase].size()
	if next == Attack.SPREAD:
		_call_back()
		while _held.size() < SPREAD_ROCKS:
			_lift_rock()
		_enter(State.SPREAD, SPREAD_TIME)
		Sound.play(&"warn", global_position)
		for h in _held:
			(h.rock as FloatingRock).hot = true
			(h.rock as FloatingRock).slag = true
		return
	_all_red = next == Attack.SLAG
	_to_throw = mini(_held.size(), 2 + phase) if _all_red else _held.size()
	_good_one = -1 if _all_red else randi() % _to_throw
	_throw_wait = 0.0
	_enter(State.HURL, 0.0)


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


## Aims one rock after the other: a lane shows where it goes, then it flies.
func _hurl(delta: float, player: Player) -> void:
	_throw_wait -= delta
	if _held.is_empty():
		_to_throw = 0   # the player knocked the rest away
	if _to_throw > 0 and _throw_wait <= 0.0 and not _held.is_empty():
		_to_throw -= 1
		_throw_wait = step_time[phase]
		var side := 1.0 if _to_throw % 2 == 0 else -1.0
		if phase > 0 and _to_throw > 0 and not _all_red:
			_good_one = _to_throw - randi() % 2
		_take_aim(player, side)
		if phase > 0 and _to_throw > 0 and not _held.is_empty():
			_to_throw -= 1
			_take_aim(player, -side)
		Sound.play(&"warn", global_position)
	for a in _aimed.duplicate():
		if not is_instance_valid(a.rock) or not (a.rock as FloatingRock).held:
			_forget(a)   # it broke, or the player knocked it away
			continue
		var rock := a.rock as FloatingRock
		a.left -= delta
		if a.left > LOCK:
			# It swings the rock round to the player's side, so the throw never crosses its own hull.
			var side := player.global_position - global_position
			var goal := atan2(side.z, side.x) + float(a.side) * 0.45
			var off := rock.global_position - global_position
			var now := lerp_angle(atan2(off.z, off.x), goal, 1.0 - exp(-7.0 * delta))
			rock.carry_to(global_position + Vector3(cos(now), 0.0, sin(now)) * lerpf(off.length(), RING, 1.0 - exp(-7.0 * delta)))
			var aim := player.global_position + player.velocity.limit_length(12.0) * 0.25 - rock.global_position
			aim.y = 0.0
			a.dir = aim.normalized()
		a.lane.lay(rock.global_position, a.dir, Geo.to_edge(rock.global_position, a.dir), rock.radius * 2.0 + 0.6, a.left < LOCK,
			WarningLane.NOW if rock.dash_meets(player) else (WarningLane.READY if rock.dash_ready(player) else 0.0))
		rock.thrown_in = maxf(a.left, 0.0)
		rock.throw_speed = hurl_speed[phase]
		if a.left <= 0.0:
			rock.throw_at_player(a.dir, hurl_speed[phase])
			Sound.play(&"kick", rock.global_position, 0.0, 0.7)
			Fx.flash(self, rock.global_position, TINT, 4.0, 9.0, 0.3)
			_forget(a)
	if _to_throw <= 0 and _aimed.is_empty() and _throw_wait <= -0.5:
		_volleys += int(not _all_red)
		guns.ring_volley(VOLLEY[phase], global_position)
		if _volleys >= volleys_to_tire:
			_volleys = 0
			announced.emit("ITS MAGNET FAILS")
			Sound.play(&"power_down", global_position)
			_stun()
		else:
			_enter(State.ORBIT, orbit_time[phase])


## The rock nearest to the player goes next.
func _take_aim(player: Player, side: float) -> void:
	var pick := 0
	for i in _held.size():
		if (_held[i].rock as Node3D).global_position.distance_to(player.global_position) < (_held[pick].rock as Node3D).global_position.distance_to(player.global_position):
			pick = i
	var lane: WarningLane = _spare_lanes.pop_back() if not _spare_lanes.is_empty() else WarningLane.put_on(self)
	var rock := _held.pop_at(pick).rock as FloatingRock
	rock.slag = _to_throw != _good_one
	rock.hot = true
	_aimed.append({"rock": rock, "left": aim_time[phase], "dir": Vector3.FORWARD, "lane": lane, "side": side})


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
	for h in _held:
		if is_instance_valid(h.rock):
			(h.rock as FloatingRock).remove()
	_held.clear()
	for n in get_tree().get_nodes_in_group("rocks"):
		(n as FloatingRock).remove()   # nothing blocks the way in


func _on_stage(_player: Player) -> void:
	_volleys = 0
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
	global_rotation = Vector3.ZERO
	var speed := _spin * (0.35 if lies_low() else (1.0 if mode == Mode.FIGHT else 0.1))
	_turn = wrapf(_turn + speed * delta, -PI, PI)
	_frame.rotation.y = -_turn
	_poles.rotation.y += delta * 1.5 * power.level
	visual.position.y = move_toward(visual.position.y, -1.5 if lies_low() else 0.0, delta * (14.0 if lies_low() else 4.0))
	_hoop_mat.albedo_color = TINT * 1.6 * maxf(power.level, 0.14)
	for h in _held.duplicate():
		var rock := h.rock as FloatingRock
		if not is_instance_valid(rock) or not rock.held:
			_held.erase(h)
			continue
		var wide := RING
		if mode == Mode.FIGHT and state == State.SPREAD:
			wide = lerpf(RING, WIDE, sin(PI * clampf(1.0 - _state_left / SPREAD_TIME, 0.0, 1.0)))
		h.r = move_toward(h.r, wide, 13.0 * delta)
		h.a += delta * _spin * (1.7 if state == State.SPREAD else 1.0) * power.level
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
