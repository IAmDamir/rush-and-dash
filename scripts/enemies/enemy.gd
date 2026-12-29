class_name Enemy
extends RigidBody3D
## Base class for enemy ships. Physics body locked to the XZ plane.
## A rammed ship is "launched": for a short time it damages any ship it hits,
## which gives the billiards-style chain collisions. Ships knocked past the arena
## edge fall into the clouds and die.

signal died(enemy: Enemy)

@export var max_health: float = 50.0
@export var knockback_resistance: float = 1.0   ## divides knockback; heavy ships use > 1
@export var collision_damage_per_speed: float = 1.3   ## a crash hurts, but less than a dash
@export var launch_control_lock: float = 0.6     ## seconds without AI control after a hit
@export var hit_color: Color = Color(1.0, 0.5, 0.25)
@export var contact_damage: float = 12.0        ## damage to the player on side/rear contact

## Stats from an EnemyData resource, applied in _ready if set before adding to the tree.
var data: EnemyData = null
var health_multiplier: float = 1.0
## Armor layers: each layer absorbs one full-damage hit and breaks off visibly, so a
## tanky ship takes (armor_layers + 1) dashes and every dash shows progress.
var _armor_layers: Array = []   # Array of Array[Node3D], outermost first
var _armor_total: int = 0

var health: float
var is_dead: bool = false

## At or below this share of its hull a ship is crippled: slow, smoking, one small hit
## from death. A perfect dash leaves most basic ships in this state.
## Veterans turn up from sector 2 on. Each kind has its own answer to a dash:
##  anchored - cannot be thrown, and ships thrown at it just bounce off. Use rocks, or stagger it
##  jinking  - jets out of the lane of a dash that comes from far away, then needs time to recover
##  volatile - its wreck explodes and hurts everyone near, you too: mind where you throw it
const JINK_FROM := 5.4         ## a dash that starts closer than this always connects
const JINK_WAIT := 4.5
const VOLATILE_BLAST := 3.8
const VOLATILE_PLAYER := 11.0
const VOLATILE_SHIPS := 24.0
const LIMPET_TIME := 0.9
const CRIPPLED_AT := 0.3
## Damage share that gets through while a Shield Frigate covers the ship.
const COVER := 0.5
## Ships attack this much faster while the player is harpooned.
const FOCUS_FIRE := 1.6

## Ricochet upgrade: how far a hit ship looks for another ship to crash into, how fast it
## flies there, and how long it may take.
const RICOCHET_RANGE := 12.0
const RICOCHET_SPEED := 22.0
const RICOCHET_TIME := 0.8

## Chain Reaction: damage of the blast this ship sets off when it explodes (0 = none).
var blast_on_explode: float = 0.0
var blast_radius: float = 4.0

const SLING_SPEED := 26.0
const RICOCHET_AIM := 0.34     ## within 70 degrees of the throw counts as aimed at
var _ricochet_target: Enemy = null
var _ricochet_crashes: int = 0      ## crashes left in this ship's chain
var _ricochet_left: float = 0.0
var _crashed_with: int = 0          ## the last ship we crashed into, so one crash counts once
var _crashed_until: float = -1.0    ## Game.time
var _covered_until: float = -1.0   ## Game.time
var _smoke_wait: float = 0.0
var _launched_left: float = 0.0
var _wreck_left: float = 0.0
var _last_knock_speed: float = 0.0
var _control_lock_left: float = 0.0
var _hull_material: StandardMaterial3D
var _visual: Node3D
## The special state shown on the ship and around it, see StateLook.
var look: StringName = &""
var ai_off: bool = false            ## a tutorial target: it only brakes
var veteran: StringName = &""       ## "", anchored, jinking or volatile
var _jink_wait: float = 0.0
var _dash_seen: int = -1
var _limpet: float = 0.0            ## damage of a Limpet Charge on this ship (0 = none)
var _limpet_left: float = 0.0
var _limpet_node: Node3D = null
var _lock: LockMark = null
var _lock_until: float = -1.0      ## Game.time
var _pulled_until: float = -1.0
var _burning_until: float = -1.0


