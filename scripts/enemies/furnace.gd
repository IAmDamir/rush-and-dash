class_name Furnace
extends Boss
## Sector 2 boss: a round ship with a burning core behind three armor plates that turn
## around it. A dash that comes in through a gap hits the core. A dash into a plate damages
## the plate, and goes on into the core if that breaks it.
##  - FLARE: fire bursts out of the gaps while the armor turns, so the way in is also the danger.
##  - ERUPT: every vent of the arena goes off, and new cracks open around the player. Vents the
##    player has emptied stay quiet.
##  - INHALE (from 66%): it draws the player in, then blasts. Its core is weak meanwhile.
##  - OPEN: all plates broken. The core takes extra damage from every side until new plates close.
## Fire rolled out of a vent by the player breaks a plate at once.

const PLATES := 3
const CORE := 3
const PLATE_HALF := 0.66        ## half the angle one plate covers, radians
const RING := 3.0               ## distance of the plates from the core
const FIRE := Color(1.0, 0.48, 0.16)
const JET_LENGTH := 10.0
const JET_WIDTH := 1.0

enum State { ARRIVE, DRIFT, STOKE, FLARE, ERUPT, INHALE, OPEN, DYING }

@export var plate_health: float = 115.0
@export var drift_speed: float = 3.4
@export var jet_damage: float = 15.0
@export var crack_damage: float = 15.0
@export var blast_damage: float = 18.0
@export var touch_damage: float = 8.0
@export var open_time: float = 5.0
@export var open_multiplier: float = 1.5
@export var inhale_multiplier: float = 1.4
@export var other_damage_multiplier: float = 0.6

var state: State = State.ARRIVE
var phase: int = 1
## Cracks about to erupt, for the bot.
var pending_zones: Array[Vector3] = []

var _turn: float = 0.0                 ## angle of the armor ring
var _spin: float = 0.5
var _spin_sign: float = 1.0
var _plate_hp: Array[float] = [0.0, 0.0, 0.0]
var _plates: Array[Node3D] = []
var _plate_mats: Array[StandardMaterial3D] = []
var _armor: Node3D
var _core_mesh: MeshInstance3D
var _core_mat: StandardMaterial3D
var _fan: Node3D
var _jets: Array[Node3D] = []
var _jet_mats: Array[StandardMaterial3D] = []
var _state_left: float = 1.4
var _attacks: int = 0
var _touch_wait: float = 0.0
var _suck_wait: float = 0.0
var _age: float = 0.0
var _dash_id: int = -1
var _dash_plate: int = -1              ## the plate in the way of the current dash, -1 = none
var _dash_misses: bool = false
var _dash_entry: Vector3 = Vector3.ZERO


func _ready() -> void:
	super._ready()
	# Dashes find the plates and the core by distance, so no physics is needed.
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	freeze = true
	collision_layer = 0
	collision_mask = 0
	_close_plates(false)


func _build_visual() -> void:
	var parts := ShipMeshes.build_furnace(_visual, RING, PLATES, PLATE_HALF)
	_hull_material = parts.hull_mat
	_core_mat = parts.core_mat
	_core_mesh = parts.core
	_fan = parts.fan
	_armor = parts.armor
	_plates.assign(parts.plates)
	_plate_mats.assign(parts.plate_mats)
	for i in PLATES:
		var jet := Node3D.new()
		_armor.add_child(jet)
		jet.rotation.y = -_gap_offset(i)
		for k in 2:
			var mi := MeshInstance3D.new()
			var cone := CylinderMesh.new()
			cone.bottom_radius = 0.35
			cone.top_radius = JET_WIDTH * (1.15 - 0.5 * k)
			cone.height = JET_LENGTH - RING + 1.5
			cone.radial_segments = 10
			mi.mesh = cone
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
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


# --- What the player and HUD ask ----------------------------------------------------

func is_huge() -> bool:
	return true


func hit_radius() -> float:
	return RING


func plates_left() -> int:
	var n := 0
	for hp in _plate_hp:
		if hp > 0.0:
			n += 1
	return n


## Direction of angle `a` around the core.
static func _ray(a: float) -> Vector3:
	return Vector3(cos(a), 0.0, sin(a))


