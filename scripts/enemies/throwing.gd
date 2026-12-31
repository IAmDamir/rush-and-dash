class_name Throwing
extends EnemyPart
## What happens to a ship that was hit hard. It is "launched": out of control, and for a short time
## it damages any ship it crashes into, which gives the billiards-style chains. A ship destroyed at
## speed flies on as a wreck and explodes where it lands. Ricochet picks what it crashes into.

@export var crash_damage_per_speed: float = 1.3   ## a crash hurts, but less than a dash
@export var control_lock: float = 0.6             ## seconds without AI control after a hit

## Ricochet upgrade: how far a hit ship looks for another ship to crash into, how fast it
## flies there, and how long it may take.
const RICOCHET_RANGE := 12.0
const RICOCHET_SPEED := 22.0
const RICOCHET_TIME := 0.8
const RICOCHET_AIM := 0.34     ## only ships within 70 degrees of the throw
const SLING_SPEED := 26.0
const ELASTIC_SPEED := 22.0    ## of a ship an Elastic Knot has flung, at least
const EDGE_SPEED := 26.0       ## off the arena edge, after an Elastic Knot
const WRECK_TIME := 0.7
const WRECK_SPEED := 8.0       ## destroyed at this speed or faster, a ship flies on as a wreck
const CRASH_SPEED := 5.0       ## slower bumps do no damage
const HARD_SPEED := 16.0       ## a crash this hard launches the other ship too
const BOUNCE_COLOR := Color(0.55, 1.0, 0.65)
const CRASH_COLOR := Color(1.0, 0.8, 0.35)

var _launched_left: float = 0.0
var _no_control_left: float = 0.0
var _wreck_left: float = 0.0
var _going_in: Vector3 = Vector3.ZERO   ## speed before this physics step, see _impact()
var _knock_speed: float = 0.0       ## from the last hit: it may not show in linear_velocity yet
var _target: Enemy = null           ## the ship a Ricochet flies at
var _crashes: int = 0               ## crashes left in this ship's chain
var _target_left: float = 0.0
var _carried: bool = false          ## on the prow of a Wrecking Ball
var _layer_was: int = 0
var _mask_was: int = 0
var _by_dash: bool = false          ## the dash threw it: what it destroys counts as a direct kill
var _bounces: int = 0               ## Rubber Hull: crashes after which it flies on
var _elastic: int = 0               ## Elastic Knot: bounces of its own, off ships and off the edge
var _elastic_until: float = -1.0    ## Game.time
var _crashed_with: int = 0          ## the last ship we crashed into, so one crash counts once
var _crashed_until: float = -1.0    ## Game.time


func tick(delta: float) -> void:
	_launched_left = maxf(_launched_left - delta, 0.0)
	_no_control_left = maxf(_no_control_left - delta, 0.0)
	if not is_launched() and not _carried:
		_by_dash = false
	if is_elastic() and is_launched() and not _carried:   # nothing slows it down
		var way := Geo.flat(ship.linear_velocity)
		if way.length() < ELASTIC_SPEED / _heaviness() and way.length() > 0.5:
			ship.linear_velocity = way.normalized() * ELASTIC_SPEED / _heaviness()
	if is_launched() and not _carried and not ship.is_huge():
		_meet_boss()


## Bosses have no body to bump into, or one that moves out of the way: a thrown ship finds the hull
## by itself, and bounces off.
func _meet_boss() -> void:
	for boss in Boss.all(self):
		if boss.is_dead or not boss.covers(ship.global_position, ship.hit_radius()) or (_crashed_with == boss.get_instance_id() and Game.time < _crashed_until):
			continue
		var speed := maxf(_impact().length(), CRASH_SPEED)
		var damage := maxf(speed * crash_damage_per_speed, float(Upgrades.DAMAGE[&"ricochet"]) if _crashes > 0 else 0.0)
		_count_crash(boss, speed)
		_crashed_until = Game.time + 1.0
		var at := ship.global_position
		Fx.burst(ship, at, Color(1.0, 0.8, 0.4), 16, 12.0, 0.16)
		Fx.ring(ship, at, CRASH_COLOR, 3.4, 0.25)
		Fx.number(ship, at, boss.shown_damage(damage), Color(1.0, 0.85, 0.4))
		Game.shake(0.25)
		Game.hitstop(0.03)
		Game.count("boss_crashes")
		boss.take_damage(damage, &"collision")
		_drop_target()
		var away := Geo.to(boss.view_point(), at)
		ship.linear_velocity = (away.normalized() if away.length() > 0.2 else Vector3.BACK) * minf(speed * 0.6, 14.0)
		ship.take_damage(damage * 0.5 * ship.crash_share(), &"collision")
		return


