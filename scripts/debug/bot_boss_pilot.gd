class_name BotBossPilot
extends Node
## How the bot fights bosses: it stands where the attack goes and dashes on blue, or gets out of
## its way, then goes from part to part. Like a person it sometimes gets the moment wrong.
##  --no-clash    it only ever dodges
##  --sure-clash  it never misses the moment

@onready var hands: BotHands = get_node("../Hands")

var player: Player
var watched: TornBoss
var _never: bool = "--no-clash" in OS.get_cmdline_user_args()
var _sure: bool = "--sure-clash" in OS.get_cmdline_user_args()
var _clash_planned: bool = false
var _clash_try: bool = false
var _clash_gap: float = 0.0
var _react: float = 0.0
var _blue_seen: float = 0.0      ## seconds the blue light has been on
var _blue_react: float = 0.2


func boss_left() -> float:
	return watched.health / watched.max_health if is_instance_valid(watched) else 0.0


func fight(boss: TornBoss) -> void:
	if watched != boss:
		watched = boss
		# Boss messages (copied powers, clashes) go to the log.
		boss.announced.connect(func(text: String) -> void: print("BOSS_SAYS ", text))
	if boss is Dreadnought:
		_dreadnought(boss as Dreadnought)
	elif _tear_apart(boss):
		return
	elif boss is Mirror:
		_mirror(boss as Mirror)
	elif boss is Weaver:
		_weaver(boss as Weaver)
	elif boss is Furnace:
		_furnace(boss as Furnace)
	elif boss is Lodestone:
		_lodestone(boss as Lodestone)
	elif boss is Wyrm:
		_wyrm(boss as Wyrm)


## The part of a torn boss: from one to the next like a person, with a beat to find each.
## Returns false if the boss is not open.
func _tear_apart(boss: TornBoss) -> bool:
	if not boss.is_open():
		return false
	var length := player.strength.reach()
	var tip := player.hull_length * 0.5
	var near := 0.6
	var far := DashStrength.BLINK_REACH - 6.0
	if not boss.lets_blink():
		near = tip + length * player.strength.ramp_end + 0.3
		far = tip + length * player.strength.fade_start - 0.3
	var best := -1
	var best_d := INF
	for i in boss.exposed_points():
		var d := absf(boss.point_position(i).distance_to(player.global_position) - (near + far) * 0.5)
		if d < best_d:
			best_d = d
			best = i
	if best < 0:
		return false
	var to := Geo.to(player.global_position, boss.point_position(best))
	var dist := to.length()
	var dir := to.normalized()
	player.aim.override = boss.point_position(best)
	_react = maxf(_react - get_physics_process_delta_time() / maxf(Engine.time_scale / Game.base_time_scale, 0.05), 0.0)
	if dist >= near and dist <= far and player.get_forward().dot(dir) > 0.97 and hands.can_dash() and _react <= 0.0:
		hands.dash()
		_react = randf_range(0.2, 0.6)
	hands.move_inside(dir if dist > far else (-dir if dist < near else Vector3.ZERO))
	return true


## Once per attack: does it go for the clash, and how wrong is its timing? Returns seconds off.
func _plan_clash(attack: bool, spread: float) -> float:
	if attack and not _clash_planned:
		_clash_planned = true
		_clash_try = not _never and player.energy.charge >= 0.7
		_clash_gap = 0.0 if _sure else randfn(0.0, spread)
	elif not attack:
		_clash_planned = false
	return _clash_gap


## Dashes once the blue light has been on for as long as a person needs to see it.
func _dash_on_blue(boss: TornBoss) -> void:
	if not boss.clash_now(player) or not _clash_try:
		_blue_seen = 0.0
		return
	if _blue_seen == 0.0:
		_blue_react = 0.1 if _sure else clampf(randfn(0.38, 0.14), 0.18, 0.9)
	_blue_seen += get_physics_process_delta_time()
	if _blue_seen >= _blue_react and hands.can_dash():
		hands.dash()


