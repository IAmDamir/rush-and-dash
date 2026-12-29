class_name ShipCore
extends PlayerPart
## What can be hit. Shots only count when they reach the small round core in the middle of the
## ship, and other ships bump into a circle: both stay the same whichever way the prow points.
## Only a dash uses the whole wedge, because then the prow is the weapon.
## The core is drawn on the hull, and lights up while a shot is close.

const RADIUS := 0.75            ## for shots
const NEAR := 7.0               ## a shot this close lights it up
const COLOR := Color(1.0, 0.95, 0.55)

var _wedge: Shape3D
var _round: SphereShape3D
var _back: MeshInstance3D
var _dot: MeshInstance3D
var _rim: MeshInstance3D
var _dot_mat: StandardMaterial3D
var _rim_mat: StandardMaterial3D
var _lit: float = 0.0


func build(wedge: Shape3D) -> void:
	_wedge = wedge
	_round = SphereShape3D.new()
	_round.radius = player.hull_width * 0.5
	set_prow_out(false)
	_dot_mat = MeshKit.light(COLOR)
	_dot_mat.no_depth_test = true
	_rim_mat = MeshKit.light(COLOR)
	_rim_mat.no_depth_test = true
	var back := MeshKit.light(Color(0.04, 0.06, 0.12))   # so the dot stands out from the pale hull
	back.no_depth_test = true
	_back = MeshKit.cylinder(player, 0.42, 0.42, 0.02, Vector3(0.0, 0.45, 0.0), back, 20)
	_dot = MeshKit.ball(player, 0.24, Vector3(0.0, 0.5, 0.0), _dot_mat)
	_dot_mat.render_priority = 1
	_rim_mat.render_priority = 1
	_rim = MeshKit.ring(RADIUS, 0.09, _rim_mat, 28)
	_rim.position.y = 0.5
	player.add_child(_rim)


## In a dash the whole wedge meets rocks. Otherwise the ship is a circle.
func set_prow_out(on: bool) -> void:
	player.shape.shape = _wedge if on else _round


## True if something of this radius that flew from `from` to `to` met the core.
func is_met(from: Vector3, to: Vector3, radius: float) -> bool:
	if player.is_dead or player.is_invulnerable():
		return false
	var at := Geo.flat(player.global_position)
	return Geometry3D.get_closest_point_to_segment(at, Geo.flat(from), Geo.flat(to)).distance_to(at) < RADIUS + radius


func tick(delta: float) -> void:
	var goal := 0.0
	if not player.is_dashing:
		for n: Node3D in get_tree().get_nodes_in_group("enemy_bullets"):
			goal = maxf(goal, 1.0 - Geo.to(player.global_position, n.global_position).length() / NEAR)
	_lit = move_toward(_lit, clampf(goal * 1.6, 0.0, 1.0), delta * 6.0)
	_dot.visible = not player.is_dashing
	_back.visible = _dot.visible
	_rim.visible = _dot.visible
	_dot_mat.albedo_color = Color(COLOR * (0.9 + 0.9 * _lit), 0.55 + 0.45 * _lit)
	_rim_mat.albedo_color = Color(COLOR * (0.9 + 0.6 * _lit), 0.9 * _lit)
