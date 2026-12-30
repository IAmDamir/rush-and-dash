class_name Icon
extends Control
## A small drawing of one upgrade or one enemy ship. Drawn by hand, since the web font has no
## symbols. All coordinates run from 0 to 1 across the icon. Upgrades take the color of their
## type; ships are seen from above, prow up, in the colors they have in the arena.

const HOLE := Color(0.06, 0.09, 0.16)    ## the dark of the cards, for cut-outs
const UP := -90.0

var id: StringName = &""
var tint: Color = Color.WHITE


static func make(what: StringName, side: float, color: Color = Color.WHITE) -> Icon:
	var i := Icon.new()
	i.id = what
	i.tint = color
	i.custom_minimum_size = Vector2(side, side)
	i.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	i.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return i


static func upgrade(what: StringName, side: float, enabled: bool = true) -> Icon:
	return make(what, side, Upgrades.TYPE_COLORS[Upgrades.type_of(what)] if enabled else UiKit.DIM)


# --- Tools --------------------------------------------------------------------------------

func _at(x: float, y: float) -> Vector2:
	return Vector2(x, y) * custom_minimum_size.x + (size - custom_minimum_size) * 0.5


func _points(flat: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, flat.size(), 2):
		out.append(_at(float(flat[i]), float(flat[i + 1])))
	return out


func _line(flat: Array, color: Color = tint, width: float = 0.08) -> void:
	draw_polyline(_points(flat), color, maxf(custom_minimum_size.x * width, 1.5), true)


func _fill(points: PackedVector2Array, color: Color = tint) -> void:
	draw_colored_polygon(points, color)
	var edge := points.duplicate()
	edge.append(points[0])
	draw_polyline(edge, color, 1.0, true)   # smooths the edge


func _shape(flat: Array, color: Color = tint) -> void:
	_fill(_points(flat), color)


func _dot(x: float, y: float, r: float, color: Color = tint) -> void:
	draw_circle(_at(x, y), r * custom_minimum_size.x, color, true, -1.0, true)


func _arc(x: float, y: float, r: float, from: float = 0.0, to: float = 360.0, color: Color = tint, width: float = 0.08) -> void:
	draw_arc(_at(x, y), r * custom_minimum_size.x, deg_to_rad(from), deg_to_rad(to), 32, color, maxf(custom_minimum_size.x * width, 1.5), true)


