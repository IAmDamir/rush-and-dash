class_name ShieldFrigate
extends Enemy
## Armored front: rams into the shield bounce off. It turns slowly to keep the shield
## on you, so flank it (thrusters help), catch it while it braces to fire, or knock
## another ship into it: any solid hit takes the shield offline for a moment.
## Rams from behind deal bonus damage.
## It flies in front of a tether ship to guard it.
## While the shield is up it also covers the ships around it: they take half damage.

const BULLET_SCENE: PackedScene = preload("res://scenes/enemies/enemy_bullet.tscn")

@export var hull_length: float = 4.4
@export var hull_width: float = 1.9
@export var hull_height: float = 0.8
@export var shield_half_angle: float = 50.0
@export var move_speed: float = 4.0
## Slower than the player can circle it at range (max_speed / range = 1.4 rad/s at 10 m).
@export var turn_rate: float = 0.8
@export var brace_time: float = 0.9           ## holds its heading while charging a burst
@export var shield_down_time: float = 2.5     ## after taking any hit
@export var rear_damage_multiplier: float = 2.0
@export var preferred_range: float = 10.0
@export var burst_interval: float = 3.2
@export var burst_count: int = 3
@export var burst_spread_deg: float = 16.0
@export var bullet_speed: float = 12.0
@export var bullet_damage: float = 10.0

@export var cover_radius: float = 6.5
@export var shield_break_damage: float = 20.0  ## smaller hits (blasts, fire) don't drop the shield

var _cover_ring: MeshInstance3D
var _cover_wait: float = 0.0
var _shield: MeshInstance3D
var _shield_mat: StandardMaterial3D
var _fire_timer: float = 0.0
var _bracing: bool = false
var _shield_down_left: float = 0.0


func _ready() -> void:
	super._ready()
	add_to_group("frigates")
	var shape := BoxShape3D.new()
	shape.size = Vector3(hull_width, hull_height, hull_length)
	$CollisionShape3D.shape = shape
	_fire_timer = randf_range(1.5, burst_interval)


func _build_visual() -> void:
	var parts := ShipMeshes.build_frigate(visual, hull_length, hull_width, hull_height, hull_length * 0.62, shield_half_angle)
	look.hull_material = (parts[0] as MeshInstance3D).material_override
	_shield = parts[1]
	_shield_mat = parts[2]
	_cover_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = cover_radius - 0.12
	torus.outer_radius = cover_radius
	torus.rings = 48
	torus.ring_segments = 4
	_cover_ring.mesh = torus
	var ring_mat := MeshKit.light(Color(1.0, 0.65, 1.6, 0.4))
	_cover_ring.material_override = ring_mat
	_cover_ring.position.y = -0.5
	visual.add_child(_cover_ring)
	# One armor layer: a slab on the outer face of each side pod.
	var plate := Vector3(0.24, hull_height * 1.15, hull_length * 0.5)
	var x := hull_width * 0.625 + 0.12
	armor.add_layer([
		ShipMeshes.armor_plate(visual, plate, Vector3(-x, 0.05, hull_length * 0.18), 0.0),
		ShipMeshes.armor_plate(visual, plate, Vector3(x, 0.05, hull_length * 0.18), 0.0),
	])


func blocks_ram(ram_dir: Vector3) -> bool:
	if _shield_down_left > 0.0 or marks.is_melting():
		return false
	var forward := -global_basis.z
	forward.y = 0.0
	# The player is in front of us if the direction from us to the player is near our nose.
	return forward.normalized().dot(-ram_dir) >= cos(deg_to_rad(shield_half_angle))


func ram_damage_multiplier(ram_dir: Vector3) -> float:
	var forward := -global_basis.z
	forward.y = 0.0
	# Player behind us: the direction from us to the player points away from our nose.
	if forward.normalized().dot(-ram_dir) <= -0.5:
		return rear_damage_multiplier
	return 1.0


func take_damage(amount: float, cause: StringName = &"damage") -> bool:
	if amount >= shield_break_damage and not is_dead:
		_knock_shield_down()
	return super.take_damage(amount, cause)


func _knock_shield_down() -> void:
	if _shield_down_left <= 0.0:
		Fx.burst(self, global_position - global_basis.z * hull_length * 0.6, Color(0.75, 0.5, 1.0), 12, 8.0, 0.12)
	_shield_down_left = maxf(_shield_down_left, shield_down_time)
	_shield.visible = false


func _stunned(duration: float) -> void:
	_knock_shield_down()
	_shield_down_left = maxf(_shield_down_left, duration)
	if _bracing:
		_bracing = false
		_shield_mat.albedo_color = Color(0.7, 0.45, 1.0, 0.45)
	_fire_timer = maxf(_fire_timer, brace_time + 0.3)


