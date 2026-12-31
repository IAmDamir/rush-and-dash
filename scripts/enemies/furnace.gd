class_name Furnace
extends TornBoss
## A round ship with a burning core inside a ring of armor that turns around it.
##  CLASH  Fire bursts out of every open side: the gaps in the ring, and wherever a plate has been
##         torn off. Dash in there at that very moment, when the floor turns blue (FurnaceWays).
##         Too early the hatch is shut, too late you meet the fire. Without its plates it is open
##         all around.
##  RUN    You land in the middle and smash your way out through a plate, back across, and out
##         through the next.
##  Parts  Three plates, then three fuel cells (each one a crack that opens under the player when
##         it erupts), then the core.
## Before every clash it goes through its other attacks (ROUNDS): cracks in the floor, and a whirl.
## In a whirl the ring spins fast and throws one fan after the other.
## From the second stage it breathes in first: it drags the player to it against waves of embers,
## then the fire comes. Embers fly straight, from what still burns and never out of the gaps. A torn
## cell throws none.
## In the second stage that breath is its strongest attack: the ring turns while it pulls, back and
## forth, so the clear lane in front of a gap has to be followed, and the
## pull goes almost up to the hot hull. The ring stops before the fire builds up.
## In the last stage the bare core only pulls, and the ring stands still.
## It never stops spitting: a fan of embers between two attacks, two more while its fire burns, and
## the cracks it opens in the floor throw sparks.
## Let its fire go by a few times, or roll a vent's fire into it, and it burns out: half open.

const PLATES := 3
const CORE := 6
const PLATE_HALF := 0.62        ## half the angle one plate covers, radians
const SIDES := PLATES * 2       ## the gaps, then the places of the plates
const SIDE_MARGIN := 0.06
const RING := 4.4               ## distance of the plates from the core
const FIRE := Color(1.0, 0.48, 0.16)
const JET_LENGTH := 14.0
const JET_WIDTH := 1.35
const RING_STOPS := 0.5          ## of a breath: from here on the gaps stand still

enum State { DRIFT, INHALE, STOKE, FLARE, ERUPT, WHIRL }

const ROUNDS := [
	[State.ERUPT, State.WHIRL, State.STOKE],
	[State.ERUPT, State.WHIRL, State.INHALE],
	[State.ERUPT, State.WHIRL, State.INHALE],
]

@export var drift_speed: float = 3.6
@export var jet_damage: float = 11.0
@export var crack_damage: float = 9.0
@export var flares_to_burn_out: int = 2
@export var whirl_time: float = 3.0
@export var whirl_gap: float = 0.55                             ## seconds between two fans
@export var whirl_spin: float = 0.7
@export var inhale_warning: float = 1.0                         ## the drag starts this long before the first embers
@export var ember_speed: float = 10.0
@export var drift_embers: float = 0.6                           ## a fan flies this long before each attack
@export var flare_embers: Array[float] = [0.72, 0.36]           ## and with this much of its fire left
@export var crack_sparks: int = 4
## By stage:
@export var stoke_time: Array[float] = [1.3, 1.2, 1.1]
@export var spin: Array[float] = [0.45, 0.6, 0.75]
@export var pause: Array[float] = [1.1, 0.9, 0.8]
@export var ember_wait: Array[float] = [0.0, 0.4, 0.34]         ## seconds between two waves
@export var ember_damage: Array[float] = [3.5, 4.0, 3.0]
@export var touch_damage: Array[float] = [5.0, 6.0, 5.0]
@export var inhale_time: Array[float] = [0.0, 3.1, 2.0]
@export var inhale_spin: Array[float] = [0.0, 0.35, 0.0]
@export var drag_speed: Array[float] = [0.0, 9.0, 8.0]
@export var drag_to: Array[float] = [0.0, 8.0, 9.4]              ## as close as it pulls the player

var state: State = State.DRIFT

var _turn: float = 0.0                 ## angle of the armor ring
var _spin_now: float = 0.5
var _spin_sign: float = 1.0
var _armor: Node3D
var _core_mesh: MeshInstance3D
var _fan: Node3D
var _jets: Array[Node3D] = []
var _jet_mats: Array[StandardMaterial3D] = []
var _lanes: Array[WarningLane] = []
var _rings: Array[MeshInstance3D] = []
var _ring_mat: StandardMaterial3D
var _state_left: float = 1.4
var _step: int = 0                     ## in the round of its stage
var _flares: int = 0
var _touch_wait: float = 0.0
var _suck_wait: float = 0.0
var _ember_wait: float = 0.0
var _fans: Array[float] = []           ## moments, in time left of this state, when a fan flies
var _ways: FurnaceWays
var _was_outside: bool = true
var _has_turned: bool = false
var _burnt_wait: float = 0.0           ## a vent's fire can choke it only now and then


