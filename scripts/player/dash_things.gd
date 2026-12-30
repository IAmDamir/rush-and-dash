class_name DashThings
extends PlayerPart
## What the dash does to everything that isn't a ship: hazards, mines and rocks. Things sent
## flying bend toward a ship that is nearly on their path already.


func sweep() -> void:
	for n in get_tree().get_nodes_in_group("dashables"):
		n.call("on_dash", player, player.dash.direction)
	_kick_mines()
	_kick_plates()
	_strike_magnetic()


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


# --- Mines ------------------------------------------------------------------------------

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


## The wall of Long Body: every plate in the way flies off ahead, and the dash goes on.
func _kick_plates() -> void:
	for n in get_tree().get_nodes_in_group("plates"):
		var plate := n as ScalePlate
		if plate.is_thrown() or not touches(plate.global_position, plate.radius * 0.6):
			continue
		plate.punt(_aimed(plate.global_position, player.dash.direction, 16.0, 22.0))
		player.count("plates_kicked")
		Sound.play(&"rock")


# --- Rocks ----------------------------------------------------------------------------------

func _send_rock(rock: FloatingRock, dir: Vector3, at: Vector3) -> void:
	# A rock the boss threw or carries goes back to it more readily.
	rock.punt(_aimed(rock.global_position, dir, 38.0 if rock.hostile or rock.held else 16.0, 24.0))
	player.count("rocks_punted")
	Sound.play(&"rock")
	Fx.ring(player, at, Color(0.95, 0.9, 1.0), 3.2, 0.25)
	Game.hitstop(0.05)
	Game.shake(0.4)


## Rocks The Lodestone carries or throws are not solid, so the dash looks for them itself.
func _strike_magnetic() -> void:
	for n in get_tree().get_nodes_in_group("rocks"):
		var rock := n as FloatingRock
		if rock.is_magnetic() and touches(rock.global_position, rock.radius):
			if rock.slag:
				player.count("slag_broken")
				rock.break_up()
				continue
			var dir := player.dash.direction
			var way := Geo.to(player.global_position, rock.global_position).normalized()
			_send_rock(rock, dir * 0.6 + way * 0.4, rock.global_position - way * rock.radius)
			player.dash.stop(-dir * 3.0)
			return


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
