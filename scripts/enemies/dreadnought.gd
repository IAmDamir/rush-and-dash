class_name Dreadnought
extends Enemy
## Sector boss. Its armored hull deflects every dash; only the four engines at the rear
## can be damaged, so the player has to get behind it. Fires broadsides, launches
## drones, and adds ring volleys once half its engines are gone.

const BULLET_SCENE: PackedScene = preload("res://scenes/enemies/enemy_bullet.tscn")
const DRONE_DATA: EnemyData = preload("res://data/enemies/drone.tres")

signal engines_changed(alive: int, total: int)

@export var hull_length: float = 13.0
@export var hull_width: float = 7.5
@export var hull_height: float = 1.4
@export var engine_health: float = 180.0
@export var move_speed: float = 2.2
@export var turn_rate: float = 0.3
@export var preferred_range: float = 16.0   ## from its center: the nose stays well clear of the player
@export var broadside_interval: float = 4.2
@export var drone_interval: float = 11.0
@export var volley_interval: float = 5.5
@export var other_damage_multiplier: float = 0.3   ## crashes, mines, lightning: chip damage

var _engines: Array[MeshInstance3D] = []
var _engine_hp: Array[float] = []
var _side_mat: StandardMaterial3D
var _ring_mat: StandardMaterial3D
var _broadside_timer: float = 2.5
var _drone_timer: float = 6.0
var _volley_timer: float = 4.0
var _enraged: bool = false
var _dying: bool = false


func _ready() -> void:
	super._ready()
	add_to_group("boss")
	var shape := ConvexPolygonShape3D.new()
	shape.points = ShipMeshes.wedge_points(hull_length, hull_width, hull_height, 0.78)
	$CollisionShape3D.shape = shape
	linear_damp = 3.5
	angular_damp = 4.0
	for e in _engines:
		_engine_hp.append(engine_health)
	max_health = engine_health * _engines.size()
	health = max_health


func _build_visual() -> void:
	var parts := ShipMeshes.build_dreadnought(_visual, hull_length, hull_width, hull_height)
	_hull_material = (parts[0] as MeshInstance3D).material_override
	_engines.assign(parts[1])
	_side_mat = parts[2]
	_ring_mat = parts[3]


func can_fall() -> bool:
	return false


func display_name() -> String:
	return "DREADNOUGHT"


func engines_alive() -> int:
	var n := 0
	for hp in _engine_hp:
		if hp > 0.0:
			n += 1
	return n


## The hull blocks rams unless the player comes from behind or hits close to a
## running engine (what the player sees as "hitting the engines").
func blocks_ram(_ram_dir: Vector3) -> bool:
	if _player_behind():
		return false
	var player := Game.player as Player
	if not is_instance_valid(player):
		return true
	var nose := player.global_position + player.get_forward() * player.hull_length * 0.5
	var i := _nearest_engine(nose)
	return i < 0 or _engines[i].global_position.distance_to(nose) > 3.2


func stops_dash() -> bool:
	return true


func _player_behind() -> bool:
	var player := Game.player as Player
	if not is_instance_valid(player):
		return false
	var to_player := player.global_position - global_position
	to_player.y = 0.0
	var forward := -global_basis.z
	forward.y = 0.0
	return forward.normalized().dot(to_player.normalized()) < -0.35


func on_shield_hit(contact: Vector3, was_dash: bool) -> void:
	Fx.burst(self, contact, Color(1.0, 0.85, 0.6), 12 if was_dash else 5, 10.0, 0.12)
	Fx.number(self, contact, 0.0, Color(0.7, 0.7, 0.75))
	Fx.flash(self, contact, Color(1.0, 0.8, 0.6), 3.0 if was_dash else 1.0, 6.0, 0.2)


func take_ram(damage: float, _knockback: Vector3) -> bool:
	if is_dead or _dying:
		return false
	var player := Game.player as Player
	var from := player.global_position if is_instance_valid(player) else global_position
	return _damage_engine(_nearest_engine(from), damage)