func _init() -> void:
	color = FIRE
	rallies = false
	guard_layers = [1, 2, 2]
	run_time = 1.8
	run_gap = 1.25


func _ready() -> void:
	super._ready()
	wing.waves = [{"drone": 4}, {"drone": 4, "gunboat": 1}, {"drone": 4, "gunboat": 1}]
	# Dashes find the parts by distance, so no physics is needed.
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	freeze = true
	collision_layer = 0
	collision_mask = 0
	for i in SIDES:
		_lanes.append(WarningLane.put_on(self))
		_lanes[i].arrows = false   # the fire goes out here, but the dash goes in


func _build_visual() -> void:
	var model := BossMeshes.build_furnace(visual, RING, PLATES, PLATE_HALF)
	look.hull_material = model.hull_mat
	_core_mesh = model.core
	_fan = model.fan
	_armor = model.armor
	for i in PLATES:
		parts.add(_armor, _ray(_plate_offset(i)) * RING, 1.4, part_health, [model.plates[i]], model.plate_glows[i], 1.6)
	for i in PLATES:
		parts.add(_armor, _ray(_plate_offset(i)) * RING * 0.82, 1.3, part_health, [model.cells[i]], model.cell_glows[i], 1.6)
	parts.add_core(visual, Vector3.ZERO, 1.7, core_health, model.core_mat, 2.2, 1.55)
	_ways = FurnaceWays.new()
	_armor.add_child(_ways)
	var middles: Array[float] = []
	var halves: Array[float] = []
	for i in SIDES:
		middles.append(_side_offset(i))
		halves.append(_side_half(i))
	_ways.build(middles, halves)
	for i in SIDES:
		var jet := Node3D.new()
		_armor.add_child(jet)
		jet.rotation.y = -_side_offset(i)
		for k in 2:
			var mi := MeshInstance3D.new()
			var cone := CylinderMesh.new()
			cone.bottom_radius = 0.5
			cone.top_radius = JET_WIDTH * (1.15 - 0.5 * k)
			cone.height = JET_LENGTH - RING + 1.5
			cone.radial_segments = 10
			mi.mesh = cone
			var m := MeshKit.light(Color.WHITE)
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			mi.material_override = m
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.rotation.z = -PI * 0.5   # the cylinder's top points along +X, away from the core
			mi.scale.z = 0.5
			mi.position.x = RING - 1.5 + cone.height * 0.5
			jet.add_child(mi)
			_jet_mats.append(m)
		jet.visible = false
		_jets.append(jet)
	# The guard: glowing hoops around the core, one for every layer that still stands.
	_ring_mat = MeshKit.glow(Color(1.0, 0.55, 0.2), 1.8)
	for k in 3:
		_rings.append(BossMeshes.guard_hoop(visual, 2.2 + 0.4 * k, 0.9 - 0.25 * k, _ring_mat))


# --- What the player and HUD ask ----------------------------------------------------------------

func stages() -> Array:
	return [[0, 1, 2], [3, 4, 5], [CORE, CORE + 1, CORE + 2]]


func hit_radius() -> float:
	return [RING, RING * 0.82, 2.2][phase]


func body_point() -> Vector3:
	return global_position + _ray(randf() * TAU) * randf_range(0.5, hit_radius())


func hint() -> String:
	return "Dash in where it has no armor when the floor turns blue"


func fight_text() -> String:
	return ["THE FURNACE", "FUEL CELLS OPEN", "CORE OPEN"][phase] + "  ·  DASH IN AS THE FIRE BURSTS"


## Direction of angle `a` around the core.
static func _ray(a: float) -> Vector3:
	return Vector3(cos(a), 0.0, sin(a))


func _plate_offset(i: int) -> float:
	return TAU * float(i) / float(PLATES)


func _side_offset(i: int) -> float:
	return _plate_offset(i - PLATES) if i >= PLATES else TAU * (float(i) + 0.5) / float(PLATES)


func _side_half(i: int) -> float:
	return PLATE_HALF if i >= PLATES else PI / PLATES - PLATE_HALF


## World direction out of side `i`.
func side_dir(i: int) -> Vector3:
	return _ray(_turn + _side_offset(i))


## No armor there: fire comes out, and a dash gets in.
func is_side_open(i: int) -> bool:
	return i < PLATES or not has_part(i - PLATES)


