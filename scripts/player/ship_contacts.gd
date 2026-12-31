class_name ShipContacts
extends PlayerPart
## Touching a ship outside of a dash: the prow rams it, the sides and the rear get hurt.

const AGAIN := 0.25            ## seconds before the same ship counts again

@export var ram_damage: float = 14.0
@export var ram_knockback: float = 9.0
@export_range(0.0, 90.0) var prow_half_angle: float = 50.0  ## degrees from the nose that count as a prow hit
@export var side_damage: float = 12.0

var _wait: Dictionary = {}     ## instance id -> seconds until it counts again


func tick(delta: float) -> void:
	for id: int in _wait.keys():
		_wait[id] -= delta
		if _wait[id] <= 0.0:
			_wait.erase(id)


func handle(pre_velocity: Vector3) -> void:
	for i in player.get_slide_collision_count():
		var col := player.get_slide_collision(i)
		if col.get_collider() is FloatingRock and (player.is_dashing or player.is_boosting):
			player.things.bounce_off_rock(col)
			continue
		var enemy := col.get_collider() as Enemy
		if _counts(enemy):
			_resolve(enemy, Geo.flat(-col.get_normal()).normalized(), col.get_position(), pre_velocity.length())


## Called by enemies that fly into us (the player may be standing still).
func receive(enemy: Enemy) -> void:
	if player.is_dead or not _counts(enemy):
		return
	var to_enemy := Geo.to(player.global_position, enemy.global_position)
	var rel_speed := (player.velocity - enemy.linear_velocity).length()
	_resolve(enemy, to_enemy.normalized(), player.global_position + to_enemy * 0.5, maxf(player.velocity.length(), rel_speed * 0.5))


## The hull of a huge ship is just a wall.
func _counts(enemy: Enemy) -> bool:
	if enemy == null or enemy.is_dead or enemy.is_huge() or _wait.has(enemy.get_instance_id()):
		return false
	_wait[enemy.get_instance_id()] = AGAIN
	return true


func _resolve(enemy: Enemy, to_enemy: Vector3, contact: Vector3, speed: float) -> void:
	if player.is_dashing:
		if player.hits.claim(enemy):
			player.hits.ram(enemy, to_enemy, contact)
		return
	var is_prow := player.get_forward().dot(to_enemy) >= cos(deg_to_rad(prow_half_angle))
	if is_prow and enemy.blocks_ram(to_enemy):
		shield_bounce(enemy, to_enemy, contact)
	elif enemy.is_crippled():
		_finish(enemy, to_enemy, contact)
	elif is_prow:
		_ram(enemy, to_enemy, contact, clampf(speed / player.flight.max_speed, 0.0, 1.0))
	else:
		_get_hurt(enemy, to_enemy, contact, maxf(speed, (player.velocity - enemy.linear_velocity).length()))


## One touch finishes a crippled ship, whichever side it meets, and it can no longer hurt us.
func _finish(enemy: Enemy, to_enemy: Vector3, contact: Vector3) -> void:
	Fx.number(player, contact, enemy.health, Color(1.0, 0.75, 0.35))
	Game.hitstop(0.03)
	Game.shake(0.15)
	player.count("finishers")
	Sound.play(&"hit", contact)
	enemy.take_ram(enemy.health / enemy.cover_factor() + 1.0, to_enemy * ram_knockback)


func _ram(enemy: Enemy, to_enemy: Vector3, contact: Vector3, speed_factor: float) -> void:
	var bonus := enemy.ram_damage_multiplier(to_enemy)
	var damage := ram_damage * speed_factor * bonus
	var knock := ram_knockback * maxf(speed_factor, 0.3)
	if damage >= 1.0:
		var col := Color(1.0, 0.85, 0.3) if bonus > 1.0 else Color(0.7, 0.95, 1.0)
		Fx.number(player, contact, damage * enemy.cover_factor(), col, bonus > 1.0)
	enemy.take_ram(damage, (to_enemy * 0.6 + player.get_forward() * 0.4).normalized() * knock)
	player.count("prow_hits")
	Game.shake(0.08)


## Side or rear contact: we take the hit, unless Momentum Plating turns a fast one around.
func _get_hurt(enemy: Enemy, to_enemy: Vector3, contact: Vector3, rel_speed: float) -> void:
	var is_thrown := enemy.is_launched() or enemy.throwing.is_elastic()
	if is_thrown and player.has_upgrade(&"momentum_plating") == 0:
		return   # what the player has thrown never hurts the player
	var max_speed := player.flight.max_speed
	var damage := (enemy.contact_damage if enemy.contact_damage > 0.0 else side_damage) * clampf(rel_speed / max_speed, 0.5, 1.5)
	player.count("side_hits")
	var by: Dictionary = player.stats.get_or_add("side_by", {})
	var key: String = str(enemy.data.id) if enemy.data != null else str(enemy.name)
	by[key] = int(by.get(key, 0)) + 1
	if player.has_upgrade(&"momentum_plating") > 0 and rel_speed > max_speed * 0.7:
		var plating := player.power(&"momentum_plating")
		Fx.number(player, contact, enemy.shown_damage(plating), Color(0.7, 0.95, 1.0))
		enemy.take_ram(plating, to_enemy * 10.0)
		Fx.burst(player, contact, Color(0.7, 0.95, 1.0), 10, 10.0, 0.12)
	elif not is_thrown:
		player.hull.take_damage(damage, contact, "side", enemy)
	enemy.take_ram(4.0, to_enemy * 6.0)
	player.velocity = -to_enemy * 8.0
	player.thrusters.is_active = false


func shield_bounce(enemy: Enemy, to_enemy: Vector3, contact: Vector3) -> void:
	var was_dash := player.is_dashing
	player.count("shield_blocks")
	Sound.play(&"shield", contact)
	enemy.on_shield_hit(contact, was_dash)
	# A small shove only: a blocked ram must not stagger the ship like a real hit.
	enemy.apply_central_impulse(to_enemy * (5.0 if was_dash else 2.0) * enemy.mass / enemy.knockback_resistance)
	player.dash.stop(-to_enemy * 16.0)
	player.thrusters.is_active = false
	Fx.ring(player, contact, Color(0.5, 0.8, 1.0), 2.5, 0.25)
	Game.shake(0.3)
	Game.hitstop(0.04)
