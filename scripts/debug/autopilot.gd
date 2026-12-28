class_name Autopilot
extends Node
## Simple bot that plays the game for automated playtests.
## Run:  godot --path . -- --autopilot [--seconds=40] [--shots=/abs/dir] [--seed=1]
## It hunts the nearest enemy, dashes when lined up, saves screenshots at fixed
## times and prints a JSON summary before quitting.

var player: Player
var duration: float = 40.0
var shot_times: Array[float] = [3.0, 8.0, 15.0, 25.0, 35.0]
var _dense_shots: bool = "--dense-shots" in OS.get_cmdline_user_args()
## Sit still and only record (for testing what enemies and hazards do on their own).
var _passive: bool = "--passive" in OS.get_cmdline_user_args()
var shots_dir: String = ""
var _dash_shots: bool = "--dash-shots" in OS.get_cmdline_user_args()
var _dash_frames: Dictionary = {}
var _dash_count: int = 0
var _dash_tail: int = 0
var _was_dashing: bool = false

var _t: float = 0.0
var _dash_held: bool = false
## Arsenal thruster play is opt-in: the bot does it clumsily, which skews balance runs.
var _plain: bool = not "--thrust-setups" in OS.get_cmdline_user_args()
var _close_in: float = 0.0   ## seconds spent looking for a thrust past the target
var _strafe_sign: float = 1.0
var _next_shot: int = 0
var _min_health: float = INF
var _done: bool = false
var _kills_by_type: Dictionary = {}
var _tethered_time: float = 0.0
var _screen_wait: float = 0.0
var _orb: EncounterOrb
var _orb_wait: float = 0.0
var _orb_wait_shot: bool = false
var _screen_shot_taken: bool = false
var _screens_used: int = 0
## --mirror: take The Mirror instead of a random boss orb.
## --clash: meet its dashes head-on.
var _seek_clash: bool = "--clash" in OS.get_cmdline_user_args()
var _want_mirror: bool = "--mirror" in OS.get_cmdline_user_args()
## --pick=SHOP,ARMOR: take these kinds of stops whenever they are offered.
var _pick_kinds: PackedStringArray = []
var _boss_time: float = 0.0
var _one_sector: bool = "--one-sector" in OS.get_cmdline_user_args()
var _start_sector: int = -1
var _watched: Boss

# Smoothness: frame-to-frame change in the ship's on-screen motion (pixels).
# Even motion gives ~0; uneven steps between physics ticks show up as large values.
var _prev_screen: Vector2 = Vector2.INF
var _prev_step: Vector2 = Vector2.INF
var _jitter_sum: float = 0.0
var _jitter_n: int = 0
var _dash_jitter_sum: float = 0.0
var _dash_jitter_n: int = 0
var _frames: int = 0
# Camera snaps: sudden changes in camera speed (m/s) between rendered frames.
# Uses real frame time, so uneven frame pacing doesn't count, and skips frames where
# the time scale changes (the hitstop freeze is intentional).
var _prev_cam: Vector3 = Vector3.INF
var _prev_cam_vel: Vector3 = Vector3.INF
var _prev_time_scale: float = 1.0
var _last_usec: int = 0
var _cam_snaps: int = 0
var _max_frame_ms: float = 0.0
var _long_frames: int = 0
var _cam_vel_jump_max: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seconds="):
			duration = float(arg.get_slice("=", 1))
		elif arg.begins_with("--shots="):
			shots_dir = arg.get_slice("=", 1)
		elif arg.begins_with("--pick="):
			_pick_kinds = arg.get_slice("=", 1).split(",", false)
		elif arg.begins_with("--seed="):
			seed(int(arg.get_slice("=", 1)))
	if shots_dir != "":
		DirAccess.make_dir_recursive_absolute(shots_dir)
	Game.enemy_killed.connect(_on_kill)


## Boss messages (copied powers, clashes) go to the log.
func watch_boss(boss: Boss) -> void:
	boss.announced.connect(func(text: String) -> void: print("BOSS_SAYS ", text))


func _on_kill(enemy: Node3D, cause: StringName) -> void:
	var e := enemy as Enemy
	var key := "%s/%s" % [e.data.id if e != null and e.data != null else "?", cause]
	_kills_by_type[key] = _kills_by_type.get(key, 0) + 1


