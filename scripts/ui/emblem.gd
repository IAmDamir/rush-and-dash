class_name Emblem
extends Control
## The icon of an upgrade in the frame of its tier. The frame tells how special a card is by its
## shape as well as its metal, so it can be read without color:
##  - common: a plain steel ring
##  - rare: a gold hexagon with a gem on top
##  - boss: a red star with spikes
## The plate inside glows in the color of the upgrade's type.

const PLATE := Color(0.035, 0.05, 0.1)
const SMALL := 44.0      ## below this side, only the outline and the metal are left

static var _glow: GradientTexture2D

var id: StringName
var tier: StringName
var enabled: bool = true
var icon: Icon


static func make(what: StringName, side: float, is_enabled: bool = true) -> Emblem:
	var e := Emblem.new()
	e.id = what
	e.tier = Upgrades.tier(what)
	e.enabled = is_enabled
	e.custom_minimum_size = Vector2(side, side)
	e.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	e.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	e.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return e


## A soft round light, to be drawn in any color.
static func glow() -> GradientTexture2D:
	if _glow == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
		g.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.45), Color(1, 1, 1, 0.0)])
		_glow = GradientTexture2D.new()
		_glow.gradient = g
		_glow.fill = GradientTexture2D.FILL_RADIAL
		_glow.fill_from = Vector2(0.5, 0.5)
		_glow.fill_to = Vector2(1.0, 0.5)
		_glow.width = 128
		_glow.height = 128
	return _glow


func _ready() -> void:
	var side := custom_minimum_size.x
	var share := 0.64 if side >= SMALL else 0.68
	icon = Icon.upgrade(id, side * share, enabled)
	icon.size = Vector2.ONE * side * share
	add_child(icon)
	resized.connect(_place)
	_place()


func _place() -> void:
	icon.position = (size - icon.size) * 0.5


func _draw() -> void:
	var side := custom_minimum_size.x
	var is_small := side < SMALL
	var metal: Color = UiKit.TIERS[tier]
	var type_color: Color = Upgrades.TYPE_COLORS[Upgrades.type_of(id)]
	if not enabled:
		metal = Icon.dull(metal)
		type_color = Icon.gray(type_color)
	var rim := side * (0.075 if tier != &"common" else 0.045)
	if not is_small and enabled and tier != &"common":
		draw_texture_rect(glow(), Rect2(size * 0.5 - Vector2.ONE * side * 0.85, Vector2.ONE * side * 1.7), false, Color(metal, 0.3))
	_ring(_outline(side * 0.5 + 1.0), Icon.INK, 0.0)
	if tier == &"boss" and not is_small:   # a second star behind the first
		_ring(_outline(side * 0.5, 22.5), metal.darkened(0.5), 0.3)
	_ring(_outline(side * 0.5 - 1.0), metal, 0.5)
	if not is_small:   # the inner edge of the metal catches the light from below
		_ring(_outline(side * 0.5 - rim * 0.55), metal.darkened(0.25), -0.5)
	_ring(_outline(side * 0.5 - rim), PLATE.lerp(type_color, 0.16), 0.2)
	var light := side * 0.8
	draw_texture_rect(glow(), Rect2(size * 0.5 - Vector2.ONE * light * 0.5, Vector2.ONE * light), false, Color(type_color, 0.5 if enabled else 0.15))
	if tier == &"rare" and not is_small:
		for y: float in [-1.0, 1.0]:
			_gem(size * 0.5 + Vector2(0.0, y * (side * 0.5 - rim * 0.6)), side * 0.085, metal)


## Points of the frame, `r` from the middle.
func _outline(r: float, turn: float = 0.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	match tier:
		&"common":
			for i in 48:
				out.append(size * 0.5 + Vector2.from_angle(TAU * i / 48.0) * r * 0.94)
		&"rare":
			for i in 6:
				out.append(size * 0.5 + Vector2.from_angle(TAU * i / 6.0 - PI * 0.5) * r)
		_:
			for i in 16:
				out.append(size * 0.5 + Vector2.from_angle(TAU * i / 16.0 - PI * 0.5 + deg_to_rad(turn)) * r * (1.06 if i % 2 == 0 else 0.86))
	return out


func _ring(points: PackedVector2Array, color: Color, depth: float) -> void:
	var half := custom_minimum_size.x * 0.5
	var mid := size.y * 0.5
	Icon.paint(self, points, color, mid - half, mid + half, depth)


func _gem(at: Vector2, r: float, metal: Color) -> void:
	for k: Array in [[r + 1.5, Icon.INK], [r, metal.lightened(0.35)], [r * 0.55, Color.WHITE if enabled else metal]]:
		var points := PackedVector2Array()
		for i in 4:
			points.append(at + Vector2.from_angle(TAU * i / 4.0) * float(k[0]) * (1.0 if i % 2 == 0 else 1.25))
		draw_colored_polygon(points, k[1])
