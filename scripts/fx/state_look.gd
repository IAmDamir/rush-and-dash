class_name StateLook
extends RefCounted
## How special states look, in one place. A state shows on the ship itself (a glow laid over
## its hull) and on the world around it (EnvLighting colors the floor and the clouds below).
## Ships name their state with state_look(); this file turns the name into a picture.

const OVERLAY: Shader = preload("res://shaders/state_overlay.gdshader")

## The one color that means "dash into it". Whatever shows it takes a dash at full strength from
## any distance. Nothing else in the game may use this blue.
const DASH_BLUE := Color(0.25, 0.8, 1.0)

## tint, base, rim, pulse, bands: see state_overlay.gdshader. floor: light on the world.
const LOOKS := {
	# --- Dash into it: faint while it waits, bright while a dash started now would reach it. A boss
	# shines steadily while its attack can be broken, and pulses once you are in the right place.
	&"dashable": {"tint": DASH_BLUE, "base": 0.05, "rim": 0.75, "pulse": 0.0, "bands": 0.0, "floor": 0.1},
	&"dash_ready": {"tint": DASH_BLUE, "base": 0.26, "rim": 1.0, "pulse": 0.0, "bands": 0.0, "floor": 0.5},
	&"dash_now": {"tint": DASH_BLUE, "base": 0.36, "rim": 1.0, "pulse": 11.0, "bands": 0.25, "floor": 0.42},
	# --- Enemy ships
	&"crippled": {"tint": Color(1.0, 0.3, 0.08), "base": 0.22, "rim": 0.5, "pulse": 17.0, "bands": 0.0, "floor": 0.16},
	&"armed": {"tint": Color(1.0, 0.45, 0.9), "base": 0.6, "rim": 0.8, "pulse": 24.0, "bands": 0.0, "floor": 0.3},
	&"stunned": {"tint": Color(1.0, 0.95, 0.45), "base": 0.4, "rim": 1.0, "pulse": 32.0, "bands": 1.0, "floor": 0.3},
	&"pulled": {"tint": Color(0.7, 0.4, 1.0), "base": 0.25, "rim": 0.9, "pulse": 6.0, "bands": 0.4, "floor": 0.0},
	&"burning": {"tint": Color(1.0, 0.5, 0.12), "base": 0.35, "rim": 0.6, "pulse": 21.0, "bands": 0.5, "floor": 0.2},
	&"doomed": {"tint": Color(1.0, 0.82, 0.5), "base": 0.55, "rim": 1.0, "pulse": 30.0, "bands": 0.5, "floor": 0.4},
	&"wounded": {"tint": Color(1.0, 0.3, 0.5), "base": 0.2, "rim": 0.8, "pulse": 5.0, "bands": 0.8, "floor": 0.14},
	&"held": {"tint": Color(0.8, 0.55, 1.0), "base": 0.6, "rim": 1.0, "pulse": 0.0, "bands": 1.0, "floor": 0.4},
	&"haunted": {"tint": Color(0.88, 0.84, 1.0), "base": 0.3, "rim": 1.0, "pulse": 14.0, "bands": 0.8, "floor": 0.24},
	&"covered": {"tint": Color(0.65, 0.42, 1.0), "base": 0.16, "rim": 0.7, "pulse": 0.0, "bands": 0.3, "floor": 0.0},
	&"shielded": {"tint": Color(0.72, 0.52, 1.0), "base": 0.3, "rim": 1.0, "pulse": 0.0, "bands": 0.5, "floor": 0.18},
	&"thrown": {"tint": Color(1.0, 0.85, 0.45), "base": 0.25, "rim": 0.5, "pulse": 0.0, "bands": 0.0, "floor": 0.12},
	&"enraged": {"tint": Color(1.0, 0.16, 0.12), "base": 0.2, "rim": 0.9, "pulse": 12.0, "bands": 0.0, "floor": 0.14},
	&"stoked": {"tint": Color(1.0, 0.4, 0.1), "base": 0.18, "rim": 0.8, "pulse": 16.0, "bands": 0.4, "floor": 0.3},
	&"overheated": {"tint": Color(1.0, 0.78, 0.35), "base": 0.3, "rim": 1.0, "pulse": 8.0, "bands": 0.6, "floor": 0.42},
	&"anchored": {"tint": Color(0.86, 0.84, 0.8), "base": 0.16, "rim": 0.7, "pulse": 0.0, "bands": 0.0, "floor": 0.12},
	&"jinking": {"tint": Color(0.4, 1.0, 0.75), "base": 0.12, "rim": 0.75, "pulse": 5.0, "bands": 0.35, "floor": 0.1},
	&"volatile": {"tint": Color(1.0, 0.2, 0.12), "base": 0.24, "rim": 0.7, "pulse": 8.0, "bands": 0.6, "floor": 0.2},
	&"slag": {"tint": Color(1.0, 0.3, 0.1), "base": 0.4, "rim": 1.0, "pulse": 0.0, "bands": 0.5, "floor": 0.35},
	&"magnetized": {"tint": Color(0.85, 0.4, 1.0), "base": 0.3, "rim": 0.9, "pulse": 14.0, "bands": 0.7, "floor": 0.32},
	&"charging": {"tint": Color(1.0, 0.45, 0.15), "base": 0.24, "rim": 1.0, "pulse": 26.0, "bands": 0.15, "floor": 0.5},
	# Lights out: the hull goes dark, a cold light spreads below it.
	&"broken": {"tint": Color(0.05, 0.08, 0.13), "base": 0.34, "rim": 0.0, "pulse": 0.0, "bands": 0.0, "floor": 0.55, "light": Color(0.45, 0.95, 1.0)},
	&"dark": {"tint": Color(0.05, 0.08, 0.13), "base": 0.4, "rim": 0.0, "pulse": 0.0, "bands": 0.0, "floor": 0.4, "light": Color(0.4, 0.6, 1.0)},
	# A boss part that has just been cut: hot, and shut to the next dash.
	&"scorched": {"tint": Color(1.0, 0.36, 0.08), "base": 0.62, "rim": 0.5, "pulse": 0.0, "bands": 0.0, "floor": 0.0},
	&"slowed": {"tint": Color(0.5, 0.35, 1.0), "base": 0.18, "rim": 0.6, "pulse": 0.0, "bands": 0.0, "floor": 0.0},
	# --- The player and the escort drones
	&"kicked": {"tint": Color(1.0, 0.72, 0.25), "base": 0.7, "rim": 0.8, "pulse": 26.0, "bands": 0.0, "floor": 0.0},
	&"escort": {"tint": Color(0.45, 0.9, 1.0), "base": 0.35, "rim": 0.8, "pulse": 0.0, "bands": 0.5, "floor": 0.0},
	&"hooked": {"tint": Color(0.35, 1.0, 0.3), "base": 0.26, "rim": 0.7, "pulse": 10.0, "bands": 0.6, "floor": 0.24},
	&"failing": {"tint": Color(1.0, 0.22, 0.15), "base": 0.24, "rim": 0.7, "pulse": 7.0, "bands": 0.0, "floor": 0.2},
	&"charged": {"tint": Color(0.42, 0.5, 1.0), "base": 0.55, "rim": 1.0, "pulse": 30.0, "bands": 1.0, "floor": 0.6},
	&"loaded": {"tint": Color(1.0, 0.78, 0.42), "base": 0.06, "rim": 0.5, "pulse": 0.0, "bands": 0.2, "floor": 0.12},
	&"drawing": {"tint": Color(0.88, 0.96, 1.0), "base": 0.1, "rim": 0.7, "pulse": 0.0, "bands": 0.4, "floor": 0.2},
	&"drawn": {"tint": Color(0.95, 1.0, 1.0), "base": 0.7, "rim": 1.2, "pulse": 0.0, "bands": 0.0, "floor": 0.7},
	&"bloodied": {"tint": Color(1.0, 0.2, 0.3), "base": 0.16, "rim": 0.9, "pulse": 5.0, "bands": 0.5, "floor": 0.3},
	&"run_up": {"tint": Color(1.0, 0.5, 0.12), "base": 0.4, "rim": 1.0, "pulse": 22.0, "bands": 0.6, "floor": 0.5},
	&"dash_row": {"tint": Color(1.0, 0.68, 0.9), "base": 0.4, "rim": 1.0, "pulse": 0.0, "bands": 0.6, "floor": 0.4},
	&"backdraft": {"tint": Color(1.0, 0.5, 0.16), "base": 0.3, "rim": 0.9, "pulse": 6.0, "bands": 0.8, "floor": 0.42},
	&"haste": {"tint": Color(1.0, 0.4, 0.85), "base": 0.2, "rim": 0.6, "pulse": 8.0, "bands": 0.3, "floor": 0.16},
	&"timeless": {"tint": Color(0.65, 0.5, 1.0), "base": 0.2, "rim": 0.6, "pulse": 0.0, "bands": 0.4, "floor": 0.36},
}