func _process(_delta: float) -> void:
	_record_dash()
	if _done or not is_instance_valid(player) or player.is_dead:
		return
	_frames += 1
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var now := Time.get_ticks_usec()
	var dt := float(now - _last_usec) / 1_000_000.0
	_last_usec = now
	if _frames > 30:
		_max_frame_ms = maxf(_max_frame_ms, dt * 1000.0)
		if dt > 0.04:
			_long_frames += 1
	var cam_pos := cam.global_position
	if _prev_cam != Vector3.INF and dt > 0.0005:
		var vel := (cam_pos - _prev_cam) / dt
		if _prev_cam_vel != Vector3.INF and is_equal_approx(Engine.time_scale, _prev_time_scale):
			var jump := (vel - _prev_cam_vel).length()
			_cam_vel_jump_max = maxf(_cam_vel_jump_max, jump)
			if jump > 25.0:
				_cam_snaps += 1
		_prev_cam_vel = vel
	_prev_cam = cam_pos
	_prev_time_scale = Engine.time_scale
	var screen := cam.unproject_position(player.get_global_transform_interpolated().origin)
	if _prev_screen != Vector2.INF:
		var step := screen - _prev_screen
		if _prev_step != Vector2.INF:
			var j := (step - _prev_step).length()
			_jitter_sum += j
			_jitter_n += 1
			if player.is_dashing:
				_dash_jitter_sum += j
				_dash_jitter_n += 1
		_prev_step = step
	_prev_screen = screen


func _physics_process(delta: float) -> void:
	if _done or not is_instance_valid(player):
		return
	_t += delta
	_min_health = minf(_min_health, player.health)
	if player.is_tethered():
		_tethered_time += delta

	if _dash_held:
		Input.action_release("dash")
		_dash_held = false

	if _dense_shots and shot_times.size() < 40:
		shot_times.clear()
		for i in 40:
			shot_times.append(1.0 + i * 1.5)
		_dense_shots = false
	if _next_shot < shot_times.size() and _t >= shot_times[_next_shot]:
		_next_shot += 1
		_screenshot("t%02d" % int(_t))

	var run_over := Game.run != null and Game.run.won and _screen_open()
	# --one-sector: stop once the boss of the starting sector is down (balance tests).
	if _one_sector and Game.run != null:
		if _start_sector < 0:
			_start_sector = Encounters.sector_of(Game.run.stop + 1)
		run_over = run_over or Game.run.stops_cleared >= (_start_sector + 1) * Encounters.STOPS
	if _t >= duration or player.is_dead or run_over:
		_finish()
		return
	if "--show-build" in OS.get_cmdline_user_args() and _t > 2.0 and not Input.is_physical_key_pressed(KEY_TAB):
		_press(KEY_TAB, true)
	if get_tree().paused:
		# A between-fight screen is open: choose like a player would, after a beat.
		for a: String in ["move_up", "move_down", "move_left", "move_right", "boost", "dash"]:
			Input.action_release(a)
		_screen_wait += delta
		if shots_dir != "" and not _screen_shot_taken and _screen_wait > 0.3:
			_screen_shot_taken = true
			_screenshot("screen_%02d" % _screens_used)
			_press.call_deferred(KEY_RIGHT)   # point at a card, so its details show
		if _screen_wait > (0.8 if shots_dir != "" else 0.35):
			_screen_wait = 0.0   # before the await, or the next frame picks a second time
			if shots_dir != "":
				await _screenshot("screen_%02d_details" % _screens_used)
			_screen_shot_taken = false
			for s in get_tree().get_nodes_in_group("run_screens"):
				if (s as RunScreens).is_open:
					_screens_used += 1
					(s as RunScreens).auto_pick()
		return
	if not get_tree().get_nodes_in_group("boss").is_empty():
		_boss_time += delta
	if not _passive:
		_drive()


