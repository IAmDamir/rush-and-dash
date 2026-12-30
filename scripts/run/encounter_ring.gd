class_name EncounterRing
extends Node3D
## Puts the next encounter's orbs around the player and waits for them to dash through
## one. Near the arena edge the orbs form an arc on the inner side instead of a circle.

signal picked(offer: Dictionary)
signal focus_changed(offer: Dictionary)

const RADIUS := 8.0

var player: Player
var offers: Array[Dictionary] = []
var _orbs: Array[EncounterOrb] = []
var _focus: EncounterOrb
var _done: bool = false


func _ready() -> void:
	var center := Geo.flat(player.global_position)
	var spots := _spots(center, offers.size())
	for i in offers.size():
		var orb := EncounterOrb.new()
		orb.offer = offers[i]
		orb.delay = 0.1 + 0.12 * i
		orb.position = spots[i]
		orb.is_below = spots[i].z > center.z + RADIUS * 0.3
		add_child(orb)
		_orbs.append(orb)
	# Near the edge all orbs are on one side: shift the view that way so none is cut off.
	var middle := Vector3.ZERO
	for p in spots:
		middle += (p - center) / float(spots.size())
	_set_view(middle * 0.8)


static func _spots(center: Vector3, count: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	if center.length() > Game.ARENA_RADIUS - RADIUS - 3.0:
		# Too close to the edge for a full circle: an arc facing the middle.
		var inward := atan2(-center.z, -center.x)
		var spread := deg_to_rad(42.0)
		for i in count:
			var a := inward + (float(i) - float(count - 1) * 0.5) * spread
			out.append(center + Vector3(cos(a), 0.0, sin(a)) * (RADIUS + 0.5))
		return out
	# Full circle: first orb at the top of the screen, or two on top when there are four.
	var first := -PI * 0.5 - (PI / 4.0 if count == 4 else 0.0)
	if count == 2:
		first = PI   # side by side
	for i in count:
		var a := first + TAU * float(i) / float(count)
		out.append(center + Vector3(cos(a), 0.0, sin(a)) * RADIUS)
	return out


func _set_view(shift: Vector3) -> void:
	var cam := Game.camera as FollowCamera
	if is_instance_valid(cam):
		cam.frame_offset = shift


func orbs() -> Array[EncounterOrb]:
	return _orbs


func _physics_process(_delta: float) -> void:
	if _done or player.is_dead:
		return
	for orb in _orbs:
		if orb.dashed_through(player):
			_pick(orb)
			return
	_update_focus()


## The orb the player is pointing at (or the nearest one) shows its details.
func _update_focus() -> void:
	var best: EncounterOrb = null
	var best_score := INF
	for orb in _orbs:
		var to := Geo.to(player.global_position, orb.global_position)
		var facing := player.get_forward().dot(to.normalized())
		var score := to.length() * (2.2 - 1.6 * facing)
		if score < best_score:
			best_score = score
			best = orb
	if best == _focus:
		return
	if _focus != null:
		_focus.focused = false
	_focus = best
	_focus.focused = true
	focus_changed.emit(_focus.offer)


func _pick(chosen: EncounterOrb) -> void:
	_done = true
	_set_view(Vector3.ZERO)
	for orb in _orbs:
		if orb != chosen:
			orb.fade_away()
	var offer := chosen.offer
	chosen.pop_chosen()
	picked.emit(offer)
	await get_tree().create_timer(0.6, false).timeout
	queue_free()
