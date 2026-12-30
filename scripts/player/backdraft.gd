class_name Backdraft
extends PlayerPart
## Backdraft, taken from The Furnace: perfect hits heat the ship up, and once it is hot the next dash
## ends in jets of fire to all sides.

const NEED := 5
const JETS := 6
const REACH := 9.0

var heat: int = 0              ## perfect hits so far
var _is_armed: bool = false    ## the dash that is flying ends in fire


func is_ready() -> bool:
	return heat >= NEED


func perfect_hit() -> void:
	if player.has_upgrade(&"backdraft") == 0 or is_ready():
		return
	heat += 1
	if is_ready():
		Sound.play(&"fire", null, -4.0, 1.3)


func dash_started() -> void:
	_is_armed = is_ready()
	if _is_armed:
		heat = 0


func dash_ended() -> void:
	if not _is_armed:
		return
	_is_armed = false
	player.count("backdrafts")
	var at := player.global_position
	var color := StateLook.tint(&"backdraft")
	Sound.play(&"fire", at)
	Fx.ring(player, at, color, 5.0, 0.3)
	Fx.flash(player, at, color, 7.0, 13.0, 0.4)
	Fx.warp(at, 7.0, 1.8, 0.4)
	Game.shake(0.35)
	var hit := {}   # shared: a ship between two jets burns once
	for i in JETS:
		var way := player.dash.direction.rotated(Vector3.UP, TAU * i / JETS)
		FireWave.roll(player, at + way * 1.2, way, player.power(&"backdraft"), REACH, hit)