func _plate_offset(i: int) -> float:
	return TAU * float(i) / float(PLATES)


func _gap_offset(i: int) -> float:
	return TAU * (float(i) + 0.5) / float(PLATES)


## World direction out of gap `i`.
func gap_dir(i: int) -> Vector3:
	return _ray(_turn + _gap_offset(i))


## The whole plate covering direction `dir` from the core, or -1.
func plate_at(dir: Vector3) -> int:
	var a := atan2(dir.z, dir.x)
	for i in PLATES:
		if _plate_hp[i] > 0.0 and absf(angle_difference(_turn + _plate_offset(i), a)) < PLATE_HALF:
			return i
	return -1


## Works out once per dash what stands in its way.
func _read_dash(player: Player) -> void:
	if int(player.stats.dashes) == _dash_id:
		return
	_dash_id = int(player.stats.dashes)
	var rel := player.global_position - global_position
	rel.y = 0.0
	var dir: Vector3 = player._dash_dir
	var along := rel.dot(dir)
	var side := (rel - dir * along).length()
	_dash_misses = side > RING + 1.3
	_dash_plate = -1
	if rel.length() < RING - 0.4 or _dash_misses:
		return
	# Where the dash meets the ring (or passes it closest, for a graze).
	var entry := rel - dir * (along + sqrt(maxf(RING * RING - side * side, 0.0)))
	_dash_entry = entry.limit_length(RING)
	_dash_plate = plate_at(entry)


func exposed_points() -> Array[int]:
	if is_dead or state == State.ARRIVE or state == State.DYING:
		return []
	var player := Game.player as Player
	if is_instance_valid(player) and player.is_dashing:
		_read_dash(player)
		if _dash_misses:
			return []
		return [_dash_plate] if _dash_plate >= 0 and _plate_hp[_dash_plate] > 0.0 else [CORE]
	return burnable_points()


func burnable_points() -> Array[int]:
	if is_dead or state == State.ARRIVE or state == State.DYING:
		return []
	var out: Array[int] = [CORE]
	for i in PLATES:
		if _plate_hp[i] > 0.0:
			out.append(i)
	return out


func point_position(i: int) -> Vector3:
	var at := Vector3(global_position.x, 0.0, global_position.z)
	if i == CORE:
		return at
	var player := Game.player as Player
	if i == _dash_plate and is_instance_valid(player) and player.is_dashing:
		return at + _dash_entry
	return at + _ray(_turn + _plate_offset(i)) * RING


func point_radius(i: int) -> float:
	return 1.2 if i == CORE else 0.5


func dash_bonus() -> float:
	if state == State.OPEN:
		return open_multiplier
	return inhale_multiplier if state == State.INHALE else 1.0


func point_bonus(i: int) -> float:
	return dash_bonus() if i == CORE else 1.0


func status_text() -> String:
	match state:
		State.DYING:
			return "BURNT OUT"
		State.OPEN:
			return "WIDE OPEN  ·  HIT THE CORE"
		State.STOKE, State.FLARE:
			return "FIRE FROM THE GAPS"
		State.INHALE:
			return "IT BREATHES IN  ·  DASH THE CORE"
	return "DASH IN THROUGH A GAP  ·  PLATES: %d" % plates_left()


func _current_look() -> StringName:
	if state == State.OPEN:
		return &"overheated"
	if state == State.STOKE or state == State.INHALE:
		return &"stoked"
	return super._current_look()


# --- Damage --------------------------------------------------------------------------

func hit_point(i: int, amount: float) -> bool:
	if is_dead or state == State.ARRIVE or state == State.DYING:
		return false
	if i == CORE:
		_flash()
		return _lose(amount)
	if _plate_hp[i] <= 0.0:
		return false
	_plate_hp[i] -= amount
	_show_plate(i)
	if _plate_hp[i] > 0.0:
		return false
	_break_plate(i)
	return true


func _show_plate(i: int) -> void:
	var left := clampf(_plate_hp[i] / plate_health, 0.0, 1.0)
	_plate_mats[i].albedo_color = Color(0.72, 0.68, 0.66).lerp(Color(1.6, 0.5, 0.15), 1.0 - left)


