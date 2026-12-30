class_name FullDraw
extends PlayerPart
## Full Draw: the dash waits until the button is let go. Holding it brakes the ship, and a triangle
## closes in on the hull, once. Whoever lets go as it meets the ship gets a much harder and longer
## dash. At any other moment it is a normal one. Thrusting away calls it off.

const BEAT := 0.5             ## seconds until the triangle meets the ship
const EARLY := 0.08           ## it counts this long before
const LATE := 0.27            ## and after
const TAP := 0.12             ## a button held no longer than this is a tap: the ship flies on
const FAR := 3.4              ## size of the triangle when it appears, in ships

var is_drawing: bool = false

var _is_wanted: bool = false  ## the button went down and is still held
var _time: float = 0.0
var _rang: bool = false
var _sign: MeshInstance3D
var _sign_mat: StandardMaterial3D


func tick(delta: float) -> void:
	if player.has_upgrade(&"full_draw") == 0:
		return
	var is_down := Input.is_action_pressed("dash")
	if Input.is_action_just_pressed("dash"):
		_is_wanted = true
		if not player.is_dashing and not player.energy.can_dash():
			player.energy.deny()
	if not is_drawing:
		if not _is_wanted:
			return
		if player.is_dashing or not player.energy.can_dash():
			_is_wanted = is_down   # held on, it starts as soon as there is a dash
			return
		_begin()
	elif player.is_dashing or not player.energy.can_dash() or Input.is_action_just_pressed("boost"):
		_stop()
		return
	# In real seconds: it closes as fast in slow motion.
	_time += delta / maxf(Engine.time_scale / Game.base_time_scale, 0.05)
	if not is_down:
		_let_go()
		return
	_show()


## True while letting go would give the strong dash.
func is_on_beat() -> bool:
	return is_drawing and _time > BEAT - EARLY and _time < BEAT + LATE


## The moment has passed: letting go gives a normal dash.
func is_spent() -> bool:
	return is_drawing and _time >= BEAT + LATE


## The ship stands still to draw.
func is_braking() -> bool:
	return is_drawing and _time > TAP


## How far the triangle has closed, 0 to 1.
func closed() -> float:
	return clampf(_time / BEAT, 0.0, 1.0) if is_drawing and not is_spent() else 0.0


func _begin() -> void:
	is_drawing = true
	_time = 0.0
	_rang = false
	if _sign == null:
		_build_sign()


func _stop() -> void:
	is_drawing = false
	_is_wanted = false
	if _sign != null:
		_sign.visible = false


func _let_go() -> void:
	var hit := is_on_beat()
	_stop()
	if hit:
		player.count("full_draws")
	player.dash.try_start(hit)


func _show() -> void:
	var on_beat := is_on_beat()
	_sign.visible = _time > TAP and not is_spent()
	_sign.scale = Vector3.ONE * lerpf(FAR, 1.0, minf(_time / BEAT, 1.0))
	_sign_mat.albedo_color = Color(2.4, 2.4, 2.4, 1.0) if on_beat else Color(1.0, 1.0, 1.0, 0.15 + 0.55 * _time / BEAT)
	if on_beat and not _rang:
		_rang = true
		player.look.flash_hull(Color(1.0, 1.0, 1.0))
		Sound.play(&"ready", null, -2.0, 1.5)


## The outline of the ship, lying on the plane it flies on.
func _build_sign() -> void:
	_sign_mat = MeshKit.light(Color.WHITE)
	_sign_mat.no_depth_test = true
	_sign_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var half := player.hull_width * 0.5 + 0.35
	var front := -player.hull_length * 0.5 - 0.7
	var back := player.hull_length * 0.5 + 0.3
	var outer: Array[Vector3] = [Vector3(0.0, 0.0, front), Vector3(half, 0.0, back), Vector3(-half, 0.0, back)]
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in 4:
		im.surface_add_vertex(outer[i % 3])
		im.surface_add_vertex(outer[i % 3] * 0.88)
	im.surface_end()
	_sign = MeshInstance3D.new()
	_sign.mesh = im
	_sign.material_override = _sign_mat
	_sign.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	player.visual.add_child(_sign)
