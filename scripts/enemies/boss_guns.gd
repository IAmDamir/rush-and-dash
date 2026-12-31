class_name BossGuns
extends BossComponent
## Everything a boss fires: single bullets, ring volleys, shells that land after a warning.

const BULLET_SCENE: PackedScene = preload("res://scenes/enemies/enemy_bullet.tscn")
const POINT_BLANK := 5.5       ## no volley shot starts closer to the player than this
const SPARK_SPEED := 7.5
const SPARK_DAMAGE := 6.0

## Where something is about to land (for the autopilot).
var pending_zones: Array[Vector3] = []
var _quiet: float = 0.0


func tick(delta: float) -> void:
	_quiet = maxf(_quiet - delta, 0.0)


## Whoever has just crossed the hull is not shot in the back.
func is_quiet() -> bool:
	return _quiet > 0.0


func hold_fire(duration: float) -> void:
	_quiet = duration


func fire(origin: Vector3, dir: Vector3, speed: float, damage: float) -> EnemyBullet:
	var bullet: EnemyBullet = BULLET_SCENE.instantiate()
	bullet.velocity = Geo.flat(dir).normalized() * speed
	bullet.damage = damage
	bullet.shooter = boss
	get_tree().current_scene.add_child(bullet)
	bullet.global_position = Geo.flat(origin)
	bullet.reset_physics_interpolation()
	return bullet


## Shots leave from the edge of the hull, never from under it, and none starts so close to the
## player that there is no time to see it.
func ring_volley(count: int, from_at: Vector3, speed: float = 9.0, damage: float = 9.0) -> void:
	if is_quiet():
		return
	var player := Game.player as Player
	var off := randf()
	for i in count:
		var a := TAU * (float(i) + off) / float(count)
		var dir := Vector3(cos(a), 0.0, sin(a))
		var from := from_at + dir * 2.0
		while boss.covers(from, 0.5):
			from += dir * 0.5
		if is_instance_valid(player) and from.distance_to(player.global_position) < POINT_BLANK:
			continue
		fire(from, dir, speed, damage)
	Fx.flash(boss, from_at, boss.color, 6.0, 16.0, 0.3)


## Blows away every shot on the hull or up to `margin` meters from it.
func clear_shots(margin: float = INF) -> void:
	for n: Node3D in get_tree().get_nodes_in_group("enemy_bullets"):
		if is_inf(margin) or boss.covers(n.global_position, margin):
			Fx.burst(boss, n.global_position, TornBoss.OPEN, 4, 5.0, 0.1)
			n.queue_free()


## A blast on the floor after a clear warning. It can throw `sparks` around it.
func shell_at(at: Vector3, delay: float, radius: float = 2.6, damage: float = 14.0, sparks: int = 0) -> void:
	pending_zones.append(at)
	Fx.danger_zone(boss, at, radius, delay)
	await get_tree().create_timer(delay, false).timeout
	pending_zones.erase(at)
	if boss.is_dead or boss.mode == TornBoss.Mode.DYING:
		return
	Fx.burst(boss, at, Color(1.0, 0.6, 0.25), 18, 12.0, 0.2)
	Fx.ring(boss, at, boss.color, radius * 1.2, 0.3)
	Fx.flash(boss, at, boss.color, 6.0, 9.0, 0.3)
	Game.shake(0.15)
	var player := Game.player as Player
	if is_instance_valid(player) and player.global_position.distance_to(at) < radius:
		player.take_damage(damage, player.global_position)
	if sparks > 0 and boss.mode == TornBoss.Mode.FIGHT and not is_quiet():
		var off := randf()
		for i in sparks:
			var a := TAU * (float(i) + off) / float(sparks)
			var from := at + Vector3(cos(a), 0.0, sin(a)) * radius * 0.6
			if is_instance_valid(player) and from.distance_to(player.global_position) > POINT_BLANK:
				fire(from, from - at, SPARK_SPEED, SPARK_DAMAGE)
	for e in Enemy.alive(self):
		if e != boss and e.global_position.distance_to(at) < radius:
			e.take_ram(40.0, (e.global_position - at).normalized() * 10.0, &"boss")