func _drive() -> void:
	var target := _pick_target()
	for a: String in ["move_up", "move_down", "move_left", "move_right"]:
		Input.action_release(a)
	Input.action_release("boost")
	if target == null:
		player.aim_override = Vector3.ZERO
		_drive_to_orb()
		return
	_orb = null

	var to := target.global_position - player.global_position
	to.y = 0.0
	var dist := to.length()
	var dir := to / maxf(dist, 0.001)
	player.aim_override = target.global_position + target.linear_velocity * 0.12
	var blocked := target.blocks_ram(dir)
	for n in get_tree().get_nodes_in_group("boss"):
		if not (n as Enemy).is_dead and dist > 9.0:
			target = n as Enemy   # drones only when they are close
	if target is Mirror:
		_drive_mirror(target as Mirror)
		return
	if target is Weaver:
		_drive_weaver(target as Weaver)
		return
	if target is Furnace:
		_drive_furnace(target as Furnace)
		return
	if target is Lodestone:
		_drive_lodestone(target as Lodestone)
		return
	if target is Wyrm:
		_drive_wyrm(target as Wyrm)
		return
	if target is Dreadnought:
		_drive_boss(target as Dreadnought)
		return
	if target.is_crippled() and not blocked and dist < 12.0:
		# One bump with the prow finishes it: save the charge.
		_press_move((dir + _hazard_avoidance() * 1.5).normalized())
		return
	if _use_arsenal(target, to, dist, dir, blocked):
		return
	# The full-strength part of the dash path, measured from our center.
	var length := player.predicted_dash_length()
	var tip := player.hull_length * 0.5
	var sweet_near := tip + length * player.dash_ramp_end + 0.5
	var sweet_far := tip + length * player.dash_fade_start - 0.5

	if randf() < 0.01:
		_strafe_sign = -_strafe_sign
	var tangent := Vector3(-dir.z, 0.0, dir.x) * _strafe_sign
	var move: Vector3
	if blocked:
		# Circle around a shielded ship to reach its flank.
		move = (tangent + dir * clampf((dist - 7.0) * 0.2, -1.0, 1.0)).normalized()
		if dist < 11.0 and player.dash_energy >= 1.5 and randf() < 0.04:
			_press_move(tangent)
			Input.action_press("boost")
			return
	elif dist > sweet_far:
		move = dir
	elif dist < sweet_near:
		move = -dir
	else:
		move = tangent
	move = (move + _hazard_avoidance() * 1.5).normalized()
	# Keep away from the edge.
	var flat := Vector3(player.global_position.x, 0.0, player.global_position.z)
	if flat.length() > Game.ARENA_RADIUS - 5.0:
		move = (move - flat.normalized()).normalized()
	_press_move(move)

	var facing := player.get_forward().dot(dir)
	var in_sweet := dist >= sweet_near and dist <= sweet_far
	# A frantic player dashes anyway when the target is close and they're full on charges.
	var impatient := dist < sweet_near and player.dash_energy >= float(player.max_dash_charges) - 0.05
	if not blocked and facing > 0.97 and (in_sweet or impatient) and player.dash_energy >= 1.0 and not player.is_dashing:
		Input.action_press("dash")
		_dash_held = true


## With Arsenal upgrades: thrust past a ship first, then dash it; kick mines that point at one.
## Returns true if it used this frame.
func _use_arsenal(target: Enemy, to: Vector3, dist: float, dir: Vector3, blocked: bool) -> bool:
	if _plain or not player.has_drive(Upgrades.Type.ARSENAL) or player.is_dashing:
		return false
	if player.is_boosting:
		return true   # a dash now would cut the thrust short
	if not blocked and target.is_locked() and player.dash_energy >= 1.0:
		var reach := player.predicted_dash_length() + player.hull_length * 0.5
		if dist < reach and player.get_forward().dot(dir) > 0.97:
			Input.action_press("dash")
			_dash_held = true
		elif dist >= reach:
			_press_move(dir)
		else:
			_press_move((Vector3(-dir.z, 0.0, dir.x) * _strafe_sign + _hazard_avoidance() * 1.5).normalized())
		return true
	# A thrust that slips past: beside the ship, not into it, and beyond it.
	# The pass pays 1/4 charge back, so 0.9 charges still leave a full dash.
	var sets_up := player.has_upgrade(&"target_lock") > 0 or player.mastered(Upgrades.Type.ARSENAL)
	if player.dash_energy < 0.9 or target.is_locked() or target is Drone or blocked or not sets_up:
		_close_in = 0.0
		return false
	_close_in += get_physics_process_delta_time()
	for i in 8:
		var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 8.0)
		var along := to.dot(way)
		var aside := (to - way * along).length() - target.hit_radius()
		if along > 0.8 and along < 5.2 and aside > 1.5 and aside < 3.2:
			_press_move(way)
			Input.action_press("boost")
			_close_in = 0.0
			return true
	if _close_in > 0.8 or dist > 9.0:
		return false   # no way past: dash it the plain way
	_press_move(((dir if dist > 6.2 else -dir if dist < 4.6 else Vector3(-dir.z, 0.0, dir.x) * _strafe_sign) + _hazard_avoidance() * 1.5).normalized())
	return true


