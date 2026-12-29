class_name Dreadnought
extends TornBoss
## The first sector boss: a warship that charges.
##  CLASH  Dash into its charge head-on, with the strong part of the dash. Every clash rips a
##         pair of prow plates off.
##  RUN    Over its deck, from the bow to the engines.
##  Parts  Deck: mortar, two batteries, bridge (drones). Bow and stern: two bow guns, two
##         engines (turning, extra charges). Reactor.
## Dodged, it crashes into the arena edge and lies half open for a moment.

const DRONE_PATH := "res://data/enemies/drone.tres"
## Layer used while the hull must not shove the player around; the player's dash still finds it.
const CHARGE_LAYER := 1 << 4
const SHIP_LAYER := 1 << 2
enum Part { MORTAR, BATTERY_L, BATTERY_R, BRIDGE, BOW_GUN_L, BOW_GUN_R, ENGINE_L, ENGINE_R, CORE }
const STAGES := [
	[Part.MORTAR, Part.BATTERY_L, Part.BATTERY_R, Part.BRIDGE],
	[Part.BOW_GUN_L, Part.BOW_GUN_R, Part.ENGINE_L, Part.ENGINE_R],
	[Part.CORE],
]
const NOSE := 0.62                         ## share of the hull that lies ahead of its middle

enum State { DRIFT, AIM, CHARGE }

@export var hull_length: float = 13.5
@export var hull_width: float = 8.0
@export var hull_height: float = 1.6
@export var move_speed: float = 6.5
@export var turn_rate: float = 1.0
@export var broadside_interval: float = 2.2
@export var mortar_interval: float = 3.4
@export var drone_interval: float = 8.0
@export var max_drones: int = 3
@export var charge_damage: float = 24.0
@export var clash_strength: float = 0.75     ## dash strength that breaks the guard
@export var clash_reach: float = 2.8         ## how far off its center line still counts as head-on
@export var rally_aim: float = 0.8           ## warning before the next charge of a rally
@export var rally_haste: float = 0.15        ## extra charge speed for every clash of a rally
## By stage:
@export var aim_time: Array[float] = [1.15, 1.0, 0.95]
@export var charge_speed: Array[float] = [34.0, 39.0, 44.0]
@export var drift_time: Array[float] = [4.2, 3.4, 2.4]     ## between charges

var state: State = State.DRIFT

var _shells: Array = []
var _broadside_timer: float = 1.2
var _mortar_timer: float = 2.0
var _drone_timer: float = 4.0
var _burst_timer: float = 0.6
var _state_left: float = 0.0
var _lock_time: float = 0.4
var _charges_left: int = 0
var _met: bool = false               ## this charge has already met the player
var _charge_hits: Dictionary = {}
var _lane: MeshInstance3D
var _bow_waves: Array[MeshInstance3D] = []   ## one per guard layer
var _bow_wave_mat: StandardMaterial3D
var _guard_plates: Array = []        ## one pair of prow plates per guard layer
var _guard_glow: StandardMaterial3D
var _plate_mat: StandardMaterial3D


func _ready() -> void:
	super._ready()
	var shape := ConvexPolygonShape3D.new()
	shape.points = ShipMeshes.wedge_points(hull_length, hull_width, hull_height, 0.78)
	$CollisionShape3D.shape = shape
	linear_damp = 2.0
	angular_damp = 4.0
	_build_lane()
	_enter_drift(3.0)


func _build_visual() -> void:
	var model := ShipMeshes.build_dreadnought(_visual, hull_length, hull_width, hull_height)
	_hull_material = model.hull_mat
	_shells = model.shells
	for i in Part.size():
		var part: Dictionary = model.parts[i]
		_add_part(_visual, part.pos, 1.6 if i == Part.CORE else 1.25, core_health if i == Part.CORE else part_health,
			part.nodes, part.glow, hull_height * 1.4)


func stages() -> Array:
	return STAGES


func hit_radius() -> float:
	return 3.8


func covers(at: Vector3, margin: float) -> bool:
	return _hull_covers(at, margin)


func body_point() -> Vector3:
	var f := randf_range(0.15, 0.95)
	return global_transform * Vector3(randf_range(-0.45, 0.45) * hull_width * f, 0.0, (f - NOSE) * hull_length)


func hint() -> String:
	return "Dash into its charge, head-on, when the lane turns blue"


func fight_text() -> String:
	return ["DREADNOUGHT", "BOW AND ENGINES OPEN", "REACTOR OPEN"][phase] + "  ·  DASH INTO ITS CHARGE"