func _ready() -> void:
	add_to_group("enemies")
	if data != null:
		data.apply_to(self)
	if can_fall():   # bosses have their own numbers
		health_multiplier *= Game.threat_hull
	max_health = roundf(max_health * health_multiplier)
	health = max_health
	gravity_scale = 0.0
	axis_lock_linear_y = true
	axis_lock_angular_x = true
	axis_lock_angular_z = true
	linear_damp = 1.4
	angular_damp = 3.0
	contact_monitor = true
	max_contacts_reported = 6
	continuous_cd = true
	collision_layer = 1 << 2                          # enemies
	collision_mask = (1 << 0) | (1 << 1) | (1 << 2)   # world + player + enemies
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.55
	pm.friction = 0.2
	physics_material_override = pm
	body_entered.connect(_on_body_entered)
	_visual = $Visual
	_build_visual()
	if veteran != &"":
		ShipMeshes.build_veteran(_visual, veteran, hit_radius() + 0.35)
	_spawn_in()


## Override to build meshes under _visual and set _hull_material.
func _build_visual() -> void:
	pass


## Override for movement and attacks. Only called while the ship is in control.
func _ai(_delta: float) -> void:
	pass


## Override: true if a player ram arriving along `ram_dir` (player -> us) is blocked.
func blocks_ram(_ram_dir: Vector3) -> bool:
	return false


## Override: damage multiplier for a player ram arriving along `ram_dir` (e.g. from behind).
func ram_damage_multiplier(_ram_dir: Vector3) -> float:
	return 1.0


## Override: false for ships that must never fall off the edge (the boss).
func can_fall() -> bool:
	return true


## Override: true for the boss. Dashes hit its weak points instead of its center.
func is_huge() -> bool:
	return false


## The weak points the dash in progress can hit.
func dash_points(_player: Player) -> Array[int]:
	return exposed_points()


## Called when the player starts a dash.
func on_dash_start(_player: Player) -> void:
	pass


## Weak points (only huge ships have them): indexes that a dash can damage right now.
func exposed_points() -> Array[int]:
	return []


func point_position(_i: int) -> Vector3:
	return global_position


func point_radius(_i: int) -> float:
	return 1.0


## Override: true while the player's dash may end on top of this huge ship.
func lets_land() -> bool:
	return false


## Override: the player's dash has just hit weak point `_i`, after hit_point().
func on_dash_hit(_i: int, _perfect: bool, _player: Player) -> void:
	pass


## The player's dash cut weak point `i`. Returns true if that destroyed it.
func hit_point(_i: int, _amount: float) -> bool:
	return false


## Damage multiplier for dashes landing on a weak point right now.
func dash_bonus() -> float:
	return 1.0


## Damage multiplier for one weak point. By default all share dash_bonus().
func point_bonus(_i: int) -> float:
	return dash_bonus()


## Override: true if a dash along `dir` that reaches point `i` is stopped there. `lateral` is how
## far off the dash's center line the point lies.
func guards_point(_i: int, _dir: Vector3, _lateral: float) -> bool:
	return false


## Override: what happens to a player whose dash was stopped by a guarded point.
func on_guarded(_player: Player, _dir: Vector3) -> void:
	pass


## Override: dash charge the player gets back when this ship dies.
func dash_refund() -> float:
	return 0.0


## Override: a rock the player sent flying hits this ship. True if the ship deals with it itself.
func on_rock(_rock: FloatingRock, _dir: Vector3) -> bool:
	return false


## Override: how far from the center blasts and drones still touch the hull.
func hit_radius() -> float:
	return 0.8


## Override: visual/audio reaction when a ram is blocked.
func on_shield_hit(_contact: Vector3, _was_dash: bool) -> void:
	pass


func _physics_process(delta: float) -> void:
	_process_ricochet(delta)
	_update_look()
	if _limpet > 0.0:
		_limpet_left -= delta
		if _limpet_left <= 0.0:
			_set_off_limpet()
	if is_dead:
		_process_wreck(delta)
		return
	_launched_left = maxf(_launched_left - delta, 0.0)
	_control_lock_left = maxf(_control_lock_left - delta, 0.0)
	var flat := Vector3(global_position.x, 0.0, global_position.z)
	if flat.length() > Game.ARENA_RADIUS + 1.0 and can_fall():
		_fall_off_edge()
		return
	if veteran == &"jinking":
		_watch_for_dash(delta)
	if _control_lock_left <= 0.0:
		if ai_off:
			_steer(Vector3.ZERO, 3.0)
		else:
			_ai(delta)
	elif is_launched():
		_knocked()
	if is_crippled():
		_smoke_wait -= delta
		if _smoke_wait <= 0.0:
			_smoke_wait = 0.22
			Fx.burst(self, global_position, Color(1.0, 0.45, 0.15), 3, 3.5, 0.16)


