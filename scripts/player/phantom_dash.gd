class_name PhantomDash
extends PlayerPart
## Phantom Dash: the ships a dash hits are not thrown. A phantom waits where the dash began, then
## flies the same way and hits them again.

const DELAY := 0.6
const PULL_UP := 0.1             ## share of its speed a ship that was hit keeps
const COLOR := Color(0.88, 0.84, 1.0)
const GHOSTS := 5

var _from: Transform3D
var _hits: Array[Dictionary] = []       ## {enemy, damage, perfect} of the dash that is flying
var _waiting: Array[Dictionary] = []    ## {from, to, at, hits}: phantoms that have not flown yet


func is_on() -> bool:
	return player.has_upgrade(&"phantom_dash") > 0


func count() -> int:
	return _waiting.size()


## Seconds until the next one flies.
func time_left() -> float:
	return maxf(float(_waiting[0].at) - Game.time, 0.0) if not _waiting.is_empty() else 0.0


func dash_started() -> void:
	_from = player.look.hull_transform()
	_hits.clear()


## A ship took `damage` from the dash and stays where it is.
func keep(enemy: Enemy, damage: float, perfect: bool) -> void:
	enemy.linear_velocity *= PULL_UP
	var hit := {"enemy": enemy, "damage": damage * Upgrades.PHANTOM_SHARE, "perfect": perfect}
	enemy.marks.haunt(DELAY + 0.2)
	if player.is_dashing:
		_hits.append(hit)
	else:   # a blow that Held Breath kept back
		dash_started()
		_hits.append(hit)
		_send(Transform3D(_from.basis, enemy.global_position))


func dash_ended() -> void:
	if not _hits.is_empty():
		_send(player.look.hull_transform())


func _send(to: Transform3D) -> void:
	_waiting.append({"from": _from, "to": to, "at": Game.time + DELAY, "hits": _hits.duplicate()})
	_hits.clear()
	player.look.leave_ghost(_from, COLOR, DELAY)


func tick(_delta: float) -> void:
	while not _waiting.is_empty() and Game.time >= float(_waiting[0].at):
		_fly(_waiting.pop_front())


func _fly(p: Dictionary) -> void:
	var from: Transform3D = p.from
	var to: Transform3D = p.to
	var way := Geo.to(from.origin, to.origin)
	for k in GHOSTS:
		var share := float(k + 1) / GHOSTS
		player.look.leave_ghost(Transform3D(from.basis, from.origin.lerp(to.origin, share)), COLOR, 0.12 + 0.2 * share)
	Fx.slash(player, from.origin.lerp(to.origin, 0.5), way.normalized(), COLOR, way.length(), 1.6, 0.25)
	Sound.play(&"dash", to.origin, -5.0, 1.35)
	for hit: Dictionary in p.hits:
		if is_instance_valid(hit.enemy) and not (hit.enemy as Enemy).is_dead:
			_strike(hit.enemy, hit.damage, way.normalized(), hit.perfect)


## `perfect`: the dash it repeats was.
func _strike(enemy: Enemy, damage: float, way: Vector3, perfect: bool) -> void:
	var at := enemy.global_position
	player.count("phantom_hits")
	Fx.number(player, at, enemy.shown_damage(damage), COLOR)
	Fx.sparks(player, at, way, COLOR, 14, 20.0, 35.0)
	Fx.ring(player, at, COLOR, enemy.hit_radius() + 2.0, 0.25)
	Fx.warp(at, enemy.hit_radius() + 3.0, 1.0, 0.3)
	Game.hitstop(0.03)
	if enemy.take_ram(damage, Vector3.ZERO, &"phantom"):
		player.reflexes.dash_killed(enemy, false, perfect)
		if not player.is_dashing:
			player.reflexes.start_bullet_time()
	else:
		enemy.linear_velocity *= PULL_UP
