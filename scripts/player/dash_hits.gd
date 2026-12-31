class_name DashHits
extends PlayerPart
## What the dash hits. Every ship the hull sweeps over is hit once and flung aside; a boss is hit
## on its weak points. How hard is up to DashStrength.

const BASE_DAMAGE := 60.0
const LIMPETS_II := 3
const HELD_BONUS := 1.5            ## Held Breath

@export var damage: float = BASE_DAMAGE       ## one dash kills a basic ship; armored ships lose a plate
@export var knockback: float = 30.0

var _done: Dictionary = {}        ## instance ids and boss points hit by this dash
var _sure: Dictionary = {}        ## ids of ships that glowed blue when the dash began
var _limpets: int = 0             ## Limpet Charges planted by this dash
var _pierced: int = 0             ## ships this dash has gone through
var _query := PhysicsShapeQueryParameters3D.new()


func set_shape(shape: Shape3D) -> void:
	_query.shape = shape
	_query.collision_mask = Player.ENEMY_LAYER | Player.CHARGE_LAYER


func begin() -> void:
	_done.clear()
	_sure.clear()
	_limpets = 0
	_pierced = 0
	for n in get_tree().get_nodes_in_group("enemies"):
		if _shines(n as Enemy):
			_sure[n.get_instance_id()] = true


## A ship that shows the blue light: any dash at it is a perfect one.
func _shines(e: Enemy) -> bool:
	return e.is_flying() or player.grudge.is_on(e)


func is_empty() -> bool:
	return _done.is_empty()


func has(e: Enemy) -> bool:
	return _done.has(e.get_instance_id())


## Marks a ship as hit. False if it already was.
func claim(e: Enemy) -> bool:
	if has(e):
		return false
	_done[e.get_instance_id()] = true
	return true


## True for a ship in this dash's own lane, or already hit by it.
func reaches(e: Enemy) -> bool:
	var lateral := Geo.lateral(Geo.to(player.global_position, e.global_position), player.dash.direction)
	return has(e) or lateral < player.hull_width * 0.5 + e.hit_radius() * 0.6


func overlapping() -> Array[Enemy]:
	var out: Array[Enemy] = []
	_query.transform = player.shape.global_transform
	for r in player.get_world_3d().direct_space_state.intersect_shape(_query, 16):
		var e := r.collider as Enemy
		if e != null and not e.is_dead:
			out.append(e)
	return out


func inside_a_ship() -> bool:
	return overlapping().any(func(e: Enemy) -> bool: return not e.lets_land())


## Hits everything the dashing hull overlaps that this dash hasn't hit yet.
func sweep() -> void:
	for boss in Boss.all(self):
		_hit_points(boss)
	if not player.is_dashing:
		return   # a boss's guard stopped us
	for enemy in overlapping():
		if not claim(enemy):
			continue
		if enemy.is_huge():
			if not player.dash.is_blink:
				player.look.cut_hull()   # sparks, even where there is no weak point
			continue
		var to_enemy := Geo.to(player.global_position, enemy.global_position)
		to_enemy = to_enemy.normalized() if to_enemy.length() > 0.01 else player.dash.direction
		ram(enemy, to_enemy, player.global_position.lerp(enemy.global_position, 0.5))
		if not player.is_dashing:
			return  # a shield stopped us


