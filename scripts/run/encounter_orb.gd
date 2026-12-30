class_name EncounterOrb
extends Node3D
## A floating orb in the arena that stands for one possible next stop. It shows what the stop pays:
## the sign of a card path, the card a boss leaves behind, or the kind of a stop without a fight.
## The player picks it by dashing through it.

const SHADER: Shader = preload("res://shaders/orb_shell.gdshader")
const RADIUS := 1.25
const HIT_REACH := 1.5   ## how far off the dash line still counts
const SIGN_PIXELS := 128.0


var offer: Dictionary
var delay: float = 0.0        ## seconds before it pops in
var is_below: bool = false    ## of the ship on screen
var focused: bool = false
var _age: float = 0.0
var _gone: bool = false
var _body: Node3D
var _model: Node3D
var _shell_mat: ShaderMaterial
var _title: Label3D
var _sub: Label3D
var _sign: Sprite3D            ## a flat drawing, instead of a model
var _color: Color
var _outside: bool = false    ## the player was clear of the orb before this dash
var _prev_player: Vector3


## The card a boss leaves behind, or nothing if the ship has it already.
func _piece() -> StringName:
	var trophy := Encounters.trophy(offer.kind)
	return &"" if trophy == &"" or (Game.player as Player).has_upgrade(trophy) > 0 else trophy


func _ready() -> void:
	add_to_group("encounter_orbs")
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var inf: Dictionary = Encounters.INFO[offer.kind]
	var reward: int = offer.reward
	var trophy := _piece()
	var pays_rares := trophy == &"" and Encounters.trophy(offer.kind) != &""
	_color = inf.color
	if reward >= 0:
		_color = Upgrades.TYPE_COLORS[reward]
	elif trophy != &"":
		_color = Upgrades.TYPE_COLORS[Upgrades.type_of(trophy)]
	elif pays_rares:
		_color = UiKit.GOLD
	elif Encounters.is_fight(offer.kind):
		_color = Color(0.8, 0.9, 1.0)
	var color := _color
	_body = Node3D.new()
	_body.scale = Vector3.ONE * 0.01
	add_child(_body)

	var shell := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = RADIUS
	sphere.height = RADIUS * 2.0
	sphere.radial_segments = 28
	sphere.rings = 14
	shell.mesh = sphere
	_shell_mat = ShaderMaterial.new()
	_shell_mat.shader = SHADER
	_shell_mat.set_shader_parameter("tint", color)
	shell.material_override = _shell_mat
	_body.add_child(shell)
	_model = Node3D.new()
	_body.add_child(_model)
	_build_model(color)

	_body.add_child(_ring(RADIUS * 1.55, 0.12, color, -0.9))
	var light := OmniLight3D.new()
	light.light_color = color
	light.omni_range = 5.0
	light.light_energy = 1.2
	light.position.y = 1.5
	_body.add_child(light)

	var title: String = inf.name
	var sub := ""
	if reward >= 0:
		title = "%s CARD" % Upgrades.TYPE_NAMES[reward]
		sub = "rare ones more likely" if offer.elite else ""
	elif Encounters.is_fight(offer.kind):
		title = "FIRST CARD"
		sub = "of 3 paths"
	elif offer.has("trial"):
		title = Trials.task(offer.trial, Encounters.sector_of(Game.run.stop + 1))
		sub = "TRIAL"
	elif Encounters.is_boss(offer.kind):
		title = Upgrades.info(trophy).name.to_upper() if trophy != &"" else "2 RARE CARDS" if pays_rares else title
		sub = "BOSS"
	else:
		sub = "NO FIGHT"
	_title = _label(title, 60, color.lerp(Color.WHITE, 0.25), 72.0)
	if sub != "":
		_sub = _label(sub, 42, color.lerp(Color.WHITE, 0.55), 12.0)
	_prev_player = Vector3.INF


