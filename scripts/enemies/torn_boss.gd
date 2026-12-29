class_name TornBoss
extends Boss
## A boss you take apart in unbroken runs of dashes. Every sector boss is one.
##  CLASH  Each boss has one moment in its attack that a dash breaks: it shows the blue light.
##         Every clash takes one layer of its guard, for good. While layers are left it is
##         thrown back, its power out, and comes right again: a rally, each time quicker.
##  RUN    With the last layer gone time slows and the parts of its current stage light up. One
##         dash hits one part, the one you aim at. A perfect hit pays the charge back. A dash
##         that hits nothing, or waiting too long, ends the run.
##  TEAR   A part that breaks is gone for good, together with the attack it powered.
## There is no other health: with the last part the boss is gone. Whoever only dodges still
## gets it half open now and then.
## A boss says what is special about it: its stages, its attack, its clash, and what its body
## does during a run.

const BULLET_SCENE: PackedScene = preload("res://scenes/enemies/enemy_bullet.tscn")
const HOT := Color(1.0, 0.5, 0.22)
## What a person needs to see something and act on it. No boss may give less:
const MIN_BLUE := 0.65      ## seconds the blue light shows before the attack lands
const MIN_STUN := 2.6       ## seconds it lies half open
const MIN_RUN := 1.8        ## seconds to start the first dash of a run
const MIN_GAP := 1.25       ## and every next one
const OPEN := StateLook.DASH_BLUE         ## dash into it now

## FIGHT: its own attacks. RUN: open. STAGGER: a clash left some guard. REEL: it shakes the
## player off. STUNNED: half open. BREAKING: a stage is gone. DYING: the last part is gone.
enum Mode { FIGHT, RUN, STAGGER, REEL, STUNNED, BREAKING, DYING }

@export var part_health: float = 90.0
@export var core_health: float = 400.0
@export var run_time: float = 1.7            ## seconds to start the first dash of a run
@export var run_gap: float = 1.2             ## seconds to start the next one
@export var stun_time: float = 2.2
@export var stagger_time: float = 1.0        ## without power after a clash that left some guard
@export var quiet_time: float = 1.3          ## its guns hold fire this long after you cross its hull
@export var run_multiplier: float = 1.5
@export var stunned_multiplier: float = 0.42
@export var guarded_multiplier: float = 0.25
@export var guard_floor: float = 0.2         ## share of a part's hull that only an open boss can lose
@export var other_damage_multiplier: float = 0.6   ## crashes, blasts, shots
@export var weak_clash_damage: float = 12.0
@export var guard_layers: Array[int] = [1, 2, 3]   ## by stage

var mode: Mode = Mode.FIGHT
var phase: int = 0            ## stage, 0-based
var run_hits: int = 0         ## parts hit in this run
var guard: int = 1            ## clashes still needed to break its guard
var rally: int = 0            ## clashes in a row
## Where something is about to land (for the autopilot).
var pending_zones: Array[Vector3] = []
var color: Color = HOT        ## of its lights and blasts
var far_clash: bool = false   ## the clash lands far from the player, who is not thrown about
var far_view: float = 1.32    ## how far the camera pulls back while it attacks

var _parts: Array[Dictionary] = []   # see _add_part
var _mode_left: float = 0.0
var _run_left: float = 0.0
var _dash_in_run: bool = false
var _dash_scored: bool = false
var _target: int = -1                ## the one part a dash hits: the one aimed at, fixed when it starts
var _paid_dash: int = -1             ## the player's dash that already got its charge back
var _age: float = 0.0
var _power: float = 1.0              ## how bright its lights burn, 0 = knocked out
var _restart: float = 0.0            ## seconds left of the flicker with which they come back
var _spark_timer: float = 0.0
var _quiet: float = 0.0
var _explained: bool = false
var _brace_left: float = 0.0
var _began_blue: bool = false        ## the player's dash began while the blue light was bright: it counts


func _ready() -> void:
	stun_time = maxf(stun_time, MIN_STUN)
	run_time = maxf(run_time, MIN_RUN)
	run_gap = maxf(run_gap, MIN_GAP)
	part_health *= health_multiplier
	core_health *= health_multiplier
	super._ready()
	max_health = _total_health()
	health = max_health
	_set_guard(guard_layers[0])


# --- What a boss fills in ---------------------------------------------------------------

