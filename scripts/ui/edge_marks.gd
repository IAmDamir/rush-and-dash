class_name EdgeMarks
extends Control
## Points at enemy ships that are outside the view, from the edge of the screen: the ship's
## icon with an arrow. Drones get an arrow only, or a swarm would cover the edge. A mark
## swells and turns red while its ship is about to fire.

const INSET := 40.0
const CORNER := Vector2(460.0, 122.0)   ## the wave and scrap text at the top right
const SIDE := 26.0
const SHIP_ICONS := {&"gunboat": &"gunboat", &"mine_layer": &"mines", &"tether_ship": &"tether",
	&"shield_frigate": &"frigate", &"heavy_cruiser": &"cruiser"}
const CALM := Color(1.0, 0.62, 0.4)
const FIRING := Color(1.0, 0.22, 0.16)
const BLUE := StateLook.DASH_BLUE
const PLATE := Color(0.03, 0.05, 0.1, 0.78)

var player: Player
var _icons: Dictionary = {}   ## enemy instance id -> Icon


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var seen := {}
	var cam := get_viewport().get_camera_3d()
	if cam != null and is_instance_valid(player) and not player.is_dead:
		for e in Enemy.alive(self):
			if e.is_marked_offscreen() and e.data != null:
				_mark(cam, e, seen)
			for a in e.arrivals():
				_arrival(cam, a)
	for id: int in _icons.keys():
		if not seen.has(id):
			(_icons[id] as Icon).queue_free()
			_icons.erase(id)


func _mark(cam: Camera3D, e: Enemy, seen: Dictionary) -> void:
	var ship := e.get_global_transform_interpolated().origin
	var own := player.get_global_transform_interpolated().origin
	var from := cam.unproject_position(own)
	var to := cam.unproject_position(ship)
	if cam.is_position_behind(ship):
		to = from + Vector2(ship.x - own.x, ship.z - own.z) * 100.0
	elif get_viewport_rect().grow(-4.0).has_point(to):
		return
	var way := (to - from).normalized()
	var frame := get_viewport_rect().grow(-INSET)
	var at := to.clamp(frame.position, frame.end)
	if at.y < CORNER.y and at.x > frame.end.x + INSET - CORNER.x:
		at.y = CORNER.y
	var firing := e.is_about_to_fire()
	var color := FIRING if firing else CALM
	var icon_id: StringName = SHIP_ICONS.get(e.data.id, &"")
	if icon_id == &"":
		var big := e.is_in_group("boss")
		_arrow(at, way, (20.0 if e.shows_blue() else 15.0) if big else 8.0, BLUE if e.shows_blue() else (FIRING if big else Color(color, 0.85)))
		return
	var id := e.get_instance_id()
	seen[id] = true
	if not _icons.has(id):
		var made := Icon.make(icon_id, SIDE)
		add_child(made)
		_icons[id] = made
	var icon := _icons[id] as Icon
	var r := SIDE * (0.86 if firing else 0.74)
	draw_circle(at, r, PLATE)
	draw_arc(at, r, 0.0, TAU, 28, color, 3.5 if firing else 1.8, true)
	_arrow(at + way * (r + 7.0), way, 9.0 if firing else 7.0, color)
	icon.size = Vector2(SIDE, SIDE)
	icon.position = at - icon.size * 0.5


## Three arrows running into the picture where an attack will come in from, the way it will go.
func _arrival(cam: Camera3D, a: Dictionary) -> void:
	var from: Vector3 = a.at
	var dir: Vector3 = a.dir
	var frame := get_viewport_rect().grow(-INSET)
	# The first point of its way that is inside the picture.
	for i in 40:
		var p := from + dir * float(i) * 1.5
		if cam.is_position_behind(p):
			continue
		var at := cam.unproject_position(p)
		if not frame.has_point(at):
			continue
		if i == 0:
			return   # it starts inside the picture: the arrows on its lane are enough
		var way := (cam.unproject_position(p + dir) - at).normalized()
		if at.y < CORNER.y and at.x > frame.end.x + INSET - CORNER.x:
			at += way * 90.0
		var color := BLUE if a.blue else FIRING
		for k in 3:
			var lit := 0.35 + 0.65 * (0.5 + 0.5 * sin(Game.time * 14.0 - float(k) * 1.6))
			_arrow(at + way * 30.0 * float(k), way, 23.0, Color(color, lit))
		return


func _arrow(at: Vector2, way: Vector2, r: float, color: Color) -> void:
	var side := way.orthogonal()
	draw_colored_polygon(PackedVector2Array([at + way * r, at - way * r * 0.6 + side * r * 0.8, at - way * r * 0.6 - side * r * 0.8]), color)
