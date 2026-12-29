class_name DashThings
extends PlayerPart
## What the dash does to everything that isn't a ship: hazards, shots, mines and rocks. Things sent
## flying bend toward a ship that is nearly on their path already.

const DEFLECT_SPEED := 64.0
const SHOT_COLOR := Color(0.55, 1.0, 1.0)


func sweep() -> void:
	for n in get_tree().get_nodes_in_group("dashables"):
		n.call("on_dash", player, player.dash.direction)
	if player.has_upgrade(&"deflector") > 0:
		_deflect_shots()
	_kick_mines()


## True if the dashing hull is over a spot this frame, `reach` meters to its sides included.
func touches(at: Vector3, reach: float) -> bool:
	var rel := Geo.to(player.global_position, at)
	var ahead := rel.dot(player.dash.direction)
	return ahead > -player.hull_length * 0.4 and ahead < player.hull_length * 0.62 + reach * 0.5 \
		and Geo.lateral(rel, player.dash.direction) < player.hull_width * 0.5 + reach


## Where something sent off along `dir` really goes: to a ship within `degrees` and `reach`.
func _aimed(at: Vector3, dir: Vector3, degrees: float, reach: float) -> Vector3:
	var out := dir.normalized()
	var best := cos(deg_to_rad(degrees))
	for e in Enemy.alive(self):
		if player.hits.has(e):
			continue
		var to := Geo.to(at, e.global_position)
		var facing := to.normalized().dot(dir.normalized())
		if to.length() < reach and facing > best:
			best = facing
			out = to.normalized()
	return out


# --- Shots and mines ------------------------------------------------------------------------

func _deflect_shots() -> void:
	var dir := player.dash.direction
	var reach := player.hull_width * 0.5 + 0.9 + 0.7 * player.has_upgrade(&"deflector")
	for n in get_tree().get_nodes_in_group("enemy_bullets"):
		var b := n as EnemyBullet
		if b == null or b.is_queued_for_deletion():
			continue
		var rel := b.global_position - player.global_position
		if absf(rel.dot(dir)) < player.hull_length * 0.6 and absf(rel.dot(Geo.right_of(dir))) < reach:
			_deflect(b)


## Deflector: throws an enemy shot forward.
func _deflect(b: EnemyBullet) -> void:
	var at := b.global_position
	b.queue_free()
	var way := _aimed(at, player.dash.direction, 22.0, 24.0)
	var shot := PlayerShot.fire(player, at, way * DEFLECT_SPEED, player.power(&"deflector"), SHOT_COLOR)
	shot.pierce = player.has_upgrade(&"deflector") >= 2
	if player.has_combo(&"return_to_sender"):
		shot.homing = _locked_ship(at)
	player.count("deflects")
	Sound.play(&"deflect", at)
	Fx.ring(player, at, SHOT_COLOR, 1.8, 0.18)
	Fx.flash(player, at, SHOT_COLOR, 3.0, 6.0, 0.2)
	Fx.warp(at, 2.4, 0.8, 0.25)
	Game.shake(0.08)


func _locked_ship(at: Vector3) -> Enemy:
	var best: Enemy = null
	for e in Enemy.alive(self):
		if e.marks.is_locked() and (best == null
				or e.global_position.distance_squared_to(at) < best.global_position.distance_squared_to(at)):
			best = e
	return best


## Mines answer the dash like rocks do: they fly off ahead and are yours from then on.
func _kick_mines() -> void:
	var dir := player.dash.direction
	for n in get_tree().get_nodes_in_group("mines"):
		var m := n as Mine
		if m == null or m.exploded or m.is_kicked():
			continue
		var rel := m.global_position - player.global_position
		var ahead := rel.dot(dir)
		if ahead > 0.0 and ahead < player.hull_length * 0.62 + 0.9 and absf(rel.dot(Geo.right_of(dir))) < player.hull_width * 0.5 + 0.9:
			m.kick(_aimed(m.global_position, dir, 16.0, 22.0))
			player.count("kicks")


# --- Rocks ----------------------------------------------------------------------------------

func _send_rock(rock: FloatingRock, dir: Vector3, at: Vector3) -> void:
	# A rock the boss threw or carries goes back to it more readily.
	rock.punt(_aimed(rock.global_position, dir, 38.0 if rock.hostile or rock.held else 16.0, 24.0))
	player.count("rocks_punted")
	Sound.play(&"rock")
	Fx.ring(player, at, Color(0.95, 0.9, 1.0), 3.2, 0.25)
	Game.hitstop(0.05)
	Game.shake(0.4)


## A thrown rock meets the prow right after a dash.
func strike_rock(rock: FloatingRock) -> void:
	var way := Geo.to(player.global_position, rock.global_position).normalized()
	_send_rock(rock, way, rock.global_position - way * rock.radius)
	player.velocity = -way * 3.0


## Like a cue ball: the ship stops, the rock flies.
func bounce_off_rock(col: KinematicCollision3D) -> void:
	var n := Geo.flat(col.get_normal()).normalized()
	var dir := player.dash.direction if player.is_dashing else player.thrusters.direction
	if dir.dot(-n) < 0.5:
		return  # glancing contact: just slide along it
	Fx.burst(player, col.get_position(), Color(0.85, 0.8, 0.9), 10, 8.0, 0.14)
	if player.is_dashing:
		_send_rock(col.get_collider() as FloatingRock, dir * 0.6 - n * 0.4, col.get_position())
		player.dash.stop(n * 3.0)
	else:
		player.velocity = n * 10.0
		Game.shake(0.25)
	player.thrusters.is_active = false
