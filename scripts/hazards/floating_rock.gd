class_name FloatingRock
extends RigidBody3D
## Heavy floating rock. Launched ships crash into it and wrecks explode on it. A dash sends
## it flying like a cue ball: it hits ships, knocks other rocks on, and breaks up.

const PUNT_SPEED := 34.0
const PUNT_TIME := 1.0
const SHIP_DAMAGE := 48.0
const HITS := 2            ## ships it can hit before it breaks
const PLAYER_DAMAGE := 15.0

var radius: float = 1.6
var _visual: Node3D
var _thrown_left: float = 0.0
var _hits_left: int = HITS
var _hit: Dictionary = {}
var _dust_wait: float = 0.0
var _gone: bool = false
## Carried by The Lodestone. A dash knocks it loose.
var held: bool = false
## Glowing with the magnet's pull: it hurts. A dark one only shoves the player aside.
var hot: bool = false:
	set(value):
		if value != hot:
			hot = value
			StateLook.apply(_visual, &"magnetized" if hot else &"")
## Thrown at the player, until the player knocks it back.
var hostile: bool = false
var _bruise_wait: float = 0.0


func _ready() -> void:
	add_to_group("hazards")
	add_to_group("rocks")
	add_to_group("glows")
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


func is_thrown() -> bool:
	return _thrown_left > 0.0


func glow() -> Dictionary:
	if not is_thrown():
		return {}
	return {"radius": 3.5 + radius, "color": StateLook.tint(&"magnetized" if hostile else &"thrown"), "energy": 0.28}


func visual() -> Node3D:
	return _visual


func hold() -> void:
	held = true
	hot = false
	hostile = false
	_thrown_left = 0.0
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = true
	StateLook.apply(_visual, &"")


func carry_to(at: Vector3) -> void:
	global_position = Vector3(at.x, 0.0, at.z)
	_visual.rotation.y += 0.02


func throw_at_player(dir: Vector3, speed: float) -> void:
	punt(dir)
	hostile = true
	_thrown_left = 2.0
	linear_velocity = dir.normalized() * speed
	linear_damp = 0.0
	StateLook.apply(_visual, &"magnetized")


## A carried or thrown rock hurts the player on contact.
func _bruise(delta: float) -> void:
	_bruise_wait -= delta
	var player := Game.player as Player
	if _bruise_wait > 0.0 or not is_instance_valid(player) or player.is_dead or player.is_invulnerable():
		return
	var off := player.global_position - global_position
	off.y = 0.0
	if off.length() > radius + 1.5:
		return
	if not hot and not hostile:
		player.velocity += off.normalized() * 1.5
		return
	_bruise_wait = 0.8
	var kind := "hurl_hits" if hostile else "ring_hits"
	player.stats[kind] = int(player.stats.get(kind, 0)) + 1
	player.take_damage(PLAYER_DAMAGE * (1.0 if hostile else 0.7), player.global_position)
	player.apply_push(off.normalized() * 17.0)
	if hostile:
		_shatter()


## Hit by a dash or by another thrown rock.
func punt(dir: Vector3) -> void:
	if _gone:
		return
	held = false
	hot = false
	hostile = false
	freeze = false
	_thrown_left = PUNT_TIME
	_hits_left = HITS
	_hit.clear()
	linear_damp = 0.6
	linear_velocity = dir.normalized() * PUNT_SPEED
	angular_velocity = Vector3.UP * randf_range(-9.0, 9.0)
	StateLook.apply(_visual, &"thrown")
	Fx.burst(self, global_position, Color(0.85, 0.8, 0.9), 14, 11.0, 0.2)
	Fx.warp(global_position, radius + 3.0, 1.4, 0.35)
	Fx.flash(self, global_position, StateLook.tint(&"thrown"), 3.5, 7.0, 0.25)


func _physics_process(delta: float) -> void:
	if _gone:
		return
	if held or hostile:
		_bruise(delta)
	if _gone or _thrown_left <= 0.0:
		return
	if Vector2(global_position.x, global_position.z).length() > Game.ARENA_RADIUS + 1.0:
		_fall()
		return
	_thrown_left -= delta
	if _thrown_left <= 0.0 or linear_velocity.length() < 7.0:
		_thrown_left = 0.0
		hostile = false
		linear_damp = 4.0
		StateLook.apply(_visual, &"")
		return
	_dust_wait -= delta
	if _dust_wait <= 0.0:
		_dust_wait = 0.07
		Fx.burst(self, global_position, Color(0.75, 0.7, 0.8), 3, 3.0, 0.22)
	if hostile:
		return   # the boss's own throw spares its friends
	var dir := Vector3(linear_velocity.x, 0.0, linear_velocity.z).normalized()
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or e.is_dead or _hit.has(e.get_instance_id()):
			continue
		var off := e.global_position - global_position
		off.y = 0.0
		if off.length() > radius + e.hit_radius() + 0.4:
			continue
		_smash(e, off.normalized(), dir)
		if _hits_left <= 0:
			_shatter()
			return
	for n in get_tree().get_nodes_in_group("rocks"):
		var r := n as FloatingRock
		if r == self or r._gone or r.is_thrown():
			continue
		var off := r.global_position - global_position
		off.y = 0.0
		if off.length() < radius + r.radius + 0.4 and off.dot(dir) > 0.0:
			r.punt(off)
			linear_velocity *= 0.35
			Game.shake(0.25)
			Game.hitstop(0.03)
			return


func _smash(e: Enemy, to: Vector3, dir: Vector3) -> void:
	_hit[e.get_instance_id()] = true
	_hits_left = 0 if e.is_huge() else _hits_left - 1
	var at := e.global_position - to * e.hit_radius()
	var player := Game.player as Player
	if is_instance_valid(player):
		player.stats["rock_hits"] = int(player.stats.get("rock_hits", 0)) + 1
	Fx.number(self, e.global_position, e.shown_damage(SHIP_DAMAGE), Color(1.0, 0.85, 0.4), true)
	Fx.burst(self, at, Color(0.9, 0.85, 0.8), 16, 13.0, 0.18)
	Fx.ring(self, at, Color(1.0, 0.85, 0.5), 3.4, 0.25)
	Fx.flash(self, at, Color(1.0, 0.8, 0.5), 5.0, 9.0, 0.25)
	Game.shake(0.4)
	Game.hitstop(0.05)
	e.take_ram(SHIP_DAMAGE, (dir * 0.7 + to * 0.5) * 24.0, &"rock")
	linear_velocity *= 0.7


func _shatter() -> void:
	_vanish()
	Fx.burst(self, global_position, Color(0.55, 0.52, 0.62), 26, 14.0, 0.42)
	Fx.ring(self, global_position, Color(0.8, 0.78, 0.9), radius + 2.5, 0.3)
	Fx.shockwave(self, global_position, 4.0, 7.0)
	queue_free()


func _fall() -> void:
	_vanish()
	var tw := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).set_parallel(true)
	tw.tween_property(self, "global_position:y", -14.0, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(_visual, "scale", Vector3.ONE * 0.4, 0.9)
	tw.chain().tween_callback(queue_free)


func _vanish() -> void:
	_gone = true
	_thrown_left = 0.0
	freeze = true
	collision_layer = 0
	collision_mask = 0
	remove_from_group("rocks")
	remove_from_group("hazards")


func remove() -> void:
	if _gone:
		return
	_vanish()
	var tw := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_property(_visual, "scale", Vector3.ONE * 0.05, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(queue_free)
