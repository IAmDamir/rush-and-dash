class_name TypeBadge
extends Control
## An upgrade type as a small drawing. Drawn by hand, since the web font has no symbols.

var type: int = Upgrades.Type.DASH
var icon_size: float = 22.0


static func make(badge_type: int, icon: float = 22.0) -> TypeBadge:
	var b := TypeBadge.new()
	b.type = badge_type
	b.icon_size = icon
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.custom_minimum_size = Vector2(icon, icon)
	return b


func _draw() -> void:
	var col: Color = Upgrades.TYPE_COLORS[type]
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
		Upgrades.Type.FIRE:   # a flame
			draw_colored_polygon(PackedVector2Array([Vector2(s * 0.5, y), Vector2(s * 0.78, y + s * 0.42), Vector2(s * 0.84, y + s * 0.7),
				Vector2(s * 0.66, y + s * 0.98), Vector2(s * 0.34, y + s * 0.98), Vector2(s * 0.16, y + s * 0.7), Vector2(s * 0.3, y + s * 0.4),
				Vector2(s * 0.42, y + s * 0.52)]), col)
		Upgrades.Type.WRECK:   # a hull in two pieces
			draw_colored_polygon(PackedVector2Array([Vector2(s * 0.06, y + s * 0.3), Vector2(s * 0.44, y + s * 0.06), Vector2(s * 0.36, y + s * 0.42),
				Vector2(s * 0.5, y + s * 0.58), Vector2(s * 0.3, y + s * 0.92), Vector2(s * 0.06, y + s * 0.72)]), col)
			draw_colored_polygon(PackedVector2Array([Vector2(s * 0.64, y + s * 0.08), Vector2(s * 0.94, y + s * 0.3), Vector2(s * 0.94, y + s * 0.74),
				Vector2(s * 0.54, y + s * 0.94), Vector2(s * 0.7, y + s * 0.56), Vector2(s * 0.56, y + s * 0.4)]), col)
		Upgrades.Type.HULL:   # a shield
			draw_colored_polygon(PackedVector2Array([Vector2(s * 0.12, y + s * 0.12), Vector2(s * 0.88, y + s * 0.12),
				Vector2(s * 0.84, y + s * 0.56), Vector2(s * 0.5, y + s * 0.96), Vector2(s * 0.16, y + s * 0.56)]), col)
