class_name DebugMenu
extends CanvasLayer
## F1, in debug builds only: picks what is certain to appear (see DebugPicks), for playtests by hand.
## The arena adds it. While something is picked, or the run was changed, the screen says DEBUG.

const KEY := KEY_F1
const PAGES := ["Cards", "Enemies", "Hazards", "Stages"]
const SHIP_NAMES := {"drone": "Swarmer", "gunboat": "Gunboat", "mines": "Mine layer", "tether": "Tether ship",
	"frigate": "Shield frigate", "cruiser": "Heavy cruiser"}
const HAZARD_TEXT := {&"rock": ["Rock", "At least 4 of them in every wave."],
	&"hot_rock": ["Hot rock", "Hits like a rock and sets ships on fire."],
	&"storm_buoy": ["Storm Buoy", "Its lightning stuns ships."],
	&"wild_orb": ["Wild Orb", "Ricochets off ships, rocks and the edge. Never two at once."],
	&"elastic_knot": ["Elastic Knot", "Flings ships, which bounce off each other and the edge."]}
const CONTENT := Vector2(1090, 420)

static var _page: int = 0              ## the page last open, kept from run to run

var player: Player
var can_open: Callable = func() -> bool: return true

var _root: Control
var _body: VBoxContainer
var _tabs: HBoxContainer
var _summary: Label
var _says: Label
var _mark: Label
var _scroll: ScrollContainer
var _was_paused: bool = false
var _sector: int = 1
var _stop: int = 1
var _what: String = ""


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	_mark = UiKit.label("", 15, UiKit.BAD)
	_mark.position = Vector2(16, 12)
	add_child(_mark)


func _process(_delta: float) -> void:
	if DebugPicks.has_picks() or DebugPicks.is_run_unsaved:
		_mark.text = "DEBUG"
	else:
		_mark.text = "F1: debug menu" if Game.mode == &"title" else ""
	_mark.modulate.a = 0.5 if _mark.text != "DEBUG" else 1.0


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.physical_keycode == KEY:
		get_viewport().set_input_as_handled()
		if key.pressed and not key.echo:
			if is_instance_valid(_root):
				close()
			elif can_open.call():
				open()
		return
	if not is_instance_valid(_root):
		return
	# Nothing below may react while this is open, for example the pause menu.
	var pad := event as InputEventJoypadButton
	if key != null and not key.physical_keycode in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_ENTER, KEY_SPACE]:
		get_viewport().set_input_as_handled()
		if key.pressed and key.physical_keycode == KEY_ESCAPE:
			close()
	elif pad != null and pad.button_index in [JOY_BUTTON_BACK, JOY_BUTTON_START]:
		get_viewport().set_input_as_handled()


func open() -> void:
	_was_paused = get_tree().paused
	get_tree().paused = true
	if not DebugPicks.stage.is_empty():
		_sector = DebugPicks.stage.sector
		_stop = DebugPicks.stage.stop
		_what = DebugPicks.stage.what
	elif Game.run != null:
		_sector = Game.run.sector() + 1
		_stop = Encounters.local_stop(maxi(Game.run.stop, 0)) + 1
	_build()
	_show_page()


func close() -> void:
	_root.queue_free()
	_root = null
	get_tree().paused = _was_paused


# --- The frame --------------------------------------------------------------------------

