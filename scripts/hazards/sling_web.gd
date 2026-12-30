class_name SlingWeb
extends Node3D
## Sector 3 hazard: an elastic web between two posts. What goes into it fast comes out faster.
## A dash through it flies on, further and at full strength. A thrown ship is flung at the nearest
## other ship. Whoever just flies into it gets stuck for a moment: a dash or a thrust gets out.

const REST_DASH := 3.0         ## seconds it hangs loose after a dash
const REST_SHIP := 0.8         ## and after a ship
const STUCK_SPEED := 4.5
const STRANDS := 3
const STEPS := 14

var length: float = 11.0
var way: Vector3 = Vector3.ZERO           ## along the web, any direction if left empty
var dash_share: float = 0.6               ## how much further a dash through it flies
var holds_ships: bool = true              ## the player gets stuck in it
var post_color: Color = StateLook.DASH_BLUE
var post_size: float = 1.0

var _along: Vector3
var _normal: Vector3
var _a: Vector3
var _b: Vector3
var _rest: float = 0.0
var _pull: float = 0.0         ## how far the middle is stretched, meters along the normal
var _pull_speed: float = 0.0
var _at: float = 0.5           ## where along the web it was struck
var _mesh: ImmediateMesh
var _mat: StandardMaterial3D
var _cap_mat: StandardMaterial3D
var _removing: bool = false
var _mark: GroundMark
var _ready_now: bool = false   ## a dash started now goes through it
var _age: float = randf() * 9.0


func _ready() -> void:
	add_to_group("sector_hazards")
	add_to_group("dashables")
	add_to_group("glows")
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var a := randf() * TAU
	_along = way if way != Vector3.ZERO else Vector3(cos(a), 0.0, sin(a))
	_normal = Geo.right_of(_along)
	_mark = GroundMark.put_on(self, GroundMark.Kind.WEB, length * 0.5, _along)
	_a = global_position - _along * length * 0.5
	_b = global_position + _along * length * 0.5
	_cap_mat = MeshKit.glow(post_color, 1.6)
	var steel := MeshKit.solid(Color(0.32, 0.4, 0.42))
	for end: float in [-0.5, 0.5]:
		for part: Array in [[0.5, 0.75, 0.5, -0.3, steel], [0.2, 0.32, 1.1, 0.4, steel], [0.32, 0.32, 0.22, 0.95, _cap_mat]]:
			MeshKit.cylinder(self, part[0] * post_size, part[1] * post_size, part[2], _along * length * end + Vector3.UP * float(part[3]), part[4], 6)
	_mesh = ImmediateMesh.new()
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var web := MeshInstance3D.new()
	web.mesh = _mesh
	web.material_override = _mat
	web.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(web)


func glow() -> Dictionary:
	if _rest > 0.0:
		return {}
	return {"radius": 5.0, "color": StateLook.DASH_BLUE, "energy": 0.36 if _ready_now else 0.1}


func _crosses(p: Vector3, q: Vector3) -> bool:
	return Geometry2D.segment_intersects_segment(Vector2(p.x, p.z), Vector2(q.x, q.z), Vector2(_a.x, _a.z), Vector2(_b.x, _b.z)) != null


func on_dash(player: Player, dir: Vector3) -> void:
	var half := dir * player.hull_length * 0.5
	if _removing or _rest > 0.0 or not _crosses(player.global_position - half, player.global_position + half):
		return
	_strike(player.global_position + half, dir, REST_DASH)
	player.dash.sling(dash_share)
	Fx.warp(player.global_position, 6.0, 1.4, 0.4)
	Fx.ring(self, player.global_position, StateLook.DASH_BLUE, 4.5, 0.3)
	Game.shake(0.25)


func _strike(at: Vector3, dir: Vector3, rest: float) -> void:
	_rest = rest
	_at = clampf((at - _a).dot(_along) / length, 0.15, 0.85)
	_pull_speed = 34.0 * (1.0 if dir.dot(_normal) >= 0.0 else -1.0)
	Sound.play(&"cut", at, 0.0, 0.75)
	Fx.burst(self, at, StateLook.DASH_BLUE, 14, 11.0, 0.13)
	Fx.flash(self, at, StateLook.DASH_BLUE, 4.0, 8.0, 0.25)
	_struck()


