class_name PlayerLook
extends PlayerPart
## How the ship looks and sounds: engine, wake, the cone on the prow while the dash is at full
## strength, the gauge around the ship, and the special state it is in.

const FULL_COLOR := Color(0.55, 1.0, 1.0)
const BOW: Shader = preload("res://shaders/bow_shock.gdshader")
const STRETCH := Vector3(0.74, 1.0, 1.42)     ## the ship in the first moment of a dash

## The special state shown on the ship and around it, see StateLook.
var state: StringName = &""
var gauge: ShipGauge

var _colors: Dictionary = Hangar.SHIPS[Hangar.CORE]   ## engine and dash, see Hangar
var _model: Node3D                    ## the hull alone, without what upgrades add
var _cars: Array[Node3D] = []         ## what the Wyrm pulls behind it
var _core: MeshInstance3D             ## what glows on the Furnace: hotter with every perfect hit
var _core_mat: StandardMaterial3D

var _hull: MeshInstance3D
var _hull_material: StandardMaterial3D
var _engine: CPUParticles3D
var _engine_light: OmniLight3D
var _trail: DashTrail
var _bow_shock: MeshInstance3D
var _bow_shock_mat: ShaderMaterial
var _shape_tween: Tween
var _dash_from: Vector3 = Vector3.ZERO
var _iron: MeshInstance3D             ## Iron Prow, seen on the nose
var _iron_mat: StandardMaterial3D
var _was_full: bool = false
var _ghost_wait: float = 0.0          ## until the next afterimage
var _seen: Dictionary = {}            ## state -> when it last showed, so a blink is not a new state


func build() -> void:
	_build_engine()
	_trail = DashTrail.new()
	_trail.ship = player
	_trail.hull_length = player.hull_length
	_trail.weak = player.strength.weakest
	player.add_child(_trail)
	_build_bow_shock()
	_iron_mat = MeshKit.solid(Color(0.62, 0.7, 0.66), PlayerHull.COLOR, 0.25)
	_iron = MeshKit.cylinder(player.visual, 0.0, 0.62, 1.0, Vector3(0.0, 0.1, -player.hull_length * 0.44), _iron_mat, 4)
	_iron.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	_iron.visible = false
	gauge = ShipGauge.new()
	gauge.player = player
	player.add_child(gauge)
	wear(Hangar.CORE)


## The hull, the engine and the trace of a dash of another ship.
func wear(id: StringName) -> void:
	if _model != null:
		_model.queue_free()
	_model = Node3D.new()
	player.visual.add_child(_model)
	_hull = PlayerShipMeshes.build(_model, id, player.hull_length, player.hull_width, player.hull_height)
	_hull_material = _hull.material_override
	_colors = Hangar.info(id)
	_engine_light.light_color = _colors.engine
	_engine.color_ramp = _flame_colors(_colors.engine)
	_trail.paint(_colors.deep, _colors.hot)
	_cars.clear()
	for i in PlayerShipMeshes.TAIL:
		var car := _model.get_node_or_null("Car%d" % i) as Node3D
		if car != null:
			car.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			car.top_level = true
			car.global_transform = player.global_transform.translated_local(Vector3(0.0, 0.0, PlayerShipMeshes.TAIL_START + PlayerShipMeshes.TAIL_GAP * i))
			_cars.append(car)
	_core = null
	if id == &"furnace":
		_core_mat = MeshKit.glow(_colors.engine, 1.0)
		_core = MeshKit.ball(_model, 0.46, Vector3(0.0, player.hull_height * 0.95, player.hull_length * 0.13), _core_mat, 12)
	StateLook.apply(player.visual, state)


## The Wyrm's cars run after the ship like a train.
func _process(_delta: float) -> void:
	if _cars.is_empty():
		return
	var ship := player.get_global_transform_interpolated()
	var ahead := ship.translated_local(Vector3(0.0, 0.0, 1.3)).origin
	for i in _cars.size():
		var car := _cars[i]
		var gap := 0.68 if i == 0 else PlayerShipMeshes.TAIL_GAP
		var back := Geo.to(ahead, car.global_position)
		back = back.normalized() if back.length() > 0.01 else ship.basis.z
		var at := ahead + back * gap
		car.global_transform = Transform3D(Basis(Vector3.UP, Geo.yaw(-back)), at)
		ahead = at


