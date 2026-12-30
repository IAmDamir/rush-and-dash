class_name Icon
extends Control
## A small drawing of one upgrade or one enemy ship. Drawn by hand, since the web font has no
## symbols. All coordinates run from 0 to 1 across the icon.
##
## Every upgrade speaks the same language, so that an icon can be read before its card is:
##  - the player's ship is white, enemy ships are red, enemy shots are orange
##  - what the card does has the color of its type, with a hot white core where it is strongest
## Shapes are lit from above and have a dark outline, which keeps them apart where they overlap.
## The small signs on the corners of a card are flat, see FLAT.

const HOLE := Color(0.06, 0.09, 0.16)    ## the dark of the cards, for cut-outs
const INK := Color(0.015, 0.025, 0.06)   ## outlines
const SHIP := Color(0.9, 0.95, 1.0)
const FOE := Color(0.96, 0.27, 0.3)
const SHOT := Color(1.0, 0.6, 0.25)
const BLOOD := Color(0.95, 0.2, 0.27)
const HOT := Color(1.0, 0.98, 0.9)
const UP := -90.0
const FLAT := [&"range", &"time", &"stacks", &"rarity", &"pip"]

var id: StringName = &""
var tint: Color = Color.WHITE
var is_dim: bool = false      ## can't be bought: everything turns gray
var _layer: Array = []        ## [points, color] of the shapes that share one outline
var _is_joined: bool = false


static func make(what: StringName, side: float, color: Color = Color.WHITE) -> Icon:
	var i := Icon.new()
	i.id = what
	i.tint = color
	i.custom_minimum_size = Vector2(side, side)
	i.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	i.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return i


static func upgrade(what: StringName, side: float, enabled: bool = true) -> Icon:
	var i := make(what, side, Upgrades.TYPE_COLORS[Upgrades.type_of(what)])
	i.is_dim = not enabled
	return i


# --- Paint --------------------------------------------------------------------------------

## A filled shape, lighter at the height `top` and darker at `bottom`, with a smooth edge.
static func paint(on: CanvasItem, points: PackedVector2Array, color: Color, top: float, bottom: float, depth: float = 0.32) -> void:
	var colors := PackedColorArray()
	for p in points:
		var t := clampf((p.y - top) / maxf(bottom - top, 0.01), 0.0, 1.0)
		colors.append(color.lightened(depth * (1.0 - 2.0 * t)) if t < 0.5 else color.darkened(depth * (2.0 * t - 1.0)))
	on.draw_polygon(points, colors)
	var edge := points.duplicate()
	edge.append(points[0])
	colors.append(colors[0])
	on.draw_polyline_colors(edge, colors, 1.0, true)


static func gray(color: Color) -> Color:
	var l := color.get_luminance() * 0.62
	return Color(l * 0.86, l * 0.96, l * 1.14, color.a)


## The metal of a frame around something that can't be bought. It still shows its tier.
static func dull(metal: Color) -> Color:
	return metal.lerp(gray(metal), 0.35).darkened(0.4)


func _put(points: PackedVector2Array, color: Color) -> void:
	if points.size() < 3:
		return
	_layer.append([points, gray(color) if is_dim else color])
	if not _is_joined:
		_flush()


## Shapes between _join() and _part() are one object: no outline runs between them.
func _join() -> void:
	_is_joined = true


func _part() -> void:
	_is_joined = false
	_flush()


func _flush() -> void:
	var is_flat := id in FLAT
	var side := custom_minimum_size.x
	if not is_flat:
		for l: Array in _layer:
			for ring in Geometry2D.offset_polygon(l[0], maxf(side * 0.032, 1.0), Geometry2D.JOIN_ROUND):
				if not Geometry2D.is_polygon_clockwise(ring):
					draw_colored_polygon(ring, INK)
	for l: Array in _layer:
		_over(l[0], l[1])
	_layer.clear()


## Paints on top of what is there, without an outline.
func _over(points: PackedVector2Array, color: Color) -> void:
	paint(self, points, color, _at(0, 0).y, _at(0, 1).y, 0.0 if id in FLAT else 0.32)


# --- Tools --------------------------------------------------------------------------------

func _at(x: float, y: float) -> Vector2:
	return Vector2(x, y) * custom_minimum_size.x + (size - custom_minimum_size) * 0.5


func _points(flat: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, flat.size(), 2):
		out.append(_at(float(flat[i]), float(flat[i + 1])))
	return out


func _soft(color: Color = tint) -> Color:
	return color.lerp(HOLE, 0.5)


func _stroke(points: PackedVector2Array, color: Color, width: float) -> void:
	var was_joined := _is_joined
	_join()
	var half := points.size() / 2
	# A closed line would leave a hole in its outline, so it is painted in two halves.
	var is_closed := points.size() > 3 and points[0].distance_to(points[points.size() - 1]) < 0.5
	for run: PackedVector2Array in [points.slice(0, half + 1), points.slice(half)] if is_closed else [points]:
		for ring in Geometry2D.offset_polyline(run, maxf(custom_minimum_size.x * width, 1.5) * 0.5, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND):
			if not Geometry2D.is_polygon_clockwise(ring):
				_put(ring, color)
	if not was_joined:
		_part()


func _line(flat: Array, color: Color = tint, width: float = 0.08) -> void:
	_stroke(_points(flat), color, width)