func _build() -> void:
	_root = UiKit.root()
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var shade := ColorRect.new()
	shade.color = Color(0.0, 0.0, 0.05, 0.75)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.box(UiKit.BG, Color(UiKit.BAD, 0.6), 2, 10, 20))
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)

	var head := _row(10)
	box.add_child(head)
	var title := UiKit.label("DEBUG", 28, UiKit.BAD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(_button("Test what's new", _test_whats_new, UiKit.GOLD))
	head.add_child(_button("Reset", _reset, UiKit.BAD))
	head.add_child(_button("Start a new run", Game.start.bind(&"run"), UiKit.GOOD))
	head.add_child(_button("Close  (F1)", close, UiKit.DIM))
	_tabs = _row(8)
	box.add_child(_tabs)
	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size = CONTENT
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(_scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 6)
	_scroll.add_child(_body)
	_says = UiKit.label("", 15, UiKit.GOLD)
	box.add_child(_says)
	_summary = UiKit.label("", 14, UiKit.DIM)
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_summary.custom_minimum_size = Vector2(CONTENT.x, 40)
	box.add_child(_summary)


## Draws the open page again, after every click.
func _show_page() -> void:
	for old in _tabs.get_children() + _body.get_children():
		old.get_parent().remove_child(old)
		old.queue_free()
	for i in PAGES.size():
		_tabs.add_child(_choice(PAGES[i], i == _page, func() -> void:
			_page = i
			_scroll.scroll_vertical = 0
			_says.text = ""
			_show_page()))
	[_show_cards, _show_enemies, _show_hazards, _show_stages][_page].call()
	_summary.text = _in_words()


func _in_words() -> String:
	var parts: Array[String] = []
	if not DebugPicks.owned.is_empty():
		parts.append("Own: " + ", ".join(DebugPicks.owned.keys().map(func(id: StringName) -> String: return Upgrades.name_of(id, DebugPicks.owned[id]))))
	if not DebugPicks.offers.is_empty():
		parts.append("Offered first: " + ", ".join(DebugPicks.offers.map(func(id: StringName) -> String: return Upgrades.info(id).name)))
	if not DebugPicks.ships.is_empty():
		parts.append("Every wave: " + ", ".join(DebugPicks.ships.map(_ship_in_words)))
	if not DebugPicks.hazards.is_empty():
		parts.append("Hazards: " + ", ".join(DebugPicks.hazards.map(func(id: StringName) -> String: return HAZARD_TEXT[id][0])))
	if not DebugPicks.stage.is_empty():
		var s := DebugPicks.stage
		parts.append("Runs start at sector %d, stop %d%s" % [s.sector, s.stop, "" if s.what == "" else " (%s)" % _stage_name(s.what)])
	if not parts.is_empty():
		return "  ·  ".join(parts)
	return "Nothing picked. This run is still not saved, the next one is." if DebugPicks.is_run_unsaved else "Nothing picked: normal luck."


func _ship_in_words(pick: String) -> String:
	var ship: String = SHIP_NAMES[pick.get_slice(":", 0)]
	return "%s (%s)" % [ship, pick.get_slice(":", 1)] if ":" in pick else ship


func _test_whats_new() -> void:
	DebugPicks.test_whats_new()
	_says.text = "Every wave brings the four new hazards, and card choices show the new cards first."
	_show_page()


func _reset() -> void:
	DebugPicks.reset()
	_what = ""
	_says.text = "Back to normal luck." + (" Cards your ship has stay until this run ends." if Game.run != null else "")
	_show_page()


# --- Pages ------------------------------------------------------------------------------

func _show_cards() -> void:
	_note("Own: on your ship now, and in every new run. Offer: the next card choices show it first, three at a time.")
	var ids: Array[StringName] = DebugPicks.NEW_CARDS.duplicate()
	for t: int in Upgrades.TYPES:
		for id: StringName in Upgrades.CATALOGUE:
			if Upgrades.type_of(id) == t and not id in ids:
				ids.append(id)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 28)
	grid.add_theme_constant_override("v_separation", 4)
	_body.add_child(grid)
	for id in ids:
		grid.add_child(_card_row(id))


func _card_row(id: StringName) -> Control:
	var row := _row(6)
	row.custom_minimum_size.x = 520
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	row.tooltip_text = Upgrades.describe_owned(id, {id: 1})
	row.add_child(Emblem.make(id, 34.0))
	var name_l := UiKit.label(Upgrades.info(id).name, 15, Upgrades.TYPE_COLORS[Upgrades.type_of(id)])
	name_l.custom_minimum_size.x = 158
	row.add_child(name_l)
	var is_new := UiKit.label("NEW" if id in DebugPicks.NEW_CARDS else "", 12, UiKit.GOLD)
	is_new.custom_minimum_size.x = 34
	row.add_child(is_new)
	var level := int(DebugPicks.owned.get(id, 0))
	for l in range(1, int(Upgrades.info(id).max) + 1):
		row.add_child(_choice("Own" if l == 1 else "Own II", level == l, _own.bind(id, 0 if level == l else l)))
	row.add_child(_choice("Offer", id in DebugPicks.offers, _offer.bind(id)))
	return row