func on_shield_hit(contact: Vector3, was_dash: bool) -> void:
	_shield_mat.albedo_color.a = 1.0
	var tw := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_property(_shield_mat, "albedo_color:a", 0.45, 0.3)
	Fx.ring(self, contact, Color(0.7, 0.45, 1.0), 2.8 if was_dash else 1.6, 0.22)
	Fx.burst(self, contact, Color(0.75, 0.5, 1.0), 10 if was_dash else 4, 9.0, 0.12)
	Fx.flash(self, contact, Color(0.7, 0.45, 1.0), 4.0 if was_dash else 1.5, 7.0, 0.25)


func _physics_process(delta: float) -> void:
	if _shield_down_left > 0.0 and not is_dead:
		_shield_down_left -= delta
		# Flicker back on just before the shield returns.
		_shield.visible = _shield_down_left <= 0.0 or (_shield_down_left < 0.5 and fmod(_shield_down_left * 12.0, 1.0) < 0.5)
	if not is_dead:
		_update_cover(delta)
	else:
		_cover_ring.visible = false
	super._physics_process(delta)


func _update_cover(delta: float) -> void:
	_cover_ring.visible = _shield_down_left <= 0.0
	_cover_wait -= delta
	if _shield_down_left > 0.0 or _cover_wait > 0.0:
		return
	_cover_wait = 0.12
	for e in Enemy.alive(self):
		if e is ShieldFrigate or not e.can_fall():
			continue
		if e.global_position.distance_to(global_position) < cover_radius:
			e.marks.cover()


func _ai(delta: float) -> void:
	var player := Game.player as Player
	if not is_instance_valid(player) or player.is_dead:
		_steer(Vector3.ZERO, 2.0)
		return
	var to_player := Geo.to(global_position, player.global_position)
	var dist := to_player.length()
	var dir := to_player / maxf(dist, 0.001)
	var desired := Vector3.ZERO
	if dist > preferred_range + 2.0:
		desired = dir * move_speed
	elif dist < preferred_range - 3.0:
		desired = -dir * move_speed * 0.7
	var ward := _find_ward()
	if ward != null:
		var guard := Geo.to(ward.global_position, player.global_position)
		var spot := ward.global_position + guard.normalized() * 4.0 - global_position
		spot.y = 0.0
		desired = spot.limit_length(1.0) * move_speed * 1.5   # tether ships are faster
	var flat := Geo.flat(global_position)
	if flat.length() > Game.ARENA_RADIUS - 5.0:
		desired += -flat.normalized() * move_speed
	_fire_timer -= delta
	if _bracing:
		# Committed: no turning and no movement until the burst fires. Flank it now.
		_steer(Vector3.ZERO, 3.0)
		angular_velocity.y = 0.0
		if _fire_timer <= 0.0:
			_bracing = false
			_fire_timer = burst_interval
			_fire_burst()
		return
	_steer(desired, 2.5)
	_face(player.global_position, turn_rate)
	if _fire_timer <= brace_time:
		_bracing = true
		_shield_mat.albedo_color = Color(1.0, 0.45, 0.8, 0.7)


## The nearest tether ship, which this frigate shields from the player.
func _find_ward() -> Enemy:
	var best: Enemy = null
	if not Teamwork.is_on():
		return best
	var best_d := 22.0
	for n in get_tree().get_nodes_in_group("tether_ships"):
		var e := n as Enemy
		if e == null or e.is_dead:
			continue
		var d := e.global_position.distance_to(global_position)
		if d < best_d:
			best_d = d
			best = e
	return best


func _fire_burst() -> void:
	var forward := -global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	# A player who outruns it gets faster shots, or they would never arrive.
	var far := global_position.distance_to(Game.player.global_position) > preferred_range + 4.0
	for i in burst_count:
		var t := 0.0 if burst_count == 1 else float(i) / float(burst_count - 1) - 0.5
		var dir := forward.rotated(Vector3.UP, deg_to_rad(burst_spread_deg) * t * 2.0)
		var bullet: EnemyBullet = BULLET_SCENE.instantiate()
		bullet.velocity = dir * (CHASE_SHOT if far else bullet_speed)
		bullet.damage = bullet_damage
		bullet.shooter = self
		get_tree().current_scene.add_child(bullet)
		bullet.global_position = global_position + dir * (hull_length * 0.6)
		bullet.reset_physics_interpolation()
	_shield_mat.albedo_color = Color(0.7, 0.45, 1.0, 0.45)


## A big ship: two kills for the chain.
func chain_worth() -> float:
	return 2.0


func crash_share() -> float:
	return 0.5
