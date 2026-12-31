class_name PlaytestLog
extends Node
## Measures a playtest: kills, damage, how smooth the picture is. Takes the screenshots and prints
## one line of JSON at the end.

var player: Player
var time: float = 0.0
var screens_used: int = 0
var shots_dir: String = ""
var is_over: bool = false
var _dash_shots: bool = "--dash-shots" in OS.get_cmdline_user_args()
var _dash_frames: Dictionary = {}
var _dash_count: int = 0
var _dash_tail: int = 0
var _was_dashing: bool = false
var _min_health: float = INF
var _kills_by_type: Dictionary = {}
var _tethered_time: float = 0.0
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
	Game.enemy_killed.connect(_on_kill)
	_record()
	if shots_dir != "":
		DirAccess.make_dir_recursive_absolute(shots_dir)


## --record=/abs/file.wav writes down what the game sounds like. With --audio-driver Dummy nobody hears it.
func _record() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--record="):
			var tape := AudioEffectRecord.new()
			AudioServer.add_bus_effect(0, tape)
			tape.set_recording_active(true)
			tree_exiting.connect(func() -> void: tape.get_recording().save_to_wav(arg.get_slice("=", 1)))


func _on_kill(enemy: Enemy, cause: StringName) -> void:
	var key := "%s/%s" % [enemy.data.id if enemy.data != null else &"?", cause]
	_kills_by_type[key] = _kills_by_type.get(key, 0) + 1


func tick(delta: float) -> void:
	time += delta
	_min_health = minf(_min_health, player.hull.health)
	if player.is_tethered():
		_tethered_time += delta


func count_boss_time(delta: float) -> void:
	_boss_time += delta


# --- Smoothness ---------------------------------------------------------------------------

func _process(_delta: float) -> void:
	_film_dash()
	if is_over or not is_instance_valid(player) or player.is_dead:
		return
	_frames += 1
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		_measure_camera(cam)
		_measure_ship(cam)


func _measure_camera(cam: Camera3D) -> void:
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


func _measure_ship(cam: Camera3D) -> void:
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


# --- Pictures -------------------------------------------------------------------------------

func screenshot(shot_name: String) -> void:
	if shots_dir == "":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(shots_dir.path_join(shot_name + ".png"))


## --dash-shots: every frame of the first few dashes. Kept in memory and saved at the end,
## because writing files during the dash would stall it.
func _film_dash() -> void:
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


# --- The result -----------------------------------------------------------------------------

## What is still around when time runs out: shows why a run got stuck.
func _still_there() -> Array:
	var out: Array = ["player %s energy %.2f boosting %s" % [player.global_position.round(), player.energy.pips, player.is_boosting]]
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e != null:
			out.append("%s %s hull %.0f dead %s" % [e.data.id if e.data != null else e.name, e.global_position.round(), e.health, e.is_dead])
	return out


## `boss_left`: share of hull the last boss has left.
func finish(boss_left: float) -> void:
	is_over = true
	await get_tree().create_timer(0.4, true, false, true).timeout
	await screenshot("end")
	for key: String in _dash_frames:
		(_dash_frames[key] as Image).save_png(shots_dir.path_join(key + ".png"))
	var summary := {
		"seconds": snappedf(time, 0.1),
		"alive": not player.is_dead,
		"left": _still_there() if not player.is_dead else [],
		"wave": Game.wave,
		"kills": Game.kills,
		"health": snappedf(player.hull.health, 0.1),
		"min_health": snappedf(_min_health, 0.1),
		"stats": player.stats,
		"fps": snappedf(_frames / maxf(time, 0.001), 0.1),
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
		"screens": screens_used,
		"boss_s": snappedf(_boss_time, 0.1),
		"boss_left": snappedf(boss_left, 0.01),
	}
	if Game.run != null:
		summary["run"] = {"won": Game.run.won, "stops_cleared": Game.run.stops_cleared, "sector": Game.run.sector() + 1, "stops": Game.run.history.map(func(h: Dictionary) -> String: return ("*" if h.elite else "") + str(Encounters.INFO[h.kind].name)),
			"scrap": Game.run.scrap, "scrap_earned": Game.run.scrap_earned, "time": Game.run.elapsed_text()}
	print("AUTOPILOT_RESULT ", JSON.stringify(summary))
	get_tree().quit()