## The open side the player stands in front of, or -1.
func side_at(at: Vector3) -> int:
	var rel := at - global_position
	var a := atan2(rel.z, rel.x)
	for i in SIDES:
		if is_side_open(i) and absf(angle_difference(_turn + _side_offset(i), a)) < _side_half(i) + SIDE_MARGIN:
			return i
	return -1


## How far from its middle a dash still gets in.
func _way_in(player: Player) -> float:
	return RING + player.hull_length * 0.5 + player.strength.reach() * 0.92


## Between two attacks.
func is_resting() -> bool:
	return state == State.DRIFT


func current_look() -> StringName:
	if mode == Mode.FIGHT and (state == State.STOKE or state == State.INHALE):
		var blue := blue_look()
		return blue if blue != &"" else &"stoked"
	return super.current_look()


## Fire the player rolled into it chokes it for a moment.
func burn_point(i: int, amount: float) -> void:
	if mode == Mode.FIGHT and _burnt_wait <= 0.0:
		_burnt_wait = 12.0
		_burn_out()
	else:
		super.burn_point(i, amount)


# --- The fight ----------------------------------------------------------------------------------------

func _fight(delta: float, player: Player) -> void:
	_state_left -= delta
	var to := Geo.to(global_position, player.global_position)
	if _enters(player, to):
		return
	if not _fans.is_empty() and _state_left <= _fans[0]:
		_fans.pop_front()
		_throw_embers()
	match state:
		State.DRIFT:
			var next := global_position + to.normalized() * drift_speed * smoothstep(4.0, 9.0, to.length()) * delta
			global_position = next.limit_length(Game.ARENA_RADIUS - 9.0)
			if _state_left <= 0.0:
				_attack(player)
		State.INHALE:
			_inhale(delta, player, to)
		State.STOKE:
			if _state_left <= 0.0:
				_enter(State.FLARE, 0.9)
				Game.shake(0.4)
				Sound.play(&"blast", global_position)
				for i in SIDES:
					if is_side_open(i):
						Fx.flash(self, global_position + side_dir(i) * 7.0, FIRE, 6.0, 11.0, 0.5)
		State.FLARE:
			_burn_with_jets(player)
			if _state_left <= 0.0:
				_flares += 1
				_spin_sign = -_spin_sign
				if _flares >= flares_to_burn_out:
					_burn_out()
				else:
					_enter(State.DRIFT, pause[phase])
		State.WHIRL:
			if _state_left < whirl_time * 0.5 and not _has_turned:
				_has_turned = true
				_spin_sign = -_spin_sign   # halfway it turns back
			if _state_left <= 0.0:
				_enter(State.DRIFT, pause[phase])
		State.ERUPT:
			if _state_left <= 0.0:
				_enter(State.DRIFT, pause[phase] * 0.5)


func _enter(next: State, duration: float) -> void:
	state = next
	_state_left = duration
	_fans.clear()
	if state == State.DRIFT:
		_fans.append(minf(drift_embers, duration * 0.6))
	elif state == State.FLARE:
		_fans.append_array(flare_embers)
	elif state == State.WHIRL:
		_has_turned = false
		var at := whirl_time - 0.7   # the ring is up to speed before the first one flies
		while at > 0.1:
			_fans.append(at)
			at -= whirl_gap
	status_changed.emit()


func _resume() -> void:
	_step = 0
	_enter(State.DRIFT, pause[phase])


func _attack(player: Player) -> void:
	var next: State = ROUNDS[phase][_step]
	_step = (_step + 1) % ROUNDS[phase].size()
	match next:
		State.ERUPT:
			_start_eruption(player)
		State.WHIRL:
			_enter(next, whirl_time)
			Sound.play(&"warn", global_position)
			Fx.warp(global_position, 9.0, 1.2, 0.5)
		State.INHALE:
			_enter(next, inhale_time[phase])
			_ember_wait = inhale_warning
			_has_turned = false
			Sound.play(&"warn", global_position)
		State.STOKE:
			_stoke()


func _stoke() -> void:
	_enter(State.STOKE, stoke_time[phase])
	Sound.play(&"warn", global_position)
	Fx.warp(global_position, 8.0, -1.0, 0.8)


## The moment the player's dash passes the ring.
func _enters(player: Player, to: Vector3) -> bool:
	var inside := to.length() < RING + player.hull_length * 0.5
	var crossed := inside and _was_outside
	_was_outside = not inside
	if not crossed or not player.is_dashing or player.dash.direction.dot(to) > -0.3 * to.length():
		return false
	var out := to.normalized()
	if _began_blue:
		_flares = 0
		_show_jets(0.0)
		_land_clash(player, global_position + out * RING, out)
		return true
	if state != State.STOKE or side_at(player.global_position) < 0:
		return false
	_spoil_clash(player, global_position + out * RING, "TOO EARLY", out * 26.0)
	return false


