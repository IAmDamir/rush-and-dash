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
var _want_mirror: bool = "--mirror" in OS.get_cmdline_user_args()
## --pick=SHOP,ARMOR: take these kinds of stops whenever they are offered.
var _pick_kinds: PackedStringArray = []
var _boss_time: float = 0.0
var _one_sector: bool = "--one-sector" in OS.get_cmdline_user_args()
var _start_sector: int = -1
var _watched: Boss
var _clash_planned: bool = false
var _clash_try: bool = false
var _clash_gap: float = 0.0
var _react: float = 0.0
var _blue_seen: float = 0.0      ## seconds the blue light has been on
var _blue_react: float = 0.2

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

	if _dash_held and not (player.is_dashing and _hold_for_more()):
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


## Overrun: worth holding when another ship lies in the second half of the way.
func _hold_for_more() -> bool:
	if player.has_upgrade(&"overrun") == 0 or not get_tree().get_nodes_in_group("boss").is_empty():
		return false
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or e.is_dead or player.dash_reaches(e) == false:
			continue
		var ahead := (e.global_position - player.global_position).dot(player.dash_direction())
		if ahead > 1.0 and ahead < player.predicted_dash_length() + 3.0:
			return true
	return false


## Follow-Up and Ramjet: what a player does with the thrusters around a dash.
## Returns true if it used this frame.
func _use_thrusters() -> bool:
	if _plain:
		return false
	if player.is_boosting and player.has_upgrade(&"ramjet") > 0 and player.dash_energy > 0.35:
		var goal := _pick_target()
		if goal != null and not goal.is_huge():
			_press_move((goal.global_position - player.global_position).normalized())
			Input.action_press("boost")
			return true
	if player.has_upgrade(&"follow_up") > 0 and not player.is_dashing and player.follow_ready() and get_tree().get_nodes_in_group("boss").is_empty():
		var goal := _pick_target()
		if goal != null:
			var to := goal.global_position - player.global_position
			_press_move(to.normalized() if to.length() > 8.0 else -to.normalized())
			Input.action_press("boost")
			return true
	return false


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
	if _use_thrusters():
		return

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
	var sets_up := player.has_upgrade(&"target_lock") + player.has_upgrade(&"running_start") + player.has_upgrade(&"slipstream") > 0
	if _plain or not sets_up or player.is_dashing:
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
	if player.dash_energy < 0.9 or target.is_locked() or target is Drone or blocked:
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


## The Dreadnought: stand in its lane and dash into the charge, then go from part to part.
## Like a person it sometimes gets the moment wrong (--no-clash: it only ever dodges,
## --sure-clash: it never misses the moment).
func _drive_boss(boss: Dreadnought) -> void:
	if _watched != boss:
		_watched = boss
		watch_boss(boss)
	var length := player.predicted_dash_length()
	var tip := player.hull_length * 0.5
	var near := tip + length * player.dash_ramp_end + 0.3
	var far := tip + length * player.dash_fade_start - 0.3
	var from_boss := player.global_position - boss.global_position
	from_boss.y = 0.0
	var can_dash := player.dash_energy >= 1.0 and not player.is_dashing
	var move := Vector3.ZERO
	var fights := boss.mode == TornBoss.Mode.FIGHT
	var charging := fights and boss.state != Dreadnought.State.DRIFT
	if charging and boss.state == Dreadnought.State.AIM and not _clash_planned:
		_clash_planned = true
		_clash_try = not "--no-clash" in OS.get_cmdline_user_args() and player.dash_energy >= 0.7
		# Gap between bow and prow at which it will dash; the good ones are about 3 to 14 m.
		_clash_gap = 9.0 if "--sure-clash" in OS.get_cmdline_user_args() else clampf(randfn(8.5, 5.0), 0.5, 24.0)
	elif not charging:
		_clash_planned = false
	if charging:
		var f := -boss.global_basis.z
		var bow := boss.nose()
		var rel := player.global_position - bow
		rel.y = 0.0
		var off := rel - f * rel.dot(f)
		player.aim_override = bow - f * 4.0
		if _clash_try and rel.dot(f) > 0.0:
			if off.length() > 0.6:
				move = -off.normalized()
			var gap := rel.dot(f) - tip
			if boss.state == Dreadnought.State.CHARGE and gap <= _clash_gap and can_dash and off.length() < 3.5:
				Input.action_press("dash")
				_dash_held = true
		elif rel.dot(f) > 0.0 and off.length() < 7.5:
			move = off.normalized() if off.length() > 0.3 else Vector3(-f.z, 0.0, f.x)
	else:
		var in_run := boss.mode == TornBoss.Mode.RUN
		var open := in_run or boss.mode == TornBoss.Mode.STUNNED or (boss.mode == TornBoss.Mode.STAGGER and player.dash_energy >= 2.0)
		if in_run:
			near = 0.6   # on the deck nothing is too close
		var best := -1
		var best_d := INF
		for i in boss.exposed_points():
			var d := absf(boss.point_position(i).distance_to(player.global_position) - (near + far) * 0.5)
			if d < best_d:
				best_d = d
				best = i
		if best >= 0 and open:
			var to := boss.point_position(best) - player.global_position
			to.y = 0.0
			player.aim_override = boss.point_position(best)
			var dist := to.length()
			var dir := to.normalized()
			move = dir if dist > far else (-dir if dist < near else Vector3.ZERO)
			# A beat to find the next part, as a person needs.
			_react = maxf(_react - get_physics_process_delta_time() / maxf(Engine.time_scale / Game.base_time_scale, 0.05), 0.0)
			if dist >= near and dist <= far and player.get_forward().dot(dir) > 0.97 and can_dash and _react <= 0.0:
				Input.action_press("dash")
				_dash_held = true
				_react = randf_range(0.2, 0.6)
			if in_run:
				_press_move(move)
				return
		else:
			player.aim_override = boss.global_position
			move = from_boss.normalized() if from_boss.length() < 17.0 else Vector3(-from_boss.z, 0.0, from_boss.x).normalized() * _strafe_sign
	for z in boss.pending_zones:
		move += _repel(z, 4.0) * 2.0
	move += _hazard_avoidance() * 1.5
	var flat := Vector3(player.global_position.x, 0.0, player.global_position.z)
	if flat.length() > Game.ARENA_RADIUS - 4.0:
		move -= flat.normalized()
	if move.length() > 0.1:
		_press_move(move.normalized())