## Between stops: pick a random orb and dash through it.
func _drive_to_orb() -> void:
	var ready: Array[EncounterOrb] = []
	for n in get_tree().get_nodes_in_group("encounter_orbs"):
		if (n as EncounterOrb).is_ready():
			ready.append(n)
	if ready.is_empty() or ready.size() < get_tree().get_nodes_in_group("encounter_orbs").size():
		return   # wait until all have appeared
	if not is_instance_valid(_orb) or not _orb in ready:
		_orb = ready[Game.run.rng.randi() % ready.size()]
		# Like a sensible player: badly hurt, take the repair dock (or a shop's hull patch).
		if player.health < player.max_health * 0.5:
			for wanted: int in [Encounters.Kind.SHOP, Encounters.Kind.REPAIR]:
				for o in ready:
					if o.offer.kind == wanted and (wanted == Encounters.Kind.REPAIR or Game.run.scrap >= 30):
						_orb = o
		for o in ready:
			if Encounters.Kind.keys()[o.offer.kind] in _pick_kinds:
				_orb = o
			if _want_mirror and o.offer.kind == Encounters.Kind.MIRROR:
				_orb = o
		_orb_wait = 1.2 if shots_dir != "" else 0.3
		_orb_wait_shot = shots_dir != ""
	player.aim_override = _orb.global_position
	_orb_wait -= get_physics_process_delta_time()
	if _orb_wait_shot and _orb_wait < 0.3:
		_orb_wait_shot = false
		_screenshot("orbs_%02d" % (Game.run.stop + 1))
	if _orb_wait > 0.0:
		return
	var to := _orb.global_position - player.global_position
	to.y = 0.0
	if to.length() < 5.0:
		_press_move(-to.normalized())
	elif to.length() > 11.0:
		_press_move(to.normalized())
	if to.length() >= 4.5 and to.length() < 12.0 and player.get_forward().dot(to.normalized()) > 0.97 and player.dash_energy >= 1.0 and not player.is_dashing:
		Input.action_press("dash")
		_dash_held = true


func _screen_open() -> bool:
	for s in get_tree().get_nodes_in_group("run_screens"):
		if (s as RunScreens).is_open:
			return true
	return false


## Boss: line a weak point up in the sweet zone and dash through it; leave the lane when
## it aims a charge.
func _drive_boss(boss: Dreadnought) -> void:
	var length := player.predicted_dash_length()
	var tip := player.hull_length * 0.5
	var near := tip + length * player.dash_ramp_end
	var far := tip + length * player.dash_fade_start
	var from_boss := player.global_position - boss.global_position
	from_boss.y = 0.0
	var best := -1
	var best_d := INF
	for i in boss.exposed_points():
		var d := boss.point_position(i).distance_to(player.global_position)
		if absf(d - (near + far) * 0.5) < best_d:
			best_d = absf(d - (near + far) * 0.5)
			best = i
	var move := Vector3.ZERO
	if best >= 0:
		var to := boss.point_position(best) - player.global_position
		to.y = 0.0
		player.aim_override = boss.point_position(best)
		var dist := to.length()
		var dir := to.normalized()
		move = dir if dist > far else (-dir if dist < near else Vector3(-dir.z, 0.0, dir.x) * 0.5 * _strafe_sign)
		if dist >= near and dist <= far and player.get_forward().dot(dir) > 0.97 and player.dash_energy >= 1.0 and not player.is_dashing:
			Input.action_press("dash")
			_dash_held = true
	else:
		player.aim_override = boss.global_position
		move = from_boss.normalized() if from_boss.length() < 11.0 else Vector3.ZERO
	if boss.state == Dreadnought.State.AIM or boss.state == Dreadnought.State.CHARGE:
		var f := -boss.global_basis.z
		var off := from_boss - f * from_boss.dot(f)
		if from_boss.dot(f) > 0.0 and off.length() < 7.0:
			move = off.normalized() if off.length() > 0.3 else Vector3(-f.z, 0.0, f.x)
	for z in boss.pending_zones:
		move += _repel(z, 4.0) * 2.0
	move += _hazard_avoidance() * 1.5
	var flat := Vector3(player.global_position.x, 0.0, player.global_position.z)
	if flat.length() > Game.ARENA_RADIUS - 4.0:
		move -= flat.normalized()
	if move.length() > 0.1:
		_press_move(move.normalized())