func remember_speed() -> void:
	_going_in = ship.linear_velocity


func has_control() -> bool:
	return _no_control_left <= 0.0


func is_launched() -> bool:
	return _launched_left > 0.0


## Thrown and still moving fast: it glows blue, and any dash into it lands perfectly.
func is_flying() -> bool:
	return is_launched() and not _carried and ship.can_fall() and not ship.is_dead and not ship.is_anchored() \
		and (_crashes > 0 or ship.linear_velocity.length() > 4.0)


## A dead ship still flying as a wreck.
func is_wreck() -> bool:
	return ship.is_dead and _wreck_left > 0.0


## No control for at least this long.
func lock_control(duration: float) -> void:
	_no_control_left = maxf(_no_control_left, duration)


## Hit hard: `knockback` is a velocity change.
func launch(knockback: Vector3) -> void:
	ship.apply_central_impulse(knockback * ship.mass / ship.knockback_resistance)
	_knock_speed = knockback.length() / ship.knockback_resistance
	ship.apply_torque_impulse(Vector3.UP * randf_range(-1.0, 1.0) * knockback.length() * 0.3 * ship.mass)
	_launched_left = 1.0
	_no_control_left = control_lock


## Anchored: it takes the hit and stays where it is, still in control.
func hold_ground(knockback: Vector3) -> void:
	ship.apply_central_impulse(knockback * ship.mass / ship.knockback_resistance * 0.08)
	_knock_speed = 0.0
	lock_control(0.12)
	Fx.ring(ship, ship.global_position, StateLook.tint(&"anchored"), ship.hit_radius() + 1.0, 0.2)


## Hit by the player's dash.
func dashed() -> void:
	_by_dash = true


## What a kill by a crash of this ship goes down as.
func crash_cause() -> StringName:
	return &"thrown" if _by_dash else &"collision"


## Rubber Hull: it flies on after its next crashes, and they hurt it as much as the other ship.
func make_bouncy(times: int) -> void:
	_bounces = times


## Flung by an Elastic Knot: for `time` seconds it bounces off the next ships and off the edge. This
## adds to what Rubber Hull gives.
func fling(velocity: Vector3, times: int, time: float) -> void:
	if ship.is_anchored():
		hold_ground(velocity)
		return
	_elastic = times
	_elastic_until = Game.time + time
	launch(velocity)
	_launched_left = 1.5


func is_elastic() -> bool:
	return _elastic > 0 and Game.time < _elastic_until


func _bounces_on() -> bool:
	return _bounces > 0 or is_elastic()


## At the edge: back in, toward the nearest other ship. False if it falls.
func bounce_off_edge() -> bool:
	if not is_elastic():
		return false
	_elastic -= 1
	_drop_target()
	var inward := -Geo.flat(ship.global_position).normalized()
	var goal := inward
	var best := INF
	for e in Enemy.alive(self):
		var to := Geo.to(ship.global_position, e.global_position)
		if e != ship and to.length() < best and to.normalized().dot(inward) > 0.25:
			best = to.length()
			goal = to.normalized()
	ship.global_position = -inward * (Game.ARENA_RADIUS - 0.2)
	ship.linear_velocity = (inward * 0.5 + goal).normalized() * EDGE_SPEED / _heaviness()
	_launched_left = 1.0
	lock_control(control_lock)
	Game.count("edge_bounces")
	Sound.play(&"deflect", ship.global_position, -4.0, 0.8)
	Fx.ring(ship, ship.global_position, BOUNCE_COLOR, 3.6, 0.25)
	return true


