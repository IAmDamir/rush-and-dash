class_name Arsenal
extends Node3D
## Runs the player's automatic weapons (Arc Coil, Point Defense) and the Barrier shield
## visual. Child of the player; does nothing until the upgrades are owned.

const ARC_RANGE := 9.0
const ARC_INTERVAL := 2.0
const LASER_RANGE := 7.0
const LASER_INTERVAL := 1.4

var player: Player
var _arc_timer: float = 0.5
var _laser_timer: float = 0.0
var _bubble: MeshInstance3D


func _ready() -> void:
	_bubble = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 2.55
	torus.outer_radius = 2.7
	torus.rings = 40
	torus.ring_segments = 4
	_bubble.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.7, 2.0, 1.1, 0.7)
	_bubble.material_override = mat
	_bubble.visible = false
	add_child(_bubble)


func _physics_process(delta: float) -> void:
	if player.is_dead:
		_bubble.visible = false
		return
	_bubble.visible = player.barrier_ready()
	var coils := player.has_upgrade(&"arc_coil")
	if coils > 0:
		_arc_timer -= delta
		if _arc_timer <= 0.0:
			_arc_timer = ARC_INTERVAL if _fire_arc(coils, player.global_position) else 0.2
	var lasers := player.has_upgrade(&"point_defense")
	if lasers > 0:
		_laser_timer -= delta
		if _laser_timer <= 0.0 and _shoot_down():
			_laser_timer = LASER_INTERVAL / float(lasers)


## Thunder Ram combo: lightning from a ship that was just rammed, on top of the timer.
func strike(from: Enemy) -> void:
	_fire_arc(player.has_upgrade(&"arc_coil"), from.global_position, from)


## Lightning jumps from a point to `targets` ships, each the nearest to the last.
func _fire_arc(targets: int, from: Vector3, skip: Enemy = null) -> bool:
	var start := from
	var hit: Array[Enemy] = []
	for k in targets:
		var best: Enemy = null
		var best_d := ARC_RANGE
		for n in get_tree().get_nodes_in_group("enemies"):
			var e := n as Enemy
			if e == null or e.is_dead or e == skip or e in hit:
				continue
			var d := e.global_position.distance_to(from) - e.hit_radius()
			if d < best_d:
				best_d = d
				best = e
		if best == null:
			break
		hit.append(best)
		var to := best.global_position
		Fx.beam(self, from, to, Color(0.65, 0.85, 1.0), 0.18, true)
		Fx.burst(self, to, Color(0.7, 0.9, 1.0), 6, 7.0, 0.1)
		var dmg := float(Upgrades.DAMAGE[&"arc_coil"]) * player.arsenal_multiplier()
		Fx.number(self, to, best.shown_damage(dmg), Color(0.7, 0.9, 1.0))
		best.take_damage(dmg, &"arc")
		from = to
	if not hit.is_empty():
		Fx.flash(self, start, Color(0.6, 0.85, 1.0), 2.0, 6.0, 0.15)
	return not hit.is_empty()


func _shoot_down() -> bool:
	var best: EnemyBullet = null
	var best_d := LASER_RANGE
	for n in get_tree().get_nodes_in_group("enemy_bullets"):
		var b := n as EnemyBullet
		if b == null or b.is_queued_for_deletion():
			continue
		var d := b.global_position.distance_to(player.global_position)
		if d < best_d:
			best_d = d
			best = b
	if best == null:
		return false
	Fx.beam(self, player.global_position, best.global_position, Color(1.0, 0.75, 0.4), 0.12)
	Fx.burst(self, best.global_position, Color(1.0, 0.7, 0.35), 6, 6.0, 0.1)
	best.queue_free()
	if player.has_combo(&"return_to_sender"):
		Seeker.launch(player, player.global_position, best.global_position - player.global_position, null)
	return true