## Dashes once the blue light has been on for as long as a person needs to see it.
func _dash_on_blue(boss: TornBoss) -> void:
	if not boss.clash_now(player) or not _clash_try:
		_blue_seen = 0.0
		return
	if _blue_seen == 0.0:
		_blue_react = 0.1 if "--sure-clash" in OS.get_cmdline_user_args() else clampf(randfn(0.38, 0.14), 0.18, 0.9)
	_blue_seen += get_physics_process_delta_time()
	if _blue_seen >= _blue_react and player.dash_energy >= 1.0 and not player.is_dashing:
		Input.action_press("dash")
		_dash_held = true


## The Mirror: stand in its lane and meet the dash, or step out of it.
func _drive_mirror(m: Mirror) -> void:
	if _watched != m:
		_watched = m
		watch_boss(m)
	if _drive_run(m):
		return
	var rel := player.global_position - m.global_position
	rel.y = 0.0
	var attack := m.mode == TornBoss.Mode.FIGHT and (m.state == Mirror.State.AIM or m.state == Mirror.State.DASH)
	_plan_clash(attack, 0.0)
	player.aim_override = m.global_position
	var move := Vector3(-rel.z, 0.0, rel.x).normalized() * _strafe_sign * 0.6
	if rel.length() > 11.0:
		move = -rel.normalized()
	elif rel.length() < 8.0:
		move = rel.normalized()
	if attack:
		var f := -m.global_basis.z
		var off := rel - f * rel.dot(f)
		if _clash_try:
			move = -off.normalized() if off.length() > 0.7 else Vector3.ZERO
			_dash_on_blue(m)
		elif off.length() < 4.0:
			move = off.normalized() if off.length() > 0.3 else Vector3(-f.z, 0.0, f.x) * _strafe_sign
	_stay_inside(move + _hazard_avoidance())


## The Weaver: let the beams come and dash out on blue, or slip through them with a thrust.
func _drive_weaver(w: Weaver) -> void:
	if _watched != w:
		_watched = w
		watch_boss(w)
	if _drive_run(w):
		return
	var at := player.global_position
	var closing := w.mode == TornBoss.Mode.FIGHT and w.state == Weaver.State.TIGHTEN
	_plan_clash(closing, 0.0)
	var move := Vector3.ZERO
	if closing:
		var near := Vector3.INF
		for l in w.links:
			var p := l.closest(at)
			if near == Vector3.INF or p.distance_to(at) < near.distance_to(at):
				near = p
		var to := near - at
		to.y = 0.0
		player.aim_override = at + to.normalized() * 10.0
		move = -to.normalized() if to.length() < 3.5 else Vector3.ZERO
		if _clash_try:
			_dash_on_blue(w)
		elif w._state_left < 0.45 and player.dash_energy >= player.boost_cost and not player.is_boosting:
			_press_move(to.normalized())
			Input.action_press("boost")
			return
	else:
		player.aim_override = w.global_position
		var away := at - w.global_position
		away.y = 0.0
		move = away.normalized() if away.length() < 5.0 else Vector3(-away.z, 0.0, away.x).normalized() * _strafe_sign
		move += _hazard_avoidance() * 1.5
	_stay_inside(move)


