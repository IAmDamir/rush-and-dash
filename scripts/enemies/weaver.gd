class_name Weaver
extends Boss
## Last boss: three ships strung together with burning beams, sharing one hull bar.
##  - WEAVE: the triangle drifts after the player and turns. A ship joined to a beam cannot be
##    hurt, so dashing across the beams to cut them comes first. Each cut makes it turn faster
##    and gives back part of the dash charge. A ship that has been hit once is sealed again
##    until the next time its beams are cut: no free damage. Loose ships shoot back.
##  - TIGHTEN: the triangle closes in on the player. The way out is a dash through a beam,
##    which is also how the links get cut.
##  - THREADS (from 66%): beams are strung across the whole arena, after a clear warning.
##  - ROW: all three links cut. The ships line up to reconnect, close enough for one dash to
##    hit all three; doing that doubles the damage, and they reconnect at once.
## This node itself sits on the ship nearest to the player, so weapons that aim at "the
## enemy" aim at a real ship. The ships are drawn and moved on their own.

const BULLET_SCENE: PackedScene = preload("res://scenes/enemies/enemy_bullet.tscn")
const SHIPS := 3
const THREAD := Color(1.0, 0.3, 0.42)
const HULL_COLOR := Color(0.86, 0.8, 0.7)
const ROW_SPACING := 2.4     ## the whole row fits in the bright part of a starting dash
const WIDE := 8.8
const TIGHT := 2.6

enum State { ARRIVE, WEAVE, TIGHTEN, THREADS, ROW, DYING }

@export var beam_damage: float = 16.0
@export var thread_damage: float = 17.0
@export var bullet_damage: float = 8.0
@export var touch_damage: float = 8.0
@export var follow_speed: float = 6.0
@export var ship_speed: float = 17.0
@export var relink_time: float = 8.0          ## a cut link comes back after this long
@export var cut_refund: float = 0.4           ## dash charge for each link cut
@export var row_time: float = 4.2
@export var row_multiplier: float = 1.25
@export var all_three_bonus: float = 1.0     ## extra share of the damage when one dash hits all
@export var other_damage_multiplier: float = 0.6
@export var fire_interval: float = 1.2

var state: State = State.ARRIVE
var phase: int = 1
var ships: Array[Node3D] = []
var links: Array[EnergyBeam] = []             ## link i joins ship i and ship (i + 1) % 3
var row_axis: Vector3 = Vector3.RIGHT
var row_center: Vector3 = Vector3.ZERO

var _pos: Array[Vector3] = []
var _spent: Array[bool] = [false, false, false]   ## hit since its beams were cut
var _relink: Array[float] = [0.0, 0.0, 0.0]   ## seconds until a cut link is back (0 = linked)
var _threads: Array[EnergyBeam] = []
var _center: Vector3 = Vector3.ZERO
var _angle: float = 0.0
var _radius: float = 3.0
var _spin: float = 1.0
var _state_left: float = 1.2
var _attacks: int = 0
var _fire_wait: float = 2.0
var _fire_ship: int = 0
var _touch_wait: float = 0.0
var _player_prev: Vector3 = Vector3.INF
var _dash_id: int = -1                        ## the dash whose hits are being counted
var _dash_hits: int = 0
var _dash_damage: float = 0.0
var _age: float = 0.0
var _hulls: Array[StandardMaterial3D] = []
var _cores: Array[StandardMaterial3D] = []
var _rings: Array[MeshInstance3D] = []
var _hoops: Array[Node3D] = []
var _guide: MeshInstance3D
var _guide_mat: StandardMaterial3D


func _ready() -> void:
	super._ready()
	# Dashes find the ships by distance (see exposed_points), so no physics is needed.
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	freeze = true
	collision_layer = 0
	collision_mask = 0


