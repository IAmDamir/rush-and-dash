extends Node
## Global game state and "game feel" services (hitstop, slow motion, screen shake).
## Autoloaded as `Game`.

signal enemy_killed(enemy: Enemy, cause: StringName)
## A ship that was knocked away hit another one.
signal ships_crashed
signal player_died
signal wave_started(wave: int)
signal wave_cleared(wave: int)

const ARENA_RADIUS: float = 28.0

var player: Node3D = null
var camera: Camera3D = null
var kills: int = 0
var wave: int = 0
var wave_title: String = ""
## Game-time clock in seconds: slows with hitstop and slow motion.
var time: float = 0.0
## The current roguelite run (null in the endless test mode).
var run: RunState = null
## What the arena opens with: &"title", &"tutorial" or &"run". Empty until the first start.
var mode: StringName = &""

## How dangerous enemy ships are at the current stop (see Encounters.THREAT).
var threat_hull: float = 1.0
var threat_damage: float = 1.0
var threat_rate: float = 1.0

var _last_frame_us: int = 0
var _hitstop_until_ms: int = 0
var _slowmo_until_ms: int = 0
var _focus_until_ms: int = 0
var _focus_scale: float = FOCUS_SCALE
## Nobody is left to hit, and more ships are coming: kill chains hold (see WaveSpawner).
var is_lull: bool = false
## Current threat level, 0-based (see Encounters.THREAT).
var threat: int = 0

## Player speed-up during focus, so they stay fast while the world crawls.
const FOCUS_HASTE := 2.0
const FOCUS_SCALE := 0.35

## Overall game speed. Only changed by automated playtests (--speed=N) to run faster.
var base_time_scale: float = 1.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--speed="):
			base_time_scale = clampf(float(arg.get_slice("=", 1)), 0.1, 8.0)
			Engine.max_physics_steps_per_frame = 24


func _process(delta: float) -> void:
	time += delta
	_count_play_time()
	var now := Time.get_ticks_msec()
	if now < _hitstop_until_ms:
		Engine.time_scale = 0.05 * base_time_scale
	elif now < _slowmo_until_ms:
		Engine.time_scale = 0.35 * base_time_scale
	elif now < _focus_until_ms:
		Engine.time_scale = _focus_scale * base_time_scale
	else:
		Engine.time_scale = base_time_scale


## The clock of the run. Every menu and every choice pauses the game, so they do not count. Slow motion
## counts in full. A frame that hangs, as in a hidden browser tab, counts as a short one.
func _count_play_time() -> void:
	var now := Time.get_ticks_usec()
	var passed := minf((now - _last_frame_us) / 1000000.0, 0.25)
	_last_frame_us = now
	if run != null and not get_tree().paused and is_instance_valid(player) and not (player as Player).is_dead:
		run.play_time += passed


## `level` is 0-based.
func set_threat(level: int) -> void:
	threat = level
	var t: Dictionary = Encounters.THREAT[clampi(level, 0, Encounters.THREAT.size() - 1)]
	threat_hull = t.hull
	threat_damage = t.damage
	threat_rate = t.rate


## Freezes the game for a few frames on impact. Duration is in real seconds.
func hitstop(duration: float) -> void:
	_hitstop_until_ms = maxi(_hitstop_until_ms, Time.get_ticks_msec() + int(duration * 1000.0 / base_time_scale))


## Short slow motion, used for big moments such as long kill chains.
func slowmo(duration: float) -> void:
	_slowmo_until_ms = maxi(_slowmo_until_ms, Time.get_ticks_msec() + int(duration * 1000.0 / base_time_scale))


## Slow motion the player can use (Reflex upgrades): the world crawls, the player keeps
## most of their speed. Starting a dash ends it.
func focus(duration: float, time_scale: float = FOCUS_SCALE) -> void:
	_focus_scale = minf(_focus_scale, time_scale) if is_focused() else time_scale
	_focus_until_ms = maxi(_focus_until_ms, Time.get_ticks_msec() + int(duration * 1000.0 / base_time_scale))


## Makes slow motion that is already running last longer.
func extend_focus(duration: float) -> void:
	_focus_until_ms += int(duration * 1000.0 / base_time_scale)


func end_focus() -> void:
	_focus_until_ms = 0


## Real seconds of slow motion left.
func focus_left() -> float:
	return maxf(float(_focus_until_ms - Time.get_ticks_msec()) / 1000.0 * base_time_scale, 0.0)


func is_focused() -> bool:
	return Time.get_ticks_msec() < _focus_until_ms


func shake(amount: float) -> void:
	if is_instance_valid(camera) and camera.has_method("add_trauma"):
		camera.add_trauma(amount * float(Settings.values.shake))


## The camera closes in on a hit (above 0) or opens up (below 0).
func kick(amount: float) -> void:
	if is_instance_valid(camera) and camera.has_method("kick"):
		camera.kick(amount * float(Settings.values.shake))


## Adds to one of the player's counters (Player.stats).
func count(what: String) -> void:
	if is_instance_valid(player):
		(player as Player).count(what)


func report_kill(enemy: Enemy, cause: StringName) -> void:
	kills += 1
	enemy_killed.emit(enemy, cause)


func reset_run() -> void:
	kills = 0
	wave = 0
	run = null
	is_lull = false
	set_threat(0)
	DebugPicks.new_run()
	Fx.flashes.clear()
	Fx.warps.clear()
	_hitstop_until_ms = 0
	_slowmo_until_ms = 0
	_focus_until_ms = 0
	Engine.time_scale = base_time_scale


func to_title() -> void:
	start(&"title")


func start(what: StringName) -> void:
	mode = what
	restart()


func restart() -> void:
	reset_run()
	get_tree().paused = false
	get_tree().reload_current_scene()
