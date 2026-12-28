class_name Hud
extends CanvasLayer
## In-game HUD: hull bar, dash charges, kills, wave, kill chain, route info and the boss bar.

var _hp_bar: ProgressBar
var _hp_label: Label
var _dash_box: HBoxContainer
var _dash_pips: Array[ProgressBar] = []
var _kills_label: Label
var _wave_label: Label
var _chain_label: Label
var _banner: Label
var _hint: Label
var _ups: VBoxContainer
var _scrap_label: Label
var _upgrade_lines: Dictionary = {}   ## Upgrades.Type -> Label
var _focus_tint: ColorRect
var _boss_box: VBoxContainer
var _boss_bar: ProgressBar
var _boss_label: Label
var _message: Label
var _player: Player
var _stop_text: String = ""
var _fight_text: String = ""


func _ready() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Violet tint while a Reflex upgrade slows time.
	_focus_tint = ColorRect.new()
	_focus_tint.color = Color(0.45, 0.25, 0.9, 0.0)
	_focus_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	_focus_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_focus_tint)

	# Top left: hull and dash charges.
	var left := VBoxContainer.new()
	left.position = Vector2(24, 20)
	left.add_theme_constant_override("separation", 8)
	root.add_child(left)

	var hp_row := HBoxContainer.new()
	hp_row.add_theme_constant_override("separation", 10)
	left.add_child(hp_row)
	hp_row.add_child(_make_label("HULL", 18, Color(0.75, 0.85, 0.95)))
	_hp_bar = ProgressBar.new()
	_hp_bar.custom_minimum_size = Vector2(260, 18)
	_hp_bar.show_percentage = false
	_style_bar(_hp_bar, Color(0.35, 0.85, 0.95))
	hp_row.add_child(_hp_bar)
	_hp_label = _make_label("100", 18, Color.WHITE)
	hp_row.add_child(_hp_label)

	var dash_row := HBoxContainer.new()
	dash_row.add_theme_constant_override("separation", 10)
	left.add_child(dash_row)
	dash_row.add_child(_make_label("DASH", 18, Color(0.75, 0.85, 0.95)))
	_dash_box = HBoxContainer.new()
	_dash_box.add_theme_constant_override("separation", 6)
	dash_row.add_child(_dash_box)

	# Top right: wave and kills.
	var right := VBoxContainer.new()
	_place(right, Control.PRESET_TOP_RIGHT, -460, 20, -24, 110)
	right.alignment = BoxContainer.ALIGNMENT_BEGIN
	root.add_child(right)
	_wave_label = _make_label("WAVE 1", 24, Color.WHITE)
	_wave_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(_wave_label)
	_kills_label = _make_label("KILLS 0", 18, Color(0.75, 0.85, 0.95))
	_kills_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(_kills_label)
	_scrap_label = _make_label("", 18, Color(1.0, 0.82, 0.4))
	_scrap_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(_scrap_label)

	# Bottom left: upgrades taken this run, one line per type.
	var ups := VBoxContainer.new()
	_ups = ups
	_place(ups, Control.PRESET_BOTTOM_LEFT, 24, -170, 700, -56)
	ups.alignment = BoxContainer.ALIGNMENT_END
	ups.add_theme_constant_override("separation", 2)
	ups.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(ups)
	for t: int in Upgrades.TYPES:
		var l := _make_label("", 15, Upgrades.TYPE_COLORS[t] * Color(1, 1, 1, 0.85))
		l.visible = false
		ups.add_child(l)
		_upgrade_lines[t] = l

	# Top center: boss health and what to do.
	_boss_box = VBoxContainer.new()
	_place(_boss_box, Control.PRESET_CENTER_TOP, -260, 16, 260, 70)
	_boss_box.visible = false
	root.add_child(_boss_box)
	_boss_label = _make_label("DREADNOUGHT", 20, Color(1.0, 0.5, 0.4))
	_boss_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_box.add_child(_boss_label)
	_boss_bar = ProgressBar.new()
	_boss_bar.custom_minimum_size = Vector2(520, 16)
	_boss_bar.show_percentage = false
	_style_bar(_boss_bar, Color(1.0, 0.45, 0.3))
	_boss_box.add_child(_boss_bar)

	# Center: short messages (e.g. an upgrade installed by an event).
	_message = _make_label("", 26, Color(1.0, 0.85, 0.5))
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_message, Control.PRESET_CENTER, -500, 190, 500, 230)
	_message.modulate.a = 0.0
	root.add_child(_message)

	# Center top: kill chain.
	_chain_label = _make_label("", 42, Color(1.0, 0.85, 0.4))
	_chain_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_chain_label, Control.PRESET_CENTER_TOP, -200, 70, 200, 130)
	_chain_label.pivot_offset = Vector2(200, 30)
	root.add_child(_chain_label)

	# Center: wave banner.
	_banner = _make_label("", 48, Color.WHITE)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_banner, Control.PRESET_CENTER, -300, -170, 300, -100)
	_banner.modulate.a = 0.0
	root.add_child(_banner)

	# Bottom: controls hint.
	_hint = _make_label("WASD move  ·  Mouse aim  ·  Space / Left click dash (strongest mid-dash)  ·  Shift thrusters (1/3 charge)  ·  Your sides take damage", 16, Color(0.8, 0.85, 0.95, 0.7))
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_hint, Control.PRESET_CENTER_BOTTOM, -500, -44, 500, -16)
	root.add_child(_hint)

	Game.enemy_killed.connect(_on_enemy_killed)
	Game.wave_started.connect(_on_wave_started)
	Game.wave_cleared.connect(_on_wave_cleared)