func _build_visual() -> void:
	for i in SHIPS:
		var holder := Node3D.new()
		holder.top_level = true
		add_child(holder)
		var parts := ShipMeshes.build_spindle(holder, 3.6, 1.5, HULL_COLOR, THREAD)
		_hulls.append(parts.hull_mat)
		_cores.append(parts.core_mat)
		_hoops.append(parts.hoop)
		ships.append(holder)
		_pos.append(Vector3.ZERO)
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 1.02
		torus.outer_radius = 1.16
		torus.rings = 26
		torus.ring_segments = 4
		ring.mesh = torus
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.no_depth_test = true
		mat.albedo_color = Color(0.8, 2.2, 2.4, 0.9)
		ring.material_override = mat
		ring.position.y = 1.2
		ring.visible = false
		holder.add_child(ring)
		_rings.append(ring)
	for i in SHIPS:
		var link := EnergyBeam.new()
		link.color = THREAD
		add_child(link)
		links.append(link)
		var thread := EnergyBeam.new()
		thread.color = THREAD
		add_child(thread)
		_threads.append(thread)
	# A faint line through the row shows where to dash from.
	_guide = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.12, 0.02, 1.0)
	_guide.mesh = bm
	_guide_mat = StandardMaterial3D.new()
	_guide_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_guide_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_guide.material_override = _guide_mat
	_guide.top_level = true
	_guide.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_guide.visible = false
	add_child(_guide)


# --- What the player and HUD ask ----------------------------------------------------

func is_huge() -> bool:
	return true


func hit_radius() -> float:
	return 1.4


func exposed_points() -> Array[int]:
	var out: Array[int] = []
	if is_dead or state == State.ARRIVE or state == State.DYING:
		return out
	for i in SHIPS:
		if is_free(i):
			out.append(i)
	return out


## No beam holds ship `i`, and it was not hit yet.
func is_free(i: int) -> bool:
	return not _spent[i] and (state == State.ROW or (_relink[i] > 0.0 and _relink[(i + SHIPS - 1) % SHIPS] > 0.0))


func point_position(i: int) -> Vector3:
	return _pos[i]


func point_radius(_i: int) -> float:
	return 0.7


func links_left() -> int:
	var n := 0
	for r in _relink:
		if r <= 0.0:
			n += 1
	return n


func dash_bonus() -> float:
	if state == State.ROW:
		return row_multiplier
	return 1.0


func status_text() -> String:
	match state:
		State.DYING:
			return "UNSTRUNG"
		State.ROW:
			return "LINKS CUT  ·  HIT ALL THREE IN ONE DASH"
		State.TIGHTEN:
			return "IT TIGHTENS  ·  DASH OUT THROUGH A BEAM"
	if not exposed_points().is_empty():
		return "A SHIP IS LOOSE  ·  HIT IT, OR CUT THE LAST BEAM"
	return "DASH ACROSS THE BEAMS  ·  LINKS LEFT: %d" % links_left()


# --- Damage --------------------------------------------------------------------------

## The player's dash cut through ship `i`.
func hit_point(i: int, amount: float) -> bool:
	if not i in exposed_points():
		return false
	var player := Game.player as Player
	if is_instance_valid(player) and int(player.stats.dashes) != _dash_id:
		_dash_id = int(player.stats.dashes)
		_dash_hits = 0
		_dash_damage = 0.0
	_dash_hits += 1
	_dash_damage += amount
	_flash_ship(i)
	_seal(i)
	if state == State.ROW and _dash_hits == SHIPS:
		var extra := _dash_damage * all_three_bonus
		amount += extra
		Fx.number(self, row_center + Vector3(0.0, 0.0, -2.6), extra, Color(1.0, 0.85, 0.3), true)
		Fx.ring(self, row_center, Color(1.0, 0.9, 0.6), 8.0, 0.4)
		Fx.flash(self, row_center, Color(1.0, 0.8, 0.6), 8.0, 15.0, 0.4)
		Game.shake(0.6)
		Game.hitstop(0.09)
		announced.emit("ALL THREE: +%d%% DAMAGE" % roundi(all_three_bonus * 100.0))
	return _lose(amount)


## One hit for each cut: the ship closes up until its beams are cut again.
func _seal(i: int) -> void:
	_spent[i] = true
	Fx.ring(self, _pos[i], THREAD, 2.6, 0.3)
	if state == State.ROW and not false in _spent:
		_state_left = minf(_state_left, 0.45)


