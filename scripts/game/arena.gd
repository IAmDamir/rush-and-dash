class_name Arena
extends Node3D
## The arena where a run is played: builds the sky, the player, camera, HUD and the
## between-stop screens, and runs the run: the player picks each encounter by dashing
## through an orb (fights, shop, repair, events), with a boss at the end of each sector.
## After a boss the arena flies on: new colors, new hazard, same ship and upgrades.
## With --start-wave=N it instead plays every wave in order, endlessly (for testing).

const PLAYER_SCENE: PackedScene = preload("res://scenes/player.tscn")
const DEFAULT_WAVES_PATH := "res://data/waves/test_arena.tres"   ## endless test mode only
const ROCK_SCENE: PackedScene = preload("res://scenes/hazards/floating_rock.tscn")
const STORM_SCENE: PackedScene = preload("res://scenes/hazards/storm_cell.tscn")
const CLOUD_SHADER: Shader = preload("res://shaders/cloud_sea.gdshader")
## Loaded on use: preloading ship data here would close a load cycle (data -> ship -> arena).
const BOSS_PATHS := {
	Encounters.Kind.BOSS: "res://data/enemies/dreadnought.tres",
	Encounters.Kind.MIRROR: "res://data/enemies/mirror.tres",
	Encounters.Kind.WEAVER: "res://data/enemies/weaver.tres",
	Encounters.Kind.FURNACE: "res://data/enemies/furnace.tres",
	Encounters.Kind.WYRM: "res://data/enemies/wyrm.tres",
	Encounters.Kind.LODESTONE: "res://data/enemies/lodestone.tres",
}

@export var wave_set: WaveSet
@export var spawn_warning_time: float = 0.8
const CLOUD_DRIFT := Vector2(0.012, 0.006)
const FLIGHT_TIME := 2.6   ## seconds from one sector to the next

@export var sector_heal: float = 0.35  ## share of max hull repaired after a sector boss
@export var fight_heal: float = 12.0   ## repaired after a won fight, not after each wave

var _player: Player
var _hud: Hud
var _alive: int = 0
var _pending_groups: int = 0
var _wave_cleared_sent: bool = false
var _restart_ready: bool = false
var _env_lighting: EnvLighting
var _screens: RunScreens
var _menus: Menus
var _endless: bool = false
var _fight_waves: Array[WaveData] = []
var _fight_pos: int = 0
var _encounter: Dictionary = {}   ## the current stop: {kind, elite, reward}
var _fight_scrap_start: int = 0
var _look: Dictionary = {}
var _env: Environment
var _sun: DirectionalLight3D
var _cloud_mat: ShaderMaterial
var _grid_mat: ShaderMaterial
var _edge_mat: StandardMaterial3D
var _buoy_mat: StandardMaterial3D
var _cloud_offset: Vector2 = Vector2.ZERO
var _cloud_rush: float = 0.0   ## 1 while flying to the next sector
var _scrap_part: float = 0.0   ## scrap earned but not yet a whole piece