func take_damage(amount: float, _cause: StringName = &"damage") -> bool:
	if is_dead or _dying or amount <= 0.0:
		return false
	# Indirect hits chip the most damaged engine still running.
	var idx := -1
	for i in _engine_hp.size():
		if _engine_hp[i] > 0.0 and (idx < 0 or _engine_hp[i] < _engine_hp[idx]):
			idx = i
	return _damage_engine(idx, amount * other_damage_multiplier)


func _nearest_engine(from: Vector3) -> int:
	var best := -1
	var best_d := INF
	for i in _engines.size():
		if _engine_hp[i] <= 0.0:
			continue
		var d := _engines[i].global_position.distance_to(from)
		if d < best_d:
			best_d = d
			best = i
	return best


func _damage_engine(idx: int, amount: float) -> bool:
	if idx < 0:
		return false
	_engine_hp[idx] = maxf(_engine_hp[idx] - amount, 0.0)
	health = 0.0
	for hp in _engine_hp:
		health += hp
	_flash()
	var pos := _engines[idx].global_position
	Fx.burst(self, pos, Color(1.0, 0.7, 0.3), 10, 9.0, 0.14)
	if _engine_hp[idx] <= 0.0:
		_destroy_engine(idx)
	engines_changed.emit(engines_alive(), _engines.size())
	if engines_alive() == 0:
		_start_death()
		return true
	if not _enraged and engines_alive() <= _engines.size() / 2:
		_enraged = true
		turn_rate *= 1.7
		broadside_interval *= 0.8
		drone_interval *= 0.8
		Game.shake(0.6)
	return false


func _destroy_engine(idx: int) -> void:
	var e := _engines[idx]
	var pos := e.global_position
	e.material_override = ShipMeshes.make_material(Color(0.12, 0.1, 0.1))
	Fx.burst(self, pos, Color(1.0, 0.55, 0.2), 34, 16.0, 0.3)
	Fx.ring(self, pos, Color(1.0, 0.6, 0.3), 6.0, 0.4)
	Fx.flash(self, pos, Color(1.0, 0.55, 0.25), 12.0, 16.0, 0.6)
	Fx.shockwave(self, pos, 7.0, 10.0, self)
	Game.shake(0.8)
	Game.hitstop(0.12)


func _ai(delta: float) -> void:
	if _dying:
		_steer(Vector3.ZERO, 1.0)
		return
	var player := Game.player as Player
	if not is_instance_valid(player) or player.is_dead:
		_steer(Vector3.ZERO, 1.0)
		return
	var to_player := player.global_position - global_position
	to_player.y = 0.0
	var dist := to_player.length()
	var dir := to_player / maxf(dist, 0.001)
	var desired := Vector3.ZERO
	if dist > preferred_range + 3.0:
		desired = dir * move_speed
	elif dist < preferred_range - 4.0:
		desired = -dir * move_speed * 0.5
	var flat := Vector3(global_position.x, 0.0, global_position.z)
	if flat.length() > Game.ARENA_RADIUS - 9.0:
		desired += -flat.normalized() * move_speed * 1.5
	_steer(desired, 1.2)
	_face(player.global_position, turn_rate)

	_broadside_timer -= delta
	if _broadside_timer <= 0.7 and _side_mat.albedo_color.r < 2.0:
		_side_mat.albedo_color = Color(1.0, 0.4, 0.2) * 4.0
	if _broadside_timer <= 0.0:
		_broadside_timer = broadside_interval
		_side_mat.albedo_color = Color(1.0, 0.4, 0.2) * 0.5
		_broadside()
	_drone_timer -= delta
	if _drone_timer <= 0.0:
		_drone_timer = drone_interval
		_launch_drones(4 if _enraged else 3)
	if _enraged:
		_volley_timer -= delta
		if _volley_timer <= 0.9 and _ring_mat.albedo_color.r < 2.0:
			_ring_mat.albedo_color = Color(1.0, 0.35, 0.15) * 4.5
		if _volley_timer <= 0.0:
			_volley_timer = volley_interval
			_ring_mat.albedo_color = Color(1.0, 0.35, 0.15) * 0.4
			_ring_volley()


