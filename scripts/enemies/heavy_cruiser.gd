class_name HeavyCruiser
extends Enemy
## Slow, heavily armored ship that barely moves when rammed. Fires a telegraphed
## ring of bullets. Its rear engines take bonus ram damage, and it works as a wall:
## ships knocked into it take heavy collision damage. It also calls drones to dive and
## gunboats to fire with each volley.

const BULLET_SCENE: PackedScene = preload("res://scenes/enemies/enemy_bullet.tscn")

@export var hull_length: float = 6.2
@export var hull_width: float = 3.6
@export var hull_height: float = 1.0
@export var move_speed: float = 2.4
@export var turn_rate: float = 0.6
@export var preferred_range: float = 9.0
@export var volley_interval: float = 4.2
@export var telegraph_time: float = 0.9
@export var volley_bullets: int = 14
@export var bullet_speed: float = 9.5
@export var bullet_damage: float = 12.0
@export var rear_damage_multiplier: float = 2.0
@export var rally_range: float = 20.0

var _volley_timer: float = 0.0
var _telegraphing: bool = false
var _ring_mat: StandardMaterial3D
var _wind_up: Tween
var _volley_offset: float = 0.0


func _ready() -> void:
	super._ready()
	var shape := ConvexPolygonShape3D.new()
	shape.points = ShipMeshes.wedge_points(hull_length, hull_width, hull_height, 0.8)
	$CollisionShape3D.shape = shape
	linear_damp = 3.0
	_volley_timer = randf_range(2.0, volley_interval)


func _build_visual() -> void:
	var parts := ShipMeshes.build_cruiser(visual, hull_length, hull_width, hull_height)
	look.hull_material = (parts[0] as MeshInstance3D).material_override
	_ring_mat = parts[1]
	# Two armor layers along the wedge's side edges: front pair breaks first, then the rear pair.
	var plate := Vector3(0.3, hull_height * 1.25, hull_length * 0.3)
	var yaw := rad_to_deg(atan2(hull_width * 0.5, hull_length))
	for f: float in [-0.12, 0.22]:   # fraction of length from the center; negative = toward the nose
		var half_w := hull_width * 0.5 * (f + 0.5) + 0.16
		armor.add_layer([
			ShipMeshes.armor_plate(visual, plate, Vector3(-half_w, hull_height * 0.3, hull_length * f), -yaw),
			ShipMeshes.armor_plate(visual, plate, Vector3(half_w, hull_height * 0.3, hull_length * f), yaw),
		])


func ram_damage_multiplier(ram_dir: Vector3) -> float:
	var forward := -global_basis.z
	forward.y = 0.0
	if forward.normalized().dot(-ram_dir) <= -0.5:
		return rear_damage_multiplier
	return 1.0


func _ai(delta: float) -> void:
	var player := Game.player as Player
	if not is_instance_valid(player) or player.is_dead:
		_steer(Vector3.ZERO, 1.5)
		return
	var to_player := Geo.to(global_position, player.global_position)
	var dist := to_player.length()
	var dir := to_player / maxf(dist, 0.001)
	var desired := Vector3.ZERO
	if dist > preferred_range + 3.0:
		desired = dir * move_speed
	elif dist < preferred_range - 3.0:
		desired = -dir * move_speed * 0.6
	var flat := Geo.flat(global_position)
	if flat.length() > Game.ARENA_RADIUS - 6.0:
		desired += -flat.normalized() * move_speed
	_steer(desired, 1.5)
	_face(player.global_position, turn_rate)

	_volley_timer -= delta * (1.0 if _telegraphing else attack_rate())
	if not _telegraphing and _volley_timer <= telegraph_time:
		_telegraphing = true
		_rally()
		_wind_up = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
		_wind_up.tween_property(_ring_mat, "albedo_color", Color(1.0, 0.35, 0.15) * 5.0, telegraph_time)
	if _volley_timer <= 0.0:
		_fire_volley()


## The cruiser commands the drones: when it winds up a volley, every drone in reach dives
## with it, so the ring of shots and the swarm arrive together.
func _rally() -> void:
	Teamwork.call_drones(self, global_position, rally_range, 99, 0.25, 0.06, Color(1.0, 0.4, 0.2))
	if not Teamwork.is_on():
		return
	var guns := 0
	for n in get_tree().get_nodes_in_group("gunboats"):
		var g := n as Gunboat
		if g == null or g.is_dead or guns >= 3 or g.global_position.distance_to(global_position) > rally_range:
			continue
		g.rally(telegraph_time + 0.1 * guns)
		Fx.beam(self, global_position, g.global_position, Color(1.0, 0.4, 0.2), 0.3)
		guns += 1


func _fire_volley() -> void:
	_telegraphing = false
	_volley_timer = volley_interval
	_ring_mat.albedo_color = Color(1.0, 0.35, 0.15) * 0.6
	# Alternate the ring's rotation so the gaps move between volleys.
	_volley_offset = 0.5 - _volley_offset
	var center := global_position + Vector3(0.0, 0.0, 0.0)
	for i in volley_bullets:
		var a := TAU * (float(i) + _volley_offset) / float(volley_bullets)
		var dir := Vector3(cos(a), 0.0, sin(a))
		var bullet: EnemyBullet = BULLET_SCENE.instantiate()
		bullet.velocity = dir * bullet_speed
		bullet.damage = bullet_damage
		bullet.shooter = self
		get_tree().current_scene.add_child(bullet)
		bullet.global_position = center + dir * (hull_width * 0.75)
		bullet.reset_physics_interpolation()
	Game.shake(0.15)
	Fx.flash(self, global_position, Color(1.0, 0.4, 0.2), 5.0, 12.0, 0.3)


func _stunned(_duration: float) -> void:
	_telegraphing = false
	_volley_timer = maxf(_volley_timer, telegraph_time + 0.4)
	if _wind_up != null:
		_wind_up.kill()
	_ring_mat.albedo_color = Color(1.0, 0.35, 0.15) * 0.6


func is_about_to_fire() -> bool:
	return _telegraphing


## A big ship: two kills for the chain.
func chain_worth() -> float:
	return 2.0


func crash_share() -> float:
	return 0.5
