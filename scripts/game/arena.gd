class_name Arena
extends Node3D
## The course of a run. The player picks each encounter by dashing through an orb (fights, shop,
## repair, trials), and at the end of each sector waits a boss. After it everything dissolves and
## the next sector takes shape around the same ship. Its nodes (see main.tscn) do the work:
##  World    ground, sky and light of the sector, and the jump to the next one
##  Spawner  the ships of a fight, wave by wave
##  Hazards  the traps

## Loaded on use: preloading ship data here would close a load cycle (data -> ship -> arena).
const BOSS_PATHS := {
	Encounters.Kind.BOSS: "res://data/enemies/dreadnought.tres",
	Encounters.Kind.MIRROR: "res://data/enemies/mirror.tres",
	Encounters.Kind.WEAVER: "res://data/enemies/weaver.tres",
	Encounters.Kind.FURNACE: "res://data/enemies/furnace.tres",
	Encounters.Kind.WYRM: "res://data/enemies/wyrm.tres",
	Encounters.Kind.LODESTONE: "res://data/enemies/lodestone.tres",
}
const BOSS_HULL := 20.0        ## the ship grows with every sector boss
const BOSS_SCRAP := 30
const TEST_WAVES := "res://data/waves/test_arena.tres"

@export var sector_heal: float = 0.5  ## share of max hull repaired after a sector boss
@export var fight_heal: float = 12.0   ## repaired after a won fight, not after each wave

@onready var world: World = $World
@onready var spawner: WaveSpawner = $Spawner
@onready var hazards: HazardField = $Hazards
@onready var _player: Player = $Player
@onready var _camera: FollowCamera = $Camera
@onready var _hud: Hud = $Hud
@onready var _screens: RunScreens = $Screens
@onready var _menus: Menus = $Menus

var _encounter: Dictionary = {}   ## the current stop: {kind, elite, reward}
var _fight_scrap_start: int = 0
var _restart_ready: bool = false
var _is_loading: bool = false
var _trial: Trial = null


func _enter_tree() -> void:
	Game.reset_run()   # before any of the nodes below gets ready


func _ready() -> void:
	_hud.bind_player(_player)
	_menus.player = _player
	_menus.can_pause = func() -> bool: return not _is_loading and not _player.is_dead and not _restart_ready
	_menus.play_pressed.connect(_open.bind(&"run"))
	_menus.tutorial_pressed.connect(_open.bind(&"tutorial"))
	spawner.wave_started.connect(_on_wave_started)
	spawner.announced.connect(_hud.show_message)
	spawner.cleared.connect(_fight_won)
	Game.enemy_killed.connect(_on_enemy_killed)
	Game.player_died.connect(_on_player_died)

	var options := RunOptions.new()
	if options.autopilot:
		var pilot := Autopilot.new()
		pilot.player = _player
		add_child(pilot)
	if DebugPicks.is_allowed():
		var debug := DebugMenu.new()
		debug.player = _player
		debug.can_open = func() -> bool: return not _is_loading
		add_child(debug)
	if WarmUp.is_needed(options.args):
		var warm_up := WarmUp.new()
		add_child(warm_up)
		_is_loading = true
		_player.process_mode = Node.PROCESS_MODE_DISABLED
		await warm_up.run()
		_player.process_mode = Node.PROCESS_MODE_INHERIT
		_is_loading = false
	if options.start_wave > 0:
		Game.wave = options.start_wave - 1
		spawner.start_endless.call_deferred(load(TEST_WAVES))
		return
	if Game.mode == &"":
		Game.mode = options.first_screen()
	if Game.mode == &"run":
		_start_run(options)
	else:
		_open.call_deferred(Game.mode)


func _unhandled_input(event: InputEvent) -> void:
	if _restart_ready and not _screens.is_open and event.is_action_pressed("restart"):
		Game.restart()


# --- Title, tutorial, run ---------------------------------------------------------------

func _start_run(options: RunOptions) -> void:
	if options.ship != &"":
		Hangar.outfit(_player, options.ship)
	else:
		await _pick_ship()
	_begin_run(options)


func _begin_run(options: RunOptions) -> void:
	Game.run = RunState.new(options.run_seed)
	options.skip_ahead(Game.run)
	world.set_look(Sectors.info(options.start_sector - 1).look)
	for id in options.upgrades:
		if Upgrades.CATALOGUE.has(StringName(id)):
			Upgrades.apply(_player, StringName(id))
	for sector in options.start_sector - 1:
		_grow_ship(Encounters.BOSSES[sector][0])
	DebugPicks.give(_player)
	_hud.set_run_info(Game.run)
	var first := DebugPicks.first_encounter()
	if first.is_empty():
		_choose_next.call_deferred()
	else:
		_enter_stop.call_deferred(first)