## The Mirror: stay near its reach, step out of its lane, strike when it is winded.
func _drive_mirror(m: Mirror) -> void:
	if _watched != m:
		_watched = m
		watch_boss(m)
	var length := player.predicted_dash_length()
	var tip := player.hull_length * 0.5
	var near := tip + length * player.dash_ramp_end + 0.4
	var far := tip + length * player.dash_fade_start
	var to := m.global_position - player.global_position
	to.y = 0.0
	var dist := to.length()
	var dir := to / maxf(dist, 0.001)
	player.aim_override = m.global_position + m.linear_velocity * 0.1
	var move := dir if dist > far else (-dir if dist < near else Vector3(-dir.z, 0.0, dir.x) * _strafe_sign)
	if m.state == Mirror.State.AIM or m.state == Mirror.State.DASH:
		var f := -m.global_basis.z
		var off := -to + f * to.dot(f)
		if off.length() < 3.6:
			move = off.normalized() if off.length() > 0.3 else Vector3(-f.z, 0.0, f.x)
			if _seek_clash:
				move = Vector3.ZERO
			elif m.state == Mirror.State.AIM and m._state_left < 0.12 and off.length() < 2.6 and player.dash_energy >= player.boost_cost:
				_press_move(move)
				Input.action_press("boost")
				return
	if _seek_clash and player.dash_energy >= 1.0 and not player.is_dashing and m.state == Mirror.State.AIM and m._state_left < 0.04:
		Input.action_press("dash")
		_dash_held = true
		return
	var open := m.state == Mirror.State.WINDED or m._barrier_up
	var spare := player.dash_energy >= float(player.max_dash_charges) - 0.1 and m.state == Mirror.State.DUEL
	if (open or spare) and dist >= near and dist <= far and player.get_forward().dot(dir) > 0.97 and player.dash_energy >= 1.0 and not player.is_dashing:
		Input.action_press("dash")
		_dash_held = true
	var flat := Vector3(player.global_position.x, 0.0, player.global_position.z)
	if flat.length() > Game.ARENA_RADIUS - 4.0:
		move -= flat.normalized()
	if move.length() > 0.1:
		_press_move(move.normalized())


## The Weaver: cut the nearest link, then fly to the end of the row and dash along it.
func _drive_weaver(w: Weaver) -> void:
	if _watched != w:
		_watched = w
		watch_boss(w)
	var length := player.predicted_dash_length()
	var at := player.global_position
	var can_dash := player.dash_energy >= 1.0 and not player.is_dashing
	var move := Vector3.ZERO
	if w.state == Weaver.State.ROW:
		var side := 1.0 if (at - w.row_center).dot(w.row_axis) > 0.0 else -1.0
		var run_up := player.hull_length * 0.5 + length * (player.dash_ramp_end + player.dash_fade_start) * 0.5
		var spot := w.row_center + w.row_axis * side * run_up
		var rel := at - w.row_center
		rel.y = 0.0
		var off := (rel - w.row_axis * rel.dot(w.row_axis)).length()
		var to_spot := spot - at
		to_spot.y = 0.0
		if to_spot.length() > 0.5:
			move = to_spot.normalized()
		player.aim_override = w.row_center
		if can_dash and off < 0.9 and to_spot.length() < 1.6 and player.get_forward().dot(-w.row_axis * side) > 0.985:
			Input.action_press("dash")
			_dash_held = true
	else:
		var best := Vector3.INF
		for i in w.links.size():
			if w.links[i].mode != EnergyBeam.Mode.ON:
				continue
			var mid := w.links[i].closest(at)
			if best == Vector3.INF or mid.distance_to(at) < best.distance_to(at):
				best = mid
		if best != Vector3.INF and player.dash_energy >= 0.7:
			var to := best - at
			to.y = 0.0
			player.aim_override = best
			move = to.normalized() if to.length() > 5.0 else Vector3.ZERO
			if can_dash and to.length() < 7.0 and player.get_forward().dot(to.normalized()) > 0.95:
				Input.action_press("dash")
				_dash_held = true
		else:
			player.aim_override = w.global_position
			var away := at - w.global_position
			away.y = 0.0
			move = away.normalized() if away.length() < 8.0 else Vector3(-away.z, 0.0, away.x).normalized() * _strafe_sign
	move += _hazard_avoidance() * 1.5
	var flat := Vector3(at.x, 0.0, at.z)
	if flat.length() > Game.ARENA_RADIUS - 4.0:
		move -= flat.normalized()
	if move.length() > 0.1:
		_press_move(move.normalized())


