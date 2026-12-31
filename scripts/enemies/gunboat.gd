class_name Gunboat
extends Enemy
## Basic shooter. Keeps its distance, circles the player and fires slow,
## readable shots after a short muzzle-glow warning. It keeps an even beat, also while it chases:
## then its shots fly faster and lead the player. Two drones dive along with each shot,
## and if a mine floats next to the player it shoots the mine instead.

const BULLET_SCENE: PackedScene = preload("res://scenes/enemies/enemy_bullet.tscn")

const MINE_REACH := 3.8   ## a mine this close to the player is worth shooting

@export var hull_radius: float = 1.2
@export var hull_height: float = 0.8
@export var move_speed: float = 6.0
@export var preferred_range: float = 12.0
@export var fire_interval_min: float = 1.9
@export var fire_interval_max: float = 2.1
@export var telegraph_time: float = 0.6
@export var recover_time: float = 1.1    ## from a hit to its next shot, at most
@export var bullet_speed: float = 15.0
@export var bullet_damage: float = 10.0

var _fire_timer: float = 0.0
var _telegraphing: bool = false
var _strafe_sign: float = 1.0
var _strafe_timer: float = 0.0
var _muzzle: MeshInstance3D
var _mine: Mine = null
var _glow_up: Tween


func _ready() -> void:
	super._ready()
	add_to_group("gunboats")
	var shape := CylinderShape3D.new()
	shape.radius = hull_radius
	shape.height = hull_height
	$CollisionShape3D.shape = shape
	_fire_timer = randf_range(1.0, 2.5)   # not all at once
	_strafe_sign = 1.0 if randf() < 0.5 else -1.0


func _build_visual() -> void:
	var parts := ShipMeshes.build_gunboat(visual, hull_radius, hull_height)
	var hull: MeshInstance3D = parts[0]
	look.hull_material = hull.material_override
	_muzzle = parts[1]


func _ai(delta: float) -> void:
	var player := Game.player
	if not is_instance_valid(player) or (player as Player).is_dead:
		_steer(Vector3.ZERO, 2.0)
		return

	var to_player := Geo.to(global_position, player.global_position)
	var dist := to_player.length()
	var dir := to_player / maxf(dist, 0.001)
	var tangent := Geo.right_of(dir) * _strafe_sign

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
	var flat := Geo.flat(global_position)
	if flat.length() > Game.ARENA_RADIUS - 4.0:
		desired += -flat.normalized() * move_speed
	_steer(desired, 3.0)
	_face(player.global_position, 4.0)

	_fire_timer -= delta * (1.0 if _telegraphing else attack_rate())   # the warning never shrinks
	if not _telegraphing and _fire_timer <= telegraph_time:
		_telegraphing = true
		if Teamwork.is_on():
			_team_up(player)
		_glow_up = create_tween()
		_glow_up.tween_property(_muzzle, "scale", Vector3.ONE * 1.6, telegraph_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	if _fire_timer <= 0.0:
		_fire(dir)


## Called as the shot warning starts.
func _team_up(player: Node3D) -> void:
	_mine = null
	var best_d := MINE_REACH
	for n in get_tree().get_nodes_in_group("mines"):
		var m := n as Mine
		if m == null or m.friendly or m.exploded:
			continue
		var d := m.global_position.distance_to(player.global_position)
		if d < best_d:
			best_d = d
			_mine = m
	if _mine != null:
		Teamwork.note("mine_shot")
		Fx.beam(self, global_position, _mine.global_position, Color(1.0, 0.45, 0.2), telegraph_time)
	else:
		Teamwork.call_drones(self, global_position, 17.0, 2, 0.0, 0.05, Color(1.0, 0.6, 0.3))


## A Heavy Cruiser's order: fire along with its volley, `wait` seconds from now.
func rally(wait: float) -> void:
	if not _telegraphing:
		Teamwork.note("cruiser_guns")
		_fire_timer = minf(_fire_timer, wait)


func _fire(dir: Vector3) -> void:
	_telegraphing = false
	_fire_timer = randf_range(fire_interval_min, fire_interval_max)
	Fx.flash(self, global_position + dir * 1.2, Color(1.0, 0.6, 0.3), 1.5, 5.0, 0.12)
	_muzzle.scale = Vector3.ZERO
	var forward := -global_basis.z
	# Fire along the nose if it's roughly on target, otherwise straight at the player.
	var shot_dir := forward if forward.dot(dir) > 0.9 else dir
	var speed := bullet_speed
	var to := Game.player.global_position - global_position
	if to.length() > preferred_range + 3.0:
		speed = CHASE_SHOT
		var lead := to + (Game.player as Player).velocity.limit_length(13.0) * to.length() / speed * 0.8
		lead.y = 0.0
		shot_dir = lead.normalized()
	var bullet: EnemyBullet = BULLET_SCENE.instantiate()
	if is_instance_valid(_mine) and not _mine.exploded:
		shot_dir = _mine.global_position - global_position
		shot_dir.y = 0.0
		shot_dir = shot_dir.normalized()
		bullet.mine = _mine
	_mine = null
	bullet.velocity = shot_dir * speed
	bullet.damage = bullet_damage
	bullet.shooter = self
	get_tree().current_scene.add_child(bullet)
	bullet.global_position = global_position + shot_dir * (hull_radius + 0.6)
	bullet.reset_physics_interpolation()


func _interrupt() -> void:
	if not _telegraphing:
		return
	_telegraphing = false
	_fire_timer = recover_time
	if _glow_up != null:
		_glow_up.kill()
	_muzzle.scale = Vector3.ZERO


## It does not sit out a whole beat after a hit: it shoots again soon after it has control.
func _knocked() -> void:
	_interrupt()
	_fire_timer = minf(_fire_timer, recover_time)


func take_ram(damage: float, knockback: Vector3, cause: StringName = &"ram") -> bool:
	# Getting rammed interrupts a shot that was about to fire.
	_interrupt()
	return super.take_ram(damage, knockback, cause)


func _stunned(_duration: float) -> void:
	_interrupt()


func is_about_to_fire() -> bool:
	return _telegraphing
