class_name RunScreens
extends CanvasLayer
## Between-stop screens of a run: upgrade pick, shop, repair dock,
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
	v.add_theme_constant_override("separation", 6)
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
	var title: String = inf.name
	if owned > 0:
		title += "  x%d" % (owned + 1)
	var foot := ("RARE" if inf.rarity == "rare" else "COMMON") + ("  ·  " + footer if footer != "" else "")
	var b := _card(title, Upgrades.describe(id), foot, Upgrades.TYPE_COLORS[inf.type], Vector2(236, 372), on_press, enabled)
	var v := b.get_child(0) as VBoxContainer
	# What it means in hits, for the ships of the next stop.
	var threat := Encounters.threat_level(Game.run.stop + 1) if Game.run != null else 0
	for line in Upgrades.numbers(id, player.upgrades, threat):
		var l := _label(line, 13, Color(1.0, 0.9, 0.65) if enabled else DIM)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(l)
		v.move_child(l, v.get_child_count() - 2)   # above the footer
	_add_combo_line(v, id, player, enabled)
	# Type line above the title, with progress toward that type's mastery bonus.
	var have := Upgrades.count_of_type(player.upgrades, inf.type)
	var tag := _label("%s  %s" % [Upgrades.TYPE_NAMES[inf.type], _progress(have)], 13, Upgrades.TYPE_COLORS[inf.type] * Color(1, 1, 1, 0.8))
	v.add_child(tag)
	v.move_child(tag, 0)
	if inf.rarity == "rare":
		(v.get_child(v.get_child_count() - 1) as Label).add_theme_color_override("font_color", RARE)
	return b


const COMBO := Color(1.0, 0.62, 0.85)


## On an upgrade card: the combo it completes, or which upgrades it would combine with.
func _add_combo_line(v: VBoxContainer, id: StringName, player: Player, enabled: bool) -> void:
	var made := Upgrades.completes(id, player.upgrades)
	var lines: Array[String] = []
	for c in made:
		lines.append("COMBO with %s: %s" % [Upgrades.info(Upgrades.partner(c, id)).name, Upgrades.describe_combo(c)])
	if made.is_empty() and int(player.upgrades.get(id, 0)) == 0:
		var partners: Array[String] = []
		for c in Upgrades.combos_with(id):
			partners.append(str(Upgrades.info(Upgrades.partner(c, id)).name))
		if not partners.is_empty():
			lines.append("Combines with: " + ", ".join(partners))
	for line in lines:
		var l := _label(line, 13, (COMBO if not made.is_empty() else COMBO * Color(1, 1, 1, 0.65)) if enabled else DIM)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(l)
		v.move_child(l, v.get_child_count() - 2)   # above the footer


## How close a type is to its mastery bonus. (Plain text: the web build's font has no symbols.)
func _progress(have: int) -> String:
	if have >= Upgrades.MASTERY_AT:
		return "MASTERED"
	return "%d/%d" % [have, Upgrades.MASTERY_AT]


## The ship's own numbers, so an upgrade can be judged against them.
func _ship_line(player: Player) -> Label:
	var perfect := Upgrades.perfect_dash(player.upgrades)
	return _label("Your ship:  hull %d / %d  ·  perfect dash %d, weak dash from %d  ·  prow bump %d  ·  %d charges" % [ceili(player.health), ceili(player.max_health),
		roundi(perfect), floori(player.dash_ram_damage * player.dash_min_strength * player.dash_side_strength), roundi(player.cruise_ram_damage), player.max_dash_charges], 14, TEXT, true)


## One line per type: owned count and what the next step gives.
func _mastery_row(player: Player) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 26)
	for t: int in Upgrades.TYPES:
		var have := Upgrades.count_of_type(player.upgrades, t)
		var c := VBoxContainer.new()
		c.add_child(_label("%s  %s" % [Upgrades.TYPE_NAMES[t], _progress(have)], 14, Upgrades.TYPE_COLORS[t], true))
		# Before the first upgrade: the dash charge supply it opens. After it: mastery.
		var next := "first: %s" % Upgrades.DRIVE_DESC[t] if have == 0 else "at %d: %s" % [Upgrades.MASTERY_AT, Upgrades.MASTERY_DESC[t]]
		c.add_child(_label(next, 12, Color(0.8, 0.9, 1.0) if have == 0 else DIM, true))
		row.add_child(c)
	return row


