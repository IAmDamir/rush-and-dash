class_name Magazine
extends PlayerPart
## Magazine upgrade: enemy shots the ship thrusts or dashes through are caught and circle it. The
## next perfect hit fires them into the ship that was hit, and what that ship does not need flies
## on to the nearest others.

const MOST := 8
const MOST_II := 12
const REACH := 0.9            ## caught this far outside of the hull
const REACH_II := 1.6
const RANGE := 22.0           ## how far spare shots look for another ship
const SPEED := 60.0
const ORBIT := 2.5
const COLOR := Color(0.55, 1.0, 1.0)

var held: int = 0

var _orbs: Array[MeshInstance3D] = []


func most() -> int:
	return MOST_II if player.has_upgrade(&"magazine") >= 2 else MOST


## Called while the ship thrusts or dashes.
func catch_shots() -> void:
	var level := player.has_upgrade(&"magazine")
	if level == 0:
		return
	var reach := player.hull_width * 0.5 + (REACH_II if level >= 2 else REACH)
	for n in get_tree().get_nodes_in_group("enemy_bullets"):
		if held >= most():
			return
		var b := n as EnemyBullet
		if b != null and not b.is_queued_for_deletion() and Geo.to(player.global_position, b.global_position).length() < reach:
			_catch(b)


func _catch(b: EnemyBullet) -> void:
	held += 1
	var at := b.global_position
	b.queue_free()
	player.count("caught")
	Sound.play(&"deflect", at)
	Fx.ring(player, at, COLOR, 1.8, 0.18)
	Fx.flash(player, at, COLOR, 3.0, 6.0, 0.2)
	Fx.warp(at, 2.4, 0.8, 0.25)


## A perfect hit on `struck`.
func fire_at(struck: Enemy) -> void:
	if held == 0:
		return
	var damage := player.power(&"magazine")
	var fired := 0
	for e in _targets(struck):
		var needs := held
		if not e.is_huge():
			needs = mini(ceili(e.health / maxf(e.shown_damage(damage), 0.1)), held)
		for i in needs:
			_fire(e, damage, fired)
			fired += 1
			held -= 1
		if held == 0:
			break
	if fired > 0:
		player.count("magazines")
		Sound.play(&"broadside")
		Game.shake(0.2)


## The ship that was hit, then the others from near to far.
func _targets(struck: Enemy) -> Array[Enemy]:
	var out: Array[Enemy] = []
	var at := player.global_position
	for e in Enemy.alive(self):
		if e != struck and e.can_be_hurt() and Geo.to(at, e.global_position).length() < RANGE:
			out.append(e)
	out.sort_custom(func(a: Enemy, b: Enemy) -> bool:
		return a.global_position.distance_squared_to(at) < b.global_position.distance_squared_to(at))
	if not struck.is_dead:
		out.push_front(struck)
	return out


func _fire(e: Enemy, damage: float, index: int) -> void:
	var from := _place(index)
	var way := Geo.to(from, e.global_position).normalized()
	var shot := PlayerShot.fire(player, from, way * SPEED, damage, COLOR)
	shot.homing = e
	shot.turn_rate = 30.0
	shot.ignites = player.has_combo(&"tracer_rounds")


func _place(index: int) -> Vector3:
	var a := player.clock * 3.2 + TAU * index / maxf(held, 1.0)
	return player.global_position + Vector3(cos(a), 0.0, sin(a)) * ORBIT


## The shots it holds circle the ship.
func tick(_delta: float) -> void:
	while _orbs.size() < held:
		var orb := MeshKit.ball(player, 0.26, Vector3.ZERO, MeshKit.glow(COLOR, 2.2), 10)
		orb.top_level = true
		orb.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_orbs.append(orb)
	while _orbs.size() > held:
		(_orbs.pop_back() as Node).queue_free()


func _process(_delta: float) -> void:
	if _orbs.is_empty():
		return
	var middle := player.get_global_transform_interpolated().origin
	for i in _orbs.size():
		var a := player.clock * 3.2 + TAU * i / _orbs.size()
		_orbs[i].global_position = middle + Vector3(cos(a) * ORBIT, 0.35, sin(a) * ORBIT)
