class_name HeldBreath
extends PlayerPart
## Held Breath: ships dashed in slowed time do not feel it yet. When time runs on, every blow lands
## at once, and harder. Dashing does not end the slowed time.

const COLOR := Color(0.8, 0.6, 1.0)

var _blows: Dictionary = {}    ## instance id -> {enemy, damage, push, full, bonus, aimed}


## True while blows are kept back.
func is_on() -> bool:
	return player.has_upgrade(&"held_breath") > 0 and Game.is_focused()


func count() -> int:
	return _blows.size()


func keep(enemy: Enemy, damage: float, push: Vector3, full: bool, bonus: float, aimed: Vector3) -> void:
	var id := enemy.get_instance_id()
	var sum := damage
	if _blows.has(id):
		sum += float(_blows[id].damage)
		full = full or bool(_blows[id].full)
	_blows[id] = {"enemy": enemy, "damage": sum, "push": push, "full": full, "bonus": bonus, "aimed": aimed}
	enemy.marks.is_held = true
	Fx.slash(player, enemy.global_position, player.dash.direction, COLOR, enemy.hit_radius() * 3.0 + 2.0, 0.5, 0.35)
	Sound.play(&"mark", enemy.global_position, 0.0, 1.0 + 0.1 * _blows.size())


func tick(_delta: float) -> void:
	if _blows.is_empty() or is_on() or player.is_dashing:
		return
	var all := _blows.values()
	_blows.clear()
	player.count("held_blows", all.size())
	for b: Dictionary in all:
		if not is_instance_valid(b.enemy):
			continue
		var enemy: Enemy = b.enemy
		enemy.marks.is_held = false
		if enemy.is_dead:
			continue
		Fx.warp(enemy.global_position, enemy.hit_radius() + 3.0, 1.2, 0.35)
		player.hits.land(enemy, b.damage, b.push, b.full, b.bonus, b.aimed)
	Game.hitstop(0.05)
	Game.shake(minf(0.2 + 0.1 * all.size(), 0.6))