## Off the other ship, and that one is knocked away too.
func _bounce_on(other: Enemy, speed: float) -> void:
	if is_elastic():
		_elastic -= 1
	else:
		_bounces -= 1
	var away := Geo.to(other.global_position, ship.global_position).normalized()
	var way := Geo.flat(ship.linear_velocity).normalized()
	if way.dot(away) < 0.0:
		way = way.bounce(away)
	var fast := clampf(speed * 0.8, HARD_SPEED, 32.0)
	ship.linear_velocity = (way + away).normalized() * fast / _heaviness()
	_launched_left = 1.0
	if ship.is_dead:
		_wreck_left = WRECK_TIME
	else:
		lock_control(control_lock)
	if not other.is_dead and not other.is_anchored():
		other.throwing.launch(-away * fast * 0.6)
	Game.count("bounces")
	Fx.ring(ship, _contact(other), BOUNCE_COLOR, 4.0, 0.25)
	Fx.flash(ship, _contact(other), BOUNCE_COLOR, 3.0, 6.0, 0.2)


# --- Ricochet -------------------------------------------------------------------------------

## Throws this ship at another one. The crash passes the throw on until `crashes` is used up. Works
## on a ship that was just destroyed too: its wreck flies on. False if there is nothing to hit.
func ricochet(crashes: int, from: Enemy = null, toward: Vector3 = Vector3.ZERO) -> bool:
	if crashes <= 0 or ship.veteran == &"anchored" or not ship.can_fall() or (ship.is_dead and not is_wreck()):
		return false
	var best := _pick_target(from, toward)
	if best == null:
		return false
	_target = best
	_crashes = crashes
	_target_left = RICOCHET_TIME
	_launched_left = maxf(_launched_left, RICOCHET_TIME)
	lock_control(RICOCHET_TIME)
	if ship.is_dead:
		_wreck_left = maxf(_wreck_left, RICOCHET_TIME)
	Fx.beam(ship, ship.global_position, best.global_position, CRASH_COLOR, 0.3)
	return true


## The nearest other ship on the side this one was thrown to, or on any side without `toward`.
func _pick_target(from: Enemy, toward: Vector3) -> Enemy:
	var best: Enemy = null
	var best_d := RICOCHET_RANGE
	for e in Enemy.alive(self):
		if e == ship or e == from:
			continue
		var to := Geo.to(ship.global_position, e.global_position)
		var d := to.length()
		if e.is_huge():   # its hull is nearer than its middle, unless the middle is empty
			var boss := e as Boss
			if not boss.can_be_hurt() or not boss.covers(boss.global_position, 0.0):
				continue
			d = maxf(d - boss.hit_radius(), 0.0)
		if d < best_d and (toward == Vector3.ZERO or to.normalized().dot(toward) > RICOCHET_AIM):
			best_d = d
			best = e
	return best


## A sling web catches this thrown ship and flings it at the nearest other ship, or back the way
## it came. Either way it shows the blue light again.
func sling(normal: Vector3) -> void:
	if _target != null or ricochet(1):
		return
	var way := Geo.flat(ship.linear_velocity).bounce(normal).normalized()
	ship.linear_velocity = way * SLING_SPEED / _heaviness()
	_launched_left = maxf(_launched_left, 1.0)
	lock_control(control_lock)


## Holds a thrown ship on course until it crashes or runs out of time.
func hold_course(delta: float) -> void:
	if _target == null:
		return
	_target_left -= delta
	if not is_instance_valid(_target) or _target.is_dead or _target_left <= 0.0:
		_drop_target()
		return
	ship.linear_velocity = Geo.to(ship.global_position, _target.global_position).normalized() * RICOCHET_SPEED / _heaviness()
	# Ships that were already touching never report a new contact.
	if _target_left < RICOCHET_TIME - 0.05 and _target in ship.get_colliding_bodies():
		ship.touch(_target)


func _drop_target() -> void:
	_target = null
	_crashes = 0