func _ready() -> void:
	Game.reset_run()
	_build_environment()
	_build_arena_edge()
	_set_look(Sectors.info(0).look)

	_player = PLAYER_SCENE.instantiate()
	add_child(_player)
	_player.global_position = Vector3.ZERO
	_player.reset_physics_interpolation()
	_player.type_started.connect(func(type: int) -> void:
		_hud.show_message("MAIN PATH %s: %s" % [Upgrades.TYPE_NAMES[type], Upgrades.DRIVE_DESC[type]]))
	_player.type_mastered.connect(func(type: int) -> void:
		_hud.show_message("%s MASTERY: %s" % [Upgrades.TYPE_NAMES[type], Upgrades.MASTERY_DESC[type]]))

	var cam := FollowCamera.new()
	add_child(cam)
	cam.make_current()

	_hud = Hud.new()
	add_child(_hud)
	_hud.bind_player(_player)
	_screens = RunScreens.new()
	add_child(_screens)
	_menus = Menus.new()
	_menus.player = _player
	_menus.can_pause = func() -> bool: return not _player.is_dead and not _restart_ready
	_menus.play_pressed.connect(func() -> void: _open_with(&"run"))
	_menus.tutorial_pressed.connect(func() -> void: _open_with(&"tutorial"))
	add_child(_menus)

	Game.enemy_killed.connect(_on_enemy_killed)
	Game.player_died.connect(_on_player_died)
	var seed_value := 0
	var start_stop := 1
	var start_sector := 1
	var test_upgrades: PackedStringArray = []
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--start-wave="):
			_endless = true
			Game.wave = maxi(int(arg.get_slice("=", 1)) - 1, 0)
		elif arg.begins_with("--seed="):
			seed_value = int(arg.get_slice("=", 1))
		elif arg.begins_with("--start-stop="):
			start_stop = int(arg.get_slice("=", 1))
		elif arg.begins_with("--start-sector="):
			start_sector = clampi(int(arg.get_slice("=", 1)), 1, Encounters.SECTORS)
		elif arg.begins_with("--upgrades="):
			test_upgrades = arg.get_slice("=", 1).split(",", false)
	if "--autopilot" in OS.get_cmdline_user_args():
		var pilot := Autopilot.new()
		pilot.player = _player
		add_child(pilot)
	if _endless:
		if wave_set == null:
			wave_set = load(DEFAULT_WAVES_PATH)
		_start_next_wave.call_deferred()
		return
	# Any test flag goes straight to a run.
	if Game.mode == &"":
		Game.mode = &"run" if not OS.get_cmdline_user_args().is_empty() else &"title"
		for m: String in ["title", "tutorial"]:
			if "--" + m in OS.get_cmdline_user_args():
				Game.mode = StringName(m)
	if Game.mode == &"run":
		Game.run = RunState.new(seed_value)
		# Testing: start further along the route, with chosen upgrades.
		if start_stop > 1 or start_sector > 1:
			Game.run.stop = (start_sector - 1) * Encounters.STOPS + mini(start_stop, Encounters.STOPS) - 2
			Game.run.stops_cleared = Game.run.stop + 1
			_set_look(Sectors.info(start_sector - 1).look)
		for id in test_upgrades:
			if Upgrades.CATALOGUE.has(StringName(id)):
				Upgrades.apply(_player, StringName(id))
		_hud.set_run_info(Game.run)
		_choose_next.call_deferred()
	else:
		_open_with.call_deferred(Game.mode)


## Shows the title, or starts the tutorial or a run in the arena that is already flying.
func _open_with(mode: StringName) -> void:
	Game.mode = mode
	Sound.music(&"calm", 0)
	match mode:
		&"title":
			_player.process_mode = Node.PROCESS_MODE_DISABLED
			_hud.show_run_info(false)
			_player.show_gauge(false)
			(Game.camera as FollowCamera).frame_offset = Vector3(-7.0, 0.0, 0.0)   # the ship on the right, beside the menu
			_menus.show_title()
			return
		&"tutorial":
			_hud.show_run_info(false)
			await _take_off()
			var lessons := Tutorial.new()
			lessons.arena = self
			lessons.player = _player
			lessons.finished.connect(func() -> void: _open_with(&"run"))
			add_child(lessons)
		_:
			await _take_off()
			_player.health = _player.max_health
			_player.dash_energy = float(_player.max_dash_charges)
			_player.refresh_signals()
			Game.kills = 0
			_alive = 0
			Game.run = RunState.new()
			_hud.show_run_info(true)
			_hud.set_run_info(Game.run)
			_choose_next()


## Gives the player the controls. Waits a moment, so the click on a button is not a dash.
func _take_off() -> void:
	(Game.camera as FollowCamera).frame_offset = Vector3.ZERO
	await get_tree().create_timer(0.2, false).timeout
	_player.process_mode = Node.PROCESS_MODE_INHERIT



func _unhandled_input(event: InputEvent) -> void:
	if _screens.is_open:
		return
	if not _restart_ready:
		return
	if event.is_action_pressed("restart"):
		Game.restart()


# --- Run flow -------------------------------------------------------------------------

## Orbs with the next encounters appear around the player; dashing through one picks it.
func _choose_next() -> void:
	var run := Game.run
	Sound.music(&"calm", Encounters.sector_of(run.stop + 1))
	_hud.show_next_stop(run)
	var ring := EncounterRing.new()
	ring.player = _player
	ring.offers = run.next_offers()
	ring.focus_changed.connect(func(offer: Dictionary) -> void: _screens.show_choice_info(offer, _player))
	ring.picked.connect(_on_orb_picked)
	_screens.show_choice(run)
	_hud.show_hint(false)
	add_child(ring)