## Asks for the ship, if this player has more than the first one.
func _pick_ship() -> void:
	var ships := Hangar.unlocked()
	if ships.size() < 2:
		return
	if not is_node_ready():
		await ready
	_player.look.show_gauge(false)
	_hud.show_run_info(false)
	_screens.show_ships(ships, Hangar.last())
	var id: StringName = await _screens.ship_picked
	Hangar.remember(id)
	Hangar.outfit(_player, id)
	_player.look.show_gauge(true)
	_hud.show_run_info(true)


## Shows the title, or starts the tutorial or a run in the arena that is already there.
func _open(mode: StringName) -> void:
	Game.mode = mode
	Sound.music(&"calm", 0)
	_hud.show_run_info(mode == &"run")
	match mode:
		&"title":
			_player.process_mode = Node.PROCESS_MODE_DISABLED
			_player.look.show_gauge(false)
			_camera.frame_offset = Vector3(-7.0, 0.0, 0.0)   # the ship on the right, beside the menu
			_menus.show_title()
		&"tutorial":
			await _take_controls()
			var lessons := Tutorial.new()
			lessons.arena = self
			lessons.player = _player
			lessons.finished.connect(_open.bind(&"run"))
			add_child(lessons)
		_:
			await _pick_ship()
			await _take_controls()
			_player.hull.health = _player.hull.max_health
			_player.energy.pips = float(_player.energy.max_pips)
			Game.kills = 0
			spawner.reset()
			_begin_run(RunOptions.new())


## Gives the player the controls. Waits a moment, so the click on a button is not a dash.
func _take_controls() -> void:
	_camera.frame_offset = Vector3.ZERO
	await get_tree().create_timer(0.2, false).timeout
	_player.process_mode = Node.PROCESS_MODE_INHERIT


# --- From stop to stop ------------------------------------------------------------------

## Orbs with the next encounters appear around the player; dashing through one picks it.
func _choose_next() -> void:
	var run := Game.run
	Sound.music(&"calm", Encounters.sector_of(run.stop + 1))
	_hud.show_next_stop(run)
	var ring := EncounterRing.new()
	ring.player = _player
	ring.offers = run.next_offers(_player.upgrades)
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
			_screens.show_shop(run, _player, DebugPicks.offer(Upgrades.roll_each_type(_player.upgrades, 0.45, run.rng), _player.upgrades), _stop_done)
		Encounters.Kind.REPAIR:
			_screens.show_repair(_player, run.rng, _stop_done)
		Encounters.Kind.TRIAL:
			_start_trial()
		_:
			_start_fight(Encounters.wave_count(run.stop))


func _stop_done(_result: Variant = null) -> void:
	Game.run.stops_cleared += 1
	_hud.set_run_info(Game.run)
	_choose_next()


# --- Fights -----------------------------------------------------------------------------

func _start_fight(wave_count: int) -> void:
	var run := Game.run
	var waves := Encounters.build_waves(_encounter.kind, run.stop, _encounter.elite, wave_count, run.rng)
	DebugPicks.add_to_waves(waves)
	Sound.music(&"fight", run.sector())
	_fight_scrap_start = run.scrap_earned
	_set_up_sector_hazard()
	spawner.start(waves)


func _start_boss() -> void:
	_fight_scrap_start = Game.run.scrap_earned
	hazards.clear()
	_set_up_sector_hazard()
	Sound.music(&"boss")
	Sound.play(&"boss")
	var boss := await spawner.start_boss(load(BOSS_PATHS[_encounter.kind]), Encounters.INFO[_encounter.kind].name)
	if boss != null:
		_hud.bind_boss(boss)


func _set_up_sector_hazard() -> void:
	var run := Game.run
	if Encounters.has_sector_hazard(_encounter.kind, run.stop):
		hazards.set_up_sector(Sectors.info(run.sector()).hazard)


func _on_wave_started(wave: WaveData, number: int, total: int) -> void:
	_hud.set_fight_progress(number, total)
	hazards.set_up_wave(wave)
	if Game.run != null and _trial == null:
		hazards.bring_loose(Game.run.stop, number, DebugPicks.loose())


