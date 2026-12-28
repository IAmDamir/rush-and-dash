class_name EnvLighting
extends Node
## Feeds light flashes (Fx.flash) and the player's engine glow into the unshaded
## environment shaders (grid and cloud sea), so explosions light up the world too.

const SLOTS := 9   # 8 flashes + the player's engine glow

var materials: Array[ShaderMaterial] = []
var _pos := PackedVector4Array()
var _col := PackedVector4Array()


func _ready() -> void:
	_pos.resize(SLOTS)
	_col.resize(SLOTS)


func _process(_delta: float) -> void:
	var now := Game.time
	var i := 0
	var keep: Array[Dictionary] = []
	for f in Fx.flashes:
		var age: float = now - float(f.t0)
		if age >= float(f.dur):
			continue
		keep.append(f)
		if i >= SLOTS - 1:
			continue
		var k := 1.0 - age / float(f.dur)
		var c: Color = f.color
		var e: float = float(f.energy) * k * k * 0.12
		var p: Vector3 = f.pos
		_pos[i] = Vector4(p.x, p.y, p.z, float(f.radius))
		_col[i] = Vector4(c.r * e, c.g * e, c.b * e, 1.0)
		i += 1
	Fx.flashes = keep
	while i < SLOTS - 1:
		_pos[i] = Vector4(0, 0, 0, 0)
		_col[i] = Vector4(0, 0, 0, 0)
		i += 1
	# Last slot: a soft glow that follows the player and brightens while dashing.
	var player := Game.player as Player
	if is_instance_valid(player) and not player.is_dead:
		var p := player.get_global_transform_interpolated().origin
		var e := 0.22 if player.is_dashing else 0.08
		_pos[SLOTS - 1] = Vector4(p.x, p.y, p.z, 5.0)
		_col[SLOTS - 1] = Vector4(0.4 * e, 0.8 * e, 1.0 * e, 1.0)
	else:
		_pos[SLOTS - 1] = Vector4(0, 0, 0, 0)
		_col[SLOTS - 1] = Vector4(0, 0, 0, 0)
	for m in materials:
		m.set_shader_parameter("flash_pos", _pos)
		m.set_shader_parameter("flash_col", _col)
