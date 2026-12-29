class_name EnemyBullet
extends Area3D
## Slow, glowing enemy shot. Hurts the player when it reaches the core of the ship (ShipCore).
## Rocks stop it.

const RADIUS := 0.3

var velocity: Vector3 = Vector3.ZERO
var damage: float = 10.0
var lifetime: float = 3.5
var was_dodged: bool = false   ## it has paid for a Near Miss
var mine: Mine = null   ## a gunboat aimed this shot at a mine: it sets it off

static var _mesh: SphereMesh = null
static var _material: StandardMaterial3D = null


func _ready() -> void:
	add_to_group("enemy_bullets")
	collision_layer = 1 << 3   # enemy_projectiles
	collision_mask = 1 << 0    # rocks
	monitorable = false
	var shape := SphereShape3D.new()
	shape.radius = RADIUS
	$CollisionShape3D.shape = shape
	if _mesh == null:
		_mesh = SphereMesh.new()
		_mesh.radius = 0.3
		_mesh.height = 0.6
		_mesh.radial_segments = 10
		_mesh.rings = 6
		_material = MeshKit.glow(Color(1.0, 0.45, 0.15), 3.0)
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh
	mi.material_override = _material
	add_child(mi)
	body_entered.connect(_on_body_entered)
	# Deferred: the shot is moved to its muzzle right after it is added.
	(func() -> void: Sound.play(&"shot", global_position)).call_deferred()


func _physics_process(delta: float) -> void:
	var from := global_position
	global_position += velocity * delta
	lifetime -= delta
	var player := Game.player as Player
	if is_instance_valid(player) and player.core.is_met(from, global_position, RADIUS):
		player.hull.take_shot(damage, global_position, velocity)
		queue_free()
		return
	if is_instance_valid(mine) and not mine.exploded and global_position.distance_to(mine.global_position) < 0.9:
		mine.chain_trigger(0.15)
		queue_free()
		return
	var flat := Geo.flat(global_position)
	if lifetime <= 0.0 or flat.length() > Game.ARENA_RADIUS + 6.0:
		queue_free()


func _on_body_entered(body: Node) -> void:
	var rock := body as FloatingRock
	if rock != null and rock.stops_shots():
		Fx.burst(self, global_position, Color(1.0, 0.6, 0.3), 5, 5.0, 0.1)
		queue_free()
