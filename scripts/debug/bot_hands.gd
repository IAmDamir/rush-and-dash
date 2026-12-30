class_name BotHands
extends Node
## What the bot can do: press the same keys as a person, and keep out of what hurts.

var player: Player
var side: float = 1.0            ## which way it circles, 1 or -1
var _dash_held: bool = false


func dash() -> void:
	if player.full_draw.is_drawing:
		return   # already held: Full Draw dashes when it is let go
	Input.action_press("dash")
	_dash_held = true


func thrust() -> void:
	Input.action_press("boost")


func can_dash() -> bool:
	var pays := player.energy.has(player.energy.dash_cost()) or player.blood.can_pay() and player.hull.health > player.hull.max_health * 0.5
	return pays and not player.is_dashing


## Lets go of the dash button, unless it is worth holding.
func let_go_of_dash(hold: bool) -> void:
	if _dash_held and not hold:
		Input.action_release("dash")
		_dash_held = false


func let_go(everything: bool = false) -> void:
	for a: String in ["move_up", "move_down", "move_left", "move_right", "boost"]:
		Input.action_release(a)
	if everything:
		Input.action_release("dash")


func move(v: Vector3) -> void:
	# Full-strength presses only: a keyboard player gets 8 directions, not analog steering.
	if v.x < -0.38: Input.action_press("move_left")
	if v.x > 0.38: Input.action_press("move_right")
	if v.z < -0.38: Input.action_press("move_up")
	if v.z > 0.38: Input.action_press("move_down")


func move_inside(way: Vector3) -> void:
	var flat := Geo.flat(player.global_position)
	if flat.length() > Game.ARENA_RADIUS - 4.0:
		way -= flat.normalized() * 1.5
	if way.length() > 0.1:
		move(way.normalized())


func avoid_hazards() -> Vector3:
	var push := Vector3.ZERO
	for n in get_tree().get_nodes_in_group("mines"):
		if (n as Mine).friendly:
			continue
		push += repel((n as Node3D).global_position, 4.0)
	for n in get_tree().get_nodes_in_group("rocks"):
		push += repel((n as FloatingRock).global_position, (n as FloatingRock).radius + 2.5)
	for n in get_tree().get_nodes_in_group("storms"):
		for p: Vector3 in (n as StormCell).pending_strikes:
			push += repel(p, 3.5) * 2.0
	for n in get_tree().get_nodes_in_group("vents"):
		if (n as FireVent).is_dangerous():
			push += repel((n as FireVent).global_position, FireVent.RADIUS + 2.2) * 2.0
	for n in get_tree().get_nodes_in_group("energy_beams"):
		var beam := n as EnergyBeam
		if beam.mode != EnergyBeam.Mode.OFF:
			push += repel(beam.closest(player.global_position), 3.4) * 2.0
	return push


## Of the two ways along `way`, the one the ship is already flying.
func keep_going(way: Vector3) -> Vector3:
	var speed := player.velocity.dot(way)
	return way * (signf(speed) if absf(speed) > 1.5 else side)


## Steps aside from shots about to hit. Like a person it only minds the few that come soonest.
func avoid_shots() -> Vector3:
	var push := Vector3.ZERO
	for n in get_tree().get_nodes_in_group("enemy_bullets"):
		var shot := n as EnemyBullet
		var off := Geo.to(shot.global_position, player.global_position)
		var speed := shot.velocity.length()
		if speed < 0.1 or off.length() > speed * 0.85:
			continue
		var way := shot.velocity / speed
		var ahead := off.dot(way)
		var aside := off - way * ahead
		if ahead < 0.0 or aside.length() > 1.7:
			continue
		var out := aside.normalized() if aside.length() > 0.5 else keep_going(Geo.right_of(way))
		push += out * (1.2 - ahead / (speed * 0.85))
	return push.limit_length(1.6)


func repel(from: Vector3, reach: float) -> Vector3:
	var d := Geo.to(from, player.global_position)
	var l := d.length()
	if l < 0.01 or l > reach:
		return Vector3.ZERO
	return d / l * (1.0 - l / reach)