func _break_plate(i: int) -> void:
	_plate_hp[i] = 0.0
	_plates[i].visible = false
	var at := point_position(i)
	Fx.burst(self, at, Color(1.0, 0.65, 0.3), 30, 16.0, 0.3)
	Fx.ring(self, at, Color(1.0, 0.65, 0.35), 5.0, 0.35)
	Fx.flash(self, at, FIRE, 7.0, 12.0, 0.4)
	Fx.warp(at, 7.0, 1.6, 0.4)
	Game.shake(0.55)
	Game.hitstop(0.07)
	var player := Game.player as Player
	if is_instance_valid(player):
		player.refund_dash(0.5)
	if plates_left() == 0:
		_open_up()
	status_changed.emit()


func _lose(amount: float) -> bool:
	health = maxf(health - amount, 0.0)
	status_changed.emit()
	if health <= 0.0:
		_burn_out()
		return true
	return false


func burn_point(i: int, amount: float) -> void:
	if i == CORE:
		if plates_left() < PLATES:
			_lose(shown_damage(amount))
	elif _plate_hp[i] > 0.0:
		_break_plate(i)


func take_ram(damage: float, _knockback: Vector3, cause: StringName = &"ram") -> bool:
	return take_damage(damage, cause)


func take_damage(amount: float, _cause: StringName = &"damage") -> bool:
	if amount <= 0.0 or is_dead or state == State.ARRIVE or state == State.DYING:
		return false
	_flash()
	return _lose(shown_damage(amount))


func shown_damage(amount: float) -> float:
	return amount * other_damage_multiplier


# --- Behaviour --------------------------------------------------------------------------

func _enter(next: State, duration: float) -> void:
	state = next
	_state_left = duration
	status_changed.emit()


func _ai(delta: float) -> void:
	if state == State.DYING:
		return
	_age += delta
	_state_left -= delta
	_touch_wait -= delta
	var want_spin := (0.45 + 0.12 * phase) * (1.55 if state == State.FLARE else (0.35 if state == State.STOKE else 1.0))
	_spin = move_toward(_spin, want_spin * _spin_sign, 2.5 * delta)
	_turn = wrapf(_turn + _spin * delta, -PI, PI)
	# The node's basis stays put; only the ring turns. A turn by `a` in _ray() is -a around Y.
	global_rotation = Vector3.ZERO
	_armor.rotation.y = -_turn
	var player := Game.player as Player
	if not is_instance_valid(player) or player.is_dead:
		_show_jets(0.0)
		return
	var to := player.global_position - global_position
	to.y = 0.0
	match state:
		State.ARRIVE:
			if _state_left <= 0.0:
				_enter(State.DRIFT, 2.0)
		State.DRIFT:
			var speed := drift_speed * (1.0 + 0.2 * phase) * smoothstep(3.5, 8.0, to.length())
			var next := global_position + to.normalized() * speed * delta
			global_position = next.limit_length(Game.ARENA_RADIUS - 7.0)
			if _state_left <= 0.0 and not _next_phase_due():
				_attack(player)
		State.STOKE:
			if _state_left <= 0.0:
				_enter(State.FLARE, 1.7 + 0.25 * phase)
				Game.shake(0.3)
				for i in PLATES:
					Fx.flash(self, global_position + gap_dir(i) * 6.0, FIRE, 6.0, 11.0, 0.5)
		State.FLARE:
			_burn_with_jets(player)
			if _state_left <= 0.0:
				_spin_sign = -_spin_sign
				_enter(State.DRIFT, 2.6 - 0.25 * phase)
		State.ERUPT:
			if _state_left <= 0.0:
				_enter(State.DRIFT, 2.0 - 0.2 * phase)
		State.INHALE:
			_inhale(delta, player, to)
		State.OPEN:
			if _state_left <= 0.0:
				_close_plates(true)
	_show_jets(_jet_amount())
	_touch(player, to)


func _attack(player: Player) -> void:
	_attacks += 1
	match _attacks % (3 if phase >= 2 else 2):
		1:
			_enter(State.STOKE, 0.95)
			Fx.warp(global_position, 8.0, -1.0, 0.8)
		0:
			_start_eruption(player)
		_:
			_enter(State.INHALE, 1.7)


func _jet_amount() -> float:
	if state == State.STOKE:
		return 0.12
	if state == State.FLARE:
		return minf(1.0, _state_left / 0.25)
	return 0.0


