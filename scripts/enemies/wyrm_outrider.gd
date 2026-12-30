class_name WyrmOutrider
extends Node3D
## A train of the Wyrm's pack that never lunges at the player. It goes by in one of two ways:
##  flank    through the arena along a marked lane beside the player. It bites, but never fires.
##  curtain  along the outside, out of reach. Every car fires across the floor at the same places,
##           so straight free lanes stay open between the rows of shots.

const CARS := 3
const CAR_GAP := 4.1
const OUTSIDE := 3.2           ## meters between the rim and the track of a curtain
const LEAD := 14.0             ## meters it covers before it passes the arena
const FIRE_SPAN := 0.8         ## it fires along this share of the arena
const TOO_CLOSE := 6.0
const HALF_WIDTH := 1.6
const NOSE := 3.0

@export var flank_speed: float = 30.0
@export var curtain_speed: float = 17.0
@export var column: float = 3.7            ## meters between two rows of shots
@export var shot_speed: float = 8.5
@export var shot_damage: float = 7.0
@export var bite_damage: float = 14.0

var is_out: bool = false
var bites: bool = false          ## a flank, not a curtain

var _cars: Array[Node3D] = []
var _rows: Array[int] = []       ## the row each car fired last
var _start := Vector3.ZERO
var _dir := Vector3.FORWARD
var _axis := Vector3.FORWARD     ## rows are counted along it, for both trains of a pair
var _shift: float = 0.0
var _speed: float = 25.0
var _gone: float = 0.0
var _delay: float = 0.0
var _bit: bool = false
var _lane: WarningLane


func _ready() -> void:
	top_level = true
	_lane = WarningLane.put_on(self)
	for i in CARS + 1:
		var car := Node3D.new()
		car.scale = Vector3.ONE * 1.15
		car.visible = false
		add_child(car)
		if i == 0:
			BossMeshes.build_wyrm_head(car)
		else:
			BossMeshes.build_wyrm_car(car, i == CARS)
		_cars.append(car)
		_rows.append(0)


## Through the arena along `dir`, `aside` meters to the right of its middle.
func flank(dir: Vector3, aside: float, delay: float) -> void:
	bites = true
	_bit = false
	_speed = flank_speed
	_set_out(dir, aside, delay)


## Along the outside, with the arena on its left (`side` 1) or right (-1).
func curtain(dir: Vector3, side: float, delay: float, axis: Vector3, shift: float) -> void:
	bites = false
	_speed = curtain_speed
	_axis = axis
	_shift = shift
	_set_out(dir, side * (Game.ARENA_RADIUS + OUTSIDE), delay)
	for i in _rows.size():
		_rows[i] = _row_at(_cars[i].global_position)


func _set_out(dir: Vector3, aside: float, delay: float) -> void:
	_dir = dir
	_start = Geo.right_of(dir) * aside - dir * (Game.ARENA_RADIUS + LEAD)
	_gone = 0.0
	_delay = delay
	is_out = true
	_line_up()
	for car in _cars:
		car.reset_physics_interpolation()


func leave() -> void:
	is_out = false
	_lane.visible = false
	for car in _cars:
		car.visible = false


## How far a point lies beside its track.
func aside_of(at: Vector3) -> Vector3:
	var rel := Geo.to(_start, at)
	return rel - _dir * rel.dot(_dir)


## `guns` is null while the boss may not attack.
func tick(delta: float, guns: BossGuns, player: Player) -> void:
	if not is_out:
		return
	if bites:
		_show_lane(guns != null)
	_delay -= delta
	if _delay > 0.0:
		return
	for car in _cars:
		car.visible = true
	_gone += _speed * delta
	_line_up()
	if _gone > (Game.ARENA_RADIUS + LEAD) * 2.0 + CAR_GAP * CARS:
		leave()
	elif guns != null and bites:
		_bite(player)
	elif guns != null:
		_fire(guns, player)


func _show_lane(on: bool) -> void:
	var from := _start + _dir * maxf(_gone, LEAD)
	var left := (Game.ARENA_RADIUS + LEAD) * 2.0 - LEAD - maxf(_gone, LEAD)
	if on and left > 1.0:
		_lane.lay(from, _dir, left, HALF_WIDTH * 2.0 + 0.8, _delay < 0.45)
	else:
		_lane.visible = false


func _bite(player: Player) -> void:
	if _bit or player.is_dead or player.is_invulnerable():
		return
	var off := aside_of(player.global_position)
	var behind := _gone + NOSE - Geo.to(_start, player.global_position).dot(_dir)
	if off.length() < HALF_WIDTH + 0.8 and behind > 0.0 and behind < NOSE * 2.0 + CAR_GAP * CARS:
		_bit = true
		player.take_damage(bite_damage, player.global_position)
		player.apply_push((off.normalized() if off.length() > 0.2 else Geo.right_of(_dir)) * 20.0)


func _row_at(at: Vector3) -> int:
	return floori((at.dot(_axis) + _shift) / column)


func _fire(guns: BossGuns, player: Player) -> void:
	for i in range(1, _cars.size()):
		var at := _cars[i].global_position
		var row := _row_at(at)
		if row == _rows[i]:
			continue
		var line := (maxi(row, _rows[i]) * column) - _shift   # the line it has just crossed
		_rows[i] = row
		if absf(line) > Game.ARENA_RADIUS * FIRE_SPAN or guns.is_quiet():
			continue
		var inward := -Geo.right_of(_dir) * signf(at.dot(Geo.right_of(_dir)))
		var from := at + inward * 2.0
		from += _axis * (line - from.dot(_axis))
		if from.distance_to(player.global_position) > TOO_CLOSE:
			guns.fire(from, inward, shot_speed, shot_damage)
			if i == 1:
				Sound.play(&"shot", at, -9.0, 0.8)


func _line_up() -> void:
	var turn := Basis(Vector3.UP, Geo.yaw(_dir)).scaled(Vector3.ONE * 1.15)
	for i in _cars.size():
		_cars[i].global_transform = Transform3D(turn, _start + _dir * (_gone - CAR_GAP * i))


## For the arrows at the edge of the screen.
func arrival() -> Dictionary:
	return {"at": _start + _dir * maxf(_gone, LEAD - 4.0), "dir": _dir, "blue": false} if is_out and bites and _gone < LEAD else {}