## Override: every frame while a hit has thrown this ship out of control.
func _knocked() -> void:
	pass


## How fast a shot must fly to reach a player who outruns the shooter.
const CHASE_SHOT := 21.0


## The one special state this ship shows right now, the most important one first.
func _current_look() -> StringName:
	if is_dead:
		if veteran == &"volatile":
			return &"volatile"
		return &"armed" if blast_on_explode > 0.0 or _limpet > 0.0 else &"thrown"
	if is_flying():
		return &"dash_now"
	if _limpet > 0.0:
		return &"armed"
	if is_locked():
		return &"locked"
	if Game.time < _burning_until:
		return &"burning"
	if is_crippled():
		return &"crippled"
	if Game.time < _pulled_until:
		return &"pulled"
	if is_enraged():
		return &"enraged"
	if is_covered():
		return &"covered"
	if Game.is_focused():
		return &"slowed"
	if veteran == &"jinking" and _jink_wait > 0.0:
		return &""   # spent: now it can be caught
	return veteran


func _update_look() -> void:
	if is_locked() == (_lock == null):
		_update_lock_mark()
	var now := _current_look()
	if now != look:
		look = now
		StateLook.apply(_visual, now)


## Override: true while the ship acts on another ship's order.
func is_enraged() -> bool:
	return false


## Jinking ships dodge a dash that starts far away. Up close they have no time to.
func _watch_for_dash(delta: float) -> void:
	_jink_wait -= delta
	var player := Game.player as Player
	if not is_instance_valid(player) or not player.is_dashing or int(player.stats.dashes) == _dash_seen:
		return
	_dash_seen = int(player.stats.dashes)
	if _jink_wait > 0.0 or _control_lock_left > 0.0:
		return
	var dir := player.get_forward()
	var rel := global_position - player.global_position
	rel.y = 0.0
	var ahead := rel.dot(dir)
	var side := rel - dir * ahead
	if ahead < JINK_FROM or ahead > 15.0 or side.length() > 2.8:
		return
	_jink_wait = JINK_WAIT
	_control_lock_left = 0.28
	var out := side.normalized() if side.length() > 0.15 else Vector3(-dir.z, 0.0, dir.x) * (1.0 if randf() < 0.5 else -1.0)
	linear_velocity = out * 23.0
	player.stats["jinks"] = int(player.stats.get("jinks", 0)) + 1
	var tint := StateLook.tint(&"jinking")
	Fx.burst(self, global_position - out * 1.2, tint, 12, 10.0, 0.13)
	Fx.flash(self, global_position, tint, 3.0, 7.0, 0.25)
	Fx.warp(global_position, 3.5, 1.0, 0.3)


## Limpet Charge: a bomb this ship carries until it crashes or time runs out.
func plant_charge(damage: float) -> void:
	if is_dead or _limpet > 0.0:
		return
	_limpet = damage
	_limpet_left = LIMPET_TIME
	_limpet_node = Node3D.new()
	_limpet_node.position.y = 1.0
	_visual.add_child(_limpet_node)
	ShipMeshes.build_mine(_limpet_node, 0.38)
	Fx.flash(self, global_position, StateLook.tint(&"armed"), 3.0, 6.0, 0.2)


func _set_off_limpet() -> void:
	var damage := _limpet
	_limpet = 0.0
	if is_instance_valid(_limpet_node):
		_limpet_node.queue_free()
	var player := Game.player as Player
	if is_instance_valid(player) and damage > 0.0:
		player.limpet_blast(self, damage)


## Heavy Prow: no control for a while, whatever kind of ship it is.
func stagger(duration: float) -> void:
	if is_dead:
		return
	_control_lock_left = maxf(_control_lock_left, duration)
	Fx.ring(self, global_position, Color(1.0, 0.9, 0.5), hit_radius() + 1.6, 0.3)


