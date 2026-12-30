class_name RunScreens
extends CanvasLayer
## Between-stop screens of a run: upgrade pick, shop, repair dock,
## the prize of a trial and the run-end screen. Built in code. The game is paused while one is open.
## Each screen also knows how to choose by itself (auto_pick) for automated playtests.

signal closed
signal ship_picked(id: StringName)

const TEXT := UiKit.TEXT
const DIM := UiKit.DIM
const RARE := UiKit.GOLD
const CARD := Vector2(246, 372)
const EMBLEM := 88.0

var is_open: bool = false
var _root: Control
var _auto: Callable = Callable()
var _restart: Callable = Callable()
var _details: bool = false          ## the cards show their fine print


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("run_screens")


func _unhandled_input(event: InputEvent) -> void:
	if is_open and _restart.is_valid() and event.is_action_pressed("restart"):
		get_viewport().set_input_as_handled()
		_restart.call()
	elif is_open and event is InputEventKey and event.is_pressed() and not event.is_echo() \
			and (event as InputEventKey).physical_keycode == KEY_F and not _faces(true).is_empty():
		get_viewport().set_input_as_handled()
		_flip()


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
	panel.add_theme_stylebox_override("panel", UiKit.box(UiKit.BG, Color(UiKit.LINE, 0.6), 2, 10, 26))
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	panel.add_child(box)
	box.add_child(UiKit.label(title, 34, Color.WHITE, true))
	if subtitle != "":
		box.add_child(UiKit.rich(subtitle, 18, DIM, RARE, true))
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


## A clickable card: title, body text and a footer line. Returns the Button.
func _card(title: String, body: String, footer: String, accent: Color, size: Vector2, on_press: Callable, enabled: bool = true) -> Button:
	var b := Button.new()
	b.custom_minimum_size = size
	b.focus_mode = Control.FOCUS_ALL
	b.disabled = not enabled
	UiKit.style_button(b, accent)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 14
	v.offset_right = -14
	v.offset_top = 12
	v.offset_bottom = -12
	v.add_theme_constant_override("separation", 6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	if title != "":
		v.add_child(UiKit.label(title, 20, accent if enabled else DIM))
	if body != "":
		var text := UiKit.rich(body, 15, TEXT if enabled else DIM, RARE if enabled else DIM)
		text.size_flags_vertical = Control.SIZE_EXPAND_FILL
		v.add_child(text)
	if footer != "":
		v.add_child(UiKit.label(footer, 16, RARE if enabled else DIM))
	b.pressed.connect(func() -> void: Sound.play(&"click"))
	b.pressed.connect(on_press)
	b.mouse_entered.connect(b.grab_focus)
	return b


## An upgrade. Every kind of fact has its own place: range, time, stacks and rarity in the corners,
## what it does in the middle, its numbers below. The fine print and what it changes about this ship
## take the middle's place in the details view.
func _upgrade_card(id: StringName, player: Player, price: String, on_press: Callable, enabled: bool = true) -> Button:
	var inf := Upgrades.info(id)
	var color: Color = Upgrades.TYPE_COLORS[inf.type]
	var tier := Upgrades.tier(id)
	var b := _card("", "", "", color, CARD, on_press, enabled)
	UiKit.style_card(b, tier)
	var v := b.get_child(0) as VBoxContainer
	var under := CardFace.make(id, enabled)
	b.add_child(under)
	b.move_child(under, 0)
	v.add_child(_corners(_corner(&"range", Upgrades.text(id, "range", player.upgrades), TEXT, enabled),
		Emblem.make(id, EMBLEM, enabled), _corner(&"time", Upgrades.text(id, "time", player.upgrades), TEXT, enabled, true)))
	v.add_child(UiKit.label(Upgrades.TYPE_NAMES[inf.type], 13, color if enabled else DIM, true))
	var card_name := Upgrades.name_of(id, int(player.upgrades.get(id, 0)) + 1)
	var name_l := UiKit.label(card_name, 22 if card_name.length() <= 14 else 19, Color.WHITE if enabled else DIM, true)
	name_l.add_theme_font_override("font", UiKit.TITLE_FONT)
	v.add_child(name_l)
	v.add_child(_face(_front(id, player, color, enabled), false))
	v.add_child(_face(_back(id, player, enabled), true))
	if price != "":
		v.add_child(UiKit.label(price, 17, RARE if enabled else DIM, true))
	v.add_child(_corners(_corner(&"stacks", Upgrades.text(id, "stacks", player.upgrades), TEXT, enabled),
		Control.new(), _tier_tag(tier, enabled)))
	return b


## One side of a card's middle: what it does, or its fine print.
func _face(face: VBoxContainer, is_back: bool) -> VBoxContainer:
	face.size_flags_vertical = Control.SIZE_EXPAND_FILL
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.add_theme_constant_override("separation", 8)
	face.add_to_group("card_backs" if is_back else "card_fronts")
	face.visible = is_back == _details
	return face


func _front(id: StringName, player: Player, color: Color, enabled: bool) -> VBoxContainer:
	var face := VBoxContainer.new()
	face.add_child(_paragraph(Upgrades.text(id, "desc", player.upgrades), enabled))
	var stat := Upgrades.text(id, "stat", player.upgrades)
	if stat == "":
		return face
	var label := UiKit.label(stat, 16, color if enabled else DIM, true)
	if not "pip" in stat:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		face.add_child(label)
		return face
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(Icon.make(&"pip", 18.0, UiKit.DASH if enabled else DIM))
	row.add_child(label)
	face.add_child(row)
	return face


func _back(id: StringName, player: Player, enabled: bool) -> VBoxContainer:
	var face := VBoxContainer.new()
	var more := Upgrades.text(id, "more", player.upgrades)
	var change := Upgrades.change(id, player)
	if more != "":
		face.add_child(_paragraph(more, enabled))
	if not change.is_empty():
		face.add_child(UiKit.label(change[0], 14, DIM, true))
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 6)
		row.add_child(UiKit.label(change[1], 16, TEXT if enabled else DIM))
		row.add_child(UiKit.label(">", 16, DIM))
		var is_loss := str(change[2]).to_float() < str(change[1]).to_float()
		row.add_child(UiKit.label(change[2], 16, DIM if not enabled else UiKit.BAD if is_loss else UiKit.GOOD))
		face.add_child(row)
	if face.get_child_count() == 0:
		face.add_child(UiKit.label("No more details", 15, DIM, true))
	return face


