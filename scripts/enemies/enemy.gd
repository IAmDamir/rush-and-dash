class_name Enemy
extends RigidBody3D
## Base class for enemy ships. Physics body locked to the XZ plane.
## A rammed ship is "launched": for a short time it damages any ship it hits,
## which gives the billiards-style chain collisions. Ships knocked past the arena
## edge fall into the clouds and die.

signal died(enemy: Enemy)

@export var max_health: float = 50.0
@export var knockback_resistance: float = 1.0   ## divides knockback; heavy ships use > 1
@export var collision_damage_per_speed: float = 1.8
@export var launch_control_lock: float = 0.6     ## seconds without AI control after a hit
@export var hit_color: Color = Color(1.0, 0.5, 0.25)
@export var contact_damage: float = 12.0        ## damage to the player on side/rear contact

## Stats from an EnemyData resource, applied in _ready if set before adding to the tree.
var data: EnemyData = null
var health_multiplier: float = 1.0
## Armor layers: each layer absorbs one full-damage hit and breaks off visibly, so a
## tanky ship takes (armor_layers + 1) dashes and every dash shows progress.
var _armor_layers: Array = []   # Array of Array[Node3D], outermost first
var _armor_total: int = 0

var health: float
var is_dead: bool = false

var _launched_left: float = 0.0
var _wreck_left: float = 0.0
var _last_knock_speed: float = 0.0
var _control_lock_left: float = 0.0
var _hull_material: StandardMaterial3D
var _visual: Node3D


func _ready() -> void:
	add_to_group("enemies")
	if data != null:
		data.apply_to(self)
	max_health *= health_multiplier
	health = max_health
	gravity_scale = 0.0
	axis_lock_linear_y = true
	axis_lock_angular_x = true
	axis_lock_angular_z = true
	linear_damp = 1.4
	angular_damp = 3.0
	contact_monitor = true
	max_contacts_reported = 6
	continuous_cd = true
	collision_layer = 1 << 2                          # enemies
	collision_mask = (1 << 0) | (1 << 1) | (1 << 2)   # world + player + enemies
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.55
	pm.friction = 0.2
	physics_material_override = pm
	body_entered.connect(_on_body_entered)
	_visual = $Visual
	_build_visual()
	_spawn_in()


## Override to build meshes under _visual and set _hull_material.
func _build_visual() -> void:
	pass


## Override for movement and attacks. Only called while the ship is in control.
func _ai(_delta: float) -> void:
	pass


## Override: true if a player ram arriving along `ram_dir` (player -> us) is blocked.
func blocks_ram(_ram_dir: Vector3) -> bool:
	return false


## Override: damage multiplier for a player ram arriving along `ram_dir` (e.g. from behind).
func ram_damage_multiplier(_ram_dir: Vector3) -> float:
	return 1.0


## Override: false for ships that must never fall off the edge (the boss).
func can_fall() -> bool:
	return true


## Override: true for the boss. Dashes hit its weak points instead of its center.
func is_huge() -> bool:
	return false


## Weak points (only huge ships have them): indexes that a dash can damage right now.
func exposed_points() -> Array[int]:
	return []


func point_position(_i: int) -> Vector3:
	return global_position


func point_radius(_i: int) -> float:
	return 1.0


## The player's dash cut weak point `i`. Returns true if that destroyed it.
func hit_point(_i: int, _amount: float) -> bool:
	return false


## Damage multiplier for dashes landing on a weak point right now.
func dash_bonus() -> float:
	return 1.0


## Override: dash charge the player gets back when this ship dies.
func dash_refund() -> float:
	return 0.0


## Override: how far from the center blasts and wingmen still touch the hull.
func hit_radius() -> float:
	return 0.8


## Override: visual/audio reaction when a ram is blocked.
func on_shield_hit(_contact: Vector3, _was_dash: bool) -> void:
	pass


func _physics_process(delta: float) -> void:
	if is_dead:
		_process_wreck(delta)
		return
	_launched_left = maxf(_launched_left - delta, 0.0)
	_control_lock_left = maxf(_control_lock_left - delta, 0.0)
	var flat := Vector3(global_position.x, 0.0, global_position.z)
	if flat.length() > Game.ARENA_RADIUS + 1.0 and can_fall():
		_fall_off_edge()
		return
	if _control_lock_left <= 0.0:
		_ai(delta)


func is_launched() -> bool:
	return _launched_left > 0.0