func _on_orb_picked(offer: Dictionary) -> void:
	_screens.hide_choice()
	_hud.show_hint(true)
	# A beat for the orb's burst and the dash to finish.
	await get_tree().create_timer(0.7, false).timeout
	_enter_stop(offer)


func _enter_stop(encounter: Dictionary) -> void:
	var run := Game.run
	run.enter(encounter)
	_encounter = encounter
	Game.set_threat(Encounters.threat_level(run.stop))
	_hud.set_run_info(run)
	match int(encounter.kind):
		var kind when Encounters.is_boss(kind):
			_start_boss()
		Encounters.Kind.SHOP:
			_screens.show_shop(run, _player, Upgrades.roll_each_type(_player.upgrades, 0.45, run.rng), _stop_done)
		Encounters.Kind.REPAIR:
			_screens.show_repair(_player, _stop_done)
		Encounters.Kind.EVENT:
			_run_event()
		_:
			_start_fight(Encounters.wave_count(run.stop, encounter.elite))


func _stop_done(_result: Variant = null) -> void:
	Game.run.stops_cleared += 1
	_hud.set_run_info(Game.run)
	_choose_next()


func _start_fight(wave_count: int) -> void:
	var run := Game.run
	_fight_waves = Encounters.build_waves(_encounter.kind, run.stop, _encounter.elite, wave_count, run.rng)
	_fight_pos = 0
	Sound.music(&"fight", run.sector())
	_fight_scrap_start = run.scrap_earned
	_set_up_sector_hazard()
	_start_wave(_fight_waves[0], 1.0)


func _start_boss() -> void:
	_fight_waves = []
	_fight_pos = 0
	_fight_scrap_start = Game.run.scrap_earned
	_remove_hazards()
	_set_up_sector_hazard()
	Game.wave += 1
	Game.wave_title = Encounters.INFO[_encounter.kind].name
	_wave_cleared_sent = false
	Sound.music(&"boss")
	Sound.play(&"boss")
	Game.wave_started.emit(Game.wave)
	_pending_groups = 1
	# Opposite side of the arena from the player, far enough that the long hull starts clear.
	var p := -_player.global_position.normalized() * 17.0 if _player.global_position.length() > 1.0 else Vector3(0, 0, -17)
	var boss := await _spawn_enemy(load(BOSS_PATHS[_encounter.kind]), p, 1.6)
	_pending_groups = 0
	if boss != null:
		_hud.bind_boss(boss as Boss)
	_check_wave_cleared()


func _fight_won() -> void:
	Sound.music(&"calm", Game.run.sector())
	_remove_hazards()
	# Nothing left over may hurt the player while they choose where to go next.
	for group: String in ["mines", "enemy_bullets"]:
		for n: Node3D in get_tree().get_nodes_in_group(group):
			Fx.burst(self, n.global_position, Color(1.0, 0.6, 0.3), 6, 5.0, 0.1)
			n.queue_free()
	var run := Game.run
	if Encounters.is_boss(_encounter.kind):
		run.stops_cleared += 1
		run.won = run.is_last_sector()
		await get_tree().create_timer(2.5, false).timeout
		if _player.is_dead:
			return
		if run.won:
			_end_run(true)
		else:
			_sector_cleared()
		return
	var elite: bool = _encounter.elite
	var type: int = _encounter.reward
	run.add_scrap(25 if elite else 12)
	_player.heal(fight_heal + (6.0 if _player.mastered(Upgrades.Type.HULL) else 0.0)
		+ (4.0 if _player.has_upgrade(&"reinforced_hull") >= 2 else 0.0))
	_player.refund_dash(float(_player.max_dash_charges))   # full tank for the orbs
	var earned := run.scrap_earned - _fight_scrap_start
	await get_tree().create_timer(1.2, false).timeout
	if _player.is_dead:
		return
	var choices := Upgrades.roll(3, _player.upgrades, 0.5 if elite else 0.2, run.rng, type)
	var kind_name := "%s UPGRADE" % Upgrades.TYPE_NAMES[type] if type >= 0 else "UPGRADE"
	_screens.show_reward("ELITE DOWN" if elite else "FIGHT WON", "+%d scrap  ·  Pick your %s" % [earned, kind_name],
		choices, _player, 10, func(id: StringName) -> void:
			if id == &"":
				run.add_scrap(10)
			_stop_done())