func _paragraph(text: String, enabled: bool) -> RichTextLabel:
	var l := UiKit.card_text(text, 16, enabled)
	l.text = "[center]%s[/center]" % l.text
	return l


## A small icon and a short fact, or nothing at all.
func _corner(icon: StringName, text: String, color: Color, enabled: bool, is_right: bool = false) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 4)
	if text == "":
		return row
	row.add_child(Icon.make(icon, 15.0, color if enabled else DIM))
	row.add_child(UiKit.label(text, 14, color if enabled else DIM))
	row.alignment = BoxContainer.ALIGNMENT_END if is_right else BoxContainer.ALIGNMENT_BEGIN
	return row


## The tier by name. Common ones are only outlined, the others are solid metal.
func _tier_tag(tier: StringName, enabled: bool) -> HBoxContainer:
	var metal: Color = UiKit.TIERS[tier] if enabled else Icon.dull(UiKit.TIERS[tier])
	var is_solid := tier != &"common"
	var plate := PanelContainer.new()
	var s := UiKit.box(metal if is_solid else Color(metal, 0.0), Color(metal, 1.0 if is_solid else 0.6), 1, 4, 1)
	s.content_margin_left = 8
	s.content_margin_right = 8
	plate.add_theme_stylebox_override("panel", s)
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var text := UiKit.label(str(tier).to_upper(), 12, Icon.INK if is_solid else metal)
	text.add_theme_font_override("font", UiKit.TITLE_FONT)
	text.add_theme_constant_override("outline_size", 0)
	plate.add_child(text)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_child(plate)
	return row