func _on_enemy_killed(enemy: Enemy, _cause: StringName) -> void:
	if enemy is Boss:
		Sound.play(&"explosion", null, 2.0, 0.8)
	if Game.run != null and _trial == null:
		Game.run.pay_for_kill(enemy.data.threat if enemy.data != null else 1)
		_hud.set_run_info(Game.run)
	spawner.ship_lost()


func _fight_won() -> void:
	var run := Game.run
	Sound.music(&"calm", run.sector())
	hazards.clear()
	_clear_leftovers()
	if Encounters.is_boss(_encounter.kind):
		run.stops_cleared += 1
		run.won = run.is_last_sector()
		var new_ship := Hangar.beat(_encounter.kind)   # at once: it stays, however this run ends
		if new_ship != &"":
			run.new_ships.append(new_ship)
		await get_tree().create_timer(2.5, false).timeout
		if _player.is_dead:
			return
		if run.won:
			_end_run(true)
		else:
			_sector_cleared()
		return
	run.add_scrap(25 if _encounter.elite else 12)
	_player.hull.heal(fight_heal + (8.0 if _player.has_upgrade(&"reinforced_hull") >= 2 else 0.0))
	_player.energy.refund(float(_player.energy.max_pips))   # full tank for the orbs
	var earned := run.scrap_earned - _fight_scrap_start
	await get_tree().create_timer(1.2, false).timeout
	if not _player.is_dead:
		_offer_reward(earned)


## Nothing left over may hurt the player while they choose where to go next.
func _clear_leftovers() -> void:
	for group: String in ["mines", "enemy_bullets"]:
		for n: Node3D in get_tree().get_nodes_in_group(group):
			Fx.burst(self, n.global_position, Color(1.0, 0.6, 0.3), 6, 5.0, 0.1)
			n.queue_free()


func _offer_reward(earned: int) -> void:
	var run := Game.run
	var elite: bool = _encounter.elite
	var type: int = _encounter.reward
	var choices := Upgrades.roll_starters(3, _player.upgrades, run.rng) if type < 0 \
		else Upgrades.roll(3, _player.upgrades, 0.5 if elite else 0.2, run.rng, type)
	choices = DebugPicks.offer(choices, _player.upgrades)
	var kind_name := "%s card" % Upgrades.TYPE_NAMES[type] if type >= 0 else "first card"
	_screens.show_reward("ELITE DOWN" if elite else "FIGHT WON", "+%d scrap  ·  Pick your %s" % [earned, kind_name],
		choices, _player, 10, func(id: StringName) -> void:
			if id == &"":
				run.add_scrap(10)
			else:
				run.last_path = Upgrades.type_of(id)
			_stop_done())


# --- Trials -----------------------------------------------------------------------------

func _start_trial() -> void:
	Sound.music(&"fight", Game.run.sector())
	_trial = Trials.create(_encounter.trial)
	_trial.arena = self
	_trial.player = _player
	_trial.sector = Game.run.sector()
	_trial.finished.connect(_trial_finished)
	add_child(_trial)


func _trial_finished(passed: bool, flawless: bool) -> void:
	_trial = null
	_player.count("trials_%s" % ("flawless" if flawless else "passed" if passed else "failed"))
	Sound.music(&"calm", Game.run.sector())
	spawner.reset()
	hazards.clear()
	_clear_leftovers()
	for e in Enemy.alive(self):
		Fx.burst(self, e.global_position, e.hit_color, 10, 9.0, 0.16)
		e.leave()
	_player.energy.fill()
	var title: String = Trials.ALL[_encounter.trial].name
	if not passed:
		_hud.show_message(title + " FAILED")
	await get_tree().create_timer(1.2, false).timeout
	if _player.is_dead:
		return
	if not passed:
		_stop_done()
		return
	var prize: StringName = _encounter.prize
	var levels := Trials.levels_won(prize, _player.upgrades, flawless)
	if flawless and levels < 2:
		Game.run.add_scrap(Trials.BONUS_SCRAP)
		_hud.show_message("Flawless: +%d scrap" % Trials.BONUS_SCRAP)
	_give_prize(title, prize, levels, flawless)


## One screen for each level won.
func _give_prize(title: String, prize: StringName, levels: int, flawless: bool) -> void:
	_screens.show_prize(title + (" FLAWLESS" if flawless else " PASSED"), prize, _player, func() -> void:
		if levels > 1:
			_give_prize(title, prize, levels - 1, flawless)
		else:
			_stop_done())


# --- The end of a sector, the end of a run ----------------------------------------------