# --- Encounter choice --------------------------------------------------------------
# Not a screen: the game keeps running while the player flies to an orb. This only adds the
# route strip at the top and the details of the orb they point at.

var _choice: Control
var _choice_info: VBoxContainer


func show_choice(state: RunState) -> void:
	hide_choice()
	_choice = Control.new()
	_choice.set_anchors_preset(Control.PRESET_FULL_RECT)
	_choice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_choice)
	var top := VBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top.offset_left = -300
	top.offset_right = 300
	top.offset_top = 14
	top.add_theme_constant_override("separation", 4)
	_choice.add_child(top)
	top.add_child(_label("DASH THROUGH AN ORB TO CHOOSE", 20, Color.WHITE, true))
	top.add_child(_route_track(state))
	var bottom := PanelContainer.new()
	bottom.add_theme_stylebox_override("panel", _box(Color(0.03, 0.05, 0.1, 0.72), Color(0.45, 0.75, 1.0, 0.35), 1, 8, 12))
	bottom.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bottom.offset_left = -440
	bottom.offset_right = 440
	bottom.offset_bottom = -10
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_choice_info = VBoxContainer.new()
	_choice_info.add_theme_constant_override("separation", 3)
	bottom.add_child(_choice_info)
	_choice.add_child(bottom)
	_ignore_mouse(_choice)
	_choice.modulate.a = 0.0
	create_tween().tween_property(_choice, "modulate:a", 1.0, 0.25)


func show_choice_info(offer: Dictionary, player: Player) -> void:
	if not is_instance_valid(_choice_info):
		return
	for c in _choice_info.get_children():
		_choice_info.remove_child(c)
		c.queue_free()
	var inf: Dictionary = Encounters.INFO[offer.kind]
	_choice_info.add_child(_label(("ELITE " if offer.elite else "") + str(inf.name), 20, inf.color, true))
	var desc := _label(inf.desc, 15, TEXT, true)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(850, 0)
	_choice_info.add_child(desc)
	var reward: int = offer.reward
	if reward >= 0:
		var line := "Win: %s upgrade (%s)" % [Upgrades.TYPE_NAMES[reward], _progress(Upgrades.count_of_type(player.upgrades, reward))]
		if offer.elite:
			line = "More ships  ·  " + line + ", often rare"
		if not player.has_drive(reward):
			line += "  ·  your first: %s" % Upgrades.DRIVE_DESC[reward]
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 18)
		row.add_child(_label(line, 15, Upgrades.TYPE_COLORS[reward]))
		var open: Array[String] = []
		for c in Upgrades.combos_open_to(reward, player.upgrades):
			open.append(str(Upgrades.COMBOS[c].name))
		if not open.is_empty():
			row.add_child(_label("Combo card: " + " or ".join(open.slice(0, 2)), 15, COMBO))
		_choice_info.add_child(row)
		var ships := _label(_ship_list(offer.kind, player), 14, TEXT, true)
		ships.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ships.custom_minimum_size = Vector2(850, 0)
		_choice_info.add_child(ships)
		if Game.run.stop + 1 >= int(inf.get("combo_from", 0)):
			_choice_info.add_child(_label(inf.combo, 14, Color(1.0, 0.72, 0.6), true))


## "Threat II, hull (perfect dashes to kill):  Gunboat 83 (2)  ..." for the stop being chosen.
func _ship_list(kind: int, player: Player) -> String:
	var stop := Game.run.stop + 1
	var threat := Encounters.threat_level(stop)
	var perfect := Upgrades.perfect_dash(player.upgrades)
	var out: Array[String] = []
	for ship in Encounters.ships_of(kind, stop):
		var hull := Encounters.ship_hull(ship, threat)
		var rear := ship in Encounters.REAR_WEAK
		var n := ceili(hull / (perfect * (2.0 if rear else 1.0)))
		out.append("%s %d (%d%s)" % [Encounters.ship_name(ship), hull, n, " from behind" if rear else ""])
	return "Threat %s  ·  hull (perfect dashes to kill):  %s" % [Encounters.THREAT[threat].name, ",  ".join(out)]