func uncover() -> void:
	_covered_until = -1.0


func is_anchored() -> bool:
	return veteran == &"anchored" and not is_dead


func set_pulled() -> void:
	_pulled_until = Game.time + 0.15


func set_burning() -> void:
	_burning_until = Game.time + 0.5


## Target Lock: the player's next dash on this ship counts as perfect wherever it lands.
func lock_on() -> void:
	_lock_until = Game.time + Upgrades.LOCK_TIME
	Fx.ring(self, global_position, StateLook.tint(&"locked"), hit_radius() + 2.2, 0.25)
	Fx.flash(self, global_position, StateLook.tint(&"locked"), 3.5, 7.0, 0.3)
	Fx.warp(global_position, hit_radius() + 3.0, 0.9, 0.35)


func is_locked() -> bool:
	return not is_dead and Game.time < _lock_until


func lock_left() -> float:
	return maxf(_lock_until - Game.time, 0.0)


## Spends the mark. Returns false if there was none.
func use_lock() -> bool:
	if not is_locked():
		return false
	_lock_until = -1.0
	var player := Game.player as Player
	if is_instance_valid(player):
		player.stats["locks_used"] = int(player.stats.get("locks_used", 0)) + 1
	Fx.ring(self, global_position, StateLook.tint(&"locked"), hit_radius() + 3.5, 0.3)
	return true


func _update_lock_mark() -> void:
	if _lock != null:
		_lock.queue_free()
		_lock = null
	else:
		_lock = LockMark.put_on(self)


## Tiny ships die to anything, so only real hulls count as crippled.
func is_crippled() -> bool:
	return not is_dead and can_fall() and max_health > 20.0 and health <= max_health * CRIPPLED_AT


func is_covered() -> bool:
	return Game.time < _covered_until


func cover() -> void:
	_covered_until = Game.time + 0.3


func cover_factor() -> float:
	return COVER if is_covered() else 1.0


## What a hit of `amount` (not the player's own ram) will really take off. For numbers on screen.
func shown_damage(amount: float) -> float:
	return amount * cover_factor()


## Ships start working together in earnest from this threat level on (0-based).
const TEAMWORK_FROM := 1


static func teamwork() -> bool:
	return Game.threat >= TEAMWORK_FROM


## Counts how often ships help each other, for automated playtests.
func _note_team(what: String) -> void:
	var player := Game.player as Player
	if is_instance_valid(player):
		var team: Dictionary = player.stats.get_or_add("team", {})
		team[what] = int(team.get(what, 0)) + 1


## Orders up to `count` of the nearest drones around `at` to dive at the player.
func _call_drones(at: Vector3, reach: float, count: int, wait: float, gap: float, color: Color) -> void:
	var near: Array[Drone] = []
	for n in get_tree().get_nodes_in_group("drones"):
		var d := n as Drone
		if d != null and not d.is_dead and d.global_position.distance_to(at) < reach:
			near.append(d)
	near.sort_custom(func(a: Drone, b: Drone) -> bool:
		return a.global_position.distance_squared_to(at) < b.global_position.distance_squared_to(at))
	for i in mini(count, near.size()):
		near[i].rally(wait + gap * i)
		Fx.beam(self, global_position, near[i].global_position, color, 0.3)


## Speed of attack timers: rises with the threat level, and while the player is harpooned.
func attack_rate() -> float:
	var player := Game.player as Player
	var held := is_instance_valid(player) and player.is_tethered()
	return Game.threat_rate * (FOCUS_FIRE if held else 1.0)


func is_launched() -> bool:
	return _launched_left > 0.0


## Thrown and still moving fast: it glows blue, and any dash into it lands perfectly.
func is_flying() -> bool:
	return is_launched() and can_fall() and not is_dead and not is_anchored() \
		and (_ricochet_crashes > 0 or linear_velocity.length() > 4.0)


## A dead ship still flying as a wreck (see _become_wreck).
func is_wreck() -> bool:
	return is_dead and _wreck_left > 0.0


