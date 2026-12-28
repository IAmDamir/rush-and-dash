class_name RunScreens
extends CanvasLayer
## Between-fight screens of a run: sector map, upgrade pick, shop, repair dock,
## events and the run-end screen. Built in code. The game is paused while one is open.
## Each screen also knows how to choose by itself (auto_pick) for automated playtests.

signal closed

const BG := Color(0.03, 0.05, 0.1, 0.92)
const TEXT := Color(0.85, 0.9, 1.0)
const DIM := Color(0.6, 0.68, 0.8)
const RARE := Color(1.0, 0.75, 0.35)
const COMMON := Color(0.55, 0.85, 1.0)

var is_open: bool = false
var _root: Control
var _auto: Callable = Callable()
var _restart: Callable = Callable()


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("run_screens")


func _unhandled_input(event: InputEvent) -> void:
	if is_open and _restart.is_valid() and event.is_action_pressed("restart"):
		get_viewport().set_input_as_handled()
		_restart.call()


# --- Shared ---------------------------------------------------------------------

func _open(title: String, subtitle: String = "") -> VBoxContainer:
	_close_now()
	is_open = true
	get_tree().paused = true
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.05, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box(BG, Color(0.45, 0.75, 1.0, 0.6), 2, 10, 26))
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	panel.add_child(box)
	box.add_child(_label(title, 34, Color.WHITE, true))
	if subtitle != "":
		box.add_child(_label(subtitle, 18, DIM, true))
	_root.modulate.a = 0.0
	create_tween().tween_property(_root, "modulate:a", 1.0, 0.15)
	return box


func close() -> void:
	_close_now()
	get_tree().paused = false
	closed.emit()


func _close_now() -> void:
	if is_instance_valid(_root):
		_root.queue_free()
	_root = null
	is_open = false
	_auto = Callable()
	_restart = Callable()


## Lets a bot make the choice a player would make on this screen.
func auto_pick() -> void:
	if is_open and _auto.is_valid():
		_auto.call()


