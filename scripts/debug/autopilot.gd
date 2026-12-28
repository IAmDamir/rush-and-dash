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

var _t: float = 0.0
var _dash_held: bool = false
var _strafe_sign: float = 1.0
var _next_shot: int = 0
var _min_health: float = INF
var _done: bool = false
var _kills_by_type: Dictionary = {}
var _tethered_time: float = 0.0
var _screen_wait: float = 0.0
var _screen_shot_taken: bool = false
var _screens_used: int = 0
var _boss_time: float = 0.0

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
		elif arg.begins_with("--seed="):
			seed(int(arg.get_slice("=", 1)))
	if shots_dir != "":
		DirAccess.make_dir_recursive_absolute(shots_dir)
	Game.enemy_killed.connect(_on_kill)


func _on_kill(enemy: Node3D, cause: StringName) -> void:
	var e := enemy as Enemy
	var key := "%s/%s" % [e.data.id if e != null and e.data != null else "?", cause]
	_kills_by_type[key] = _kills_by_type.get(key, 0) + 1


func _process(_delta: float) -> void:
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
	if _t >= duration or player.is_dead or run_over:
		_finish()
		return
	if get_tree().paused:
		# A between-fight screen is open: choose like a player would, after a beat.
		for a: String in ["move_up", "move_down", "move_left", "move_right", "boost", "dash"]:
			Input.action_release(a)
		_screen_wait += delta
		if shots_dir != "" and not _screen_shot_taken and _screen_wait > 0.3:
			_screen_shot_taken = true
			_screenshot("screen_%02d" % _screens_used)
		if _screen_wait > (0.8 if shots_dir != "" else 0.35):
			_screen_wait = 0.0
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
		return

	var to := target.global_position - player.global_position
	to.y = 0.0
	var dist := to.length()
	var dir := to / maxf(dist, 0.001)
	player.aim_override = target.global_position + target.linear_velocity * 0.12
	var blocked := target.blocks_ram(dir)
	if target is Dreadnought:
		_drive_boss(target as Dreadnought)
		return
	# The full-strength part of the dash path, measured from our center (see the preview).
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


func _screen_open() -> bool:
	for s in get_tree().get_nodes_in_group("run_screens"):
		if (s as RunScreens).is_open:
			return true
	return false


## Boss: get behind the dreadnought, then dash at its engines.
func _drive_boss(boss: Dreadnought) -> void:
	var back := boss.global_basis.z
	back.y = 0.0
	back = back.normalized()
	var engines := boss.global_position + back * (boss.hull_length * 0.5 + 0.5)
	var to_me := player.global_position - boss.global_position
	to_me.y = 0.0
	var behind := back.dot(to_me.normalized()) > 0.5
	var to_eng := engines - player.global_position
	to_eng.y = 0.0
	var dist := to_eng.length()
	var move: Vector3
	if behind:
		player.aim_override = engines
		var length := player.predicted_dash_length()
		var tip := player.hull_length * 0.5
		var near := tip + length * player.dash_ramp_end
		var far := tip + length * player.dash_fade_start
		move = to_eng.normalized() if dist > far else (-to_eng.normalized() if dist < near else Vector3.ZERO)
		var facing := player.get_forward().dot(to_eng.normalized())
		if dist >= near and dist <= far and facing > 0.97 and player.dash_energy >= 1.0 and not player.is_dashing:
			Input.action_press("dash")
			_dash_held = true
	else:
		# Swing wide around the hull toward a point behind the engines.
		var goal := engines + back * 8.0
		var to_goal := goal - player.global_position
		to_goal.y = 0.0
		var away := player.global_position - boss.global_position
		away.y = 0.0
		var push := away.normalized() * clampf(1.0 - (away.length() - 11.0) / 4.0, 0.0, 1.5)
		move = (to_goal.normalized() + push).normalized()
		player.aim_override = player.global_position + move * 5.0
	move = (move + _hazard_avoidance() * 1.5)
	var flat := Vector3(player.global_position.x, 0.0, player.global_position.z)
	if flat.length() > Game.ARENA_RADIUS - 4.0:
		move -= flat.normalized()
	if move.length() > 0.1:
		_press_move(move.normalized())


func _hazard_avoidance() -> Vector3:
	var push := Vector3.ZERO
	for n in get_tree().get_nodes_in_group("mines"):
		push += _repel((n as Node3D).global_position, 4.0)
	for n in get_tree().get_nodes_in_group("rocks"):
		push += _repel((n as FloatingRock).global_position, (n as FloatingRock).radius + 2.5)
	for n in get_tree().get_nodes_in_group("storms"):
		for p: Vector3 in (n as StormCell).pending_strikes:
			push += _repel(p, 3.5) * 2.0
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
		if score < best_score:
			best_score = score
			best = e
	return best


func _screenshot(shot_name: String) -> void:
	if shots_dir == "":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(shots_dir.path_join(shot_name + ".png"))


func _finish() -> void:
	_done = true
	await _screenshot("end")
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
	}
	if Game.run != null:
		summary["run"] = {"won": Game.run.won, "stops_cleared": Game.run.stops_cleared, "row": Game.run.row,
			"scrap": Game.run.scrap, "scrap_earned": Game.run.scrap_earned, "time": Game.run.elapsed_text()}
	print("AUTOPILOT_RESULT ", JSON.stringify(summary))
	get_tree().quit()