## The parts of every stage: [[index, ...], ...].
func stages() -> Array:
	return []


## Its own attacks and movement, up to the clash.
func _fight(_delta: float, _player: Player) -> void:
	pass


## Every frame, whatever it is doing: lights, lanes, moving parts.
func _show(_delta: float) -> void:
	pass


## Movement while it is open, stunned or shaken.
func _hold(_delta: float) -> void:
	_steer(Vector3.ZERO, 3.5)
	angular_velocity.y = 0.0


## True while a dash started right now would be a clash.
func clash_now(_player: Player) -> bool:
	return false


## True if a point lies on its body, with some margin.
func covers(at: Vector3, margin: float) -> bool:
	var d := at - global_position
	d.y = 0.0
	return d.length() < hit_radius() + margin


## What to look at besides the player: usually the boss.
func view_point() -> Vector3:
	return global_position


## The guard layer that just broke comes off, or new ones slide on.
func _show_guard() -> void:
	pass


## The run begins: the body opens up.
func _on_open(_player: Player) -> void:
	pass


## A dash of the run hit part `i`.
func _on_run_hit(_i: int, _player: Player) -> void:
	pass


## The run is over: the body closes.
func _on_closed(_player: Player) -> void:
	pass


## A stage is gone, `phase` is the new one.
func _on_stage(_player: Player) -> void:
	pass


## Back to its own attacks after a run, a stun or a broken stage.
func _resume() -> void:
	pass


## The next attack of a rally, right after the power came back.
func _again() -> void:
	_resume()


## One line for the first seconds of the fight.
func hint() -> String:
	return ""


## Name of the stage and what to do, e.g. "REACTOR OPEN  ·  DASH INTO ITS CHARGE".
func fight_text() -> String:
	return ""


## A random point on its body, for blasts and sparks.
func body_point() -> Vector3:
	return global_position + Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) * hit_radius()


# --- What the player and HUD ask --------------------------------------------------------

func is_huge() -> bool:
	return true


## During a run the player's dashes end at the part instead of flying on past it.
func lets_land() -> bool:
	return mode == Mode.RUN


func is_open() -> bool:
	return mode == Mode.RUN or mode == Mode.STUNNED or mode == Mode.STAGGER


func alive(i: int) -> bool:
	return _parts[i].hp > 0.0


func alive_of(which: Array) -> int:
	var n := 0
	for i: int in which:
		n += int(alive(i))
	return n


func exposed_points() -> Array[int]:
	var out: Array[int] = []
	if mode == Mode.BREAKING or mode == Mode.DYING or is_dead:
		return out
	for i: int in stages()[phase]:
		if alive(i):
			out.append(i)
	return out


func dash_points(_player: Player) -> Array[int]:
	var out: Array[int] = []
	if _target in exposed_points():
		out.append(_target)
	return out


func on_dash_start(player: Player) -> void:
	_target = _aimed_part(player)
	_began_blue = clash_now(player)
	# An early dash on blue ends before the attack arrives. It still counts: the prow stays set.
	_brace_left = MIN_BLUE + 0.25 if _began_blue else 0.0
	if _began_blue:
		player.make_safe(_brace_left)


## True while the player's prow is set against its attack: in a dash, or right after one that
## began on blue.
func striking(player: Player) -> bool:
	return player.is_dashing or (_began_blue and _brace_left > 0.0)


## Of the parts a dash started now would touch, the one closest to the aim point.
func _aimed_part(player: Player) -> int:
	var best := -1
	var best_d := INF
	for i in exposed_points():
		if not player.dash_would_touch(point_position(i), point_radius(i)):
			continue
		var d := point_position(i).distance_to(player.aim_point())
		if d < best_d:
			best_d = d
			best = i
	return best


func point_position(i: int) -> Vector3:
	var p := (_parts[i].on as Node3D).global_transform * (_parts[i].pos as Vector3)
	p.y = 0.0
	return p


func point_radius(i: int) -> float:
	return _parts[i].radius


func dash_bonus() -> float:
	match mode:
		Mode.RUN:
			return run_multiplier
		Mode.STUNNED, Mode.STAGGER:
			return stunned_multiplier
	return guarded_multiplier


## The hull of every part, by stage, for the boss bar: [[share left, ...], ...]
func bar_parts() -> Array:
	return stages().map(func(stage: Array) -> Array:
		return stage.map(func(i: int) -> float: return _parts[i].hp / _parts[i].max))