func bind_player(player: Player) -> void:
	_player = player
	player.health_changed.connect(_on_health_changed)
	player.dash_changed.connect(_on_dash_changed)
	player.chain_changed.connect(_on_chain_changed)
	player.dash_denied.connect(_pulse_dash.bind(Color(2.2, 0.5, 0.4), 0.3))
	player.dash_refunded.connect(_pulse_dash.bind(Color(1.6, 2.0, 2.0), 0.2))
	_on_health_changed(player.health, player.max_health)
	_on_dash_changed(player.dash_energy, player.max_dash_charges)


## Anchors `c` with a preset, then sets its offsets (pixels relative to the anchors).
func _place(c: Control, preset: Control.LayoutPreset, left: float, top: float, right: float, bottom: float) -> void:
	c.set_anchors_preset(preset)
	c.offset_left = left
	c.offset_top = top
	c.offset_right = right
	c.offset_bottom = bottom


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _style_bar(bar: ProgressBar, color: Color) -> void:
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.08, 0.12, 0.7)
	bg.set_corner_radius_all(3)
	bg.set_border_width_all(1)
	bg.border_color = Color(1, 1, 1, 0.25)
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)


func _on_health_changed(current: float, maximum: float) -> void:
	_hp_bar.max_value = maximum
	_hp_bar.value = current
	_hp_label.text = str(ceili(current))
	var fill := _hp_bar.get_theme_stylebox("fill") as StyleBoxFlat
	fill.bg_color = Color(1.0, 0.35, 0.3) if current / maximum < 0.3 else Color(0.35, 0.85, 0.95)


func _on_dash_changed(energy: float, max_charges: int) -> void:
	while _dash_pips.size() < max_charges:
		var pip := ProgressBar.new()
		pip.custom_minimum_size = Vector2(42, 14)
		pip.show_percentage = false
		pip.max_value = 1.0
		_style_bar(pip, Color(0.4, 0.9, 1.0))
		_dash_box.add_child(pip)
		_dash_pips.append(pip)
	for i in _dash_pips.size():
		var fill := clampf(energy - float(i), 0.0, 1.0)
		_dash_pips[i].value = fill
		# Full charges are bright; a partly filled one is dimmer.
		_dash_pips[i].modulate = Color.WHITE if fill >= 1.0 else Color(1, 1, 1, 0.55)


## Tints the dash row for a moment: red when out of charges, bright on a refund.
func _pulse_dash(color: Color, duration: float) -> void:
	_dash_box.modulate = color
	var tw := create_tween()
	tw.tween_property(_dash_box, "modulate", Color.WHITE, duration)


