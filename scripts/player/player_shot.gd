class_name PlayerShot
extends Node3D
## A shot set off by the player's dash: an enemy shot thrown back (Deflector) or one fired
## from the ship's side (Broadside). Flies straight and hits the first ship in its way.

const RADIUS := 0.5

var velocity: Vector3 = Vector3.ZERO
var damage: float = 10.0
var color: Color = Color(1.0, 0.7, 0.35)
var avoid: Enemy = null      ## the ship that was just dashed: this shot is for the others
var homing: Enemy = null     ## Return to Sender: steers at a locked ship
var pierce: bool = false     ## Deflector II: flies on through ships
var _struck: Dictionary = {}
var _life: float = 0.7


static func fire(from: Node, at: Vector3, shot_velocity: Vector3, shot_damage: float, tint: Color, skip: Enemy = null) -> PlayerShot:
	var s := PlayerShot.new()
	s.velocity = shot_velocity
	s.damage = shot_damage
	s.color = tint
	s.avoid = skip
	from.get_tree().current_scene.add_child(s)
	s.global_position = Vector3(at.x, 0.0, at.z)
	s.rotation.y = atan2(-shot_velocity.x, -shot_velocity.z)
	s.reset_physics_interpolation()
	return s


func _ready() -> void:
	add_to_group("glows")
	var mi := MeshInstance3D.new()
	mi.mesh = ShipMeshes.wedge_mesh(1.7, 0.42, 0.3)
	mi.material_override = ShipMeshes.make_glow_material(color, 1.7)
	add_child(mi)


## Light thrown on the floor and the clouds, see EnvLighting.
func glow() -> Dictionary:
	return {"radius": 3.0, "color": color, "energy": 0.3}


func _physics_process(delta: float) -> void:
	_life -= delta
	if _life <= 0.0 or global_position.length() > Game.ARENA_RADIUS + 6.0:
		queue_free()
		return
	if is_instance_valid(homing) and not homing.is_dead:
		var to := homing.global_position - global_position
		to.y = 0.0
		velocity = velocity.slerp(to.normalized() * velocity.length(), minf(12.0 * delta, 1.0))
		rotation.y = atan2(-velocity.x, -velocity.z)
	var from := global_position
	global_position += velocity * delta
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or e.is_dead or e == avoid or _struck.has(e.get_instance_id()):
			continue
		var near := Geometry3D.get_closest_point_to_segment(e.global_position, from, global_position)
		if near.distance_to(e.global_position) < e.hit_radius() + RADIUS:
			_hit(e, near)
			return


func _hit(e: Enemy, at: Vector3) -> void:
	var player := Game.player as Player
	if is_instance_valid(player):
		player.stats["shot_hits"] = int(player.stats.get("shot_hits", 0)) + 1
	Fx.number(self, e.global_position, e.shown_damage(damage), Color(1.0, 0.8, 0.45))
	Fx.burst(self, at, color, 10, 10.0, 0.14)
	Fx.flash(self, at, color, 3.0, 6.0, 0.2)
	Fx.warp(at, 2.6, 0.7, 0.3)
	e.take_ram(damage, velocity.normalized() * 9.0)
	_struck[e.get_instance_id()] = true
	if not pierce:
		queue_free()