## Its fire swells while it stokes and roars out of the gaps.
func fire_heat() -> float:
	var own := 0.0
	if mode == Mode.FIGHT:
		own = 6.0 if state == State.FLARE else lerpf(4.5, 1.0, clampf(_state_left / stoke_time[phase], 0.0, 1.0)) if state == State.STOKE else 0.8
	return maxf(own * Sound.nearness(global_position), super())


func clash_ready(_player: Player) -> bool:
	return mode == Mode.FIGHT and state == State.STOKE and _state_left <= MIN_BLUE


func clash_now(player: Player) -> bool:
	if not clash_ready(player):
		return false
	var to := Geo.to(global_position, player.global_position)
	return to.length() > RING + player.hull_length * 0.5 - 1.0 and to.length() < _way_in(player) and side_at(player.global_position) >= 0


func _burn_out() -> void:
	_flares = 0
	_show_jets(0.0)
	announced.emit("BURNT OUT")
	Sound.play(&"power_down", global_position)
	Fx.burst(self, global_position, Color(0.6, 0.55, 0.55), 40, 9.0, 0.3)
	_stun()


func _show_jets(amount: float) -> void:
	for i in _jets.size():
		_jets[i].visible = amount > 0.0 and is_side_open(i)
		if _jets[i].visible:
			var flicker := 1.0 + 0.12 * sin(_age * 37.0 + i * 2.0)
			_jets[i].scale = Vector3(1.0, maxf(amount * flicker, 0.05), maxf(amount * flicker, 0.05))
	for k in _jet_mats.size():
		_jet_mats[k].albedo_color = Color(1.9, 0.6, 0.14, 0.5) if k % 2 == 0 else Color(2.6, 1.7, 0.7, 0.75)


func _burn_with_jets(player: Player) -> void:
	if player.is_invulnerable() or _state_left < 0.15:
		return
	var rel := Geo.to(global_position, player.global_position)
	for i in SIDES:
		if not is_side_open(i):
			continue
		var d := side_dir(i)
		var along := rel.dot(d)
		if along > 0.5 and along < JET_LENGTH + 0.4 and (rel - d * along).length() < JET_WIDTH * (0.35 + 0.65 * along / JET_LENGTH) + 0.7:
			player.take_damage(jet_damage, player.global_position)
			player.apply_push(Geo.right_of(d) * signf(_spin_now) * 9.0 + d * 8.0)
			return


## Every part of this stage that still stands opens one crack in the floor.
func _start_eruption(player: Player) -> void:
	_enter(State.ERUPT, 1.3)
	Game.shake(0.3)
	Fx.ring(self, global_position, FIRE, 9.0, 0.5)
	Fx.warp(global_position, 14.0, 1.6, 0.7)
	for n in get_tree().get_nodes_in_group("vents"):
		(n as FireVent).stoke()
	var lead := player.global_position + player.velocity.limit_length(13.0) * 0.6
	for i in (4 if phase == 2 else parts_left(stages()[phase])):
		var at := lead if i == 0 else player.global_position + _ray(randf() * TAU) * randf_range(3.5, 7.0)
		at.y = 0.0
		guns.shell_at(at.limit_length(Game.ARENA_RADIUS - 1.0), 1.05 + 0.12 * i, 2.6, crack_damage, crack_sparks)
	if phase == 2:
		guns.ring_volley(14, global_position)


## It drags the player to the ring; right after, the fire comes.
func _inhale(delta: float, player: Player, to: Vector3) -> void:
	var out := to.normalized()
	if not player.is_dashing and to.length() > drag_to[phase] and player.velocity.dot(-out) < drag_speed[phase]:
		player.velocity -= out * 34.0 * delta
	_suck_wait -= delta
	if _suck_wait <= 0.0:
		_suck_wait = 0.25
		Fx.warp(global_position, 13.0, -1.3, 0.35)
		Fx.flash(self, global_position, FIRE, 3.0, 9.0, 0.3)
	if _state_left < inhale_time[phase] * 0.5 and not _has_turned:
		_has_turned = true
		_spin_sign = -_spin_sign
	# The last wave is gone before a lane can turn blue.
	_ember_wait -= delta
	if _ember_wait <= 0.0 and _state_left > 0.35:
		_ember_wait = ember_wait[phase]
		_throw_embers()
	if _state_left <= 0.0:
		_stoke()