func _current_look() -> StringName:
	return &"charging" if mode == Mode.FIGHT and state == State.CHARGE else super._current_look()


func _tear(i: int) -> void:
	super._tear(i)
	if i != Part.CORE:
		_burn_stump(_parts[i].pos)


func _burn_stump(at: Vector3) -> void:
	var scar := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.5
	disc.bottom_radius = 0.7
	disc.height = 0.16
	disc.radial_segments = 7
	scar.mesh = disc
	scar.material_override = ShipMeshes.make_glow_material(Color(0.8, 0.2, 0.05), 0.8)
	scar.position = Vector3(at.x, hull_height * 0.5 + 0.06, at.z)
	_visual.add_child(scar)
	var smoke := CPUParticles3D.new()
	var bit := BoxMesh.new()
	bit.size = Vector3.ONE * 0.22
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	bit.material = mat
	smoke.mesh = bit
	smoke.amount = 12
	smoke.lifetime = 0.8
	smoke.local_coords = false
	smoke.direction = Vector3.UP
	smoke.spread = 35.0
	smoke.gravity = Vector3.ZERO
	smoke.initial_velocity_min = 1.0
	smoke.initial_velocity_max = 2.6
	var fade := Gradient.new()
	fade.set_color(0, Color(1.6, 0.65, 0.2, 0.9))
	fade.set_color(1, Color(0.2, 0.14, 0.16, 0.0))
	smoke.color_ramp = fade
	smoke.position = scar.position
	_visual.add_child(smoke)

# --- The fight -------------------------------------------------------------------------

func _fight(delta: float, player: Player) -> void:
	_state_left -= delta
	match state:
		State.DRIFT:
			_drift(delta, player)
		State.AIM:
			_aim(player)
		State.CHARGE:
			_charge(player)


func _show(delta: float) -> void:
	_lane.visible = false
	_hide_bow_waves()
	# The broken ship lists: it sinks a little, so the player flies over its deck.
	var run := mode == Mode.RUN
	var sink := -1.3 if run else (-0.5 if mode == Mode.STAGGER else 0.0)
	_visual.position.y = move_toward(_visual.position.y, sink, delta * (14.0 if run else 3.0))
	_visual.rotation.z = move_toward(_visual.rotation.z, 0.05 if run else (0.09 if mode == Mode.STAGGER else 0.0), delta * 0.4)
	var core: Dictionary = _parts[Part.CORE]
	_parts[Part.MORTAR].lit = Color(1.0, 0.35, 0.15) * (3.5 if _mortar_timer < 0.6 else 0.6)
	if phase == 2:
		# Swells right before it spits a ring of shots.
		var soon := clampf(1.0 - _burst_timer / 0.5, 0.0, 1.0) if mode == Mode.FIGHT and state == State.DRIFT and _quiet <= 0.0 else 0.0
		core.lit = Color(1.0, 0.45, 0.15) * lerpf(2.5 + 0.5 * sin(_age * 6.0), 7.0, soon)
	_guard_glow.albedo_color = Color(1.0, 0.5, 0.2) * 2.6 * _power


func _resume() -> void:
	_solid(true)
	_enter_drift(drift_time[phase] * 0.7)


func _again() -> void:
	_lock_time = 0.4
	_met = false
	_enter(State.AIM, rally_aim)


func _on_stage(_player: Player) -> void:
	_solid(false)
	_break_armor_layer(_shells[phase - 1])
	# Less armor, more heat: the bare frame glows through.
	_hull_material.albedo_color = [Color(0.36, 0.3, 0.34), Color(0.4, 0.25, 0.26), Color(0.44, 0.19, 0.17)][phase]


func _on_dying() -> void:
	_lane.visible = false
	_hide_bow_waves()


func _solid(on: bool) -> void:
	collision_layer = SHIP_LAYER if on else CHARGE_LAYER
	collision_mask = (1 << 0) | (1 << 1) | (1 << 2) if on else 0


func _enter(next: State, duration: float) -> void:
	state = next
	_state_left = duration
	status_changed.emit()


func _enter_drift(duration: float) -> void:
	# Every engine that still runs gives the later stages one more charge in a row.
	_charges_left = [1, 1 + maxi(alive_of([Part.ENGINE_L, Part.ENGINE_R]) - 1, 0), 2][phase]
	_enter(State.DRIFT, duration)


