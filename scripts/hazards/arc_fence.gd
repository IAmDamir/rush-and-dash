class_name ArcFence
extends Node3D
## Sector 3 hazard: two pylons that slowly circle each other, with a beam between them that
## switches on and off. A dash through the beam cuts it, the rule The Weaver is built on. A dash
## into a pylon swings the whole fence around the other one, beam on, through everything.

const LENGTH := 11.0
const ON_TIME := 2.8
const OFF_TIME := 2.0
const WARN_TIME := 0.9
const PLAYER_DAMAGE := 13.0
const SHIP_DAMAGE := 38.0
const CUT_TIME := 4.5
const SWING_SPEED := 6.0      ## radians a second at the start of a swing
const SWING_DRAG := 1.7

var turn: float = 0.16
var beam: EnergyBeam
var _angle: float = randf() * TAU
var _left: float = randf_range(0.8, 2.2)
var _pylons: Array[Node3D] = []
var _hit_until: Dictionary = {}
var _cap_mat: StandardMaterial3D
var _removing: bool = false
var _swing: float = 0.0        ## turning speed of a swing, 0 = none
var _pivot: int = 0            ## the pylon a swing turns around
var _dash_seen: int = -1       ## one dash does one thing


func _ready() -> void:
	add_to_group("sector_hazards")
	add_to_group("dashables")
	add_to_group("glows")
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_cap_mat = ShipMeshes.make_glow_material(Color(1.0, 0.3, 0.42), 1.0)
	var steel := ShipMeshes.make_material(Color(0.32, 0.4, 0.42))
	for i in 2:
		var p := Node3D.new()
		add_child(p)
		_pylons.append(p)
		for part: Array in [[0.55, 0.75, 0.5, -0.3, steel], [0.22, 0.32, 1.1, 0.4, steel], [0.34, 0.34, 0.22, 0.95, _cap_mat]]:
			var mi := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = part[0]
			cm.bottom_radius = part[1]
			cm.height = part[2]
			cm.radial_segments = 6
			mi.mesh = cm
			mi.position.y = part[3]
			mi.material_override = part[4]
			p.add_child(mi)
	beam = EnergyBeam.new()
	add_child(beam)
	_place()


func glow() -> Dictionary:
	if _swing == 0.0:
		return {}
	return {"radius": 7.0, "color": Color(1.0, 0.35, 0.45), "energy": 0.4}


## The player's dash is near: a pylon in its way swings, the beam in its way is cut.
func on_dash(player: Player, dir: Vector3) -> void:
	var id := int(player.stats.dashes)
	if _removing or _dash_seen == id:
		return
	for i in 2:
		var at := _pylons[i].global_position
		if player.dash_touches(at, 0.6):
			_dash_seen = id
			_start_swing(i, dir, player)
			return
	var nose := player.global_position + dir * player.hull_length * 0.5
	if beam.mode != EnergyBeam.Mode.OFF and _swing == 0.0 and beam.crossed_by(player.global_position - dir * player.hull_length * 0.5, nose):
		_dash_seen = id
		beam.mode = EnergyBeam.Mode.OFF
		_left = CUT_TIME
		player.stats["fence_cuts"] = int(player.stats.get("fence_cuts", 0)) + 1
		Sound.play(&"cut")
		for k in 3:
			var p := beam.a.lerp(beam.b, 0.25 + 0.25 * k)
			Fx.burst(self, p, Color(1.0, 0.5, 0.6), 9, 10.0, 0.13)
		Fx.flash(self, nose, Color(1.0, 0.4, 0.5), 4.0, 9.0, 0.25)
		Fx.warp(nose, 5.0, 1.0, 0.35)
		Game.shake(0.2)