func bar_stage() -> int:
	return phase


func status_text() -> String:
	match mode:
		Mode.RUN:
			return "TEAR IT APART" + ("  ·  RUN x%d" % run_hits if run_hits > 0 else "")
		Mode.STUNNED:
			return "STUNNED  ·  PARTS HALF OPEN"
		Mode.STAGGER:
			return "ARMOR STRIPPED  ·  POWER OUT"
		Mode.BREAKING:
			return "ARMOR BREAKING"
		Mode.DYING:
			return "DESTROYED"
	if rally > 0:
		return "AGAIN  ·  %d MORE TO BREAK ITS GUARD" % guard
	return fight_text()


func _current_look() -> StringName:
	match mode:
		Mode.RUN:
			return &"broken"
		Mode.STAGGER, Mode.BREAKING:
			return &"dark"
		Mode.DYING:
			return &""
	return super._current_look()


# --- Parts -------------------------------------------------------------------------------

## Registers part number _parts.size(). `on`: the node it moves with. `pos`: its place there.
## `nodes`: the meshes that fly off with it. `glow`: its light.
func _add_part(on: Node3D, pos: Vector3, radius: float, hp: float, nodes: Array, glow: StandardMaterial3D, lift: float = 1.4) -> void:
	# A ring floats over every part that can be hit right now.
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = radius - 0.17
	torus.outer_radius = radius
	torus.rings = 28
	torus.ring_segments = 4
	ring.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	ring.material_override = mat
	ring.position = Vector3(pos.x, lift, pos.z)
	ring.visible = false
	on.add_child(ring)
	# Filled while a dash from here reaches it with full strength.
	var fill := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = radius - 0.17
	disc.bottom_radius = radius - 0.17
	disc.height = 0.02
	disc.radial_segments = 28
	fill.mesh = disc
	var fill_mat := mat.duplicate() as StandardMaterial3D
	fill.material_override = fill_mat
	ring.add_child(fill)
	_parts.append({"on": on, "pos": pos, "radius": radius, "hp": hp, "max": hp, "nodes": nodes,
		"glow": glow, "lit": glow.albedo_color, "ring": ring, "ring_mat": mat, "fill": fill, "fill_mat": fill_mat})


## The player's dash cut part `i`. Returns true if that tore it off.
func hit_point(i: int, amount: float) -> bool:
	return _hurt_part(i, amount, true)


## Only a dash into an open boss tears a part off. Everything else leaves the guard_floor.
func _hurt_part(i: int, amount: float, by_dash: bool) -> bool:
	if amount <= 0.0 or not i in exposed_points():
		return false
	var p := _parts[i]
	var before: float = p.hp
	var least := 0.0 if by_dash and is_open() else minf(guard_floor * float(p.max), before)
	p.hp = maxf(before - amount, least)
	health = _total_health()
	_flash()
	var broke: bool = p.hp <= 0.0
	if broke:
		_tear(i)
		if exposed_points().is_empty() and mode != Mode.BREAKING and mode != Mode.DYING:
			if phase == stages().size() - 1:
				_start_death()
			else:
				_next_stage()
	status_changed.emit()
	return broke


## Called by the player's dash right after it hit part `i`.
func on_dash_hit(i: int, perfect: bool, player: Player) -> void:
	if _run_left <= 0.0:
		return   # not in a run (a run that this very hit finished still counts)
	_dash_scored = true
	run_hits += 1
	player.stats["run_hits"] = int(player.stats.get("run_hits", 0)) + 1
	player.stats["best_tear"] = maxi(int(player.stats.get("best_tear", 0)), run_hits)
	Sound.play(&"chain", null, 0.0, 1.0 + 0.1 * mini(run_hits, 10))
	Fx.warp(player.global_position, 6.0, 1.4, 0.35)
	if perfect and _paid_dash != int(player.stats.dashes):
		_paid_dash = int(player.stats.dashes)
		player.refund_dash(1.0)
	# It lands there, ready to turn to the next part.
	player.stop_dash(player.dash_direction() * 12.0)
	if mode == Mode.RUN:
		_on_run_hit(i, player)
	status_changed.emit()


func _total_health() -> float:
	var sum := 0.0
	for p in _parts:
		sum += p.hp
	return sum