## A dead ship still flying as a wreck (see _become_wreck).
func is_wreck() -> bool:
	return is_dead and _wreck_left > 0.0


## Hit by the player's ship. `knockback` is a velocity change. Returns true if this killed us.
func take_ram(damage: float, knockback: Vector3) -> bool:
	if is_dead:
		return false
	apply_central_impulse(knockback * mass / knockback_resistance)
	_last_knock_speed = knockback.length() / knockback_resistance
	apply_torque_impulse(Vector3.UP * randf_range(-1.0, 1.0) * knockback.length() * 0.3 * mass)
	_launched_left = 1.0
	_control_lock_left = launch_control_lock
	return take_damage(damage, &"ram")


func take_damage(amount: float, cause: StringName = &"damage") -> bool:
	if is_dead or amount <= 0.0:
		return false
	health -= amount
	_flash()
	if health <= 0.0:
		die(cause)
		return true
	_update_armor()
	return false


## Registers one armor layer made of the given plate meshes (children of the visual).
func add_armor_layer(plates: Array) -> void:
	_armor_layers.append(plates)
	_armor_total = _armor_layers.size()


## Health is split into (layers + 1) equal segments; a layer breaks each time
## health drops below a segment boundary.
func _update_armor() -> void:
	if _armor_total == 0:
		return
	var segment := max_health / float(_armor_total + 1)
	var should_keep := maxi(ceili(health / segment - 0.001) - 1, 0)
	while _armor_layers.size() > should_keep:
		_break_armor_layer(_armor_layers.pop_front())


func _break_armor_layer(plates: Array) -> void:
	Game.shake(0.25)
	for p: Node3D in plates:
		if not is_instance_valid(p):
			continue
		var xform := p.global_transform
		p.get_parent().remove_child(p)
		get_tree().current_scene.add_child(p)
		p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		p.global_transform = xform
		var out := xform.origin - global_position
		out.y = 0.0
		out = out.normalized() if out.length() > 0.01 else Vector3.RIGHT
		var tw := p.create_tween().set_parallel(true)
		tw.tween_property(p, "global_position", xform.origin + out * 4.5 + Vector3.UP * 1.5, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(p, "rotation", p.rotation + Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6)), 0.55)
		tw.tween_property(p, "scale", Vector3.ONE * 0.05, 0.25).set_delay(0.35)
		tw.chain().tween_callback(p.queue_free)
		Fx.burst(self, xform.origin, Color(1.0, 0.8, 0.45), 12, 10.0, 0.16)
	Fx.flash(self, global_position, Color(1.0, 0.8, 0.5), 4.0, 8.0, 0.3)


func _on_body_entered(body: Node) -> void:
	if body is Player:
		# We flew into the player: let the player resolve prow vs side.
		if not is_dead:
			(body as Player).receive_contact(self)
		return
	if body is FloatingRock:
		_hit_rock(body as FloatingRock)
		return
	var other := body as Enemy
	if other == null or other.is_dead:
		return
	if is_dead:
		if _wreck_left > 0.0:
			_wreck_hit(other)
		return
	if not is_launched():
		return
	var rel_speed := (linear_velocity - other.linear_velocity).length()
	if rel_speed < 5.0:
		return
	var dmg := rel_speed * collision_damage_per_speed * Game.launch_damage_multiplier
	var contact := (global_position + other.global_position) * 0.5
	Fx.burst(self, contact, Color(1.0, 0.8, 0.4), 12, 10.0, 0.14)
	Fx.number(self, contact, dmg, Color(1.0, 0.85, 0.4))
	Game.shake(0.2)
	Game.hitstop(0.03)
	# Pass the launch on so collisions can chain like billiards.
	other._launched_left = maxf(other._launched_left, 0.6)
	other._control_lock_left = maxf(other._control_lock_left, launch_control_lock)
	other.take_damage(dmg, &"collision")
	take_damage(dmg * 0.5, &"collision")


func die(cause: StringName) -> void:
	if is_dead:
		return
	is_dead = true
	Game.report_kill(self, cause)
	died.emit(self)
	# The impulse from this frame's ram may not show in linear_velocity yet.
	if maxf(linear_velocity.length(), _last_knock_speed) > 8.0:
		_become_wreck()
	else:
		_explode()


func _explode() -> void:
	collision_layer = 0
	collision_mask = 0
	Fx.burst(self, global_position, hit_color, 30, 15.0, 0.28)
	Fx.burst(self, global_position, Color(1.0, 0.9, 0.6), 14, 8.0, 0.18)
	Fx.ring(self, global_position, hit_color, 4.5, 0.35)
	Fx.flash(self, global_position, Color(1.0, 0.6, 0.3), 7.0, 11.0, 0.45)
	Fx.shockwave(self, global_position, 5.0, 6.0, self)
	queue_free()


