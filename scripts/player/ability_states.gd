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
		# Lit while a dash or thrust would pay.
		out.append(_waiting(&"near_miss", 1.0 if reflexes.close_shots().is_empty() else 0.0, 1.0))
	if player.has_upgrade(&"magazine") > 0:
		out.append(_stored(&"magazine", player.magazine.held, Magazine.MOST))
	if player.has_upgrade(&"crossfire") > 0:
		out.append(_stored(&"crossfire", player.bay.placed(), player.bay.drones.size()))
	if player.has_upgrade(&"scrap_armor") > 0:
		out.append(_stored(&"scrap_armor", player.armor.plates, ScrapArmor.MOST))
	if player.reclaim.amount > 0.0:
		out.append(_running(&"reclaim", player.reclaim.left, Reclaim.TIME, ENDING, ceili(player.reclaim.amount)))
	var red := player.energy.red_line()
	if red >= 0.05:
		out.append(_running(&"red_line", red, Upgrades.RED_LINE_MAX, 0.0, roundi(red * 100.0)))
		out[-1]["unit"] = "%"
	var steam := player.energy.boiler()
	if steam > 0.0:
		out.append(_running(&"boiler", steam, Upgrades.BOILER_MOST, 0.0, roundi(steam * 100.0)))
		out[-1]["unit"] = "%"
	if player.has_upgrade(&"blood_price") > 0:
		out.append(_waiting(&"blood_price", 0.0 if player.blood.is_next() else 1.0, 1.0))
	if player.has_upgrade(&"full_draw") > 0:
		# Fills while the button is held, lit at the moment to let go.
		out.append(_waiting(&"full_draw", 0.0 if player.full_draw.is_on_beat() else 1.0 - 0.99 * player.full_draw.closed(), 1.0))
	if player.crosscut.lines() > 0:
		out.append(_running(&"crosscut", player.crosscut.time_left(), Crosscut.LIFE, ENDING_SHORT, player.crosscut.lines()))
	if player.phantom.count() > 0:
		out.append(_running(&"phantom_dash", player.phantom.time_left(), PhantomDash.DELAY, 0.0, player.phantom.count()))
	if player.run_up.is_ready():
		out.append(_running(&"run_up", player.run_up.left, RunUp.TIME, ENDING_SHORT))
	if player.leak.left > 0.0:
		out.append(_running(&"fuel_leak", player.leak.left, FuelLeak.TIME, ENDING))
	if player.grudge.time_left() > 0.0:
		out.append(_running(&"grudge", player.grudge.time_left(), Grudge.TIME, ENDING))
	if player.dash_row.is_on():
		out.append(_running(&"dash_row", player.dash_row.left, DashRow.WINDOW, 0.0, DashRow.MOST - player.dash_row.used))
	if player.has_upgrade(&"backdraft") > 0:
		var heat := player.backdraft.heat
		out.append(_waiting(&"backdraft", 1.0 - float(heat) / Backdraft.NEED, 1.0))
		out[-1]["count"] = 0 if player.backdraft.is_ready() else heat
	if player.tripwires.wire_left() > 0.0:
		out.append(_running(&"tripwire", player.tripwires.wire_left(), TripWire.LIFE, ENDING))
	if player.breath.count() > 0:
		out.append(_stored(&"held_breath", player.breath.count(), 0))
	if player.has_upgrade(&"last_stand") > 0 and not hull.last_stand_used and slow != &"last_stand":
		out.append(_waiting(&"last_stand", 0.0, 1.0))
	if slow != &"":
		var left := Game.focus_left()
		_slow_total = maxf(_slow_total, left)
		out.append(_running(slow, left, _slow_total, ENDING_SHORT))
	if reflexes.adrenaline > 0.0:
		out.append(_running(&"adrenaline", reflexes.adrenaline_left, Reflexes.ADRENALINE_TIME, ENDING, int(reflexes.adrenaline), int(Reflexes.ADRENALINE_MAX)))
	if player.has_upgrade(&"nova") > 0 and reflexes.chain > 0.0:
		out.append(_running(&"nova", reflexes.chain_left, reflexes.chain_timeout, 0.6))   # the kills are shown over the ship, see ShipGauge
	if player.thrusters.follow_left > 0.0:
		out.append(_running(&"follow_up", player.thrusters.follow_left, Upgrades.FOLLOW_TIME, 0.0))
	if player.weapons.bolt_left > 0.0:
		out.append(_running(&"charged", player.weapons.bolt_left, PlayerWeapons.BOLT_TIME, ENDING))
	return out


## Something collected and kept until it is used.
func _stored(id: StringName, count: int, most: int) -> Dictionary:
	return {"id": id, "ready": count > 0, "active": false, "share": float(count) / most if most > 0 else 1.0, "ending": false, "count": count, "max": most}


## Ready, or `left` seconds of its recharge to go.
func _waiting(id: StringName, left: float, total: float) -> Dictionary:
	return {"id": id, "ready": left <= 0.0, "active": false, "share": 1.0 - left / total, "ending": false, "count": 0, "max": 0}


func _running(id: StringName, left: float, total: float, warn: float, count: int = 0, most: int = 0) -> Dictionary:
	return {"id": id, "ready": false, "active": true, "share": left / total, "ending": left < warn, "count": count, "max": most}