## Two corners of a card with something between them, which stays in the middle of the card.
func _corners(left: Control, middle: Control, right: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 0)
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: Control in [left, right]:
		side.custom_minimum_size.x = (CARD.x - 28.0 - middle.custom_minimum_size.x) * 0.5
		side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		side.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(left)
	row.add_child(middle)
	row.add_child(right)
	return row


func _faces(backs: bool) -> Array[Node]:
	return get_tree().get_nodes_in_group("card_backs" if backs else "card_fronts") if is_inside_tree() else []


## Turns all cards over, and back.
func _flip() -> void:
	_details = not _details
	Sound.play(&"click")
	for is_back: bool in [false, true]:
		for face in _faces(is_back):
			(face as Control).visible = is_back == _details


## The buttons under a row of cards: the fine print, then the screen's own.
func _buttons(own: Array[Button]) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	var details := UiKit.button("Details  (F)", _flip, DIM, 16)
	row.add_child(details)
	for b in own:
		row.add_child(b)
	return row


## Every upgrade owned, as small named chips. Pointing at one says what it does.
func _build_chips(player: Player) -> HFlowContainer:
	var build := HFlowContainer.new()
	build.alignment = FlowContainer.ALIGNMENT_CENTER
	build.custom_minimum_size.x = 860
	build.add_theme_constant_override("h_separation", 8)
	build.add_theme_constant_override("v_separation", 8)
	for t: int in Upgrades.TYPES:
		for id: StringName in player.upgrades:
			if Upgrades.type_of(id) != t:
				continue
			build.add_child(UpgradeChip.make(id, player.upgrades))
	return build


func _centered(c: Control) -> CenterContainer:
	var center := CenterContainer.new()
	center.add_child(c)
	return center


# --- Ships ------------------------------------------------------------------------

## Before a run. `current`: the ship flown last.
func show_ships(ships: Array[StringName], current: StringName) -> void:
	var box := _open("CHOOSE YOUR SHIP")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	for id in ships:
		var b := _ship_card(id, _pick_ship.bind(id))
		row.add_child(b)
		if id == current:
			b.grab_focus.call_deferred()
	_auto = _pick_ship.bind(current)


func _pick_ship(id: StringName) -> void:
	close()
	ship_picked.emit(id)


func show_unlock(id: StringName) -> void:
	Sound.play(&"win")
	var box := _open("NEW SHIP UNLOCKED", "You can fly it from your next run on")
	var b := _ship_card(id, close)
	box.add_child(_centered(b))
	box.add_child(_centered(UiKit.button("Continue", close, UiKit.GOOD, 18)))
	b.grab_focus.call_deferred()
	_auto = close