## A sector boss is down: repairs, a bigger ship, the boss's own card and a rare one, then the jump to
## the next sector. A ship that has the boss's card already gets a second rare one.
func _sector_cleared() -> void:
	var run := Game.run
	var repaired := roundi(minf(_player.hull.max_health * sector_heal, _player.hull.max_health - _player.hull.health))
	_player.hull.heal(_player.hull.max_health * sector_heal)
	run.add_scrap(BOSS_SCRAP)
	_grow_ship(_encounter.kind)
	_hud.show_message("Your ship grows: +%d max hull" % int(BOSS_HULL))
	await get_tree().create_timer(1.6, false).timeout
	if _player.is_dead:
		return
	if not run.new_ships.is_empty() and int(Hangar.info(run.new_ships[-1]).boss) == int(_encounter.kind):
		_screens.show_unlock(run.new_ships[-1])
		await _screens.closed
	var loot := "+%d max hull  ·  %d hull repaired  ·  +%d scrap" % [int(BOSS_HULL), repaired, BOSS_SCRAP]
	var piece := Encounters.trophy(_encounter.kind)
	if _player.has_upgrade(piece) > 0:
		_pick_rare(2, 2, loot)
	else:
		_screens.show_prize("%s DESTROYED" % Encounters.INFO[_encounter.kind].name, piece, _player, _pick_rare.bind(1, 1, ""), loot)


func _pick_rare(left: int, total: int, loot: String) -> void:
	var run := Game.run
	var ask := "Pick a rare card" + (" (%d of %d)" % [total - left + 1, total] if total > 1 else "")
	_screens.show_reward("%s CLEARED" % Sectors.info(run.sector()).name, ask if loot == "" else loot + "  ·  " + ask,
		DebugPicks.offer(Upgrades.roll_boss_reward(_player.upgrades, run.rng), _player.upgrades), _player, 25, func(id: StringName) -> void:
			if id == &"":
				run.add_scrap(25)
			else:
				run.last_path = Upgrades.type_of(id)
			if left > 1:
				_pick_rare(left - 1, total, "")
			else:
				_jump_to_next_sector())


func _grow_ship(boss_kind: int) -> void:
	_player.hull.grow(BOSS_HULL)
	_player.gear.add_wings(Encounters.INFO[boss_kind].color)


func _jump_to_next_sector() -> void:
	var sector := Game.run.sector() + 1
	_hud.set_run_info(Game.run)
	_player.energy.refund(float(_player.energy.max_pips))
	world.arrived.connect(_hud.show_sector.bind(sector), CONNECT_ONE_SHOT)
	await world.jump_to(Sectors.info(sector).look)
	if not _player.is_dead:
		_choose_next()


func _on_player_died() -> void:
	await get_tree().create_timer(1.4, true, false, true).timeout
	_restart_ready = true
	if Game.run != null:
		_end_run(false)
	else:
		_screens.show_end(false, "", [[Game.wave, "wave"], [Game.kills, "kills"]], _player, "", Game.restart)


func _end_run(won: bool) -> void:
	var run := Game.run
	var best := run.record_result(Game.kills)
	var stats := _player.stats
	var tiles := [
		["%d / %d" % [run.stops_cleared, Encounters.TOTAL], "stops cleared"],
		[Game.kills, "kills"],
		["%d%%" % roundi(100.0 * int(stats.full_hits) / maxf(int(stats.prow_hits), 1.0)), "perfect hits"],
		["x%d" % int(stats.get("best_chain", 0)), "best chain"],
		[run.scrap_earned, "scrap earned"],
		[run.elapsed_text(), "time"],
	]
	var best_line := "Best run: %d stops, %d kills. Won %d of %d runs." % [best.best_stops, best.best_kills, best.wins, best.runs]
	var subtitle := "Sector %d of %d, %s" % [run.sector() + 1, Encounters.SECTORS, Sectors.info(run.sector()).name]
	if won:
		subtitle = ("The Lodestone is broken." if _encounter.kind == Encounters.Kind.LODESTONE else "The Weaver is unstrung.") + " All three sectors are clear."
	if not run.new_ships.is_empty():
		var names := run.new_ships.map(func(id: StringName) -> String: return Hangar.info(id).name)
		best_line = "You can now fly: %s\n%s" % [", ".join(names), best_line]
	if DebugPicks.is_run_unsaved:
		best_line = "Debug run. Nothing was saved."
	Sound.play(&"win" if won else &"lose")
	_screens.show_end(won, subtitle, tiles, _player, best_line, Game.restart)