## Hit by the player's ship. `knockback` is a velocity change. Returns true if this killed us.
func take_ram(damage: float, knockback: Vector3, cause: StringName = &"ram") -> bool:
	if is_dead:
		return false
	if veteran == &"anchored":
		# It takes the hit and stays where it is, still in control.
		apply_central_impulse(knockback * mass / knockback_resistance * 0.08)
		_last_knock_speed = 0.0
		_control_lock_left = maxf(_control_lock_left, 0.12)
		Fx.ring(self, global_position, StateLook.tint(&"anchored"), hit_radius() + 1.0, 0.2)
		return take_damage(damage, cause)
	apply_central_impulse(knockback * mass / knockback_resistance)
	_last_knock_speed = knockback.length() / knockback_resistance
	apply_torque_impulse(Vector3.UP * randf_range(-1.0, 1.0) * knockback.length() * 0.3 * mass)
	_launched_left = 1.0
	_control_lock_left = launch_control_lock
	return take_damage(damage, cause)


## Ricochet upgrade: throws this ship at the nearest other ship. The crash passes the throw
## on until `crashes` is used up. Works on a ship that was just destroyed too: its wreck
## flies on. Returns false if there is nothing to hit.
func ricochet(crashes: int, from: Enemy = null, toward: Vector3 = Vector3.ZERO) -> bool:
	if crashes <= 0 or veteran == &"anchored" or not can_fall() or (is_dead and not is_wreck()):
		return false
	var best: Enemy = null
	var best_d := RICOCHET_RANGE
	var best_aimed := false
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or e == self or e == from or e.is_dead or e.is_huge():
			continue
		var to := e.global_position - global_position
		to.y = 0.0
		var d := to.length()
		if d >= RICOCHET_RANGE:
			continue
		# A ship on the side it was thrown to comes before any nearer one elsewhere.
		var aimed := toward != Vector3.ZERO and to.normalized().dot(toward) > RICOCHET_AIM
		if (aimed and not best_aimed) or (aimed == best_aimed and d < best_d):
			best_d = d
			best = e
			best_aimed = aimed
	if best == null:
		return false
	_ricochet_target = best
	_ricochet_crashes = crashes
	_ricochet_left = RICOCHET_TIME
	_launched_left = maxf(_launched_left, RICOCHET_TIME)
	_control_lock_left = maxf(_control_lock_left, RICOCHET_TIME)
	if is_dead:
		_wreck_left = maxf(_wreck_left, RICOCHET_TIME)
	Fx.beam(self, global_position, best.global_position, Color(1.0, 0.8, 0.35), 0.3)
	return true


## A sling web catches this thrown ship and flings it at the nearest other ship, or back the way
## it came. Either way it shows the blue light again.
func sling(normal: Vector3) -> void:
	if _ricochet_target != null:
		return   # already on its way to a crash
	if ricochet(1):
		return
	var way := Vector3(linear_velocity.x, 0.0, linear_velocity.z).bounce(normal).normalized()
	linear_velocity = way * SLING_SPEED / sqrt(maxf(knockback_resistance, 1.0))
	_launched_left = maxf(_launched_left, 1.0)
	_control_lock_left = maxf(_control_lock_left, launch_control_lock)


## Holds a thrown ship on course until it crashes or runs out of time.
func _process_ricochet(delta: float) -> void:
	if _ricochet_target == null:
		return
	_ricochet_left -= delta
	if not is_instance_valid(_ricochet_target) or _ricochet_target.is_dead or _ricochet_left <= 0.0:
		_ricochet_target = null
		_ricochet_crashes = 0
		return
	var to := _ricochet_target.global_position - global_position
	to.y = 0.0
	linear_velocity = to.normalized() * RICOCHET_SPEED / sqrt(maxf(knockback_resistance, 1.0))
	# Ships that were already touching never report a new contact.
	if _ricochet_left < RICOCHET_TIME - 0.05 and _ricochet_target in get_colliding_bodies():
		_on_body_entered(_ricochet_target)


## Called on the ship that did the throwing part of a crash: the ship it hit flies on.
func _pass_ricochet(other: Enemy) -> void:
	var left := _ricochet_crashes - 1
	_ricochet_target = null
	_ricochet_crashes = 0
	if left > 0 and is_instance_valid(other):
		other.ricochet(left, self)


