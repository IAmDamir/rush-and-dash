class_name MeshKit
extends RefCounted
## Small building blocks for everything drawn from code: materials, simple shapes, a hull flash.


# --- Materials ------------------------------------------------------------------------------

const PANELS: Texture2D = preload("res://textures/panels.png")
const STONE: Texture2D = preload("res://textures/stone.png")
const PANEL_SCALE := 0.34     ## repeats per meter


## Lit, for hulls, with armor panels drawn on. Emission is on from the start, at zero, so that the
## first hit does not have to compile another shader.
static func solid(color: Color, emission: Color = Color.BLACK, emission_energy: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.55
	mat.metallic = 0.25
	mat.albedo_texture = PANELS
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE * PANEL_SCALE
	mat.emission_enabled = true
	mat.emission = emission
	mat.emission_energy_multiplier = emission_energy
	return mat


## Lit, for rocks.
static func stone(color: Color) -> StandardMaterial3D:
	var mat := solid(color)
	mat.albedo_texture = STONE
	return mat


## Opaque and glowing, for lamps on a hull.
static func glow(color: Color, energy: float = 2.5) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color * energy
	return mat


## See-through and glowing, for rings, lanes, beams and flames.
static func light(color: Color, additive: bool = false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = color
	return mat


## Lights up a hull material, then lets it fade.
static func flash(mat: StandardMaterial3D, on: Node, color: Color, energy: float, duration: float,
		process: Tween.TweenProcessMode = Tween.TWEEN_PROCESS_IDLE) -> void:
	if mat == null:
		return
	mat.emission = color
	mat.emission_energy_multiplier = energy
	on.create_tween().set_process_mode(process).tween_property(mat, "emission_energy_multiplier", 0.0, duration)


# --- Shapes ---------------------------------------------------------------------------------

## A flat ring on the floor plane. `radius` is its outer edge.
static func ring(radius: float, width: float, mat: Material, sides: int = 32, height_scale: float = 1.0) -> MeshInstance3D:
	var torus := TorusMesh.new()
	torus.inner_radius = radius - width
	torus.outer_radius = radius
	torus.rings = sides
	torus.ring_segments = 4
	var mi := _part(torus, Vector3.ZERO, mat)
	mi.scale.y = height_scale
	return mi


## A flat rectangle on the floor plane.
static func floor_plane(size: Vector2, mat: Material) -> MeshInstance3D:
	var plane := PlaneMesh.new()
	plane.size = size
	return _part(plane, Vector3.ZERO, mat)


static func cylinder(parent: Node3D, top: float, bottom: float, height: float, pos: Vector3, mat: Material, sides: int = 12) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = top
	cm.bottom_radius = bottom
	cm.height = height
	cm.radial_segments = sides
	return _put(parent, _part(cm, pos, mat))


static func box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	return _put(parent, _part(bm, pos, mat))


static func ball(parent: Node3D, radius: float, pos: Vector3, mat: Material, sides: int = 14) -> MeshInstance3D:
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = sides
	sm.rings = sides / 2
	return _put(parent, _part(sm, pos, mat))


static func _part(mesh: Mesh, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	return mi


static func _put(parent: Node3D, mi: MeshInstance3D) -> MeshInstance3D:
	parent.add_child(mi)
	return mi
