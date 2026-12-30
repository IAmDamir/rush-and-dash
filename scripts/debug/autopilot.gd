class_name Autopilot
extends Node
## A simple bot that plays the game for automated playtests.
## Run:  godot --path . -- --autopilot [--seconds=40] [--shots=/abs/dir] [--seed=1]
##  --one-sector   stop once the boss of the starting sector is down (balance tests)
##  --passive      sit still and only record what enemies and hazards do on their own
##  --show-build   keep the build overview open
## The parts do the work: Hands presses the keys, Fighter and BossPilot decide, Log measures.

const SHOT_TIMES: Array[float] = [3.0, 8.0, 15.0, 25.0, 35.0]

var player: Player
var duration: float = 40.0
var _args: PackedStringArray = OS.get_cmdline_user_args()
var _passive: bool = "--passive" in _args
var _one_sector: bool = "--one-sector" in _args
var _shot_times: Array[float] = []
var _start_sector: int = -1
var _screen_wait: float = 0.0
var _screen_shot_taken: bool = false

var hands := BotHands.new()
var fighter := BotFighter.new()
var boss_pilot := BotBossPilot.new()
var log := PlaytestLog.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg in _args:
		var value := arg.get_slice("=", 1)
		match arg.get_slice("=", 0):
			"--seconds":
				duration = float(value)
			"--shots":
				log.shots_dir = value
			"--pick":
				fighter.pick_kinds = value.split(",", false)
			"--seed":
				seed(int(value))
	_shot_times = SHOT_TIMES.duplicate()
	if "--dense-shots" in _args:
		_shot_times.assign(range(40).map(func(i: int) -> float: return 1.0 + i * 1.5))
	if log.shots_dir != "":
		fighter.patience = 1.2
		fighter.orb_picked.connect(_film_orbs)
	hands.name = "Hands"
	for part: Node in [hands, fighter, boss_pilot, log]:
		part.set("player", player)
		add_child(part)


func _physics_process(delta: float) -> void:
	if log.is_over or not is_instance_valid(player):
		return
	log.tick(delta)
	hands.let_go_of_dash(fighter.holds_dash())
	if not _shot_times.is_empty() and log.time >= _shot_times[0]:
		_shot_times.pop_front()
		log.screenshot("t%02d" % int(log.time))
	if log.time >= duration or player.is_dead or _is_run_over():
		log.finish(boss_pilot.boss_left())
		return
	if "--show-build" in _args and log.time > 2.0 and not Input.is_physical_key_pressed(KEY_TAB):
		_press(KEY_TAB, true)
	if get_tree().paused:
		_answer_screen(delta)
		return
	if not get_tree().get_nodes_in_group("boss").is_empty():
		log.count_boss_time(delta)
	if not _passive:
		_play()


func _play() -> void:
	hands.let_go()
	for trial in get_tree().get_nodes_in_group("trials"):
		if trial is StormRun and (trial as StormRun).ring_at() != player.global_position:
			fighter.dash_through((trial as StormRun).ring_at())
			return
	var target := fighter.pick_target()
	if target == null:
		player.aim.override = Vector3.ZERO
		fighter.fly_to_orb()
		return
	fighter.orb = null
	if fighter.use_thrusters():
		return
	var to := Geo.to(player.global_position, target.global_position)
	player.aim.override = target.global_position + target.linear_velocity * 0.12
	for boss in Boss.all(self):
		if not boss.is_dead and boss.can_be_hurt() and to.length() > 9.0:
			target = boss   # drones only when they are close
	if target is TornBoss:
		boss_pilot.fight(target as TornBoss)
	else:
		fighter.fight(target, to)


func _film_orbs() -> void:
	await get_tree().create_timer(0.9, false).timeout
	log.screenshot("orbs_%02d" % (Game.run.stop + 1))


func _is_run_over() -> bool:
	if Game.run == null:
		return false
	if _one_sector:
		if _start_sector < 0:
			_start_sector = Encounters.sector_of(Game.run.stop + 1)
		if Game.run.stops_cleared >= (_start_sector + 1) * Encounters.STOPS:
			return true
	return Game.run.won and _open_screen() != null


# --- Screens ------------------------------------------------------------------------------

func _open_screen() -> RunScreens:
	for s: RunScreens in get_tree().get_nodes_in_group("run_screens"):
		if s.is_open:
			return s
	return null


## Between fights: chooses like a player would, after a beat.
func _answer_screen(delta: float) -> void:
	hands.let_go(true)
	_screen_wait += delta
	var takes_shots := log.shots_dir != ""
	if takes_shots and not _screen_shot_taken and _screen_wait > 0.3:
		_screen_shot_taken = true
		log.screenshot("screen_%02d" % log.screens_used)
		_press.call_deferred(KEY_RIGHT)   # point at a card, so its details show
	if _screen_wait <= (0.8 if takes_shots else 0.35):
		return
	_screen_wait = 0.0   # before the await, or the next frame picks a second time
	if takes_shots:
		await log.screenshot("screen_%02d_details" % log.screens_used)
	_screen_shot_taken = false
	var screen := _open_screen()
	if screen != null:
		log.screens_used += 1
		screen.auto_pick()


func _press(key: Key, hold: bool = false) -> void:
	await RenderingServer.frame_post_draw
	for down: bool in ([true] if hold else [true, false]):
		var e := InputEventKey.new()
		e.keycode = key
		e.physical_keycode = key
		e.pressed = down
		Input.parse_input_event(e)
