class_name FloatingRock
extends RigidBody3D
## Heavy floating rock. Launched ships crash into it and wrecks explode on it. A dash sends
## it flying like a cue ball: it hits ships, knocks other rocks on, and breaks up.
## It glows blue, because a dash always throws it: bright while a dash started now would hit it.

const PUNT_SPEED := 34.0
const PUNT_TIME := 1.0
const RETURN_SPEED := 42.0  ## a boss's own rock, knocked back at it
const SHIP_DAMAGE := 48.0
const HITS := 2            ## ships it can hit before it breaks
const PLAYER_DAMAGE := 14.0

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
var hot: bool = false
## Thrown at the player, until the player knocks it back.
var hostile: bool = false
## Red hot: a dash breaks it instead of sending it back.
var slag: bool = false
## Knocked back while it was hostile or glowing: the boss gets its own rock in return.
var returned: bool = false
## A boss is about to throw it: in how many seconds, and how fast.
var thrown_in: float = INF
var throw_speed: float = 1.0
var _bruise_wait: float = 0.0
var _look: StringName = &""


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
	if _look == &"":
		return {}
	return {"radius": 3.0 + radius, "color": StateLook.tint(_look), "energy": StateLook.floor_light(_look)}


func _update_look() -> void:
	var player := Game.player as Player
	var now := (&"slag" if slag else &"magnetized") if hot or hostile else &"dashable"
	if is_thrown() and not hostile:
		now = &"dash_now"
	elif is_instance_valid(player) and dash_meets(player):
		now = &"dash_now"
	elif is_instance_valid(player) and dash_ready(player):
		now = &"dash_ready"
	if now != _look:
		_look = now
		StateLook.apply(_visual, now)


## True if a dash started now would hit it, or would be met by it: a rock on its way to the
## player shows the light early enough to act on it.
func dash_meets(player: Player) -> bool:
	if slag and (hot or hostile):
		return false
	if player.strength.would_strike(global_position, radius):
		return true
	if player.is_dead or player.energy.charge < 1.0:
		return false
	var off := Geo.to(global_position, player.global_position)
	var way := off.normalized()
	if player.aim.dash_way().dot(-way) < 0.9:
		return false
	var gap := off.length() - radius - player.hull_length * 0.5
	if hostile:
		var speed := linear_velocity.length()
		return linear_velocity.dot(way) > speed * 0.97 and gap / maxf(speed, 1.0) < TornBoss.MIN_BLUE
	return hot and thrown_in + gap / throw_speed < TornBoss.MIN_BLUE


## True while a rock of the boss can be sent back, wherever the player looks.
func dash_ready(player: Player) -> bool:
	if slag or _gone or not (hot or hostile):
		return false
	var off := Geo.to(global_position, player.global_position)
	var gap := off.length() - radius - player.hull_length * 0.5
	if hostile:
		return linear_velocity.dot(off) > 0.0 and gap / maxf(linear_velocity.length(), 1.0) < TornBoss.MIN_BLUE
	return thrown_in + gap / throw_speed < TornBoss.MIN_BLUE


## The magnet holds it or threw it: it passes through other rocks and ships, so nothing gets in the
## way of the attack. The dash finds it all the same, see DashThings.
func is_magnetic() -> bool:
	return not _gone and (held or hostile)


## Cover for the player. A rock a boss carries or throws does not get in the way of its own shots.
func stops_shots() -> bool:
	return not _gone and not held and not hostile


func visual() -> Node3D:
	return _visual


func hold() -> void:
	held = true
	hot = false
	hostile = false
	_thrown_left = 0.0
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = true
	thrown_in = INF
	_solid(false)


func carry_to(at: Vector3) -> void:
	global_position = Geo.flat(at)
	_visual.rotation.y += 0.02


func throw_at_player(dir: Vector3, speed: float) -> void:
	var is_slag := slag
	punt(dir)
	returned = false
	hostile = true
	slag = is_slag
	_solid(false)
	_thrown_left = 4.0
	linear_velocity = dir.normalized() * speed
	linear_damp = 0.0


