class_name Wingman
extends Node3D
## Escort drone from the Wing Formation upgrade: holds its place beside the player. When the
## player dashes it dashes along and hits the ships beside the player's lane, never the ones in it.

const HIT_RADIUS := 0.9
const SPACING := 3.3      ## from the player's center line to the first drone
const NEXT := 1.7         ## and to the one outside it
const TINT := Color(0.6, 0.92, 1.0)

var player: Player
var side: float = 1.0
var rank: int = 0
var _hits: Dictionary = {}
var _was_dashing: bool = false
var _trail_wait: float = 0.0
var _hull: MeshInstance3D
var _visual: Node3D
var _light: OmniLight3D


func _ready() -> void:
	add_to_group("glows")
	_visual = Node3D.new()
	add_child(_visual)
	_hull = ShipMeshes.build_player_ship(_visual, 1.6, 1.05, 0.34)
	_light = OmniLight3D.new()
	_light.light_color = Color(0.45, 0.85, 1.0)
	_light.omni_range = 3.0
	_light.light_energy = 0.8
	add_child(_light)


func glow() -> Dictionary:
	if not _was_dashing:
		return {}
	return {"radius": 3.4, "color": Color(0.45, 0.85, 1.0), "energy": 0.32}


func _physics_process(delta: float) -> void:
	if not is_instance_valid(player) or player.is_dead:
		queue_free()
		return
	var right := player.global_basis.x
	var slot := player.global_position + right * side * (SPACING + NEXT * rank) - player.get_forward() * (0.9 + 0.8 * rank)
	if player.is_dashing:
		if not _was_dashing:
			_start_dash()
		# Locked to the player, so the drone's lane is exactly parallel.
		global_position = global_position.lerp(slot, minf(delta * 30.0, 1.0)) + player.velocity * delta * 0.5
		_strike()
		_trail_wait -= delta
		if _trail_wait <= 0.0:
			_trail_wait = 0.035
			Fx.afterimage(self, _hull.mesh, _hull.global_transform, Color(0.45, 0.9, 1.0), 0.2)
	else:
		if _was_dashing:
			_was_dashing = false
			_light.light_energy = 0.8
			StateLook.apply(_visual, &"")
		global_position = global_position.lerp(slot, minf(delta * 9.0, 1.0))
	global_position.y = 0.0
	rotation.y = lerp_angle(rotation.y, player.rotation.y, minf(delta * 16.0, 1.0))


func _start_dash() -> void:
	_was_dashing = true
	_hits.clear()
	_trail_wait = 0.0
	_light.light_energy = 2.4
	StateLook.apply(_visual, &"escort")
	Fx.burst(self, global_position, TINT, 6, 7.0, 0.1)


func _strike() -> void:
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or e.is_dead or _hits.has(e.get_instance_id()) or player.dash_reaches(e):
			continue
		var d := e.global_position - global_position
		d.y = 0.0
		if d.length() > HIT_RADIUS + e.hit_radius():
			continue
		_hits[e.get_instance_id()] = true
		var damage := float(Upgrades.DAMAGE[&"wing_formation"])
		var at := global_position + d * 0.5
		player.stats["wing_hits"] = int(player.stats.get("wing_hits", 0)) + 1
		Fx.number(self, e.global_position, e.shown_damage(damage), TINT)
		Fx.burst(self, at, TINT, 10, 11.0, 0.12)
		Fx.ring(self, at, TINT, 2.2, 0.2)
		Fx.flash(self, at, TINT, 3.0, 6.0, 0.2)
		Fx.warp(at, 2.8, 0.8, 0.3)
		e.take_ram(damage, (player.get_forward() * 0.6 + global_basis.x * side * 0.6) * 15.0)
		if player.has_combo(&"wolf_pack"):
			var out := global_basis.x * side
			PlayerShot.fire(self, global_position + out, out * Player.BROADSIDE_SPEED, player.broadside_damage(), Color(1.0, 0.75, 0.4), e)
