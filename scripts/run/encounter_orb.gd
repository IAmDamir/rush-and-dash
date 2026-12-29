class_name EncounterOrb
extends Node3D
## A floating orb in the arena that stands for one possible next stop. A small model
## inside shows the kind; the ring under it has the color of the upgrade it pays out.
## The player picks it by dashing through it.

const RADIUS := 1.25
const HIT_REACH := 1.5   ## how far off the dash line still counts

static var _shell_shader: Shader

var offer: Dictionary
var delay: float = 0.0        ## seconds before it pops in
var focused: bool = false
var _age: float = 0.0
var _gone: bool = false
var _body: Node3D
var _model: Node3D
var _shell_mat: ShaderMaterial
var _title: Label3D
var _sub: Label3D
var _elite_ring: Node3D
var _outside: bool = false    ## the player was clear of the orb before this dash
var _prev_player: Vector3


func _ready() -> void:
	add_to_group("encounter_orbs")
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var inf: Dictionary = Encounters.INFO[offer.kind]
	var color: Color = inf.color
	_body = Node3D.new()
	_body.scale = Vector3.ONE * 0.01
	add_child(_body)

	if _shell_shader == null:
		_shell_shader = Shader.new()
		_shell_shader.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back;
uniform vec4 tint : source_color = vec4(1.0);
uniform float power = 1.0;
void fragment() {
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.2);
	ALBEDO = tint.rgb * (rim * 2.2 + 0.1) * power;
}
"""
	var shell := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = RADIUS
	sphere.height = RADIUS * 2.0
	sphere.radial_segments = 28
	sphere.rings = 14
	shell.mesh = sphere
	_shell_mat = ShaderMaterial.new()
	_shell_mat.shader = _shell_shader
	_shell_mat.set_shader_parameter("tint", color)
	shell.material_override = _shell_mat
	_body.add_child(shell)
	_model = Node3D.new()
	_body.add_child(_model)
	_build_model(color)

	# The ring on the ground: upgrade type color (or the kind's own color without one).
	var reward: int = offer.reward
	var ring_color: Color = Upgrades.TYPE_COLORS[reward] if reward >= 0 else color
	_body.add_child(_ring(RADIUS * 1.55, 0.12, ring_color, -0.9))
	if offer.elite:
		_elite_ring = _ring(RADIUS * 1.25, 0.09, Color(1.0, 0.2, 0.15), 0.0)
		_body.add_child(_elite_ring)
	var light := OmniLight3D.new()
	light.light_color = color
	light.omni_range = 5.0
	light.light_energy = 1.2
	light.position.y = 1.5
	_body.add_child(light)

	_title = _label(("ELITE " if offer.elite else "") + str(inf.name), 60, color.lerp(Color.WHITE, 0.25), 72.0)
	if reward >= 0:
		_sub = _label("%s UPGRADE" % Upgrades.TYPE_NAMES[reward], 42, ring_color, 12.0)
	elif Encounters.is_boss(offer.kind):
		_sub = _label("BOSS", 42, Color(1.0, 0.75, 0.7), 12.0)
	elif Encounters.is_service(offer.kind):
		_sub = _label("NO FIGHT", 42, Color(0.8, 0.86, 0.95), 12.0)
	_prev_player = Vector3.INF


func _ring(radius: float, thickness: float, color: Color, y: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = radius - thickness
	torus.outer_radius = radius
	torus.rings = 40
	torus.ring_segments = 5
	mi.mesh = torus
	mi.material_override = ShipMeshes.make_glow_material(color, 0.95)
	mi.position.y = y
	return mi


## Text that floats above the orb on screen (toward the top of the screen = -Z), raised
## by `lift` pixels.
func _label(text: String, size: int, color: Color, lift: float) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.font_size = size
	l.outline_size = 16
	l.pixel_size = 0.0125
	l.modulate = Color(color, 0.0)
	l.outline_modulate = Color(0, 0, 0, 0.0)
	l.position = Vector3(0.0, 0.4, -2.5)
	l.offset.y = lift   # in the label's own plane, so the two lines never collide
	add_child(l)
	return l


func _build_model(color: Color) -> void:
	match int(offer.kind):
		Encounters.Kind.SWARM:
			for p: Vector3 in [Vector3(0, 0, -0.5), Vector3(-0.5, 0, 0.35), Vector3(0.5, 0, 0.35)]:
				var holder := Node3D.new()
				holder.position = p
				_model.add_child(holder)
				ShipMeshes.build_drone(holder, 0.6)
		Encounters.Kind.ROCKS:
			ShipMeshes.build_rock(_model, 0.7)
		Encounters.Kind.MINES:
			ShipMeshes.build_mine(_model, 0.5)
		Encounters.Kind.HUNTERS:
			ShipMeshes.build_tether_ship(_model, 0.7, 0.4)
		Encounters.Kind.ARMOR:
			ShipMeshes.build_frigate(_model, 1.5, 0.9, 0.35, 0.95, 60.0)
		Encounters.Kind.BOSS:
			ShipMeshes.build_dreadnought(_model, 13.5, 8.0, 1.6)
			_model.scale = Vector3.ONE * 0.1
		Encounters.Kind.MIRROR:
			ShipMeshes.build_player_ship(_model, 1.9, 1.2, 0.3, Color(0.42, 0.18, 0.4), Color(0.16, 0.08, 0.18), Mirror.TINT)
		Encounters.Kind.WEAVER:
			for i in 3:
				var turn := TAU * float(i) / 3.0
				var holder := Node3D.new()
				holder.position = Vector3(sin(turn), 0.0, cos(turn)) * 0.72
				holder.rotation.y = turn
				_model.add_child(holder)
				ShipMeshes.build_spindle(holder, 0.95, 0.42, Weaver.HULL_COLOR, Weaver.THREAD)
				_bar(Vector3(1.24, 0.07, 0.07), Vector3(sin(turn + PI / 3.0), 0.0, cos(turn + PI / 3.0)) * 0.36, rad_to_deg(turn + PI / 3.0), color)
		Encounters.Kind.FURNACE:
			ShipMeshes.build_furnace(_model, Furnace.RING, Furnace.PLATES, Furnace.PLATE_HALF)
			_model.scale = Vector3.ONE * 0.27
		Encounters.Kind.LODESTONE:
			ShipMeshes.build_lodestone(_model, Lodestone.CORE_RADIUS)
			for i in 5:
				var turn := TAU * float(i) / 5.0
				var holder := Node3D.new()
				holder.position = Vector3(cos(turn), 0.0, sin(turn)) * 3.6
				_model.add_child(holder)
				ShipMeshes.build_rock(holder, 0.85)
			_model.scale = Vector3.ONE * 0.26
		Encounters.Kind.WYRM:
			for i in 5:
				var part := Node3D.new()
				var t := 0.95 * float(i)
				part.position = Vector3(1.5 * cos(t) - 0.2, 0.0, 1.5 * sin(t) - 0.6) * 1.9
				part.rotation.y = -t
				_model.add_child(part)
				if i == 0:
					ShipMeshes.build_wyrm_head(part)
				else:
					ShipMeshes.build_wyrm_car(part, i == 4)
			_model.scale = Vector3.ONE * 0.26
		Encounters.Kind.STORM:
			# A lightning bolt lying in the view plane.
			_bar(Vector3(0.2, 0.2, 0.9), Vector3(0.1, 0, -0.38), -34.0, color)
			_bar(Vector3(0.62, 0.2, 0.18), Vector3(0.02, 0, 0.0), 0.0, color)
			_bar(Vector3(0.2, 0.2, 0.94), Vector3(-0.05, 0, 0.4), -32.0, color)
		Encounters.Kind.REPAIR:
			_bar(Vector3(0.35, 0.3, 1.2), Vector3.ZERO, 0.0, color)
			_bar(Vector3(1.2, 0.3, 0.35), Vector3.ZERO, 0.0, color)
		Encounters.Kind.SHOP:
			for i in 3:
				var coin := MeshInstance3D.new()
				var cm := CylinderMesh.new()
				cm.top_radius = 0.48
				cm.bottom_radius = 0.48
				cm.height = 0.16
				cm.radial_segments = 16
				coin.mesh = cm
				coin.position = Vector3(-0.28 + 0.28 * i, 0.22 * i - 0.2, 0.22 - 0.22 * i)
				coin.material_override = ShipMeshes.make_glow_material(color, 0.9 + 0.3 * i)
				_model.add_child(coin)
		_:
			var q := Label3D.new()
			q.text = "?"
			q.font_size = 128
			q.pixel_size = 0.0125
			q.outline_size = 0
			q.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			q.modulate = color.lerp(Color.WHITE, 0.4)
			_model.add_child(q)


func _bar(size: Vector3, pos: Vector3, yaw_deg: float, color: Color) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.rotation_degrees.y = yaw_deg
	mi.material_override = ShipMeshes.make_glow_material(color, 1.6)
	_model.add_child(mi)


func is_ready() -> bool:
	return not _gone and _age > delay + 0.4


func _process(delta: float) -> void:
	_age += delta
	if _gone:
		return
	var t := clampf((_age - delay) / 0.4, 0.0, 1.0)
	# Pops in with a little overshoot, then bobs. The focused one swells and brightens.
	var grow := t * (1.0 + 0.7 * sin(t * PI))
	var want := grow * (1.25 if focused else 1.0)
	_body.scale = Vector3.ONE * maxf(lerpf(_body.scale.x, want, minf(delta * 14.0, 1.0)), 0.01)
	_body.position.y = 0.3 + sin(_age * 2.2) * 0.12
	var kind: int = offer.kind
	if kind in [Encounters.Kind.STORM, Encounters.Kind.REPAIR, Encounters.Kind.SHOP, Encounters.Kind.EVENT]:
		_model.rotation.y = sin(_age * 1.6) * 0.35   # symbols sway so they stay readable
	else:
		_model.rotation.y = _age * 0.9
	if _elite_ring != null:
		_elite_ring.rotation = Vector3(_age * 1.9, 0.0, _age * 1.3)
	_shell_mat.set_shader_parameter("power", 1.7 if focused else 0.9 + 0.15 * sin(_age * 3.0))
	for l: Label3D in [_title, _sub]:
		if l != null:
			l.modulate.a = t * (1.0 if focused else 0.75)
			l.outline_modulate.a = l.modulate.a * 0.85


## True on the physics tick a dash carries the player into the orb. Standing on it or
## dashing out of it does not count.
func dashed_through(player: Player) -> bool:
	var at := player.global_position
	var from := at if _prev_player == Vector3.INF else _prev_player
	_prev_player = at
	var reach := HIT_REACH + player.hull_width * 0.5
	var nearest := Geometry3D.get_closest_point_to_segment(global_position, from, at + player.get_forward() * player.hull_length * 0.5)
	var touching := nearest.distance_to(global_position) < reach
	if not player.is_dashing:
		_outside = not touching
		return false
	return touching and _outside and is_ready()


func pop_chosen() -> void:
	Sound.play(&"orb")
	_gone = true
	var color: Color = Encounters.INFO[offer.kind].color
	Fx.ring(self, global_position, color, 9.0, 0.5)
	Fx.ring(self, global_position, Color.WHITE, 4.5, 0.3)
	Fx.burst(self, global_position, color, 44, 20.0, 0.26)
	Fx.flash(self, global_position, color, 8.0, 18.0, 0.6)
	Game.shake(0.5)
	Game.hitstop(0.07)
	queue_free()


func fade_away() -> void:
	_gone = true
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_body, "scale", Vector3.ONE * 0.01, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	for l: Label3D in [_title, _sub]:
		if l != null:
			tw.tween_property(l, "modulate:a", 0.0, 0.2)
			tw.tween_property(l, "outline_modulate:a", 0.0, 0.2)
	tw.chain().tween_callback(queue_free)