## One wave of embers: a fan from every cell that still stands, or from the whole bare core.
func _throw_embers() -> void:
	if guns.is_quiet():
		return
	var in_fan := 5
	for i in PLATES:
		if phase < 2 and not has_part(PLATES * phase + i):
			continue
		for k in in_fan:
			var dir := _ray(_turn + _plate_offset(i) + lerpf(-PLATE_HALF, PLATE_HALF, float(k) / float(in_fan - 1)) * 0.8)
			guns.fire(global_position + dir * (RING + 1.0), dir, ember_speed, ember_damage[phase])
	Fx.flash(self, global_position, FIRE, 5.0, 13.0, 0.2)


# --- Open --------------------------------------------------------------------------------------------------

func _on_stage(_player: Player) -> void:
	_flares = 0
	look.hull_material.albedo_color = [Color(0.4, 0.34, 0.33), Color(0.42, 0.27, 0.24), Color(0.45, 0.2, 0.16)][phase]


func _hold(_delta: float) -> void:
	_show_jets(0.0)


func _show_guard() -> void:
	for k in _rings.size():
		_rings[k].visible = k < guard


func _show(delta: float) -> void:
	var player := Game.player as Player
	_burnt_wait -= delta
	_touch_wait -= delta
	# The node's basis stays put; only the ring turns. A turn by `a` in _ray() is -a around Y.
	global_rotation = Vector3.ZERO
	var want := spin[phase]
	if lies_low():
		want *= 0.3
	elif mode != Mode.FIGHT:
		want = 0.0
	elif state == State.INHALE and _state_left > RING_STOPS:
		want = inhale_spin[phase]
	elif state == State.INHALE or state == State.STOKE:
		want = 0.0   # what is open now is open when the fire comes
	elif state == State.FLARE:
		want *= 1.5
	elif state == State.WHIRL:
		want = whirl_spin
	_spin_now = move_toward(_spin_now, want * _spin_sign, 4.0 * delta)
	_turn = wrapf(_turn + _spin_now * delta, -PI, PI)
	_armor.rotation.y = -_turn
	visual.position.y = move_toward(visual.position.y, -1.5 if lies_low() else 0.0, delta * (14.0 if lies_low() else 4.0))
	_show_jets(minf(1.0, _state_left / 0.2) if mode == Mode.FIGHT and state == State.FLARE else (0.1 if mode == Mode.FIGHT and state == State.STOKE else 0.0))
	var heat := 2.4 + 0.4 * sin(_age * 24.0) if state == State.STOKE or state == State.INHALE else 1.5 + 0.25 * sin(_age * 3.0)
	parts.list[CORE].lit = Color(1.0, 0.5, 0.18) * heat
	# What is about to throw embers flares up, so the clear ways between are seen beforehand.
	if state == State.INHALE and mode == Mode.FIGHT:
		var glow := 1.5 + 2.5 * clampf(1.0 - _ember_wait / inhale_warning, 0.0, 1.0)
		for i in PLATES:
			if has_part(PLATES + i):
				parts.list[PLATES + i].lit = FIRE * glow
	_ring_mat.albedo_color = Color(1.0, 0.55, 0.2) * 1.8 * maxf(power.level, 0.14)
	_fan.rotate_y(delta * (9.0 if state == State.INHALE else 2.0) * power.level)
	_ways.hide_ways()
	if not is_instance_valid(player):
		return
	var mine := side_at(player.global_position)
	var now := clash_now(player)
	var open: Array[bool] = []
	for i in SIDES:
		open.append(is_side_open(i))
		_lanes[i].visible = false
		if open[i] and mode == Mode.FIGHT and state == State.STOKE:
			_lanes[i].lay(global_position + side_dir(i) * RING, side_dir(i), JET_LENGTH - RING, 2.6, _state_left < 0.7,
				WarningLane.NOW if now and i == mine else (WarningLane.READY if clash_ready(player) else 0.0))
	if mode == Mode.FIGHT and (state == State.STOKE or state == State.INHALE):
		_ways.show_ways(open, RING, _way_in(player), mine, clash_ready(player), now)
	if mode == Mode.FIGHT or mode == Mode.REEL:
		_touch(player)


## The hull is solid and hot. A dash that ends inside only gets pushed out.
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
		player.take_damage(touch_damage[phase], player.global_position)
		player.apply_push(out * 15.0)


func _on_dying() -> void:
	_show_jets(0.0)
	for lane in _lanes:
		lane.visible = false