## A sector boss is down: repairs, a rare upgrade, then the flight to the next sector.
func _sector_cleared() -> void:
	var run := Game.run
	var repaired := roundi(minf(_player.max_health * sector_heal, _player.max_health - _player.health))
	_player.heal(_player.max_health * sector_heal)
	run.add_scrap(30)
	var next := Sectors.info(run.sector() + 1)
	_screens.show_reward("%s CLEARED" % Sectors.info(run.sector()).name,
		"+30 scrap  ·  +%d hull  ·  Pick an upgrade for the flight to %s" % [repaired, next.name],
		Upgrades.roll_boss_reward(_player.upgrades, run.rng), _player, 25, func(id: StringName) -> void:
			if id == &"":
				run.add_scrap(25)
			_fly_to_next_sector())


func _fly_to_next_sector() -> void:
	var run := Game.run
	var sector := run.sector() + 1
	var from: Dictionary = _look
	var to: Dictionary = Sectors.info(sector).look
	_hud.set_run_info(run)
	_hud.show_sector(sector)
	_player.refund_dash(float(_player.max_dash_charges))
	Game.shake(0.3)
	var tw := create_tween()
	Sound.play(&"wind", null, 4.0, 0.7)
	tw.tween_method(func(t: float) -> void:
		_cloud_rush = sin(t * PI)
		_set_look(Sectors.blend(from, to, smoothstep(0.15, 0.85, t))), 0.0, 1.0, FLIGHT_TIME)
	await tw.finished
	_cloud_rush = 0.0
	if not _player.is_dead:
		_choose_next()


func _run_event() -> void:
	var run := Game.run
	var events := ["derelict", "tinkerer", "beacon", "ion_storm"]
	var id: String = events[run.rng.randi() % events.size()]
	var ev: Dictionary
	match id:
		"derelict":
			ev = {"title": "DERELICT FREIGHTER", "text": "A gutted freighter drifts in the clouds, its cargo bay still sealed. Cutting it open will be messy.",
				"options": [{"label": "Cut it open", "desc": "+30 scrap. Take 15 hull damage."}, {"label": "Fly on", "desc": "Nothing happens."}]}
		"tinkerer":
			ev = {"title": "BLACK-MARKET TINKERER", "text": "A tinkerer in a patched-up skiff offers to bolt something experimental onto your hull. No refunds.",
				"options": [{"label": "Pay 50 scrap", "desc": "Get a random rare upgrade. You have %d scrap." % run.scrap, "enabled": run.scrap >= 50}, {"label": "Decline", "desc": "Nothing happens."}]}
		"beacon":
			ev = {"title": "DISTRESS BEACON", "text": "A beacon pings from a cloud bank. Could be survivors with something to trade. Could be bait.",
				"options": [{"label": "Answer it", "desc": "Fight an ambush. Win a rare upgrade pick."}, {"label": "Ignore it", "desc": "Nothing happens."}]}
		_:
			ev = {"title": "ION STORM", "text": "A charged storm front blocks the route. Riding through it would scorch the hull, but the charge could tune your capacitors.",
				"options": [{"label": "Ride it out", "desc": "Take 20 hull damage. " + ("Get Fast Recharge: charges refill 25% faster." if _player.has_upgrade(&"fast_recharge") == 0 else "Get 20 scrap.")}, {"label": "Go around", "desc": "Nothing happens."}]}
	_screens.show_event(ev, _resolve_event.bind(id))


func _resolve_event(choice: int, id: String) -> void:
	var run := Game.run
	var player := _player
	if choice != 0:
		_stop_done()
		return
	match id:
		"derelict":
			run.add_scrap(30)
			player.lose_hull(15.0)
			_stop_done()
		"tinkerer":
			run.scrap -= 50
			var pick := Upgrades.roll(1, player.upgrades, 1.0, run.rng)
			if not pick.is_empty():
				Upgrades.apply(player, pick[0])
				_hud.show_message("%s: %s" % [Upgrades.info(pick[0]).name, Upgrades.describe_owned(pick[0], player.upgrades)])
			_stop_done()
		"beacon":
			# An ambush: a short elite fight with a random upgrade type as the prize.
			_encounter = {"kind": Encounters.FIGHTS[run.rng.randi() % Encounters.FIGHTS.size()], "elite": true,
				"reward": Upgrades.TYPES[run.rng.randi() % Upgrades.TYPES.size()]}
			_start_fight(2)
		_:
			player.lose_hull(20.0)
			if player.has_upgrade(&"fast_recharge") == 0:
				Upgrades.apply(player, &"fast_recharge")
			else:
				run.add_scrap(20)
			_stop_done()


