class_name Mine
extends Node3D
## Floating mine. Arms after a moment. The player triggers it on contact (short fuse);
## a launched enemy or wreck sets it off at once. The blast damages and knocks back
## every ship nearby and sets off other mines: chain reactions.

@export var radius: float = 0.45
@export var arm_time: float = 0.9
@export var player_trigger_radius: float = 1.6
@export var ship_trigger_radius: float = 1.9
@export var fuse_time: float = 0.3
@export var blast_radius: float = 4.2
@export var player_damage: float = 22.0
@export var enemy_damage: float = 45.0
@export var blast_knockback: float = 15.0
@export var lifetime: float = 25.0
## Dropped by the player (Drop Charges): ignores the player, and any enemy sets it off.
var friendly: bool = false

## Blast counter for automated playtests.
static var blasts: int = 0

var exploded: bool = false
var _age: float = 0.0
var _fuse: float = -1.0
var _light: StandardMaterial3D
var _visual: Node3D


func _ready() -> void:
	add_to_group("mines")
	# Static, bobbed in _process: not physics-interpolated.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_visual = Node3D.new()
	add_child(_visual)
	var parts := ShipMeshes.build_mine(_visual, radius)
	_light = parts[1]
	_visual.scale = Vector3.ONE * 0.2
	var tw := create_tween()
	tw.tween_property(_visual, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _process(_delta: float) -> void:
	if exploded:
		return
	_visual.position.y = sin(_age * 3.0 + float(get_instance_id() % 7)) * 0.12
	_visual.rotation.y = _age * 0.6
	var blink_rate := 14.0 if _fuse >= 0.0 else (2.0 if _age < arm_time else 3.5)
	var on := fmod(_age * blink_rate, 1.0) < 0.5
	_light.albedo_color = (Color(0.2, 0.9, 1.0) if friendly else Color(1.0, 0.2, 0.1)) * (4.0 if on else 0.6)


func _physics_process(delta: float) -> void:
	if exploded:
		return
	_age += delta
	if _fuse >= 0.0:
		_fuse -= delta
		if _fuse <= 0.0:
			explode()
		return
	if _age >= lifetime:
		fizzle()
		return
	if _age < arm_time:
		return
	var player := Game.player as Player
	if is_instance_valid(player) and not player.is_dead and not friendly:
		if _flat_dist(player.global_position) < player_trigger_radius:
			_fuse = fuse_time
			return
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null:
			continue
		var dangerous := (friendly and not e.is_dead) or e.is_launched() or (e.is_dead and e.is_wreck())
		if dangerous and _flat_dist(e.global_position) < ship_trigger_radius + e.hit_radius() - 0.8:
			explode()
			return


func _flat_dist(p: Vector3) -> float:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length()


## Set off by another mine's blast.
func chain_trigger(delay: float) -> void:
	if exploded or _fuse >= 0.0:
		return
	_fuse = delay


func explode() -> void:
	if exploded:
		return
	exploded = true
	blasts += 1
	var pos := global_position
	Fx.ring(self, pos, Color(1.0, 0.5, 0.2), blast_radius, 0.35)
	Fx.burst(self, pos, Color(1.0, 0.55, 0.2), 30, 16.0, 0.28)
	Fx.burst(self, pos, Color(1.0, 0.9, 0.5), 14, 9.0, 0.2)
	Fx.flash(self, pos, Color(1.0, 0.5, 0.2), 10.0, blast_radius * 3.0, 0.5)
	Game.shake(0.4)
	Game.hitstop(0.04)

	var player := Game.player as Player
	if is_instance_valid(player) and not player.is_dead and not friendly:
		var d := _flat_dist(player.global_position)
		if d < blast_radius:
			var away := player.global_position - pos
			away.y = 0.0
			player.take_damage(player_damage * _falloff(d), player.global_position)
			player.apply_push(away.normalized() * blast_knockback)

	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or e.is_dead:
			continue
		var d := maxf(_flat_dist(e.global_position) - e.hit_radius() + 0.8, 0.0)
		if d < blast_radius:
			var away := e.global_position - pos
			away.y = 0.0
			var dmg := enemy_damage * _falloff(d)
			Fx.number(self, e.global_position, e.shown_damage(dmg), Color(1.0, 0.7, 0.3))
			e.take_ram(dmg, away.normalized() * blast_knockback)

	for n in get_tree().get_nodes_in_group("mines"):
		var m := n as Mine
		if m != null and m != self and _flat_dist(m.global_position) < blast_radius + 0.5:
			m.chain_trigger(0.12)
	queue_free()


func fizzle() -> void:
	if exploded:
		return
	exploded = true
	Fx.burst(self, global_position, Color(0.6, 0.6, 0.6), 8, 4.0, 0.15)
	queue_free()


func _falloff(d: float) -> float:
	return lerpf(1.0, 0.45, clampf(d / blast_radius, 0.0, 1.0))