func take_ram(damage: float, _knockback: Vector3, cause: StringName = &"ram") -> bool:
	return take_damage(damage, cause)


## Anything other than the dash (rocks, crashing ships, blasts, shots) chips the weakest part.
func take_damage(amount: float, _cause: StringName = &"damage") -> bool:
	var idx := -1
	for i in exposed_points():
		if _parts[i].hp > guard_floor * float(_parts[i].max) and (idx < 0 or _parts[i].hp < _parts[idx].hp):
			idx = i
	if idx >= 0 and amount > 0.0:
		_hurt_part(idx, amount * other_damage_multiplier, false)
	return false


func shown_damage(amount: float) -> float:
	return amount * other_damage_multiplier


## The part flies off with the attack it powered.
func _tear(i: int) -> void:
	var pos := point_position(i)
	(_parts[i].ring as Node3D).visible = false
	_break_armor_layer(_parts[i].nodes)
	Sound.play(&"tear", pos)
	Fx.burst(self, pos, color, 34, 17.0, 0.3)
	Fx.ring(self, pos, color.lerp(Color.WHITE, 0.3), 6.5, 0.4)
	Fx.flash(self, pos, color, 3.5, 10.0, 0.4)
	Game.shake(0.6)


# --- The fight -----------------------------------------------------------------------------

func _ai(delta: float) -> void:
	_age += delta
	var player := Game.player as Player
	_run_lights(delta)
	_show_parts()
	_show(delta)
	if mode == Mode.BREAKING or mode == Mode.DYING or not is_instance_valid(player) or player.is_dead:
		_hold(delta)
		return
	_mode_left -= delta
	_quiet = maxf(_quiet - delta, 0.0)
	_brace_left = maxf(_brace_left - delta, 0.0)
	if player.is_dashing and mode != Mode.RUN and covers(player.global_position, 1.0):
		# Whoever cuts across the hull is not shot in the back for it.
		_quiet = quiet_time
		_clear_shots(4.0)
	_frame_view(player)
	if not _explained and _age > 0.3:
		_explained = true
		if hint() != "":
			announced.emit(hint())
	match mode:
		Mode.FIGHT:
			_fight(delta, player)
		Mode.RUN:
			_hold(delta)
			_run(delta, player)
		Mode.REEL:
			_hold(delta)
			# It waits until the player is off its hull, but not for long.
			if _mode_left <= 0.0 and (_mode_left < -2.0 or not covers(player.global_position, 1.8)):
				_back_to_fight()
		Mode.STAGGER:
			_hold(delta)
			if _mode_left <= 0.0:
				_set_mode(Mode.FIGHT)
				_again()
		Mode.STUNNED:
			_hold(delta)
			if _mode_left <= 0.0:
				_power_back()
				_back_to_fight()


func _back_to_fight() -> void:
	rally = 0
	_set_mode(Mode.FIGHT)
	_resume()


func _set_mode(next: Mode, duration: float = 0.0) -> void:
	mode = next
	_mode_left = duration
	status_changed.emit()


## Dodged for long enough, or it crashed: its parts are half open for a moment.
func _stun() -> void:
	rally = 0
	_set_mode(Mode.STUNNED, stun_time)


## Keeps both ships in view: the attack has to be seen coming. A run moves in closer.
func _frame_view(player: Player) -> void:
	var cam := Game.camera as FollowCamera
	if cam == null:
		return
	var to := view_point() - player.global_position
	to.y = 0.0
	var near := mode == Mode.RUN or mode == Mode.BREAKING
	cam.frame_offset = (to * (0.35 if near else 0.45)).limit_length(5.0 if near else 11.0)
	cam.view_scale = 1.05 if near else far_view


func _exit_tree() -> void:
	if is_instance_valid(Game.camera):
		var cam := Game.camera as FollowCamera
		cam.frame_offset = Vector3.ZERO
		cam.view_scale = 1.0


## A hull this big would white out the screen with the usual flash.
func _flash() -> void:
	if _hull_material == null:
		return
	_hull_material.emission_enabled = true
	_hull_material.emission = Color(0.6, 0.85, 1.0)
	_hull_material.emission_energy_multiplier = 0.45
	var tw := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_property(_hull_material, "emission_energy_multiplier", 0.0, 0.15)


