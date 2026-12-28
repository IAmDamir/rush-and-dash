class_name Wingman
extends Node3D
## Escort drone from the Wingmen upgrade: orbits the player and rams ships it touches.

const HIT_RADIUS := 1.3
const COOLDOWN := 0.6

var player: Player
var angle: float = 0.0
var orbit_radius: float = 3.4
var _cooldowns: Dictionary = {}
var _missile_wait: float = 0.0


func _ready() -> void:
	var visual := Node3D.new()
	add_child(visual)
	ShipMeshes.build_player_ship(visual, 1.3, 0.85, 0.3)
	var light := OmniLight3D.new()
	light.light_color = Color(0.45, 0.85, 1.0)
	light.omni_range = 2.5
	light.light_energy = 0.8
	add_child(light)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(player) or player.is_dead:
		queue_free()
		return
	_missile_wait -= delta
	angle += delta * (4.0 if player.is_dashing else 2.4)
	var target := player.global_position + Vector3(cos(angle), 0.0, sin(angle)) * orbit_radius
	global_position = global_position.lerp(target, minf(delta * 14.0, 1.0))
	var tangent := Vector3(-sin(angle), 0.0, cos(angle))
	look_at(global_position + tangent, Vector3.UP)
	for id: int in _cooldowns.keys():
		_cooldowns[id] -= delta
		if _cooldowns[id] <= 0.0:
			_cooldowns.erase(id)
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or e.is_dead or _cooldowns.has(e.get_instance_id()):
			continue
		var d := e.global_position - global_position
		d.y = 0.0
		if d.length() < HIT_RADIUS + e.hit_radius() - 0.2:
			_cooldowns[e.get_instance_id()] = COOLDOWN
			var dmg := float(Upgrades.DAMAGE[&"wingmen"]) * player.arsenal_multiplier()
			Fx.number(self, e.global_position, e.shown_damage(dmg), Color(0.6, 0.9, 1.0))
			e.take_ram(dmg, d.normalized() * 6.0)
			Fx.burst(self, global_position + d.limit_length(1.0), Color(0.6, 0.9, 1.0), 8, 8.0, 0.1)
			if _missile_wait <= 0.0 and player.has_combo(&"wolf_pack"):
				_missile_wait = 1.0
				Seeker.launch(player, global_position, -d, e)
