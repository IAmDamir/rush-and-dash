class_name DashPreview
extends MeshInstance3D
## Ground strip under the player that shows where the next dash goes and where it
## hits at full strength (bright core with chevrons). Child of the player.

const SHADER: Shader = preload("res://shaders/dash_preview.gdshader")

var player: Player
var _mat: ShaderMaterial
var _plane: PlaneMesh
var _visibility: float = 0.0


func _ready() -> void:
	_plane = PlaneMesh.new()
	mesh = _plane
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_refresh_shape()


func _process(delta: float) -> void:
	if not is_instance_valid(player):
		return
	var show := not player.is_dead and not player.is_dashing and player.dash_energy >= 1.0
	_visibility = move_toward(_visibility, 1.0 if show else 0.0, delta * (6.0 if show else 12.0))
	visible = _visibility > 0.01
	if visible:
		_refresh_shape()
		_mat.set_shader_parameter("visibility", _visibility)


## Matches the strip to the dash the player would do right now (length, sweet zone, width).
func _refresh_shape() -> void:
	if not is_instance_valid(player):
		return
	var length := player.predicted_dash_length()
	var half_w := player.hull_width * 0.5 + player.dash_side_reach
	_plane.size = Vector2(half_w * 2.0, length)
	position = Vector3(0.0, -0.45, -player.hull_length * 0.5 - length * 0.5)
	_mat.set_shader_parameter("half_length", length * 0.5)
	_mat.set_shader_parameter("half_width", half_w)
	_mat.set_shader_parameter("ramp_end", player.dash_ramp_end)
	_mat.set_shader_parameter("fade_start", player.dash_fade_start)
	_mat.set_shader_parameter("min_strength", player.dash_min_strength)
	_mat.set_shader_parameter("core_half", player.dash_core_half)
	_mat.set_shader_parameter("side_strength", player.dash_side_strength)
