class_name Gunboat
extends Enemy
## Basic shooter. Keeps its distance, circles the player and fires slow,
## readable shots after a short muzzle-glow warning.

const BULLET_SCENE: PackedScene = preload("res://scenes/enemies/enemy_bullet.tscn")

@export var hull_radius: float = 1.2
@export var hull_height: float = 0.8
@export var move_speed: float = 6.0
@export var preferred_range: float = 12.0
@export var fire_interval_min: float = 1.5
@export var fire_interval_max: float = 2.5
@export var telegraph_time: float = 0.45
@export var bullet_speed: float = 15.0
@export var bullet_damage: float = 10.0

var _fire_timer: float = 0.0
var _telegraphing: bool = false
var _strafe_sign: float = 1.0
var _strafe_timer: float = 0.0
var _muzzle: MeshInstance3D


func _ready() -> void:
	super._ready()
	var shape := CylinderShape3D.new()
	shape.radius = hull_radius
	shape.height = hull_height
	$CollisionShape3D.shape = shape
	_fire_timer = randf_range(1.0, fire_interval_max)
	_strafe_sign = 1.0 if randf() < 0.5 else -1.0


func _build_visual() -> void:
	var parts := ShipMeshes.build_gunboat(_visual, hull_radius, hull_height)
	var hull: MeshInstance3D = parts[0]
	_hull_material = hull.material_override
	_muzzle = parts[1]


func _ai(delta: float) -> void:
	var player := Game.player
	if not is_instance_valid(player) or (player as Player).is_dead:
		_steer(Vector3.ZERO, 2.0)
		return

	var to_player := player.global_position - global_position
	to_player.y = 0.0
	var dist := to_player.length()
	var dir := to_player / maxf(dist, 0.001)
	var tangent := Vector3(-dir.z, 0.0, dir.x) * _strafe_sign

	_strafe_timer -= delta
	if _strafe_timer <= 0.0:
		_strafe_timer = randf_range(2.0, 4.0)
		if randf() < 0.35:
			_strafe_sign = -_strafe_sign

	var desired: Vector3
	if dist > preferred_range + 3.0:
		desired = (dir * 0.85 + tangent * 0.4).normalized() * move_speed
	elif dist < preferred_range - 3.0:
		desired = (-dir * 0.85 + tangent * 0.4).normalized() * move_speed
	else:
		desired = tangent * move_speed * 0.8
	# Stay away from the edge.
	var flat := Vector3(global_position.x, 0.0, global_position.z)
	if flat.length() > Game.ARENA_RADIUS - 4.0:
		desired += -flat.normalized() * move_speed
	_steer(desired, 3.0)
	_face(player.global_position, 4.0)

	_fire_timer -= delta * (1.0 if _telegraphing else attack_rate())   # the warning never shrinks
	if not _telegraphing and _fire_timer <= telegraph_time:
		_telegraphing = true
		var tw := create_tween()
		tw.tween_property(_muzzle, "scale", Vector3.ONE * 1.2, telegraph_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	if _fire_timer <= 0.0:
		_fire(dir)


func _fire(dir: Vector3) -> void:
	_telegraphing = false
	_fire_timer = randf_range(fire_interval_min, fire_interval_max)
	Fx.flash(self, global_position + dir * 1.2, Color(1.0, 0.6, 0.3), 1.5, 5.0, 0.12)
	_muzzle.scale = Vector3.ZERO
	var forward := -global_basis.z
	# Fire along the nose if it's roughly on target, otherwise straight at the player.
	var shot_dir := forward if forward.dot(dir) > 0.9 else dir
	var bullet: EnemyBullet = BULLET_SCENE.instantiate()
	bullet.velocity = shot_dir * bullet_speed
	bullet.damage = bullet_damage
	get_tree().current_scene.add_child(bullet)
	bullet.global_position = global_position + shot_dir * (hull_radius + 0.6)
	bullet.reset_physics_interpolation()


func take_ram(damage: float, knockback: Vector3, cause: StringName = &"ram") -> bool:
	# Getting rammed interrupts a shot that was about to fire.
	if _telegraphing:
		_telegraphing = false
		_fire_timer = randf_range(fire_interval_min, fire_interval_max)
		_muzzle.scale = Vector3.ZERO
	return super.take_ram(damage, knockback, cause)
