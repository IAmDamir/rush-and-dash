class_name Menus
extends CanvasLayer
## The title screen and the pause menu. The pause menu also shows the whole build with every
## effect written out. It can open over any other screen, for example while picking an upgrade.

signal play_pressed
signal tutorial_pressed

var player: Player
## True when Esc and Tab may open the pause menu.
var can_pause: Callable = func() -> bool: return true

var _root: Control
var _paused_before: bool = false
var _kind: StringName = &""    ## &"title", &"pause" or nothing


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	var pad := event as InputEventJoypadButton
	var esc := key != null and key.physical_keycode in [KEY_ESCAPE, KEY_P, KEY_TAB]
	if not (esc and not key.echo) and not (pad != null and pad.button_index == JOY_BUTTON_BACK):
		return
	if not event.is_pressed():
		return
	if _kind == &"pause":
		get_viewport().set_input_as_handled()
		_close_pause()
	elif _kind == &"" and can_pause.call():
		get_viewport().set_input_as_handled()
		show_pause()


func _notification(what: int) -> void:
	# Another window or browser tab: nobody should lose a run to that.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and _kind == &"" and OS.get_cmdline_user_args().is_empty() \
			and is_inside_tree() and not get_tree().paused and can_pause.call():
		show_pause()


func _clear() -> void:
	if is_instance_valid(_root):
		_root.queue_free()
	_root = null
	_kind = &""


func _full(dim: float) -> Control:
	_clear()
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	if dim > 0.0:
		var shade := ColorRect.new()
		shade.color = Color(0.0, 0.0, 0.05, dim)
		shade.set_anchors_preset(Control.PRESET_FULL_RECT)
		_root.add_child(shade)
	return _root


# --- Title ----------------------------------------------------------------------------

func show_title() -> void:
	var root := _full(0.0)
	_kind = &"title"
	# Darker on the left, where the words are. The ship flies on the right.
	var shade := TextureRect.new()
	var grad := Gradient.new()
	grad.set_color(0, Color(0.01, 0.02, 0.06, 0.9))
	grad.set_color(1, Color(0.01, 0.02, 0.06, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 256
	tex.height = 4
	shade.texture = tex
	shade.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	shade.anchor_right = 0.62
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(shade)
	var left := VBoxContainer.new()
	left.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	left.offset_left = 84
	left.offset_right = 620
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	left.add_theme_constant_override("separation", 12)
	root.add_child(left)
	left.add_child(UiKit.label("RUSH & DASH", 68, Color.WHITE))
	left.add_child(UiKit.label("You have no guns. Your ship is the weapon.", 20, UiKit.LINE))
	left.add_child(_gap(16))
	var play := _menu_button("Start a run", func() -> void:
		_clear()
		play_pressed.emit(), UiKit.GOOD)
	var learn := _menu_button("Tutorial  (7 short lessons)", func() -> void:
		_clear()
		tutorial_pressed.emit(), UiKit.LINE)
	# Someone who has never played starts with the tutorial.
	var first := play if Settings.values.tutorial_done else learn
	left.add_child(first)
	left.add_child(learn if first == play else play)
	if not OS.has_feature("web"):
		left.add_child(_menu_button("Quit", func() -> void: get_tree().quit(), UiKit.DIM))
	left.add_child(_gap(8))
	left.add_child(UiKit.slider("Music", "music"))
	left.add_child(UiKit.slider("Effects", "effects"))
	left.add_child(_gap(8))
	var best := RunState.best()
	if int(best.runs) > 0:
		left.add_child(UiKit.rich("Best run: %d of %d stops, %d kills. Won %d of %d runs." % [best.stops, Encounters.TOTAL, best.kills, best.wins, best.runs], 15, UiKit.DIM))
	var keys := _keys()
	keys.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	keys.offset_top = -58
	keys.offset_bottom = -24
	keys.offset_left = 84
	root.add_child(keys)
	first.grab_focus.call_deferred()


func _menu_button(text: String, on_press: Callable, accent: Color) -> Button:
	var b := UiKit.button(text, on_press, accent, 20)
	b.custom_minimum_size = Vector2(330, 48)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	return b


func _gap(height: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = height
	return c


static func _keys() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 26)
	row.add_child(UiKit.keys(["W", "A", "S", "D"], "fly"))
	row.add_child(UiKit.keys(["Mouse"], "aim"))
	row.add_child(UiKit.keys(["Space", "or", "Left click"], "dash"))
	row.add_child(UiKit.keys(["Shift", "or", "Right click"], "thrust"))
	row.add_child(UiKit.keys(["Tab"], "your build"))
	return row


# --- Pause ----------------------------------------------------------------------------

func show_pause() -> void:
	_paused_before = get_tree().paused
	get_tree().paused = true
	var root := _full(0.72)
	_kind = &"pause"
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.box(UiKit.BG, Color(UiKit.LINE, 0.6), 2, 10, 26))
	center.add_child(panel)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 36)
	panel.add_child(columns)

	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	columns.add_child(left)
	left.add_child(UiKit.label("PAUSED", 32, Color.WHITE))
	var resume := _menu_button("Resume", _close_pause, UiKit.GOOD)
	left.add_child(resume)
	left.add_child(_sure_button("Restart the run", func() -> void: Game.start(&"run")))
	left.add_child(_sure_button("Tutorial", func() -> void: Game.start(&"tutorial")))
	left.add_child(_sure_button("Main menu", Game.to_title))
	left.add_child(_gap(6))
	left.add_child(UiKit.slider("Music", "music"))
	left.add_child(UiKit.slider("Effects", "effects"))
	left.add_child(UiKit.slider("Screen shake", "shake"))
	left.add_child(_gap(6))
	left.add_child(UiKit.keys(["W", "A", "S", "D"], "fly", 13))
	left.add_child(UiKit.keys(["Space", "or", "Left click"], "dash: 1 charge", 13))
	left.add_child(UiKit.keys(["Shift", "or", "Right click"], "thrust: 1/3 charge", 13))
	left.add_child(UiKit.keys(["Tab", "or", "Esc"], "this screen", 13))

	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 12)
	right.custom_minimum_size.x = 720
	columns.add_child(right)
	right.add_child(UiKit.label("YOUR SHIP", 32, Color.WHITE))
	right.add_child(_ship_numbers())
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(720, 428)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 10)
	scroll.add_child(list)
	_fill_build(list)
	resume.grab_focus.call_deferred()