func _heaviness() -> float:
	return sqrt(maxf(ship.knockback_resistance, 1.0))


## The ship it crashed into flies on, the same way.
func _pass_on(other: Enemy, way: Vector3) -> void:
	var left := _crashes - 1
	_drop_target()
	if left > 0 and is_instance_valid(other):
		other.throwing.ricochet(left, ship, Geo.flat(way).normalized())


# --- Carried by a Wrecking Ball ---------------------------------------------------------------

func is_carried() -> bool:
	return _carried


## Stuck to the player's prow: it touches nothing by itself.
func carry() -> void:
	_carried = true
	_layer_was = ship.collision_layer
	_mask_was = ship.collision_mask
	ship.collision_layer = 0
	ship.collision_mask = 0


func carry_to(at: Vector3, velocity: Vector3) -> void:
	ship.global_position = at
	ship.linear_velocity = velocity
	lock_control(0.2)
	if ship.is_dead:
		_wreck_left = WRECK_TIME


func release(velocity: Vector3) -> void:
	_carried = false
	ship.collision_layer = 0 if ship.is_dead else _layer_was
	ship.collision_mask = _mask_was
	ship.linear_velocity = velocity / _heaviness()
	_knock_speed = ship.linear_velocity.length()
	_launched_left = 1.0
	lock_control(control_lock)


# --- Crashes --------------------------------------------------------------------------------

## How fast this ship ran into `other`, or into something that stands still. By the time a contact
## is reported the crash has already changed the speeds, of one ship or of both, so the speeds from
## before the step count too.
func _impact(other: Enemy = null) -> Vector3:
	var before := _going_in
	var after := ship.linear_velocity
	if other != null:
		before -= other.throwing._going_in
		after -= other.linear_velocity
	return before if before.length() > after.length() else after


func crash_into(other: Enemy) -> void:
	if other.is_dead:
		return
	if other.is_huge() and not ship.is_dead:
		return   # see _meet_boss()
	if other.is_anchored() and (is_wreck() or is_launched()):
		_bounce_off_anchor(other)
	elif ship.is_dead:
		if _wreck_left > 0.0:
			_wreck_into(other)
	elif is_launched() and not (_crashed_with == other.get_instance_id() and Game.time < _crashed_until):
		_ship_into(other)   # both ships report the same crash, one counts


func _ship_into(other: Enemy) -> void:
	var impact := _impact(other)
	var speed := impact.length()
	var thrown := _crashes > 0
	if speed < CRASH_SPEED and not thrown:
		return
	_count_crash(other, speed)
	var damage := speed * crash_damage_per_speed
	var own := damage * (1.0 if _bounces_on() else 0.5)
	var contact := _contact(other)
	if thrown:
		damage = maxf(damage, float(Upgrades.DAMAGE[&"ricochet"]))
		own = damage
		other.throwing._knock_speed = RICOCHET_SPEED   # if this kills it, its wreck flies on
		Fx.ring(ship, contact, CRASH_COLOR, 3.0, 0.25)
	damage *= other.crash_share()
	own *= ship.crash_share()
	Fx.burst(ship, contact, Color(1.0, 0.8, 0.4), 12, 10.0, 0.14)
	Fx.number(ship, contact, other.shown_damage(damage), Color(1.0, 0.85, 0.4))
	Game.shake(0.2)
	Game.hitstop(0.03)
	# Only a hard crash passes the launch on. A bump just shakes the other ship for a moment.
	if thrown or speed > HARD_SPEED:
		other.throwing._launched_left = maxf(other.throwing._launched_left, 0.6)
		other.throwing.lock_control(control_lock)
	else:
		other.throwing.lock_control(0.15)
	other.take_damage(damage, crash_cause())
	if thrown:
		_pass_on(other, impact)
	if _bounces_on():
		_bounce_on(other, speed)
	ship.take_damage(own, crash_cause())


