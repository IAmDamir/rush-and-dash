class_name DashEcho
extends Node3D
## Phase Echo upgrade: a ghost of the player repeats a dash after a short delay.

const DELAY := 0.5
const REACH := 1.9

var player: Player
var path: Array[Vector3] = []   ## positions the dash went through, one per physics tick
var damage: float = 30.0
var _wait: float = DELAY
var _index: int = 0
var _hits: Dictionary = {}


func _physics_process(delta: float) -> void:
	if not is_instance_valid(player):
		queue_free()
		return
	_wait -= delta
	if _wait > 0.0:
		return
	if _index >= path.size() - 1:
		queue_free()
		return
	var at := path[_index]
	var dir := path[_index + 1] - at
	_index += 1
	if dir.length() < 0.01:
		return
	dir = dir.normalized()
	if _index % 2 == 0:
		var xform := Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.z)), at)
		Fx.afterimage(self, player.hull_mesh(), xform, Color(0.8, 0.6, 1.0), 0.25)
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or e.is_dead or _hits.has(e.get_instance_id()):
			continue
		var d := e.global_position - at
		d.y = 0.0
		if d.length() < REACH + e.hit_radius():
			_hits[e.get_instance_id()] = true
			Fx.number(self, e.global_position, e.shown_damage(damage), Color(0.8, 0.65, 1.0))
			Fx.burst(self, e.global_position, Color(0.8, 0.65, 1.0), 10, 10.0, 0.14)
			e.take_ram(damage, dir * 14.0)
			if player.has_combo(&"phantom_break"):
				e.ricochet(player.ricochet_crashes())