## A carried or thrown rock hurts the player on contact.
func _bruise(delta: float) -> void:
	_bruise_wait -= delta
	var player := Game.player as Player
	var boss := get_tree().get_first_node_in_group("boss") as TornBoss
	if hostile and not slag and boss != null and is_instance_valid(player) and not player.is_dashing and boss.striking(player):
		# The dash began on blue and ended a little short: the prow still sends it back.
		var gap := Geo.to(player.global_position, global_position)
		if gap.length() < radius + player.hull_length * 0.5 + 0.8:
			player.things.strike_rock(self)
			return
	if _bruise_wait > 0.0 or not is_instance_valid(player) or player.is_dead or player.is_invulnerable():
		return
	var off := Geo.to(global_position, player.global_position)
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
	returned = (hostile or hot) and not slag
	slag = false
	held = false
	hot = false
	hostile = false
	freeze = false
	_thrown_left = 1.8 if returned else PUNT_TIME
	_solid(not returned)
	_hits_left = HITS
	_hit.clear()
	linear_damp = 0.6
	linear_velocity = dir.normalized() * PUNT_SPEED
	angular_velocity = Vector3.UP * randf_range(-9.0, 9.0)
	Fx.burst(self, global_position, Color(0.85, 0.8, 0.9), 14, 11.0, 0.2)
	Fx.warp(global_position, radius + 3.0, 1.4, 0.35)
	Fx.flash(self, global_position, StateLook.DASH_BLUE, 3.5, 7.0, 0.25)


func _physics_process(delta: float) -> void:
	if _gone:
		return
	_update_look()
	if held or hostile:
		_bruise(delta)
	if _gone or _thrown_left <= 0.0:
		return
	if Vector2(global_position.x, global_position.z).length() > Game.ARENA_RADIUS + 1.0:
		var boss := get_tree().get_first_node_in_group("boss") as Lodestone
		if hostile and boss != null:
			boss.rock_missed(global_position)
			_shatter()
		else:
			_fall()
		return
	_thrown_left -= delta
	if _thrown_left <= 0.0 or linear_velocity.length() < 7.0:
		_thrown_left = 0.0
		hostile = false
		returned = false
		_solid(true)
		linear_damp = 4.0
		return
	_dust_wait -= delta
	if _dust_wait <= 0.0:
		_dust_wait = 0.07
		Fx.burst(self, global_position, Color(0.75, 0.7, 0.8), 3, 3.0, 0.22)
	if hostile:
		return   # the boss's own throw spares its friends
	if returned:
		_fly_home()
	var dir := Geo.flat(linear_velocity).normalized()
	for e in Enemy.alive(self):
		if _hit.has(e.get_instance_id()):
			continue
		var off := Geo.to(global_position, e.global_position)
		if off.length() > radius + e.hit_radius() + 0.4:
			continue
		_smash(e, off.normalized(), dir)
		if _hits_left <= 0:
			_shatter()
			return
	if returned:
		return   # nothing gets in the way of a rock sent back
	for n in get_tree().get_nodes_in_group("rocks"):
		var r := n as FloatingRock
		if r == self or r._gone or r.is_thrown():
			continue
		var off := Geo.to(global_position, r.global_position)
		if off.length() < radius + r.radius + 0.4 and off.dot(dir) > 0.0:
			r.punt(off)
			linear_velocity *= 0.35
			Game.shake(0.25)
			Game.hitstop(0.03)
			return


## A rock knocked back always reaches the ship that threw it.
func _fly_home() -> void:
	var boss := get_tree().get_first_node_in_group("boss") as Node3D
	if boss == null:
		return
	var to := Geo.to(global_position, boss.global_position)
	linear_velocity = to.normalized() * RETURN_SPEED


func _solid(on: bool) -> void:
	collision_layer = (1 << 0) if on else 0
	collision_mask = ((1 << 0) | (1 << 1) | (1 << 2)) if on else 0


func _smash(e: Enemy, to: Vector3, dir: Vector3) -> void:
	_hit[e.get_instance_id()] = true
	_hits_left = 0 if e.is_huge() else _hits_left - 1
	Sound.play(&"rock", e.global_position)
	if e.on_rock(self, dir):
		return
	var at := e.global_position - to * e.hit_radius()
	var player := Game.player as Player
	if is_instance_valid(player):
		player.count("rock_hits")
	Fx.number(self, e.global_position, e.shown_damage(SHIP_DAMAGE), Color(1.0, 0.85, 0.4), true)
	Fx.burst(self, at, Color(0.9, 0.85, 0.8), 16, 13.0, 0.18)
	Fx.ring(self, at, Color(1.0, 0.85, 0.5), 3.4, 0.25)
	Fx.flash(self, at, Color(1.0, 0.8, 0.5), 5.0, 9.0, 0.25)
	Game.shake(0.4)
	Game.hitstop(0.05)
	e.take_ram(SHIP_DAMAGE, (dir * 0.7 + to * 0.5) * 24.0, &"rock")
	linear_velocity *= 0.7


## A dash went through a red hot one.
func break_up() -> void:
	Game.hitstop(0.04)
	Game.shake(0.3)
	_shatter()


func _shatter() -> void:
	Sound.play(&"shatter", global_position)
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