func _count_crash(other: Enemy) -> void:
	Sound.play(&"crash", global_position)
	_crashed_with = other.get_instance_id()
	_crashed_until = Game.time + 0.25
	other._crashed_with = get_instance_id()
	other._crashed_until = _crashed_until
	var player := Game.player as Player
	if is_instance_valid(player):
		player.stats["crashes"] = int(player.stats.get("crashes", 0)) + 1
		if _ricochet_crashes > 0:
			player.stats["ricochets"] = int(player.stats.get("ricochets", 0)) + 1


func take_damage(amount: float, cause: StringName = &"damage") -> bool:
	if is_dead or amount <= 0.0:
		return false
	health -= amount * cover_factor()
	_flash()
	if health <= 0.0:
		die(cause)
		return true
	_update_armor()
	return false


## Registers one armor layer made of the given plate meshes (children of the visual).
func add_armor_layer(plates: Array) -> void:
	_armor_layers.append(plates)
	_armor_total = _armor_layers.size()


## Health is split into (layers + 1) equal segments; a layer breaks each time
## health drops below a segment boundary.
func _update_armor() -> void:
	if _armor_total == 0:
		return
	var segment := max_health / float(_armor_total + 1)
	var should_keep := maxi(ceili(health / segment - 0.001) - 1, 0)
	while _armor_layers.size() > should_keep:
		_break_armor_layer(_armor_layers.pop_front())


func _break_armor_layer(plates: Array) -> void:
	Sound.play(&"crash", global_position, 0.0, 0.8)
	Game.shake(0.25)
	for p: Node3D in plates:
		if not is_instance_valid(p):
			continue
		var xform := p.global_transform
		p.get_parent().remove_child(p)
		get_tree().current_scene.add_child(p)
		StateLook.apply(p, &"")
		p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		p.global_transform = xform
		var out := xform.origin - global_position
		out.y = 0.0
		out = out.normalized() if out.length() > 0.01 else Vector3.RIGHT
		var tw := p.create_tween().set_parallel(true)
		tw.tween_property(p, "global_position", xform.origin + out * 4.5 + Vector3.UP * 1.5, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(p, "rotation", p.rotation + Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6)), 0.55)
		tw.tween_property(p, "scale", Vector3.ONE * 0.05, 0.25).set_delay(0.35)
		tw.chain().tween_callback(p.queue_free)
		Fx.burst(self, xform.origin, Color(1.0, 0.8, 0.45), 12, 10.0, 0.16)
	Fx.flash(self, global_position, Color(1.0, 0.8, 0.5), 4.0, 8.0, 0.3)


func _on_body_entered(body: Node) -> void:
	if body is Player:
		# We flew into the player: let the player resolve prow vs side.
		if not is_dead:
			(body as Player).receive_contact(self)
		return
	if _limpet > 0.0 and _limpet_left < LIMPET_TIME - 0.06 and (body is FloatingRock or body is Enemy):
		_set_off_limpet.call_deferred()
	if body is FloatingRock:
		_hit_rock(body as FloatingRock)
		return
	var other := body as Enemy
	if other == null or other.is_dead:
		return
	if other.is_anchored() and (is_wreck() or is_launched()):
		_bounce_off_anchor(other)
		return
	if is_dead:
		if _wreck_left > 0.0:
			_wreck_hit(other)
		return
	if not is_launched():
		return
	if _crashed_with == other.get_instance_id() and Game.time < _crashed_until:
		return   # both ships report the same crash
	var rel_speed := (linear_velocity - other.linear_velocity).length()
	var thrown := _ricochet_crashes > 0
	if rel_speed < 5.0 and not thrown:
		return
	_count_crash(other)
	var dmg := rel_speed * collision_damage_per_speed * Game.launch_damage_multiplier
	var own := dmg * 0.5
	if thrown:
		dmg = maxf(dmg, float(Upgrades.DAMAGE[&"ricochet"]))
		own = dmg
		other._last_knock_speed = RICOCHET_SPEED   # if this kills it, its wreck flies on
		Fx.ring(self, (global_position + other.global_position) * 0.5, Color(1.0, 0.8, 0.35), 3.0, 0.25)
	var contact := (global_position + other.global_position) * 0.5
	Fx.burst(self, contact, Color(1.0, 0.8, 0.4), 12, 10.0, 0.14)
	Fx.number(self, contact, other.shown_damage(dmg), Color(1.0, 0.85, 0.4))
	Game.shake(0.2)
	Game.hitstop(0.03)
	# Only a hard crash passes the launch on. A bump just shakes the other ship for a moment.
	if thrown or rel_speed > 16.0:
		other._launched_left = maxf(other._launched_left, 0.6)
		other._control_lock_left = maxf(other._control_lock_left, launch_control_lock)
	else:
		other._control_lock_left = maxf(other._control_lock_left, 0.15)
	other.take_damage(dmg, &"collision")
	if thrown:
		_pass_ricochet(other)
	take_damage(own, &"collision")