## The gauge shows itself again as soon as the ship flies.
func show_gauge(on: bool) -> void:
	gauge.visible = on


func update() -> void:
	_iron.visible = player.has_upgrade(&"iron_prow") > 0
	_update_engine()
	_update_state()
	if _core != null:
		var heat := clampf(float(player.backdraft.heat) / Backdraft.NEED, 0.0, 1.0)
		_core_mat.albedo_color = _colors.engine * (0.7 + 2.0 * heat)
		_core.scale = Vector3.ONE * (0.85 + 0.35 * heat)


# --- The dash -------------------------------------------------------------------------------

func dash_started(tip: Vector3) -> void:
	_was_full = false
	_ghost_wait = 0.0
	_trail.core = player.strength.core_half
	_trail.begin_leg()
	_trail.add_point(tip, player.dash.direction, player.strength.weakest)
	Sound.play(&"dash")
	Game.shake(0.16)
	Game.kick(-0.7)
	# The blast it leaps off from.
	var at := player.global_position
	var back := -player.dash.direction
	_dash_from = at
	Fx.sparks(player, at + back * player.hull_length * 0.4, back, _colors.hot, 22, 24.0, 32.0)
	Fx.flash(player, at, _colors.hot, 4.5, 9.0, 0.25)
	Fx.warp(at, 5.0, 1.3, 0.35)
	_leap_off(at)
	if player.dash.is_blink:
		player.visual.visible = false
	else:
		_reshape(STRETCH, 0.34)


## Every ship leaves in its own way.
func _leap_off(at: Vector3) -> void:
	match player.ship:
		&"mirror":   # its reflections stay behind on both sides
			for side: float in [-1.0, 1.0]:
				var ghost := _hull.global_transform
				ghost.origin += Geo.right_of(player.dash.direction) * side * 1.7
				leave_ghost(ghost, _colors.hot, 0.4)
		&"furnace":   # a puff of embers from both stacks
			for side: float in [-1.0, 1.0]:
				Fx.burst(player, at + Geo.right_of(player.dash.direction) * side * 0.9, _colors.engine, 12, 8.0, 0.2)
		&"wyrm":   # scales come off along its back
			for car in _cars:
				Fx.burst(player, car.global_position, _colors.hot, 5, 7.0, 0.16)


## Pulls the ship out of shape, then lets it spring back.
func _reshape(to: Vector3, duration: float) -> void:
	if _shape_tween != null:
		_shape_tween.kill()
	player.visual.scale = to
	_shape_tween = player.create_tween()
	_shape_tween.tween_property(player.visual, "scale", Vector3.ONE, duration).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func dash_ended() -> void:
	_trail.finish()
	_set_bow_shock(0.0)
	if player.is_dead:
		return
	if player.dash.is_blink:
		_arrive()
	else:
		Fx.sparks(player, player.dash.tip(), player.dash.direction, _colors.hot, 8, 13.0, 40.0, 0.7)


## Back from a blink: one cut of light along the whole way, and the ship bursts out of its end.
func _arrive() -> void:
	var at := player.global_position
	var way := Geo.to(_dash_from, at)
	player.visual.visible = true
	_reshape(STRETCH, 0.3)
	Fx.slash(player, _dash_from + way * 0.5, player.dash.direction, FULL_COLOR, way.length() + 9.0, 2.2, 0.26)
	Fx.ring(player, at, FULL_COLOR, 4.4, 0.32)
	Fx.sparks(player, at, player.dash.direction, FULL_COLOR, 18, 22.0, 38.0)
	Fx.flash(player, at, Color(0.5, 0.95, 1.0), 5.0, 10.0, 0.3)
	Fx.warp(at, 6.0, 1.4, 0.35)
	flash_hull(Color(0.6, 1.0, 1.0))


