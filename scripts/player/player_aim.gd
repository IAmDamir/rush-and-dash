class_name PlayerAim
extends PlayerPart
## Where the player points, with the mouse or the right stick.

const SNAP := 25.0        ## a dash turns this many degrees by itself to go where the player aims
const VIEW := 20.0        ## meters from the ship that count as the edge of the screen for a stick

## Set by automated playtests to aim at a world point instead of the mouse.
var override: Variant = null
var point: Vector3 = Vector3.FORWARD * 10.0

var _use_stick: bool = false


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_use_stick = false


func update() -> void:
	if override != null:
		point = override
		return
	var stick := Input.get_vector("aim_left", "aim_right", "aim_up", "aim_down")
	if stick.length() > 0.3:
		_use_stick = true
		point = player.global_position + Vector3(stick.x, 0.0, stick.y).normalized() * 10.0
		return
	if _use_stick:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var mouse := get_viewport().get_mouse_position()
	var hit: Variant = Plane(Vector3.UP, 0.0).intersects_ray(cam.project_ray_origin(mouse), cam.project_ray_normal(mouse))
	if hit != null:
		point = hit


func offset() -> Vector3:
	return Geo.to(player.global_position, point)


## Where a dash started now would go.
func dash_way() -> Vector3:
	var to_aim := offset()
	if to_aim.length() > 0.5:
		var off := absf(angle_difference(player.rotation.y, Geo.yaw(to_aim)))
		if off < deg_to_rad(SNAP) or is_agile():
			return to_aim.normalized()
	return player.get_forward()


## In slow motion and on the deck of a broken boss the ship whips around, and a dash goes
## straight at the aim point, whatever way the prow still faces.
func is_agile() -> bool:
	return Game.is_focused() or Boss.all(self).any(func(b: Boss) -> bool: return b.lets_land())


## Where the player looks, from the middle of the screen (0) to its edge (1).
func look_offset() -> Vector2:
	if override != null or _use_stick:
		var to := point - player.global_position
		return (Vector2(to.x, to.z) / VIEW).limit_length(1.0)
	var view := get_viewport().get_visible_rect().size
	return ((get_viewport().get_mouse_position() / view - Vector2(0.5, 0.5)) * 2.0).limit_length(1.0)