func _start_swing(struck: int, dir: Vector3, player: Player) -> void:
	Sound.play(&"kick", _pylons[struck].global_position)
	_pivot = 1 - struck
	var arm := (_pylons[struck].global_position - _pylons[_pivot].global_position).normalized()
	# Which way it turns, and how squarely the dash caught it.
	var across := Vector3(-arm.z, 0.0, arm.x).dot(dir)
	_swing = SWING_SPEED * clampf(absf(across), 0.45, 1.0) * (1.0 if across >= 0.0 else -1.0)
	_hit_until.clear()
	beam.mode = EnergyBeam.Mode.ON
	beam.power = 1.6
	player.stats["fence_swings"] = int(player.stats.get("fence_swings", 0)) + 1
	var at := _pylons[struck].global_position
	Fx.burst(self, at, Color(1.0, 0.7, 0.75), 18, 13.0, 0.16)
	Fx.ring(self, at, Color(1.0, 0.45, 0.55), 3.5, 0.25)
	Fx.flash(self, at, Color(1.0, 0.4, 0.5), 6.0, 10.0, 0.3)
	Fx.warp(at, 5.0, 1.5, 0.4)
	Game.shake(0.35)
	Game.hitstop(0.05)


## Turns the fence around the pivot pylon.
func _run_swing(delta: float) -> void:
	var fixed := _pylons[_pivot].global_position
	fixed.y = 0.0
	_angle += _swing * delta
	_swing *= exp(-SWING_DRAG * delta)
	var half := Vector3(cos(_angle), 0.0, sin(_angle)) * LENGTH * 0.5
	var center := fixed - half * (1.0 if _pivot == 0 else -1.0)
	global_position = Vector3(center.x, global_position.y, center.z).limit_length(Game.ARENA_RADIUS - 5.0)
	if absf(_swing) < 0.45:
		_swing = 0.0
		beam.power = 1.0
		beam.mode = EnergyBeam.Mode.OFF
		_left = OFF_TIME


func _place() -> void:
	var half := Vector3(cos(_angle), 0.0, sin(_angle)) * LENGTH * 0.5
	_pylons[0].position = half
	_pylons[1].position = -half
	beam.set_ends(global_position + half, global_position - half)


func _process(_delta: float) -> void:
	var bright := 2.6 if beam.mode == EnergyBeam.Mode.ON else (1.6 if beam.mode == EnergyBeam.Mode.WARN else 0.45)
	_cap_mat.albedo_color = Color(1.0, 0.3, 0.42) * bright


func _physics_process(delta: float) -> void:
	if _removing:
		return
	if _swing != 0.0:
		_run_swing(delta)
	else:
		_angle += turn * delta
	_place()
	_left -= delta
	if _left <= 0.0 and _swing == 0.0:
		match beam.mode:
			EnergyBeam.Mode.OFF:
				beam.mode = EnergyBeam.Mode.WARN
				_left = WARN_TIME
			EnergyBeam.Mode.WARN:
				beam.mode = EnergyBeam.Mode.ON
				_left = ON_TIME
				Fx.flash(self, global_position, Color(1.0, 0.4, 0.5), 3.0, 8.0, 0.3)
			_:
				beam.mode = EnergyBeam.Mode.OFF
				_left = OFF_TIME
	if beam.mode != EnergyBeam.Mode.ON:
		return
	if _swing == 0.0:
		beam.burn_player(PLAYER_DAMAGE)   # a swing is the player's own weapon
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or e.is_dead or not e.can_fall():
			continue
		# Pilots fly over the wire on their own; only thrown ships are helpless against it.
		# Nobody gets out of the way of a swing.
		if (not e.is_launched() and _swing == 0.0) or Game.time < float(_hit_until.get(e.get_instance_id(), -1.0)) or not beam.touches(e.global_position, 0.6 if _swing == 0.0 else e.hit_radius() + 0.2):
			continue
		_hit_until[e.get_instance_id()] = Game.time + 1.0
		var at := beam.closest(e.global_position)
		Fx.number(self, e.global_position, e.shown_damage(SHIP_DAMAGE), Color(1.0, 0.55, 0.65))
		Fx.burst(self, at, Color(1.0, 0.5, 0.6), 14, 11.0, 0.15)
		if _swing != 0.0:
			var arm := e.global_position - _pylons[_pivot].global_position
			e.take_ram(SHIP_DAMAGE, Vector3(-arm.z, 0.0, arm.x).normalized() * signf(_swing) * 16.0, &"fence")
			Game.hitstop(0.03)
		else:
			e.take_damage(SHIP_DAMAGE, &"fence")


func remove() -> void:
	if _removing:
		return
	_removing = true
	beam.mode = EnergyBeam.Mode.OFF
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3.ONE * 0.05, 0.4)
	tw.tween_callback(queue_free)