## Hits every open weak point of the boss that the dashing hull reaches this frame. The
## strength is measured at the weak point itself.
func _hit_points(boss: Boss) -> void:
	var dash := player.dash
	for i in boss.dash_points(player):
		var key := "point%d" % i
		if _done.has(key):
			continue
		var pos := boss.point_position(i)
		var rel := Geo.to(player.global_position, pos)
		var ahead := rel.dot(dash.direction)
		var radius := boss.point_radius(i)
		var lateral := Geo.lateral(rel, dash.direction)
		if ahead > player.hull_length * 0.5 + 0.4:
			continue
		if dash.is_blink:   # too fast to look at single frames: the part is on its way for sure
			if dash.began_over(pos, radius):
				lateral = 0.0
		elif ahead < -player.hull_length * 0.5 - 0.4 or lateral > player.strength.half_width() + radius:
			continue
		_done[key] = true
		if boss.guards_point(i, dash.direction, lateral):
			var dir := dash.direction
			dash.stop(-dir * 18.0)
			boss.on_guarded(player, dir)
			return
		var f := dash.progress_at(pos)
		var strength := player.strength.along(f) * player.strength.across(maxf(lateral - radius, 0.0))
		var bonus := boss.point_bonus(i)
		var dealt := minf(_damage(strength, bonus, boss) * (HELD_BONUS if player.breath.is_on() else 1.0), boss.most_damage(i))
		var was_open := boss.is_open()
		var broke := boss.hit_point(i, dealt)
		boss.on_dash_hit(i, _is_full(strength), player)
		_wound(boss, _is_full(strength))
		_flash_over(boss)
		_plant_limpet(boss)
		_landed(pos, dealt, _is_full(strength), bonus, broke)
		_fire_magazine(boss, _is_full(strength))
		if broke:
			player.blood.win_back()
		if _is_full(strength):
			_perfect(boss)
			if was_open:
				player.reflexes.boss_hit(pos, broke)


static func _is_full(strength: float) -> bool:
	return strength >= 0.99


func _damage(strength: float, bonus: float, struck: Enemy) -> float:
	var out := damage * strength * bonus
	if _is_full(strength):
		out *= 1.0 + Upgrades.OVERCHARGE_BONUS * player.has_upgrade(&"overcharge")
		if player.reflexes.is_racing() and player.has_upgrade(&"adrenaline") >= 2:
			out *= Upgrades.ADRENALINE_BONUS
		if player.has_upgrade(&"open_wound") > 0:
			out *= 1.0 + Upgrades.WOUND_BONUS * struck.marks.wounds
		if struck.marks.is_melting():
			out *= Upgrades.MELT_BONUS
	if player.blood.is_on:
		out *= BloodPrice.BONUS
	if player.run_up.is_on:
		out *= RunUp.BONUS
	if player.dash.is_drawn:
		out *= Upgrades.DRAW_DAMAGE
	if player.has_upgrade(&"rubber_hull") > 0:
		out *= Upgrades.RUBBER_DAMAGE
	if player.has_upgrade(&"skewer") > 0:
		out *= 1.0 + Upgrades.SKEWER_BONUS * _pierced
	return out


## The dash meets a ship.
func ram(enemy: Enemy, to_enemy: Vector3, contact: Vector3) -> void:
	if enemy.blocks_ram(to_enemy) and not player.run_up.is_on:
		player.contacts.shield_bounce(enemy, to_enemy, contact)
		return
	var bonus := enemy.ram_damage_multiplier(to_enemy)
	var strength := _strength_on(enemy)
	var full := _is_full(strength)
	var dealt := _damage(strength, bonus, enemy)
	if full and player.has_upgrade(&"overcharge") >= 2:
		enemy.marks.uncover()
	if enemy.marks.is_covered():
		player.count("covered_hits")
	# Fling the ship aside, away from the dash line, and a little forward: bowling pins.
	var dir := player.dash.direction
	var side := to_enemy - dir * to_enemy.dot(dir)
	var is_aimed := side.length() >= 0.15
	if not is_aimed:
		side = Geo.right_of(dir) * (1.0 if randf() < 0.5 else -1.0)
	var push_dir := (side.normalized() * 0.75 + dir * 0.5).normalized()
	_plant_limpet(enemy)
	var force := knockback * lerpf(0.6, 1.0, strength)
	if player.has_upgrade(&"rubber_hull") > 0:
		force *= Upgrades.RUBBER_THROW
	_pierced += 1
	if player.has_upgrade(&"skewer") > 0:
		player.dash.extend(Upgrades.SKEWER_REACH)
	var aimed := push_dir if is_aimed else dir   # a ship hit dead center goes on ahead
	if player.breath.is_on():
		player.breath.keep(enemy, dealt * HELD_BONUS, push_dir * force, full, bonus, aimed)
	else:
		land(enemy, dealt, push_dir * force, full, bonus, aimed, contact)


