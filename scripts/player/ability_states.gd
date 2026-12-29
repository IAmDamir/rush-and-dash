class_name AbilityStates
extends PlayerPart
## Every ability that has a state right now, for the signs under the ship (AbilityRow): what is
## ready, what is running, and what is about to end.

const ENDING := 1.0           ## effects that last seconds blink this long before they end
const ENDING_SHORT := 0.35    ## and the ones that last about one second this long

var _slow_total: float = 0.0


func slow_started() -> void:
	_slow_total = Game.focus_left()


## share: of the time left, or of the recharge done. count: stacks, 0 = none.
func all() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var reflexes := player.reflexes
	var hull := player.hull
	var slow := reflexes.slowed_by if Game.is_focused() else &""
	if player.has_upgrade(&"near_miss") > 0 and slow != &"near_miss":
		out.append(_waiting(&"near_miss", reflexes.near_miss_wait, Reflexes.NEAR_MISS_WAIT))
	if player.has_upgrade(&"scrap_armor") > 0:
		var plates := player.armor.plates
		out.append({"id": &"scrap_armor", "ready": plates > 0, "active": false, "share": float(plates) / ScrapArmor.MOST, "ending": false, "count": plates, "max": ScrapArmor.MOST})
	if player.reclaim.amount > 0.0:
		out.append(_running(&"reclaim", player.reclaim.left, Reclaim.TIME, ENDING, ceili(player.reclaim.amount)))
	var red := player.energy.red_line()
	if red >= 0.05:
		out.append(_running(&"red_line", red, Upgrades.RED_LINE_MAX, 0.0, roundi(red * 100.0)))
		out[-1]["unit"] = "%"
	if player.has_upgrade(&"overdraw") > 0:
		# Lit when the next dash would cost hull.
		out.append(_waiting(&"overdraw", 0.0 if player.dash.can_overdraw() and not player.energy.has(1.0) else 1.0, 1.0))
	if player.has_upgrade(&"last_stand") > 0 and not hull.last_stand_used and slow != &"last_stand":
		out.append(_waiting(&"last_stand", 0.0, 1.0))
	if slow != &"":
		var left := Game.focus_left()
		_slow_total = maxf(_slow_total, left)
		out.append(_running(slow, left, _slow_total, ENDING_SHORT))
	if reflexes.adrenaline > 0:
		out.append(_running(&"adrenaline", reflexes.adrenaline_left, Reflexes.ADRENALINE_TIME, ENDING, reflexes.adrenaline, Reflexes.ADRENALINE_MAX))
	if player.has_upgrade(&"nova") > 0 and reflexes.chain > 0:
		out.append(_running(&"nova", reflexes.chain_left, reflexes.chain_timeout, 0.6, (reflexes.chain - 1) % Reflexes.NOVA_CHAIN + 1, Reflexes.NOVA_CHAIN))
	if player.thrusters.primed_left > 0.0 and not player.is_boosting:
		out.append(_running(&"running_start", player.thrusters.primed_left, Upgrades.PRIMED_TIME, ENDING_SHORT))
	if player.thrusters.follow_left > 0.0:
		out.append(_running(&"follow_up", player.thrusters.follow_left, Upgrades.FOLLOW_TIME, 0.0))
	if player.weapons.bolt_left > 0.0:
		out.append(_running(&"charged", player.weapons.bolt_left, PlayerWeapons.BOLT_TIME, ENDING))
	return out


## Ready, or `left` seconds of its recharge to go.
func _waiting(id: StringName, left: float, total: float) -> Dictionary:
	return {"id": id, "ready": left <= 0.0, "active": false, "share": 1.0 - left / total, "ending": false, "count": 0, "max": 0}


func _running(id: StringName, left: float, total: float, warn: float, count: int = 0, most: int = 0) -> Dictionary:
	return {"id": id, "ready": false, "active": true, "share": left / total, "ending": left < warn, "count": count, "max": most}