func _on_chain_changed(chain: int) -> void:
	if chain < 2:
		var tw := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.tween_property(_chain_label, "modulate:a", 0.0, 0.3)
		return
	_chain_label.text = "CHAIN x%d" % chain
	_chain_label.modulate.a = 1.0
	_chain_label.scale = Vector2.ONE * 1.5
	var tw := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(_chain_label, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _on_enemy_killed(_enemy: Node3D, _cause: StringName) -> void:
	_kills_label.text = "KILLS %d" % Game.kills


func _on_wave_cleared(wave: int) -> void:
	if Game.run != null and Encounters.is_boss(Game.run.history[-1].kind):
		_show_banner("%s DEFEATED" % Encounters.INFO[Game.run.history[-1].kind].name, Color(1.0, 0.85, 0.5))
		return
	_show_banner("WAVE CLEARED" if Game.run != null else "WAVE %d CLEARED" % wave, Color(0.6, 1.0, 0.8))


func _on_wave_started(wave: int) -> void:
	if Game.run == null:
		_wave_label.text = "WAVE %d" % wave
	var title := Game.wave_title.to_upper() if Game.run != null else "WAVE %d" % wave
	if Game.run == null and Game.wave_title != "":
		title += "  ·  " + Game.wave_title.to_upper()
	_show_banner(title, Color.WHITE)
	_refresh_upgrades()


## Route position and scrap for the current run.
## While the player picks an orb: which stop they are choosing.
func show_next_stop(run: RunState) -> void:
	set_run_info(run)
	_wave_label.text = "NEXT: STOP %d / %d" % [run.stop + 2, Encounters.STOPS]


## Off while the encounter info panel takes the bottom of the screen: the upgrade list
## moves up out of its way.
func show_hint(on: bool) -> void:
	_hint.visible = on
	_ups.offset_bottom = -56.0 if on else -130.0
	_ups.offset_top = _ups.offset_bottom - 114.0


func set_run_info(run: RunState) -> void:
	var stop := "STOP %d / %d" % [maxi(run.stop + 1, 1), Encounters.STOPS]
	if stop != _stop_text:
		_stop_text = stop
		_fight_text = ""
	_wave_label.text = _stop_text + _fight_text
	_scrap_label.text = "SCRAP %d" % run.scrap
	_refresh_upgrades()


func set_fight_progress(wave_index: int, wave_count: int) -> void:
	if Game.run == null or wave_count <= 0:
		return
	_fight_text = "  ·  WAVE %d/%d" % [wave_index, wave_count]
	_wave_label.text = _stop_text + _fight_text


func bind_boss(boss: Boss) -> void:
	_boss_box.visible = true
	_boss_bar.max_value = boss.max_health
	var refresh := func() -> void:
		_boss_bar.value = boss.health
		_boss_label.text = boss.status_text()
	refresh.call()
	boss.status_changed.connect(refresh)
	boss.announced.connect(show_message)
	boss.died.connect(func(_e: Enemy) -> void: _boss_box.visible = false)


func _process(delta: float) -> void:
	var on := Game.is_focused() and not get_tree().paused
	_focus_tint.color.a = move_toward(_focus_tint.color.a, 0.16 if on else 0.0, delta / maxf(Engine.time_scale, 0.05) * 1.2)


func show_message(text: String) -> void:
	_message.text = text
	var tw := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(_message, "modulate:a", 1.0, 0.2)
	tw.tween_interval(1.6)
	tw.tween_property(_message, "modulate:a", 0.0, 0.5)


func _refresh_upgrades() -> void:
	if _player == null:
		return
	for t: int in Upgrades.TYPES:
		var names: Array[String] = []
		for id: StringName in _player.upgrades:
			if Upgrades.type_of(id) == t:
				var n := int(_player.upgrades[id])
				names.append(str(Upgrades.info(id).name) + ("" if n == 1 else " x%d" % n))
		var l := _upgrade_lines[t] as Label
		l.visible = not names.is_empty()
		l.text = "%s%s   %s" % [Upgrades.TYPE_NAMES[t], " MASTERY" if _player.mastered(t) else "", ", ".join(names)]


func _show_banner(text: String, color: Color) -> void:
	_banner.text = text
	_banner.add_theme_color_override("font_color", color)
	var tw := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(_banner, "modulate:a", 1.0, 0.2)
	tw.tween_interval(1.0)
	tw.tween_property(_banner, "modulate:a", 0.0, 0.4)