## At full strength the air ahead burns: sparks peel off both sides of the prow.
func dash_sparks(delta: float) -> void:
	_ghost_wait -= delta
	if _ghost_wait > 0.0 or player.dash.is_blink or player.dash.tip_strength() < 0.99:
		return
	_ghost_wait = 0.035
	var dir := player.dash.direction
	for side: float in [-1.0, 1.0]:
		var out := (Geo.right_of(dir) * side - dir * 0.7).normalized()
		Fx.sparks(player, player.dash.tip() + Geo.right_of(dir) * side * 0.5, out, FULL_COLOR, 3, 15.0, 16.0, 0.8)


func hull_transform() -> Transform3D:
	return _hull.global_transform


## A copy of the ship that fades away.
func leave_ghost(at: Transform3D, color: Color, duration: float) -> void:
	Fx.afterimage(player, _hull.mesh, at, color, duration)


func _afterimage(color: Color, duration: float) -> void:
	Fx.afterimage(player, _hull.mesh, _hull.global_transform, color, duration)


## Follows the strength of the dash: the wake, the cone on the prow, and a pop when the prow
## enters and leaves the full-strength zone.
func show_dash() -> void:
	var strength := player.dash.tip_strength()
	var tip := player.dash.tip()
	_trail.add_point(tip, player.dash.direction, strength)
	_set_bow_shock(clampf((strength - 0.8) / 0.2, 0.0, 1.0))
	var full := strength >= 0.99
	if full and not _was_full:
		Fx.flash(player, tip, Color(0.5, 0.95, 1.0), 4.0, 8.0, 0.22)
		Fx.warp(tip, 4.0, 1.2, 0.3)
		Game.shake(0.1)
	_was_full = full


## The dash cuts into the hull of a huge ship.
func cut_hull() -> void:
	Fx.burst(player, player.global_position, Color(1.0, 0.8, 0.5), 14, 12.0, 0.14)
	Sound.play(&"crash")
	Game.shake(0.2)


## A weak hit looks duller and smaller, so the difference is felt.
func dash_hit(at: Vector3, damage: float, full: bool, bonus: float, killed: bool) -> void:
	if full:
		Sound.play(&"perfect", at)
		Fx.number(player, at, damage, Color(1.0, 0.85, 0.3) if bonus > 1.0 else Color(0.75, 1.0, 1.0), true)
		var dir := player.dash.direction
		# The cut goes right through, and what it cut loose flies on ahead.
		Fx.slash(player, at + dir * 1.5, dir, FULL_COLOR, 15.0 if killed else 10.0, 1.7 if killed else 1.2, 0.3)
		if killed:
			var tilt := deg_to_rad(randf_range(48.0, 72.0)) * (1.0 if randf() < 0.5 else -1.0)
			Fx.slash(player, at, dir.rotated(Vector3.UP, tilt), Color(1.0, 0.85, 0.5), 8.0, 0.9, 0.24)
			Game.kick(1.2)
		Fx.sparks(player, at, dir, FULL_COLOR, 26 if killed else 16, 34.0, 26.0, 1.3)
		if killed:
			Fx.ring(player, at, Color(0.5, 0.95, 1.0), 6.5, 0.36)
		Fx.flash(player, at, Color(0.55, 0.9, 1.0), 7.0, 11.0, 0.28)
		Fx.warp(at, 7.0 if killed else 5.0, 1.8, 0.4)
		Game.kick(0.6)
		Game.hitstop(0.1 if killed else 0.07)
		Game.shake(0.55 if killed else 0.4)
	else:
		Sound.play(&"hit", at)
		Fx.number(player, at, damage, Color(0.6, 0.68, 0.8), false)
		Fx.sparks(player, at, player.dash.direction, Color(0.45, 0.55, 0.75), 7, 14.0, 45.0, 0.7)
		Fx.flash(player, at, Color(0.4, 0.55, 0.9), 2.0, 5.0, 0.15)
		Game.hitstop(0.04 if killed else 0.025)
		Game.shake(0.3 if killed else 0.15)


# --- Thrusters and hull ---------------------------------------------------------------------

