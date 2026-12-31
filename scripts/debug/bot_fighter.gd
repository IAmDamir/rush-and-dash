class_name BotFighter
extends Node
## How the bot plays between bosses: it hunts the nearest ship, dashes when lined up, and picks orbs.

signal orb_picked

@onready var hands: BotHands = get_node("../Hands")

var player: Player
var orb: EncounterOrb                    ## the one it is flying at
var pick_kinds: PackedStringArray = []   ## --pick=SHOP,ARMOR: takes these stops whenever they are offered
## --mirror: take The Mirror instead of a random boss orb.
var _want_mirror: bool = "--mirror" in OS.get_cmdline_user_args()
## Thruster play is opt-in: the bot does it clumsily, which skews balance runs.
var _plain: bool = not "--thrust-setups" in OS.get_cmdline_user_args()
## --hazards: dash into every loose thing in reach while there is energy to spare.
var _plays_hazards: bool = "--hazards" in OS.get_cmdline_user_args()
var _close_in: float = 0.0   ## seconds spent looking for a thrust past the target
var patience: float = 0.3    ## seconds it looks at an orb before it goes
var _orb_wait: float = 0.0


## Full Draw: holds the button until the moment comes, and lets go then if lined up.
func holds_dash() -> bool:
	if not player.full_draw.is_drawing or not get_tree().get_nodes_in_group("boss").is_empty():
		return false
	var goal := pick_target()
	if goal == null or player.energy.pips < DashEnergy.DASH:
		return false
	var to := Geo.to(player.global_position, goal.global_position)
	var is_lined_up := to.length() < player.strength.reach() * 1.4 and player.get_forward().dot(to.normalized()) > 0.97
	return not (player.full_draw.is_on_beat() and is_lined_up) and not player.full_draw.is_spent()


## Fights `target`. `to` leads from the player to it.
func fight(target: Enemy, to: Vector3) -> void:
	if _plays_hazards and _play_hazard():
		return
	var dist := to.length()
	var dir := to / maxf(dist, 0.001)
	var blocked := target.blocks_ram(dir)
	if target.is_crippled() and not blocked and dist < 12.0:
		# One bump with the prow finishes it: save the energy.
		hands.move((dir + hands.avoid_hazards() * 1.5).normalized())
		return
	if _set_up_thrust(target, to, dist, dir, blocked) or _load_up(dist, dir):
		return
	# The full-strength part of the dash path, measured from our center.
	var length := player.strength.reach()
	var tip := player.hull_length * 0.5
	var sweet_near := tip + length * player.strength.ramp_end + 0.5
	var sweet_far := tip + length * player.strength.fade_start - 0.5

	if randf() < 0.01:
		hands.side = -hands.side
	var tangent := Geo.right_of(dir) * hands.side
	var move: Vector3
	if blocked:
		# Circle around a shielded ship to reach its flank.
		move = (tangent + dir * clampf((dist - 7.0) * 0.2, -1.0, 1.0)).normalized()
		if dist < 11.0 and player.energy.pips >= 4.0 and randf() < 0.04:
			hands.move(tangent)
			hands.thrust()
			return
	elif dist > sweet_far:
		move = dir
	elif dist < sweet_near:
		move = -dir
	else:
		move = tangent
	move = (move + hands.avoid_hazards() * 1.5).normalized()
	# Keep away from the edge.
	var flat := Geo.flat(player.global_position)
	if flat.length() > Game.ARENA_RADIUS - 5.0:
		move = (move - flat.normalized()).normalized()
	hands.move(move)

	var facing := player.get_forward().dot(dir)
	var in_sweet := dist >= sweet_near and dist <= sweet_far
	# A frantic player dashes anyway when the target is close and they're full on energy.
	var impatient := dist < sweet_near and player.energy.pips >= float(player.energy.max_pips) - 0.15
	if not blocked and facing > 0.97 and (in_sweet or impatient) and hands.can_dash():
		hands.dash()


func _play_hazard() -> bool:
	if player.energy.pips < 4.5 or player.is_dashing:
		return false
	var best: Node3D = null
	var best_d := 14.0
	for n in get_tree().get_nodes_in_group("loose"):
		var d := Geo.to(player.global_position, (n as Node3D).global_position).length()
		if d < best_d and Geo.flat((n as Node3D).global_position).length() < Game.ARENA_RADIUS - 2.0:
			best_d = d
			best = n
	if best != null:
		dash_through(best.global_position)
	return best != null


