class_name Tripwires
extends PlayerPart
## Tripwire: two thrusts one after the other string a wire between the spots they started from.

const SHORTEST := 3.0
const LONGEST := 14.0

var _post: Node3D                     ## where the last thrust started
var _post_left: float = 0.0
var _wire: TripWire


func thrust_started() -> void:
	if player.has_upgrade(&"tripwire") == 0:
		return
	var at := Geo.flat(player.global_position)
	if _post_left > 0.0:
		var way := Geo.to(_post.global_position, at)
		if way.length() >= SHORTEST and way.length() <= LONGEST:
			_string(_post.global_position, way)
	if _post == null:
		_post = Node3D.new()
		_post.top_level = true
		MeshKit.cylinder(_post, 0.12, 0.2, 0.7, Vector3.ZERO, MeshKit.glow(TripWire.COLOR, 1.5), 6)
		add_child(_post)
	_post.global_position = at
	_post.visible = true
	_post.reset_physics_interpolation()
	_post_left = TripWire.LIFE


## One wire at a time: the new one takes the place of the old one.
func _string(from: Vector3, way: Vector3) -> void:
	if is_instance_valid(_wire):
		_wire.remove()
	_wire = TripWire.new()
	_wire.damage = player.power(&"tripwire")
	_wire.length = way.length()
	_wire.way = way.normalized()
	_wire.position = from + way * 0.5
	get_tree().current_scene.add_child(_wire)
	Sound.play(&"mark")
	player.count("wires")


func wire_left() -> float:
	return _wire.time_left() if is_instance_valid(_wire) else 0.0


func tick(delta: float) -> void:
	if _post_left <= 0.0:
		return
	_post_left -= delta
	_post.visible = _post_left > 0.0
