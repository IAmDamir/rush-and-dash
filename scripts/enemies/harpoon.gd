class_name Harpoon
extends Area3D
## Tether ship projectile. Tethers the player on hit; passes through a dashing player. Rocks stop it.

const RADIUS := 0.45

var velocity: Vector3 = Vector3.ZERO
var source: TetherShip = null
var tether_duration: float = 3.5
var lifetime: float = 0.55


func _ready() -> void:
	collision_layer = 1 << 3
	collision_mask = 1 << 0
	monitorable = false
	var shape := SphereShape3D.new()
	shape.radius = RADIUS
	$CollisionShape3D.shape = shape
	MeshKit.box(self, Vector3(0.2, 0.2, 2.2), Vector3.ZERO, MeshKit.glow(Color(0.5, 1.0, 0.4), 3.0))
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	var from := global_position
	global_position += velocity * delta
	lifetime -= delta
	if lifetime <= 0.0 or not is_instance_valid(source) or source.is_dead:
		queue_free()
		return
	var player := Game.player as Player
	if is_instance_valid(player) and player.core.is_met(from, global_position, RADIUS):
		_hook(player)


func _on_body_entered(body: Node) -> void:
	var rock := body as FloatingRock
	if rock != null:
		if rock.stops_shots():
			Fx.burst(self, global_position, Color(0.5, 1.0, 0.4), 10, 7.0, 0.12)
			Sound.play(&"deflect", global_position, -6.0, 0.7)
			queue_free()


func _hook(player: Player) -> void:
	player.tether.hook(source, tether_duration)
	source.on_tether_attached(player)
	Fx.burst(self, global_position, Color(0.5, 1.0, 0.4), 10, 7.0, 0.12)
	queue_free()
