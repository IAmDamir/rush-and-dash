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
## This script is the fight itself. Its nodes (see boss.tscn) do the rest:
##  Parts  what can be torn off, and the ring over each
##  Power  the lights that go out when the guard is down
##  Guns   bullets, volleys, shells
##  Run    the player going from part to part
##  View   keeps both in the picture
## A boss says what is special about it: its stages, its attack, its clash, and what its body
## does during a run.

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
var guard: int = 1            ## clashes still needed to break its guard
var rally: int = 0            ## clashes in a row
var color: Color = HOT        ## of its lights and blasts
var far_clash: bool = false   ## the clash lands far from the player, who is not thrown about
var far_view: float = 1.32    ## how far the camera pulls back while it attacks

var _mode_left: float = 0.0
var _age: float = 0.0
var _explained: bool = false
var _brace_left: float = 0.0
var _began_blue: bool = false        ## the player's dash began while the blue light was bright: it counts

@onready var parts: BossParts = $Parts
@onready var power: BossPower = $Power
@onready var guns: BossGuns = $Guns
@onready var run: BossRun = $Run
@onready var _view: BossView = $View


func _ready() -> void:
	stun_time = maxf(stun_time, MIN_STUN)
	run_time = maxf(run_time, MIN_RUN)
	run_gap = maxf(run_gap, MIN_GAP)
	part_health *= health_multiplier
	core_health *= health_multiplier
	super._ready()
	max_health = parts.total_health()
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
	return Geo.to(global_position, at).length() < hit_radius() + margin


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


## During a run the player may end a dash on top of it.
func lets_land() -> bool:
	return mode == Mode.RUN


## While its parts can be torn off, a dash at one goes right through to the far side.
func lets_blink() -> bool:
	return mode == Mode.RUN or mode == Mode.STUNNED


func is_open() -> bool:
	return mode == Mode.RUN or mode == Mode.STUNNED or mode == Mode.STAGGER


## A clash knocked its power out, or it is falling apart.
func is_powerless() -> bool:
	return mode == Mode.RUN or mode == Mode.STAGGER or mode == Mode.BREAKING or mode == Mode.DYING


func has_part(i: int) -> bool:
	return parts.list[i].is_left()


func parts_left(which: Array) -> int:
	var n := 0
	for i: int in which:
		n += int(has_part(i))
	return n


func exposed_points() -> Array[int]:
	var out: Array[int] = []
	if mode == Mode.BREAKING or mode == Mode.DYING or is_dead:
		return out
	for i: int in stages()[phase]:
		if has_part(i):
			out.append(i)
	return out


func dash_points(_player: Player) -> Array[int]:
	var out: Array[int] = []
	if parts.target in exposed_points():
		out.append(parts.target)
	return out


func on_dash_start(player: Player) -> void:
	parts.aim(player)
	_began_blue = clash_now(player)
	# An early dash on blue ends before the attack arrives. It still counts: the prow stays set.
	_brace_left = MIN_BLUE + 0.25 if _began_blue else 0.0
	if _began_blue:
		player.hull.make_safe(_brace_left)


## True while the player's prow is set against its attack: in a dash, or right after one that
## began on blue.
func striking(player: Player) -> bool:
	return player.is_dashing or (_began_blue and _brace_left > 0.0)


func point_position(i: int) -> Vector3:
	return parts.list[i].where()


func point_radius(i: int) -> float:
	return parts.list[i].radius


func point_bonus(_i: int) -> float:
	match mode:
		Mode.RUN:
			return run_multiplier
		Mode.STUNNED, Mode.STAGGER:
			return stunned_multiplier
	return guarded_multiplier


## The hull of every part, by stage, for the boss bar: [[share left, ...], ...]
func bar_parts() -> Array:
	return stages().map(func(stage: Array) -> Array:
		return stage.map(func(i: int) -> float: return parts.list[i].hp / parts.list[i].max_hp))


func bar_stage() -> int:
	return phase


func status_text() -> String:
	match mode:
		Mode.RUN:
			return "TEAR IT APART" + ("  ·  RUN x%d" % run.hits if run.hits > 0 else "")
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


