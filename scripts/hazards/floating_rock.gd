class_name FloatingRock
extends RigidBody3D
## Heavy floating rock. Barely moves. Launched ships crash into it and take damage,
## wrecks explode on it, and a dash into it bounces the player off.

var radius: float = 1.6
var _visual: Node3D


func _ready() -> void:
	add_to_group("hazards")
	add_to_group("rocks")
	collision_layer = 1 << 0                          # world
	collision_mask = (1 << 0) | (1 << 1) | (1 << 2)   # world + player + enemies
	gravity_scale = 0.0
	axis_lock_linear_y = true
	axis_lock_angular_x = true
	axis_lock_angular_z = true
	mass = 40.0
	linear_damp = 4.0
	angular_damp = 2.0
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.4
	physics_material_override = pm
	var shape := SphereShape3D.new()
	shape.radius = radius
	$CollisionShape3D.shape = shape
	_visual = $Visual
	ShipMeshes.build_rock(_visual, radius)
	angular_velocity = Vector3.UP * randf_range(-0.3, 0.3)
	_visual.scale = Vector3.ONE * 0.05
	var tw := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_property(_visual, "scale", Vector3.ONE, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func remove() -> void:
	collision_layer = 0
	collision_mask = 0
	var tw := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_property(_visual, "scale", Vector3.ONE * 0.05, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(queue_free)
