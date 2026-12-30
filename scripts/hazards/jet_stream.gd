class_name JetStream
extends Node3D
## Sector 1 hazard: a lane of wind right across the arena. It carries everything along, and
## thrown ships most of all, so a ship knocked into it usually leaves the arena. A dash along the
## lane turns the wind that way and sends a gust ahead of the ship.

const SHADER: Shader = preload("res://shaders/jet_stream.gdshader")
const WIDTH := 6.5
const PLAYER_PUSH := 15.0
const SHIP_PUSH := 5.0
const THROWN_PUSH := 34.0
const GUST_WAIT := 5.0
const GUST_REACH := 15.0
const GUST_PUSH := 13.0

var dir: Vector3 = Vector3.RIGHT
var _mat: ShaderMaterial
var _on: float = 0.0
var _removing: bool = false
var _gust_wait: float = 0.0
var _mark: GroundMark


func _ready() -> void:
	add_to_group("sector_hazards")
	add_to_group("dashables")
	_mark = GroundMark.put_on(self, GroundMark.Kind.JET, WIDTH * 0.5, dir)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var lane := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(WIDTH, Game.ARENA_RADIUS * 2.2)
	lane.mesh = plane
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("radius", Game.ARENA_RADIUS)
	lane.material_override = _mat
	lane.position.y = -0.55
	add_child(lane)
	rotation.y = atan2(dir.x, dir.z)   # +Z of the plane (UV.y grows that way) along the wind


## 0 outside the lane, 1 in its middle.
func strength_at(p: Vector3) -> float:
	var rel := Geo.to(global_position, p)
	var off := absf((rel - dir * rel.dot(dir)).length())
	return smoothstep(WIDTH * 0.5, WIDTH * 0.5 - 1.2, off) * _on


func on_dash(player: Player, dash: Vector3) -> void:
	if _removing or _gust_wait > 0.0 or absf(dash.dot(dir)) < 0.75 or strength_at(player.global_position) < 0.4:
		return
	_gust_wait = GUST_WAIT
	if dash.dot(dir) < 0.0:
		dir = -dir
		rotation.y = atan2(dir.x, dir.z)
	player.count("gusts")
	Sound.play(&"wind")
	_on = 2.2   # the lane flares, then settles
	Game.shake(0.2)
	for k in 3:
		var at := player.global_position + dir * (3.0 + 4.0 * k)
		Fx.ring(self, at, Color(0.7, 0.92, 1.0), 3.4 - 0.5 * k, 0.3 + 0.1 * k)
		Fx.flash(self, at, Color(0.6, 0.85, 1.0), 3.0, 8.0, 0.4)
	Fx.warp(player.global_position + dir * 4.0, 9.0, 1.8, 0.5)
	for e in Enemy.alive(self):
		if not e.can_fall() or strength_at(e.global_position) < 0.3:
			continue
		var ahead := (e.global_position - player.global_position).dot(dir)
		if ahead > 0.0 and ahead < GUST_REACH:
			e.take_ram(4.0, dir * GUST_PUSH, &"gust")


func _physics_process(delta: float) -> void:
	_gust_wait = maxf(_gust_wait - delta, 0.0)
	_on = move_toward(_on, 0.0 if _removing else 1.0, delta * 1.4)
	_mat.set_shader_parameter("amount", _on)
	_mark.heat = _on
	_mark.dir = dir
	if _removing:
		if _on <= 0.0:
			queue_free()
		return
	var player := Game.player as Player
	if is_instance_valid(player) and not player.is_dead and not player.is_dashing:
		player.velocity += dir * PLAYER_PUSH * strength_at(player.global_position) * delta
	for e in Enemy.alive(self):
		if not e.can_fall():
			continue
		var push := THROWN_PUSH if e.is_launched() else SHIP_PUSH
		e.apply_central_force(dir * push * strength_at(e.global_position) * e.mass)


func remove() -> void:
	_removing = true
	_mark.leave()