func thrust_started() -> void:
	Sound.play(&"thrust")
	_ghost_wait = 0.0
	Game.shake(0.06)
	Fx.burst(player, player.global_position - player.thrusters.direction * 1.2, Color(0.7, 0.9, 1.0), 10, 8.0, 0.12)


func thrust_afterimage(delta: float) -> void:
	_ghost_wait -= delta
	if _ghost_wait <= 0.0:
		_ghost_wait = 0.04
		_afterimage(Color(0.8, 0.9, 1.0), 0.15)


func hurt(at: Vector3, amount: float) -> void:
	Fx.number(player, at, amount, Color(1.0, 0.4, 0.3))
	struck(at)


func struck(at: Vector3) -> void:
	Sound.play(&"hurt")
	Fx.burst(player, at, Color(1.0, 0.5, 0.3), 10, 9.0, 0.14)
	Fx.flash(player, at, Color(1.0, 0.3, 0.2), 3.0, 7.0, 0.25)
	Game.shake(0.35)
	Game.hitstop(0.04)
	flash_hull(Color(1.0, 0.3, 0.2))


## A shot glanced off the Iron Prow.
func prow_blocked() -> void:
	var tip := player.global_position + player.get_forward() * player.hull_length * 0.5
	Sound.play(&"deflect", tip)
	Fx.burst(player, tip, PlayerHull.COLOR, 10, 10.0, 0.12)
	Fx.flash(player, tip, PlayerHull.COLOR, 3.0, 6.0, 0.2)
	MeshKit.flash(_iron_mat, player, PlayerHull.COLOR, 3.0, 0.25)


func flash_hull(color: Color) -> void:
	MeshKit.flash(_hull_material, player, color, 2.5, 0.25)


func blow_up() -> void:
	Sound.play(&"explosion")
	dash_ended()
	Fx.burst(player, player.global_position, Color(0.6, 0.9, 1.0), 40, 18.0, 0.3)
	Fx.burst(player, player.global_position, Color(1.0, 0.6, 0.3), 30, 12.0, 0.25)
	Fx.ring(player, player.global_position, Color(1.0, 0.7, 0.4), 7.0, 0.5)
	Fx.flash(player, player.global_position, Color(1.0, 0.6, 0.35), 5.0, 14.0, 0.6)
	Game.shake(0.9)
	Game.slowmo(0.6)
	player.visual.visible = false
	_engine.emitting = false


# --- Special states -------------------------------------------------------------------------

## A low tone at the moment an effect has only a second left.
static func warn_ending(left: float, delta: float) -> void:
	if left > AbilityStates.ENDING and left - delta <= AbilityStates.ENDING:
		Sound.play(&"ready", null, -6.0, 0.7)


## The one special state the ship shows right now. What endangers the player comes first.
func _current_state() -> StringName:
	if player.is_tethered():
		return &"hooked"
	if player.weapons.bolt_left > 0.0:
		return _blink(&"charged", player.weapons.bolt_left, AbilityStates.ENDING)
	if player.is_dashing and player.dash.is_drawn:
		return &"drawn"
	if player.full_draw.is_braking() and not player.full_draw.is_spent():
		return &"drawn" if player.full_draw.is_on_beat() else &"drawing"
	if player.run_up.is_ready():
		return &"run_up"
	if player.dash_row.is_on():
		return &"dash_row"
	if player.backdraft.is_ready():
		return &"backdraft"
	if Game.is_focused():
		return _blink(&"timeless", Game.focus_left(), AbilityStates.ENDING_SHORT)
	if player.hull.health <= player.hull.max_health * 0.25:
		return &"failing"
	if player.leak.left > 0.0:
		return _blink(&"burning", player.leak.left, AbilityStates.ENDING)
	if player.blood.is_next():
		return &"bloodied"
	if player.reflexes.adrenaline >= 3.0:
		return _blink(&"haste", player.reflexes.adrenaline_left, AbilityStates.ENDING)
	if player.magazine.held > 0:
		return &"loaded"
	return &""


## A state about to end flickers on the hull.
func _blink(id: StringName, left: float, warn: float) -> StringName:
	return &"" if left < warn and fmod(left, 0.16) < 0.07 else id