## The blow lands, now or when slowed time ends (HeldBreath).
func land(enemy: Enemy, dealt: float, push: Vector3, full: bool, bonus: float, aimed: Vector3, contact: Vector3 = Vector3.INF) -> void:
	var at := enemy.global_position
	var shown := dealt * enemy.cover_factor()
	var stays := player.phantom.is_on()
	if player.has_upgrade(&"rubber_hull") > 0:
		enemy.throwing.make_bouncy(Upgrades.RUBBER_BOUNCES)
	var killed := enemy.take_ram(dealt, Vector3.ZERO if stays else push)
	if stays and not killed:
		player.phantom.keep(enemy, dealt, full)
	var thrown := not stays and (player.is_dashing and player.ball.grab(enemy) or enemy.throwing.ricochet(crashes(), null, aimed))
	if killed:
		player.reflexes.dash_killed(enemy, thrown, full)
	_wound(enemy, full)
	_flash_over(enemy)
	_landed(contact if contact != Vector3.INF else at, shown, full, bonus, killed, at)
	_fire_magazine(enemy, full)
	if full:
		if player.has_upgrade(&"heavy_prow") >= 2 and not enemy is Drone:
			enemy.throwing.stagger(1.5)
		_perfect(enemy)


## Strength depends on where the ship sits on the dash path, exactly as the wake shows.
func _strength_on(enemy: Enemy) -> float:
	var lateral := Geo.lateral(Geo.to(player.global_position, enemy.global_position), player.dash.direction)
	var strength := player.strength.along(player.dash.progress_at(enemy.global_position)) * player.strength.across(lateral)
	if _shines(enemy) or _sure.has(enemy.get_instance_id()):
		strength = 1.0
		player.count("juggles")
	if player.dash.is_slung:
		strength = 1.0   # a web makes it land perfectly
	return strength


## Open Wound: perfect hits in a row on the same ship.
func _wound(enemy: Enemy, full: bool) -> void:
	if player.has_upgrade(&"open_wound") > 0:
		enemy.marks.wounds = mini(enemy.marks.wounds + 1, Upgrades.WOUNDS_MOST) if full else 0


## Flashover: a ship already on fire goes up.
func _flash_over(enemy: Enemy) -> void:
	if player.has_upgrade(&"flashover") == 0 or not enemy.marks.is_burning():
		return
	player.count("flashovers")
	var at := enemy.global_position if not enemy.is_huge() else player.global_position
	Fx.burst(player, at, StateLook.tint(&"burning"), 26, 15.0, 0.24)
	Fx.warp(at, 5.5, 1.5, 0.35)
	player.weapons.blast(at, Upgrades.FLASHOVER_REACH, player.power(&"flashover"), StateLook.tint(&"burning"))
	enemy.marks.put_out()


## What a perfect hit sets off.
func _perfect(struck: Enemy) -> void:
	if player.has_upgrade(&"firebrand") > 0:
		struck.marks.ignite()
	player.backdraft.perfect_hit()


## Magazine: a perfect hit fires the shots, on level II any hit.
func _fire_magazine(struck: Enemy, full: bool) -> void:
	if full or player.has_upgrade(&"magazine") >= 2:
		player.magazine.fire_at(struck)


## How many crashes a ship thrown by Ricochet causes in a row.
func crashes() -> int:
	var n := player.has_upgrade(&"ricochet")
	return n + 1 if n > 0 else 0


func _plant_limpet(enemy: Enemy) -> void:
	var level := player.has_upgrade(&"drop_charges")
	if level == 0 or _limpets >= (LIMPETS_II if level >= 2 else 1):
		return
	_limpets += 1
	enemy.limpet.plant(player.power(&"drop_charges"))
	if player.has_combo(&"event_horizon"):
		GravityWell.open(player, enemy.global_position)
	player.count("limpets")


## A hit landed: everything it pays, and how it looks.
func _landed(contact: Vector3, dealt: float, full: bool, bonus: float, killed: bool, at: Vector3 = contact) -> void:
	player.count("prow_hits")
	player.thrusters.open_follow_up()
	player.reclaim.dash_landed()
	if full:
		player.count("full_hits")
	player.look.dash_hit(contact, dealt, full, bonus, killed)
	if full and player.has_upgrade(&"clean_cut") > 0:
		player.energy.earn(Upgrades.PIP, &"clean_cut")
	player.weapons.drop_bolt(at)
