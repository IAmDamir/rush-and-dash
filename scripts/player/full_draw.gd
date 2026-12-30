class_name FullDraw
extends PlayerPart
## Full Draw: the dash button stays down after a dash, and the next one charges while the ship flies
## on. A triangle closes in on the hull, again and again. Whoever lets go as it meets the ship gets
## a much harder and longer dash. At any other moment it is a normal one.

const BEAT := 0.62            ## seconds until the triangle meets the ship
const CYCLE := 0.86           ## and until the next one starts
const EARLY := 0.07           ## it counts this long before
const LATE := 0.11            ## and after
const TAP := 0.2              ## a button held a little too long after a tap is no wish to dash again
const FAR := 3.4              ## size of the triangle at the start of a beat, in ships

var is_drawing: bool = false

var _time: float = 0.0
var _rang: bool = false
var _sign: MeshInstance3D
var _sign_mat: StandardMaterial3D


func tick(delta: float) -> void:
	if player.has_upgrade(&"full_draw") == 0:
		return
	var is_down := Input.is_action_pressed("dash")
	if not is_drawing:
		if is_down and not player.is_dashing and player.energy.has(1.0):
			_begin()
		return
	if player.is_dashing or not player.energy.has(1.0):
		_stop()
		return
	# In real seconds: the beat is the same in slow motion.
	_time += delta / maxf(Engine.time_scale / Game.base_time_scale, 0.05)
	if not is_down:
		_let_go()
		return
	_show()


## True while letting go would give the strong dash.
func is_on_beat() -> bool:
	var t := fmod(_time, CYCLE)
	return is_drawing and t > BEAT - EARLY and t < BEAT + LATE


## How far the triangle has closed, 0 to 1.
func closed() -> float:
	return clampf(fmod(_time, CYCLE) / BEAT, 0.0, 1.0) if is_drawing else 0.0


func _begin() -> void:
	is_drawing = true
	_time = 0.0
	_rang = false
	if _sign == null:
		_build_sign()
	Sound.play(&"slow", null, -10.0, 1.6)


func _stop() -> void:
	is_drawing = false
	if _sign != null:
		_sign.visible = false


func _let_go() -> void:
	var hit := is_on_beat()
	var held := _time
	_stop()
	if hit:
		player.count("full_draws")
		player.dash.try_start(true)
	elif held > TAP:
		player.dash.try_start()


func _show() -> void:
	var t := fmod(_time, CYCLE)
	var on_beat := is_on_beat()
	_sign.visible = t < BEAT + LATE
	_sign.scale = Vector3.ONE * lerpf(FAR, 1.0, minf(t / BEAT, 1.0))
	_sign_mat.albedo_color = Color(2.4, 2.4, 2.4, 1.0) if on_beat else Color(1.0, 1.0, 1.0, 0.15 + 0.55 * t / BEAT)
	if on_beat and not _rang:
		_rang = true
		player.look.flash_hull(Color(1.0, 1.0, 1.0))
		Sound.play(&"ready", null, -2.0, 1.5)
	elif not on_beat and t < BEAT * 0.5:
		_rang = false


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
