class_name Seeker
extends Node3D
## Homing missile from the Seeker Missiles upgrade.

const SPEED := 22.0
const TURN := 7.0

var player: Player
var velocity: Vector3 = Vector3.FORWARD * SPEED
var _life: float = 2.5
var _target: Enemy


static func launch(from: Player, at: Vector3, dir: Vector3, avoid: Enemy) -> void:
	var s := Seeker.new()
	s.player = from
	s.velocity = dir.normalized() * SPEED
	s._target = s._find(from.get_tree(), at, avoid)
	if s._target == null:
		s.free()
		return
	from.get_tree().current_scene.add_child(s)
	s.global_position = at
	s.reset_physics_interpolation()


func _ready() -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = ShipMeshes.wedge_mesh(1.0, 0.45, 0.25)
	mi.material_override = ShipMeshes.make_glow_material(Color(1.0, 0.75, 0.35), 2.5)
	add_child(mi)


func _find(tree: SceneTree, at: Vector3, avoid: Enemy) -> Enemy:
	var best: Enemy = null
	var best_d := 40.0
	for n in tree.get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or e.is_dead or (e == avoid and not e.is_huge()):
			continue
		var d := e.global_position.distance_to(at)
		if d >= 20.0:
			continue
		if is_instance_valid(player) and player.is_lining_up(e):
			d += 20.0   # only if there is nothing else to hit
		if d < best_d:
			best_d = d
			best = e
	return best


func _physics_process(delta: float) -> void:
	_life -= delta
	if _life <= 0.0:
		_pop()
		return
	if not is_instance_valid(_target) or _target.is_dead:
		_target = _find(get_tree(), global_position, null)
	if _target != null:
		var to := _target.global_position - global_position
		to.y = 0.0
		if to.length() < _target.hit_radius() + 0.8:
			var dmg := float(Upgrades.DAMAGE[&"seekers"]) * (player.arsenal_multiplier() if is_instance_valid(player) else 1.0)
			Fx.number(self, _target.global_position, _target.shown_damage(dmg), Color(1.0, 0.8, 0.45))
			_target.take_ram(dmg, to.normalized() * 8.0)
			_pop()
			return
		velocity = velocity.slerp(to.normalized() * SPEED, minf(TURN * delta, 1.0))
	velocity.y = 0.0
	global_position += velocity * delta
	rotation.y = atan2(-velocity.x, -velocity.z)


func _pop() -> void:
	Fx.burst(self, global_position, Color(1.0, 0.75, 0.35), 10, 9.0, 0.14)
	Fx.flash(self, global_position, Color(1.0, 0.7, 0.35), 2.5, 6.0, 0.2)
	queue_free()
