class_name Reflexes
extends PlayerPart
## Rewards for quick play: the kill chain and what every kill sets off (Adrenaline, Siphon, Chain
## Nova, Bullet Time), Near Miss, and the slow motion they start.

signal chain_changed(chain: int)

const NEAR_MISS_WAIT := 3.0
const NEAR_MISS_REACH := 4.0
const ADRENALINE_TIME := 4.0
const ADRENALINE_MAX := 5
const NOVA_CHAIN := 5

@export var chain_timeout: float = 2.0

var chain: int = 0
var chain_left: float = 0.0
var adrenaline: int = 0
var adrenaline_left: float = 0.0
var near_miss_wait: float = 0.0
var slowed_by: StringName = &""       ## the upgrade that slows time right now

var _bullet_time: bool = false        ## this dash destroyed something bigger than a drone with a perfect hit


func _ready() -> void:
	Game.enemy_killed.connect(_on_enemy_killed)


func tick(delta: float) -> void:
	if near_miss_wait > 0.0:
		near_miss_wait = maxf(near_miss_wait - delta, 0.0)
		if near_miss_wait <= 0.0:
			player.look.announce_ready(&"near_miss")
	if adrenaline > 0:
		PlayerLook.warn_ending(adrenaline_left, delta)
		adrenaline_left -= delta
		if adrenaline_left <= 0.0:
			adrenaline = 0
	if chain > 0:
		chain_left -= delta
		if chain_left <= 0.0:
			chain = 0
			chain_changed.emit(chain)


## Movement speed factor: slow motion, Adrenaline.
func pace() -> float:
	return haste() * (Game.FOCUS_HASTE if Game.is_focused() else 1.0)


## What Adrenaline adds to speed and refill.
func haste() -> float:
	return 1.0 + Upgrades.ADRENALINE_PACE * adrenaline


## All stacks of Adrenaline.
func is_racing() -> bool:
	return adrenaline >= ADRENALINE_MAX


# --- Slow motion ----------------------------------------------------------------------------

## The world crawls while this ship stays quick, until the next dash.
func slow_world(duration: float, heard: bool = true, time_scale: float = Game.FOCUS_SCALE) -> void:
	slowed_by = &""
	Game.focus(duration, time_scale)
	if heard:
		Sound.play(&"slow")


## Slow motion from an upgrade.
func slow_time(duration: float, by: StringName, time_scale: float = Game.FOCUS_SCALE) -> void:
	slow_world(duration, true, time_scale)
	slowed_by = by
	player.abilities.slow_started()
	Fx.ring(player, player.global_position, Color(0.8, 0.6, 1.0), 6.0, 0.25)


## A dash or thrust right next to an enemy shot.
func check_near_miss() -> void:
	if player.has_upgrade(&"near_miss") == 0 or near_miss_wait > 0.0:
		return
	for n in get_tree().get_nodes_in_group("enemy_bullets"):
		if (n as Node3D).global_position.distance_to(player.global_position) < NEAR_MISS_REACH:
			near_miss_wait = NEAR_MISS_WAIT
			player.energy.refund(0.34)
			slow_time(0.9, &"near_miss")
			return


# --- The dash -------------------------------------------------------------------------------

func dash_started() -> void:
	check_near_miss()
	_bullet_time = false


func dash_ended() -> void:
	if _bullet_time and player.has_upgrade(&"bullet_time") > 0:
		slow_time(Upgrades.BULLET_TIME, &"bullet_time", Upgrades.BULLET_TIME_SCALE)
		player.count("bullet_times")


## The dash itself destroyed `enemy`. `thrown`: its wreck flies on into another ship.
func dash_killed(enemy: Enemy, thrown: bool, perfect: bool) -> void:
	player.stats.dash_kills += 1
	_bullet_time = _bullet_time or (perfect and not enemy is Drone)
	if player.has_upgrade(&"chain_reaction") > 0:
		if thrown:
			player.weapons.arm_wreck(enemy)   # it goes off where it crashes
		else:
			player.weapons.chain_blast(enemy.global_position, 4.0, player.power(&"chain_reaction"))
	if player.has_upgrade(&"singularity") > 0:
		GravityWell.open(player, enemy.global_position)


# --- Every kill -----------------------------------------------------------------------------

func _on_enemy_killed(ship: Enemy, cause: StringName) -> void:
	if player.is_dead:
		return
	chain += 1
	chain_left = chain_timeout
	player.stats["best_chain"] = maxi(int(player.stats.get("best_chain", 0)), chain)
	if chain >= 2:
		Sound.play(&"chain", null, 0.0, 1.0 + 0.08 * mini(chain, 12))   # a chain climbs in pitch
	chain_changed.emit(chain)
	var reaction := player.has_upgrade(&"chain_reaction")
	if (reaction > 0 and cause == &"collision") or (reaction >= 2 and cause == &"blast"):
		player.weapons.arm_wreck(ship)
	if Game.is_focused() and player.has_upgrade(&"bullet_time") >= 2:
		Game.extend_focus(0.4)
	player.energy.earn(ship.dash_refund() + _siphoned())
	if player.has_upgrade(&"adrenaline") > 0:
		adrenaline = mini(adrenaline + 1, ADRENALINE_MAX)
		adrenaline_left = ADRENALINE_TIME
	if player.has_upgrade(&"nova") > 0 and chain % NOVA_CHAIN == 0:
		player.weapons.nova()


## Siphon: every kill in a chain pays more than the one before.
func _siphoned() -> float:
	return minf(Upgrades.SIPHON_STEP * chain, Upgrades.SIPHON_MOST) if player.has_upgrade(&"siphon") > 0 else 0.0