func _ship_card(id: StringName, on_press: Callable) -> Button:
	var inf := Hangar.info(id)
	var b := _card("", "", "", inf.color, Vector2(262, 410), on_press)
	var v := b.get_child(0) as VBoxContainer
	v.add_child(ShipPreview.make(id, Vector2(230, 140)))
	var name_l := UiKit.label(str(inf.name), 24, Color.WHITE, true)
	name_l.add_theme_font_override("font", UiKit.TITLE_FONT)
	v.add_child(name_l)
	v.add_child(UiKit.label("%d hull" % int(inf.hull), 17, UiKit.HULL, true))
	v.add_child(_paragraph(inf.desc, true))
	if inf.card == &"":
		return b
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	row.add_child(Emblem.make(inf.card, 34.0))
	row.add_child(UiKit.label(Upgrades.name_of(inf.card, 1), 17, Upgrades.TYPE_COLORS[Upgrades.type_of(inf.card)]))
	v.add_child(row)
	v.add_child(_paragraph(Upgrades.text(inf.card, "desc", {}), true))
	return b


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
	top.add_child(UiKit.label("DASH THROUGH THE ORB TO START" if state.stop < 0 else "DASH THROUGH AN ORB TO CHOOSE", 20, Color.WHITE, true))
	var sector := Encounters.sector_of(state.stop + 1)
	var place := Sectors.info(sector)
	top.add_child(UiKit.label("SECTOR %d / %d  ·  %s" % [sector + 1, Encounters.SECTORS, place.name], 16, place.color, true))
	top.add_child(_route_track(state))
	var bottom := PanelContainer.new()
	bottom.add_theme_stylebox_override("panel", UiKit.box(Color(0.03, 0.05, 0.1, 0.72), Color(0.45, 0.75, 1.0, 0.35), 1, 8, 12))
	bottom.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bottom.offset_left = -430
	bottom.offset_right = 430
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
	var reward: int = offer.reward
	var trophy := Encounters.trophy(offer.kind)
	if reward >= 0:
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 14)
		row.add_child(TypeBadge.make(reward, 24.0))
		row.add_child(UiKit.label("%s CARD" % Upgrades.TYPE_NAMES[reward], 22, Upgrades.TYPE_COLORS[reward]))
		_choice_info.add_child(row)
		_choice_info.add_child(UiKit.label(_sentence(Upgrades.TYPE_PILLARS[reward]), 16, TEXT, true))
		if offer.elite:
			_choice_info.add_child(UiKit.label("Rare cards are more likely", 15, RARE, true))
	elif offer.has("trial"):
		var id: StringName = offer.prize
		_choice_info.add_child(UiKit.label(str(Trials.ALL[offer.trial].name), 22, inf.color, true))
		_choice_info.add_child(UiKit.rich(Trials.ALL[offer.trial].goal, 16, TEXT, RARE, true))
		_choice_info.add_child(_prize_row(id, "Pass", player))
		_choice_info.add_child(UiKit.label("Flawless, %s:  %s" % [Trials.ALL[offer.trial].flawless, Trials.flawless_prize(id, player.upgrades)], 15, RARE, true))
	elif trophy != &"":
		if player.has_upgrade(trophy) > 0:
			_choice_info.add_child(UiKit.label("%s:  2 RARE CARDS" % inf.name, 20, RARE, true))
			_choice_info.add_child(UiKit.label("Your ship also grows: +%d max hull" % int(Arena.BOSS_HULL), 16, TEXT, true))
		else:
			_choice_info.add_child(_prize_row(trophy, "The boss leaves behind", player))
			_choice_info.add_child(UiKit.label("Also a rare card to pick, and +%d max hull" % int(Arena.BOSS_HULL), 16, RARE, true))
		_choice_info.add_child(UiKit.label("Perfect hits on an open boss count as kills. Fire, blasts, crashes and thrown wrecks strain it until it buckles.", 15, DIM, true))
	elif Encounters.is_fight(offer.kind):
		_choice_info.add_child(UiKit.label("YOUR FIRST CARD", 22, Color.WHITE, true))
		_choice_info.add_child(UiKit.label("Win the fight, then pick one of three cards. Each is from another path.", 16, TEXT, true))
	else:
		_choice_info.add_child(UiKit.label(str(inf.name), 22, inf.color, true))
		_choice_info.add_child(UiKit.rich(inf.desc, 16, TEXT, RARE, true))


## What a trial or a boss pays out: the card by name and what it does.
func _prize_row(id: StringName, how: String, player: Player) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	row.add_child(UiKit.label(how + ":", 16, DIM))
	row.add_child(Emblem.make(id, 36.0))
	row.add_child(UiKit.label(Upgrades.name_of(id, int(player.upgrades.get(id, 0)) + 1), 17, Upgrades.TYPE_COLORS[Upgrades.type_of(id)]))
	column.add_child(row)
	column.add_child(UiKit.rich(Upgrades.text(id, "desc", player.upgrades), 15, DIM, RARE, true))
	return column


static func _sentence(text: String) -> String:
	return text.left(1).to_upper() + text.substr(1)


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