# --- Clash -----------------------------------------------------------------------------------

## The player's dash broke its attack at `at`. `forward`: the way the attack was going.
func _land_clash(player: Player, at: Vector3, forward: Vector3) -> void:
	guard -= 1
	_brace_left = 0.0
	_show_guard()
	Sound.play(&"tear", at)
	player.stats["clashes"] = int(player.stats.get("clashes", 0)) + 1
	if guard > 0:
		_throw_back(player, at, forward)
	else:
		_break_open(player, at, forward)


## Some layers are left: both are thrown back, and it comes right again.
func _throw_back(player: Player, at: Vector3, forward: Vector3) -> void:
	rally += 1
	if not far_clash:
		player.stop_dash(forward * 24.0)
	player.refund_dash(1.0)
	player.make_safe(0.5)
	Sound.play(&"clash", null, -2.0, 1.1 + 0.12 * rally)
	Fx.ring(self, at, Color.WHITE, 7.0, 0.3)
	Fx.ring(self, at, color, 4.5, 0.25)
	Fx.burst(self, at, Color(1.0, 0.9, 0.7), 40, 22.0, 0.22)
	Fx.flash(self, at, Color(1.0, 0.8, 0.5), 4.0, 15.0, 0.3)
	Fx.warp(at, 10.0, 1.8, 0.4)
	Game.hitstop(0.1)
	Game.shake(0.7)
	_set_mode(Mode.STAGGER, stagger_time)
	_power_out()


## The last layer is gone: the run begins.
func _break_open(player: Player, at: Vector3, forward: Vector3) -> void:
	run_hits = 0
	_run_left = run_time
	_dash_in_run = false
	_dash_scored = false
	_set_mode(Mode.RUN)
	if not far_clash:
		player.stop_dash(-forward * 12.0)
	_power_out()
	player.refund_dash(float(player.max_dash_charges))
	player.slow_world(1.0)
	# Everything in the air is blown away: the boss is yours.
	_clear_shots(INF)
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e != null and e != self and not e.is_dead:
			e.apply_central_impulse((e.global_position - at).normalized() * 18.0 * e.mass)
	_on_open(player)
	Sound.play(&"clash")
	Fx.ring(self, at, Color.WHITE, 11.0, 0.45)
	Fx.ring(self, at, OPEN, 7.0, 0.3)
	Fx.burst(self, at, Color(0.85, 1.0, 1.0), 60, 26.0, 0.26)
	Fx.flash(self, at, OPEN, 4.5, 20.0, 0.4)
	Fx.warp(at, 16.0, 2.4, 0.6)
	Game.hitstop(0.14)
	Game.shake(1.0)


## A dash that met the attack at the wrong moment.
func _spoil_clash(player: Player, at: Vector3, why: String, push: Vector3) -> void:
	player.stop_dash(Vector3.ZERO)
	player.take_damage(weak_clash_damage, at)
	player.apply_push(push)
	player.stats["weak_clashes"] = int(player.stats.get("weak_clashes", 0)) + 1
	announced.emit(why)
	Sound.play(&"shield", at)
	Fx.ring(self, at, color, 4.0, 0.25)
	Game.shake(0.5)


## A push to the side the player is already on, seen from a line through `from` along `forward`.
func _aside(player: Player, from: Vector3, forward: Vector3) -> Vector3:
	var off := player.global_position - from
	var side := off - forward * off.dot(forward)
	side.y = 0.0
	if side.length() < 0.2:
		side = Vector3(-forward.z, 0.0, forward.x) * (1.0 if randf() < 0.5 else -1.0)
	return (side.normalized() + forward * 0.5).normalized()


# --- Run --------------------------------------------------------------------------------------

func _run(delta: float, player: Player) -> void:
	player.make_safe(0.15)
	if player.is_dashing:
		_dash_in_run = true
		return
	if _dash_in_run or _dash_scored:   # a dash into a part right ahead ends before it is seen here
		_dash_in_run = false
		if not _dash_scored:
			_end_run(player)
			return
		_dash_scored = false
		_run_left = run_gap
		player.slow_world(0.5, false)
		status_changed.emit()
	_run_left -= delta
	if _run_left <= 0.0:
		_end_run(player)