func current_look() -> StringName:
	match mode:
		Mode.RUN:
			return &"broken"
		Mode.STAGGER, Mode.BREAKING:
			return &"dark"
		Mode.DYING:
			return &""
	return super.current_look()


# --- Hits --------------------------------------------------------------------------------

## The player's dash cut part `i`. Returns true if that tore it off.
func hit_point(i: int, amount: float) -> bool:
	return _hurt_part(i, amount, true)


## Only a dash into an open boss tears a part off. Everything else leaves the guard_floor.
func _hurt_part(i: int, amount: float, by_dash: bool) -> bool:
	if amount <= 0.0 or not i in exposed_points():
		return false
	var p: BossPart = parts.list[i]
	var before : float = p.hp
	var least := 0.0 if by_dash and is_open() else minf(guard_floor * p.max_hp, before)
	p.hp = maxf(before - amount, least)
	health = parts.total_health()
	_flicker()
	var broke : bool = not p.is_left()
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
	if not run.is_on():
		return   # a run that this very hit finished still counts
	run.score(perfect, player)
	if mode == Mode.RUN:
		_on_run_hit(i, player)
	status_changed.emit()


func take_ram(damage: float, _knockback: Vector3, cause: StringName = &"ram") -> bool:
	return take_damage(damage, cause)


## Anything other than the dash (rocks, crashing ships, blasts, shots) chips the weakest part.
func take_damage(amount: float, _cause: StringName = &"damage") -> bool:
	var idx : int = parts.weakest(exposed_points(), guard_floor)
	if idx >= 0 and amount > 0.0:
		_hurt_part(idx, amount * other_damage_multiplier, false)
	return false


func shown_damage(amount: float) -> float:
	return amount * other_damage_multiplier


## The part flies off with the attack it powered.
func _tear(i: int) -> void:
	var pos := point_position(i)
	parts.list[i].ring.visible = false
	armor.break_off(parts.list[i].nodes)
	Sound.play(&"tear", pos)
	Fx.burst(self, pos, color, 34, 17.0, 0.3)
	Fx.ring(self, pos, color.lerp(Color.WHITE, 0.3), 6.5, 0.4)
	Fx.flash(self, pos, color, 3.5, 10.0, 0.4)
	Game.shake(0.6)


# --- The fight -----------------------------------------------------------------------------

func _ai(delta: float) -> void:
	_age += delta
	var player := Game.player as Player
	if mode == Mode.STAGGER and _mode_left < 0.3:
		power.back()
	power.tick(delta, _age)
	parts.show_all(_age)
	_show(delta)
	if mode == Mode.BREAKING or mode == Mode.DYING or not is_instance_valid(player) or player.is_dead:
		_hold(delta)
		return
	_mode_left -= delta
	guns.tick(delta)
	_brace_left = maxf(_brace_left - delta, 0.0)
	if player.is_dashing and mode != Mode.RUN and covers(player.global_position, 1.0):
		# Whoever cuts across the hull is not shot in the back for it.
		guns.hold_fire(quiet_time)
		guns.clear_shots(4.0)
	_view.update(player)
	if not _explained and _age > 0.3:
		_explained = true
		if hint() != "":
			announced.emit(hint())
	match mode:
		Mode.FIGHT:
			_fight(delta, player)
		Mode.RUN:
			_hold(delta)
			if not run.tick(delta, player):
				_end_run(player)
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
				power.back()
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


## A hull this big would white out the screen with the usual flash.
func _flicker() -> void:
	look.flash(Color(0.6, 0.85, 1.0), 0.45)


# --- Clash -----------------------------------------------------------------------------------

## The player's dash broke its attack at `at`. `forward`: the way the attack was going.
func _land_clash(player: Player, at: Vector3, forward: Vector3) -> void:
	guard -= 1
	_brace_left = 0.0
	_show_guard()
	Sound.play(&"tear", at)
	player.count("clashes")
	if guard > 0:
		_throw_back(player, at, forward)
	else:
		_break_open(player, at, forward)


