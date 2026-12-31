class_name Reflexes
extends PlayerPart
## Rewards for quick play: the kill chain and what every kill sets off (Adrenaline, Siphon, Chain
## Nova, Bullet Time), Near Miss, and the slow motion they start. A kill counts by size: a frigate or a
## cruiser two, a swarmer half (Enemy.chain_worth), and all swarmers together at most one point a dash.

signal chain_changed(chain: int)

const NEAR_MISS_REACH := 2.0      ## from the middle of the ship to the edge of the shot
const NEAR_MISS_TIME := 0.5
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


## The enemy shots close enough for a Near Miss. Each one counts once.
func close_shots() -> Array[EnemyBullet]:
	var out: Array[EnemyBullet] = []
	for n in get_tree().get_nodes_in_group("enemy_bullets"):
		var b := n as EnemyBullet
		if b != null and not b.was_dodged and not b.is_queued_for_deletion() \
				and Geo.to(player.global_position, b.global_position).length() < NEAR_MISS_REACH + EnemyBullet.RADIUS:
			out.append(b)
	return out


## A dash or thrust right next to an enemy shot.
func check_near_miss() -> void:
	if player.has_upgrade(&"near_miss") == 0:
		return
	var close := close_shots()
	if close.is_empty():
		return
	for b in close:
		b.was_dodged = true
	player.energy.earn(Upgrades.PIP, &"near_miss")
	slow_time(NEAR_MISS_TIME, &"near_miss")
	player.count("near_misses")


# --- The dash -------------------------------------------------------------------------------

func dash_started() -> void:
	_swarm_left = SWARM_MOST
	check_near_miss()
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
			player.weapons.chain_blast(enemy.global_position, 4.0, player.power(&"chain_reaction"))
	if player.has_upgrade(&"singularity") > 0:
		GravityWell.open(player, enemy.global_position)


# --- Every kill -----------------------------------------------------------------------------

func _on_enemy_killed(ship: Enemy, cause: StringName) -> void:
	if player.is_dead:
		return
	if ship.marks.is_burning():
		player.weapons.spread_fire(ship.global_position)
	var reaction := player.has_upgrade(&"chain_reaction")
	# On level I a blast never sets off the next one, also not in a ship that burns.
	var goes_off := cause == &"collision" or (ship.marks.is_burning() and not cause in [&"blast", &"fall"])
	if (reaction > 0 and goes_off and not ship.is_huge()) or (reaction >= 2 and cause == &"blast"):
		player.weapons.arm_wreck(ship)
	if Game.is_focused() and not ship is Drone and player.has_upgrade(&"bullet_time") > 0:
		Game.extend_focus(0.4)
	var worth := ship.chain_worth()
	if ship is Drone:
		player.energy.earn(ship.dash_refund(), &"swarmers")
		worth = minf(worth, _swarm_left)
		_swarm_left -= worth
	else:
		_siphon()
	_go_on(worth, ship.global_position, cause != &"nova")


## A boss has few ships to destroy, so every perfect hit on an open one counts as a kill. A part torn
## off counts as a ship bigger than a swarmer.
func boss_hit(at: Vector3, tore: bool) -> void:
	_siphon()
	_go_on(1.0, at, true)
	if not tore:
		return
	_bullet_time = true
	if player.has_upgrade(&"chain_reaction") > 0:
		player.weapons.chain_blast(at, 4.0, player.power(&"chain_reaction"))


## The chain grows, and everything that feeds on it.
func _go_on(worth: float, at: Vector3, feeds_nova: bool) -> void:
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
	if player.has_upgrade(&"nova") > 0 and feeds_nova:   # its own kills do not feed the next one
		nova_points += worth
		if nova_points >= nova_chain():
			nova_points -= nova_chain()
			player.weapons.nova(at)


## Kill points that set off a Chain Nova.
func nova_chain() -> float:
	return NOVA_CHAIN_II if player.has_upgrade(&"nova") >= 2 else NOVA_CHAIN


func _siphon() -> void:
	if player.has_upgrade(&"siphon") > 0:
		player.energy.earn(Upgrades.PIP, &"siphon")
