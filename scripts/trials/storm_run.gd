class_name StormRun
extends Trial
## Rings to dash through against the clock without any refill: only a ring gives energy back.

const NEEDS := [8, 9, 10]      ## by sector
const RADIUS := 1.8
const PER_RING := 2.1          ## seconds
const FAR := Vector2(1.0, 1.75)        ## to the next ring, in dash lengths: some have to be flown to
const LIGHTNING := 1.0         ## pips lost to a bolt
const EDGE := 7.0

var _ring: MeshInstance3D
var _next: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _drift_speed: float = 0.0  ## in later sectors the ring drifts sideways
var _drift: Vector3 = Vector3.ZERO
var _was_dashing: bool = false
var _got: bool = false         ## this dash went through a ring
var _stranded: float = 0.0     ## seconds without the energy for another dash


func _set_up() -> void:
	need = by_sector(NEEDS)
	time = need * PER_RING + 1.0
	_drift_speed = by_sector([0.0, 2.5, 4.0])


func ring_at() -> Vector3:
	return _ring.global_position if _ring != null else player.global_position


func _begin() -> void:
	player.energy.is_cut_off = true
	var weather := WaveData.new()
	weather.storms = by_sector([1, 2, 2])
	arena.hazards.set_up_wave(weather)
	_ring_mat = MeshKit.light(Color(StateLook.DASH_BLUE, 0.9))
	_ring = _build(_ring_mat)
	_next = _build(MeshKit.light(Color(0.8, 0.86, 0.95, 0.22)))
	_ring.global_position = _spot(player.global_position)
	_set_adrift()
	_next.global_position = _spot(_ring.global_position)


func _build(mat: Material) -> MeshInstance3D:
	var ring := MeshKit.ring(RADIUS, 0.2, mat, 40)
	ring.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(ring)
	return ring


func _set_adrift() -> void:
	_drift = Geo.right_of(Geo.to(player.global_position, _ring.global_position).normalized()) * _drift_speed * (1.0 if randf() < 0.5 else -1.0)


## Further on, and never behind the rim.
func _spot(from: Vector3) -> Vector3:
	var reach := player.strength.reach()
	for i in 20:
		var a := randf() * TAU
		var at := from + Vector3(cos(a), 0.0, sin(a)) * reach * randf_range(FAR.x, FAR.y)
		if at.length() < Game.ARENA_RADIUS - EDGE:
			return Geo.flat(at)
	return Geo.flat(from - from.normalized() * reach)


func _tick(delta: float) -> void:
	_ring.global_position += _drift * delta
	if _ring.global_position.length() > Game.ARENA_RADIUS - EDGE * 0.6 and _ring.global_position.dot(_drift) > 0.0:
		_drift = -_drift
	var in_reach := player.energy.can_dash() and player.strength.would_touch(_ring.global_position, 0.6)
	_ring_mat.albedo_color = Color(StateLook.DASH_BLUE * (1.9 if in_reach else 1.0), 1.0 if in_reach else 0.7)
	if player.is_dashing:
		var half := player.dash.direction * player.hull_length * 0.5
		var near := Geometry3D.get_closest_point_to_segment(_ring.global_position, player.global_position - half, player.global_position + half)
		if near.distance_to(_ring.global_position) < RADIUS:
			_take_ring()
	elif _was_dashing:
		if not _got:
			spoil("Missed")
		_got = false
	_was_dashing = player.is_dashing
	_stranded = 0.0 if player.is_dashing or player.energy.can_dash() else _stranded + delta
	if _stranded > 0.4:
		end(false)


func _take_ring() -> void:
	_got = true
	var at := _ring.global_position
	Fx.ring(self, at, StateLook.DASH_BLUE, RADIUS + 2.5, 0.3)
	Fx.burst(self, at, StateLook.DASH_BLUE, 18, 13.0, 0.18)
	player.energy.refund(DashEnergy.DASH)
	_ring.global_position = _next.global_position
	_set_adrift()
	_next.global_position = _spot(_ring.global_position)
	gain()
	_next.visible = count + 1 < need


func _was_hit() -> void:
	player.energy.spend(LIGHTNING)
	_say("-1 pip", UiKit.BAD)


func _clean_up() -> void:
	player.energy.is_cut_off = false