## An anchored ship does not budge: what is thrown at it takes the crash alone.
func _bounce_off_anchor(anchor: Enemy) -> void:
	var tint := StateLook.tint(&"anchored")
	var contact := _contact(anchor)
	Fx.ring(ship, contact, tint, 2.6, 0.22)
	Fx.burst(ship, contact, tint, 10, 9.0, 0.12)
	Fx.flash(ship, contact, tint, 3.0, 6.0, 0.2)
	var speed := _impact().length()
	_drop_target()
	if ship.is_dead:
		_wreck_left = 0.0
		ship.explode()
	elif speed > CRASH_SPEED:
		_launched_left = 0.0
		ship.take_damage(speed * crash_damage_per_speed * ship.crash_share(), &"collision")


func hit_rock(rock: FloatingRock) -> void:
	if ship.is_dead:
		if _wreck_left > 0.0:
			_wreck_left = 0.0
			Game.shake(0.3)
			ship.explode()
		return
	var speed := _impact().length()
	if not is_launched() or speed < CRASH_SPEED or rock.has_struck(ship):
		return
	var damage := speed * crash_damage_per_speed * 1.3 * ship.crash_share()
	var contact := ship.global_position.lerp(rock.global_position, 0.5)
	Fx.burst(ship, contact, Color(0.85, 0.8, 0.9), 12, 9.0, 0.16)
	Fx.number(ship, contact, ship.shown_damage(damage), Color(1.0, 0.85, 0.4))
	Game.shake(0.2)
	Game.hitstop(0.03)
	ship.take_damage(damage, &"collision")


func _contact(other: Enemy) -> Vector3:
	return (ship.global_position + other.global_position) * 0.5


func _count_crash(other: Enemy, speed: float) -> void:
	Sound.crunch(ship.global_position, inverse_lerp(CRASH_SPEED, RICOCHET_SPEED, clampf(speed, CRASH_SPEED, RICOCHET_SPEED)))
	ship.marks.share_fire(other)
	_crashed_with = other.get_instance_id()
	_crashed_until = Game.time + 0.25
	other.throwing._crashed_with = ship.get_instance_id()
	other.throwing._crashed_until = _crashed_until
	Game.count("crashes")
	Game.ships_crashed.emit()
	if _crashes > 0:
		Game.count("ricochets")


# --- Wrecks ---------------------------------------------------------------------------------

func is_fast() -> bool:
	return maxf(ship.linear_velocity.length(), _knock_speed) > WRECK_SPEED


## A ship killed at speed keeps flying as a burning wreck for a moment. It smashes into other
## ships, then explodes. The player passes through it.
func become_wreck() -> void:
	_wreck_left = WRECK_TIME
	ship.collision_layer = 0
	ship.collision_mask = (1 << 2) | (1 << 0)   # other enemies and rocks
	ship.linear_damp = 0.4
	Fx.burst(ship, ship.global_position, ship.hit_color, 16, 10.0, 0.2)
	ship.look.set_alight()
	ship.apply_torque_impulse(Vector3.UP * randf_range(-8.0, 8.0) * ship.mass)


func fly_wreck(delta: float) -> void:
	if _wreck_left <= 0.0:
		return
	_wreck_left -= delta
	if _wreck_left <= 0.0 or ship.is_past_edge():
		_wreck_left = 0.0
		ship.explode()


func _wreck_into(other: Enemy) -> void:
	_wreck_left = 0.0
	var impact := _impact(other)
	var speed := impact.length()
	_count_crash(other, speed)
	var damage := maxf(speed * crash_damage_per_speed * 1.2, 18.0)
	if _crashes > 0:
		damage = maxf(damage, float(Upgrades.DAMAGE[&"ricochet"]))
	damage *= other.crash_share()
	var contact := _contact(other)
	Fx.number(ship, contact, other.shown_damage(damage), Color(1.0, 0.85, 0.4), true)
	Fx.ring(ship, contact, Color(1.0, 0.7, 0.3), 3.0, 0.25)
	Game.shake(0.35)
	Game.hitstop(0.05)
	other.take_ram(damage, Geo.flat(impact * 0.7), crash_cause())
	_pass_on(other, impact)
	if _bounces_on():
		_bounce_on(other, speed)
		return
	ship.explode()
