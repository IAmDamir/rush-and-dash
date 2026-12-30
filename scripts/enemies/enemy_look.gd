class_name EnemyLook
extends EnemyPart
## How an enemy ship shows what happens to it: the special state on its hull, a flash when hit,
## smoke when crippled.

const SMOKE_GAP := 0.22
const FLAME_PER_SPEED := 0.3     ## meters of flame for each m/s
const FLAME_MOST := 5.0

## The special state shown on the ship and around it, see StateLook.
var state: StringName = &""
var hull_material: StandardMaterial3D = null

var _smoke_wait: float = 0.0
var _flame: MeshInstance3D = null

static var _flame_mesh: ArrayMesh = null
static var _flame_mats: Dictionary = {}    ## color -> material


func spawn_in() -> void:
	ship.visual.scale = Vector3.ONE * 0.05
	var tw := ship.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_property(ship.visual, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## A flat wedge of light behind the ship, longer the faster it flies.
func light_engine() -> void:
	if _flame_mesh == null:
		_flame_mesh = ShipMeshes.flame_mesh()
	var tint := ship.hit_color
	if not _flame_mats.has(tint):
		var mat := MeshKit.light(Color(tint * 1.25, 0.5))
		mat.vertex_color_use_as_albedo = true
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_flame_mats[tint] = mat
	_flame = MeshInstance3D.new()
	_flame.mesh = _flame_mesh
	_flame.material_override = _flame_mats[tint]
	_flame.position.y = -0.3
	ship.add_child(_flame)


func _drag_flame() -> void:
	var way := Geo.flat(ship.linear_velocity)
	var speed := way.length()
	_flame.visible = speed > 1.0
	if not _flame.visible:
		return
	_flame.rotation.y = Geo.yaw(way) - ship.rotation.y
	var wide := ship.hit_radius()
	_flame.scale = Vector3(wide * 1.1, 1.0, wide * 0.8 + minf(speed * FLAME_PER_SPEED, FLAME_MOST))


func update() -> void:
	if _flame != null:
		_drag_flame()
	ship.marks.show_brand()
	var now := ship.current_look()
	if now != state:
		state = now
		StateLook.apply(ship.visual, now)


## The color its hull breaks up in.
func wreck_color() -> Color:
	return hull_material.get_meta(&"tint", ship.hit_color) if hull_material != null else ship.hit_color


func smoke(delta: float) -> void:
	_smoke_wait -= delta
	if _smoke_wait <= 0.0:
		_smoke_wait = SMOKE_GAP
		Fx.burst(ship, ship.global_position, Color(1.0, 0.45, 0.15), 3, 3.5, 0.16)


func flash(color: Color = Color.WHITE, energy: float = 3.0) -> void:
	MeshKit.flash(hull_material, ship, color, energy, 0.15, Tween.TWEEN_PROCESS_PHYSICS)


## A burning wreck.
func set_alight() -> void:
	if hull_material == null:
		return
	hull_material.emission = Color(1.0, 0.45, 0.15)
	hull_material.emission_energy_multiplier = 2.0


func fall() -> void:
	var tw := ship.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).set_parallel(true)
	tw.tween_property(ship, "global_position:y", -14.0, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(ship.visual, "rotation:x", randf_range(-1.2, 1.2), 0.9)
	tw.tween_property(ship.visual, "scale", Vector3.ONE * 0.5, 0.9)
	tw.chain().tween_callback(func() -> void:
		Fx.burst(ship, ship.global_position, Color(0.9, 0.9, 1.0), 16, 8.0, 0.3)
		ship.queue_free())