## Follow-Up: what a player does with the thrusters after a dash.
## Returns true if it used this frame.
func use_thrusters() -> bool:
	if _plain:
		return false
	if player.has_upgrade(&"follow_up") > 0 and not player.is_dashing and player.thrusters.follow_left > 0.0 and get_tree().get_nodes_in_group("boss").is_empty():
		var goal := pick_target()
		if goal != null:
			var to := goal.global_position - player.global_position
			hands.move(to.normalized() if to.length() > 8.0 else -to.normalized())
			hands.thrust()
			return true
	return false


## Cards that a thrust loads: sidestep first while there is energy to spare for the dash after it.
func _load_up(dist: float, dir: Vector3) -> bool:
	if player.is_boosting or player.energy.pips < 4.0 or dist > 16.0:
		return false
	if player.bay.placed() >= player.bay.drones.size() or randf() > 0.12:
		return false
	hands.move((Geo.right_of(dir) * hands.side + hands.avoid_hazards() * 1.5).normalized())
	hands.thrust()
	return true


## With Slipstream: thrust past a ship first, then dash it.
## Returns true if it used this frame.
func _set_up_thrust(target: Enemy, to: Vector3, dist: float, dir: Vector3, blocked: bool) -> bool:
	var sets_up := player.has_upgrade(&"slipstream") > 0
	if _plain or not sets_up or player.is_dashing:
		return false
	if player.is_boosting:
		return true   # a dash now would cut the thrust short
	# A thrust that slips past: beside the ship, not into it, and beyond it.
	# The pass pays the thrust back, so three pips still leave a full dash.
	if player.energy.pips < 3.0 or target is Drone or blocked:
		_close_in = 0.0
		return false
	_close_in += get_physics_process_delta_time()
	for i in 8:
		var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 8.0)
		var along := to.dot(way)
		var aside := (to - way * along).length() - target.hit_radius()
		if along > 0.8 and along < 5.2 and aside > 1.5 and aside < 3.2:
			hands.move(way)
			hands.thrust()
			_close_in = 0.0
			return true
	if _close_in > 0.8 or dist > 9.0:
		return false   # no way past: dash it the plain way
	hands.move(((dir if dist > 6.2 else -dir if dist < 4.6 else Geo.right_of(dir) * hands.side) + hands.avoid_hazards() * 1.5).normalized())
	return true


## Nearest enemy, with shielded ships counted as farther away while their shield faces us.
func pick_target() -> Enemy:
	# Harpooned: the tether ship is the priority (and dashes at it are full power).
	for n in get_tree().get_nodes_in_group("tether_ships"):
		var t := n as Enemy
		if t != null and not t.is_dead and player.tether.is_held_by(t):
			return t
	var best: Enemy = null
	var best_score := INF
	for e in Enemy.alive(self):
		if not e.can_be_hurt():
			continue
		var to := Geo.to(player.global_position, e.global_position)
		var score := to.length()
		if e.blocks_ram(to.normalized()):
			score += 10.0
		if e.is_crippled():
			score -= 4.0
		if score < best_score:
			best_score = score
			best = e
	return best


## Between stops: pick a random orb and dash through it.
func fly_to_orb() -> void:
	var ready: Array[EncounterOrb] = []
	for n in get_tree().get_nodes_in_group("encounter_orbs"):
		if (n as EncounterOrb).is_ready():
			ready.append(n)
	if ready.is_empty() or ready.size() < get_tree().get_nodes_in_group("encounter_orbs").size():
		return   # wait until all have appeared
	if not is_instance_valid(orb) or not orb in ready:
		orb = ready[Game.run.rng.randi() % ready.size()]
		# Like a sensible player: badly hurt, take the repair dock (or a shop's hull patch).
		if player.hull.health < player.hull.max_health * 0.5:
			for wanted: int in [Encounters.Kind.SHOP, Encounters.Kind.REPAIR]:
				for o in ready:
					if o.offer.kind == wanted and (wanted == Encounters.Kind.REPAIR or Game.run.scrap >= 30):
						orb = o
		for o in ready:
			if Encounters.Kind.keys()[o.offer.kind] in pick_kinds:
				orb = o
			if _want_mirror and o.offer.kind == Encounters.Kind.MIRROR:
				orb = o
		_orb_wait = patience
		orb_picked.emit()
	player.aim.override = orb.global_position
	_orb_wait -= get_physics_process_delta_time()
	if _orb_wait <= 0.0:
		dash_through(orb.global_position)


## Lines up with a spot one dash away and dashes through it.
func dash_through(at: Vector3) -> void:
	player.aim.override = at
	var to := Geo.to(player.global_position, at)
	if to.length() < 5.0:
		hands.move(-to.normalized())
	elif to.length() > 11.0:
		hands.move(to.normalized())
	if to.length() >= 4.5 and to.length() < 12.0 and player.get_forward().dot(to.normalized()) > 0.97 and hands.can_dash():
		hands.dash()
