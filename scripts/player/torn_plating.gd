class_name TornPlating
extends PlayerPart
## Torn Plating: hull lost breaks off as plates. They float like any wreck, and a dash through one
## sends it flying.

const EVERY := 15.0            ## hull lost for each plate
const LIFE := 6.0
const AWAY := 3.0              ## from the middle of the ship, on the side of the hit
const SIZE := 0.95

static var _mesh: BoxMesh = null

var _lost: float = 0.0


## The hull at which the next plate comes off, or -1 for none.
func next_at() -> float:
	var at := player.hull.health - (EVERY - _lost)
	return at if player.has_upgrade(&"torn_plating") > 0 and at > 0.0 else -1.0


func hull_lost(amount: float, at: Vector3) -> void:
	if player.has_upgrade(&"torn_plating") == 0:
		return
	_lost += amount
	var way := Geo.to(player.global_position, at)
	way = way.normalized() if way.length() > 0.1 else -player.get_forward()
	var turn := 0.0
	while _lost >= EVERY:
		_lost -= EVERY
		_tear_off(way.rotated(Vector3.UP, turn))
		turn += 0.9


func _tear_off(way: Vector3) -> void:
	if _mesh == null:
		_mesh = BoxMesh.new()
		_mesh.size = Vector3(1.3, 0.24, 1.9)
	var at := (Geo.flat(player.global_position) + way * AWAY).limit_length(Game.ARENA_RADIUS - 2.0)
	var pieces: Array[Dictionary] = [{"mesh": _mesh, "at": Transform3D.IDENTITY}]
	Wreck.put(player, pieces, at, SIZE, LIFE, player.power(&"torn_plating"))
	player.count("plates_torn")
	Fx.burst(player, at, ScrapArmor.COLOR, 10, 8.0, 0.16)
