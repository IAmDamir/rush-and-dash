class_name ShipPreview
extends SubViewportContainer
## A ship of the Hangar that turns slowly, for menus.

var id: StringName = Hangar.CORE
var _model: Node3D


static func make(ship: StringName, side: Vector2) -> ShipPreview:
	var p := ShipPreview.new()
	p.id = ship
	p.custom_minimum_size = side
	p.stretch = true
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _ready() -> void:
	var view := SubViewport.new()
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X
	view.handle_input_locally = false
	view.gui_disable_input = true
	add_child(view)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.62, 0.7, 0.9)
	env.environment.ambient_light_energy = 0.7
	view.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55.0, 35.0, 0.0)
	sun.light_energy = 1.2
	view.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 27.0
	view.add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 7.6, 6.6), Vector3(0.0, 0.0, 0.1))
	_model = Node3D.new()
	_model.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_model.rotation.y = 0.6
	view.add_child(_model)
	PlayerShipMeshes.build(_model, id)


func _process(delta: float) -> void:
	_model.rotate_y(0.7 * delta / maxf(Engine.time_scale, 0.01))
