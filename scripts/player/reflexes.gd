class_name Reflexes
extends PlayerPart
## Rewards for quick play: the kill chain and what it feeds (Adrenaline, Siphon, Chain Nova, Bullet
## Time), and slow motion. Only direct kills count: a ship destroyed by the dash, its phantom or a touch,
## or by a crash with the ship that was dashed. A kill counts by size: a frigate or a
## cruiser two, a swarmer half (Enemy.chain_worth), and all swarmers together at most one point a dash.

signal chain_changed(chain: int)

const DIRECT := [&"ram", &"phantom", &"thrown"]   ## causes of a kill that count
const ADRENALINE_TIME := 4.0
const ADRENALINE_MAX := 5.0
const NOVA_CHAIN := 5.0
const NOVA_CHAIN_II := 3.0
const SWARM_MOST := 1.0           ## kill points all swarmers together add per dash

@export var chain_timeout: float = 2.0

var chain: float = 0.0
var chain_left: float = 0.0
var adrenaline: float = 0.0
var adrenaline_left: float = 0.0
var nova_points: float = 0.0          ## kills of this chain toward the next Chain Nova
var slowed_by: StringName = &""       ## the upgrade that slows time right now

var _swarm_left: float = SWARM_MOST    ## kill points swarmers can still add before the next dash
var _bullet_time: bool = false        ## this dash destroyed something bigger than a swarmer with a perfect hit


func _ready() -> void:
	Game.enemy_killed.connect(_on_enemy_killed)


func tick(delta: float) -> void:
	if Game.is_lull:
		return   # stacks do not run out while there is nobody to hit
	if adrenaline > 0.0:
		PlayerLook.warn_ending(adrenaline_left, delta)
		adrenaline_left -= delta
		if adrenaline_left <= 0.0:
			adrenaline = 0.0
	if chain > 0.0:
		chain_left -= delta
		if chain_left <= 0.0:
			chain = 0.0
			nova_points = 0.0
			chain_changed.emit(0)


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



# --- The dash -------------------------------------------------------------------------------

func dash_started() -> void:
	_swarm_left = SWARM_MOST
	_bullet_time = false


func dash_ended() -> void:
	start_bullet_time()


## Bullet Time, if the last dash has earned it: at its end, or when its phantom strikes.
func start_bullet_time() -> void:
	var is_earned := _bullet_time
	_bullet_time = false
	if is_earned and player.has_upgrade(&"bullet_time") > 0:
		slow_time(Upgrades.BULLET_TIME, &"bullet_time", Upgrades.BULLET_TIME_SCALE)
		player.count("bullet_times")


## The dash itself destroyed `enemy`. `thrown`: its wreck flies on into another ship.
func dash_killed(enemy: Enemy, thrown: bool, perfect: bool) -> void:
	player.stats.dash_kills += 1
	if not enemy is Drone:
		player.blood.win_back()
	_bullet_time = _bullet_time or (perfect and not enemy is Drone)
	if player.has_upgrade(&"chain_reaction") > 0:
		if thrown:
			player.weapons.arm_wreck(enemy)   # it goes off where it crashes
		elif enemy.blast_on_explode <= 0.0:   # one that burned is set to explode already
			player.weapons.chain_blast(enemy.global_position, 4.0, player.power(&"chain_reaction"), enemy.marks.is_burning())
	if player.has_upgrade(&"singularity") > 0:
		GravityWell.open(player, enemy.global_position)


# --- Every kill -----------------------------------------------------------------------------

func _on_enemy_killed(ship: Enemy, cause: StringName) -> void:
	if player.is_dead:
		return
	var reaction := player.has_upgrade(&"chain_reaction")
	# On level I a blast never sets off the next one, also not in a ship that burns.
	var goes_off := cause in [&"collision", &"thrown"] or (ship.marks.is_burning() and not cause in [&"blast", &"fall"])
	if (reaction > 0 and goes_off and not ship.is_huge()) or (reaction >= 2 and cause == &"blast"):
		player.weapons.arm_wreck(ship)
	if ship is Drone:
		player.energy.earn(ship.dash_refund(), &"swarmers")
	if not cause in DIRECT:
		return
	player.count("direct_kills")
	if Game.is_focused() and not ship is Drone and player.has_upgrade(&"bullet_time") > 0:
		Game.extend_focus(0.4)
	var worth := ship.chain_worth()
	_siphon(minf(worth, 1.0))
	if ship is Drone:
		worth = minf(worth, _swarm_left)
		_swarm_left -= worth
	_go_on(worth, ship.global_position)


## A boss has few ships to destroy, so every perfect hit on an open one counts as a kill. A part torn
## off counts as a ship bigger than a swarmer.
func boss_hit(at: Vector3, tore: bool, burns: bool) -> void:
	_siphon(1.0)
	_go_on(1.0, at)
	if not tore:
		return
	_bullet_time = true
	if player.has_upgrade(&"chain_reaction") > 0:
		player.weapons.chain_blast(at, 4.0, player.power(&"chain_reaction"), burns)


## The chain grows, and everything that feeds on it.
func _go_on(worth: float, at: Vector3) -> void:
	var before := int(chain)
	chain += worth
	chain_left = chain_timeout
	var now := int(chain)
	player.stats["best_chain"] = maxi(int(player.stats.get("best_chain", 0)), now)
	if now > before:
		if now >= 2:
			Sound.play(&"chain", null, 0.0, 1.0 + 0.08 * mini(now, 12))   # a chain climbs in pitch
		chain_changed.emit(now)
	if player.has_upgrade(&"adrenaline") > 0:
		adrenaline = minf(adrenaline + worth, ADRENALINE_MAX)
		adrenaline_left = ADRENALINE_TIME
	if player.has_upgrade(&"nova") > 0:
		nova_points += worth
		if nova_points >= nova_chain():
			nova_points -= nova_chain()
			player.weapons.nova(at)


## Kill points that set off a Chain Nova.
func nova_chain() -> float:
	return NOVA_CHAIN_II if player.has_upgrade(&"nova") >= 2 else NOVA_CHAIN


## Two swarmers pay as much as one bigger ship.
func _siphon(share: float) -> void:
	if player.has_upgrade(&"siphon") > 0:
		player.energy.earn(Upgrades.SIPHON * share, &"siphon", Upgrades.SIPHON)
