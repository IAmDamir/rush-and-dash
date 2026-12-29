class_name PlayerTether
extends PlayerPart
## Hooked by a tether ship: slower, pulled toward it, and only a dash at it is at full power.

@export var speed_share: float = 0.55        ## cruise and thruster speed
@export var dash_share: float = 0.6          ## dashes not aimed at the tether ship
@export var pull: float = 9.0

const COLOR := Color(0.4, 1.0, 0.35)
const SLACK := 4.0             ## no pull this close to the ship
const TOWARD := 0.6            ## a dash this much along the line counts as aimed at it

var _source: Node3D = null
var _left: float = 0.0


func is_held() -> bool:
	return _left > 0.0 and is_instance_valid(_source) and not (_source as Enemy).is_dead


func is_held_by(source: Node3D) -> bool:
	return is_held() and _source == source


func hook(source: Node3D, duration: float) -> void:
	if player.is_dead:
		return
	_source = source
	_left = duration
	Sound.play(&"hooked")
	Game.shake(0.2)
	player.look.flash_hull(COLOR)


func let_go(source: Node3D) -> void:
	if _source == source:
		_source = null
		_left = 0.0
		Fx.ring(player, player.global_position, Color(0.5, 1.0, 0.4), 2.5, 0.25)


func drag() -> float:
	return speed_share if is_held() else 1.0


## Speed share of a dash along `dir`.
func dash_drag(dir: Vector3) -> float:
	if not is_held():
		return 1.0
	return dash_share if dir.dot(_to_source().normalized()) < TOWARD else 1.0


func tick(delta: float) -> void:
	if _left <= 0.0:
		return
	_left -= delta
	if not is_held():
		_source = null
		return
	var to := _to_source()
	if not player.is_dashing and to.length() > SLACK:
		player.velocity += to.normalized() * pull * delta


func _to_source() -> Vector3:
	return Geo.to(player.global_position, _source.global_position)