## Some layers are left: both are thrown back, and it comes right again.
func _throw_back(player: Player, at: Vector3, forward: Vector3) -> void:
	rally += 1
	if not far_clash:
		player.dash.stop(forward * 24.0)
	player.energy.refund(1.0)
	player.hull.make_safe(0.5)
	Sound.play(&"clash", null, -2.0, 1.1 + 0.12 * rally)
	Fx.ring(self, at, Color.WHITE, 7.0, 0.3)
	Fx.ring(self, at, color, 4.5, 0.25)
	Fx.burst(self, at, Color(1.0, 0.9, 0.7), 40, 22.0, 0.22)
	Fx.flash(self, at, Color(1.0, 0.8, 0.5), 4.0, 15.0, 0.3)
	Fx.warp(at, 10.0, 1.8, 0.4)
	Game.hitstop(0.1)
	Game.shake(0.7)
	_set_mode(Mode.STAGGER, stagger_time)
	power.out()


## The last layer is gone: the run begins.
func _break_open(player: Player, at: Vector3, forward: Vector3) -> void:
	run.begin()
	_set_mode(Mode.RUN)
	if not far_clash:
		player.dash.stop(-forward * 12.0)
	power.out()
	player.energy.refund(float(player.energy.max_charges))
	player.reflexes.slow_world(1.0)
	# Everything in the air is blown away: the boss is yours.
	guns.clear_shots()
	for e in Enemy.alive(self):
		if e != self:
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
	player.dash.stop(Vector3.ZERO)
	player.take_damage(weak_clash_damage, at)
	player.apply_push(push)
	player.count("weak_clashes")
	announced.emit(why)
	Sound.play(&"shield", at)
	Fx.ring(self, at, color, 4.0, 0.25)
	Game.shake(0.5)


## A push to the side the player is already on, seen from a line through `from` along `forward`.
func _aside(player: Player, from: Vector3, forward: Vector3) -> Vector3:
	var off := Geo.to(from, player.global_position)
	var side := off - forward * off.dot(forward)
	if side.length() < 0.2:
		side = Geo.right_of(forward) * (1.0 if randf() < 0.5 else -1.0)
	return (side.normalized() + forward * 0.5).normalized()


# --- Run --------------------------------------------------------------------------------------

## The guard is back up: it shakes the player off.
func _end_run(player: Player) -> void:
	run.stop()
	_set_guard(guard_layers[phase])
	power.back()
	_on_closed(player)
	_shake_off(player)
	_set_mode(Mode.REEL, 0.7)


func _shake_off(player: Player) -> void:
	Game.end_focus()
	player.hull.make_safe(1.0)
	guns.hold_fire(quiet_time)
	guns.clear_shots()
	var at := view_point()
	var off := Geo.to(at, player.global_position)
	player.apply_push((off.normalized() if off.length() > 0.5 else global_basis.x) * 30.0)
	Fx.ring(self, at, color, 12.0, 0.4)
	Fx.warp(at, 15.0, 1.8, 0.45)
	Sound.play(&"blast", at)
	Game.shake(0.4)


## A whole stage is gone: the next layer opens up and the boss changes its ways.
func _next_stage() -> void:
	_set_mode(Mode.BREAKING)
	power.out()
	Game.slowmo(0.6)
	var player := Game.player as Player
	for k in 4:
		await get_tree().create_timer(0.16, false).timeout
		var p := body_point()
		Fx.burst(self, p, color, 18, 12.0, 0.22)
		Fx.flash(self, p, color, 5.0, 10.0, 0.3)
		Game.shake(0.3)
	phase += 1
	run.stop()
	_on_stage(player)
	_set_guard(guard_layers[phase])
	power.back()
	Sound.play(&"boss")
	Fx.flash(self, view_point(), color, 5.0, 20.0, 0.5)
	if is_instance_valid(player):
		_shake_off(player)
	_set_mode(Mode.REEL, 0.8)


func _set_guard(layers: int) -> void:
	guard = layers
	_show_guard()


# --- The end ------------------------------------------------------------------------------------------

## The last part is gone: a chain of explosions over the hull, then the kill.
func _start_death() -> void:
	_set_mode(Mode.DYING)
	_on_dying()
	collision_layer = 0
	collision_mask = 1 << 0
	Game.end_focus()
	for e in Enemy.alive(self):
		if e != self:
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
