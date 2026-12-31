class_name LooseHazard
extends Node3D
## Something that floats around and does nothing until the player dashes it, or until something thrown
## hits it: a ship, a rock, a kicked mine or another one of these. It never hurts the player.
## Blue light means the same as everywhere: dash into it.

const COMING_SPEED := 5.0

var size: float = 1.1            ## radius, for everything that can hit it
var _visual: Node3D
var _halo: MeshInstance3D        ## the blue ring that says: dash me
var _halo_mat: StandardMaterial3D
var _look: StringName = &""
var _goal: Vector3 = Vector3.INF ## where a new one drifts to
var _is_off: bool = false        ## it has been set off
var _gone: bool = false
var _age: float = randf() * 9.0


func _ready() -> void:
	for group: String in ["hazards", "loose", "dashables", "glows"]:
		add_to_group(group)
	_visual = Node3D.new()
	add_child(_visual)
	_build()
	_halo_mat = MeshKit.light(StateLook.DASH_BLUE)
	_halo = MeshKit.ring(size + 0.5, 0.12, _halo_mat, 32, 0.4)
	_halo.position.y = -0.3
	add_child(_halo)
	_visual.scale = Vector3.ONE * 0.05
	var tw := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_property(_visual, "scale", Vector3.ONE, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Override: the model, under `_visual`.
func _build() -> void:
	pass


## Override: it was set off, by something that came along `way`.
func _go(_way: Vector3) -> void:
	pass


## Override: every frame after that.
func _fly(_delta: float) -> void:
	pass


## Drifts in from outside the arena to `goal`.
func come_from_edge(goal: Vector3) -> void:
	var out := Geo.flat(goal).normalized() if Geo.flat(goal).length() > 0.5 else Vector3.RIGHT
	global_position = out.rotated(Vector3.UP, randf_range(-0.7, 0.7)) * (Game.ARENA_RADIUS + 2.5)
	_goal = goal


func on_dash(player: Player, dir: Vector3) -> void:
	if _gone or not player.things.touches(global_position, size):
		return
	if not _is_off:
		player.count("hazards_dashed")
		Game.hitstop(0.04)
		Game.shake(0.25)
		_start(player.things.aimed(global_position, dir, 16.0, 22.0))


func set_off(way: Vector3) -> void:
	if _gone or _is_off:
		return
	Game.count("hazards_set_off")
	_start(way)


func _start(way: Vector3) -> void:
	_is_off = true
	_halo.hide()
	way = Geo.flat(way)
	Fx.warp(global_position, size + 3.0, 1.4, 0.35)
	Fx.flash(self, global_position, StateLook.DASH_BLUE, 3.5, 7.0, 0.25)
	_go(way.normalized() if way.length() > 0.1 else Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU))


## Sets off every other one within `reach`, hot rocks included.
func _pass_on(reach: float) -> void:
	for n in get_tree().get_nodes_in_group("loose"):
		if n == self:
			continue
		var way := Geo.to(global_position, (n as Node3D).global_position)
		if n is LooseHazard and way.length() < reach + (n as LooseHazard).size:
			(n as LooseHazard).set_off.call_deferred(way)
		elif n is HotRock and way.length() < reach + (n as HotRock).radius and not (n as HotRock).is_thrown():
			Game.count("hazards_set_off")
			(n as HotRock).punt.call_deferred(way)


func _physics_process(delta: float) -> void:
	if _gone:
		return
	_age += delta
	if _is_off:
		_fly(delta)
		return
	if _goal != Vector3.INF:
		global_position = global_position.move_toward(_goal, COMING_SPEED * delta)
		if global_position.distance_to(_goal) < 0.1:
			_goal = Vector3.INF
	_visual.position.y = sin(_age * 2.0) * 0.12
	_update_look()
	_look_out()


func _update_look() -> void:
	var player := Game.player as Player
	var now := &"dash_now" if is_instance_valid(player) and player.strength.would_strike(global_position, size) else &"dashable"
	if now != _look:
		_look = now
		StateLook.apply(_visual, now)
	_halo_mat.albedo_color = Color(StateLook.DASH_BLUE * 2.0, 0.95) if now == &"dash_now" else Color(StateLook.DASH_BLUE, 0.5 + 0.15 * sin(_age * 3.0))


func glow() -> Dictionary:
	return {} if _look == &"" else {"radius": 3.0 + size, "color": StateLook.tint(_look), "energy": StateLook.floor_light(_look)}


## Anything thrown sets it off.
func _look_out() -> void:
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e != null and (e.is_flying() or e.is_wreck()) and _meets(e.global_position, e.hit_radius()):
			set_off(e.linear_velocity)
			return
	for group: String in ["rocks", "plates"]:
		for n in get_tree().get_nodes_in_group(group):
			var rock := n as FloatingRock
			if rock.is_thrown() and not rock.hostile and _meets(rock.global_position, rock.radius):
				set_off(rock.linear_velocity)
				return
	for n in get_tree().get_nodes_in_group("mines"):
		var mine := n as Mine
		if mine.is_kicked() and _meets(mine.global_position, mine.radius):
			set_off(Geo.to(mine.global_position, global_position))
			return


func _meets(at: Vector3, radius: float) -> bool:
	return Geo.to(global_position, at).length() < size + radius + 0.4


func _vanish() -> void:
	_gone = true
	_halo.hide()
	for group: String in ["hazards", "loose", "dashables", "glows"]:
		remove_from_group(group)


func remove() -> void:
	if _gone:
		return
	_vanish()
	var tw := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_property(_visual, "scale", Vector3.ONE * 0.05, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(queue_free)