func _own(id: StringName, level: int) -> void:
	var title: String = Upgrades.info(id).name
	var has: Dictionary = DebugPicks.owned.duplicate()
	if Game.run != null and level > 0:
		has.merge(player.upgrades, true)
	var rival := DebugPicks.blocked_by(id, has) if level > 0 else &""
	if rival != &"":
		_says.text = "%s and %s exclude each other. Take %s off first, then start a new run." % [title, Upgrades.info(rival).name, Upgrades.info(rival).name]
		_show_page()
		return
	DebugPicks.own(id, level)
	_says.text = "%s is on your ship in every new run." % title
	if Game.run != null and not player.is_dead:
		DebugPicks.give(player)
		if int(player.upgrades.get(id, 0)) > level:
			_says.text = "%s stays as it is until this run ends." % title
		else:
			_says.text = "%s is on your ship now, and in every new run." % title
	elif level == 0:
		_says.text = "%s is off." % title
	_show_page()


func _offer(id: StringName) -> void:
	DebugPicks.toggle(DebugPicks.offers, id)
	_says.text = ""
	if id in DebugPicks.offers:
		var has: Dictionary = DebugPicks.owned.duplicate()
		if Game.run != null:
			has.merge(player.upgrades, true)
		var rival := Upgrades.excluded_by(id, has)
		if rival != &"":
			_says.text = "%s is not offered while you have %s: they exclude each other." % [Upgrades.info(id).name, Upgrades.info(rival).name]
		elif int(has.get(id, 0)) >= int(Upgrades.info(id).max):
			_says.text = "%s is not offered: your ship has all of it." % Upgrades.info(id).name
	_show_page()


func _show_enemies() -> void:
	_note("Picked ships come in every wave of a fight, from the next fight on. Boss fights and trials bring their own ships.")
	for ship: String in SHIP_NAMES:
		var row := _row(8)
		var name_l := UiKit.label(SHIP_NAMES[ship], 17)
		name_l.custom_minimum_size.x = 190
		row.add_child(name_l)
		row.add_child(_choice("Any", ship in DebugPicks.ships, _pick.bind(DebugPicks.ships, ship)))
		for veteran: StringName in DebugPicks.VETERANS[ship]:
			var pick := "%s:%s" % [ship, veteran]
			row.add_child(_choice(String(veteran).capitalize(), pick in DebugPicks.ships, _pick.bind(DebugPicks.ships, pick)))
		_body.add_child(row)
	_note("Swarmers are never veterans, and big ships are too slow to jink.")


func _show_hazards() -> void:
	_note("Picked hazards come with every wave of a fight, in any sector. New ones come from the next wave on, rocks from the next fight on.")
	for id in DebugPicks.HAZARDS:
		var row := _row(14)
		var b := _choice(HAZARD_TEXT[id][0], id in DebugPicks.hazards, _pick.bind(DebugPicks.hazards, id))
		b.custom_minimum_size.x = 170
		row.add_child(b)
		row.add_child(UiKit.label(HAZARD_TEXT[id][1], 15, UiKit.DIM))
		_body.add_child(row)


func _pick(list: Array, what: Variant) -> void:
	DebugPicks.toggle(list, what)
	_says.text = ""
	_show_page()


