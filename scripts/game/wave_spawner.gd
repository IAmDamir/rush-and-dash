class_name WaveSpawner
extends Node
## Brings the ships of a fight in, wave by wave, and says when all of them are gone. The next ships
## come in as soon as the last ones thin out, so a kill chain never has to wait for them.

signal wave_started(wave: WaveData, number: int, total: int)
## The last ship of the last wave is down.
signal cleared
## A short line for the player.
signal announced(text: String)

const WARNING := 0.8          ## seconds a marker shows where a ship comes in
const WAVE_GAP := 0.3
## The next wave comes when this many ships are left, or this share of the wave if that is more.
const THIN := 2
const THIN_SHARE := 0.25
const SOONEST := 1.0           ## seconds before a later group of a wave may come in early
const SHIP_GAP := 0.08
const AWAY := 12.0            ## ships try to come in at least this far from the player

var _waves: Array[WaveData] = []
var _pos: int = 0
var _endless: WaveSet = null
var _alive: int = 0
var _pending_groups: int = 0
var _size: int = 0            ## ships in the current wave
var _round: int = 0           ## a new one calls off the ships that are still on their way
var _is_over: bool = true     ## the current wave has been dealt with


# --- Starting a fight -------------------------------------------------------------------

func start(waves: Array[WaveData]) -> void:
	_waves = waves
	_pos = 0
	_start_wave(waves[0], 1.0)


## Every wave in order, looping. For testing.
func start_endless(waves: WaveSet) -> void:
	_endless = waves
	var index := Game.wave
	_start_wave(waves.get_wave(index), waves.count_multiplier(index))


## Returns the boss once it is there, null if the player died before that.
func start_boss(boss: EnemyData, title: String) -> Boss:
	_waves = []
	_pos = 0
	Game.wave += 1
	Game.wave_title = title
	_is_over = false
	Game.wave_started.emit(Game.wave)
	_pending_groups = 1
	# Opposite side of the arena from the player, far enough that the long hull starts clear.
	var at := _player_at()
	var ship := await _bring_in(boss, -at.normalized() * 17.0 if at.length() > 1.0 else Vector3(0, 0, -17), 1.6)
	_pending_groups = 0
	return ship as Boss


func reset() -> void:
	_round += 1
	_alive = 0
	Game.is_lull = false


## Ships in the arena or on their way.
func ships_left() -> int:
	return _alive


## A lull is a moment of a fight with nobody to hit: more ships are on their way.
func _physics_process(_delta: float) -> void:
	Game.is_lull = not _waves.is_empty() and _pos < _waves.size() and Enemy.alive(self).is_empty()


func _start_wave(wave: WaveData, count_mult: float) -> void:
	if _player_is_dead():
		return
	Game.wave += 1
	_is_over = false
	Game.wave_title = wave.title
	Sound.play(&"wave")
	Game.wave_started.emit(Game.wave)
	wave_started.emit(wave, _pos + 1, _waves.size())
	_pending_groups = wave.groups.size()
	_size = 0
	for group in wave.groups:
		_bring_in_group(group, count_mult)


# --- Ships ------------------------------------------------------------------------------

func _bring_in_group(group: SpawnGroup, count_mult: float) -> void:
	var waited := 0.0
	while waited < group.delay and not (waited >= SOONEST and _alive <= THIN):
		await get_tree().create_timer(0.1, false).timeout
		waited += 0.1
	if _player_is_dead():
		return
	for p in _formation(group.formation, ceili(group.count * count_mult)):
		_size += 1
		_bring_in(group.enemy, p, WARNING, group.veteran)
		await get_tree().create_timer(SHIP_GAP, false).timeout
	_pending_groups -= 1
	_check_cleared()


func _bring_in(data: EnemyData, at: Vector3, warning: float, veteran: StringName = &"") -> Enemy:
	_alive += 1
	var now := _round
	Fx.spawn_marker(get_parent(), at, warning)
	await get_tree().create_timer(warning, false).timeout
	return null if _player_is_dead() or now != _round else _build(data, at, veteran)