## The Furnace: circle at dash range until a gap comes around, or punch a plate; keep out of
## the lanes the gaps burn.
func _drive_furnace(f: Furnace) -> void:
	if _watched != f:
		_watched = f
		watch_boss(f)
	var length := player.predicted_dash_length()
	var tip := player.hull_length * 0.5
	var near := tip + length * player.dash_ramp_end + 0.4
	var far := tip + length * player.dash_fade_start
	var rel := player.global_position - f.global_position
	rel.y = 0.0
	var dist := rel.length()
	var out := rel / maxf(dist, 0.001)
	player.aim_override = f.global_position
	var move := -out if dist > far - 0.5 else (out if dist < near + 1.5 else Vector3(-out.z, 0.0, out.x) * _strafe_sign * 0.6)
	var jets := f.state == Furnace.State.STOKE or f.state == Furnace.State.FLARE
	if jets:
		for i in Furnace.PLATES:
			var g := f.gap_dir(i)
			var along := rel.dot(g)
			var off := rel - g * along
			if along > 0.0 and off.length() < 3.4:
				# Behind the jet is the safe side: the armor turns away from there.
				var side := Vector3(-g.z, 0.0, g.x) * -signf(f._spin)
				move += side * 2.0 + out * 0.4
	if f.state == Furnace.State.INHALE and f._state_left < 0.6 and dist < 10.0:
		move = out
	for z in f.pending_zones:
		move += _repel(z, 4.2) * 2.5
	move += _hazard_avoidance() * 1.5
	var plate := f.plate_at(rel)
	_close_in = 0.0 if plate < 0 else _close_in + get_physics_process_delta_time()
	if dist >= near and dist <= far and player.get_forward().dot(-out) > 0.975 and player.dash_energy >= 1.0 and not player.is_dashing \
			and (plate < 0 or _close_in > 0.7 or player.dash_energy >= player.max_dash_charges):
		Input.action_press("dash")
		_dash_held = true
	_stay_inside(move)


## The Lodestone: dash rocks that stand between us and it, or the core through a gap; leave the
## lanes of rocks it throws.
func _drive_lodestone(b: Lodestone) -> void:
	if _watched != b:
		_watched = b
		watch_boss(b)
	var length := player.predicted_dash_length()
	var tip := player.hull_length * 0.5
	var near := tip + length * player.dash_ramp_end
	var far := tip + length * player.dash_fade_start + 1.0
	var at := player.global_position
	var to := b.global_position - at
	to.y = 0.0
	var dist := to.length()
	var dir := to / maxf(dist, 0.001)
	player.aim_override = b.global_position
	var ready := player.dash_energy >= 1.0 and not player.is_dashing
	var move := dir if dist > far - 0.5 else (-dir if dist < near + 3.0 else Vector3(-dir.z, 0.0, dir.x) * _strafe_sign * 0.6)
	for n in get_tree().get_nodes_in_group("rocks"):
		var rock := n as FloatingRock
		var rel := rock.global_position - at
		rel.y = 0.0
		if rock.hostile:
			var fly := rock.linear_velocity.normalized()
			var off := -rel - fly * (-rel).dot(fly)
			if rel.dot(fly) < 0.0 and off.length() < 4.0:
				if ready and rel.length() < 8.0 and randf() < 0.5:
					player.aim_override = rock.global_position
					if player.get_forward().dot(rel.normalized()) > 0.96:
						Input.action_press("dash")
						_dash_held = true
				move += (off.normalized() if off.length() > 0.2 else Vector3(-fly.z, 0.0, fly.x)) * 3.0
		elif rel.length() < rock.radius + 3.2:
			move -= rel.normalized() * 1.5
	if ready and dist < far + 1.5 and dist > near and player.get_forward().dot(dir) > 0.975:
		Input.action_press("dash")
		_dash_held = true
	_stay_inside(move)


