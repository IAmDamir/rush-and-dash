class_name BossEscort
extends BossComponent
## Ships the bosses of the last sector call in. As long as they fly nothing hurts the boss: it stays
## back and only fires. A line on the floor joins every escort to the ship it shields. The last one
## goes down with the shield.

const WARNING := 0.9
const SHIP_GAP := 0.12
const AGAIN := 0.5               ## share of the ships when it calls once more in the same stage
const LAST := 1                  ## the shield fails when this many are left
const TINT := Color(0.72, 0.52, 1.0)
const DEPTH := -0.42

## The ships of every stage, by name (Encounters.SHIPS): [{"drone": 6, ...}, ...]
var waves: Array[Dictionary] = []

var _wanted: float = 1.0         ## share of the ships of its stage to call next, 0 = none
var _ships: Array[Enemy] = []
var _coming: int = 0
var _is_out: bool = false
var _links: Array[MeshInstance3D] = []
var _rings: Array[MeshInstance3D] = []
var _light: StandardMaterial3D
var _flare: float = 0.0
var _explained: bool = false
var _shown: int = -1              ## ships left in the boss bar


func want(all: bool) -> void:
	_wanted = 1.0 if all else AGAIN


func is_wanted() -> bool:
	return _wanted > 0.0


## True while its escort shields the boss.
func is_out() -> bool:
	return _is_out


func left() -> int:
	return _coming + _ships.size()


func call_in() -> void:
	var arena := get_tree().current_scene as Arena
	var share := _wanted
	_wanted = 0.0
	if arena == null or boss.phase >= waves.size():
		return
	_is_out = true
	_flare = 1.0
	Sound.play(&"wave")
	Fx.warp(boss.view_point(), 14.0, 1.4, 0.5)
	var list: Array[EnemyData] = []
	for ship: String in waves[boss.phase]:
		for k in ceili(int(waves[boss.phase][ship]) * share):
			list.append(Encounters.ship_data(ship))
	_coming = list.size()
	for data in list:
		_bring(arena, data)
		await get_tree().create_timer(SHIP_GAP, false).timeout


func _bring(arena: Arena, data: EnemyData) -> void:
	var ship := await arena.spawner.call_in(data, WARNING)
	_coming -= 1
	if ship != null:
		_ships.append(ship)


## `spots`: the ships of the boss, `reach`: how big they are. Returns true once the shield fails.
func tick(delta: float, spots: Array[Vector3], reach: float) -> bool:
	_ships.assign(_ships.filter(func(e: Variant) -> bool: return is_instance_valid(e) and not (e as Enemy).is_dead))
	_flare = move_toward(_flare, 0.0, delta * 2.0)
	_draw(spots, reach)
	var count := left() if _is_out else -1
	if count != _shown:
		_shown = count
		boss.status_changed.emit()
	if not _is_out or left() > LAST:
		return false
	_fail(spots)
	return true


func _fail(spots: Array[Vector3]) -> void:
	_is_out = false
	if not _explained:
		_explained = true
		boss.announced.emit(boss.clash_hint())
	for e in _ships.duplicate():
		e.take_damage(9999.0, &"boss")
	for at in spots:
		Fx.burst(boss, at, TINT, 24, 14.0, 0.24)
		Fx.ring(boss, at, TINT, 7.0, 0.35)
	Fx.warp(boss.view_point(), 14.0, 1.8, 0.45)
	Sound.play(&"power_down", null, -2.0, 1.2)
	Game.shake(0.5)


## Something hit the shield.
func ring_out(at: Vector3) -> void:
	if _flare > 0.3:
		return
	_flare = 1.0
	Sound.play(&"shield", at)
	Fx.ring(boss, at, TINT, 4.0, 0.25)


func _draw(spots: Array[Vector3], reach: float) -> void:
	if _light == null:
		if not _is_out:
			return
		_light = MeshKit.light(TINT)
	_light.albedo_color = Color(TINT * (1.1 + _flare), 0.3 + 0.4 * _flare)
	for k in maxi(spots.size(), _rings.size()):
		if k >= _rings.size():
			_rings.append(_lay(MeshKit.ring(reach + 1.2, 0.3, _light)))
		_rings[k].visible = _is_out and k < spots.size()
		if _rings[k].visible:
			_rings[k].global_position = spots[k] + Vector3.UP * DEPTH
	for k in maxi(_ships.size(), _links.size()):
		if k >= _links.size():
			_links.append(_lay(MeshKit.floor_plane(Vector2(0.16, 1.0), _light)))
		_links[k].visible = _is_out and k < _ships.size()
		if not _links[k].visible:
			continue
		var from := Geo.flat(_ships[k].global_position)
		var at := spots[0]
		for p in spots:
			if p.distance_to(from) < at.distance_to(from):
				at = p
		var way := Geo.to(from, at)
		if way.length() < 0.5:
			_links[k].visible = false
			continue
		_links[k].global_transform = Transform3D(Basis(Vector3.UP, Geo.yaw(way)).scaled_local(Vector3(1.0, 1.0, way.length())), from + way * 0.5 + Vector3.UP * DEPTH)


func _lay(node: MeshInstance3D) -> MeshInstance3D:
	node.top_level = true
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	boss.add_child(node)
	return node
