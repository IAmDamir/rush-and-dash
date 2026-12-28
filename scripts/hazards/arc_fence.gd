class_name ArcFence
extends Node3D
## Sector 3 hazard: two pylons that slowly circle each other, with a beam between them that
## switches on and off. Teaches the rule The Weaver is built on: only a dash goes through.

const LENGTH := 11.0
const ON_TIME := 2.8
const OFF_TIME := 2.0
const WARN_TIME := 0.9
const PLAYER_DAMAGE := 13.0
const SHIP_DAMAGE := 38.0

var turn: float = 0.16
var beam: EnergyBeam
var _angle: float = randf() * TAU
var _left: float = randf_range(0.8, 2.2)
var _pylons: Array[Node3D] = []
var _hit_until: Dictionary = {}
var _cap_mat: StandardMaterial3D
var _removing: bool = false


func _ready() -> void:
	add_to_group("sector_hazards")
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_cap_mat = ShipMeshes.make_glow_material(Color(1.0, 0.3, 0.42), 1.0)
	var steel := ShipMeshes.make_material(Color(0.32, 0.4, 0.42))
	for i in 2:
		var p := Node3D.new()
		add_child(p)
		_pylons.append(p)
		for part: Array in [[0.55, 0.75, 0.5, -0.3, steel], [0.22, 0.32, 1.1, 0.4, steel], [0.34, 0.34, 0.22, 0.95, _cap_mat]]:
			var mi := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = part[0]
			cm.bottom_radius = part[1]
			cm.height = part[2]
			cm.radial_segments = 6
			mi.mesh = cm
			mi.position.y = part[3]
			mi.material_override = part[4]
			p.add_child(mi)
	beam = EnergyBeam.new()
	add_child(beam)
	_place()


func _place() -> void:
	var half := Vector3(cos(_angle), 0.0, sin(_angle)) * LENGTH * 0.5
	_pylons[0].position = half
	_pylons[1].position = -half
	beam.set_ends(global_position + half, global_position - half)


func _process(_delta: float) -> void:
	var bright := 2.6 if beam.mode == EnergyBeam.Mode.ON else (1.6 if beam.mode == EnergyBeam.Mode.WARN else 0.45)
	_cap_mat.albedo_color = Color(1.0, 0.3, 0.42) * bright


func _physics_process(delta: float) -> void:
	if _removing:
		return
	_angle += turn * delta
	_place()
	_left -= delta
	if _left <= 0.0:
		match beam.mode:
			EnergyBeam.Mode.OFF:
				beam.mode = EnergyBeam.Mode.WARN
				_left = WARN_TIME
			EnergyBeam.Mode.WARN:
				beam.mode = EnergyBeam.Mode.ON
				_left = ON_TIME
				Fx.flash(self, global_position, Color(1.0, 0.4, 0.5), 3.0, 8.0, 0.3)
			_:
				beam.mode = EnergyBeam.Mode.OFF
				_left = OFF_TIME
	if beam.mode != EnergyBeam.Mode.ON:
		return
	beam.burn_player(PLAYER_DAMAGE)
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or e.is_dead or not e.can_fall():
			continue
		# Pilots fly over the wire on their own; only thrown ships are helpless against it.
		if not e.is_launched() or Game.time < float(_hit_until.get(e.get_instance_id(), -1.0)) or not beam.touches(e.global_position, 0.6):
			continue
		_hit_until[e.get_instance_id()] = Game.time + 1.0
		var at := beam.closest(e.global_position)
		Fx.number(self, e.global_position, e.shown_damage(SHIP_DAMAGE), Color(1.0, 0.55, 0.65))
		Fx.burst(self, at, Color(1.0, 0.5, 0.6), 14, 11.0, 0.15)
		e.take_damage(SHIP_DAMAGE, &"fence")


func remove() -> void:
	if _removing:
		return
	_removing = true
	beam.mode = EnergyBeam.Mode.OFF
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3.ONE * 0.05, 0.4)
	tw.tween_callback(queue_free)