func _end_run(won: bool) -> void:
	var run := Game.run
	var best := run.record_result(Game.kills)
	var hits := int(_player.stats.prow_hits)
	var tiles := [
		["%d / %d" % [run.stops_cleared, Encounters.TOTAL], "stops cleared"],
		[Game.kills, "kills"],
		["%d%%" % roundi(100.0 * int(_player.stats.full_hits) / maxf(hits, 1.0)), "perfect hits"],
		["x%d" % int(_player.stats.get("best_chain", 0)), "best chain"],
		[run.scrap_earned, "scrap earned"],
		[run.elapsed_text(), "time"],
	]
	var best_line := "Best run: %d stops, %d kills. Won %d of %d runs." % [best.best_stops, best.best_kills, best.wins, best.runs]
	var subtitle := "Sector %d of %d, %s" % [run.sector() + 1, Encounters.SECTORS, Sectors.info(run.sector()).name]
	if won:
		subtitle = ("The Lodestone is broken." if _encounter.kind == Encounters.Kind.LODESTONE else "The Weaver is unstrung.") + " All three sectors are clear."
	Sound.play(&"win" if won else &"lose")
	_screens.show_end(won, subtitle, tiles, _player, best_line, Game.restart)


# --- Waves -------------------------------------------------------------------------

## Endless test mode (--start-wave=N): every wave in order, looping.
func _start_next_wave() -> void:
	if _player.is_dead:
		return
	var index := Game.wave
	_start_wave(wave_set.get_wave(index), wave_set.count_multiplier(index))


func _start_wave(wave: WaveData, count_mult: float) -> void:
	if _player.is_dead:
		return
	Game.wave += 1
	_wave_cleared_sent = false
	Game.wave_title = wave.title
	Sound.play(&"wave")
	Game.wave_started.emit(Game.wave)
	_hud.set_fight_progress(_fight_pos + 1, _fight_waves.size())
	_set_up_hazards(wave)
	_pending_groups = wave.groups.size()
	for group in wave.groups:
		_spawn_group(group, count_mult)


func _spawn_group(group: SpawnGroup, count_mult: float) -> void:
	if group.delay > 0.0:
		await get_tree().create_timer(group.delay, false).timeout
	if _player.is_dead:
		return
	var points := _formation_points(group.formation, ceili(group.count * count_mult))
	for p in points:
		_spawn_enemy(group.enemy, p)
		await get_tree().create_timer(0.08, false).timeout
	_pending_groups -= 1
	_check_wave_cleared()


func _formation_points(formation: SpawnGroup.Formation, count: int) -> Array[Vector3]:
	var points: Array[Vector3] = []
	match formation:
		SpawnGroup.Formation.CLUSTER:
			var center := _pick_spawn_point()
			for i in count:
				var a := TAU * float(i) / float(count) + randf() * 0.3
				var r := 1.2 + 0.9 * float(i % 3)
				points.append(_clamp_to_arena(center + Vector3(cos(a) * r, 0.0, sin(a) * r)))
		SpawnGroup.Formation.EDGE:
			# Spread around the rim, starting on the side away from the player.
			var away := -_player.global_position
			var base := atan2(away.z, away.x) if away.length() > 1.0 else randf() * TAU
			for i in count:
				var a := base + (float(i) - float(count - 1) * 0.5) * 0.7
				var r := Game.ARENA_RADIUS * 0.82
				points.append(Vector3(cos(a) * r, 0.0, sin(a) * r))
		_:
			for i in count:
				points.append(_pick_spawn_point())
	return points


func _clamp_to_arena(p: Vector3) -> Vector3:
	var limit := Game.ARENA_RADIUS * 0.85
	return p.limit_length(limit)