func _show_stages() -> void:
	_note("A jump starts a new run there, with the cards you own on the Cards page. Later runs start there too, until you reset.")
	var sectors := _line("Sector")
	for i in Encounters.SECTORS:
		sectors.add_child(_choice("%d  %s" % [i + 1, str(Sectors.info(i).name).capitalize()], _sector == i + 1, _set_stage.bind(i + 1, _stop, _what)))
	var stops := _line("Stop")
	for i in Encounters.STOPS:
		stops.add_child(_choice("Boss" if i == Encounters.STOPS - 1 else str(i + 1), _stop == i + 1, _set_stage.bind(_sector, i + 1, _what)))
	var open := _line("Begin with")
	open.add_child(_choice("The choice of orbs", _what == "", _set_stage.bind(_sector, _stop, "")))
	for kind: int in [Encounters.Kind.SHOP, Encounters.Kind.REPAIR]:
		open.add_child(_stage_choice(Encounters.Kind.keys()[kind]))
	var fights := _line("Fight")
	for kind: int in Encounters.FIGHTS:
		fights.add_child(_stage_choice(Encounters.Kind.keys()[kind]))
	var trials := _line("Trial")
	for id: StringName in Trials.ALL:
		trials.add_child(_stage_choice(id))
	var bosses := _line("Boss")
	for pool: Array in Encounters.BOSSES:
		for kind: int in pool:
			bosses.add_child(_stage_choice(Encounters.Kind.keys()[kind]))
	var go := _button("Go to sector %d, stop %d%s" % [_sector, _stop, "" if _what == "" else ": " + _stage_name(_what)], _go, UiKit.GOOD)
	go.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_body.add_child(go)


func _stage_choice(what: String) -> Button:
	return _choice(_stage_name(what), _what == what, _set_stage.bind(_sector, _stop, what))


func _stage_name(what: String) -> String:
	var id := StringName(what)
	return str(Trials.ALL[id].name if Trials.ALL.has(id) else Encounters.INFO[Encounters.Kind[what]].name).capitalize()


## Only what fits together can be marked: a boss has its own sector, and nothing else is a last stop.
func _set_stage(sector: int, stop: int, what: String) -> void:
	_says.text = ""
	var kind := Encounters.Kind.keys().find(what)
	var is_boss := kind >= 0 and Encounters.is_boss(kind)
	if is_boss and what == _what and not (stop == Encounters.STOPS and kind in Encounters.BOSSES[sector - 1]):
		what = ""   # another sector or stop was picked after the boss
	elif is_boss:
		stop = Encounters.STOPS
		for i in Encounters.SECTORS:
			if kind in Encounters.BOSSES[i]:
				sector = i + 1
	elif what != "" and stop == Encounters.STOPS:
		if what == _what:
			what = ""
		else:
			stop -= 1
			_says.text = "The last stop of a sector is always a boss, so this comes one stop earlier."
	_sector = sector
	_stop = stop
	_what = what
	_show_page()


func _go() -> void:
	DebugPicks.set_stage(_sector, _stop, _what)
	Game.start(&"run")


# --- Parts ------------------------------------------------------------------------------

func _row(gap: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", gap)
	return row


func _line(title: String) -> HBoxContainer:
	var row := _row(8)
	var l := UiKit.label(title, 16, UiKit.DIM)
	l.custom_minimum_size.x = 100
	row.add_child(l)
	_body.add_child(row)
	return row


func _note(text: String) -> void:
	_body.add_child(UiKit.label(text, 14, UiKit.DIM))


func _button(text: String, on_press: Callable, accent: Color) -> Button:
	return _tight(UiKit.button(text, on_press, accent, 16), 14, 6)


## A button that stays lit while its pick is on.
func _choice(text: String, is_on: bool, on_press: Callable) -> Button:
	var b := _tight(UiKit.button(text, on_press, UiKit.GOOD if is_on else UiKit.DIM, 14), 11, 5)
	if is_on:
		(b.get_theme_stylebox("normal") as StyleBoxFlat).bg_color = Color(0.1, 0.34, 0.2)
		b.add_theme_color_override("font_color", Color.WHITE)
	return b


func _tight(b: Button, side: int, top: int) -> Button:
	for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		var s := b.get_theme_stylebox(state) as StyleBoxFlat
		s.content_margin_left = side
		s.content_margin_right = side
		s.content_margin_top = top
		s.content_margin_bottom = top
	return b
