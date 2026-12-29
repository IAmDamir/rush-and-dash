class_name EnemyBars
extends Control
## Hull bars and numbers over enemy ships. The bright end of a bar is what one perfect dash
## takes off; a bar that is bright all the way dies to one. Drawn in one Control: cheap even
## with a full swarm on screen.

const PERFECT := Color(1.0, 0.86, 0.5)
const HULL := Color(0.85, 0.27, 0.24)
const CRIPPLED := Color(1.0, 0.55, 0.15)
const COVERED := Color(0.78, 0.5, 1.0)
const HEIGHT := 5.0
const FONT_SIZE := 13

var player: Player


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or not is_instance_valid(player) or player.is_dead:
		return
	var font := get_theme_default_font()
	var perfect := Upgrades.perfect_dash(player.upgrades)
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or e.is_dead or not e.can_fall():   # bosses have their own bar
			continue
		if e.max_health <= 20.0:   # drones die to anything: a bar each would be noise
			continue
		var above := e.get_global_transform_interpolated().origin + Vector3(0.0, 0.0, -e.hit_radius() - 1.5)
		if cam.is_position_behind(above):
			continue
		var at := cam.unproject_position(above)
		var width := clampf(e.max_health * 0.5, 34.0, 96.0)
		var rect := Rect2(at - Vector2(width * 0.5, HEIGHT), Vector2(width, HEIGHT))
		var crippled := e.is_crippled()
		draw_rect(rect.grow(1.5), Color(0.02, 0.03, 0.06, 0.8))
		var share := clampf(e.health / e.max_health, 0.0, 1.0)
		var after := clampf((e.health - perfect * e.cover_factor()) / e.max_health, 0.0, share)
		draw_rect(Rect2(rect.position, Vector2(width * after, HEIGHT)), HULL)
		draw_rect(Rect2(rect.position + Vector2(width * after, 0.0), Vector2(width * (share - after), HEIGHT)), CRIPPLED if crippled else PERFECT)
		if e.marks.is_covered():
			draw_rect(rect.grow(3.0), COVERED, false, 1.5)
		var text := str(ceili(e.health))
		var pos := rect.position + Vector2(width + 6.0, HEIGHT + 3.0)
		draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 5, Color(0, 0, 0, 0.8))
		draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, CRIPPLED if crippled else Color.WHITE)