func _update_state() -> void:
	var now := _current_state()
	var is_new := player.clock - float(_seen.get(now, -9.0)) > 0.3
	_seen[now] = player.clock
	if now == state:
		return
	state = now
	StateLook.apply(player.visual, now)
	_engine_light.light_color = StateLook.tint(now) if now != &"" else _colors.engine
	if now != &"" and is_new:
		# The world feels the change too: a flash on the floor and a ripple.
		var is_slow := now == &"timeless"
		Fx.flash(player, player.global_position, StateLook.tint(now), 2.5, 7.0, 0.3)
		Fx.warp(player.global_position, 14.0 if is_slow else 3.5, 1.4 if is_slow else 0.7, 0.5)


# --- Meshes ---------------------------------------------------------------------------------

func _update_engine() -> void:
	var share := clampf(player.velocity.length() / player.flight.max_speed, 0.0, 1.0)
	var is_slipping := player.thrusters.is_slipping()
	var is_bursting := player.is_dashing or player.is_boosting
	_engine_light.light_energy = 2.5 if player.is_dashing else 1.8 if is_slipping else lerpf(0.4, 0.9, share)
	_engine.emitting = (share > 0.1 or is_bursting) and not player.is_dashing   # there the wake is the flame
	_engine.speed_scale = 1.5 if is_bursting or is_slipping else lerpf(0.6, 1.0, share)


func _build_engine() -> void:
	_engine_light = OmniLight3D.new()
	_engine_light.omni_range = 5.0
	_engine_light.light_energy = 0.6
	_engine_light.position = Vector3(0.0, 0.8, player.hull_length * 0.55)
	player.add_child(_engine_light)
	_engine = CPUParticles3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.7, 0.7)
	_engine.mesh = quad
	var mat := MeshKit.light(Color.WHITE)
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_texture = _soft_dot()
	mat.vertex_color_use_as_albedo = true
	_engine.material_override = mat
	_engine.amount = 40
	_engine.lifetime = 0.35
	_engine.local_coords = false
	_engine.direction = Vector3(0, 0, 1)
	_engine.spread = 12.0
	_engine.gravity = Vector3.ZERO
	_engine.initial_velocity_min = 4.0
	_engine.initial_velocity_max = 7.0
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 1.0))
	curve.add_point(Vector2(1.0, 0.2))
	_engine.scale_amount_curve = curve
	_engine.position = Vector3(0.0, 0.0, player.hull_length * 0.42)
	player.visual.add_child(_engine)


static func _flame_colors(color: Color) -> Gradient:
	var grad := Gradient.new()
	grad.set_color(0, Color(color.lerp(Color.WHITE, 0.5), 0.9))
	grad.set_color(1, Color(color.darkened(0.3), 0.0))
	return grad


## Bright in the middle, gone at the edge.
static func _soft_dot() -> GradientTexture2D:
	var fade := Gradient.new()
	fade.set_color(0, Color.WHITE)
	fade.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	var dot := GradientTexture2D.new()
	dot.gradient = fade
	dot.width = 32
	dot.height = 32
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(0.5, 0.0)
	return dot


## The shock front ahead of the nose, see bow_shock.gdshader.
func _build_bow_shock() -> void:
	const HALF := 2.9
	const AHEAD := 1.3
	const LONG := 7.0
	_bow_shock_mat = ShaderMaterial.new()
	_bow_shock_mat.shader = BOW
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for z: float in [-AHEAD, LONG - AHEAD]:
		for x: float in [-HALF, HALF]:
			im.surface_set_uv(Vector2(x, z + 0.55))
			im.surface_add_vertex(Vector3(x, 0.0, z - player.hull_length * 0.5))
	im.surface_end()
	_bow_shock = MeshInstance3D.new()
	_bow_shock.mesh = im
	_bow_shock.material_override = _bow_shock_mat
	_bow_shock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bow_shock.position.y = 0.35
	_bow_shock.visible = false
	player.visual.add_child(_bow_shock)


func _set_bow_shock(amount: float) -> void:
	_bow_shock.visible = amount > 0.01
	_bow_shock_mat.set_shader_parameter("amount", amount)
