class_name Turncoat
extends PlayerPart
## Turncoat: an enemy shot next to the dashing or thrusting ship turns round and flies back at
## whoever fired it.

const REACH := 2.0            ## from the middle of the ship to the edge of the shot
const SPEED := 48.0
const RANGE := 26.0
const COLOR := Color(0.9, 0.7, 1.0)


## Called while the ship thrusts or dashes.
func turn_shots() -> void:
	if player.has_upgrade(&"turncoat") == 0:
		return
	for n in get_tree().get_nodes_in_group("enemy_bullets"):
		var b := n as EnemyBullet
		if b == null or b.is_queued_for_deletion() \
				or Geo.to(player.global_position, b.global_position).length() > REACH + EnemyBullet.RADIUS:
			continue
		var goal := _goal(b)
		if goal != null:
			_turn(b, goal)


## The ship that fired it. If that one is gone, the nearest.
func _goal(b: EnemyBullet) -> Enemy:
	if is_instance_valid(b.shooter) and not b.shooter.is_dead and b.shooter.can_be_hurt():
		return b.shooter
	var best: Enemy = null
	var best_d := RANGE
	for e in Enemy.alive(self):
		if not e.can_be_hurt():
			continue
		var d := Geo.to(b.global_position, e.global_position).length()
		if d < best_d:
			best_d = d
			best = e
	return best


func _turn(b: EnemyBullet, goal: Enemy) -> void:
	var at := b.global_position
	b.queue_free()
	var shot := PlayerShot.fire(player, at, Geo.to(at, goal.global_position).normalized() * SPEED, player.power(&"turncoat"), COLOR)
	shot.homing = goal
	shot.turn_rate = 30.0
	player.count("turned")
	Sound.play(&"deflect", at, 0.0, 1.25)
	Fx.ring(player, at, COLOR, 1.8, 0.18)
	Fx.warp(at, 2.4, 0.8, 0.25)
