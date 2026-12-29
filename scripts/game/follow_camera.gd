class_name FollowCamera
extends Camera3D
## Tilted top-down camera that follows the player, leans toward the aim/movement
## direction, and shakes using a trauma value.

@export var offset: Vector3 = Vector3(0.0, 25.0, 13.5)
@export var follow_sharpness: float = 7.0
@export var lead_from_velocity: float = 0.25
@export var max_lead: float = 5.0
## How far the view leans toward the aim, in meters, with the mouse at the edge of the screen.
@export var aim_lead: Vector2 = Vector2(6.0, 6.0)
## The camera is tilted, so it sees further up the screen than down. This evens it out.
@export var down_shift: float = 3.0
## Distance in normal play, as a share of `offset`.
@export var base_view: float = 1.12
@export var max_shake_offset: float = 0.9
@export var trauma_decay: float = 1.6

const FOV := 50.0
const KICK := 1.5          ## degrees the view closes in for a kick of 1

## Extra shift of the view, to keep things around the player in frame. Eased in and out.
var frame_offset: Vector3 = Vector3.ZERO

## Distance of the camera, 1 is normal. Eased as well. Big ships need a wider view.
var view_scale: float = 1.0

var _view: float = 1.0
var _frame_goal: Vector3 = Vector3.ZERO
var _view_goal: float = 1.0
var _trauma: float = 0.0
var _kick: float = 0.0
var _kick_soft: float = 0.0
var _frame: Vector3 = Vector3.ZERO
var _lead: Vector3 = Vector3.ZERO
var _aim_soft: Vector3 = Vector3.ZERO
var _aim_lean: Vector3 = Vector3.ZERO
var _focus: Vector3 = Vector3.ZERO
var _noise_t: float = 0.0
var _noise := FastNoiseLite.new()
var _last_frame_usec: int = 0


func _ready() -> void:
	Game.camera = self
	# The camera moves every rendered frame itself, so it must not be interpolated.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	fov = FOV
	_noise.frequency = 2.5
	_noise.seed = randi()
	_last_frame_usec = Time.get_ticks_usec()
	if is_instance_valid(Game.player):
		_focus = Game.player.global_position
	_focus.z += down_shift
	global_position = _focus + offset * base_view
	look_at(_focus, Vector3.UP)


func add_trauma(amount: float) -> void:
	_trauma = minf(_trauma + amount, 1.0)


## Closes in on a hit for a moment (above 0), or opens up when the ship leaps off (below 0).
func kick(amount: float) -> void:
	_kick = clampf(_kick + amount, -1.5, 2.0)


## The lean follows the mouse on the screen, not the aim point in the world: that point moves
## with the camera, and the two would chase each other.
func _aim_goal(player: Player) -> Vector3:
	if Game.mode == &"title" or player.is_dead:
		return Vector3.ZERO
	var look := player.aim.look_offset()
	var pull := look * look.length()   # calm near the ship, full at the edge
	return Vector3(pull.x * aim_lead.x, 0.0, pull.y * aim_lead.y)


func _process(_delta: float) -> void:
	# Measure real time from the clock. Dividing `delta` by Engine.time_scale is wrong on
	# the frame where hitstop changes the time scale: that frame's delta was scaled with
	# the old value, so the camera would think 20x more time passed and snap forward.
	var now := Time.get_ticks_usec()
	var real_delta := clampf(float(now - _last_frame_usec) / 1_000_000.0, 0.0, 0.05)
	_last_frame_usec = now
	# Following runs on game time, so the camera freezes with the world during hitstop
	# and slows with it in slow motion. Only the shake below runs on real time.
	var game_delta := real_delta * Engine.time_scale
	var target := _focus
	var player := Game.player as Player
	if is_instance_valid(player):
		# Smooth the lead separately: velocity jumps on dash start, impacts and bounces.
		# Lead uses at most cruise speed, so a dash doesn't fling the camera ahead
		# and then swing it back when the ship bounces off a target.
		var lead_velocity := player.velocity.limit_length(player.flight.max_speed)
		var lead_target := (lead_velocity * lead_from_velocity).limit_length(max_lead)
		lead_target.y = 0.0
		_lead = _lead.lerp(lead_target, 1.0 - exp(-3.0 * game_delta))
		# Rendered (interpolated) position, not the 60 Hz physics position.
		target = player.get_global_transform_interpolated().origin + _lead
		_aim_soft = _aim_soft.lerp(_aim_goal(player), 1.0 - exp(-8.0 * real_delta))
		_aim_lean = _aim_lean.lerp(_aim_soft, 1.0 - exp(-8.0 * real_delta))
		target += _aim_lean + Vector3(0.0, 0.0, down_shift)
		# Eased twice, so a new framing starts as gently as it ends.
		_frame_goal = _frame_goal.lerp(frame_offset, 1.0 - exp(-6.0 * game_delta))
		_frame = _frame.lerp(_frame_goal, 1.0 - exp(-6.0 * game_delta))
		target += _frame
	_focus = _focus.lerp(target, 1.0 - exp(-follow_sharpness * game_delta))
	_view_goal = lerpf(_view_goal, view_scale, 1.0 - exp(-5.0 * game_delta))
	_view = lerpf(_view, _view_goal, 1.0 - exp(-5.0 * game_delta))
	global_position = _focus + offset * _view * base_view
	look_at(_focus, Vector3.UP)

	# Eased in as well as out, so that it never snaps.
	_kick = lerpf(_kick, 0.0, 1.0 - exp(-6.0 * real_delta))
	_kick_soft = lerpf(_kick_soft, _kick, 1.0 - exp(-22.0 * real_delta))
	fov = FOV - KICK * _kick_soft

	_trauma = maxf(_trauma - trauma_decay * real_delta, 0.0)
	var shake := _trauma * _trauma
	_noise_t += real_delta * 60.0
	h_offset = _noise.get_noise_2d(_noise_t, 0.0) * max_shake_offset * shake
	v_offset = _noise.get_noise_2d(0.0, _noise_t) * max_shake_offset * shake
