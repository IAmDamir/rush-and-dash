class_name ElasticKnot
extends LooseHazard
## A tangle of stretched wire. It bursts and flings the ships around it, and for a while they bounce off
## each other and off the arena edge.

const REACH := 8.0
const BOUNCES := 3
const TIME := 5.0
const FLING := 25.0
const TURN := 50.0             ## degrees a ship is turned toward the nearest other one
const COLOR := Throwing.BOUNCE_COLOR


func _build() -> void:
	var wire := MeshKit.glow(COLOR, 0.85)
	var core := MeshKit.solid(Color(0.2, 0.36, 0.28))
	MeshKit.ball(_visual, 0.42, Vector3.ZERO, core, 8)
	for i in 5:
		var loop := MeshKit.ring(size - 0.12 * (i % 2), 0.14, wire if i % 2 == 0 else core, 20, 1.4)
		loop.rotation = Vector3(0.9 * i, 1.3 * i, 0.6 * i)
		_visual.add_child(loop)


func _physics_process(delta: float) -> void:
	super(delta)
	if not _gone:
		_visual.rotation += Vector3(0.5, 0.9, 0.0) * delta
		_visual.scale = _visual.scale.lerp(Vector3.ONE * (1.0 + 0.07 * sin(_age * 5.0)), 0.1)


func _go(_way: Vector3) -> void:
	var at := Geo.flat(global_position)
	for e in Enemy.alive(self):
		var off := Geo.to(at, e.global_position)
		if e.is_huge() or off.length() > REACH + e.hit_radius():
			continue
		var way := _toward_others(e, off.normalized() if off.length() > 0.1 else Vector3.RIGHT)
		Fx.beam(self, at, e.global_position, COLOR, 0.25)
		e.throwing.fling(way * FLING, BOUNCES, TIME)
		Game.count("flung")
	Sound.play(&"cut", at, 0.0, 0.6)
	Sound.play(&"blast", at, -4.0, 1.3)
	Fx.ring(self, at, COLOR, REACH, 0.35)
	Fx.burst(self, at, COLOR, 26, 15.0, 0.2)
	Fx.flash(self, at, COLOR, 6.0, 12.0, 0.35)
	Fx.warp(at, REACH, 2.0, 0.45)
	Game.shake(0.3)
	_pass_on(REACH)
	_vanish()
	queue_free()


## Away from the knot, and toward the nearest other ship.
func _toward_others(ship: Enemy, way: Vector3) -> Vector3:
	var best := INF
	var goal := way
	for e in Enemy.alive(self):
		var to := Geo.to(ship.global_position, e.global_position)
		if e != ship and to.length() < best and to.normalized().dot(way) > -0.3:
			best = to.length()
			goal = to.normalized()
	var turn := way.signed_angle_to(goal, Vector3.UP)
	return way.rotated(Vector3.UP, clampf(turn, -deg_to_rad(TURN), deg_to_rad(TURN)))