## The guard is back up: it shakes the player off.
func _end_run(player: Player) -> void:
	_run_left = 0.0
	_set_guard(guard_layers[phase])
	_power_back()
	_on_closed(player)
	_shake_off(player)
	_set_mode(Mode.REEL, 0.7)


func _shake_off(player: Player) -> void:
	Game.end_focus()
	player.make_safe(1.0)
	_quiet = quiet_time
	_clear_shots(INF)
	var at := view_point()
	var off := player.global_position - at
	off.y = 0.0
	player.apply_push((off.normalized() if off.length() > 0.5 else global_basis.x) * 30.0)
	Fx.ring(self, at, color, 12.0, 0.4)
	Fx.warp(at, 15.0, 1.8, 0.45)
	Sound.play(&"blast", at)
	Game.shake(0.4)


## A whole stage is gone: the next layer opens up and the boss changes its ways.
func _next_stage() -> void:
	_set_mode(Mode.BREAKING)
	_power_out()
	Game.slowmo(0.6)
	var player := Game.player as Player
	for k in 4:
		await get_tree().create_timer(0.16, false).timeout
		var p := body_point()
		Fx.burst(self, p, color, 18, 12.0, 0.22)
		Fx.flash(self, p, color, 5.0, 10.0, 0.3)
		Game.shake(0.3)
	phase += 1
	run_hits = 0
	_run_left = 0.0
	_on_stage(player)
	_set_guard(guard_layers[phase])
	_power_back()
	Sound.play(&"boss")
	Fx.flash(self, view_point(), color, 5.0, 20.0, 0.5)
	if is_instance_valid(player):
		_shake_off(player)
	_set_mode(Mode.REEL, 0.8)


func _set_guard(layers: int) -> void:
	guard = layers
	_show_guard()


# --- Shots --------------------------------------------------------------------------------------

## Shots leave from the edge of the hull, never from under it, and none starts so close to the
## player that there is no time to see it.
func _ring_volley(count: int, from_at: Vector3, speed: float = 9.0, damage: float = 9.0) -> void:
	if _quiet > 0.0:
		return
	var player := Game.player as Player
	var off := randf()
	for i in count:
		var a := TAU * (float(i) + off) / float(count)
		var dir := Vector3(cos(a), 0.0, sin(a))
		var from := from_at + dir * 2.0
		while covers(from, 0.5):
			from += dir * 0.5
		if is_instance_valid(player) and from.distance_to(player.global_position) < 5.5:
			continue
		_fire_bullet(from, dir, speed, damage)
	Fx.flash(self, from_at, color, 6.0, 16.0, 0.3)


## Blows away every shot on the hull or up to `margin` meters from it.
func _clear_shots(margin: float) -> void:
	for n: Node3D in get_tree().get_nodes_in_group("enemy_bullets"):
		if is_inf(margin) or covers(n.global_position, margin):
			Fx.burst(self, n.global_position, OPEN, 4, 5.0, 0.1)
			n.queue_free()


func _fire_bullet(origin: Vector3, dir: Vector3, speed: float, damage: float) -> EnemyBullet:
	var bullet: EnemyBullet = BULLET_SCENE.instantiate()
	bullet.velocity = Vector3(dir.x, 0.0, dir.z).normalized() * speed
	bullet.damage = damage
	get_tree().current_scene.add_child(bullet)
	bullet.global_position = Vector3(origin.x, 0.0, origin.z)
	bullet.reset_physics_interpolation()
	return bullet


## A blast on the floor after a clear warning.
func _shell_at(at: Vector3, delay: float, radius: float = 2.6, damage: float = 14.0) -> void:
	pending_zones.append(at)
	Fx.danger_zone(self, at, radius, delay)
	await get_tree().create_timer(delay, false).timeout
	pending_zones.erase(at)
	if is_dead or mode == Mode.DYING:
		return
	Fx.burst(self, at, Color(1.0, 0.6, 0.25), 18, 12.0, 0.2)
	Fx.ring(self, at, color, radius * 1.2, 0.3)
	Fx.flash(self, at, color, 6.0, 9.0, 0.3)
	Game.shake(0.15)
	var player := Game.player as Player
	if is_instance_valid(player) and player.global_position.distance_to(at) < radius:
		player.take_damage(damage, player.global_position)
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e != null and e != self and not e.is_dead and e.global_position.distance_to(at) < radius:
			e.take_ram(40.0, (e.global_position - at).normalized() * 10.0)


