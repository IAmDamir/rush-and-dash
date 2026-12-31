class_name WildOrb
extends LooseHazard
## A ball that will not stop: it ricochets off ships, rocks and the arena edge, and hurts every ship it
## hits. A dash sends it off, and another one turns it round.

const SPEED := 34.0
const DAMAGE := 14.0
const BOUNCES := 10
const TURN := 32.0             ## degrees it bends to the nearest other ship when it bounces
const AGAIN := 0.25            ## seconds before it can hit the same thing again
const LIFE := 9.0
const COLOR := Color(1.0, 0.35, 0.75)

var _way: Vector3 = Vector3.FORWARD
var _bounces: int = BOUNCES
var _life: float = LIFE
var _wait: Dictionary = {}     ## instance id -> _age from which it counts again
var _core: StandardMaterial3D


func _build() -> void:
	size = 0.9
	_core = MeshKit.glow(COLOR, 1.5)
	MeshKit.ball(_visual, 0.7, Vector3.ZERO, _core, 16)
	var shell := MeshKit.solid(Color(0.32, 0.28, 0.4))
	for tilt: Vector3 in [Vector3(0.5, 0.0, 0.3), Vector3(-0.9, 0.4, 0.5), Vector3(0.2, 0.9, -1.1)]:
		var band := MeshKit.ring(size, 0.17, shell, 24)
		band.rotation = tilt
		_visual.add_child(band)


func _go(way: Vector3) -> void:
	_way = way
	Sound.play(&"deflect", global_position)
	StateLook.apply(_visual, &"")


func glow() -> Dictionary:
	return {"radius": 4.5, "color": COLOR, "energy": 0.55} if _is_off else super()


## A second dash turns it round.
func on_dash(player: Player, dir: Vector3) -> void:
	if _is_off and not _gone and _is_free(player) and player.things.touches(global_position, size):
		_wait[player.get_instance_id()] = _age + AGAIN * 2.0
		_way = player.things.aimed(global_position, dir, 16.0, 22.0)
		Fx.flash(self, global_position, StateLook.DASH_BLUE, 3.5, 7.0, 0.25)
		return
	if not _is_off:
		super(player, dir)
		_wait[player.get_instance_id()] = _age + AGAIN * 2.0   # this very dash is still going through it


func _physics_process(delta: float) -> void:
	super(delta)
	if not _gone:
		_visual.rotation += Vector3(1.3, 2.1, 0.7) * delta * (7.0 if _is_off else 0.5)


func _fly(delta: float) -> void:
	global_position += _way * SPEED * delta
	_life -= delta
	Fx.burst(self, global_position, COLOR, 1, 2.0, 0.16)
	var out := Geo.flat(global_position)
	if out.length() > Game.ARENA_RADIUS - size and _way.dot(out) > 0.0:
		_bounce(-out.normalized(), null)
	for e in Enemy.alive(self):
		if _touches(e, e.hit_radius()):
			_hurt(e)
	for group: String in ["rocks", "plates"]:
		for n in get_tree().get_nodes_in_group(group):
			var rock := n as FloatingRock
			if not rock.is_thrown() and _touches(rock, rock.radius):
				_bounce(Geo.to(rock.global_position, global_position).normalized(), rock)
				if rock is HotRock:
					Game.count("hazards_set_off")
					rock.punt(Geo.to(global_position, rock.global_position))
	for n in get_tree().get_nodes_in_group("loose"):
		var other := n as LooseHazard
		if other != null and other != self and _touches(other, other.size):
			other.set_off(_way)
	if _bounces <= 0 or _life <= 0.0:
		_pop()


## True once each time it reaches something.
func _touches(thing: Node3D, radius: float) -> bool:
	return _is_free(thing) and Geo.to(global_position, thing.global_position).length() < size + radius


func _is_free(thing: Node3D) -> bool:
	return _age >= float(_wait.get(thing.get_instance_id(), 0.0))


func _hurt(e: Enemy) -> void:
	_bounce(Geo.to(e.global_position, global_position).normalized(), e)
	Game.count("orb_hits")
	Fx.number(self, e.global_position, e.shown_damage(DAMAGE), COLOR)
	e.take_ram(DAMAGE, Geo.to(global_position, e.global_position).normalized() * 8.0, &"orb")


## Off something whose surface faces `normal`, and on toward the nearest ship but `from`.
func _bounce(normal: Vector3, from: Node3D) -> void:
	_bounces -= 1
	if _way.dot(normal) < 0.0:
		_way = _way.bounce(normal)
	var goal: Enemy = null
	var best := INF
	for e in Enemy.alive(self):
		var d := Geo.to(global_position, e.global_position).length()
		if e != from and d < best:
			best = d
			goal = e
	if goal != null:
		var turn := _way.signed_angle_to(Geo.to(global_position, goal.global_position).normalized(), Vector3.UP)
		_way = _way.rotated(Vector3.UP, clampf(turn, -deg_to_rad(TURN), deg_to_rad(TURN)))
	if _way.dot(normal) < 0.15:
		_way += normal * 0.4
	_way = Geo.flat(_way).normalized()
	if from != null:
		_wait[from.get_instance_id()] = _age + AGAIN
	Sound.play(&"deflect", global_position, -4.0, 1.0 + 0.07 * (BOUNCES - _bounces))
	Fx.ring(self, global_position, COLOR, 2.4, 0.2)
	Fx.burst(self, global_position, COLOR, 7, 9.0, 0.14)


func _pop() -> void:
	Fx.burst(self, global_position, COLOR, 26, 13.0, 0.2)
	Fx.ring(self, global_position, COLOR, 3.6, 0.3)
	Sound.play(&"shatter", global_position, -4.0, 1.3)
	_vanish()
	queue_free()