## The Furnace: wait in front of a gap and dash in as the fire bursts, or keep out of its lanes.
func _drive_furnace(f: Furnace) -> void:
	if _watched != f:
		_watched = f
		watch_boss(f)
	if _drive_run(f):
		return
	var rel := player.global_position - f.global_position
	rel.y = 0.0
	var dist := rel.length()
	var out := rel / maxf(dist, 0.001)
	var stoking := f.mode == TornBoss.Mode.FIGHT and f.state == Furnace.State.STOKE
	var dragging := f.mode == TornBoss.Mode.FIGHT and f.state == Furnace.State.INHALE
	_plan_clash(stoking, 0.0)
	player.aim_override = f.global_position
	var move := -out if dist > 14.0 else (out if dist < 10.0 else Vector3(-out.z, 0.0, out.x) * _strafe_sign * 0.6)
	if stoking or dragging or f.mode == TornBoss.Mode.FIGHT and f.state == Furnace.State.FLARE:
		var best := f.gap_dir(0)
		for i in Furnace.PLATES:
			if f.gap_dir(i).dot(out) > best.dot(out):
				best = f.gap_dir(i)
		var spot := f.global_position + best * 10.5
		if _clash_try and stoking:
			var to := spot - player.global_position
			to.y = 0.0
			# Around the ring, not through it.
			move = to.normalized() if to.length() > 0.8 else Vector3.ZERO
			if dist < 9.0:
				move += out
			_dash_on_blue(f)
		elif dragging:
			# No embers fly out of the gaps: stay in front of the nearest one.
			var side := rel - best * rel.dot(best)
			move = -side.normalized() if side.length() > 1.0 else Vector3.ZERO
		else:
			var off := rel - best * rel.dot(best)
			if off.length() < 3.8:
				move = off.normalized() if off.length() > 0.3 else Vector3(-best.z, 0.0, best.x)
	for z in f.pending_zones:
		move += _repel(z, 4.2) * 2.5
	_stay_inside(move + _hazard_avoidance() * 1.5)


## The Lodestone: send its rocks back, or leave their lanes.
func _drive_lodestone(b: Lodestone) -> void:
	if _watched != b:
		_watched = b
		watch_boss(b)
	if _drive_run(b):
		return
	var at := player.global_position
	var rel := at - b.global_position
	rel.y = 0.0
	var hurls := b.mode == TornBoss.Mode.FIGHT and b.state == Lodestone.State.HURL
	_plan_clash(hurls, 0.0)
	var move := -rel.normalized() if rel.length() > 19.0 else (rel.normalized() if rel.length() < 14.0 else Vector3(-rel.z, 0.0, rel.x).normalized() * _strafe_sign * 0.6)
	player.aim_override = b.global_position
	var next: FloatingRock = null
	for n in get_tree().get_nodes_in_group("rocks"):
		var rock := n as FloatingRock
		var off := rock.global_position - at
		off.y = 0.0
		if rock.hostile and rock.linear_velocity.dot(-off) > 0.0:
			if next == null or off.length() < next.global_position.distance_to(at):
				next = rock
		elif not rock.hostile and off.length() < rock.radius + 3.0:
			move -= off.normalized() * 1.5
	if next == null and not b._aimed.is_empty() and is_instance_valid(b._aimed[0].rock):
		next = b._aimed[0].rock
	if next != null:
		if _clash_try and player.dash_energy >= 1.0:
			player.aim_override = next.global_position
			move = Vector3.ZERO
			_dash_on_blue(b)
		else:
			var fly := next.linear_velocity.normalized() if next.hostile else (at - next.global_position).normalized()
			var off := at - next.global_position
			off.y = 0.0
			off -= fly * off.dot(fly)
			if off.length() < 4.0:
				move = off.normalized() if off.length() > 0.3 else Vector3(-fly.z, 0.0, fly.x) * _strafe_sign
	_stay_inside(move)


