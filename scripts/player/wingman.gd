class_name Wingman
extends Node3D
## A drone of the Crossfire upgrade. It rides beside the ship until a thrust leaves it behind, then
## waits, its nose on the spot where a dash would land. The dash calls it there, and it copies what
## the dash does: the trail of a Burning Wake, and the blast of a Shockwave where it started.

enum Mode { RIDING, PLACED, STRIKING }

const HIT_RADIUS := 0.9
const SPACING := 3.3      ## from the player's center line to the first drone
const NEXT := 1.7         ## and to the one outside it
const TINT := Color(0.6, 0.92, 1.0)
const BLAST_SHARE := 0.5

var player: Player
var side: float = 1.0
var rank: int = 0
var placed_at: float = 0.0        ## player.clock

var _mode: Mode = Mode.RIDING
var _hits: Dictionary = {}
var _goal: Vector3
var _speed: float = 0.0
var _trail_wait: float = 0.0
var _hull: MeshInstance3D
var _visual: Node3D
var _ring: MeshInstance3D
var _light: OmniLight3D


func _ready() -> void:
	add_to_group("glows")
	_visual = Node3D.new()
	add_child(_visual)
	_hull = ShipMeshes.build_player_ship(_visual, 1.6, 1.05, 0.34)
	_ring = MeshKit.ring(1.3, 0.08, MeshKit.light(Color(TINT * 1.6, 0.8)), 28)
	_ring.position.y = -0.3
	_ring.visible = false
	add_child(_ring)
	_light = OmniLight3D.new()
	_light.light_color = Color(0.45, 0.85, 1.0)
	_light.omni_range = 3.0
	_light.light_energy = 0.8
	add_child(_light)


func glow() -> Dictionary:
	if _mode == Mode.RIDING:
		return {}
	return {"radius": 3.4, "color": Color(0.45, 0.85, 1.0), "energy": 0.32 if _mode == Mode.STRIKING else 0.18}


func is_placed() -> bool:
	return _mode == Mode.PLACED


## Left behind by a thrust.
func place(at: Vector3) -> void:
	_set_mode(Mode.PLACED)
	placed_at = player.clock
	global_position = Geo.flat(at)
	reset_physics_interpolation()
	Fx.ring(self, global_position, TINT, 2.4, 0.22)
	Fx.flash(self, global_position, TINT, 2.0, 5.0, 0.2)


## Called by a dash to where it lands.
func strike(goal: Vector3, time: float) -> void:
	_set_mode(Mode.STRIKING)
	_goal = Geo.flat(goal)
	_speed = global_position.distance_to(_goal) / time
	_hits.clear()
	_trail_wait = 0.0
	Fx.burst(self, global_position, TINT, 6, 7.0, 0.1)
	if player.has_upgrade(&"shockwave") > 0:
		player.weapons.blast(global_position, 4.5, player.power(&"shockwave") * BLAST_SHARE, PlayerWeapons.WAVE_COLOR)


func _set_mode(mode: Mode) -> void:
	_mode = mode
	_ring.visible = mode == Mode.PLACED
	_light.light_energy = 2.4 if mode == Mode.STRIKING else 0.8
	StateLook.apply(_visual, &"" if mode == Mode.RIDING else &"escort")


func _physics_process(delta: float) -> void:
	if not is_instance_valid(player) or player.is_dead:
		queue_free()
		return
	match _mode:
		Mode.RIDING:
			var slot := player.global_position + player.global_basis.x * side * (SPACING + NEXT * rank) - player.get_forward() * (0.9 + 0.8 * rank)
			global_position = global_position.lerp(slot, minf(delta * 9.0, 1.0))
			rotation.y = lerp_angle(rotation.y, player.rotation.y, minf(delta * 16.0, 1.0))
		Mode.PLACED:
			var landing := player.global_position + player.get_forward() * player.strength.reach()
			rotation.y = lerp_angle(rotation.y, Geo.yaw(Geo.to(global_position, landing)), minf(delta * 16.0, 1.0))
		Mode.STRIKING:
			_fly(delta)
	global_position.y = 0.0


func _fly(delta: float) -> void:
	var from := global_position
	global_position = from.move_toward(_goal, _speed * delta)
	var way := Geo.to(from, _goal)
	if way.length() > 0.1:
		rotation.y = Geo.yaw(way)
	_cut(from, way.normalized())
	_trail_wait -= delta
	if _trail_wait <= 0.0:
		_trail_wait = 0.025
		if player.has_upgrade(&"burn_trail") > 0:
			player.weapons.set_fire(global_position)
		Fx.afterimage(self, _hull.mesh, _hull.global_transform, Color(0.45, 0.9, 1.0), 0.22)
	if global_position.distance_to(_goal) < 0.1:
		_set_mode(Mode.RIDING)


## Hits every ship between two points, each one once.
func _cut(from: Vector3, way: Vector3) -> void:
	for e in Enemy.alive(self):
		if _hits.has(e.get_instance_id()):
			continue
		var near := Geometry3D.get_closest_point_to_segment(e.global_position, from, global_position)
		if near.distance_to(e.global_position) > HIT_RADIUS + e.hit_radius():
			continue
		_hits[e.get_instance_id()] = true
		var damage := player.power(&"crossfire")
		player.count("wing_hits")
		Fx.number(self, e.global_position, e.shown_damage(damage), TINT)
		Fx.burst(self, near, TINT, 10, 11.0, 0.12)
		Fx.ring(self, near, TINT, 2.2, 0.2)
		Fx.flash(self, near, TINT, 3.0, 6.0, 0.2)
		Fx.warp(near, 2.8, 0.8, 0.3)
		e.take_ram(damage, way * 11.0)