## Between charges: keeps its distance and uses whatever weapons it still has.
func _drift(delta: float, player: Player) -> void:
	var away := global_position - player.global_position
	away.y = 0.0
	away = away.normalized() if away.length() > 0.1 else Vector3.BACK
	# Far enough back that its bow starts well clear of the player.
	var spot := (player.global_position + away * (hull_length * NOSE + 13.0)).limit_length(Game.ARENA_RADIUS - 8.0)
	var to_spot := spot - global_position
	to_spot.y = 0.0
	_steer(to_spot.limit_length(1.0) * move_speed, 1.6)

	if _quiet > 0.0:
		_face(player.global_position, turn_rate * 2.0)
		if _state_left <= 0.0:
			_begin_aim()
		return
	if alive(Part.MORTAR):
		_mortar_timer -= delta
		if _mortar_timer <= 0.0:
			_mortar_timer = mortar_interval
			_mortars(player)
	if alive(Part.BRIDGE):
		_drone_timer -= delta
		if _drone_timer <= 0.0:
			_drone_timer = drone_interval
			_launch_drones()
	var guns := phase == 0 and (alive(Part.BATTERY_L) or alive(Part.BATTERY_R))
	if guns and _state_left > 1.0:
		_gun_ai(delta, -away)
	else:
		_face(player.global_position, turn_rate * 2.0)
		_bow_fire(delta, player)
	if _state_left <= 0.0:
		_begin_aim()


## Turns a working battery toward the player and fires it.
func _gun_ai(delta: float, dir: Vector3) -> void:
	var right := global_basis.x
	var use: int = Part.BATTERY_R if right.dot(dir) >= 0.0 else Part.BATTERY_L
	if not alive(use):
		use = Part.BATTERY_L if use == Part.BATTERY_R else Part.BATTERY_R
	var side := 1.0 if use == Part.BATTERY_R else -1.0
	_face(global_position + Vector3(dir.z, 0.0, -dir.x) * side * 10.0, turn_rate * 1.3)
	_broadside_timer -= delta
	_parts[use].lit = Color(1.0, 0.4, 0.2) * lerpf(0.6, 5.0, clampf(1.0 - _broadside_timer / 0.8, 0.0, 1.0))
	if _broadside_timer > 0.0:
		return
	_broadside_timer = broadside_interval
	var out := right * side
	for k in 7:
		_fire_bullet(point_position(use) + out * 1.4, out.rotated(Vector3.UP, deg_to_rad(-39.0 + 13.0 * k)), 11.0, 9.0)
	Sound.play(&"broadside", point_position(use))
	Fx.flash(self, point_position(use), HOT, 5.0, 11.0, 0.25)
	Game.shake(0.2)


## From the second stage on: the bow guns, one burst each. Without them the open reactor spits.
func _bow_fire(delta: float, player: Player) -> void:
	if phase == 0:
		return
	_burst_timer -= delta
	if _burst_timer > 0.0:
		return
	if phase == 2:
		_burst_timer = 1.15
		_ring_volley(12, global_position)
		return
	_burst_timer = 0.8
	for i: int in [Part.BOW_GUN_L, Part.BOW_GUN_R]:
		if not alive(i):
			continue
		var from := point_position(i) + _forward() * 3.0
		var aim := player.global_position - from
		var lean := -7.0 if i == Part.BOW_GUN_L else 7.0
		for k in 2:
			_fire_bullet(from, aim.rotated(Vector3.UP, deg_to_rad(lean + 9.0 * (float(k) - 0.5))), 13.0, 8.0)


## Shells land where the player is heading, after a clear warning.
func _mortars(player: Player) -> void:
	var lead := player.global_position + player.velocity.limit_length(14.0) * 0.55
	for k in 3:
		var at := lead
		if k > 0:
			var a := randf() * TAU
			at = player.global_position + Vector3(cos(a), 0.0, sin(a)) * randf_range(3.5, 6.5)
		at.y = 0.0
		_shell_at(at.limit_length(Game.ARENA_RADIUS - 2.0), 1.0 + 0.15 * k)


## Up to max_drones at a time, sent out sideways while the bridge stands.
func _launch_drones() -> void:
	var arena := get_tree().current_scene as Arena
	if arena == null:
		return
	var others := 0
	for n in get_tree().get_nodes_in_group("enemies"):
		if n != self and not (n as Enemy).is_dead:
			others += 1
	for i in max_drones - others:
		var out := global_basis.x * (1.0 if i % 2 == 0 else -1.0)
		var p := global_position + out * (6.5 + 0.8 * i) + global_basis.z * 3.0
		p.y = 0.0
		var drone := arena.spawn_enemy_now(load(DRONE_PATH), p.limit_length(Game.ARENA_RADIUS - 2.0))
		drone.linear_velocity = out * 9.0


# --- Clash -------------------------------------------------------------------------------