func _ring(radius: float, thickness: float, color: Color, y: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = radius - thickness
	torus.outer_radius = radius
	torus.rings = 40
	torus.ring_segments = 5
	mi.mesh = torus
	mi.material_override = MeshKit.glow(color, 0.95)
	mi.position.y = y
	return mi


## Text that floats above the orb on screen (toward the top of the screen = -Z), raised by `lift`
## pixels. An orb below the ship has it underneath, so that it never covers the ship.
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
	l.position = Vector3(0.0, 0.4, 4.3 if is_below else -2.5)
	l.offset.y = lift   # in the label's own plane, so the two lines never collide
	add_child(l)
	return l


func _build_model(color: Color) -> void:
	var trophy := _piece()
	if int(offer.reward) >= 0:
		_put_up_sign(TypeBadge.make(offer.reward, SIGN_PIXELS))
		return
	if trophy != &"":
		_put_up_sign(Icon.upgrade(trophy, SIGN_PIXELS))
		return
	if Encounters.trophy(offer.kind) != &"":
		_put_up_sign(Icon.make(&"rarity", SIGN_PIXELS, UiKit.GOLD))
		return
	match int(offer.kind):
		Encounters.Kind.WEAVER:
			for i in 3:
				var turn := TAU * float(i) / 3.0
				var holder := Node3D.new()
				holder.position = Vector3(sin(turn), 0.0, cos(turn)) * 0.72
				holder.rotation.y = turn
				_model.add_child(holder)
				BossMeshes.build_spindle(holder, 0.95, 0.42, Weaver.HULL_COLOR, Weaver.THREAD)
				_bar(Vector3(1.24, 0.07, 0.07), Vector3(sin(turn + PI / 3.0), 0.0, cos(turn + PI / 3.0)) * 0.36, rad_to_deg(turn + PI / 3.0), color)
		Encounters.Kind.LODESTONE:
			BossMeshes.build_lodestone(_model, Lodestone.CORE_RADIUS)
			for i in 5:
				var turn := TAU * float(i) / 5.0
				var holder := Node3D.new()
				holder.position = Vector3(cos(turn), 0.0, sin(turn)) * 3.6
				_model.add_child(holder)
				ShipMeshes.build_rock(holder, 0.85)
			_model.scale = Vector3.ONE * 0.26
		Encounters.Kind.REPAIR:
			_bar(Vector3(0.35, 0.3, 1.2), Vector3.ZERO, 0.0, color)
			_bar(Vector3(1.2, 0.3, 0.35), Vector3.ZERO, 0.0, color)
		Encounters.Kind.SHOP:
			for i in 3:
				MeshKit.cylinder(_model, 0.48, 0.48, 0.16, Vector3(-0.28 + 0.28 * i, 0.22 * i - 0.2, 0.22 - 0.22 * i), MeshKit.glow(color, 0.9 + 0.3 * i), 16)
		Encounters.Kind.TRIAL:   # a ring to fly through
			var hoop := MeshKit.ring(0.95, 0.16, MeshKit.glow(color, 1.5), 32)
			_model.add_child(hoop)
			ShipMeshes.build_player_ship(_model, 1.0, 0.64, 0.2)
		_:   # the first fight: a hand of three cards
			for i in 3:
				_bar(Vector3(0.62, 0.08, 0.95), Vector3(-0.5 + 0.5 * i, 0.1 * i, 0.12 * absf(i - 1.0)), 18.0 - 18.0 * i,
					Upgrades.TYPE_COLORS[[Upgrades.Type.HULL, Upgrades.Type.DASH, Upgrades.Type.FIRE][i]], 0.7)


## A drawing of the UI, painted once and stood up in the orb.
func _put_up_sign(drawing: Control) -> void:
	var paper := SubViewport.new()
	paper.size = Vector2i(roundi(SIGN_PIXELS), roundi(SIGN_PIXELS)) + Vector2i(16, 16)
	paper.transparent_bg = true
	paper.disable_3d = true
	paper.render_target_update_mode = SubViewport.UPDATE_ONCE
	drawing.position = Vector2(8.0, 8.0)
	paper.add_child(drawing)
	add_child(paper)
	_sign = Sprite3D.new()
	_sign.texture = paper.get_texture()
	_sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_sign.pixel_size = 1.75 / SIGN_PIXELS
	_sign.no_depth_test = true
	_sign.render_priority = 5
	_model.add_child(_sign)


func _bar(size: Vector3, pos: Vector3, yaw_deg: float, color: Color, power: float = 1.6) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.rotation_degrees.y = yaw_deg
	mi.material_override = MeshKit.glow(color, power)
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
	if kind in Encounters.FIGHTS or kind in [Encounters.Kind.REPAIR, Encounters.Kind.SHOP, Encounters.Kind.TRIAL]:
		_model.rotation.y = sin(_age * 1.6) * 0.35   # symbols sway so they stay readable
	else:
		_model.rotation.y = _age * 0.9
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
	var color := _color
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