## One more ship for the fight, somewhere away from the player, after a marker.
func call_in(data: EnemyData, warning: float) -> Enemy:
	return await _bring_in(data, _free_point(), warning)


## Adds a ship to the fight right away, e.g. drones launched by a boss.
func spawn(data: EnemyData, at: Vector3) -> Enemy:
	_alive += 1
	return _build(data, at)


func _build(data: EnemyData, at: Vector3, veteran: StringName = &"") -> Enemy:
	var enemy: Enemy = data.scene.instantiate()
	enemy.data = data
	if Game.run != null:
		if enemy is Boss:
			enemy.health_multiplier = Encounters.BOSS_HULL[Game.run.sector()]
		else:
			_make_veteran(enemy, veteran)
	get_parent().add_child(enemy)
	enemy.global_position = at
	# Face the player so ships don't spawn showing their backs.
	enemy.rotation.y = Geo.yaw(_player_at() - at)
	enemy.reset_physics_interpolation()
	return enemy


func _make_veteran(enemy: Enemy, kind: StringName) -> void:
	var run := Game.run
	enemy.veteran = kind if kind != &"" else Encounters.roll_veteran(enemy.data.id, run.stop)
	if enemy.veteran != &"" and not run.met.has(enemy.veteran):
		run.met[enemy.veteran] = true
		announced.emit(Encounters.VETERAN_DESC[enemy.veteran])


# --- Places -----------------------------------------------------------------------------

func _formation(formation: SpawnGroup.Formation, count: int) -> Array[Vector3]:
	var points: Array[Vector3] = []
	match formation:
		SpawnGroup.Formation.CLUSTER:
			var center := _free_point()
			for i in count:
				var a := TAU * float(i) / float(count) + randf() * 0.3
				var r := 1.2 + 0.9 * float(i % 3)
				points.append((center + Vector3(cos(a) * r, 0.0, sin(a) * r)).limit_length(Game.ARENA_RADIUS * 0.85))
		SpawnGroup.Formation.EDGE:
			# Spread around the rim, starting on the side away from the player.
			var away := -_player_at()
			var base := atan2(away.z, away.x) if away.length() > 1.0 else randf() * TAU
			for i in count:
				var a := base + (float(i) - float(count - 1) * 0.5) * 0.7
				var r := Game.ARENA_RADIUS * 0.82
				points.append(Vector3(cos(a) * r, 0.0, sin(a) * r))
		_:
			for i in count:
				points.append(_free_point())
	return points


func _free_point() -> Vector3:
	var p := Vector3.ZERO
	for attempt in 12:
		var a := randf() * TAU
		var r := randf_range(Game.ARENA_RADIUS * 0.45, Game.ARENA_RADIUS * 0.8)
		p = Vector3(cos(a) * r, 0.0, sin(a) * r)
		if p.distance_to(_player_at()) > AWAY:
			break
	return p


func _player_at() -> Vector3:
	return Game.player.global_position


func _player_is_dead() -> bool:
	return (Game.player as Player).is_dead


# --- The end of a wave ------------------------------------------------------------------

## A ship is gone. Called by the arena, after it has paid out the scrap for it.
func ship_lost() -> void:
	_alive -= 1
	_check_cleared()


func _check_cleared() -> void:
	if (Game.run == null and _endless == null) or _is_over or _player_is_dead():
		return   # the tutorial keeps its own count
	var is_last := _endless == null and _pos + 1 >= _waves.size()
	var may_fly := 0 if is_last else maxi(THIN, roundi(_size * THIN_SHARE))
	if _alive > may_fly or _pending_groups > 0:
		return
	_is_over = true
	if _alive <= 0:
		Game.wave_cleared.emit(Game.wave)
		for m in get_tree().get_nodes_in_group("mines"):
			(m as Mine).fizzle()
	_next()


func _next() -> void:
	_pos += 1
	if _endless == null and _pos >= _waves.size():
		cleared.emit()
		return
	if _alive <= 0:
		await get_tree().create_timer(WAVE_GAP, false).timeout
	if _endless != null:
		start_endless(_endless)
	else:
		_start_wave(_waves[_pos], 1.0)