## An anchored ship does not budge: what is thrown at it takes the crash alone.
func _bounce_off_anchor(anchor: Enemy) -> void:
	var tint := StateLook.tint(&"anchored")
	var contact := (global_position + anchor.global_position) * 0.5
	Fx.ring(self, contact, tint, 2.6, 0.22)
	Fx.burst(self, contact, tint, 10, 9.0, 0.12)
	Fx.flash(self, contact, tint, 3.0, 6.0, 0.2)
	var speed := linear_velocity.length()
	_ricochet_target = null
	_ricochet_crashes = 0
	if is_dead:
		_wreck_left = 0.0
		_explode()
	elif speed > 5.0:
		_launched_left = 0.0
		take_damage(speed * collision_damage_per_speed, &"collision")


func die(cause: StringName) -> void:
	if is_dead:
		return
	is_dead = true
	Game.report_kill(self, cause)
	died.emit(self)
	# The impulse from this frame's ram may not show in linear_velocity yet.
	if maxf(linear_velocity.length(), _last_knock_speed) > 8.0:
		_become_wreck()
	else:
		_explode()


func _explode() -> void:
	Sound.play(&"kill" if max_health > 20.0 else &"kill_small", global_position)
	collision_layer = 0
	collision_mask = 0
	Fx.burst(self, global_position, hit_color, 30, 15.0, 0.28)
	Fx.burst(self, global_position, Color(1.0, 0.9, 0.6), 14, 8.0, 0.18)
	Fx.ring(self, global_position, hit_color, 4.5, 0.35)
	Fx.flash(self, global_position, Color(1.0, 0.6, 0.3), 7.0, 11.0, 0.45)
	Fx.shockwave(self, global_position, 5.0, 6.0, self)
	if veteran == &"volatile":
		_volatile_blast()
	if _limpet > 0.0:
		_set_off_limpet()
	var player := Game.player as Player
	if blast_on_explode > 0.0 and is_instance_valid(player):
		player.chain_blast.call_deferred(global_position, blast_radius, blast_on_explode)
	queue_free()


func _volatile_blast() -> void:
	Sound.play(&"explosion", global_position, -3.0)
	var tint := StateLook.tint(&"volatile")
	Fx.ring(self, global_position, tint, VOLATILE_BLAST, 0.35)
	Fx.burst(self, global_position, tint, 26, 14.0, 0.26)
	Fx.flash(self, global_position, tint, 8.0, 12.0, 0.4)
	Fx.warp(global_position, VOLATILE_BLAST * 1.6, 1.7, 0.4)
	Game.shake(0.3)
	var player := Game.player as Player
	if is_instance_valid(player) and not player.is_dead:
		var off := player.global_position - global_position
		off.y = 0.0
		if off.length() < VOLATILE_BLAST and not player.is_invulnerable():
			player.take_damage(VOLATILE_PLAYER, player.global_position)
			player.apply_push(off.normalized() * 12.0)
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or e == self or e.is_dead or e.global_position.distance_to(global_position) > VOLATILE_BLAST + e.hit_radius():
			continue
		Fx.number(self, e.global_position, e.shown_damage(VOLATILE_SHIPS), tint)
		e.take_damage.call_deferred(VOLATILE_SHIPS, &"volatile")