## For webs that do something of their own when they are hit.
func _struck() -> void:
	pass


func _physics_process(delta: float) -> void:
	if _removing:
		return
	_rest = maxf(_rest - delta, 0.0)
	var player := Game.player as Player
	_ready_now = false
	if is_instance_valid(player) and not player.is_dead:
		var at := player.global_position
		if not player.is_dashing and not player.is_boosting:
			_ready_now = _rest <= 0.0 and player.energy.can_dash() \
				and _crosses(at, at + player.aim.dash_way() * (player.strength.reach() + player.hull_length * 0.5))
			var near := Geometry3D.get_closest_point_to_segment(Geo.flat(at), _a, _b)
			if holds_ships and _rest <= 0.0 and near.distance_to(Geo.flat(at)) < 1.3:
				player.velocity = player.velocity.move_toward(player.velocity.limit_length(STUCK_SPEED), 90.0 * delta)
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or (e.is_dead and not e.is_wreck()) or not e.is_launched() or not e.can_fall() or e.is_anchored():
			continue
		var here := e.global_position
		var next := here + e.linear_velocity * delta + e.linear_velocity.normalized() * e.hit_radius() * 0.5
		if _rest > 0.0 or e.linear_velocity.length() < 5.0 or not _crosses(here - e.linear_velocity * delta, next):
			continue
		_strike(here, e.linear_velocity, REST_SHIP)
		e.throwing.sling(_normal)
		if is_instance_valid(player):
			player.count("web_throws")


func _process(delta: float) -> void:
	_age += delta
	# A plucked string: it springs back and swings out.
	_pull_speed += (-_pull * 420.0 - _pull_speed * 7.0) * minf(delta, 0.03)
	_pull = clampf(_pull + _pull_speed * minf(delta, 0.03), -3.0, 3.0)
	var bright := 0.22 if _rest > 0.0 else (1.5 if _ready_now else 0.75 + 0.1 * sin(_age * 3.0))
	# The threads in the ground shake along, and go dim while it hangs loose.
	_mark.heat = (0.35 if _rest > 0.0 else 1.0) + minf(absf(_pull) + absf(_pull_speed) * 0.05, 1.5)
	var tint := StateLook.DASH_BLUE
	_mat.albedo_color = Color(tint.r * bright * 1.4, tint.g * bright * 1.4, tint.b * bright * 1.4, 0.35 if _rest > 0.0 else 0.9)
	_cap_mat.albedo_color = post_color * (0.4 + bright)
	_mesh.clear_surfaces()
	for k in STRANDS:
		var lift := (float(k) - 1.0) * 0.45
		_strand(func(t: float) -> float: return lift * sin(PI * t) + _sway(t), 0.075)
	# Knots across the strands make it a web, not three wires.
	for i in range(1, 8):
		var t := float(i) / 8.0
		var half := 0.45 * sin(PI * t)
		_cross(t, -half + _sway(t), half + _sway(t))


func _sway(t: float) -> float:
	return _pull * (t / _at if t < _at else (1.0 - t) / (1.0 - _at))


func _point(t: float, off: float) -> Vector3:
	return _along * length * (t - 0.5) + _normal * off + Vector3.UP * 0.25


func _strand(shape: Callable, width: float) -> void:
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in STEPS + 1:
		var t := float(i) / STEPS
		var off: float = shape.call(t)
		_mesh.surface_add_vertex(_point(t, off - width))
		_mesh.surface_add_vertex(_point(t, off + width))
	_mesh.surface_end()


func _cross(t: float, from: float, to: float) -> void:
	var w := 0.05 / length
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for v: Vector3 in [_point(t - w, from), _point(t + w, from), _point(t - w, to), _point(t + w, to)]:
		_mesh.surface_add_vertex(v)
	_mesh.surface_end()


func remove() -> void:
	if _removing:
		return
	_removing = true
	_mark.leave()
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3.ONE * 0.05, 0.4)
	tw.tween_callback(queue_free)
