class_name ScrapArmor
extends PlayerPart
## Scrap Armor: when one enemy ship is knocked into another, a plate of the wreckage bolts onto the
## hull. A plate takes most of one hit and breaks off.

const MOST := 3
const SHARE := 0.6            ## of a hit that still gets through a plate
const SHARD_REACH := 4.0
const COLOR := Color(0.72, 0.95, 0.8)
## Where the plates sit, in hull lengths and widths.
const PLACES: Array[Vector3] = [Vector3(-0.42, 0.25, 0.2), Vector3(0.42, 0.25, 0.2), Vector3(0.0, 0.6, -0.12)]

var plates: int = 0
var _shown: Array[MeshInstance3D] = []


func _ready() -> void:
	Game.ships_crashed.connect(_on_crash)


func _on_crash() -> void:
	if player.is_dead or player.has_upgrade(&"scrap_armor") == 0 or plates >= MOST:
		return
	plates += 1
	player.count("plates")
	Sound.play(&"clash", null, -9.0, 1.7)
	Fx.ring(player, player.global_position, COLOR, 3.0, 0.22)
	_update_look()


## A hit arrives. Returns what is left of it.
func soften(amount: float, at: Vector3) -> float:
	if plates == 0:
		return amount
	plates -= 1
	_update_look()
	Sound.play(&"barrier")
	Fx.burst(player, at, COLOR, 16, 13.0, 0.2)
	Fx.ring(player, player.global_position, COLOR, SHARD_REACH, 0.28)
	if player.has_upgrade(&"scrap_armor") >= 2:
		player.weapons.blast.call_deferred(player.global_position, SHARD_REACH, player.power(&"scrap_armor"), COLOR)
	if player.has_combo(&"reactive_armor"):
		player.weapons.nova(player.global_position)
	return amount * SHARE


func _update_look() -> void:
	while _shown.size() < plates:
		var place := PLACES[_shown.size()]
		var plate := MeshKit.box(player.visual, Vector3(0.75, 0.16, 1.15),
			Vector3(place.x * player.hull_width, place.y, place.z * player.hull_length), MeshKit.solid(Color(0.5, 0.56, 0.52), COLOR, 0.35))
		plate.rotation = Vector3(0.0, -signf(place.x) * 0.35, -signf(place.x) * 0.4)
		_shown.append(plate)
	while _shown.size() > plates:
		(_shown.pop_back() as Node).queue_free()
