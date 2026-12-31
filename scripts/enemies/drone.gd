class_name Drone
extends Enemy
## Swarm fodder. Circles the player in a pack, then dives in after a short red glow.
## One ram kills it, and two of them pay a pip of energy back: line up several per dash.

enum State { ORBIT, WINDUP, DIVE, RECOVER }

@export var size: float = 0.55
@export var orbit_radius: float = 7.5
@export var orbit_speed: float = 7.0
@export var dive_speed: float = 18.0
@export var windup_time: float = 0.45
@export var dive_time: float = 0.65
@export var separation_radius: float = 1.8

var _state: State = State.ORBIT
var _state_time: float = 0.0
var _orbit_sign: float = 1.0
var _dive_dir: Vector3 = Vector3.FORWARD
var _eye: MeshInstance3D
var _called: bool = false


func _ready() -> void:
	super._ready()
	add_to_group("drones")
	var shape := SphereShape3D.new()
	shape.radius = size
	$CollisionShape3D.shape = shape
	linear_damp = 2.0
	separation_radius += 0.45 * Game.threat   # later packs fly looser: no more free sweeps
	_orbit_sign = 1.0 if randf() < 0.5 else -1.0
	_enter(State.ORBIT)


func dash_refund() -> float:
	return 0.5


## Called in by another ship: shows until its dive is over.
func is_enraged() -> bool:
	return _called and _state != State.RECOVER


func _build_visual() -> void:
	var parts := ShipMeshes.build_drone(visual, size)
	look.hull_material = (parts[0] as MeshInstance3D).material_override
	_eye = parts[1]


func _enter(state: State) -> void:
	_state = state
	match state:
		State.ORBIT:
			_state_time = randf_range(1.5, 3.2)
			_eye.scale = Vector3.ONE
		State.WINDUP:
			_state_time = windup_time
			var tw := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
			tw.tween_property(_eye, "scale", Vector3.ONE * 2.2, windup_time)
		State.DIVE:
			_state_time = dive_time
		State.RECOVER:
			_state_time = 0.6
			_called = false
			_eye.scale = Vector3.ONE


func _ai(delta: float) -> void:
	var player := Game.player as Player
	if not is_instance_valid(player) or player.is_dead:
		_steer(Vector3.ZERO, 2.0)
		return
	var to_player := Geo.to(global_position, player.global_position)
	var dist := to_player.length()
	var dir := to_player / maxf(dist, 0.001)
	_state_time -= delta * (attack_rate() if _state == State.ORBIT else 1.0)

	match _state:
		State.ORBIT:
			var tangent := Geo.right_of(dir) * _orbit_sign
			var radial := dir * clampf((dist - orbit_radius) * 0.6, -1.0, 1.0)
			_steer((tangent + radial).normalized() * orbit_speed + _separation() * 4.0, 4.0)
			_face(global_position + linear_velocity, 8.0)
			if _state_time <= 0.0:
				_enter(State.WINDUP)
		State.WINDUP:
			_steer(_separation() * 3.0, 6.0)
			_face(player.global_position, 10.0)
			if _state_time <= 0.0:
				_dive_dir = dir
				_enter(State.DIVE)
		State.DIVE:
			_steer(_dive_dir * dive_speed, 8.0)
			_face(global_position + _dive_dir, 10.0)
			if _state_time <= 0.0:
				_enter(State.RECOVER)
		State.RECOVER:
			_steer(-dir * orbit_speed * 0.6 + _separation() * 4.0, 3.0)
			if _state_time <= 0.0:
				_enter(State.ORBIT)


func _stunned(_duration: float) -> void:
	_enter(State.RECOVER)


## A Heavy Cruiser's order: stop circling and dive after `wait` seconds.
func rally(wait: float) -> void:
	if _state == State.RECOVER:
		_enter(State.ORBIT)
	if _state == State.ORBIT:
		Teamwork.note("drone_called")
		_called = true
		_state_time = minf(_state_time, wait)


func _separation() -> Vector3:
	var push := Vector3.ZERO
	for n in get_tree().get_nodes_in_group("drones"):
		if n == self:
			continue
		var d := global_position - (n as Node3D).global_position
		d.y = 0.0
		var l := d.length()
		if l > 0.01 and l < separation_radius:
			push += d / l * (1.0 - l / separation_radius)
	return push


## A small ship: half a kill for the chain.
func chain_worth() -> float:
	return 0.5
