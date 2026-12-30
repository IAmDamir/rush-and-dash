class_name PlayerFlight
extends PlayerPart
## Cruising. Movement is screen-relative at full speed in every direction; the prow turns toward
## the aim point at a limited rate, and whips around for a moment after a dash.

@export var max_speed: float = 13.0
@export var acceleration: float = 42.0
@export var deceleration: float = 18.0
@export var turn_speed: float = 6.0          ## radians per second
@export var agile_turn: float = 3.5          ## turn rate multiplier while the world is slow
@export var whip_turn: float = 2.5           ## turn rate multiplier right after a dash
@export var whip_time: float = 0.4           ## for so many seconds
@export var draw_brake: float = 70.0         ## how hard it stops to draw a dash (Full Draw)
@export_range(0.0, 1.0) var side_thrust: float = 1.0     ## speed share when moving sideways to the prow
@export_range(0.0, 1.0) var reverse_thrust: float = 1.0  ## speed share when moving away from the prow


var _whip_left: float = 0.0


## The direction held on the keys or the left stick, up to length 1.
static func held_direction() -> Vector3:
	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	return Vector3(input.x, 0.0, input.y)


func dash_ended() -> void:
	_whip_left = whip_time


func steer(delta: float) -> void:
	var whip := whip_turn if _whip_left > 0.0 else 1.0
	_whip_left -= delta
	var to_aim := player.aim.offset()
	if to_aim.length() < 0.5:
		return
	var rate := turn_speed * (agile_turn if player.aim.is_agile() else whip) * player.reflexes.pace()
	player.rotation.y = rotate_toward(player.rotation.y, Geo.yaw(to_aim), rate * delta)


func cruise(delta: float) -> void:
	if player.full_draw.is_braking():
		player.velocity = player.velocity.move_toward(Vector3.ZERO, draw_brake * delta)
		return
	var dir := held_direction()
	if dir.length() <= 0.05:
		player.velocity = player.velocity.move_toward(Vector3.ZERO, deceleration * delta)
		return
	var along := dir.normalized().dot(player.get_forward())
	var efficiency := lerpf(side_thrust, 1.0 if along >= 0.0 else reverse_thrust, absf(along))
	var haste := player.reflexes.pace() * player.thrusters.after_speed()
	var target := dir.limit_length(1.0) * (max_speed * haste * player.tether.drag()) * efficiency
	# Above cruise speed (right after a dash) bleed off speed more gently: momentum.
	var rate := (acceleration if player.velocity.length() <= max_speed * haste else deceleration) * haste
	player.velocity = player.velocity.move_toward(target, rate * delta)


func keep_in_arena(delta: float) -> void:
	var flat := Geo.flat(player.global_position)
	var limit := Game.ARENA_RADIUS - 1.5
	var dist := flat.length()
	if dist <= limit:
		return
	var outward := flat / dist
	player.velocity -= outward * ((dist - limit) * 60.0) * delta
	var out_speed := player.velocity.dot(outward)
	if dist > Game.ARENA_RADIUS and out_speed > 0.0:
		player.velocity -= outward * out_speed