func _show_jets(amount: float) -> void:
	for i in _jets.size():
		_jets[i].visible = amount > 0.0
		if amount > 0.0:
			var flicker := 1.0 + 0.12 * sin(_age * 37.0 + i * 2.0)
			_jets[i].scale = Vector3(1.0, maxf(amount * flicker, 0.05), maxf(amount * flicker, 0.05))
	for k in _jet_mats.size():
		_jet_mats[k].albedo_color = Color(1.9, 0.6, 0.14, 0.5) if k % 2 == 0 else Color(2.6, 1.7, 0.7, 0.75)


func _burn_with_jets(player: Player) -> void:
	if player.is_invulnerable() or _jet_amount() < 0.6:
		return
	var rel := player.global_position - global_position
	rel.y = 0.0
	for i in PLATES:
		var d := gap_dir(i)
		var along := rel.dot(d)
		var off := rel - d * along
		if along > 0.5 and along < JET_LENGTH + 0.4 and off.length() < JET_WIDTH * (0.35 + 0.65 * along / JET_LENGTH) + 0.7:
			player.take_damage(jet_damage, player.global_position)
			# Pushed on ahead of the fire, not back into it.
			player.apply_push(Vector3(-d.z, 0.0, d.x) * signf(_spin) * 9.0 + d * 5.0)
			return


func _start_eruption(player: Player) -> void:
	_enter(State.ERUPT, 1.5)
	Game.shake(0.3)
	Fx.ring(self, global_position, FIRE, 9.0, 0.5)
	Fx.warp(global_position, 14.0, 1.6, 0.7)
	for n in get_tree().get_nodes_in_group("vents"):
		(n as FireVent).stoke()
	var lead := player.global_position + player.velocity.limit_length(13.0) * 0.6
	for i in 1 + phase:
		var a := randf() * TAU
		_crack(lead if i == 0 else player.global_position + _ray(a) * randf_range(3.5, 7.0), 1.05 + 0.12 * i)


## A crack in the ground: marked, then it erupts once.
func _crack(at: Vector3, wait: float) -> void:
	at.y = 0.0
	at = at.limit_length(Game.ARENA_RADIUS - 1.0)
	pending_zones.append(at)
	Fx.danger_zone(self, at, 2.5, wait)
	await get_tree().create_timer(wait, false).timeout
	pending_zones.erase(at)
	if is_dead or state == State.DYING:
		return
	Fx.burst(self, at, Color(1.0, 0.6, 0.2), 24, 15.0, 0.26)
	Fx.ring(self, at, FIRE, 3.2, 0.3)
	Fx.flash(self, at, FIRE, 6.0, 10.0, 0.4)
	Game.shake(0.2)
	var player := Game.player as Player
	if is_instance_valid(player) and not player.is_dead and Vector2(player.global_position.x - at.x, player.global_position.z - at.z).length() < 2.9:
		player.take_damage(crack_damage, player.global_position)


func _inhale(delta: float, player: Player, to: Vector3) -> void:
	if not player.is_dashing and to.length() > RING + 1.5:
		player.velocity -= to.normalized() * 34.0 * smoothstep(20.0, 6.0, to.length()) * delta
	_suck_wait -= delta
	if _suck_wait <= 0.0:
		_suck_wait = 0.28
		Fx.warp(global_position, 11.0, -1.3, 0.35)
		Fx.flash(self, global_position, FIRE, 3.0, 9.0, 0.3)
	if _state_left > 0.0:
		return
	Fx.shockwave(self, global_position, 8.0, 14.0, self)
	Fx.ring(self, global_position, FIRE, 8.0, 0.4)
	Fx.burst(self, global_position, Color(1.0, 0.6, 0.25), 40, 19.0, 0.3)
	Fx.flash(self, global_position, FIRE, 9.0, 16.0, 0.5)
	Game.shake(0.6)
	if to.length() < 8.0 and not player.is_invulnerable():
		player.take_damage(blast_damage, player.global_position)
		player.apply_push(to.normalized() * 22.0)
	_enter(State.DRIFT, 2.0)