## A ship killed at speed keeps flying as a burning wreck for a moment.
## It smashes into other ships, then explodes. The player passes through it.
func _become_wreck() -> void:
	_wreck_left = 0.7
	collision_layer = 0
	collision_mask = (1 << 2) | (1 << 0)   # other enemies and rocks
	linear_damp = 0.4
	Fx.burst(self, global_position, hit_color, 16, 10.0, 0.2)
	if _hull_material != null:
		_hull_material.emission_enabled = true
		_hull_material.emission = Color(1.0, 0.45, 0.15)
		_hull_material.emission_energy_multiplier = 2.0
	apply_torque_impulse(Vector3.UP * randf_range(-8.0, 8.0) * mass)


func _process_wreck(delta: float) -> void:
	if _wreck_left <= 0.0:
		return
	_wreck_left -= delta
	var flat := Vector3(global_position.x, 0.0, global_position.z)
	if _wreck_left <= 0.0 or flat.length() > Game.ARENA_RADIUS + 1.0:
		_wreck_left = 0.0
		_explode()


func _hit_rock(rock: FloatingRock) -> void:
	if is_dead:
		if _wreck_left > 0.0:
			_wreck_left = 0.0
			Game.shake(0.3)
			_explode()
		return
	if not is_launched():
		return
	var speed := linear_velocity.length()
	if speed < 5.0:
		return
	var dmg := speed * collision_damage_per_speed * 1.3
	var contact := global_position.lerp(rock.global_position, 0.5)
	Fx.burst(self, contact, Color(0.85, 0.8, 0.9), 12, 9.0, 0.16)
	Fx.number(self, contact, dmg, Color(1.0, 0.85, 0.4))
	Game.shake(0.2)
	Game.hitstop(0.03)
	take_damage(dmg, &"collision")


func _wreck_hit(other: Enemy) -> void:
	_wreck_left = 0.0
	var rel_speed := (linear_velocity - other.linear_velocity).length()
	var dmg := maxf(rel_speed * collision_damage_per_speed * 1.5, 25.0)
	var contact := (global_position + other.global_position) * 0.5
	Fx.number(self, contact, dmg, Color(1.0, 0.85, 0.4), true)
	Fx.ring(self, contact, Color(1.0, 0.7, 0.3), 3.0, 0.25)
	Game.shake(0.35)
	Game.hitstop(0.05)
	var push := linear_velocity * 0.7
	push.y = 0.0
	other.take_ram(dmg, push)
	_explode()


func _fall_off_edge() -> void:
	is_dead = true
	collision_layer = 0
	collision_mask = 0
	freeze = true
	Game.report_kill(self, &"fall")
	died.emit(self)
	var tw := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).set_parallel(true)
	tw.tween_property(self, "global_position:y", -14.0, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(_visual, "rotation:x", randf_range(-1.2, 1.2), 0.9)
	tw.tween_property(_visual, "scale", Vector3.ONE * 0.5, 0.9)
	tw.chain().tween_callback(func() -> void:
		Fx.burst(self, global_position, Color(0.9, 0.9, 1.0), 16, 8.0, 0.3)
		queue_free())


func _flash() -> void:
	if _hull_material == null:
		return
	_hull_material.emission_enabled = true
	_hull_material.emission = Color(1.0, 1.0, 1.0)
	_hull_material.emission_energy_multiplier = 3.0
	var tw := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_property(_hull_material, "emission_energy_multiplier", 0.0, 0.15)


func _spawn_in() -> void:
	_visual.scale = Vector3.ONE * 0.05
	var tw := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_property(_visual, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Steers toward `desired_velocity` with a force, keeping physics in charge.
func _steer(desired_velocity: Vector3, strength: float) -> void:
	apply_central_force((desired_velocity - linear_velocity) * mass * strength)


## Turns the ship's nose (-Z) toward a world point.
func _face(point: Vector3, turn_rate: float) -> void:
	var to := point - global_position
	to.y = 0.0
	if to.length() < 0.1:
		return
	var target_yaw := atan2(-to.x, -to.z)
	var diff := angle_difference(rotation.y, target_yaw)
	angular_velocity.y = clampf(diff * 5.0, -turn_rate, turn_rate)