## The sector so far as a strip: finished stops by name, the next one highlighted, boss last.
func _route_track(state: RunState) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	var first := Encounters.sector_of(state.stop + 1) * Encounters.STOPS
	var skipped := state.stop + 1 - state.history.size()   # only when a test starts further along
	for k in Encounters.STOPS:
		var i := first + k
		var next := i == state.stop + 1
		var past := i <= state.stop
		var text := "?"
		var col := Color(0.4, 0.46, 0.58)
		if k == Encounters.STOPS - 1:
			text = "BOSS"
			col = Encounters.INFO[Encounters.Kind.BOSS].color
		elif past:
			text = "DONE"
			if i >= skipped:
				var was: Dictionary = state.history[i - skipped]
				var is_path: bool = was.reward >= 0
				if is_path or not Encounters.is_fight(was.kind):   # the first fight has neither
					text = Upgrades.TYPE_NAMES[was.reward] if is_path else str(Encounters.INFO[was.kind].name).get_slice(" ", 0)
					col = Upgrades.TYPE_COLORS[was.reward] if is_path else Encounters.INFO[was.kind].color
		elif next:
			text = "NEXT"
			col = Color.WHITE
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", UiKit.box(Color(0.12, 0.17, 0.28) if next else Color(0.05, 0.07, 0.12), col * Color(1, 1, 1, 1.0 if next else 0.45), 2 if next else 1, 5, 6))
		p.custom_minimum_size = Vector2(70, 0)
		p.add_child(UiKit.label(text, 12, col, true))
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
			Sound.play(&"upgrade")
			Upgrades.apply(player, id)
			close()
			on_done.call(id))
		row.add_child(b)
		if first == null:
			first = b
	box.add_child(_build_chips(player))
	box.add_child(_buttons([UiKit.button("Skip  (+%d scrap)" % skip_scrap, func() -> void:
		close()
		on_done.call(&""), DIM, 16)]))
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

## `is_patched`: the one hull patch of this visit is sold.
func show_shop(state: RunState, player: Player, offers: Array[StringName], on_done: Callable, is_patched: bool = false) -> void:
	var box := _open("SALVAGE TRADER", "You have %d scrap" % state.scrap)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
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
			Sound.play(&"upgrade")
			Upgrades.apply(player, id)
			show_shop(state, player, offers.filter(func(o: StringName) -> bool: return o != id), on_done, is_patched))
		row.add_child(b)
	var repair_cost := 30
	var can_repair := not is_patched and state.scrap >= repair_cost and player.hull.health < player.hull.max_health
	var patched := minf(player.hull.health + 20.0, player.hull.max_health)
	var rb := _card("Hull patch", "Sold out." if is_patched else "Repair 20 hull, once a visit.\n\nHull %d > %d" % [ceili(player.hull.health), ceili(patched)], "" if is_patched else "%d scrap" % repair_cost, UiKit.GOOD, Vector2(140, CARD.y), func() -> void:
		state.scrap -= repair_cost
		Sound.play(&"heal")
		player.hull.heal(20.0)
		show_shop(state, player, offers, on_done, true), can_repair)
	row.add_child(rb)
	box.add_child(_build_chips(player))
	var leave := UiKit.button("Leave", func() -> void:
		close()
		on_done.call())
	box.add_child(_buttons([leave]))
	leave.grab_focus.call_deferred()
	_auto = func() -> void:
		for id in offers:
			if state.scrap >= price_of(id):
				state.scrap -= price_of(id)
				Upgrades.apply(player, id)
				break
		if state.scrap >= repair_cost and player.hull.health < player.hull.max_health * 0.7:
			state.scrap -= repair_cost
			player.hull.heal(20.0)
		close()
		on_done.call()


static func price_of(id: StringName) -> int:
	var price := 100 if Upgrades.info(id).rarity == "rare" else 60
	# Later sectors pay more scrap, so traders there ask for more.
	return roundi(price * (1.0 + 0.25 * (Game.run.sector() if Game.run != null else 0)))


# --- Repair dock -----------------------------------------------------------------

const DOCK_REPAIR := 0.6
const DOCK_GROWTH := 15.0
const DOCK_CARDS := 4          ## most cards a dock offers to raise

func show_repair(player: Player, rng: RandomNumberGenerator, on_done: Callable) -> void:
	var cards := Upgrades.raisable(player.upgrades)
	while cards.size() > DOCK_CARDS:
		cards.remove_at(rng.randi() % cards.size())
	_show_dock(player, cards, on_done)


