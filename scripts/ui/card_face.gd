class_name CardFace
extends Control
## What lies under the words of an upgrade card: light in the color of its type falls from the emblem,
## and cards above common have corners of their metal and a glint that runs across now and then.

const CORNER := 13.0
const EVERY := 4.5        ## seconds between two glints
const CROSSING := 0.7
const WIDTH := 46.0

var tier: StringName
var type_color: Color
var enabled: bool = true
var _age: float = 0.0


static func make(id: StringName, is_enabled: bool) -> CardFace:
	var f := CardFace.new()
	f.tier = Upgrades.tier(id)
	f.type_color = Upgrades.TYPE_COLORS[Upgrades.type_of(id)]
	f.enabled = is_enabled
	f.set_anchors_preset(Control.PRESET_FULL_RECT)
	f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	f.set_process(is_enabled and f.tier != &"common")
	return f


func _process(delta: float) -> void:
	var before := _is_glinting()
	_age += delta / maxf(Engine.time_scale, 0.05)
	if before or _is_glinting():
		queue_redraw()


## The first glint comes soon after the card opens. Cards to the right follow those to the left.
func _glint() -> float:
	return (fposmod(_age - 0.35 - global_position.x * 0.0006, EVERY)) / CROSSING if _age > 0.35 + global_position.x * 0.0006 else 2.0


func _is_glinting() -> bool:
	return _glint() < 1.0


func _draw() -> void:
	var inside := Rect2(Vector2.ZERO, size).grow(-3.0)
	var wash := Color(type_color, 0.2 if enabled else 0.05)
	var none := Color(type_color, 0.0)
	var y := inside.position.y + inside.size.y * 0.52
	draw_polygon(PackedVector2Array([inside.position + Vector2(5, 0), Vector2(inside.end.x - 5, inside.position.y), Vector2(inside.end.x, inside.position.y + 5),
		Vector2(inside.end.x, y), Vector2(inside.position.x, y), inside.position + Vector2(0, 5)]),
		PackedColorArray([wash, wash, wash, none, none, wash]))
	if tier == &"common":
		return
	var metal: Color = UiKit.TIERS[tier] if enabled else Icon.dull(UiKit.TIERS[tier])
	for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
		var at := inside.position + inside.size * corner
		var way := Vector2.ONE - corner * 2.0
		# A cut corner: solid metal, then a thin line that follows it.
		draw_colored_polygon(PackedVector2Array([at, at + Vector2(CORNER * way.x, 0), at + Vector2(0, CORNER * way.y)]), metal)
		draw_line(at + Vector2((CORNER + 5.0) * way.x, 0), at + Vector2(0, (CORNER + 5.0) * way.y), Color(metal, 0.6), 1.5, true)
	if not enabled or not _is_glinting():
		return
	var x := lerpf(-WIDTH - 80.0, size.x + WIDTH + 80.0, _glint())
	for part: Array in [[WIDTH, 0.07], [WIDTH * 0.4, 0.12]]:
		var band := PackedVector2Array([Vector2(x + 70.0 - part[0] * 0.5, 3), Vector2(x + 70.0 + part[0] * 0.5, 3),
			Vector2(x - 70.0 + part[0] * 0.5, size.y - 3), Vector2(x - 70.0 - part[0] * 0.5, size.y - 3)])
		var frame := PackedVector2Array([inside.position, Vector2(inside.end.x, inside.position.y), inside.end, Vector2(inside.position.x, inside.end.y)])
		for piece in Geometry2D.intersect_polygons(band, frame):
			draw_colored_polygon(piece, Color(metal.lightened(0.6), part[1]))