func _pick_spawn_point() -> Vector3:
	var best := Vector3.ZERO
	for attempt in 12:
		var angle := randf() * TAU
		var r := randf_range(Game.ARENA_RADIUS * 0.45, Game.ARENA_RADIUS * 0.8)
		var p := Vector3(cos(angle) * r, 0.0, sin(angle) * r)
		best = p
		if p.distance_to(_player.global_position) > 12.0:
			break
	return best


func _spawn_enemy(enemy_data: EnemyData, pos: Vector3, warning: float = -1.0) -> Enemy:
	_alive += 1
	var t := spawn_warning_time if warning < 0.0 else warning
	Fx.spawn_marker(self, pos, t)
	await get_tree().create_timer(t, false).timeout
	if _player.is_dead:
		return null
	return spawn_enemy_now(enemy_data, pos, false)


## Spawns a ship immediately (e.g. drones launched by the boss). `count_it` adds it to
## the ships the wave waits for (already done by _spawn_enemy).
func spawn_enemy_now(enemy_data: EnemyData, pos: Vector3, count_it: bool = true) -> Enemy:
	if count_it:
		_alive += 1
	var enemy: Enemy = enemy_data.scene.instantiate()
	enemy.data = enemy_data
	if enemy is Boss and Game.run != null:
		enemy.health_multiplier = Encounters.BOSS_HULL[Game.run.sector()]
	elif Game.run != null and not enemy is Boss:
		enemy.veteran = Encounters.roll_veteran(enemy_data.id, Game.run.stop)
		if enemy.veteran != &"" and not Game.run.met.has(enemy.veteran):
			Game.run.met[enemy.veteran] = true
			_hud.show_message(Encounters.VETERAN_DESC[enemy.veteran])
	add_child(enemy)
	enemy.global_position = pos
	# Face the player so ships don't spawn showing their backs.
	var to_player := _player.global_position - pos
	enemy.rotation.y = atan2(-to_player.x, -to_player.z)
	enemy.reset_physics_interpolation()
	return enemy


# --- Hazards ------------------------------------------------------------------------

func _set_up_hazards(wave: WaveData) -> void:
	for h in get_tree().get_nodes_in_group("hazards"):
		h.call("remove")
	var placed: Array[Vector3] = []
	for v in get_tree().get_nodes_in_group("vents"):
		placed.append((v as Node3D).global_position)
	for i in wave.rocks:
		var p := _hazard_point(placed, 6.0, Game.ARENA_RADIUS * 0.8)
		placed.append(p)
		var rock: FloatingRock = ROCK_SCENE.instantiate()
		rock.radius = randf_range(1.2, 2.2)
		add_child(rock)
		rock.global_position = p
		rock.reset_physics_interpolation()
	for i in wave.storms:
		var p := _hazard_point(placed, 9.0, Game.ARENA_RADIUS * 0.55)
		placed.append(p)
		var storm: StormCell = STORM_SCENE.instantiate()
		add_child(storm)
		storm.global_position = p


## The hazard that belongs to the sector. Stays in place for the whole fight.
func _set_up_sector_hazard() -> void:
	var run := Game.run
	if not Encounters.has_sector_hazard(_encounter.kind, run.stop):
		return
	var spots: Array[Vector3] = []
	match int(Sectors.info(run.sector()).hazard):
		Sectors.Hazard.JET:
			var jet := JetStream.new()
			var a := randf() * TAU
			jet.dir = Vector3(cos(a), 0.0, sin(a))
			jet.position = Vector3(-jet.dir.z, 0.0, jet.dir.x) * randf_range(4.0, 10.0) * (1.0 if randf() < 0.5 else -1.0)
			add_child(jet)
		Sectors.Hazard.VENTS:
			for i in 5:
				var vent := FireVent.new()
				vent.position = _hazard_point(spots, 10.0, Game.ARENA_RADIUS * 0.75)
				spots.append(vent.position)
				add_child(vent)
		_:
			for i in 2:
				var fence := ArcFence.new()
				fence.position = _hazard_point(spots, 15.0, Game.ARENA_RADIUS * 0.55)
				fence.turn *= 1.0 if i == 0 else -1.0
				spots.append(fence.position)
				add_child(fence)