func _show_dock(player: Player, cards: Array[StringName], on_done: Callable) -> void:
	var hull := player.hull
	var box := _open("REPAIR DOCK", "Hull %d / %d. Pick one." % [ceili(hull.health), ceili(hull.max_health)])
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	var size := Vector2(250, 160)
	var heal_amount := ceilf(hull.max_health * DOCK_REPAIR)
	var healed := minf(hull.health + heal_amount, hull.max_health)
	var leave := func() -> void:
		close()
		on_done.call()
	var a := _card("Full service", "Repair %d hull, %d%% of your max.\n\nHull %d > %d" % [heal_amount, roundi(DOCK_REPAIR * 100.0), ceili(hull.health), ceili(healed)], "", UiKit.GOOD, size, func() -> void:
		Sound.play(&"heal")
		hull.heal(heal_amount)
		leave.call())
	var b := _card("Armor refit", "+%d max hull and repair %d.\n\nMax hull %d > %d" % [DOCK_GROWTH, DOCK_GROWTH, ceili(hull.max_health), ceili(hull.max_health + DOCK_GROWTH)], "", UiKit.LINE, size, func() -> void:
		Sound.play(&"upgrade")
		hull.grow(DOCK_GROWTH)
		leave.call())
	var c := _card("Overhaul", "Raise a card you own to level II." if not cards.is_empty() else "Raise a card you own to level II.\n\nNone of yours has one.", "", RARE, size, func() -> void:
		_show_overhaul(player, cards, on_done), not cards.is_empty())
	for card: Button in [a, b, c]:
		row.add_child(card)
	a.grab_focus.call_deferred()
	_auto = func() -> void:
		if hull.health < hull.max_health * 0.65:
			hull.heal(heal_amount)
		elif not cards.is_empty():
			Upgrades.apply(player, cards[0])
		else:
			hull.grow(DOCK_GROWTH)
		leave.call()


## The dock's third choice: which card to raise.
func _show_overhaul(player: Player, cards: Array[StringName], on_done: Callable) -> void:
	var box := _open("OVERHAUL", "Raise one card to level II")
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	for id in cards:
		row.add_child(_upgrade_card(id, player, "", func() -> void:
			Sound.play(&"upgrade")
			Upgrades.apply(player, id)
			close()
			on_done.call()))
	var back := UiKit.button("Back", func() -> void: _show_dock(player, cards, on_done))
	box.add_child(_buttons([back]))
	(row.get_child(0) as Button).grab_focus.call_deferred()


# --- The prize of a trial or a boss ----------------------------------------------------------

func show_prize(title: String, id: StringName, player: Player, on_done: Callable, also: String = "") -> void:
	var box := _open(title, "Your prize" if also == "" else also)
	var take := func() -> void:
		Sound.play(&"upgrade")
		Upgrades.apply(player, id)
		close()
		on_done.call()
	var card := _upgrade_card(id, player, "", take)
	box.add_child(_centered(card))
	box.add_child(_build_chips(player))
	box.add_child(_buttons([UiKit.button("Install", take)]))
	card.grab_focus.call_deferred()
	_auto = take


# --- Run end ---------------------------------------------------------------------

## stats: [[value, name], ...] shown as a row of numbers.
func show_end(won: bool, subtitle: String, stats: Array, player: Player, best_line: String, on_restart: Callable) -> void:
	var box := _open("RUN COMPLETE" if won else "HULL DESTROYED", subtitle)
	(box.get_child(0) as Label).add_theme_color_override("font_color", UiKit.GOOD if won else UiKit.BAD)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 34)
	for s: Array in stats:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		col.add_child(UiKit.label(str(s[0]), 30, Color.WHITE, true))
		col.add_child(UiKit.label(str(s[1]), 14, DIM, true))
		row.add_child(col)
	box.add_child(row)
	var build := _build_chips(player)
	if build.get_child_count() > 0:
		box.add_child(build)
	if best_line != "":
		box.add_child(UiKit.rich(best_line, 16, DIM, RARE, true))
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 14)
	var again := UiKit.button("Fly again  (R)", on_restart, UiKit.GOOD, 20)
	buttons.add_child(again)
	buttons.add_child(UiKit.button("Main menu", Game.to_title, DIM, 20))
	box.add_child(buttons)
	again.grab_focus.call_deferred()
	_auto = on_restart
	_restart = on_restart