## A ship killed at speed keeps flying as a burning wreck for a moment.
## It smashes into other ships, then explodes. The player passes through it.
func _become_wreck() -> void:
	_wreck_left = 0.7
	collision_layer = 0
	collision_mask = (1 << 2) | (1 << 0)   # other enemies and rocks
	linear_damp = 0.4
	Fx.burst(self, global_position, hit_color, 16, 10.0, 0.2)
	if _hull_material != null:
		_hull_material.emission_enabled = true
		_hull_material.emission = Color(1.0, 0.45, 0.15)
		_hull_material.emission_energy_multiplier = 2.0
	apply_torque_impulse(Vector3.UP * randf_range(-8.0, 8.0) * mass)


func _process_wreck(delta: float) -> void:
	if _wreck_left <= 0.0:
		return
	_wreck_left -= delta
	var flat := Vector3(global_position.x, 0.0, global_position.z)
	if _wreck_left <= 0.0 or flat.length() > Game.ARENA_RADIUS + 1.0:
		_wreck_left = 0.0
		_explode()


func _hit_rock(rock: FloatingRock) -> void:
	if is_dead:
		if _wreck_left > 0.0:
			_wreck_left = 0.0
			Game.shake(0.3)
			_explode()
		return
	if not is_launched():
		return
	var speed := linear_velocity.length()
	if speed < 5.0:
		return
	var dmg := speed * collision_damage_per_speed * 1.3
	var contact := global_position.lerp(rock.global_position, 0.5)
	Fx.burst(self, contact, Color(0.85, 0.8, 0.9), 12, 9.0, 0.16)
	Fx.number(self, contact, shown_damage(dmg), Color(1.0, 0.85, 0.4))
	Game.shake(0.2)
	Game.hitstop(0.03)
	take_damage(dmg, &"collision")


func _wreck_hit(other: Enemy) -> void:
	_wreck_left = 0.0
	var rel_speed := (linear_velocity - other.linear_velocity).length()
	_count_crash(other)
	var dmg := maxf(rel_speed * collision_damage_per_speed * 1.2, 18.0)
	if _ricochet_crashes > 0:
		dmg = maxf(dmg, float(Upgrades.DAMAGE[&"ricochet"]))
	var contact := (global_position + other.global_position) * 0.5
	Fx.number(self, contact, other.shown_damage(dmg), Color(1.0, 0.85, 0.4), true)
	Fx.ring(self, contact, Color(1.0, 0.7, 0.3), 3.0, 0.25)
	Game.shake(0.35)
	Game.hitstop(0.05)
	var push := linear_velocity * 0.7
	push.y = 0.0
	other.take_ram(dmg, push, &"collision")
	_pass_ricochet(other)
	_explode()


func _fall_off_edge() -> void:
	is_dead = true
	collision_layer = 0
	collision_mask = 0
	freeze = true
	Game.report_kill(self, &"fall")
	died.emit(self)
	var tw := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).set_parallel(true)
	tw.tween_property(self, "global_position:y", -14.0, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(_visual, "rotation:x", randf_range(-1.2, 1.2), 0.9)
	tw.tween_property(_visual, "scale", Vector3.ONE * 0.5, 0.9)
	tw.chain().tween_callback(func() -> void:
		Fx.burst(self, global_position, Color(0.9, 0.9, 1.0), 16, 8.0, 0.3)
		queue_free())


func _flash() -> void:
	if _hull_material == null:
		return
	_hull_material.emission_enabled = true
	_hull_material.emission = Color(1.0, 1.0, 1.0)
	_hull_material.emission_energy_multiplier = 3.0
	var tw := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_property(_hull_material, "emission_energy_multiplier", 0.0, 0.15)


func _spawn_in() -> void:
	_visual.scale = Vector3.ONE * 0.05
	var tw := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_property(_visual, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Steers toward `desired_velocity` with a force, keeping physics in charge.
func _steer(desired_velocity: Vector3, strength: float) -> void:
	if is_crippled():
		desired_velocity *= 0.5
	apply_central_force((desired_velocity - linear_velocity) * mass * strength)


## Turns the ship's nose (-Z) toward a world point.
func _face(point: Vector3, turn_rate: float) -> void:
	var to := point - global_position
	to.y = 0.0
	if to.length() < 0.1:
		return
	var target_yaw := atan2(-to.x, -to.z)
	var diff := angle_difference(rotation.y, target_yaw)
	angular_velocity.y = clampf(diff * 5.0, -turn_rate, turn_rate)