# --- Lanes ---------------------------------------------------------------------------------------

## A strip on the floor that warns of an attack. Lay it with _lay_lane.
func _new_lane() -> MeshInstance3D:
	var lane := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(1.0, 1.0)
	lane.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lane.material_override = mat
	lane.top_level = true
	lane.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	lane.visible = false
	add_child(lane)
	return lane


## Red: danger. Faint blue: this one takes a dash. Bright blue: now.
func _lay_lane(lane: MeshInstance3D, from: Vector3, dir: Vector3, length: float, width: float, locked: bool, blue: float = 0.0) -> void:
	lane.visible = true
	var mid := from + dir * length * 0.5
	lane.global_transform = Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.z)).scaled_local(Vector3(width, 1.0, maxf(length, 0.1))), Vector3(mid.x, -0.55, mid.z))
	var blink := 0.5 + 0.5 * sin(_age * (40.0 if locked else 14.0))
	var mat := lane.material_override as StandardMaterial3D
	if blue > 0.0:
		mat.albedo_color = Color(OPEN.r, OPEN.g * 1.15, OPEN.b * 1.5, 0.55 if blue >= 1.0 else 0.27 + 0.07 * blink)
	else:
		mat.albedo_color = Color(1.6, 0.3, 0.14, (0.24 if locked else 0.12) + 0.12 * blink)


## A glowing hoop around a round boss: one for every layer of guard that still stands.
func _new_hoop(on: Node3D, radius: float, y: float, mat: Material) -> MeshInstance3D:
	var hoop := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = radius
	torus.outer_radius = radius + 0.16
	torus.rings = 32
	torus.ring_segments = 4
	hoop.mesh = torus
	hoop.material_override = mat
	hoop.position.y = y
	on.add_child(hoop)
	return hoop


## A glowing chevron ahead of a prow: one for every layer of guard that still stands.
func _new_chevron(on: Node3D, z: float, size: float) -> MeshInstance3D:
	var wave := MeshInstance3D.new()
	on.add_child(wave)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(1.7, 0.75, 0.35, 0.65)
	for side: float in [-1.0, 1.0]:
		var arm := MeshInstance3D.new()
		var bar := BoxMesh.new()
		bar.size = Vector3(0.3, 0.35, 2.6) * size
		arm.mesh = bar
		arm.material_override = mat
		arm.position = Vector3(side * 0.75, 0.3, 1.1) * size
		arm.rotation.y = side * 0.55
		wave.add_child(arm)
	wave.position = Vector3(0.0, 0.0, z)
	return wave


## Meters from `from` along `dir` to the arena edge.
func _to_edge(from: Vector3, dir: Vector3) -> float:
	var b := from.dot(dir)
	var disc := b * b - (from.length_squared() - Game.ARENA_RADIUS * Game.ARENA_RADIUS)
	return maxf(-b + sqrt(maxf(disc, 0.0)), 0.5)


# --- Markers and lights ----------------------------------------------------------------------------

## Rings: dull while the part is guarded, bright while it can be torn off. In a run they close
## in as the time runs out.
func _show_parts() -> void:
	var open := exposed_points()
	var player := Game.player as Player
	if is_instance_valid(player) and not player.is_dashing:
		_target = _aimed_part(player)
	var pulse := 0.5 + 0.5 * sin(_age * 6.0)
	for i in _parts.size():
		var ring := _parts[i].ring as MeshInstance3D
		ring.visible = i in open
		if not ring.visible:
			continue
		if mode == Mode.RUN:
			ring.scale = Vector3.ONE * lerpf(0.75, 1.35, clampf(_run_left / run_gap, 0.0, 1.0))
			_mark_reach(i, Color(0.35, 1.9, 2.5))
		elif is_open():
			ring.scale = Vector3.ONE * lerpf(0.95, 1.1, pulse)
			_mark_reach(i, Color(2.0, 1.4, 0.45))
		else:
			ring.scale = Vector3.ONE * 0.9
			(_parts[i].ring_mat as StandardMaterial3D).albedo_color = Color(1.2, 0.5, 0.3, 0.32)
			(_parts[i].fill as Node3D).visible = false
	for p in _parts:
		(p.glow as StandardMaterial3D).albedo_color = (p.lit as Color) * maxf(_power, 0.14)   # embers