func _lose(amount: float) -> bool:
	health = maxf(health - amount, 0.0)
	status_changed.emit()
	if health <= 0.0:
		_come_apart()
		return true
	return false


func take_ram(damage: float, _knockback: Vector3, cause: StringName = &"ram") -> bool:
	return take_damage(damage, cause)


func take_damage(amount: float, _cause: StringName = &"damage") -> bool:
	if amount <= 0.0 or is_dead or state == State.ARRIVE or state == State.DYING:
		return false
	_flash_ship(_nearest_ship())
	return _lose(shown_damage(amount))


func shown_damage(amount: float) -> float:
	return amount * other_damage_multiplier * (1.0 if state == State.ROW else (0.5 if not exposed_points().is_empty() else 0.15))


func _flash_ship(i: int) -> void:
	var m := _hulls[i]
	m.emission_enabled = true
	m.emission = Color.WHITE
	m.emission_energy_multiplier = 3.0
	create_tween().tween_property(m, "emission_energy_multiplier", 0.0, 0.16)


func _nearest_ship() -> int:
	var player := Game.player as Player
	var best := 0
	if is_instance_valid(player):
		for i in SHIPS:
			if _pos[i].distance_squared_to(player.global_position) < _pos[best].distance_squared_to(player.global_position):
				best = i
	return best


# --- Behaviour --------------------------------------------------------------------------

func _ai(delta: float) -> void:
	if state == State.DYING:
		return
	_age += delta
	if _center == Vector3.ZERO and _radius == 3.0 and state == State.ARRIVE and _age <= delta * 1.5:
		_center = Vector3(global_position.x, 0.0, global_position.z)
		for i in SHIPS:
			_pos[i] = _center
			ships[i].global_position = _center
			ships[i].reset_physics_interpolation()
	var player := Game.player as Player
	if not is_instance_valid(player) or player.is_dead:
		_calm_threads()
		_place(delta)
		return
	_state_left -= delta
	_touch_wait -= delta
	_check_cuts(player)
	_update_links(delta)
	match state:
		State.ARRIVE:
			_radius = lerpf(_radius, WIDE, 1.0 - exp(-3.0 * delta))
			_angle += 2.2 * delta
			if _state_left <= 0.0:
				for i in SHIPS:
					_relink[i] = 0.0
				_enter(State.WEAVE, 3.0)
		State.WEAVE:
			_weave(delta, player)
		State.TIGHTEN:
			_tighten(delta)
		State.THREADS:
			_run_threads(player)
		State.ROW:
			row_axis = row_axis.rotated(Vector3.UP, (0.02 + 0.13 * phase) * _spin * delta)
			if _state_left <= 0.0:
				_reconnect(player)
			else:
				_shoot_back(delta, player)
	_place(delta)
	_hurt_player(player)
	global_position = _pos[_nearest_ship()]


func _enter(next: State, duration: float) -> void:
	state = next
	_state_left = duration
	status_changed.emit()


func _weave(delta: float, player: Player) -> void:
	var to := player.global_position - _center
	to.y = 0.0
	_center += to.limit_length(1.0) * follow_speed * (1.0 + 0.15 * phase) * delta
	_center = _center.limit_length(Game.ARENA_RADIUS - 8.0)
	_angle += (0.35 + 0.12 * phase) * (1.0 + 0.4 * float(SHIPS - links_left())) * _spin * delta
	_radius = move_toward(_radius, WIDE, 7.0 * delta)
	_fire_wait -= delta
	if _fire_wait <= 0.0:
		_fire_wait = fire_interval * (1.0 - 0.12 * phase)
		_fire_ship = (_fire_ship + 1) % SHIPS
		var from := _pos[_fire_ship]
		var aim := player.global_position - from
		for k in 3:
			_fire_bullet(from, aim.rotated(Vector3.UP, deg_to_rad(-14.0 + 14.0 * k)))
	if _state_left > 0.0:
		return
	if _next_phase_due():
		return
	_attacks += 1
	if phase >= 2 and _attacks % 2 == 0:
		_start_threads(player)
	else:
		_enter(State.TIGHTEN, 0.8 + 1.5)
		Fx.ring(self, _center, THREAD, WIDE, 0.6)