## The Wyrm: find the dash that cuts through the most cars, leave the lane it marks.
func _drive_wyrm(w: Wyrm) -> void:
	if _watched != w:
		_watched = w
		watch_boss(w)
	var length := player.predicted_dash_length()
	var tip := player.hull_length * 0.5
	var near := tip + length * player.dash_ramp_end
	var far := tip + length * player.dash_fade_start
	var at := player.global_position
	var points := w.exposed_points()
	var best := Vector3.INF
	var best_n := 0.0
	var closest := Vector3.INF
	for i in points:
		var p := w.point_position(i)
		if closest == Vector3.INF or p.distance_to(at) < closest.distance_to(at):
			closest = p
		var to := p - at
		to.y = 0.0
		if to.length() < near or to.length() > far:
			continue
		var head := w.point_position(Wyrm.HEAD) - at
		head.y = 0.0
		var side := (head - to.normalized() * head.dot(to.normalized())).length()
		if head.dot(to) > 0.0 and w.guards_point(Wyrm.HEAD, to.normalized(), side):
			continue   # it bites
		var n := 0.0
		for j in points:
			var r := w.point_position(j) - at
			r.y = 0.0
			var ahead := r.dot(to.normalized())
			if ahead > near and ahead < far and (r - to.normalized() * ahead).length() < 1.7:
				n += 0.5 if j == Wyrm.HEAD and w.cars_left() > 0 else 1.0
		if n > best_n:
			best_n = n
			best = p
	if closest == Vector3.INF:
		player.aim_override = w.global_position
		return
	var gap := at - closest
	gap.y = 0.0
	var move := gap.normalized() if gap.length() < near + 0.5 else (-gap.normalized() if gap.length() > far - 1.0 else Vector3(-gap.z, 0.0, gap.x).normalized() * _strafe_sign * 0.5)
	if w.state == Wyrm.State.AIM or w.state == Wyrm.State.RUN:
		var ahead := (at - w.global_position).dot(w.run_dir)
		var off := at - w.global_position - w.run_dir * ahead
		off.y = 0.0
		if ahead > -2.0 and off.length() < 4.2:
			move = off.normalized() if off.length() > 0.3 else Vector3(-w.run_dir.z, 0.0, w.run_dir.x)
	player.aim_override = best if best != Vector3.INF else closest
	var full := player.dash_energy >= float(player.max_dash_charges) - 0.1
	var good := best_n >= 2.0 or full or w.state in [Wyrm.State.COIL, Wyrm.State.COOL, Wyrm.State.STRETCH]
	if best != Vector3.INF and good and player.get_forward().dot((best - at).normalized()) > 0.97 and player.dash_energy >= 1.0 and not player.is_dashing:
		Input.action_press("dash")
		_dash_held = true
	_stay_inside(move + _hazard_avoidance() * 1.5)


func _stay_inside(move: Vector3) -> void:
	var flat := Vector3(player.global_position.x, 0.0, player.global_position.z)
	if flat.length() > Game.ARENA_RADIUS - 4.0:
		move -= flat.normalized() * 1.5
	if move.length() > 0.1:
		_press_move(move.normalized())


func _hazard_avoidance() -> Vector3:
	var push := Vector3.ZERO
	for n in get_tree().get_nodes_in_group("mines"):
		if (n as Mine).friendly:
			continue
		push += _repel((n as Node3D).global_position, 4.0)
	for n in get_tree().get_nodes_in_group("rocks"):
		push += _repel((n as FloatingRock).global_position, (n as FloatingRock).radius + 2.5)
	for n in get_tree().get_nodes_in_group("storms"):
		for p: Vector3 in (n as StormCell).pending_strikes:
			push += _repel(p, 3.5) * 2.0
	for n in get_tree().get_nodes_in_group("vents"):
		if (n as FireVent).is_dangerous():
			push += _repel((n as FireVent).global_position, FireVent.RADIUS + 2.2) * 2.0
	for n in get_tree().get_nodes_in_group("energy_beams"):
		var beam := n as EnergyBeam
		if beam.mode != EnergyBeam.Mode.OFF:
			push += _repel(beam.closest(player.global_position), 3.4) * 2.0
	return push


func _repel(from: Vector3, reach: float) -> Vector3:
	var d := player.global_position - from
	d.y = 0.0
	var l := d.length()
	if l < 0.01 or l > reach:
		return Vector3.ZERO
	return d / l * (1.0 - l / reach)


