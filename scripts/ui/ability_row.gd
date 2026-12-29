class_name AbilityRow
extends Control
## A row of small round signs under the player's ship, one for every ability with a state:
##  - with a cooldown: lit while it is ready, dim with a filling ring while it recharges
##  - for a time: the ring drains, and the sign blinks before the ability ends
##  - with stacks: the count is written on it
## What each sign says comes from the AbilityStates component of the player. Nothing shows for other upgrades.

const SIDE := 32.0
const GAP := 6.0
const BELOW := 1.5            ## meters under the ship's gauge

var player: Player
var _chips: Dictionary = {}   ## ability id -> Chip


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var states: Array[Dictionary] = []
	if cam != null and is_instance_valid(player) and not player.is_dead and player.look.gauge.visible:
		states = player.abilities.all()
	var seen := {}
	for s in states:
		seen[s.id] = true
		if not _chips.has(s.id):
			var c := Chip.new(s.id)
			_chips[s.id] = c
			add_child(c)
		(_chips[s.id] as Chip).show_state(s)
	for id: StringName in _chips.keys():
		if not seen.has(id):
			(_chips[id] as Chip).queue_free()
			_chips.erase(id)
	if states.is_empty():
		return
	var at := cam.unproject_position(player.get_global_transform_interpolated().origin + Vector3(0.0, 0.0, ShipGauge.RADIUS + BELOW))
	var x := at.x - (states.size() * (SIDE + GAP) - GAP) * 0.5
	for s in states:
		var c := _chips[s.id] as Chip
		c.advance(delta)
		c.position = Vector2(x, at.y - SIDE * 0.5)
		x += SIDE + GAP


class Chip extends Control:
	var id: StringName
	var tint: Color
	var state: Dictionary = {}
	var _icon: Icon
	var _pop: float = 1.0
	var _age: float = 0.0

	func _init(what: StringName) -> void:
		id = what
		tint = StateLook.tint(what) if StateLook.LOOKS.has(what) else Upgrades.TYPE_COLORS[Upgrades.type_of(what)]
		size = Vector2(SIDE, SIDE)
		pivot_offset = size * 0.5
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_icon = Icon.make(what, SIDE * 0.52, tint)
		_icon.position = size * 0.24
		_icon.size = size * 0.52
		add_child(_icon)

	func show_state(s: Dictionary) -> void:
		# Ready again, or one more stack: it jumps.
		if not state.is_empty() and (s.ready and not state.ready or int(s.count) > int(state.count)):
			_pop = 1.0
		state = s

	func advance(delta: float) -> void:
		var real := delta / maxf(Engine.time_scale, 0.05)
		_age += real
		_pop = move_toward(_pop, 0.0, real * 3.0)
		scale = Vector2.ONE * (1.0 + 0.55 * _pop * _pop)
		var hidden := bool(state.ending) and fmod(_age, 0.2) < 0.09
		modulate.a = 0.3 if hidden else 1.0
		_icon.modulate.a = 1.0 if state.ready or state.active else 0.4
		queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var r := SIDE * 0.5 - 2.0
		draw_circle(c, r, Color(0.03, 0.05, 0.1, 0.78), true, -1.0, true)
		if state.active:
			draw_circle(c, r, Color(tint, 0.22), true, -1.0, true)
		draw_arc(c, r, 0.0, TAU, 32, Color(tint, 0.2), 3.0, true)
		var share := clampf(float(state.share), 0.0, 1.0)
		if share > 0.01:
			var line := tint.lerp(Color.WHITE, 0.85 * _pop) if state.ready or state.active else Color(0.62, 0.68, 0.78)
			draw_arc(c, r, -PI * 0.5, -PI * 0.5 + TAU * share, 40, line, 3.0, true)
		if int(state.count) > 0:
			var text := "%d/%d" % [state.count, state.max] if int(state.max) > 0 else str(state.count) + str(state.get("unit", ""))
			var font := get_theme_default_font()
			var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
			var at := Vector2(c.x - w * 0.5, SIDE + 13.0)
			draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 5, Color(0, 0, 0, 0.85))
			draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
