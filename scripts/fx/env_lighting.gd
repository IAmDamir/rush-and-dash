class_name EnvLighting
extends Node
## Lets what happens in the arena reach the world around it. Feeds the unshaded ground and
## sky with light (Fx.flash, ships in a special state, the player's own glow), with warps
## (Fx.warp), which bend the ground and push the clouds, and with the marks of the traps.

const FLASHES := 8
const STATES := 4     ## ships and shots that light the floor while they glow
const SLOTS := FLASHES + STATES + 1   ## one more for the player
const WARPS := 5      ## 4 from Fx.warp and one for the player
const MARKS := 8

var materials: Array[ShaderMaterial] = []
var _pos := PackedVector4Array()
var _col := PackedVector4Array()
var _warp := PackedVector4Array()
var _mark_pos := PackedVector4Array()
var _mark_dir := PackedVector4Array()
var _marks: int = 0
var _lights: int = 0    ## slots in use this frame, so the shaders skip the empty ones
var _bends: int = 0


func _ready() -> void:
	_pos.resize(SLOTS)
	_col.resize(SLOTS)
	_warp.resize(WARPS)
	_mark_pos.resize(MARKS)
	_mark_dir.resize(MARKS)


func _process(_delta: float) -> void:
	_lights = 0
	_bends = 0
	_add_flashes()
	_add_states()
	_add_warps()
	_add_player()
	_add_marks()
	for m in materials:
		m.set_shader_parameter("flash_pos", _pos)
		m.set_shader_parameter("flash_col", _col)
		m.set_shader_parameter("warp", _warp)
		m.set_shader_parameter("mark_pos", _mark_pos)
		m.set_shader_parameter("mark_dir", _mark_dir)
		m.set_shader_parameter("mark_count", _marks)
		m.set_shader_parameter("light_count", _lights)
		m.set_shader_parameter("warp_count", _bends)


func _light(at: Vector3, radius: float, color: Color, energy: float) -> void:
	_pos[_lights] = Vector4(at.x, at.y, at.z, radius)
	_col[_lights] = Vector4(color.r * energy, color.g * energy, color.b * energy, 1.0)
	_lights += 1


func _bend(at: Vector3, radius: float, strength: float) -> void:
	_warp[_bends] = Vector4(at.x, at.z, radius, strength)
	_bends += 1


func _add_flashes() -> void:
	var now := Game.time
	var keep: Array[Dictionary] = []
	for f in Fx.flashes:
		var age: float = now - float(f.t0)
		if age >= float(f.dur):
			continue
		keep.append(f)
		if _lights >= FLASHES:
			continue
		var k := 1.0 - age / float(f.dur)
		_light(f.pos, float(f.radius), f.color, float(f.energy) * k * k * 0.12)
	Fx.flashes = keep


## The brightest few of: ships in a special state, kicked mines, the player's shots and drones.
func _add_states() -> void:
	var player := Game.player as Player
	if not is_instance_valid(player):
		return
	var lit: Array[Dictionary] = []
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy   # wrecks glow too
		if e != null and StateLook.floor_light(e.look.state) > 0.0:
			lit.append({"node": e, "radius": 3.2 + e.hit_radius(), "color": StateLook.light_color(e.look.state),
				"energy": StateLook.floor_light(e.look.state)})
	for n in get_tree().get_nodes_in_group("glows"):
		var g: Dictionary = n.call("glow")
		if not g.is_empty():
			g["node"] = n
			lit.append(g)
	if lit.size() > STATES:
		var at := player.global_position
		for l in lit:
			l["rank"] = float(l.energy) / (6.0 + (l.node as Node3D).global_position.distance_to(at))
		lit.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.rank) > float(b.rank))
	for i in mini(lit.size(), STATES):
		var flicker := 0.85 + 0.15 * sin(Game.time * 11.0 + float(i) * 2.0)
		_light((lit[i].node as Node3D).get_global_transform_interpolated().origin,
			float(lit[i].radius), lit[i].color, float(lit[i].energy) * flicker * 1.5)


func _add_warps() -> void:
	var keep: Array[Dictionary] = []
	for w in Fx.warps:
		var k: float = (Game.time - float(w.t0)) / float(w.dur)
		if k >= 1.0:
			continue
		keep.append(w)
		if _bends >= WARPS - 1:
			continue
		var at: Vector3 = w.pos
		var s: float = w.strength
		if s > 0.0:   # a wave that runs outward
			_bend(at, lerpf(0.5, float(w.radius), 1.0 - (1.0 - k) * (1.0 - k)), s * (1.0 - k))
		else:         # a steady pull that eases in and out
			_bend(at, float(w.radius), s * minf(minf(k * 8.0, (1.0 - k) * 4.0), 1.0))
	Fx.warps = keep


## A soft glow that follows the player, in the color of the ship's state, and the dent the
## ship makes in the floor: a bow wave while it dashes, a pull while it is hooked.
func _add_player() -> void:
	var player := Game.player as Player
	if not is_instance_valid(player) or player.is_dead:
		return
	var p := player.get_global_transform_interpolated().origin
	var color := Color(0.4, 0.8, 1.0)
	var energy := 0.22 if player.is_dashing else 0.08
	var radius := 5.0
	var look := player.look.state
	if StateLook.floor_light(look) > 0.0:
		color = StateLook.tint(look)
		energy = maxf(energy, StateLook.floor_light(look) * (0.85 + 0.15 * sin(Game.time * 9.0)))
		radius = 14.0 if look == &"timeless" else 6.0
	_light(p, radius, color, energy)
	if player.is_dashing:
		_bend(p, 2.6, 1.3)
	elif player.is_tethered():
		_bend(p, 5.0, -0.8)
	elif player.is_boosting:
		_bend(p, 2.2, 0.7)


func _add_marks() -> void:
	_marks = 0
	for m: GroundMark in get_tree().get_nodes_in_group(GroundMark.GROUP):
		if _marks >= MARKS:
			return
		var at := m.global_position
		_mark_pos[_marks] = Vector4(at.x, at.z, m.radius, float(m.kind))
		_mark_dir[_marks] = Vector4(m.dir.x, m.dir.z, m.amount, m.heat)
		_marks += 1