func _broadside() -> void:
	var right := global_basis.x
	right.y = 0.0
	right = right.normalized()
	var forward := -global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	for side: float in [-1.0, 1.0]:
		for k in 5:
			var along := lerpf(-hull_length * 0.25, hull_length * 0.3, float(k) / 4.0)
			var half_w := hull_width * 0.5 * (0.5 - along / hull_length)
			var origin := global_position + forward * -along + right * side * (half_w + 0.6)
			var dir := (right * side + forward * 0.15 * (float(k) - 2.0) * 0.3).normalized()
			_fire_bullet(origin, dir, 10.0, 8.0)
	Fx.flash(self, global_position, Color(1.0, 0.5, 0.25), 5.0, 14.0, 0.25)
	Game.shake(0.2)


func _ring_volley() -> void:
	var n := 18
	var off := randf()
	for i in n:
		var a := TAU * (float(i) + off) / float(n)
		var dir := Vector3(cos(a), 0.0, sin(a))
		_fire_bullet(global_position + dir * hull_width * 0.6, dir, 9.0, 9.0)
	Fx.flash(self, global_position, Color(1.0, 0.4, 0.2), 6.0, 16.0, 0.3)


func _fire_bullet(origin: Vector3, dir: Vector3, speed: float, damage: float) -> void:
	var bullet: EnemyBullet = BULLET_SCENE.instantiate()
	bullet.velocity = dir * speed
	bullet.damage = damage
	get_tree().current_scene.add_child(bullet)
	bullet.global_position = Vector3(origin.x, 0.0, origin.z)
	bullet.reset_physics_interpolation()


func _launch_drones(count: int) -> void:
	var arena := get_tree().current_scene as Arena
	if arena == null:
		return
	var forward := -global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var right := Vector3(-forward.z, 0.0, forward.x)
	for i in count:
		var p := global_position + forward * (hull_length * 0.55) + right * (float(i) - float(count - 1) * 0.5) * 2.0
		arena.spawn_enemy_now(DRONE_DATA, p)
	Fx.flash(self, global_position + forward * hull_length * 0.5, Color(1.0, 0.4, 0.25), 4.0, 10.0, 0.3)


## Engines gone: a chain of explosions along the hull, then the kill.
func _start_death() -> void:
	_dying = true
	collision_layer = 0
	collision_mask = 1 << 0
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e != null and e != self and not e.is_dead:
			e.take_damage(9999.0, &"boss")
	Game.slowmo(1.2)
	for i in 7:
		await get_tree().create_timer(0.22, false).timeout
		var p := global_position + global_basis * Vector3(randf_range(-2.5, 2.5), 0.5, randf_range(-5.0, 5.0))
		Fx.burst(self, p, Color(1.0, 0.55, 0.2), 26, 14.0, 0.26)
		Fx.flash(self, p, Color(1.0, 0.55, 0.25), 9.0, 14.0, 0.4)
		Game.shake(0.5)
	is_dead = true
	Game.report_kill(self, &"boss")
	died.emit(self)
	Fx.burst(self, global_position, Color(1.0, 0.8, 0.5), 60, 22.0, 0.4)
	Fx.ring(self, global_position, Color(1.0, 0.7, 0.4), 14.0, 0.6)
	Fx.flash(self, global_position, Color(1.0, 0.7, 0.4), 16.0, 30.0, 1.0)
	Fx.shockwave(self, global_position, 14.0, 16.0, self)
	Game.shake(1.0)
	queue_free()