func _press_move(v: Vector3) -> void:
	# Full-strength presses only: a keyboard player gets 8 directions, not analog steering.
	if v.x < -0.38: Input.action_press("move_left")
	if v.x > 0.38: Input.action_press("move_right")
	if v.z < -0.38: Input.action_press("move_up")
	if v.z > 0.38: Input.action_press("move_down")


## Nearest enemy, with shielded ships counted as farther away while their shield faces us.
func _pick_target() -> Enemy:
	# Harpooned: the tether ship is the priority (and dashes at it are full power).
	for n in get_tree().get_nodes_in_group("tether_ships"):
		var t := n as Enemy
		if t != null and not t.is_dead and player.is_tethered_to(t):
			return t
	var best: Enemy = null
	var best_score := INF
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or e.is_dead:
			continue
		var to := e.global_position - player.global_position
		to.y = 0.0
		var score := to.length()
		if e.blocks_ram(to.normalized()):
			score += 10.0
		if e.is_crippled():
			score -= 4.0
		if score < best_score:
			best_score = score
			best = e
	return best


## --dash-shots: every frame of the first few dashes. Kept in memory and saved at the end,
## because writing files during the dash would stall it.
func _record_dash() -> void:
	if not _dash_shots or not is_instance_valid(player):
		return
	if player.is_dashing and not _was_dashing:
		_dash_count += 1
		_dash_tail = 12
	_was_dashing = player.is_dashing
	if not player.is_dashing:
		_dash_tail -= 1
	if _dash_count >= 1 and _dash_count <= 3 and _dash_tail > 0:
		var key := "dash%d_%02d" % [_dash_count, _dash_frames.size()]
		await RenderingServer.frame_post_draw
		_dash_frames[key] = get_viewport().get_texture().get_image()


func _press(key: Key, hold: bool = false) -> void:
	await RenderingServer.frame_post_draw
	for down: bool in ([true] if hold else [true, false]):
		var e := InputEventKey.new()
		e.keycode = key
		e.physical_keycode = key
		e.pressed = down
		Input.parse_input_event(e)


func _screenshot(shot_name: String) -> void:
	if shots_dir == "":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(shots_dir.path_join(shot_name + ".png"))


func _finish() -> void:
	_done = true
	await get_tree().create_timer(0.4, true, false, true).timeout
	await _screenshot("end")
	for key: String in _dash_frames:
		(_dash_frames[key] as Image).save_png(shots_dir.path_join(key + ".png"))
	var summary := {
		"seconds": snappedf(_t, 0.1),
		"alive": not player.is_dead,
		"wave": Game.wave,
		"kills": Game.kills,
		"health": snappedf(player.health, 0.1),
		"min_health": snappedf(_min_health, 0.1),
		"stats": player.stats,
		"fps": snappedf(_frames / maxf(_t, 0.001), 0.1),
		"screen_jitter_px": snappedf(_jitter_sum / maxi(_jitter_n, 1), 0.01),
		"dash_screen_jitter_px": snappedf(_dash_jitter_sum / maxi(_dash_jitter_n, 1), 0.01),
		"by_type": _kills_by_type,
		"mine_blasts": Mine.blasts,
		"full_hit_rate": snappedf(float(player.stats.full_hits) / maxf(float(player.stats.prow_hits), 1.0), 0.01),
		"tethered_s": snappedf(_tethered_time, 0.1),
		"cam_snaps": _cam_snaps,
		"max_frame_ms": snappedf(_max_frame_ms, 0.1),
		"frames_over_40ms": _long_frames,
		"cam_speed_jump_max": snappedf(_cam_vel_jump_max, 0.1),
		"upgrades": player.upgrades,
		"screens": _screens_used,
		"boss_s": snappedf(_boss_time, 0.1),
		"boss_left": snappedf(_watched.health / _watched.max_health, 0.01) if is_instance_valid(_watched) else 0.0,
	}
	if Game.run != null:
		summary["run"] = {"won": Game.run.won, "stops_cleared": Game.run.stops_cleared, "sector": Game.run.sector() + 1, "stops": Game.run.history.map(func(h: Dictionary) -> String: return ("*" if h.elite else "") + str(Encounters.INFO[h.kind].name)),
			"scrap": Game.run.scrap, "scrap_earned": Game.run.scrap_earned, "time": Game.run.elapsed_text()}
	print("AUTOPILOT_RESULT ", JSON.stringify(summary))
	get_tree().quit()