## The part of a torn boss: from one to the next like a person, with a beat to find each.
## Returns false if the boss is not open.
func _drive_run(boss: TornBoss) -> bool:
	var in_run := boss.mode == TornBoss.Mode.RUN
	if not (in_run or boss.mode == TornBoss.Mode.STUNNED or (boss.mode == TornBoss.Mode.STAGGER and player.dash_energy >= 2.0)):
		return false
	var length := player.predicted_dash_length()
	var tip := player.hull_length * 0.5
	var near := 0.6 if in_run else tip + length * player.dash_ramp_end + 0.3
	var far := tip + length * player.dash_fade_start - 0.3
	var best := -1
	var best_d := INF
	for i in boss.exposed_points():
		var d := absf(boss.point_position(i).distance_to(player.global_position) - (near + far) * 0.5)
		if d < best_d:
			best_d = d
			best = i
	if best < 0:
		return false
	var to := boss.point_position(best) - player.global_position
	to.y = 0.0
	var dist := to.length()
	var dir := to.normalized()
	player.aim_override = boss.point_position(best)
	_react = maxf(_react - get_physics_process_delta_time() / maxf(Engine.time_scale / Game.base_time_scale, 0.05), 0.0)
	if dist >= near and dist <= far and player.get_forward().dot(dir) > 0.97 and player.dash_energy >= 1.0 and not player.is_dashing and _react <= 0.0:
		Input.action_press("dash")
		_dash_held = true
		_react = randf_range(0.2, 0.6)
	_stay_inside(dir if dist > far else (-dir if dist < near else Vector3.ZERO))
	return true


## Once per attack: does it go for the clash, and how wrong is its timing? Returns seconds off.
func _plan_clash(attack: bool, spread: float) -> float:
	if attack and not _clash_planned:
		_clash_planned = true
		_clash_try = not "--no-clash" in OS.get_cmdline_user_args() and player.dash_energy >= 0.7
		_clash_gap = 0.0 if "--sure-clash" in OS.get_cmdline_user_args() else randfn(0.0, spread)
	elif not attack:
		_clash_planned = false
	return _clash_gap


## The Wyrm: into the lane of the marked train, out of the lanes of the others.
func _drive_wyrm(w: Wyrm) -> void:
	if _watched != w:
		_watched = w
		watch_boss(w)
	if _drive_run(w):
		return
	var at := player.global_position
	var attack := w.mode == TornBoss.Mode.FIGHT and w.state != Wyrm.State.REST
	var wrong := _plan_clash(attack, 0.17)
	var move := -at.normalized() if at.length() > 8.0 else Vector3.ZERO
	var goal: Wyrm.Train = w.lit if _clash_try and attack else null
	if attack:
		move = Vector3.ZERO
		if goal != null:
			var rel := at - goal.from
			rel.y = 0.0
			var off := rel - goal.dir * rel.dot(goal.dir)
			if off.length() > 0.6:
				move = -off.normalized()
			player.aim_override = at - goal.dir * 10.0
			var gap := rel.dot(goal.dir) - goal.gone - Wyrm.NOSE - player.hull_length * 0.5
			var speed := w.lunge_speed[w.phase] * (1.0 + w.rally_haste * w.rally)
			if w.state == Wyrm.State.LUNGE and goal.delay <= 0.0 and gap > 0.0 and gap < 12.0 + wrong * speed and off.length() < 3.0 \
					and player.dash_energy >= 1.0 and not player.is_dashing and player.get_forward().dot(-goal.dir) > 0.9:
				Input.action_press("dash")
				_dash_held = true
		else:
			for t in w.trains:
				if not t.runs:
					continue
				var rel := at - t.from
				rel.y = 0.0
				var off := rel - t.dir * rel.dot(t.dir)
				if off.length() < 4.2 and rel.dot(t.dir) > t.gone - 6.0:
					move += off.normalized() if off.length() > 0.3 else Vector3(-t.dir.z, 0.0, t.dir.x)
	else:
		player.aim_override = Vector3.ZERO
	for z in w.pending_zones:
		move += _repel(z, 3.6) * 2.0
	_stay_inside(move + _hazard_avoidance() * (0.4 if goal != null else 1.5))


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


## What is still around when time runs out: shows why a run got stuck.
func _still_there() -> Array:
	var out: Array = ["player %s energy %.2f boosting %s" % [player.global_position.round(), player.dash_energy, player.is_boosting]]
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e != null:
			out.append("%s %s hull %.0f dead %s" % [e.data.id if e.data != null else e.name, e.global_position.round(), e.health, e.is_dead])
	return out


func _finish() -> void:
	_done = true
	await get_tree().create_timer(0.4, true, false, true).timeout
	await _screenshot("end")
	for key: String in _dash_frames:
		(_dash_frames[key] as Image).save_png(shots_dir.path_join(key + ".png"))
	var summary := {
		"seconds": snappedf(_t, 0.1),
		"alive": not player.is_dead,
		"left": _still_there() if not player.is_dead else [],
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
