class_name EnemyBullet
extends Area3D
## Slow, glowing enemy shot. Damages the player on contact. Rocks stop it.

var velocity: Vector3 = Vector3.ZERO
var damage: float = 10.0
var lifetime: float = 3.5
var mine: Mine = null   ## a gunboat aimed this shot at a mine: it sets it off

static var _mesh: SphereMesh = null
static var _material: StandardMaterial3D = null


func _ready() -> void:
	add_to_group("enemy_bullets")
	collision_layer = 1 << 3   # enemy_projectiles
	collision_mask = (1 << 0) | (1 << 1)    # rocks and the player
	monitorable = false
	var shape := SphereShape3D.new()
	shape.radius = 0.35
	$CollisionShape3D.shape = shape
	if _mesh == null:
		_mesh = SphereMesh.new()
		_mesh.radius = 0.3
		_mesh.height = 0.6
		_mesh.radial_segments = 10
		_mesh.rings = 6
		_material = ShipMeshes.make_glow_material(Color(1.0, 0.45, 0.15), 3.0)
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh
	mi.material_override = _material
	add_child(mi)
	body_entered.connect(_on_body_entered)
	# Deferred: the shot is moved to its muzzle right after it is added.
	(func() -> void: Sound.play(&"shot", global_position)).call_deferred()


func _physics_process(delta: float) -> void:
	global_position += velocity * delta
	lifetime -= delta
	if is_instance_valid(mine) and not mine.exploded and global_position.distance_to(mine.global_position) < 0.9:
		mine.chain_trigger(0.15)
		queue_free()
		return
	var flat := Vector3(global_position.x, 0.0, global_position.z)
	if lifetime <= 0.0 or flat.length() > Game.ARENA_RADIUS + 6.0:
		queue_free()


func _on_body_entered(body: Node) -> void:
	var rock := body as FloatingRock
	if rock != null:
		if rock.stops_shots():
			Fx.burst(self, global_position, Color(1.0, 0.6, 0.3), 5, 5.0, 0.1)
			queue_free()
		return
	var player := body as Player
	if player == null or player.is_dead:
		return
	if player.is_invulnerable():
		if player.is_dashing:
			# The dash smashes shots apart.
			Fx.burst(self, global_position, Color(1.0, 0.6, 0.3), 6, 6.0, 0.1)
			queue_free()
		return
	player.take_damage(damage, global_position)
	queue_free()
