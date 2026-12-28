class_name TypeBadge
extends Control
## An upgrade type as a small drawing: its icon, then one square per upgrade toward the
## mastery bonus. Replaces text like "DASH 2/3". Drawn by hand, since the web font has no symbols.

var type: int = Upgrades.Type.DASH
var have: int = 0
var pips: bool = true
var icon_size: float = 22.0
var main: bool = false    ## the main path is underlined


static func make(badge_type: int, count: int, show_pips: bool = true, icon: float = 22.0) -> TypeBadge:
	var b := TypeBadge.new()
	b.type = badge_type
	b.pips = show_pips
	b.icon_size = icon
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.set_count(count)
	return b


func set_count(count: int) -> void:
	have = count
	var w := icon_size
	if pips:
		w += icon_size * (0.35 + 0.55 * Upgrades.MASTERY_AT)
	custom_minimum_size = Vector2(w, icon_size)
	queue_redraw()


func _draw() -> void:
	var col: Color = Upgrades.TYPE_COLORS[type]
	if pips and have == 0:
		col.a = 0.4
	var s := icon_size
	var y := (size.y - s) * 0.5
	var c := Vector2(s * 0.5, y + s * 0.5)
	var w := maxf(s * 0.11, 2.0)
	match type:
		Upgrades.Type.DASH:   # two arrowheads
			for x: float in [0.12, 0.48]:
				draw_polyline(PackedVector2Array([Vector2(s * x, y + s * 0.15), Vector2(s * (x + 0.38), y + s * 0.5),
					Vector2(s * x, y + s * 0.85)]), col, w, true)
		Upgrades.Type.REFLEX:   # a clock
			draw_arc(c, s * 0.42, 0.0, TAU, 28, col, w, true)
			draw_polyline(PackedVector2Array([c + Vector2(0, -s * 0.26), c, c + Vector2(s * 0.2, s * 0.08)]), col, w, true)
		Upgrades.Type.ARSENAL:   # a crosshair
			draw_arc(c, s * 0.28, 0.0, TAU, 24, col, w, true)
			for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				draw_line(c + d * s * 0.2, c + d * s * 0.5, col, w, true)
		Upgrades.Type.HULL:   # a shield
			draw_colored_polygon(PackedVector2Array([Vector2(s * 0.12, y + s * 0.12), Vector2(s * 0.88, y + s * 0.12),
				Vector2(s * 0.84, y + s * 0.56), Vector2(s * 0.5, y + s * 0.96), Vector2(s * 0.16, y + s * 0.56)]), col)
	if main:
		draw_rect(Rect2(0.0, y + s * 1.12, size.x, maxf(s * 0.12, 2.0)), col)
	if not pips:
		return
	var side := s * 0.4
	for i in Upgrades.MASTERY_AT:
		var r := Rect2(s * (1.35 + 0.55 * i), y + (s - side) * 0.5, side, side)
		if i < have:
			draw_rect(r, Upgrades.TYPE_COLORS[type])
		else:
			draw_rect(r, Color(0.6, 0.68, 0.8, 0.5), false, 1.5)