## In the row, the ships that have not been hit yet take turns firing at the player.
func _shoot_back(delta: float, player: Player) -> void:
	_fire_wait -= delta
	if _fire_wait > 0.0 or not false in _spent:
		return
	_fire_wait = 0.78 - 0.08 * phase
	for k in SHIPS:
		_fire_ship = (_fire_ship + 1) % SHIPS
		if not _spent[_fire_ship]:
			break
	var aim := player.global_position + player.velocity.limit_length(13.0) * 0.25 - _pos[_fire_ship]
	for side: float in [-7.0, 7.0]:
		_fire_bullet(_pos[_fire_ship], aim.rotated(Vector3.UP, deg_to_rad(side)))


## 0.8 s of warning (the beams swell and the ships stop), then the triangle closes.
func _tighten(delta: float) -> void:
	if _state_left > 1.5:
		_angle += 0.15 * _spin * delta
		return
	_radius = move_toward(_radius, TIGHT, (WIDE - TIGHT) / 1.2 * delta)
	_angle += 1.3 * _spin * delta
	if _state_left <= 0.0:
		_spin = -_spin
		_enter(State.WEAVE, 3.6 - 0.4 * phase)


func _start_threads(player: Player) -> void:
	_enter(State.THREADS, 1.0 + 0.55)
	var lead := player.global_position + player.velocity.limit_length(13.0) * 0.45
	for i in SHIPS:
		if i >= phase:
			break
		# The first goes where the player is heading, the others beside it.
		var through := lead if i == 0 else player.global_position + Vector3(randf_range(-6.0, 6.0), 0.0, randf_range(-6.0, 6.0))
		var dir := through - _pos[i]
		dir.y = 0.0
		dir = dir.normalized() if dir.length() > 0.5 else Vector3.RIGHT
		var half := Game.ARENA_RADIUS * 2.0
		_threads[i].set_ends(_clip(_pos[i], -dir * half), _clip(_pos[i], dir * half))
		_threads[i].mode = EnergyBeam.Mode.WARN


## Where a line from inside the arena reaches its edge.
func _clip(from: Vector3, step: Vector3) -> Vector3:
	var d := step.normalized()
	var p := Vector3(from.x, 0.0, from.z)
	var along := p.dot(d)
	var disc := along * along - (p.length_squared() - Game.ARENA_RADIUS * Game.ARENA_RADIUS)
	return p + d * maxf(-along + sqrt(maxf(disc, 0.0)), 0.0)


func _run_threads(player: Player) -> void:
	if _state_left <= 0.55:
		for t in _threads:
			if t.mode == EnergyBeam.Mode.WARN:
				t.mode = EnergyBeam.Mode.ON
				Fx.flash(self, t.closest(player.global_position), THREAD, 4.0, 12.0, 0.3)
				Game.shake(0.2)
			t.burn_player(thread_damage)
	if _state_left <= 0.0:
		_calm_threads()
		_enter(State.WEAVE, 2.8)


func _calm_threads() -> void:
	for t in _threads:
		t.mode = EnergyBeam.Mode.OFF


# --- Links ----------------------------------------------------------------------------------

## A dash (not the thrusters) through a live link cuts it.
func _check_cuts(player: Player) -> void:
	var tip := player.global_position + player.get_forward() * player.hull_length * 0.5
	var from := _player_prev
	_player_prev = player.global_position
	if not player.is_dashing or from == Vector3.INF or state == State.ROW or state == State.ARRIVE:
		return
	for i in SHIPS:
		if _relink[i] <= 0.0 and links[i].crossed_by(from, tip):
			_cut(i, player)
	if links_left() == 0:
		_line_up(player)


