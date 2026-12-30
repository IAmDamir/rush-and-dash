class_name TripWire
extends SlingWeb
## The wire of the Tripwire upgrade: a small sling web of the player's own. Whatever goes through it
## fast, a dash or a thrown ship, is flung on, and the wire blows up along its whole length.

const LIFE := 6.0
const REACH := 3.0
const SHARE := 0.4             ## how much further a dash through it flies
const ENDING := 1.0
const COLOR := Color(1.0, 0.68, 0.35)

var damage: float = 24.0
var _life: float = LIFE


func _init() -> void:
	holds_ships = false
	dash_share = SHARE
	post_color = COLOR
	post_size = 0.55


func time_left() -> float:
	return 0.0 if _removing else _life


func _physics_process(delta: float) -> void:
	super(delta)
	if _removing:
		return
	_life -= delta
	visible = _life > ENDING or fmod(_life, 0.18) > 0.07
	if _life <= 0.0:
		remove()


func _struck() -> void:
	visible = true
	Sound.play(&"blast", global_position)
	Game.shake(0.3)
	Fx.slash(self, global_position, _along, COLOR, length + REACH, 1.6, 0.3)
	for i in 4:
		var at := _a.lerp(_b, (i + 0.5) / 4.0)
		Fx.burst(self, at, COLOR, 12, 12.0, 0.2)
		Fx.ring(self, at, COLOR, REACH, 0.28)
	Fx.flash(self, global_position, COLOR, 5.0, length, 0.3)
	Game.count("trips")
	remove()
	for e in Enemy.alive(self):
		if e.is_dead:   # one of the others may have taken it along
			continue
		var at := Geo.flat(e.global_position)
		var near := Geometry3D.get_closest_point_to_segment(at, _a, _b)
		if near.distance_to(at) > REACH + e.hit_radius():
			continue
		Fx.number(self, e.global_position, e.shown_damage(damage), COLOR)
		e.take_ram(damage, (at - near).normalized() * 12.0, &"blast")
