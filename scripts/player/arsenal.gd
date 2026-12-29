class_name Arsenal
extends Node3D
## Shows the Barrier ring around the ship, and watches the thrusters for ships the player
## slips past: that pays charge back (Slipstream) and marks them (Target Lock).

const PASS_REACH := 4.6       ## how close past a ship's hull counts
const PASS_AGAIN := 2.0       ## seconds before the same ship counts again
const LATE := 0.2             ## seconds after the thrusters stop that still count

var player: Player
var _bubble: MeshInstance3D
var _dir: Vector3 = Vector3.FORWARD
var _watch_left: float = 0.0
var _ahead: Dictionary = {}    ## instance ids of ships in front when the thrusters fired
var _passed: Dictionary = {}   ## instance id -> Game.time when it counts again
var _paid: bool = false


func _ready() -> void:
	_bubble = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 2.55
	torus.outer_radius = 2.7
	torus.rings = 40
	torus.ring_segments = 4
	_bubble.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.7, 2.0, 1.1, 0.7)
	_bubble.material_override = mat
	_bubble.visible = false
	add_child(_bubble)


func _physics_process(delta: float) -> void:
	_bubble.visible = not player.is_dead and player.barrier_ready()
	if player.is_dead or player.is_dashing or _watch_left <= 0.0:
		return
	if not player.is_boosting:
		_watch_left -= delta
	for e in _ships():
		var id := e.get_instance_id()
		if not _ahead.has(id) or Game.time < float(_passed.get(id, -1.0)):
			continue
		var to := e.global_position - player.global_position
		to.y = 0.0
		var along := to.dot(_dir)
		if along <= 0.4 and (to - _dir * along).length() < PASS_REACH + e.hit_radius():
			_slip_past(e)


func watch_thrust(dir: Vector3) -> void:
	_dir = dir
	_watch_left = LATE
	_paid = false
	_ahead.clear()
	if player.has_upgrade(&"slipstream") == 0 and player.has_upgrade(&"target_lock") == 0:
		_watch_left = 0.0
		return
	for e in _ships():
		if (e.global_position - player.global_position).dot(dir) > 0.0:
			_ahead[e.get_instance_id()] = true


func _slip_past(e: Enemy) -> void:
	_passed[e.get_instance_id()] = Game.time + PASS_AGAIN
	player.stats["passes"] = int(player.stats.get("passes", 0)) + 1
	var between := player.global_position.lerp(e.global_position, 0.5)
	Fx.beam(self, player.global_position, e.global_position, Color(1.0, 0.7, 0.3), 0.18)
	Fx.warp(between, 2.8, 0.7, 0.3)
	if not _paid and player.has_upgrade(&"slipstream") > 0:
		_paid = true   # one refund for each thrust, however many ships it passes
		player.refund_dash(Upgrades.PASS_REFUND)
		player.make_safe(Upgrades.PASS_SAFE)
	if player.has_upgrade(&"target_lock") > 0:
		e.lock_on()
		Sound.play(&"mark")


func _ships() -> Array[Enemy]:
	var out: Array[Enemy] = []
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e != null and not e.is_dead:
			out.append(e)
	return out
