class_name BossPart
extends RefCounted
## One part of a boss that a dash can tear off, with the ring drawn over it. See BossParts.

var on: Node3D                     ## the node it moves with
var pos: Vector3                   ## its place there
var radius: float
var hp: float
var max_hp: float
var nodes: Array                   ## the meshes that fly off with it
var glow: StandardMaterial3D
var lit: Color                     ## its light at full power
var ring: MeshInstance3D
var ring_mat: StandardMaterial3D
var fill: MeshInstance3D
var fill_mat: StandardMaterial3D


func is_left() -> bool:
	return hp > 0.0


func where() -> Vector3:
	return Geo.flat(on.global_transform * pos)