func _remove_hazards() -> void:
	for group: String in ["hazards", "sector_hazards"]:
		for h in get_tree().get_nodes_in_group(group):
			h.call("remove")


## A point away from the player and from already placed hazards.
func _hazard_point(placed: Array[Vector3], spacing: float, max_r: float) -> Vector3:
	var best := Vector3.ZERO
	for attempt in 30:
		var a := randf() * TAU
		var r := sqrt(randf()) * max_r
		var p := Vector3(cos(a) * r, 0.0, sin(a) * r)
		best = p
		if p.distance_to(_player.global_position) < 8.0:
			continue
		var ok := true
		for q in placed:
			if p.distance_to(q) < spacing:
				ok = false
				break
		if ok:
			return p
	return best


func _on_enemy_killed(enemy: Node3D, _cause: StringName) -> void:
	if enemy is Boss:
		Sound.play(&"explosion", null, 2.0, 0.8)
	_alive -= 1
	if Game.run != null:
		var e := enemy as Enemy
		var threat := e.data.threat if e != null and e.data != null else 1
		_scrap_part += threat * 0.5 * (1.25 if _player.has_upgrade(&"salvager") > 0 else 1.0)
		Game.run.add_scrap(int(_scrap_part))
		_scrap_part -= int(_scrap_part)
		_hud.set_run_info(Game.run)
	_check_wave_cleared()


func _check_wave_cleared() -> void:
	if Game.run == null and not _endless:
		return   # the tutorial keeps its own count
	# Later in the run the next wave does not wait for the last stragglers.
	var more_waves := not _endless and _fight_pos + 1 < _fight_waves.size()
	var may_fly := Encounters.OVERLAP_SHIPS if more_waves and Game.run.stop >= Encounters.OVERLAP_FROM else 0
	if _alive > may_fly or _pending_groups > 0 or _player.is_dead or _wave_cleared_sent:
		return
	_wave_cleared_sent = true
	if _alive > 0:
		_hud.show_message("REINFORCEMENTS INCOMING")
	else:
		Game.wave_cleared.emit(Game.wave)
		for m in get_tree().get_nodes_in_group("mines"):
			(m as Mine).fizzle()
	if _endless:
		await get_tree().create_timer(1.6, false).timeout
		_start_next_wave()
		return
	_fight_pos += 1
	if _fight_pos < _fight_waves.size():
		await get_tree().create_timer(1.6, false).timeout
		_start_wave(_fight_waves[_fight_pos], 1.0)
	else:
		_fight_won()


func _on_player_died() -> void:
	await get_tree().create_timer(1.4, true, false, true).timeout
	_restart_ready = true
	if Game.run != null:
		_end_run(false)
	else:
		_screens.show_end(false, "", [[Game.wave, "wave"], [Game.kills, "kills"]], _player, "", Game.restart)


# --- World -------------------------------------------------------------------------

func _process(delta: float) -> void:
	_cloud_offset += (CLOUD_DRIFT + Vector2(0.0, -1.5) * _cloud_rush) * delta
	_cloud_mat.set_shader_parameter("offset", _cloud_offset)


## Colors the whole world. See Sectors.TABLE.
func _set_look(look: Dictionary) -> void:
	_look = look
	_env.background_color = look.background
	_env.ambient_light_color = look.ambient
	_sun.light_color = look.sun
	_cloud_mat.set_shader_parameter("deep_color", look.deep)
	_cloud_mat.set_shader_parameter("mid_color", look.mid)
	_cloud_mat.set_shader_parameter("light_color", look.light)
	_cloud_mat.set_shader_parameter("vein_color", look.vein)
	_cloud_mat.set_shader_parameter("thread_color", look.thread)
	_grid_mat.set_shader_parameter("line_color", look.grid)
	_edge_mat.albedo_color = Color(look.edge, 0.55)
	_buoy_mat.albedo_color = look.buoy


func _build_environment() -> void:
	var env := Environment.new()
	_env = env
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.8
	env.glow_bloom = 0.1
	env.glow_hdr_threshold = 1.0
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	_sun = sun
	sun.light_energy = 1.3
	sun.rotation_degrees = Vector3(-55.0, 35.0, 0.0)
	sun.shadow_enabled = false
	add_child(sun)

	var clouds := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(500, 500)
	clouds.mesh = plane
	var mat := ShaderMaterial.new()
	mat.shader = CLOUD_SHADER
	_cloud_mat = mat
	mat.set_shader_parameter("arena_radius", Game.ARENA_RADIUS)
	clouds.material_override = mat
	clouds.position = Vector3(0.0, -12.0, 0.0)
	add_child(clouds)
	_env_lighting = EnvLighting.new()
	add_child(_env_lighting)
	_env_lighting.materials.append(mat)