func _arc(x: float, y: float, r: float, from: float = 0.0, to: float = 360.0, color: Color = tint, width: float = 0.08) -> void:
	var out := PackedVector2Array()
	for i in 33:
		var a := deg_to_rad(lerpf(from, to, i / 32.0))
		out.append(_at(x + cos(a) * r, y + sin(a) * r))
	_stroke(out, color, width)


func _shape(flat: Array, color: Color = tint) -> void:
	_put(_points(flat), color)


## A closed shape with round sides. A point given twice stays a corner.
func _round(flat: Array) -> PackedVector2Array:
	var p := _points(flat)
	var n := p.size()
	var out := PackedVector2Array()
	for i in n:
		if p[i].distance_to(p[(i + 1) % n]) < 0.01:
			continue
		for k in 6:
			out.append(p[i].cubic_interpolate(p[(i + 1) % n], p[(i + n - 1) % n], p[(i + 2) % n], k / 6.0))
	return out


func _dot(x: float, y: float, r: float, color: Color = tint) -> void:
	_put(_around(x, y, r, 24), color)


## Points around a circle: a regular polygon, or a star when `inner` differs from `r`.
func _around(x: float, y: float, r: float, corners: int, start: float = UP, inner: float = -1.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := corners if inner < 0.0 else corners * 2
	for i in n:
		var a := deg_to_rad(start) + TAU * i / n
		var far := r if inner < 0.0 or i % 2 == 0 else inner
		out.append(_at(x + cos(a) * far, y + sin(a) * far))
	return out


## Points given around the origin, turned by `angle`, scaled by `r` and moved to x, y.
func _placed(flat: Array, x: float, y: float, r: float, angle: float = 0.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, flat.size(), 2):
		var q := Vector2(float(flat[i]), float(flat[i + 1])).rotated(deg_to_rad(angle)) * r
		out.append(_at(x + q.x, y + q.y))
	return out


## The player's ship, small, pointing at `angle` degrees (0 = right). One side lies in shadow.
func _ship(x: float, y: float, r: float, angle: float = UP, color: Color = SHIP) -> void:
	_put(_placed([1.15, 0.0, -0.8, 0.76, -0.42, 0.0, -0.8, -0.76], x, y, r, angle), color)
	var c := gray(color) if is_dim else color
	_over(_placed([1.15, 0.0, -0.8, 0.76, -0.42, 0.0], x, y, r, angle), c.lerp(Color(0.2, 0.32, 0.55), 0.42))


## An enemy ship: a red hull with a dark core.
func _foe(x: float, y: float, r: float, color: Color = FOE) -> void:
	_put(_around(x, y, r, 6), color)
	var c := gray(color) if is_dim else color
	_over(_around(x, y, r * 0.56, 6), c.darkened(0.62))
	_over(_around(x, y, r * 0.22, 6), c.lightened(0.45))


func _shot(x: float, y: float, r: float) -> void:
	_dot(x, y, r, SHOT)
	_over(_around(x, y, r * 0.5, 16), gray(HOT) if is_dim else HOT)


## A blast: a star with a hot core.
func _burst(x: float, y: float, r: float, corners: int = 8, color: Color = tint, start: float = UP) -> void:
	_put(_around(x, y, r, corners, start, r * 0.52), color)
	_over(_around(x, y, r * 0.56, corners, start, r * 0.27), gray(HOT) if is_dim else HOT)


const FLAME := [0.08, -0.5, 0.08, -0.5, 0.17, -0.24, 0.35, 0.02, 0.36, 0.26, 0.2, 0.46, -0.04, 0.5, -0.27, 0.42,
	-0.37, 0.18, -0.31, -0.06, -0.24, -0.24, -0.24, -0.24, -0.13, -0.06, -0.02, -0.2]


func _flame(x: float, y: float, h: float, color: Color = tint) -> void:
	_put(_flame_points(x, y, h), color)
	var core := HOT.lerp(Color(1.0, 0.85, 0.35), 0.6)
	_over(_flame_points(x, y + h * 0.17, h * 0.52), gray(core) if is_dim else core)


func _flame_points(x: float, y: float, h: float) -> PackedVector2Array:
	var flat := []
	for i in range(0, FLAME.size(), 2):
		flat.append(x + float(FLAME[i]) * h)
		flat.append(y + float(FLAME[i + 1]) * h)
	return _round(flat)


## A trail: a point at the first end, `width` wide at the second.
func _streak(x0: float, y0: float, x1: float, y1: float, width: float, color: Color = tint) -> void:
	var side := Vector2(x1 - x0, y1 - y0).orthogonal().normalized() * width * 0.5
	_put(_points([x0, y0, x1 + side.x, y1 + side.y, x1 - side.x, y1 - side.y]), color)


## A line that ends in an arrowhead. The head sits on the last point.
func _arrow(flat: Array, color: Color = tint, width: float = 0.1, head: float = 0.18) -> void:
	var n := flat.size()
	var tip := Vector2(flat[n - 2], flat[n - 1])
	var way := (tip - Vector2(flat[n - 4], flat[n - 3])).normalized()
	var short := flat.duplicate()
	short[n - 2] = tip.x - way.x * head * 0.7
	short[n - 1] = tip.y - way.y * head * 0.7
	_join()
	_line(short, color, width)
	_tip(tip, way, head, color)
	_part()


func _tip(at: Vector2, way: Vector2, head: float, color: Color = tint) -> void:
	_put(_placed([0.0, 0.0, -1.35, 0.86, -1.35, -0.86], at.x, at.y, head, rad_to_deg(way.angle())), color)


## The charge sign, filling a box `h` high.
func _bolt(x: float, y: float, h: float, color: Color = tint) -> void:
	_put(_placed([0.12, -0.5, -0.32, 0.08, -0.04, 0.08, -0.14, 0.5, 0.32, -0.1, 0.05, -0.1], x, y, h), color)


## One pip of energy.
func _pip(x: float, y: float, h: float) -> void:
	_put(_placed([-0.2, -0.42, 0.1, -0.5, 0.22, 0.0, 0.1, 0.5, -0.2, 0.42, -0.1, 0.0], x, y, h), UiKit.DASH)


# --- Drawings -----------------------------------------------------------------------------

func _draw() -> void:
	var soft := _soft()
	match id:
		# Dash
		&"overcharge":        # lightning, hot inside
			_put(_around(0.5, 0.5, 0.5, 10, UP, 0.34), soft)
			_bolt(0.5, 0.5, 0.96)
			_over(_placed([0.1, -0.36, -0.2, 0.03, 0.02, 0.03, -0.06, 0.3, 0.2, -0.05, 0.0, -0.05], 0.5, 0.5, 0.96), gray(HOT) if is_dim else HOT)
		&"afterburners":      # a ship on long flames
			_streak(0.02, 0.62, 0.4, 0.24, 0.1, soft)
			_streak(0.38, 0.98, 0.76, 0.6, 0.1, soft)
			_streak(0.0, 1.0, 0.56, 0.44, 0.34)
			_over(_points([0.14, 0.86, 0.6, 0.48, 0.52, 0.4]), gray(HOT) if is_dim else HOT)
			_ship(0.7, 0.3, 0.32, -45.0)
		&"fast_recharge":     # round again
			_join()
			_arc(0.5, 0.5, 0.39, -35.0, 235.0, tint, 0.13)
			_tip(Vector2(0.52, 0.08), Vector2(0.9, -0.3).normalized(), 0.21)
			_part()
			_bolt(0.5, 0.52, 0.5, HOT)
		&"focus_lens":        # a lens gathers rays
			_streak(0.94, 0.5, 0.3, 0.2, 0.12, soft)
			_streak(0.94, 0.5, 0.3, 0.8, 0.12, soft)
			_line([0.02, 0.24, 0.36, 0.24], soft, 0.09)
			_line([0.02, 0.76, 0.36, 0.76], soft, 0.09)
			_put(_round([0.4, 0.02, 0.4, 0.02, 0.56, 0.26, 0.6, 0.5, 0.56, 0.74, 0.4, 0.98, 0.4, 0.98, 0.24, 0.74, 0.2, 0.5, 0.24, 0.26]), tint)
			_line([0.34, 0.32, 0.31, 0.5, 0.33, 0.62], HOT, 0.05)
			_burst(0.87, 0.5, 0.17, 4)
		&"capacitor":         # a battery with one more cell
			_shape([0.84, 0.36, 0.98, 0.36, 0.98, 0.64, 0.84, 0.64], soft)
			_shape([0.02, 0.2, 0.87, 0.2, 0.87, 0.8, 0.02, 0.8])
			_over(_points([0.1, 0.28, 0.79, 0.28, 0.79, 0.72, 0.1, 0.72]), HOLE)
			for x: float in [0.15, 0.36]:
				_over(_points([x, 0.34, x + 0.15, 0.34, x + 0.15, 0.66, x, 0.66]), gray(tint) if is_dim else tint)
			_join()
			_line([0.67, 0.36, 0.67, 0.64], HOT, 0.09)
			_line([0.55, 0.5, 0.79, 0.5], HOT, 0.09)
			_part()
		&"glass_reactor":     # a cracked crystal
			_shape([0.02, 0.2, 0.16, 0.1, 0.18, 0.3], soft)
			_shape([0.98, 0.78, 0.84, 0.92, 0.82, 0.7], soft)
			_shape([0.5, 0.0, 0.84, 0.26, 0.76, 0.76, 0.5, 1.0, 0.24, 0.76, 0.16, 0.26])
			_over(_points([0.5, 0.0, 0.84, 0.26, 0.5, 0.38]), gray(HOT) if is_dim else tint.lightened(0.6))
			_over(_points([0.16, 0.26, 0.5, 0.38, 0.5, 1.0, 0.24, 0.76]), soft)
			_line([0.72, 0.12, 0.5, 0.4, 0.66, 0.54, 0.44, 0.7, 0.54, 0.9], INK, 0.055)
		&"clean_cut":         # a ship in two halves
			_put(_placed([-0.62, -0.78, 0.3, -0.98, 0.42, -0.72, -0.72, 0.42, -0.98, 0.2], 0.47, 0.47, 0.46), FOE)
			_put(_placed([0.62, 0.78, -0.3, 0.98, -0.42, 0.72, 0.72, -0.42, 0.98, -0.2], 0.53, 0.53, 0.46), FOE)
			_streak(0.0, 1.0, 0.52, 0.48, 0.13)
			_streak(1.0, 0.0, 0.48, 0.52, 0.13)
			_line([0.26, 0.74, 0.74, 0.26], HOT, 0.05)
		&"full_draw":         # a triangle closes in on the ship
			_line([0.5, 0.05, 0.95, 0.9, 0.05, 0.9, 0.5, 0.05], soft, 0.07)
			_line([0.5, 0.24, 0.8, 0.8, 0.2, 0.8, 0.5, 0.24], tint, 0.08)
			_ship(0.5, 0.62, 0.2)
		&"open_wound":        # three cuts in the same ship
			_foe(0.5, 0.5, 0.46)
			for x: float in [0.26, 0.5, 0.74]:
				_put(_points([x + 0.2, 0.04, x + 0.03, 0.56, x - 0.2, 0.96, x - 0.05, 0.44]), tint if x != 0.5 else HOT)
		&"crosscut":          # two lines cross and burst
			_line([0.06, 0.94, 0.94, 0.06], tint, 0.12)
			_line([0.06, 0.06, 0.94, 0.94], tint, 0.12)
			_burst(0.5, 0.5, 0.36)
		&"skewer":            # through one ship after the other
			_streak(0.0, 1.0, 0.66, 0.34, 0.16)
			_foe(0.24, 0.76, 0.2)
			_foe(0.53, 0.47, 0.2)
			_line([0.1, 0.9, 0.66, 0.34], HOT, 0.05)
			_ship(0.79, 0.21, 0.23, -45.0)
		&"grudge":            # a mark on one ship
			_foe(0.5, 0.5, 0.27)
			for a: float in [20.0, 110.0, 200.0, 290.0]:
				_arc(0.5, 0.5, 0.41, a, a + 50.0, tint, 0.09)
			for way: Vector2 in [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]:
				_streak(0.5 + way.x * 0.25, 0.5 + way.y * 0.25, 0.5 + way.x * 0.5, 0.5 + way.y * 0.5, 0.14)
		&"phantom_dash":      # a ghost flies the same line again
			_streak(0.26, 1.0, 0.62, 0.64, 0.14, soft)
			_streak(0.0, 0.74, 0.36, 0.38, 0.14, soft)
			_ship(0.7, 0.6, 0.3, -45.0, tint)
			_ship(0.42, 0.32, 0.3, -45.0)
		&"dash_row":          # one dash after the other
			for k in 3:
				_put(_placed([0.55, 0.0, -0.15, 0.7, -0.6, 0.7, 0.0, 0.0, -0.6, -0.7, -0.15, -0.7], 0.12 + 0.18 * k, 0.88 - 0.18 * k, 0.24 + 0.03 * k, -45.0),
					soft if k == 0 else tint.lerp(soft, 0.45) if k == 1 else tint)
			_ship(0.76, 0.24, 0.27, -45.0)
		&"backdraft":         # fire to all sides
			for i in 6:
				var way := Vector2.from_angle(TAU * i / 6.0 - PI * 0.5)
				_put(_placed([1.0, 0.0, 0.72, 0.2, 0.3, 0.13, 0.3, -0.13, 0.72, -0.2], 0.5, 0.5, 0.52, rad_to_deg(way.angle())), tint)
				_over(_placed([0.86, 0.0, 0.68, 0.09, 0.3, 0.05, 0.3, -0.05, 0.68, -0.09], 0.5, 0.5, 0.52, rad_to_deg(way.angle())), gray(HOT) if is_dim else Color(1.0, 0.85, 0.4))
			_dot(0.5, 0.5, 0.23, HOLE)
			_ship(0.5, 0.51, 0.17)
		# Reflex
		&"follow_up":         # turn away after a hit
			_foe(0.24, 0.26, 0.24)
			_line([0.5, 0.98, 0.42, 0.5, 0.66, 0.42], tint, 0.12)
			_burst(0.38, 0.44, 0.17, 6)
			_ship(0.78, 0.38, 0.23, -18.0)
		&"siphon":            # a destroyed ship runs into a cell
			_foe(0.5, 0.18, 0.2)
			_arrow([0.5, 0.36, 0.5, 0.72], tint, 0.13, 0.2)
			_line([0.12, 0.56, 0.12, 0.92, 0.88, 0.92, 0.88, 0.56], SHIP, 0.11)
			_pip(0.27, 0.68, 0.26)
			_pip(0.76, 0.68, 0.26)
		&"bullet_time":       # an hourglass
			_shape([0.2, 0.1, 0.8, 0.1, 0.78, 0.28, 0.56, 0.5, 0.78, 0.72, 0.8, 0.9, 0.2, 0.9, 0.22, 0.72, 0.44, 0.5, 0.22, 0.28], soft)
			_over(_points([0.32, 0.26, 0.68, 0.26, 0.5, 0.46]), gray(HOT) if is_dim else HOT)
			_over(_points([0.28, 0.86, 0.72, 0.86, 0.68, 0.76, 0.5, 0.62, 0.32, 0.76]), gray(HOT) if is_dim else HOT)
			_line([0.14, 0.08, 0.86, 0.08], tint, 0.13)
			_line([0.14, 0.92, 0.86, 0.92], tint, 0.13)
		&"adrenaline":        # a pulse
			_line([0.04, 0.56, 0.26, 0.56, 0.4, 0.12, 0.58, 0.9, 0.72, 0.42, 0.8, 0.56, 0.96, 0.56], tint, 0.13)
			_line([0.27, 0.54, 0.4, 0.14, 0.58, 0.88, 0.71, 0.44], HOT, 0.04)
		&"chain_reaction":    # one blast sets off the next
			_burst(0.8, 0.82, 0.18, 7, soft)
			_burst(0.7, 0.52, 0.28, 8)
			_burst(0.34, 0.36, 0.36, 9)
		&"near_miss":         # a shot goes by
			_ship(0.32, 0.62, 0.37)
			_streak(0.42, 0.0, 0.82, 0.56, 0.2, SHOT.darkened(0.25))
			_shot(0.84, 0.6, 0.15)
		&"turncoat":          # a shot turns round
			_streak(0.02, 0.2, 0.5, 0.2, 0.12, SHOT.darkened(0.25))
			_arrow([0.5, 0.2, 0.68, 0.23, 0.82, 0.35, 0.86, 0.5, 0.82, 0.65, 0.68, 0.76, 0.42, 0.78], tint, 0.13, 0.2)
			_shot(0.5, 0.2, 0.13)
			_foe(0.17, 0.78, 0.17)
		&"held_breath":       # hits wait
			_put(_around(0.5, 0.5, 0.54, 10, UP, 0.34), soft)
			_shape([0.26, 0.2, 0.44, 0.2, 0.44, 0.8, 0.26, 0.8], HOT)
			_shape([0.56, 0.2, 0.74, 0.2, 0.74, 0.8, 0.56, 0.8], HOT)
		&"singularity":       # a whirl
			_foe(0.86, 0.17, 0.13)
			_foe(0.12, 0.86, 0.13)
			for k in 3:
				var arm := PackedVector2Array()
				for i in 16:
					var t := i / 15.0
					var a := k * TAU / 3.0 + t * 2.6
					arm.append(_at(0.5 + cos(a) * lerpf(0.16, 0.45, t), 0.5 + sin(a) * lerpf(0.16, 0.45, t)))
				_stroke(arm, tint, 0.1)
			_dot(0.5, 0.5, 0.19, INK)
			_arc(0.5, 0.5, 0.17, 0.0, 360.0, HOT, 0.05)
		&"nova":              # a great star
			_put(_around(0.5, 0.5, 0.52, 8, UP + 22.5, 0.2), soft)
			_burst(0.5, 0.5, 0.5, 8)
			_dot(0.5, 0.5, 0.14, HOT)
		&"shockwave":         # a ship at the heart of its blast
			_arc(0.5, 0.5, 0.45, 0.0, 360.0, soft, 0.08)
			_arc(0.5, 0.5, 0.31, 0.0, 360.0, tint, 0.1)
			_ship(0.5, 0.52, 0.17)
		&"magazine":          # shots circle the ship
			_arc(0.5, 0.5, 0.4, 0.0, 360.0, tint, 0.06)
			_ship(0.5, 0.52, 0.24)
			for i in 6:
				var way := Vector2.from_angle(TAU * i / 6.0 + 0.52)
				_shot(0.5 + way.x * 0.4, 0.5 + way.y * 0.4, 0.105)
		&"crossfire":         # two drones cut to where the ship lands
			_streak(0.08, 0.98, 0.42, 0.34, 0.12, soft)
			_streak(0.92, 0.98, 0.58, 0.34, 0.12, soft)
			_ship(0.22, 0.72, 0.21, -62.0, tint)
			_ship(0.78, 0.72, 0.21, -118.0, tint)
			_ship(0.5, 0.26, 0.29)
		&"tripwire":          # a wire between two posts, and the way through it
			_streak(0.5, 1.0, 0.5, 0.42, 0.18, soft)
			_line([0.12, 0.64, 0.88, 0.64], HOT, 0.06)
			_dot(0.12, 0.64, 0.12)
			_dot(0.88, 0.64, 0.12)
			_burst(0.5, 0.64, 0.19, 6)
			_ship(0.5, 0.27, 0.26)
		&"run_up":            # a sidestep, then straight through a shield
			_arrow([0.02, 0.91, 0.38, 0.91], tint, 0.11, 0.16)
			_arc(0.52, 0.0, 0.46, 24.0, 64.0, FOE, 0.13)
			_arc(0.52, 0.0, 0.46, 116.0, 156.0, FOE, 0.13)
			_streak(0.54, 1.0, 0.54, 0.5, 0.26)
			_ship(0.54, 0.36, 0.33)
		&"torn_plating":      # a plate breaks off the ship
			_ship(0.32, 0.54, 0.4)
			_shape([0.7, 0.12, 0.96, 0.26, 0.92, 0.56, 0.74, 0.5, 0.66, 0.32])
			_over(_points([0.7, 0.12, 0.96, 0.26, 0.8, 0.3]), gray(HOT) if is_dim else tint.lightened(0.6))
			_shape([0.66, 0.64, 0.86, 0.7, 0.8, 0.92, 0.62, 0.86], soft)
		&"fuel_leak":         # a burning ship passes on its fire
			_flame(0.34, 0.76, 0.44)
			_flame(0.7, 0.8, 0.36, soft.lerp(tint, 0.5))
			_flame(0.52, 0.58, 0.6)
			_ship(0.52, 0.27, 0.27)
		&"long_nozzles":      # a nozzle and a long flame
			_put(_round([0.3, 0.38, 0.3, 0.38, 0.5, 0.34, 0.7, 0.38, 0.7, 0.38, 0.66, 0.64, 0.5, 1.0, 0.5, 1.0, 0.34, 0.64]), tint)
			_over(_round([0.4, 0.38, 0.4, 0.38, 0.5, 0.36, 0.6, 0.38, 0.6, 0.38, 0.57, 0.56, 0.5, 0.78, 0.5, 0.78, 0.43, 0.56]), gray(HOT) if is_dim else HOT)
			_shape([0.34, 0.0, 0.66, 0.0, 0.84, 0.38, 0.16, 0.38], SHIP)
			_line([0.27, 0.24, 0.73, 0.24], INK, 0.04)
		&"slipstream":        # past another ship
			_foe(0.24, 0.42, 0.23)
			_line([0.4, 0.98, 0.56, 0.82, 0.6, 0.62], soft, 0.09)
			_line([0.7, 0.98, 0.84, 0.82, 0.86, 0.62], tint, 0.09)
			_ship(0.72, 0.3, 0.3)
		# Fire
		&"firebrand":         # a ship in flames
			_flame(0.5, 0.42, 0.86)
			_foe(0.5, 0.75, 0.24)
		&"burn_trail":        # flames behind the ship
			_flame(0.18, 0.78, 0.4)
			_flame(0.38, 0.62, 0.48)
			_flame(0.57, 0.45, 0.42)
			_ship(0.76, 0.24, 0.25, -45.0)
		&"drop_charges":      # a bomb
			_line([0.6, 0.38, 0.72, 0.22, 0.82, 0.22], SHIP, 0.08)
			_dot(0.42, 0.62, 0.37)
			_over(_around(0.42, 0.62, 0.3, 24), gray(HOLE) if is_dim else Color(0.2, 0.13, 0.15))
			_flame(0.42, 0.61, 0.4)
			_burst(0.84, 0.18, 0.18, 6, SHOT)
		&"flashover":         # a flame bursts
			_put(_around(0.5, 0.5, 0.53, 11, UP, 0.36), BLOOD)
			_flame(0.5, 0.48, 0.74)
		&"wildfire":          # one flame lights others
			_flame(0.17, 0.74, 0.44, soft.lerp(tint, 0.45))
			_flame(0.83, 0.74, 0.44, soft.lerp(tint, 0.45))
			_flame(0.5, 0.46, 0.84)
		&"boiler":            # a pressure gauge over a flame
			_flame(0.5, 0.72, 0.6)
			_dot(0.5, 0.36, 0.36)
			_over(_around(0.5, 0.36, 0.27, 24), HOLE)
			for a: float in [150.0, 210.0, 270.0]:
				var way := Vector2.from_angle(deg_to_rad(a))
				_line([0.5 + way.x * 0.17, 0.36 + way.y * 0.17, 0.5 + way.x * 0.21, 0.36 + way.y * 0.21], tint, 0.05)
			_put(_points([0.7, 0.2, 0.55, 0.43, 0.45, 0.31]), HOT)
		&"meltdown":          # a shield that drips
			_put(_round([0.08, 0.06, 0.08, 0.06, 0.5, 0.0, 0.92, 0.06, 0.92, 0.06, 0.9, 0.4, 0.8, 0.56, 0.79, 0.82, 0.71, 0.9, 0.64, 0.82, 0.62, 0.64, 0.54, 0.66,
				0.52, 0.9, 0.43, 0.99, 0.35, 0.9, 0.34, 0.64, 0.24, 0.58, 0.12, 0.4]), tint)
			_over(_round([0.2, 0.15, 0.2, 0.15, 0.5, 0.1, 0.8, 0.15, 0.8, 0.15, 0.76, 0.38, 0.6, 0.5, 0.46, 0.54, 0.26, 0.42]), gray(HOLE) if is_dim else Color(0.5, 0.12, 0.1))
			_flame(0.5, 0.3, 0.36)
		# Wreck
		&"wreckage":          # what is left of a ship
			_shape([0.7, 0.62, 0.92, 0.7, 0.84, 0.94, 0.64, 0.86], soft)
			_shape([0.08, 0.7, 0.26, 0.64, 0.3, 0.86, 0.14, 0.92], soft)
			_shape([0.4, 0.04, 0.6, 0.22, 0.5, 0.36, 0.64, 0.5, 0.44, 0.7, 0.12, 0.56, 0.1, 0.24])
			_over(_points([0.36, 0.2, 0.46, 0.26, 0.38, 0.38, 0.46, 0.5, 0.38, 0.58, 0.22, 0.48, 0.22, 0.28]), gray(HOLE) if is_dim else FOE.darkened(0.5))
			_shape([0.72, 0.08, 0.95, 0.24, 0.9, 0.52, 0.76, 0.48, 0.66, 0.28])
		&"spare_parts":       # a nut and some energy
			_join()
			for i in 6:
				var way := Vector2.from_angle(TAU * i / 6.0)
				_line([0.42 + way.x * 0.24, 0.44 + way.y * 0.24, 0.42 + way.x * 0.36, 0.44 + way.y * 0.36], tint, 0.17)
			_dot(0.42, 0.44, 0.32)
			_part()
			_dot(0.42, 0.44, 0.13, HOLE)
			_pip(0.84, 0.72, 0.46)
		&"powder_keg":        # a keg with a fuse
			_line([0.46, 0.28, 0.52, 0.13, 0.74, 0.13], SHIP, 0.07)
			_put(_round([0.2, 0.26, 0.2, 0.26, 0.45, 0.24, 0.7, 0.26, 0.7, 0.26, 0.82, 0.62, 0.7, 0.98, 0.7, 0.98, 0.45, 1.0, 0.2, 0.98, 0.2, 0.98, 0.08, 0.62]), tint)
			_line([0.15, 0.42, 0.75, 0.42], INK, 0.06)
			_line([0.15, 0.82, 0.75, 0.82], INK, 0.06)
			_bolt(0.45, 0.62, 0.3, BLOOD)
			_burst(0.82, 0.14, 0.18, 6, SHOT)
		&"split":             # one becomes two
			_put(_around(0.5, 0.5, 0.52, 8, UP, 0.2), SHOT)
			_shape([0.3, 0.12, 0.44, 0.22, 0.34, 0.4, 0.44, 0.54, 0.32, 0.72, 0.38, 0.88, 0.14, 0.8, 0.0, 0.5, 0.08, 0.22])
			_shape([0.7, 0.88, 0.56, 0.78, 0.66, 0.6, 0.56, 0.46, 0.68, 0.28, 0.62, 0.12, 0.86, 0.2, 1.0, 0.5, 0.92, 0.78])
			_over(_points([0.3, 0.12, 0.44, 0.22, 0.34, 0.4, 0.2, 0.42, 0.08, 0.22]), gray(HOT) if is_dim else tint.lightened(0.5))
			_over(_points([0.62, 0.12, 0.86, 0.2, 0.84, 0.4, 0.68, 0.28]), gray(HOT) if is_dim else tint.lightened(0.5))
		&"heavy_prow":        # a prow breaks a wall
			_shape([0.74, 0.0, 0.94, 0.0, 0.94, 0.36, 0.78, 0.4, 0.7, 0.28], soft)
			_shape([0.74, 1.0, 0.94, 1.0, 0.94, 0.64, 0.78, 0.6, 0.7, 0.72], soft)
			_burst(0.82, 0.5, 0.18, 7, SHOT)
			_shape([0.02, 0.1, 0.82, 0.5, 0.02, 0.9, 0.2, 0.5])
			_over(_points([0.02, 0.9, 0.82, 0.5, 0.2, 0.5]), soft)
		&"ricochet":          # from ship to ship
			_arrow([0.04, 0.94, 0.3, 0.3, 0.62, 0.7, 0.92, 0.12], tint, 0.12, 0.2)
			_foe(0.28, 0.24, 0.19)
			_foe(0.62, 0.78, 0.19)
		&"rubber_hull":       # it bounces on and on
			_line([0.04, 0.95, 0.96, 0.95], SHIP, 0.09)
			_line([0.06, 0.26, 0.2, 0.86, 0.3, 0.52, 0.4, 0.42, 0.5, 0.54, 0.58, 0.86, 0.72, 0.4], tint, 0.09)
			_foe(0.75, 0.28, 0.25)
		&"wrecking_ball":     # a ship rams others with the one on its prow
			_streak(0.0, 0.84, 0.26, 0.58, 0.1, soft)
			_streak(0.16, 1.0, 0.42, 0.74, 0.1, soft)
			_foe(0.82, 0.18, 0.18)
			_burst(0.69, 0.31, 0.25, 9)
			_foe(0.53, 0.47, 0.23)
			_ship(0.27, 0.73, 0.25, -45.0)
		&"scrap_armor":       # plates, bolted on
			for k in 3:
				var y := 0.52 - 0.25 * k
				_shape([0.04, y, 0.5, y + 0.18, 0.96, y, 0.9, y + 0.24, 0.5, y + 0.46, 0.1, y + 0.24], [soft, tint.lerp(soft, 0.45), tint][k])
				for x: float in [0.24, 0.76]:
					_over(_around(x, y + 0.19, 0.045, 12), INK)
		&"long_body":         # a wall of plates behind the ship
			for k in 3:
				var y := 0.88 - 0.2 * k
				var half := 0.24 + 0.09 * k
				_shape([0.5 - half, y - 0.07, 0.5, y - 0.02, 0.5 + half, y - 0.07, 0.5 + half * 0.86, y + 0.06, 0.5, y + 0.11, 0.5 - half * 0.86, y + 0.06],
					[soft, tint.lerp(soft, 0.45), tint][k])
			_ship(0.5, 0.22, 0.24)
		# Hull
		&"iron_prow":         # shots stop at the nose
			_ship(0.5, 0.74, 0.29)
			_line([0.12, 0.62, 0.5, 0.28, 0.88, 0.62], tint, 0.16)
			_line([0.2, 0.52, 0.5, 0.25, 0.8, 0.52], HOT, 0.04)
			_shot(0.2, 0.16, 0.11)
			_shot(0.8, 0.16, 0.11)
		&"reclaim":           # hull comes back
			_join()
			_arc(0.5, 0.5, 0.4, -200.0, 70.0, tint, 0.12)
			_tip(Vector2(0.1, 0.74), Vector2(-0.12, 1.0).normalized(), 0.2)
			_part()
			_join()
			_line([0.5, 0.32, 0.5, 0.68], SHOT, 0.15)
			_line([0.32, 0.5, 0.68, 0.5], SHOT, 0.15)
			_part()
		&"red_line":          # a dial in the red
			_arc(0.5, 0.64, 0.41, 180.0, 288.0, tint, 0.15)
			_arc(0.5, 0.64, 0.41, 306.0, 360.0, BLOOD, 0.2)
			_put(_points([0.88, 0.32, 0.56, 0.74, 0.44, 0.6]), SHIP)
			_dot(0.5, 0.66, 0.11, SHIP)
		&"blood_price":       # a drop of hull for a charge
			_put(_round([0.5, 0.0, 0.5, 0.0, 0.66, 0.28, 0.84, 0.56, 0.8, 0.84, 0.5, 1.0, 0.2, 0.84, 0.16, 0.56, 0.34, 0.28]), BLOOD)
			_bolt(0.5, 0.63, 0.54)
		&"reinforced_hull":   # a shield with a plus
			_shape([0.5, 0.0, 0.92, 0.13, 0.88, 0.58, 0.5, 1.0, 0.12, 0.58, 0.08, 0.13])
			_over(_points([0.5, 0.1, 0.83, 0.2, 0.79, 0.54, 0.5, 0.87, 0.21, 0.54, 0.17, 0.2]), soft)
			_join()
			_line([0.5, 0.28, 0.5, 0.64], HOT, 0.14)
			_line([0.32, 0.46, 0.68, 0.46], HOT, 0.14)
			_part()
		&"momentum_plating":  # plates along both sides
			_shape([0.34, 0.04, 0.4, 0.2, 0.2, 0.94, 0.02, 0.94, 0.08, 0.6])
			_shape([0.66, 0.04, 0.6, 0.2, 0.8, 0.94, 0.98, 0.94, 0.92, 0.6])
			_ship(0.5, 0.56, 0.32)
		&"last_stand":        # a heart that will not break
			_put(_around(0.5, 0.48, 0.54, 12, UP, 0.4), soft)
			var heart := PackedVector2Array()
			for i in 40:
				var a := TAU * (i + 0.5) / 40.0
				heart.append(_at(0.5 + 0.026 * 16.0 * pow(sin(a), 3.0),
					0.45 - 0.026 * (13.0 * cos(a) - 5.0 * cos(2.0 * a) - 2.0 * cos(3.0 * a) - cos(4.0 * a))))
			_put(heart, tint)
			_line([0.54, 0.18, 0.42, 0.42, 0.58, 0.52, 0.48, 0.76], INK, 0.06)
		# The corners and numbers of a card
		&"range":             # from here to there
			_line([0.06, 0.5, 0.94, 0.5], tint, 0.1)
			_line([0.28, 0.26, 0.06, 0.5, 0.28, 0.74], tint, 0.1)
			_line([0.72, 0.26, 0.94, 0.5, 0.72, 0.74], tint, 0.1)
		&"time":
			_arc(0.5, 0.5, 0.42, 0.0, 360.0, tint, 0.1)
			_line([0.5, 0.24, 0.5, 0.5, 0.7, 0.6], tint, 0.1)
		&"stacks":
			for y: float in [0.72, 0.5, 0.28]:
				_line([0.08, y, 0.5, y + 0.2, 0.92, y], tint, 0.1)
		&"rarity":
			_shape([0.5, 0.06, 0.88, 0.5, 0.5, 0.94, 0.12, 0.5])
		&"pip":               # a piece of the energy arc
			_shape([0.34, 0.1, 0.62, 0.04, 0.72, 0.5, 0.62, 0.96, 0.34, 0.9, 0.42, 0.5])
		# States that are not an upgrade
		&"charged":           # a stolen bolt
			_bolt(0.5, 0.5, 1.0)
		# Ships
		&"drone":
			_shape([0.5, 0.14, 0.8, 0.84, 0.5, 0.74, 0.2, 0.84], Color(0.9, 0.4, 0.28))
			_dot(0.5, 0.42, 0.1, Color(1.0, 0.8, 0.45))
		&"gunboat":
			_put(_around(0.5, 0.56, 0.4, 6), Color(0.78, 0.63, 0.6))
			_dot(0.5, 0.56, 0.2, Color(0.3, 0.24, 0.25))
			_line([0.5, 0.56, 0.5, 0.04], Color(1.0, 0.45, 0.2), 0.11)
		&"mines":
			_shape([0.36, 0.04, 0.64, 0.04, 0.82, 0.24, 0.82, 0.56, 0.64, 0.74, 0.36, 0.74, 0.18, 0.56, 0.18, 0.24], Color(0.76, 0.71, 0.5))
			_dot(0.5, 0.36, 0.14, Color(0.33, 0.31, 0.24))
			_line([0.34, 0.72, 0.66, 0.72], Color(1.0, 0.82, 0.25), 0.1)
			_dot(0.5, 0.91, 0.09, Color(1.0, 0.35, 0.2))
		&"tether":
			_put(_around(0.5, 0.62, 0.36, 5), Color(0.54, 0.74, 0.54))
			_line([0.5, 0.62, 0.5, 0.18], Color(0.55, 1.0, 0.5), 0.08)
			_line([0.34, 0.24, 0.5, 0.05, 0.66, 0.24], Color(0.55, 1.0, 0.5), 0.09)
		&"frigate":
			_shape([0.5, 0.24, 0.7, 0.94, 0.3, 0.94], Color(0.76, 0.66, 0.88))
			_shape([0.16, 0.56, 0.3, 0.56, 0.3, 0.9, 0.16, 0.9], Color(0.58, 0.49, 0.7))
			_shape([0.7, 0.56, 0.84, 0.56, 0.84, 0.9, 0.7, 0.9], Color(0.58, 0.49, 0.7))
			_arc(0.5, 0.58, 0.5, -145.0, -35.0, Color(0.82, 0.55, 1.0), 0.09)
		&"cruiser":
			_shape([0.5, 0.0, 0.92, 0.86, 0.08, 0.86], Color(0.88, 0.62, 0.5))
			_shape([0.38, 0.46, 0.62, 0.46, 0.62, 0.76, 0.38, 0.76], Color(0.36, 0.27, 0.25))
			for x: float in [0.2, 0.4, 0.6, 0.8]:
				_line([x - 0.06, 0.94, x + 0.06, 0.94], Color(1.0, 0.58, 0.2), 0.11)