func _open_up() -> void:
	if state == State.DYING or state == State.OPEN:
		return
	_enter(State.OPEN, open_time)
	announced.emit("ARMOR GONE: HIT THE CORE")
	Fx.flash(self, global_position, FIRE, 9.0, 16.0, 0.6)
	Fx.warp(global_position, 12.0, 2.0, 0.6)


## New plates slide in. In the middle of the fight they push the player off.
func _close_plates(push: bool) -> void:
	for i in PLATES:
		_plate_hp[i] = plate_health
		_show_plate(i)
		_plates[i].visible = true
		_plates[i].scale = Vector3.ONE * 0.2
		_plates[i].create_tween().tween_property(_plates[i], "scale", Vector3.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if not push:
		return
	Fx.ring(self, global_position, FIRE, 7.0, 0.4)
	Fx.flash(self, global_position, FIRE, 5.0, 12.0, 0.4)
	Game.shake(0.3)
	var player := Game.player as Player
	if is_instance_valid(player):
		var off := player.global_position - global_position
		off.y = 0.0
		if off.length() < 7.0:
			player.apply_push(off.normalized() * 16.0)
	_enter(State.DRIFT, 1.8)
	_next_phase_due()


## At 66% and 33%. Returns true if it just changed.
func _next_phase_due() -> bool:
	var due := 3 if health <= max_health * 0.33 else (2 if health <= max_health * 0.66 else 1)
	if due <= phase:
		return false
	phase = due
	_attacks = 1 if phase == 2 else 0   # in phase 2 the new attack comes first
	announced.emit("IT BREATHES IN: STRIKE BEFORE THE BLAST" if phase == 2 else "OVERSTOKED: FASTER, MORE FIRE")
	Fx.ring(self, global_position, FIRE, 9.0, 0.5)
	Fx.warp(global_position, 12.0, 1.8, 0.6)
	Game.shake(0.5)
	_enter(State.DRIFT, 1.2)
	return true


## The hull is solid and hot. A dash that ends inside only gets pushed out.
func _touch(player: Player, to: Vector3) -> void:
	if player.is_dashing:
		_touch_wait = 0.55
		return
	var reach := (RING if plates_left() > 0 else 1.7) + 1.3
	if to.length() > reach or state == State.ARRIVE:
		return
	var out := to.normalized() if to.length() > 0.2 else Vector3.BACK
	player.velocity += out * 1.6
	if _touch_wait <= 0.0 and not player.is_invulnerable():
		_touch_wait = 0.9
		player.take_damage(touch_damage, player.global_position)
		player.apply_push(out * 15.0)


func _process(delta: float) -> void:
	var heat := 1.5 + 0.25 * sin(_age * 3.0)
	if state == State.OPEN:
		heat = 2.6 + 0.5 * sin(_age * 16.0)
	elif state == State.STOKE or state == State.INHALE:
		heat = 2.3 + 0.4 * sin(_age * 24.0)
	_core_mat.albedo_color = Color(1.0, 0.5, 0.18) * heat
	_core_mesh.scale = Vector3.ONE * (1.0 + 0.05 * sin(_age * 5.0) + (0.12 if state == State.OPEN else 0.0))
	_fan.rotate_y(delta * (9.0 if state == State.INHALE else 2.0))


func _burn_out() -> void:
	if state == State.DYING:
		return
	_enter(State.DYING, 0.0)
	_show_jets(0.0)
	Game.slowmo(1.2)
	for i in PLATES:
		await get_tree().create_timer(0.35, false).timeout
		var at := global_position + _ray(randf() * TAU) * 1.8
		_plates[i].visible = false
		Fx.burst(self, at, Color(1.0, 0.7, 0.35), 40, 18.0, 0.3)
		Fx.ring(self, at, FIRE, 8.0, 0.45)
		Fx.flash(self, at, FIRE, 8.0, 16.0, 0.6)
		Game.shake(0.7)
	is_dead = true
	Fx.shockwave(self, global_position, 14.0, 20.0, self)
	Fx.burst(self, global_position, Color(1.0, 0.85, 0.6), 80, 24.0, 0.36)
	Fx.warp(global_position, 18.0, 2.4, 0.8)
	Game.report_kill(self, &"boss")
	died.emit(self)
	Game.shake(1.0)
	queue_free()