func _build_arena_edge() -> void:
	# Glowing boundary ring: beyond it ships fall into the clouds.
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = Game.ARENA_RADIUS - 0.12
	torus.outer_radius = Game.ARENA_RADIUS + 0.12
	torus.rings = 128
	torus.ring_segments = 4
	ring.mesh = torus
	ring.scale = Vector3(1.0, 0.3, 1.0)
	ring.position = Vector3(0.0, -0.6, 0.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_edge_mat = mat
	ring.material_override = mat
	add_child(ring)

	# Marker buoys around the edge for a sense of scale and motion.
	var buoy_mesh := CylinderMesh.new()
	buoy_mesh.top_radius = 0.18
	buoy_mesh.bottom_radius = 0.3
	buoy_mesh.height = 0.6
	buoy_mesh.radial_segments = 6
	var buoy_mat := ShipMeshes.make_glow_material(Color.WHITE, 1.0)
	_buoy_mat = buoy_mat
	var count := 36
	for i in count:
		var a := TAU * float(i) / float(count)
		var b := MeshInstance3D.new()
		b.mesh = buoy_mesh
		b.material_override = buoy_mat
		b.position = Vector3(cos(a) * Game.ARENA_RADIUS, -0.5, sin(a) * Game.ARENA_RADIUS)
		add_child(b)

	# Faint grid under the play area so movement reads clearly.
	var grid := MeshInstance3D.new()
	var gplane := PlaneMesh.new()
	gplane.size = Vector2(Game.ARENA_RADIUS * 2.0, Game.ARENA_RADIUS * 2.0)
	grid.mesh = gplane
	grid.position = Vector3(0.0, -1.0, 0.0)
	var gmat := ShaderMaterial.new()
	var gshader := Shader.new()
	gshader.code = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform float radius = 28.0;
uniform vec3 line_color = vec3(0.35, 0.6, 0.9);
uniform vec4 flash_pos[13];
uniform vec4 flash_col[13];
uniform int light_count = 0;
// Bends in the floor and the clouds: center xz, radius, strength. Above 0 is a wave crest at
// that radius, below 0 a pull toward the center. See EnvLighting.
uniform vec4 warp[5];
uniform int warp_count = 0;
varying vec3 wp;
vec2 bend(vec2 p, float reach) {
	for (int i = 0; i < warp_count; i++) {
		float s = warp[i].w;
		vec2 d = p - warp[i].xy;
		float l = length(d) + 0.001;
		float r = warp[i].z * reach;
		float x = (l - r) / (1.7 * reach);
		float amount = s > 0.0 ? s * exp(-x * x) : s * (1.0 - smoothstep(0.0, r, l)) * min(l, 1.0);
		p -= d / l * amount * reach;
	}
	return p;
}
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 cell = bend(wp.xz, 1.0) / 4.0;
	vec2 g = abs(fract(cell - 0.5) - 0.5) / fwidth(cell);
	float line = 1.0 - min(min(g.x, g.y), 1.0);
	float d = length(wp.xz);
	float fade = smoothstep(radius, radius - 6.0, d);
	vec3 glow = vec3(0.0);
	for (int i = 0; i < light_count; i++) {
		float r = flash_pos[i].w;
		float fall = 1.0 - smoothstep(0.0, r, distance(wp.xz, flash_pos[i].xz));
		glow += flash_col[i].rgb * fall * fall;
	}
	// Flashes make the grid lines flare and wash the floor faintly.
	ALBEDO = line_color * line * fade * 0.35 + glow * (line * 3.0 + 0.25) * fade;
	ALPHA = 1.0;
}
"""
	gmat.shader = gshader
	_grid_mat = gmat
	gmat.set_shader_parameter("radius", Game.ARENA_RADIUS)
	grid.material_override = gmat
	add_child(grid)
	_env_lighting.materials.append(gmat)