## White: the part a dash would hit now. Filled: from here with full strength. A bare
## ring: only the weak end of a dash gets there. A faint one: out of reach, fly closer.
func _mark_reach(i: int, tint: Color) -> void:
	var mat := _parts[i].ring_mat as StandardMaterial3D
	var fill := _parts[i].fill as Node3D
	var fill_mat := _parts[i].fill_mat as StandardMaterial3D
	var player := Game.player as Player
	var strength := player.dash_strength_at(point_position(i), mode == Mode.RUN) if is_instance_valid(player) else 0.0
	fill.visible = strength >= 0.99
	if i == _target:
		mat.albedo_color = Color(2.6, 2.6, 2.6, 1.0)
		fill_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.24)
	elif strength <= 0.0:
		mat.albedo_color = Color(0.75, 0.8, 0.95, 0.22)
	elif strength < 0.99:
		mat.albedo_color = Color(tint, 0.55)
	else:
		mat.albedo_color = Color(tint, 1.0)
		fill_mat.albedo_color = Color(tint.r * 0.45, tint.g * 0.45, tint.b * 0.45, 0.2)


## Every light on it goes out at once.
func _power_out() -> void:
	_power = 0.0
	_restart = 0.0
	_spark_timer = 0.0
	Sound.play(&"power_down", view_point())


## The lights flicker back on: it is guarded again.
func _power_back() -> void:
	if _restart > 0.0 or _power >= 0.99:
		return
	_restart = 0.4
	Sound.play(&"power_up", view_point())


func _run_lights(delta: float) -> void:
	if mode == Mode.STAGGER and _mode_left < 0.3:
		_power_back()
	if _restart > 0.0:
		_restart -= delta
		_power = 1.0 if sin(_restart * 70.0) > 0.0 else 0.1
		if _restart <= 0.0:
			_power = 2.2   # a surge, then steady
			Fx.ring(self, view_point(), color, 7.0, 0.3)
			Fx.flash(self, view_point(), color, 4.0, 14.0, 0.3)
		return
	if _power > 1.0:
		_power = maxf(_power - delta * 3.0, 1.0)
	elif mode == Mode.STUNNED:
		_power = 0.9 if sin(_age * 31.0) + sin(_age * 47.0) > 0.9 else 0.3
	elif mode == Mode.RUN or mode == Mode.STAGGER or mode == Mode.BREAKING or mode == Mode.DYING:
		# Dead in the air: only stray sparks run over the hull.
		_power = 0.0
		_spark_timer -= delta
		if _spark_timer <= 0.0:
			_spark_timer = 0.09
			Fx.burst(self, body_point() + Vector3.UP * 0.8, Color(0.7, 0.95, 1.0), 5, 6.0, 0.09)
	else:
		_power = 1.0


# --- The end ------------------------------------------------------------------------------------------

## The last part is gone: a chain of explosions over the hull, then the kill.
func _start_death() -> void:
	_set_mode(Mode.DYING)
	_on_dying()
	collision_layer = 0
	collision_mask = 1 << 0
	Game.end_focus()
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e != null and e != self and not e.is_dead:
			e.take_damage(9999.0, &"boss")
	for n: Node3D in get_tree().get_nodes_in_group("enemy_bullets"):
		n.queue_free()
	Game.slowmo(1.2)
	for i in 7:
		await get_tree().create_timer(0.22, false).timeout
		var p := body_point()
		Fx.burst(self, p, color, 26, 14.0, 0.26)
		Fx.flash(self, p, color, 6.0, 12.0, 0.4)
		Sound.play(&"explosion", p, -4.0, 1.0 + 0.06 * i)
		Game.shake(0.5)
	var at := view_point()
	is_dead = true
	Game.report_kill(self, &"boss")
	died.emit(self)
	Sound.play(&"explosion", at)
	Fx.burst(self, at, color.lerp(Color.WHITE, 0.4), 60, 22.0, 0.4)
	Fx.ring(self, at, color.lerp(Color.WHITE, 0.3), 14.0, 0.6)
	Fx.flash(self, at, color.lerp(Color.WHITE, 0.3), 9.0, 26.0, 0.9)
	Fx.shockwave(self, at, 14.0, 16.0, self)
	Game.shake(1.0)
	queue_free()


## Override: put lanes, beams and the like away.
func _on_dying() -> void:
	pass