func _begin_aim() -> void:
	# In the last stage the moment between lock and launch is no longer the same every time.
	_lock_time = 0.4 if phase < 2 else randf_range(0.4, 0.8)
	_met = false
	_enter(State.AIM, aim_time[phase] + _lock_time - 0.4)
	Sound.play(&"warn", global_position)


## Tracks the player while it backs up for the run, then locks: the charge comes next.
func _aim(player: Player) -> void:
	var back := -_forward() * 7.0 if global_position.length() < Game.ARENA_RADIUS - 6.0 else Vector3.ZERO
	_steer(back, 3.0)
	if _state_left > _lock_time:
		var engines := int(alive(Part.ENGINE_L)) + int(alive(Part.ENGINE_R))
		_face(player.global_position, 1.7 + 0.5 * engines)
	else:
		angular_velocity.y = 0.0
	_show_lane(player)
	_show_bow_wave()
	# A dash that was blue may arrive before the charge has left.
	if _began_blue and striking(player):
		_meet(player, _forward())
		if mode != Mode.FIGHT:
			return
	if _state_left <= 0.0:
		_enter(State.CHARGE, 0.0)
		_met = false
		_charge_hits.clear()
		_solid(false)
		Game.shake(0.35)
		Sound.play(&"thunder", global_position, -4.0, 0.7)
		Fx.flash(self, global_position + global_basis.z * hull_length * 0.3, HOT, 8.0, 14.0, 0.4)
		Fx.burst(self, global_position + global_basis.z * hull_length * 0.4, HOT, 24, 16.0, 0.3)


func _charge(player: Player) -> void:
	var forward := _forward()
	linear_velocity = linear_velocity.move_toward(forward * charge_speed[phase] * (1.0 + rally_haste * rally), 4.0)
	angular_velocity.y = 0.0
	_show_lane(player)
	_show_bow_wave()
	if not _met and not player.is_dead:
		if striking(player):
			_meet(player, forward)
		elif not player.is_invulnerable() and _hull_covers(player.global_position, 1.0):
			_met = true
			player.take_damage(charge_damage, player.global_position)
			player.apply_push(_aside(player, global_position, forward) * 22.0)
	if mode != Mode.FIGHT:
		return
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or e == self or e.is_dead or _charge_hits.has(e.get_instance_id()) or not _hull_covers(e.global_position, 0.6):
			continue
		_charge_hits[e.get_instance_id()] = true
		e.take_ram(60.0, forward * 24.0)
	var bow := nose()
	if bow.length() > Game.ARENA_RADIUS - 0.5 and bow.dot(forward) > 0.0:
		_crash(bow)


## Bow against prow. Only a dash that comes head-on is a clash; one from the side just passes.
func _meet(player: Player, forward: Vector3) -> void:
	var dir := player.dash_direction()
	if dir.dot(forward) > -0.6:
		return
	var tip := player.global_position + dir * player.hull_length * 0.5
	var rel := tip - nose()
	rel.y = 0.0
	var ahead := rel.dot(forward)
	if ahead > 1.4 or ahead < -5.0 or (rel - forward * ahead).length() > clash_reach:
		return
	_met = true
	if _began_blue or player.dash_tip_strength() >= clash_strength:
		_solid(false)
		linear_velocity = -forward * (30.0 if guard > 1 else 3.0)
		_land_clash(player, nose(), forward)
	else:   # too weak: the bow throws the ship aside
		_spoil_clash(player, tip, "TOO LATE" if player.dash_progress() < 0.5 else "TOO EARLY", _aside(player, global_position, forward) * 26.0)


## True while a dash started right now would meet the bow with its strong part.
func clash_now(player: Player) -> bool:
	if mode != Mode.FIGHT or state == State.DRIFT or _met:
		return false
	var rel := player.global_position - nose()
	rel.y = 0.0
	var f := _forward()
	var gap := rel.dot(f) - player.hull_length * 0.5
	if gap <= 0.0 or (rel - f * rel.dot(f)).length() > clash_reach:
		return false
	var speed := charge_speed[phase] * (1.0 + rally_haste * rally)
	# Where bow and prow would meet, as a share of the dash.
	var share := gap * player.dash_speed / (player.dash_speed + speed) / player.predicted_dash_length()
	if state == State.AIM:
		return _state_left + gap / speed < MIN_BLUE
	return share > 0.05 and (share < 0.82 or gap / speed < MIN_BLUE)


