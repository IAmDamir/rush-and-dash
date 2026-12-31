class_name ScalePlate
extends FloatingRock
## A plate of the wall a dash leaves with Long Body. It stops shots, and thrown ships crash into it.
## The player flies through it; a dash through it sends it off like a rock, without stopping.

const LIFE := 4.0
const SIZE := 0.95
const ENDING := 0.8

var _life: float = LIFE


func _ready() -> void:
	super()
	remove_from_group("rocks")   # the Lodestone must not pull it in, and other rocks fly past
	add_to_group("plates")
	most_hits = 1
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC   # shots do not see static bodies
	freeze = true


func _build() -> void:
	BossMeshes.build_scale(_visual, radius)


func let_through(body: PhysicsBody3D) -> void:
	add_collision_exception_with(body)
	body.add_collision_exception_with(self)


func _physics_process(delta: float) -> void:
	super(delta)
	if _gone or is_thrown():
		return
	_life -= delta
	_visual.visible = _life > ENDING or fmod(_life, 0.16) > 0.06
	if _life <= 0.0:
		remove()


func punt(dir: Vector3) -> void:
	_visual.visible = true
	super(dir)


func _bounces_off_edge() -> bool:
	return false


func _come_to_rest() -> void:
	_shatter()
