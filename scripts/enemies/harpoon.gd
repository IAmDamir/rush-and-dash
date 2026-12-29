class_name Harpoon
extends Area3D
## Tether ship projectile. Tethers the player on hit; passes through a dashing player. Rocks stop it.

var velocity: Vector3 = Vector3.ZERO
var source: TetherShip = null
var tether_duration: float = 3.5
var lifetime: float = 0.55


func _ready() -> void:
	collision_layer = 1 << 3
	collision_mask = (1 << 0) | (1 << 1)
	monitorable = false
	var shape := SphereShape3D.new()
	shape.radius = 0.45
	$CollisionShape3D.shape = shape
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.2, 0.2, 2.2)
	mi.mesh = bm
	mi.material_override = ShipMeshes.make_glow_material(Color(0.5, 1.0, 0.4), 3.0)
	add_child(mi)
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	global_position += velocity * delta
	lifetime -= delta
	if lifetime <= 0.0 or not is_instance_valid(source) or source.is_dead:
		queue_free()


func _on_body_entered(body: Node) -> void:
	var rock := body as FloatingRock
	if rock != null:
		if rock.stops_shots():
			Fx.burst(self, global_position, Color(0.5, 1.0, 0.4), 10, 7.0, 0.12)
			Sound.play(&"deflect", global_position, -6.0, 0.7)
			queue_free()
		return
	var player := body as Player
	if player == null or player.is_dead or player.is_invulnerable():
		return
	if not is_instance_valid(source) or source.is_dead:
		return
	player.apply_tether(source, tether_duration)
	source.on_tether_attached(player)
	Fx.burst(self, global_position, Color(0.5, 1.0, 0.4), 10, 7.0, 0.12)
	queue_free()