func _close_pause() -> void:
	_clear()
	get_tree().paused = _paused_before


## A button that ends the current run asks for a second click.
func _sure_button(text: String, action: Callable) -> Button:
	var b := _menu_button(text, func() -> void: pass, UiKit.DIM)
	b.pressed.connect(func() -> void:
		if b.has_meta("sure"):
			action.call()
		else:
			b.set_meta("sure", true)
			b.text = "End this run? Click again"
			b.add_theme_color_override("font_color", UiKit.BAD))
	return b


func _ship_numbers() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 28)
	var perfect := Upgrades.perfect_dash(player.upgrades)
	for s: Array in [
			["%d / %d" % [ceili(player.health), roundi(player.max_health)], "hull"],
			[str(roundi(perfect)), "perfect dash damage"],
			["%.1f m" % (player.dash_speed * player.dash_duration), "dash length"],
			[str(player.max_dash_charges), "dash charges"],
			["%.1f s" % player.refill_time(), "refill per charge"]]:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		col.add_child(UiKit.label(s[0], 22, UiKit.GOLD))
		col.add_child(UiKit.label(s[1], 13, UiKit.DIM))
		row.add_child(col)
	return row


func _fill_build(list: VBoxContainer) -> void:
	if player.upgrades.is_empty():
		list.add_child(UiKit.label("No upgrades yet. Every fight you win gives you one.", 16, UiKit.DIM))
		return
	for t: int in Upgrades.TYPES:
		var have := Upgrades.count_of_type(player.upgrades, t)
		if have == 0:
			continue
		var color: Color = Upgrades.TYPE_COLORS[t]
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 12)
		head.add_child(TypeBadge.make(t, have))
		head.add_child(UiKit.label(Upgrades.TYPE_NAMES[t], 16, color))
		var gives: Array[String] = []
		if player.main_type == t:
			gives.append("Main path: " + str(Upgrades.DRIVE_DESC[t]))
		if have >= Upgrades.MASTERY_AT:
			gives.append("Mastery: " + str(Upgrades.MASTERY_DESC[t]))
		head.add_child(UiKit.label("  ·  ".join(gives), 13, color))
		list.add_child(head)
		for id: StringName in player.upgrades:
			if Upgrades.type_of(id) != t:
				continue
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 12)
			row.add_child(Icon.upgrade(id, 28.0))
			var name_l := UiKit.label(Upgrades.name_of(id, int(player.upgrades[id])), 15, Color.WHITE)
			name_l.custom_minimum_size.x = 170
			row.add_child(name_l)
			var text := UiKit.rich(Upgrades.describe_owned(id, player.upgrades), 14, UiKit.TEXT)
			text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(text)
			list.add_child(row)