func _cut(i: int, player: Player) -> void:
	_relink[i] = relink_time - 0.8 * phase
	links[i].mode = EnergyBeam.Mode.OFF
	player.refund_dash(cut_refund)
	var at := links[i].closest(player.global_position)
	for p: Vector3 in [at, at.lerp(links[i].a, 0.5), at.lerp(links[i].b, 0.5)]:
		Fx.burst(self, p, Color(1.0, 0.6, 0.7), 14, 12.0, 0.16)
	Fx.ring(self, at, THREAD, 4.0, 0.3)
	Fx.flash(self, at, THREAD, 5.0, 10.0, 0.3)
	Game.shake(0.35)
	Game.hitstop(0.05)
	status_changed.emit()


func _update_links(delta: float) -> void:
	for i in SHIPS:
		if _relink[i] > 0.0 and state != State.ROW and state != State.ARRIVE:
			_relink[i] = maxf(_relink[i] - delta, 0.0)
			if _relink[i] <= 0.0:
				_spent[i] = false
				_spent[(i + 1) % SHIPS] = false
				status_changed.emit()
		if state == State.ARRIVE:
			links[i].mode = EnergyBeam.Mode.WARN
		elif state == State.ROW:
			# The row flickers just before it strings itself together again.
			links[i].mode = EnergyBeam.Mode.WARN if i < 2 and _state_left < 1.0 else EnergyBeam.Mode.OFF
		elif _relink[i] <= 0.0:
			links[i].mode = EnergyBeam.Mode.ON
		else:
			links[i].mode = EnergyBeam.Mode.WARN if _relink[i] < 1.2 else EnergyBeam.Mode.OFF
		links[i].power = 1.7 if state == State.TIGHTEN else 1.0


## All links cut: the ships line up, at an angle the player has to fly around to.
func _line_up(player: Player) -> void:
	_calm_threads()
	var to := player.global_position - _center
	to.y = 0.0
	to = to.normalized() if to.length() > 0.5 else Vector3.BACK
	row_axis = to.rotated(Vector3.UP, deg_to_rad(randf_range(30.0, 60.0)) * (1.0 if randf() < 0.5 else -1.0))
	# Room for a run-up at both ends.
	row_center = _center.limit_length(Game.ARENA_RADIUS - 13.0)
	_spent = [false, false, false]
	_fire_wait = 0.7
	_enter(State.ROW, row_time - 0.5 * (phase - 1))
	announced.emit("LINKS CUT: HIT ALL THREE IN ONE DASH")
	Fx.ring(self, row_center, Color(0.6, 1.0, 1.0), 7.0, 0.5)


## Strung together again: pushes the player off and goes on, or moves to its next phase.
func _reconnect(player: Player) -> void:
	for i in SHIPS:
		_relink[i] = 0.0
		_spent[i] = false
	_center = row_center
	_angle = atan2(row_axis.z, row_axis.x)
	_radius = ROW_SPACING
	Fx.ring(self, _center, THREAD, 9.0, 0.45)
	Fx.flash(self, _center, THREAD, 6.0, 14.0, 0.4)
	var off := player.global_position - _center
	off.y = 0.0
	if off.length() < 9.0:
		player.apply_push(off.normalized() * 16.0)
	_enter(State.WEAVE, 2.6)
	_next_phase_due()


## At 66% and 33%. Returns true if it just changed.
func _next_phase_due() -> bool:
	var due := 3 if health <= max_health * 0.33 else (2 if health <= max_health * 0.66 else 1)
	if due <= phase:
		return false
	phase = due
	_attacks = 1   # the new attack comes first
	announced.emit("THREADS: IT STRINGS BEAMS ACROSS THE ARENA" if phase == 2 else "FRAYED: MORE THREADS, FASTER LINKS")
	for i in SHIPS:
		Fx.ring(self, _pos[i], THREAD, 4.0, 0.4)
	Game.shake(0.5)
	_enter(State.WEAVE, 1.6)
	return true


# --- Movement and touch ------------------------------------------------------------------------