## The Dreadnought: step out of its lanes, and dash into the charge whose lane turns blue.
## Like a person it sometimes gets the moment wrong (--no-clash: it only ever dodges,
## --sure-clash: it never misses the moment).
func _dreadnought(boss: Dreadnought) -> void:
	var length := player.strength.reach()
	var tip := player.hull_length * 0.5
	var near := tip + length * player.strength.ramp_end + 0.3
	var far := tip + length * player.strength.fade_start - 0.3
	var from_boss := Geo.to(boss.global_position, player.global_position)
	var can_dash := hands.can_dash()
	var move := Vector3.ZERO
	var fights := boss.mode == TornBoss.Mode.FIGHT
	var charging := fights and boss.state != Dreadnought.State.DRIFT
	if charging and boss.state == Dreadnought.State.AIM and not _clash_planned:
		_clash_planned = true
		_clash_try = not _never and player.energy.charge >= 0.7
	elif not charging:
		_clash_planned = false
	if charging:
		var f := -boss.global_basis.z
		var bow := boss.nose()
		var rel := Geo.to(bow, player.global_position)
		var off := rel - f * rel.dot(f)
		player.aim.override = bow - f * 4.0
		if _clash_try and boss.clash_ready(player):
			if off.length() > 0.6:
				move = -off.normalized()
			_dash_on_blue(boss)
		elif boss.state == Dreadnought.State.AIM and boss._state_left > boss._lock_time:
			move = Geo.right_of(f) * hands.side * 0.5   # nobody knows yet which one it is
		elif rel.dot(f) > 0.0 and off.length() < 7.5:
			move = off.normalized() if off.length() > 0.3 else Geo.right_of(f)
	else:
		var in_run := boss.lies_low()
		var open := boss.is_open()
		if in_run:
			near = 0.6   # on the deck nothing is too close
		var best := -1
		var best_d := INF
		for i in boss.exposed_points():
			var d := absf(boss.point_position(i).distance_to(player.global_position) - (near + far) * 0.5)
			if d < best_d:
				best_d = d
				best = i
		if best >= 0 and open:
			var to := Geo.to(player.global_position, boss.point_position(best))
			player.aim.override = boss.point_position(best)
			var dist := to.length()
			var dir := to.normalized()
			move = dir if dist > far else (-dir if dist < near else Vector3.ZERO)
			# A beat to find the next part, as a person needs.
			_react = maxf(_react - get_physics_process_delta_time() / maxf(Engine.time_scale / Game.base_time_scale, 0.05), 0.0)
			if dist >= near and dist <= far and player.get_forward().dot(dir) > 0.97 and can_dash and _react <= 0.0:
				hands.dash()
				_react = randf_range(0.2, 0.6)
			if in_run:
				hands.move(move)
				return
		else:
			player.aim.override = boss.global_position
			move = from_boss.normalized() if from_boss.length() < 17.0 else Geo.right_of(from_boss).normalized() * hands.side
	for z in boss.guns.pending_zones:
		move += hands.repel(z, 4.0) * 2.0
	move += hands.avoid_hazards() * 1.5
	var flat := Geo.flat(player.global_position)
	if flat.length() > Game.ARENA_RADIUS - 4.0:
		move -= flat.normalized()
	if move.length() > 0.1:
		hands.move(move.normalized())


## The Mirror: step out of its lanes, and meet the dash whose lane turns blue.
func _mirror(m: Mirror) -> void:
	var rel := Geo.to(m.global_position, player.global_position)
	var attack := m.mode == TornBoss.Mode.FIGHT and (m.state == Mirror.State.AIM or m.state == Mirror.State.DASH)
	_plan_clash(attack, 0.0)
	player.aim.override = m.global_position
	var move := Geo.right_of(rel).normalized() * hands.side * 0.6
	if rel.length() > 11.0:
		move = -rel.normalized()
	elif rel.length() < 8.0:
		move = rel.normalized()
	if attack:
		var f := -m.global_basis.z
		var off := rel - f * rel.dot(f)
		if _clash_try and m.clash_ready(player):
			move = -off.normalized() if off.length() > 0.7 else Vector3.ZERO
			_dash_on_blue(m)
		elif off.length() < 4.6 and rel.dot(f) > -2.0:
			move = off.normalized() if off.length() > 0.3 else Geo.right_of(f) * hands.side
	hands.move_inside(move + hands.avoid_hazards() + hands.avoid_shots())