func _box(bg: Color, border: Color, border_w: int, radius: int, margin: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(margin)
	return s


func _label(text: String, size: int, color: Color, centered: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	l.add_theme_constant_override("outline_size", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if centered:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


## A clickable card: title, body text and a footer line. Returns the Button.
func _card(title: String, body: String, footer: String, accent: Color, size: Vector2, on_press: Callable, enabled: bool = true) -> Button:
	var b := Button.new()
	b.custom_minimum_size = size
	b.focus_mode = Control.FOCUS_ALL
	b.disabled = not enabled
	b.add_theme_stylebox_override("normal", _box(Color(0.07, 0.1, 0.18, 0.95), accent * Color(1, 1, 1, 0.55), 2, 8, 14))
	b.add_theme_stylebox_override("hover", _box(Color(0.12, 0.17, 0.28, 0.98), accent, 3, 8, 14))
	b.add_theme_stylebox_override("focus", _box(Color(0.12, 0.17, 0.28, 0.98), accent, 3, 8, 14))
	b.add_theme_stylebox_override("pressed", _box(Color(0.18, 0.24, 0.36, 1.0), accent, 3, 8, 14))
	b.add_theme_stylebox_override("disabled", _box(Color(0.05, 0.06, 0.1, 0.8), Color(0.3, 0.3, 0.35, 0.5), 2, 8, 14))
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 14
	v.offset_right = -14
	v.offset_top = 12
	v.offset_bottom = -12
	v.add_theme_constant_override("separation", 8)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	v.add_child(_label(title, 22, accent if enabled else DIM))
	var body_l := _label(body, 16, TEXT if enabled else DIM)
	body_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_l.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(body_l)
	if footer != "":
		v.add_child(_label(footer, 15, DIM))
	b.pressed.connect(on_press)
	return b


func _upgrade_card(id: StringName, player: Player, footer: String, on_press: Callable, enabled: bool = true) -> Button:
	var inf := Upgrades.info(id)
	var owned := int(player.upgrades.get(id, 0))
	var accent := RARE if inf.rarity == "rare" else COMMON
	var title: String = inf.name
	if owned > 0:
		title += "  (have %d)" % owned
	var foot := ("RARE" if inf.rarity == "rare" else "COMMON") + ("  ·  " + footer if footer != "" else "")
	return _card(title, inf.desc, foot, accent, Vector2(250, 170), on_press, enabled)


# --- Sector map ------------------------------------------------------------------

func show_map(state: RunState, on_pick: Callable) -> void:
	var stop_text := "Choose your next stop" if state.row >= 0 else "Launch into the sector"
	var box := _open("SECTOR 1", "%s  ·  Scrap %d" % [stop_text, state.scrap])
	var view := MapView.new()
	view.state = state
	view.custom_minimum_size = Vector2(980, 380)
	box.add_child(view)
	var choices := state.next_choices()
	var first: Button = null
	for r in state.map.rows.size():
		var row: Array = state.map.rows[r]
		for s: Dictionary in row:
			var kind: int = s.kind
			var b := Button.new()
			b.text = SectorMap.KIND_NAMES[kind]
			b.custom_minimum_size = Vector2(104, 44)
			b.add_theme_font_size_override("font_size", 16)
			var col: Color = SectorMap.KIND_COLORS[kind]
			var is_choice := choices.has(s)
			var is_here: bool = r == state.row and s.col == state.col
			var visited: bool = state.visited(r, s.col)
			var bg := Color(0.08, 0.11, 0.2, 0.95) if is_choice else Color(0.05, 0.06, 0.1, 0.85)
			b.add_theme_stylebox_override("normal", _box(bg, col if is_choice or is_here else col * Color(1, 1, 1, 0.3), 3 if is_choice else 1, 6, 6))
			b.add_theme_stylebox_override("hover", _box(Color(0.15, 0.2, 0.32), col, 3, 6, 6))
			b.add_theme_stylebox_override("focus", _box(Color(0.15, 0.2, 0.32), Color.WHITE, 3, 6, 6))
			b.add_theme_stylebox_override("disabled", _box(bg, col * Color(1, 1, 1, 0.8 if visited else 0.3), 2 if is_here else 1, 6, 6))
			b.add_theme_color_override("font_color", col)
			b.add_theme_color_override("font_disabled_color", col * Color(1, 1, 1, 0.9 if is_here else (0.55 if visited else 0.35)))
			b.disabled = not is_choice
			b.position = view.stop_pos(r, s.col) - b.custom_minimum_size * 0.5
			b.pressed.connect(func() -> void:
				close()
				on_pick.call(s))
			view.add_child(b)
			if is_choice and first == null:
				first = b
	box.add_child(_label("Fights earn scrap and an upgrade  ·  Elites are tougher with rare upgrades  ·  The boss waits at the end", 15, DIM, true))
	if first != null:
		first.grab_focus.call_deferred()
	_auto = func() -> void:
		var pick: Dictionary = choices[state.rng.randi() % choices.size()]
		close()
		on_pick.call(pick)


# --- Upgrade reward ----------------------------------------------------------------

func show_reward(title: String, subtitle: String, choices: Array[StringName], player: Player, skip_scrap: int, on_done: Callable) -> void:
	var box := _open(title, subtitle)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	var first: Button = null
	for id in choices:
		var b := _upgrade_card(id, player, "", func() -> void:
			Upgrades.apply(player, id)
			close()
			on_done.call(id))
		row.add_child(b)
		if first == null:
			first = b
	var skip := Button.new()
	skip.text = "Skip  (+%d scrap)" % skip_scrap
	skip.add_theme_font_size_override("font_size", 16)
	skip.pressed.connect(func() -> void:
		close()
		on_done.call(&""))
	var c := CenterContainer.new()
	c.add_child(skip)
	box.add_child(c)
	if first != null:
		first.grab_focus.call_deferred()
	_auto = func() -> void:
		if choices.is_empty():
			close()
			on_done.call(&"")
			return
		var id: StringName = choices[0]
		Upgrades.apply(player, id)
		close()
		on_done.call(id)


# --- Shop -------------------------------------------------------------------------

func show_shop(state: RunState, player: Player, offers: Array[StringName], on_done: Callable) -> void:
	var box := _open("SALVAGE TRADER", "Scrap: %d" % state.scrap)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	var sold: Array[StringName] = []
	for id in offers:
		var price := price_of(id)
		var b := _upgrade_card(id, player, "%d scrap" % price, func() -> void: pass, state.scrap >= price)
		b.pressed.connect(func() -> void:
			if state.scrap < price or sold.has(id):
				return
			state.scrap -= price
			sold.append(id)
			Upgrades.apply(player, id)
			show_shop(state, player, offers.filter(func(o: StringName) -> bool: return o != id), on_done))
		row.add_child(b)
	var repair_cost := 30
	var can_repair := state.scrap >= repair_cost and player.health < player.max_health
	var rb := _card("Hull patch", "Repair 35 hull.", "%d scrap" % repair_cost, Color(0.5, 1.0, 0.6), Vector2(200, 170), func() -> void:
		state.scrap -= repair_cost
		player.heal(35.0)
		show_shop(state, player, offers, on_done), can_repair)
	row.add_child(rb)
	var leave := Button.new()
	leave.text = "Leave"
	leave.add_theme_font_size_override("font_size", 18)
	leave.pressed.connect(func() -> void:
		close()
		on_done.call())
	var c := CenterContainer.new()
	c.add_child(leave)
	box.add_child(c)
	leave.grab_focus.call_deferred()
	_auto = func() -> void:
		for id in offers:
			if state.scrap >= price_of(id):
				state.scrap -= price_of(id)
				Upgrades.apply(player, id)
				break
		if state.scrap >= repair_cost and player.health < player.max_health * 0.7:
			state.scrap -= repair_cost
			player.heal(35.0)
		close()
		on_done.call()


static func price_of(id: StringName) -> int:
	return 80 if Upgrades.info(id).rarity == "rare" else 50


# --- Repair dock -----------------------------------------------------------------

func show_repair(player: Player, on_done: Callable) -> void:
	var box := _open("REPAIR DOCK", "Hull %d / %d" % [ceili(player.health), ceili(player.max_health)])
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	var heal_amount := ceilf(player.max_health * 0.45)
	var a := _card("Full service", "Repair %d hull." % heal_amount, "", Color(0.5, 1.0, 0.6), Vector2(260, 150), func() -> void:
		player.heal(heal_amount)
		close()
		on_done.call())
	var b := _card("Armor refit", "+15 max hull and repair 15.", "", Color(0.55, 0.85, 1.0), Vector2(260, 150), func() -> void:
		player.max_health += 15.0
		player.heal(15.0)
		player.refresh_signals()
		close()
		on_done.call())
	row.add_child(a)
	row.add_child(b)
	a.grab_focus.call_deferred()
	_auto = func() -> void:
		if player.health > player.max_health * 0.8:
			player.max_health += 15.0
			player.heal(15.0)
			player.refresh_signals()
		else:
			player.heal(heal_amount)
		close()
		on_done.call()


# --- Events -----------------------------------------------------------------------

## event = {title, text, options: [{label, desc, enabled: bool}]}; on_done(index).
func show_event(event: Dictionary, on_done: Callable) -> void:
	var box := _open(event.title)
	var text := _label(event.text, 18, TEXT)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size = Vector2(620, 0)
	box.add_child(text)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	var first: Button = null
	for i in event.options.size():
		var o: Dictionary = event.options[i]
		var b := _card(o.label, o.desc, "", Color(0.8, 0.6, 1.0), Vector2(300, 130), func() -> void:
			close()
			on_done.call(i), o.get("enabled", true))
		row.add_child(b)
		if first == null and o.get("enabled", true):
			first = b
	if first != null:
		first.grab_focus.call_deferred()
	_auto = func() -> void:
		var pick := 0
		for i in event.options.size():
			if event.options[i].get("enabled", true):
				pick = i
				break
		close()
		on_done.call(pick)


# --- Run end ---------------------------------------------------------------------

func show_end(won: bool, lines: Array[String], best_line: String, on_restart: Callable) -> void:
	var box := _open("SECTOR CLEARED" if won else "HULL DESTROYED", "The dreadnought is down." if won else "")
	(box.get_child(0) as Label).add_theme_color_override("font_color", Color(0.6, 1.0, 0.75) if won else Color(1.0, 0.45, 0.35))
	for l in lines:
		box.add_child(_label(l, 20, TEXT, true))
	box.add_child(_label(best_line, 17, RARE, true))
	var again := Button.new()
	again.text = "Fly again  (R)"
	again.add_theme_font_size_override("font_size", 20)
	again.pressed.connect(on_restart)
	var c := CenterContainer.new()
	c.add_child(again)
	box.add_child(c)
	again.grab_focus.call_deferred()
	_auto = on_restart
	_restart = on_restart


## Draws the route lines behind the stop buttons.
class MapView extends Control:
	var state: RunState

	func stop_pos(r: int, c: int) -> Vector2:
		var rows: int = state.map.rows.size()
		var count: int = state.map.rows[r].size()
		var x := 60.0 + (custom_minimum_size.x - 120.0) * float(r) / float(rows - 1)
		var y := custom_minimum_size.y * 0.5 if count == 1 else 50.0 + (custom_minimum_size.y - 100.0) * float(c) / float(count - 1)
		return Vector2(x, y)

	func _draw() -> void:
		for r in state.map.rows.size() - 1:
			for s: Dictionary in state.map.rows[r]:
				for c: int in s.links:
					var from_here: bool = r == state.row and s.col == state.col
					var taken: bool = state.visited(r, s.col) and state.visited(r + 1, c)
					var col := Color(0.6, 0.85, 1.0, 0.9) if from_here else (Color(0.9, 0.95, 1.0, 0.75) if taken else Color(0.5, 0.6, 0.8, 0.25))
					draw_line(stop_pos(r, s.col), stop_pos(r + 1, c), col, 3.0 if from_here or taken else 2.0, true)
