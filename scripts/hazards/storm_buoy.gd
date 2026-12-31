class_name StormBuoy
extends LooseHazard
## A buoy full of lightning. It flies off, and its lightning stuns the ships where it hits: no shots, no
## dodges, no shield.

const SPEED := 60.0            ## faster than the dash behind it
const TIME := 0.4
const REACH := 7.0
const MOST := 4                ## ships
const STUN := 2.0
const COLOR := Color(1.0, 0.95, 0.45)

var _way: Vector3 = Vector3.FORWARD
var _left: float = TIME
var _lamp: StandardMaterial3D
var _spark_wait: float = 0.0


func _build() -> void:
	var steel := MeshKit.solid(Color(0.36, 0.37, 0.44))
	var dark := MeshKit.solid(Color(0.2, 0.2, 0.26))
	_lamp = MeshKit.glow(COLOR, 1.6)
	MeshKit.cylinder(_visual, 0.85, 1.05, 0.35, Vector3(0.0, -0.35, 0.0), steel, 8)
	MeshKit.ball(_visual, 0.62, Vector3(0.0, 0.25, 0.0), _lamp, 12)
	# Four horns around the light.
	for i in 4:
		var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 4.0)
		var horn := MeshKit.cylinder(_visual, 0.05, 0.2, 1.1, way * 0.95 + Vector3.UP * 0.2, dark, 5)
		horn.rotation = Vector3(way.z, 0.0, -way.x) * -0.35
		MeshKit.ball(_visual, 0.16, way * 0.78 + Vector3.UP * 0.75, _lamp, 6)


func _go(way: Vector3) -> void:
	_way = way
	Sound.play(&"kick", global_position, 0.0, 0.8)
	Fx.ring(self, global_position, COLOR, 3.0, 0.2)
	StateLook.apply(_visual, &"kicked")


func glow() -> Dictionary:
	return {"radius": 5.0, "color": COLOR, "energy": 0.5} if _is_off else super()


func _physics_process(delta: float) -> void:
	super(delta)
	if _gone:
		return
	_visual.rotation.y += delta * (14.0 if _is_off else 0.8)
	_lamp.albedo_color = COLOR * (1.5 + 0.5 * sin(_age * 9.0))
	_spark_wait -= delta
	if _spark_wait <= 0.0:
		_spark_wait = 0.05 if _is_off else randf_range(0.3, 0.8)
		var out := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
		Fx.beam(self, global_position + out * 0.5, global_position + out * randf_range(1.6, 2.4), COLOR, 0.12, true)


## Swarmers do not stop it.
func _fly(delta: float) -> void:
	global_position += _way * SPEED * delta
	_left -= delta
	var meets := _left <= 0.0 or global_position.length() > Game.ARENA_RADIUS - 1.0
	for e in Enemy.alive(self):
		meets = meets or not e is Drone and _meets(e.global_position, e.hit_radius())
	for n in get_tree().get_nodes_in_group("loose"):
		meets = meets or n != self and _meets((n as Node3D).global_position, size)
	if meets:
		_strike()


## Bigger ships first.
func _strike() -> void:
	var at := Geo.flat(global_position)
	StormCell.lightning(self, at, 3.4)
	var near: Array[Enemy] = []
	for e in Enemy.alive(self):
		if not e.is_huge() and Geo.to(at, e.global_position).length() < REACH + e.hit_radius():
			near.append(e)
	near.sort_custom(func(a: Enemy, b: Enemy) -> bool:
		if a is Drone != b is Drone:
			return b is Drone
		return a.global_position.distance_squared_to(at) < b.global_position.distance_squared_to(at))
	for e: Enemy in near.slice(0, MOST):
		Fx.beam(self, at, e.global_position, COLOR, 0.3, true)
		e.stun(STUN)
	Fx.ring(self, at, COLOR, REACH, 0.35)
	_pass_on(REACH)
	_vanish()
	queue_free()