## The Weaver: let the beams come and dash out on blue, or slip through them with a thrust.
func _weaver(w: Weaver) -> void:
	var at := player.global_position
	var closing := w.mode == TornBoss.Mode.FIGHT and w.state == Weaver.State.TIGHTEN
	_plan_clash(closing, 0.0)
	var move := Vector3.ZERO
	if closing:
		var near := Vector3.INF
		for l in w.links:
			var p := l.closest(at)
			if near == Vector3.INF or p.distance_to(at) < near.distance_to(at):
				near = p
		var to := Geo.to(at, near)
		player.aim.override = at + to.normalized() * 10.0
		move = -to.normalized() if to.length() < 3.5 else Vector3.ZERO
		if _clash_try:
			_dash_on_blue(w)
		elif w._state_left < 0.45 and player.energy.charge >= player.thrusters.cost and not player.is_boosting:
			hands.move(to.normalized())
			hands.thrust()
			return
	else:
		player.aim.override = w.global_position
		var away := Geo.to(w.global_position, at)
		if w.mode == TornBoss.Mode.FIGHT:
			var off := Geo.to(w.view_point(), at)   # the web burns outside the triangle
			move = -off.normalized() if off.length() > 3.0 else Geo.right_of(away).normalized() * hands.side
		else:
			move = away.normalized() if away.length() < 5.0 else Geo.right_of(away).normalized() * hands.side
		move += hands.avoid_hazards() * 1.5 + hands.avoid_shots()
		for i in Weaver.SHIPS:   # a thrust slips through a thread that sweeps closer
			var t := w._threads[i]
			var gap := Geo.to(at, t.closest(at))
			if t.mode == EnergyBeam.Mode.ON and gap.length() < 2.3 and gap.dot(w._drift[i]) < 0.0 and player.energy.charge >= player.thrusters.cost and not player.is_boosting:
				hands.move(gap.normalized())
				hands.thrust()
				return
	hands.move_inside(move)


## The Furnace: wait at an open side and dash in as the fire bursts, or keep out of its lanes.
func _furnace(f: Furnace) -> void:
	var rel := Geo.to(f.global_position, player.global_position)
	var dist := rel.length()
	var out := rel / maxf(dist, 0.001)
	var stoking := f.mode == TornBoss.Mode.FIGHT and f.state == Furnace.State.STOKE
	var dragging := f.mode == TornBoss.Mode.FIGHT and f.state in [Furnace.State.INHALE, Furnace.State.WHIRL]
	_plan_clash(stoking, 0.0)
	player.aim.override = f.global_position
	var move := -out if dist > 14.0 else (out if dist < 10.0 else Geo.right_of(out) * hands.side * 0.6)
	if stoking or dragging or f.mode == TornBoss.Mode.FIGHT and f.state == Furnace.State.FLARE:
		var best := f.side_dir(0)
		for i in (Furnace.PLATES if dragging else Furnace.SIDES):   # embers fly where the plates were
			if f.is_side_open(i) and f.side_dir(i).dot(out) > best.dot(out):
				best = f.side_dir(i)
		var spot := f.global_position + best * 10.5
		if _clash_try and stoking:
			var to := Geo.to(player.global_position, spot)
			# Around the ring, not through it.
			move = to.normalized() if to.length() > 0.8 else Vector3.ZERO
			if dist < 9.0:
				move += out
			_dash_on_blue(f)
		elif dragging:
			# No embers fly out of the gaps: stay in front of the nearest one, and turn with it.
			best = best.rotated(Vector3.UP, -f._spin_now * 0.35)
			var side := rel - best * rel.dot(best)
			move = -side.normalized() if side.length() > 1.0 else Vector3.ZERO
		else:
			var off := rel - best * rel.dot(best)
			if off.length() < 3.8:
				move = off.normalized() if off.length() > 0.3 else Geo.right_of(best)
	for z in f.guns.pending_zones:
		move += hands.repel(z, 4.2) * 2.5
	hands.move_inside(move + hands.avoid_hazards() * 1.5 + (Vector3.ZERO if stoking and _clash_try else hands.avoid_shots()))