func _crash(bow: Vector3) -> void:
	linear_velocity = -_forward() * 6.0
	_solid(true)
	_charges_left -= 1
	Sound.play(&"explosion", bow, -3.0)
	Fx.burst(self, bow, Color(0.6, 0.85, 1.0), 40, 18.0, 0.3)
	Fx.ring(self, bow, Color(0.6, 0.85, 1.0), 8.0, 0.4)
	Fx.flash(self, bow, Color(0.6, 0.85, 1.0), 9.0, 16.0, 0.5)
	Game.shake(0.8)
	if phase == 2:
		_ring_volley(16, global_position)
	if _charges_left > 0:
		_begin_aim()
		return
	_stun()


# --- Helpers -----------------------------------------------------------------------------

func nose() -> Vector3:
	var p := global_position + _forward() * hull_length * NOSE
	p.y = 0.0
	return p


func _forward() -> Vector3:
	var f := -global_basis.z
	f.y = 0.0
	return f.normalized()


## True if a world point lies on the wedge hull, with some margin.
func _hull_covers(at: Vector3, margin: float) -> bool:
	var p := global_transform.affine_inverse() * at
	var f := p.z / hull_length + NOSE
	if f * hull_length < -margin or f * hull_length > hull_length + margin:
		return false
	return absf(p.x) < hull_width * 0.5 * clampf(f, 0.0, 1.0) + margin


func _build_lane() -> void:
	_lane = _new_lane()
	# The guard: glowing chevrons ahead of the bow, one for every layer that still stands.
	_bow_wave_mat = StandardMaterial3D.new()
	_bow_wave_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_bow_wave_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_bow_wave_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	for k in 3:
		var wave := MeshInstance3D.new()
		_visual.add_child(wave)
		for side: float in [-1.0, 1.0]:
			var arm := MeshInstance3D.new()
			var bar := BoxMesh.new()
			bar.size = Vector3(0.42, 0.5, 4.0)
			arm.mesh = bar
			arm.material_override = _bow_wave_mat
			arm.position = Vector3(side * 1.05, 0.4, 1.7)
			arm.rotation.y = side * 0.52
			wave.add_child(arm)
		wave.position = Vector3(0.0, 0.0, -hull_length * NOSE - 0.6 - 1.15 * k)
		wave.visible = false
		_bow_waves.append(wave)


## The lane from the bow to the arena edge, blue for the moment in which a dash into it is a clash.
func _show_lane(player: Player) -> void:
	var bow := nose()
	_lay_lane(_lane, bow, _forward(), _to_edge(bow, _forward()), hull_width * 0.8,
		state == State.CHARGE or _state_left <= _lock_time, 1.0 if clash_now(player) else 0.0)


func _show_bow_wave() -> void:
	for k in _bow_waves.size():
		_bow_waves[k].visible = k < guard
	var charging := state == State.CHARGE
	_bow_wave_mat.albedo_color = Color(1.7, 0.75, 0.35, (0.8 if charging else 0.45) + 0.15 * sin(_age * (50.0 if charging else 9.0)))


func _hide_bow_waves() -> void:
	for wave in _bow_waves:
		wave.visible = false


## Guard layers are plates on the prow. A clash rips the foremost pair off, new ones slide out.
func _show_guard() -> void:
	if _guard_glow == null:
		_guard_glow = ShipMeshes.make_glow_material(Color(1.0, 0.5, 0.2), 2.6)
		_plate_mat = ShipMeshes.make_material(Color(0.62, 0.55, 0.56))
	while _guard_plates.size() > guard:
		_break_armor_layer(_guard_plates.pop_back())
	while _guard_plates.size() < guard:
		# The last one added sits foremost, and goes first.
		var f := 0.2 + 0.19 * float(guard_layers[2] - 1 - _guard_plates.size())
		var pair: Array = []
		for side: float in [-1.0, 1.0]:
			var plate := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(0.55, hull_height * 1.15, 2.3)
			plate.mesh = box
			plate.material_override = _plate_mat
			var edge := MeshInstance3D.new()
			var strip := BoxMesh.new()
			strip.size = Vector3(0.22, 0.14, 2.0)
			edge.mesh = strip
			edge.material_override = _guard_glow
			edge.position.y = hull_height * 0.6
			plate.add_child(edge)
			var spot := Vector3(side * (hull_width * 0.5 * f + 0.25), 0.1, (f - NOSE) * hull_length)
			plate.rotation.y = side * atan(hull_width * 0.5 / hull_length)
			plate.position = spot - Vector3(side * 0.9, 0.5, 0.0)
			_visual.add_child(plate)
			var tw := plate.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
			tw.tween_property(plate, "position", spot, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			pair.append(plate)
		_guard_plates.append(pair)
	StateLook.apply(_visual, look)