static var _materials: Dictionary = {}


static func tint(look: StringName) -> Color:
	return LOOKS[look].tint if LOOKS.has(look) else Color.BLACK


## Color of the light this state throws on the world. A dark hull can still cast a cold one.
static func light_color(look: StringName) -> Color:
	return LOOKS[look].get("light", LOOKS[look].tint) if LOOKS.has(look) else Color.BLACK


## Strength of the light this state throws on the floor and the clouds.
static func floor_light(look: StringName) -> float:
	return LOOKS[look].floor if LOOKS.has(look) else 0.0


## Lays a state's glow over every solid part under `visual`. "" takes it off.
static func apply(visual: Node3D, look: StringName) -> void:
	var mat: ShaderMaterial = _material(look) if LOOKS.has(look) else null
	for n in visual.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var own := mi.material_override as StandardMaterial3D
		if own == null or own.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			continue   # shields and rings keep their own look
		mi.material_overlay = mat


static func _material(look: StringName) -> ShaderMaterial:
	if not _materials.has(look):
		var l: Dictionary = LOOKS[look]
		var c: Color = l.tint
		var m := ShaderMaterial.new()
		m.shader = OVERLAY
		m.set_shader_parameter("tint", Vector3(c.r, c.g, c.b))
		for key: String in ["base", "rim", "pulse", "bands"]:
			m.set_shader_parameter(key, l[key])
		_materials[look] = m
	return _materials[look]