func hide_choice() -> void:
	if is_instance_valid(_choice):
		var old := _choice
		var tw := old.create_tween()
		tw.tween_property(old, "modulate:a", 0.0, 0.2)
		tw.tween_callback(old.queue_free)
	_choice = null
	_choice_info = null


## Clicks go to the game (left click is a dash), never to these panels.
func _ignore_mouse(c: Control) -> void:
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in c.get_children():
		if child is Control:
			_ignore_mouse(child)


## The run so far as a strip: finished stops by name, the next one highlighted, boss last.
func _route_track(state: RunState) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	for i in Encounters.STOPS:
		var next := i == state.stop + 1
		var past := i <= state.stop
		var text := "?"
		var col := Color(0.4, 0.46, 0.58)
		if i == Encounters.STOPS - 1:
			text = "BOSS"
			col = Encounters.INFO[Encounters.Kind.BOSS].color
		elif past:
			text = "DONE"
			if i < state.history.size():
				text = str(Encounters.INFO[state.history[i].kind].name).get_slice(" ", 0)
				col = Encounters.INFO[state.history[i].kind].color
		elif next:
			text = "NEXT"
			col = Color.WHITE
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", _box(Color(0.12, 0.17, 0.28) if next else Color(0.05, 0.07, 0.12), col * Color(1, 1, 1, 1.0 if next else 0.45), 2 if next else 1, 5, 6))
		p.custom_minimum_size = Vector2(70, 0)
		p.add_child(_label(text, 12, col, true))
		row.add_child(p)
	return row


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
	box.add_child(_ship_line(player))
	box.add_child(_mastery_row(player))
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
		for other in choices:
			if not Upgrades.completes(other, player.upgrades).is_empty():
				id = other   # like a player would, take the combo
		Upgrades.apply(player, id)
		close()
		on_done.call(id)


# --- Shop -------------------------------------------------------------------------

func show_shop(state: RunState, player: Player, offers: Array[StringName], on_done: Callable) -> void:
	var box := _open("SALVAGE TRADER", "Scrap: %d" % state.scrap)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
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
	var rb := _card("Hull patch", "Repair 20 hull.", "%d scrap" % repair_cost, Color(0.5, 1.0, 0.6), Vector2(150, 372), func() -> void:
		state.scrap -= repair_cost
		player.heal(20.0)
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
			player.heal(20.0)
		close()
		on_done.call()


static func price_of(id: StringName) -> int:
	return 100 if Upgrades.info(id).rarity == "rare" else 60


# --- Repair dock -----------------------------------------------------------------

func show_repair(player: Player, on_done: Callable) -> void:
	var box := _open("REPAIR DOCK", "Hull %d / %d" % [ceili(player.health), ceili(player.max_health)])
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	var heal_amount := ceilf(player.max_health * 0.3)
	var a := _card("Full service", "Repair %d hull." % heal_amount, "", Color(0.5, 1.0, 0.6), Vector2(260, 150), func() -> void:
		player.heal(heal_amount)
		close()
		on_done.call())
	var b := _card("Armor refit", "+10 max hull and repair 10.", "", Color(0.55, 0.85, 1.0), Vector2(260, 150), func() -> void:
		player.max_health += 10.0
		player.heal(10.0)
		player.refresh_signals()
		close()
		on_done.call())
	row.add_child(a)
	row.add_child(b)
	a.grab_focus.call_deferred()
	_auto = func() -> void:
		if player.health > player.max_health * 0.8:
			player.max_health += 10.0
			player.heal(10.0)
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

func show_end(won: bool, subtitle: String, lines: Array[String], best_line: String, on_restart: Callable) -> void:
	var box := _open("SECTOR CLEARED" if won else "HULL DESTROYED", subtitle)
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