## The Lodestone: send the boulder back, and leave the lanes of the red rocks.
func _lodestone(b: Lodestone) -> void:
	var at := player.global_position
	var rel := Geo.to(b.global_position, at)
	var rally := b.mode == TornBoss.Mode.FIGHT and b.state == Lodestone.State.RALLY
	_plan_clash(rally, 0.0)
	var move := -rel.normalized() if rel.length() > 19.0 else (rel.normalized() if rel.length() < 14.0 else Geo.right_of(rel).normalized() * hands.side * 0.6)
	if b.mode == TornBoss.Mode.FIGHT and b.state == Lodestone.State.SPREAD:
		move = rel.normalized() if rel.length() < 24.0 else Vector3.ZERO
	player.aim.override = b.global_position
	var red: FloatingRock = null
	for n in get_tree().get_nodes_in_group("rocks"):
		var rock := n as FloatingRock
		var off := Geo.to(at, rock.global_position)
		if rock.is_boulder:
			continue
		if rock.hostile and rock.linear_velocity.dot(-off) > 0.0:
			if red == null or off.length() < red.global_position.distance_to(at):
				red = rock
		elif not rock.hostile and off.length() < rock.radius + 3.0:
			move -= off.normalized() * 1.5
	var dir := red.linear_velocity.normalized() if red != null else Vector3.ZERO
	if red == null and not b._aimed.is_empty() and is_instance_valid(b._aimed[0].rock):
		red = b._aimed[0].rock
		dir = b._aimed[0].dir
	var ball := b._boulder if is_instance_valid(b._boulder) and not b._boulder.returned else null
	var tries := ball != null and _clash_try and player.energy.charge >= 0.95
	if tries:
		player.aim.override = ball.global_position
		_dash_on_blue(b)
	if red == null and ball != null and not tries:
		red = ball
		dir = b._boulder_dir
	if red != null:
		var off := Geo.to(red.global_position, at)
		off -= dir * off.dot(dir)
		if off.length() < red.radius + 2.6:
			move = hands.keep_going(Geo.right_of(dir))   # it aims a little ahead: never turn back
	elif tries:
		move = Vector3.ZERO
	hands.move_inside(move + (Vector3.ZERO if tries and red == null else hands.avoid_shots()))


## The Wyrm: into the lane of the marked train, out of the lanes of the others.
func _wyrm(w: Wyrm) -> void:
	var at := player.global_position
	var attack := w.mode == TornBoss.Mode.FIGHT and w.state != Wyrm.State.REST
	var wrong := _plan_clash(attack, 0.17)
	var move := -at.normalized() if at.length() > 8.0 else Vector3.ZERO
	var goal: Wyrm.Train = w.lit if _clash_try and attack else null
	if attack:
		move = Vector3.ZERO
		if goal != null:
			var rel := Geo.to(goal.from, at)
			var off := rel - goal.dir * rel.dot(goal.dir)
			if off.length() > 0.6:
				move = -off.normalized()
			player.aim.override = at - goal.dir * 10.0
			for t in w.trains:   # along the lane, out of the way of the others
				var past := Geo.to(t.from, at)
				var beside := past - t.dir * past.dot(t.dir)
				if t != goal and t.runs and beside.length() < 4.0 and past.dot(t.dir) > t.gone - 8.0:
					move += goal.dir * (1.0 if beside.dot(goal.dir) > 0.0 else -1.0)
			var gap := rel.dot(goal.dir) - goal.gone - Wyrm.NOSE - player.hull_length * 0.5
			var speed := w.lunge_speed[w.phase]
			if w.state == Wyrm.State.LUNGE and goal.delay <= 0.0 and gap > 0.0 and gap < 12.0 + wrong * speed and off.length() < 3.0 \
					and hands.can_dash() and player.get_forward().dot(-goal.dir) > 0.9:
				hands.dash()
		else:
			for t in w.trains:
				if not t.runs:
					continue
				var rel := Geo.to(t.from, at)
				var off := rel - t.dir * rel.dot(t.dir)
				if off.length() < 3.7 and rel.dot(t.dir) > t.gone - 10.0:
					move += off.normalized() if off.length() > 0.3 else Geo.right_of(t.dir)
	else:
		player.aim.override = Vector3.ZERO
	for coil in w.coils:
		if coil.is_shown() and coil.aside_of(at).length() < 4.6:
			move += coil.aside_of(at).normalized() * (0.7 if goal != null else 1.6)
	for rider in w.outriders:
		if rider.is_out and rider.bites and rider.aside_of(at).length() < 4.0:
			move += rider.aside_of(at).normalized()
	for z in w.guns.pending_zones:
		move += hands.repel(z, 3.6) * 2.0
	hands.move_inside(move + hands.avoid_hazards() * (0.4 if goal != null else 1.5) + hands.avoid_shots() * (0.5 if goal != null else 1.0))