func _place(delta: float) -> void:
	for i in SHIPS:
		var want: Vector3
		if state == State.ROW:
			want = row_center + row_axis * ROW_SPACING * float(i - 1)
		else:
			var a := _angle + TAU * float(i) / float(SHIPS)
			want = _center + Vector3(cos(a), 0.0, sin(a)) * _radius
		want = want.limit_length(Game.ARENA_RADIUS - 1.5)
		if state != State.THREADS:   # they hold still while casting
			_pos[i] += (want - _pos[i]).limit_length(ship_speed * delta)
		var ship := ships[i]
		ship.global_position = _pos[i]
		# In the triangle the spindles point outward; in the row they lie side by side.
		var face := Vector3(-row_axis.z, 0.0, row_axis.x) if state == State.ROW else _pos[i] - _center
		if face.length() > 0.1:
			ship.rotation.y = lerp_angle(ship.rotation.y, atan2(-face.x, -face.z), 1.0 - exp(-9.0 * delta))
	for i in SHIPS:
		var from := _pos[i]
		var to := _pos[(i + 1) % SHIPS]
		links[i].set_ends(from, to)


func _hurt_player(player: Player) -> void:
	if state == State.ROW or state == State.ARRIVE:
		return
	for link in links:
		if link.burn_player(beam_damage):
			return
	if _touch_wait > 0.0 or player.is_invulnerable():
		return
	for p in _pos:
		var off := player.global_position - p
		off.y = 0.0
		if off.length() < 1.9:
			_touch_wait = 0.8
			player.take_damage(touch_damage, player.global_position)
			player.apply_push(off.normalized() * 14.0)
			return


func _fire_bullet(from: Vector3, dir: Vector3) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	var bullet: EnemyBullet = BULLET_SCENE.instantiate()
	bullet.velocity = d * 12.0
	bullet.damage = bullet_damage
	get_tree().current_scene.add_child(bullet)
	bullet.global_position = Vector3(from.x, 0.0, from.z) + d * 1.8
	bullet.reset_physics_interpolation()


func _process(delta: float) -> void:
	var drawn: Array[Vector3] = []
	for s in ships:
		drawn.append(s.get_global_transform_interpolated().origin)
	for i in links.size():
		links[i].show_at(drawn[i], drawn[(i + 1) % SHIPS])
	var row := state == State.ROW
	var pulse := 0.5 + 0.5 * sin(_age * 7.0)
	for i in SHIPS:
		_hoops[i].rotate_z(delta * (9.0 if state == State.TIGHTEN else 3.0))
		var open := not state == State.DYING and is_free(i)
		_rings[i].visible = open
		_rings[i].scale = Vector3.ONE * lerpf(0.94, 1.12, pulse)
		var glow := 0.5 if open else (3.4 if state == State.TIGHTEN or state == State.THREADS else 1.7)
		_cores[i].albedo_color = THREAD * glow
	_guide.visible = row
	if row:
		_guide.global_transform = Transform3D(Basis(Vector3.UP, atan2(row_axis.x, row_axis.z)), row_center + Vector3(0.0, -0.4, 0.0)).scaled_local(Vector3(1.0, 1.0, 19.0))
		_guide_mat.albedo_color = Color(0.7, 1.9, 2.1, 0.25 + 0.2 * pulse)


func _come_apart() -> void:
	if state == State.DYING:
		return
	_enter(State.DYING, 0.0)
	_calm_threads()
	for l in links:
		l.mode = EnergyBeam.Mode.OFF
	Game.slowmo(1.2)
	Game.shake(0.7)
	for i in SHIPS:
		await get_tree().create_timer(0.4, false).timeout
		Fx.burst(self, _pos[i], Color(1.0, 0.85, 0.8), 44, 18.0, 0.3)
		Fx.ring(self, _pos[i], THREAD, 8.0, 0.45)
		Fx.flash(self, _pos[i], THREAD, 8.0, 16.0, 0.6)
		Game.shake(0.7)
		ships[i].visible = false
	is_dead = true
	Game.report_kill(self, &"boss")
	died.emit(self)
	Game.shake(1.0)
	queue_free()
