class_name PlayerHull
extends PlayerPart
## Health, and what stands between a hit and the end: a moment of safety after every hit, Iron
## Prow, the plates of Scrap Armor, and Last Stand.

signal changed
## Hit in a trial, where nothing takes hull.
signal struck

const COLOR := Color(0.5, 1.0, 0.65)
const PROW_ANGLE := 50.0      ## degrees from the nose that count as the front

@export var max_health: float = 80.0
@export var hurt_invulnerability: float = 0.6

var health: float
var last_stand_used: bool = false
var is_sparring: bool = false

var _safe_until: float = 0.0        ## player.clock


func _ready() -> void:
	health = max_health


func is_invulnerable() -> bool:
	return player.is_dashing or (player.is_boosting and not player.thrusters.is_ramming()) or player.clock < _safe_until


func make_safe(duration: float) -> void:
	_safe_until = maxf(_safe_until, player.clock + duration)


## `by`: what the damage counts as in the playtest numbers.
func take_damage(amount: float, at: Vector3, by: String = "other") -> void:
	if player.is_dead or is_invulnerable():
		return
	if is_sparring:
		_safe_until = player.clock + hurt_invulnerability
		player.look.struck(at)
		struck.emit()
		return
	amount = player.armor.soften(amount * Game.threat_damage, at)
	var src: Dictionary = player.stats.get_or_add("damage_by", {})
	src[by] = snappedf(float(src.get(by, 0.0)) + amount, 0.1)
	health = maxf(health - amount, 0.0)
	player.stats.damage_taken += amount
	_safe_until = player.clock + hurt_invulnerability
	player.reclaim.hull_lost(amount)
	changed.emit()
	player.look.hurt(at, amount)
	if health > 0.0:
		if health <= max_health * ShipGauge.LOW_HULL:
			Sound.play(&"low_hull")
	elif player.has_upgrade(&"last_stand") > 0 and not last_stand_used:
		_make_last_stand()
	else:
		player.die()


## An enemy shot. Iron Prow takes most of it if it flies at the front of the ship.
func take_shot(amount: float, at: Vector3, way: Vector3) -> void:
	if player.has_upgrade(&"iron_prow") > 0 and not is_invulnerable() \
			and player.get_forward().dot(-Geo.flat(way).normalized()) >= cos(deg_to_rad(PROW_ANGLE)):
		amount *= Upgrades.IRON_PROW_SHARE
		player.count("prow_blocks")
		player.look.prow_blocked()
	take_damage(amount, at)


# --- Last Stand -----------------------------------------------------------------------------

func _make_last_stand() -> void:
	last_stand_used = true
	health = max_health * 0.25
	_safe_until = player.clock + 1.5
	changed.emit()
	player.weapons.blast(player.global_position, 9.0, 60.0, COLOR)
	player.reflexes.slow_time(1.4, &"last_stand")


# --- Repairs --------------------------------------------------------------------------------

func heal(amount: float) -> void:
	if player.is_dead:
		return
	player.stats["healed"] = snappedf(float(player.stats.get("healed", 0.0)) + minf(amount, max_health - health), 0.1)
	health = minf(health + amount, max_health)
	changed.emit()


## Bigger hull, and that much repaired.
func grow(amount: float) -> void:
	max_health += amount
	heal(amount)


## Hull loss from events (not combat): ignores invulnerability and never kills.
func lose(amount: float) -> void:
	if player.is_dead:
		return
	health = maxf(health - amount, 1.0)
	player.stats.damage_taken += amount
	changed.emit()


## Glass Reactor: a smaller hull for good.
func shrink(amount: float) -> void:
	max_health -= amount
	health = minf(health, max_health)
	changed.emit()


## Blood Price: a badly damaged ship hits harder.
func has_blood_price() -> bool:
	return player.has_upgrade(&"blood_price") > 0 and health < max_health * Upgrades.BLOOD_AT