## Points around a circle: a regular polygon, or a star when `inner` differs from `r`.
func _around(x: float, y: float, r: float, corners: int, start: float = UP, inner: float = -1.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := corners if inner < 0.0 else corners * 2
	for i in n:
		var a := deg_to_rad(start) + TAU * i / n
		var far := r if inner < 0.0 or i % 2 == 0 else inner
		out.append(_at(x + cos(a) * far, y + sin(a) * far))
	return out


## The player's ship, small, pointing at `angle` degrees (0 = right).
func _ship(x: float, y: float, r: float, angle: float = UP, color: Color = tint) -> void:
	var out := PackedVector2Array()
	for p: Vector2 in [Vector2(1.1, 0.0), Vector2(-0.8, 0.72), Vector2(-0.5, 0.0), Vector2(-0.8, -0.72)]:
		var q := p.rotated(deg_to_rad(angle)) * r
		out.append(_at(x + q.x, y + q.y))
	_fill(out, color)


func _arrow_tip(x: float, y: float, angle: float, r: float = 0.17) -> void:
	_fill(_around(x, y, r, 3, angle))


# --- Drawings -----------------------------------------------------------------------------

func _draw() -> void:
	var soft := Color(tint, tint.a * 0.5)
	match id:
		# Dash
		&"overcharge":        # lightning
			_shape([0.6, 0.03, 0.2, 0.57, 0.46, 0.57, 0.38, 0.97, 0.8, 0.41, 0.54, 0.41])
		&"afterburners":      # a ship on long flames
			_ship(0.7, 0.5, 0.27, 0.0)
			_line([0.02, 0.5, 0.44, 0.5])
			_line([0.14, 0.29, 0.38, 0.29], soft)
			_line([0.14, 0.71, 0.38, 0.71], soft)
		&"fast_recharge":     # round again
			_arc(0.5, 0.5, 0.36, -30.0, 250.0)
			_arrow_tip(0.42, 0.14, 0.0)
			_dot(0.5, 0.5, 0.13)
		&"focus_lens":        # a lens gathers rays
			_arc(0.79, 0.5, 0.5, 134.0, 226.0)
			_arc(0.09, 0.5, 0.5, -46.0, 46.0)
			_line([0.0, 0.32, 0.3, 0.32], soft)
			_line([0.0, 0.68, 0.3, 0.68], soft)
			_line([0.62, 0.34, 0.98, 0.5, 0.62, 0.66], soft)
		&"capacitor":         # a battery with one more cell
			_line([0.04, 0.26, 0.84, 0.26, 0.84, 0.74, 0.04, 0.74, 0.04, 0.22])
			_line([0.95, 0.4, 0.95, 0.6], tint, 0.1)
			_shape([0.15, 0.37, 0.28, 0.37, 0.28, 0.63, 0.15, 0.63])
			_line([0.42, 0.5, 0.72, 0.5])
			_line([0.57, 0.35, 0.57, 0.65])
		&"burn_trail":        # a flame
			_shape([0.54, 0.02, 0.74, 0.32, 0.86, 0.6, 0.76, 0.84, 0.5, 0.97, 0.24, 0.84, 0.14, 0.6, 0.27, 0.34, 0.4, 0.46])
			_shape([0.52, 0.52, 0.64, 0.7, 0.6, 0.84, 0.5, 0.88, 0.4, 0.84, 0.36, 0.7], HOLE)
		&"clean_cut":         # a cut through a ship
			_fill(_around(0.5, 0.5, 0.34, 6), soft)
			_line([0.2, 0.96, 0.8, 0.04], HOLE, 0.2)
			_line([0.16, 1.0, 0.84, 0.0], tint, 0.09)
		&"full_draw":         # a triangle closes in on the ship
			_line([0.5, 0.0, 0.98, 0.94, 0.02, 0.94, 0.5, 0.0], soft, 0.06)
			_line([0.5, 0.2, 0.82, 0.84, 0.18, 0.84, 0.5, 0.2], tint, 0.06)
			_ship(0.5, 0.62, 0.2)
		&"open_wound":        # three cuts in the same ship
			_fill(_around(0.5, 0.5, 0.44, 6), soft)
			for x: float in [0.3, 0.5, 0.7]:
				_line([x - 0.1, 0.78, x + 0.1, 0.22], tint, 0.1)
		&"crosscut":          # two lines cross and burst
			_line([0.04, 0.9, 0.96, 0.1], soft, 0.08)
			_line([0.04, 0.1, 0.96, 0.9], soft, 0.08)
			_fill(_around(0.5, 0.5, 0.3, 4, UP, 0.12))
		&"phantom_dash":      # a second ship behind the first
			_ship(0.28, 0.5, 0.3, 0.0, soft)
			_ship(0.66, 0.5, 0.32, 0.0)
		&"skewer":            # through one ship after the other
			_fill(_around(0.24, 0.5, 0.17, 6), soft)
			_fill(_around(0.58, 0.5, 0.17, 6), soft)
			_line([0.0, 0.5, 0.82, 0.5], tint, 0.1)
			_arrow_tip(0.86, 0.5, 0.0, 0.18)
		&"dash_row":          # one dash after the other
			_ship(0.16, 0.5, 0.18, 0.0, soft)
			_ship(0.46, 0.5, 0.22, 0.0, soft)
			_ship(0.8, 0.5, 0.27, 0.0)
		&"backdraft":         # fire to all sides
			for i in 6:
				var way := Vector2.from_angle(TAU * i / 6.0 - PI * 0.5)
				_line([0.5 + way.x * 0.26, 0.5 + way.y * 0.26, 0.5 + way.x * 0.36, 0.5 + way.y * 0.36], tint, 0.1)
				_arrow_tip(0.5 + way.x * 0.4, 0.5 + way.y * 0.4, rad_to_deg(way.angle()), 0.13)
			_dot(0.5, 0.5, 0.15)
		# Reflex
		&"follow_up":         # turn away after a hit
			_fill(_around(0.24, 0.28, 0.2, 6), soft)
			_line([0.5, 1.0, 0.4, 0.52, 0.8, 0.4], tint, 0.11)
			_arrow_tip(0.86, 0.38, -16.0, 0.19)
		&"siphon":            # a drop into a cell
			_shape([0.5, 0.02, 0.68, 0.32, 0.64, 0.46, 0.5, 0.52, 0.36, 0.46, 0.32, 0.32])
			_line([0.14, 0.56, 0.14, 0.94, 0.86, 0.94, 0.86, 0.56], tint, 0.1)
			_line([0.3, 0.76, 0.7, 0.76], soft, 0.13)
		&"bullet_time":       # an hourglass
			_line([0.16, 0.06, 0.84, 0.06])
			_line([0.16, 0.94, 0.84, 0.94])
			_line([0.25, 0.08, 0.25, 0.24, 0.75, 0.76, 0.75, 0.92], tint, 0.06)
			_line([0.75, 0.08, 0.75, 0.24, 0.25, 0.76, 0.25, 0.92], tint, 0.06)
			_shape([0.34, 0.27, 0.66, 0.27, 0.5, 0.44])
			_shape([0.31, 0.88, 0.69, 0.88, 0.5, 0.68])
		&"adrenaline":        # a pulse
			_line([0.0, 0.54, 0.24, 0.54, 0.38, 0.14, 0.56, 0.9, 0.7, 0.42, 0.78, 0.54, 1.0, 0.54])
		&"chain_reaction":    # one blast sets off the next
			_fill(_around(0.33, 0.35, 0.34, 8, UP, 0.17))
			_fill(_around(0.74, 0.62, 0.24, 8, UP, 0.12))
			_fill(_around(0.38, 0.87, 0.14, 8, UP, 0.07), soft)
		&"near_miss":         # a shot goes by
			_ship(0.3, 0.62, 0.32)
			_dot(0.88, 0.82, 0.12)
			_line([0.8, 0.62, 0.56, 0.04], soft, 0.07)
			_line([0.94, 0.58, 0.8, 0.24], soft, 0.07)
		&"turncoat":          # a shot turns round
			_dot(0.16, 0.2, 0.13, soft)
			_line([0.16, 0.2, 0.62, 0.2], soft)
			_arc(0.62, 0.48, 0.28, -90.0, 90.0, tint, 0.1)
			_line([0.62, 0.76, 0.3, 0.76], tint, 0.1)
			_arrow_tip(0.2, 0.76, 180.0, 0.2)
		&"held_breath":       # strikes wait at a line
			_line([0.8, 0.04, 0.8, 0.96], tint, 0.12)
			for y: float in [0.2, 0.5, 0.8]:
				_line([0.04, y, 0.4, y], soft)
				_arrow_tip(0.5, y, 0.0, 0.14)
		&"singularity":       # a whirl
			var whirl := PackedVector2Array()
			for i in 40:
				var t := float(i) / 39.0
				var a := t * TAU * 1.9
				whirl.append(_at(0.5 + cos(a) * (0.08 + 0.38 * t), 0.5 + sin(a) * (0.08 + 0.38 * t)))
			draw_polyline(whirl, tint, maxf(custom_minimum_size.x * 0.07, 1.5), true)
			_dot(0.5, 0.5, 0.11)
		&"nova":              # rays
			_dot(0.5, 0.5, 0.18)
			for i in 8:
				var way := Vector2.from_angle(TAU * i / 8.0)
				_line([0.5 + way.x * 0.28, 0.5 + way.y * 0.28, 0.5 + way.x * 0.48, 0.5 + way.y * 0.48])
		# Weapons
		&"shockwave":         # rings
			_dot(0.5, 0.5, 0.13)
			_arc(0.5, 0.5, 0.27)
			_arc(0.5, 0.5, 0.44, 0.0, 360.0, soft)
		&"drop_charges":      # a bomb
			_dot(0.42, 0.62, 0.33)
			_line([0.62, 0.36, 0.72, 0.24, 0.8, 0.26], tint, 0.09)
			_fill(_around(0.86, 0.16, 0.14, 6, UP, 0.06))
			_arc(0.42, 0.62, 0.2, 180.0, 260.0, HOLE, 0.06)
		&"magazine":          # shots circle the ship
			_ship(0.5, 0.5, 0.26)
			_arc(0.5, 0.5, 0.41, 0.0, 360.0, soft, 0.04)
			for i in 6:
				var way := Vector2.from_angle(TAU * i / 6.0 + 0.3)
				_dot(0.5 + way.x * 0.41, 0.5 + way.y * 0.41, 0.09)
		&"crossfire":         # two drones cut to where the ship lands
			_line([0.08, 0.9, 0.5, 0.2], soft, 0.06)
			_line([0.92, 0.9, 0.5, 0.2], soft, 0.06)
			_ship(0.5, 0.24, 0.26)
			_ship(0.12, 0.84, 0.16, UP, tint)
			_ship(0.88, 0.84, 0.16, UP, tint)
		&"tripwire":          # a wire between two posts, and the way through it
			_line([0.14, 0.78, 0.86, 0.78], soft, 0.06)
			_dot(0.1, 0.78, 0.11)
			_dot(0.9, 0.78, 0.11)
			_line([0.5, 0.98, 0.5, 0.36], tint, 0.1)
			_arrow_tip(0.5, 0.2, UP, 0.2)
		&"flashover":         # a flame bursts
			_fill(_around(0.5, 0.5, 0.5, 8, UP, 0.32), soft)
			_shape([0.5, 0.16, 0.66, 0.42, 0.7, 0.6, 0.6, 0.76, 0.4, 0.76, 0.3, 0.6, 0.38, 0.44, 0.46, 0.48])
		&"run_up":            # a sidestep, then straight through a wall
			_line([0.04, 0.92, 0.46, 0.92, 0.46, 0.66], soft)
			_ship(0.46, 0.42, 0.26)
			_line([0.06, 0.2, 0.28, 0.12], tint, 0.1)
			_line([0.94, 0.2, 0.68, 0.12], tint, 0.1)
		&"grudge":            # an eye on one ship
			_arc(0.5, 0.86, 0.62, -140.0, -40.0)
			_arc(0.5, 0.14, 0.62, 40.0, 140.0)
			_fill(_around(0.5, 0.5, 0.19, 6))
		&"torn_plating":      # a plate breaks off the ship
			_ship(0.32, 0.56, 0.34)
			_line([0.6, 0.12, 0.52, 0.34, 0.66, 0.5, 0.56, 0.72], soft, 0.06)
			_shape([0.74, 0.24, 0.98, 0.34, 0.9, 0.74, 0.7, 0.6])
		&"fuel_leak":         # a burning drop falls from the ship
			_ship(0.5, 0.24, 0.24)
			_shape([0.5, 0.44, 0.7, 0.72, 0.66, 0.9, 0.5, 0.99, 0.34, 0.9, 0.3, 0.72])
			_shape([0.5, 0.68, 0.58, 0.84, 0.5, 0.91, 0.42, 0.84], HOLE)
		&"long_nozzles":      # a nozzle and a long flame
			_shape([0.32, 0.02, 0.68, 0.02, 0.82, 0.34, 0.18, 0.34])
			_shape([0.32, 0.42, 0.68, 0.42, 0.5, 1.0], soft)
		&"slipstream":        # past another ship
			_fill(_around(0.24, 0.5, 0.2, 6), soft)
			_ship(0.72, 0.24, 0.24)
			_line([0.6, 0.98, 0.54, 0.74, 0.62, 0.5], tint, 0.07)
			_line([0.84, 0.98, 0.8, 0.74, 0.84, 0.5], tint, 0.07)
		# Fire
		&"firebrand":         # a flame on the prow
			_ship(0.5, 0.72, 0.28)
			_shape([0.5, 0.0, 0.66, 0.2, 0.7, 0.36, 0.6, 0.48, 0.4, 0.48, 0.3, 0.36, 0.38, 0.2, 0.46, 0.24])
		&"wildfire":          # one flame lights others
			for f: Vector3 in [Vector3(0.5, 0.34, 1.0), Vector3(0.16, 0.76, 0.6), Vector3(0.84, 0.76, 0.6)]:
				var h := f.z * 0.3
				_shape([f.x, f.y - h * 1.1, f.x + h * 0.6, f.y, f.x + h * 0.5, f.y + h * 0.8, f.x - h * 0.5, f.y + h * 0.8, f.x - h * 0.6, f.y], tint if f.z == 1.0 else soft)
		&"boiler":            # a kettle over a flame
			_arc(0.5, 0.36, 0.26, 0.0, 360.0, tint, 0.11)
			_line([0.5, 0.36, 0.64, 0.24], tint, 0.08)
			_shape([0.5, 0.64, 0.64, 0.82, 0.58, 1.0, 0.42, 1.0, 0.36, 0.82])
			_line([0.12, 0.98, 0.26, 0.76], soft)
			_line([0.88, 0.98, 0.74, 0.76], soft)
		&"meltdown":          # a shield that drips
			_shape([0.1, 0.06, 0.9, 0.06, 0.86, 0.48, 0.76, 0.5, 0.74, 0.86, 0.64, 0.86, 0.6, 0.58, 0.5, 0.6, 0.46, 0.98, 0.36, 0.98, 0.34, 0.56, 0.24, 0.52, 0.14, 0.44])
			_shape([0.5, 0.14, 0.6, 0.3, 0.5, 0.42, 0.4, 0.3], HOLE)
		# Wreck
		&"wreckage":          # a broken hull flies off
			_shape([0.42, 0.04, 0.6, 0.16, 0.5, 0.34, 0.62, 0.48, 0.42, 0.62, 0.22, 0.44, 0.26, 0.18])
			_shape([0.7, 0.24, 0.86, 0.36, 0.8, 0.6, 0.66, 0.5], soft)
			_ship(0.4, 0.84, 0.18, UP, tint)
		&"spare_parts":       # a nut and a charge
			_fill(_around(0.4, 0.44, 0.38, 6))
			_dot(0.4, 0.44, 0.16, HOLE)
			_line([0.8, 0.62, 0.8, 0.98], tint, 0.1)
			_line([0.62, 0.8, 0.98, 0.8], tint, 0.1)
		&"powder_keg":        # a keg with a fuse
			_shape([0.24, 0.32, 0.72, 0.32, 0.82, 0.64, 0.72, 0.96, 0.24, 0.96, 0.14, 0.64])
			_line([0.16, 0.52, 0.8, 0.52], HOLE, 0.06)
			_line([0.16, 0.76, 0.8, 0.76], HOLE, 0.06)
			_line([0.48, 0.32, 0.54, 0.16, 0.74, 0.16], soft)
			_fill(_around(0.84, 0.14, 0.13, 6, UP, 0.05))
		&"split":             # one becomes two
			_dot(0.5, 0.8, 0.17)
			_line([0.42, 0.58, 0.26, 0.34], soft)
			_line([0.58, 0.58, 0.74, 0.34], soft)
			_fill(_around(0.2, 0.18, 0.15, 5))
			_fill(_around(0.8, 0.18, 0.15, 5))
		# Hull
		&"heavy_prow":        # a prow against a wall
			_shape([0.04, 0.12, 0.72, 0.5, 0.04, 0.88, 0.22, 0.5])
			_line([0.86, 0.08, 0.86, 0.92], tint, 0.13)
		&"ricochet":          # from ship to ship
			_line([0.02, 0.9, 0.34, 0.32, 0.6, 0.7, 0.84, 0.26])
			_arrow_tip(0.88, 0.18, -60.0)
			_dot(0.34, 0.24, 0.13)
			_dot(0.6, 0.8, 0.13)
		&"rubber_hull":       # it bounces on and on
			_line([0.02, 0.14, 0.24, 0.8, 0.44, 0.34, 0.62, 0.8, 0.8, 0.5], soft)
			_dot(0.84, 0.36, 0.15)
			_line([0.04, 0.95, 0.96, 0.95])
		&"wrecking_ball":     # a ship pushes another
			_ship(0.5, 0.74, 0.27)
			_fill(_around(0.5, 0.24, 0.23, 6))
			_line([0.08, 0.42, 0.14, 0.14], soft)
			_line([0.92, 0.42, 0.86, 0.14], soft)
		&"scrap_armor":       # three plates, bolted
			for y: float in [0.06, 0.38, 0.7]:
				_shape([0.12, y, 0.88, y, 0.8, y + 0.24, 0.2, y + 0.24])
				_dot(0.3, y + 0.12, 0.05, HOLE)
				_dot(0.7, y + 0.12, 0.05, HOLE)
		&"iron_prow":         # shots stop at the nose
			_ship(0.5, 0.68, 0.32)
			_line([0.12, 0.52, 0.5, 0.18, 0.88, 0.52], tint, 0.13)
			_dot(0.22, 0.12, 0.08, soft)
			_dot(0.78, 0.12, 0.08, soft)
		&"reclaim":           # a gauge that comes back
			_arc(0.5, 0.5, 0.4, 100.0, 260.0, tint, 0.13)
			_arc(0.5, 0.5, 0.4, 280.0, 360.0, soft, 0.13)
			_line([0.5, 0.3, 0.5, 0.7], tint, 0.11)
			_line([0.3, 0.5, 0.7, 0.5], tint, 0.11)
		&"red_line":          # a dial in the red
			_arc(0.5, 0.64, 0.42, 180.0, 300.0, soft, 0.1)
			_arc(0.5, 0.64, 0.42, 306.0, 360.0, tint, 0.17)
			_line([0.5, 0.64, 0.78, 0.4], tint, 0.09)
			_dot(0.5, 0.64, 0.1)
		&"glass_reactor":     # a full cell with a crack
			_line([0.14, 0.2, 0.86, 0.2, 0.86, 0.96, 0.14, 0.96, 0.14, 0.16])
			_line([0.36, 0.07, 0.64, 0.07], tint, 0.1)
			_shape([0.26, 0.32, 0.74, 0.32, 0.74, 0.84, 0.26, 0.84], soft)
			_line([0.6, 0.2, 0.42, 0.46, 0.6, 0.6, 0.44, 0.96], tint, 0.07)
		&"blood_price":       # a drop with a blade in it
			_shape([0.5, 0.02, 0.8, 0.52, 0.76, 0.8, 0.5, 0.97, 0.24, 0.8, 0.2, 0.52])
			_shape([0.5, 0.36, 0.64, 0.78, 0.5, 0.7, 0.36, 0.78], HOLE)
		&"reinforced_hull":   # a shield with a plus
			_line([0.12, 0.1, 0.88, 0.1, 0.85, 0.56, 0.5, 0.93, 0.15, 0.56, 0.12, 0.06])
			_line([0.5, 0.26, 0.5, 0.66], tint, 0.12)
			_line([0.3, 0.46, 0.7, 0.46], tint, 0.12)
		&"long_body":         # a row of plates behind the ship
			_ship(0.5, 0.2, 0.22)
			for y: float in [0.42, 0.63, 0.84]:
				_shape([0.24, y, 0.76, y, 0.68, y + 0.13, 0.32, y + 0.13], tint if y < 0.5 else soft)
		&"momentum_plating":  # plates along both sides
			_ship(0.5, 0.56, 0.3)
			_line([0.32, 0.1, 0.08, 0.88], tint, 0.12)
			_line([0.68, 0.1, 0.92, 0.88], tint, 0.12)
		&"last_stand":        # a heart
			var heart := PackedVector2Array()
			for i in 32:
				var a := TAU * i / 32.0
				heart.append(_at(0.5 + 0.029 * 16.0 * pow(sin(a), 3.0),
					0.46 - 0.029 * (13.0 * cos(a) - 5.0 * cos(2.0 * a) - 2.0 * cos(3.0 * a) - cos(4.0 * a))))
			_fill(heart)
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
			_shape([0.62, 0.0, 0.2, 0.56, 0.46, 0.56, 0.36, 1.0, 0.8, 0.4, 0.53, 0.4])
		# Ships
		&"drone":
			_shape([0.5, 0.14, 0.8, 0.84, 0.5, 0.74, 0.2, 0.84], Color(0.9, 0.4, 0.28))
			_dot(0.5, 0.42, 0.1, Color(1.0, 0.8, 0.45))
		&"gunboat":
			_fill(_around(0.5, 0.56, 0.4, 6), Color(0.78, 0.63, 0.6))
			_dot(0.5, 0.56, 0.2, Color(0.3, 0.24, 0.25))
			_line([0.5, 0.56, 0.5, 0.04], Color(1.0, 0.45, 0.2), 0.11)
		&"mines":
			_shape([0.36, 0.04, 0.64, 0.04, 0.82, 0.24, 0.82, 0.56, 0.64, 0.74, 0.36, 0.74, 0.18, 0.56, 0.18, 0.24], Color(0.76, 0.71, 0.5))
			_dot(0.5, 0.36, 0.14, Color(0.33, 0.31, 0.24))
			_line([0.34, 0.72, 0.66, 0.72], Color(1.0, 0.82, 0.25), 0.1)
			_dot(0.5, 0.91, 0.09, Color(1.0, 0.35, 0.2))
		&"tether":
			_fill(_around(0.5, 0.62, 0.36, 5), Color(0.54, 0.74, 0.54))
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
