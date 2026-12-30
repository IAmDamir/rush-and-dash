class_name UiKit
extends RefCounted
## One look for every screen: fonts, colors, labels, buttons, panels and key caps.

const BG := Color(0.03, 0.05, 0.1, 0.94)
const TEXT := Color(0.86, 0.91, 1.0)
const DIM := Color(0.6, 0.68, 0.8)
const LINE := Color(0.45, 0.75, 1.0)
const GOLD := Color(1.0, 0.8, 0.4)
const GOOD := Color(0.55, 1.0, 0.7)
const BAD := Color(1.0, 0.45, 0.35)
## The metal of a card's frame, by Upgrades.tier(). The color of its type is only ever inside it.
const TIERS := {&"common": Color(0.56, 0.64, 0.76), &"rare": Color(1.0, 0.76, 0.28), &"boss": Color(1.0, 0.3, 0.26)}

const FONT: Font = preload("res://fonts/Montserrat-SemiBold.otf")
const TITLE_FONT: Font = preload("res://fonts/Montserrat-ExtraBold.otf")

## Words of the rules, each kind in one color on every card: [pattern, color, bold].
const PERFECT := Color(0.75, 1.0, 1.0)
const DASH := Color(0.45, 0.88, 1.0)
const THRUST := Color(1.0, 0.68, 0.35)
const CHAIN := Color(0.84, 0.65, 1.0)
const HULL := Color(0.5, 1.0, 0.62)
const ENEMY := Color(1.0, 0.52, 0.42)
const KEYWORDS := [
	["perfect(?: dash)?(?: hits?)?", PERFECT, true],
	["energy|refills?|dash(?:es|ed|ing)?", DASH, false],
	["thrust(?:s|ing|ers?)?", THRUST, false],
	["kills?|chain|(?:half|your own) speed|slow(?:s|ed)? time|time slows|slows time", CHAIN, false],
	["crash(?:es|ed)?|thrown|throw|hull|repairs?|stuns?", HULL, false],
	["enemy shots?|shots?|burns|on fire|ablaze|(?:trail of|the) fire", ENEMY, false],
]
const NUMBERS := "(?<![A-Za-z])[+-]?\\d+(?:[./]\\d+)?(?:%|th\\b|rd\\b| pips?\\b| s\\b| m\\b| hull\\b| damage\\b| scrap\\b)?"

static var _numbers: RegEx
static var _words: RegEx


static func theme() -> Theme:
	var t := Theme.new()
	t.default_font = FONT
	t.default_font_size = 16
	return t


## A full-screen root for a CanvasLayer, with the shared theme.
static func root() -> Control:
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.theme = theme()
	return c


static func box(bg: Color, border: Color, border_w: int = 1, radius: int = 8, margin: int = 14) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(margin)
	return s


static func label(text: String, size: int, color: Color = TEXT, centered: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	if size >= 22:
		l.add_theme_font_override("font", TITLE_FONT)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	l.add_theme_constant_override("outline_size", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if centered:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


## Running text that wraps, with every number in `accent`.
static func rich(text: String, size: int, color: Color = TEXT, accent: Color = GOLD, centered: bool = false) -> RichTextLabel:
	var l := RichTextLabel.new()
	l.bbcode_enabled = true
	l.fit_content = true
	l.scroll_active = false
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("normal_font_size", size)
	l.add_theme_color_override("default_color", color)
	l.add_theme_constant_override("line_separation", 2)
	var body := highlight(text, accent)
	l.text = "[center]%s[/center]" % body if centered else body
	return l


## What an upgrade does: its numbers in gold, the words of the rules in their own colors.
static func card_text(text: String, size: int, enabled: bool = true) -> RichTextLabel:
	var l := rich("", size, TEXT if enabled else DIM)
	l.add_theme_font_override("bold_font", TITLE_FONT)
	l.add_theme_font_size_override("bold_font_size", size)
	l.text = keywords(text) if enabled else text
	return l


## One pass over the text, so that no pattern ever sees the tags of another.
static func keywords(text: String) -> String:
	if _words == null:
		var all := "(" + NUMBERS + ")"
		for k: Array in KEYWORDS:
			all += "|\\b(" + str(k[0]) + ")\\b"
		_words = RegEx.create_from_string("(?i)" + all)
	var out := ""
	var at := 0
	for m in _words.search_all(text):
		var color := GOLD
		var is_bold := false
		for i in KEYWORDS.size():
			if m.get_string(i + 2) != "":
				color = KEYWORDS[i][1]
				is_bold = KEYWORDS[i][2]
		var word := "[color=#%s]%s[/color]" % [color.to_html(false), m.get_string()]
		out += text.substr(at, m.get_start() - at) + ("[b]%s[/b]" % word if is_bold else word)
		at = m.get_end()
	return out + text.substr(at)


static func highlight(text: String, accent: Color) -> String:
	if _numbers == null:
		_numbers = RegEx.create_from_string(NUMBERS)
	return _numbers.sub(text, "[color=#%s]$0[/color]" % accent.to_html(false), true)


static func button(text: String, on_press: Callable, accent: Color = LINE, size: int = 18) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	style_button(b, accent, 10)
	for m: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		var s := b.get_theme_stylebox(m) as StyleBoxFlat
		s.content_margin_left = 24
		s.content_margin_right = 24
	b.pressed.connect(func() -> void: Sound.play(&"click"))
	b.pressed.connect(on_press)
	return b


static func style_button(b: Button, accent: Color, margin: int = 14) -> void:
	b.add_theme_stylebox_override("normal", box(Color(0.07, 0.1, 0.18, 0.95), accent * Color(1, 1, 1, 0.5), 2, 8, margin))
	b.add_theme_stylebox_override("hover", box(Color(0.12, 0.17, 0.28, 0.98), accent, 2, 8, margin))
	b.add_theme_stylebox_override("focus", box(Color(0.12, 0.17, 0.28, 0.4), accent, 2, 8, margin))
	b.add_theme_stylebox_override("pressed", box(Color(0.18, 0.24, 0.36, 1.0), accent, 2, 8, margin))
	b.add_theme_stylebox_override("disabled", box(Color(0.05, 0.06, 0.1, 0.8), Color(0.3, 0.3, 0.35, 0.5), 2, 8, margin))
	b.add_theme_color_override("font_color", TEXT)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_focus_color", Color.WHITE)
	b.mouse_entered.connect(func() -> void:
		if not b.disabled:
			Sound.play(&"hover"))


## A card wears the metal of its tier. Anything above common also shines onto the panel behind it.
static func style_card(b: Button, tier: StringName) -> void:
	var metal: Color = TIERS[tier]
	var is_special := tier != &"common"
	var looks := {"normal": [Color(0.06, 0.085, 0.155), 0.85 if is_special else 0.55, 0.2],
		"hover": [Color(0.1, 0.14, 0.24), 1.0, 0.5], "focus": [Color(0.1, 0.14, 0.24, 0.0), 1.0, 0.5],
		"pressed": [Color(0.15, 0.2, 0.31), 1.0, 0.5], "disabled": [Color(0.045, 0.055, 0.09), 0.3, 0.0]}
	for state: String in looks:
		var look: Array = looks[state]
		var s := box(look[0], Color(metal, look[1]), 3 if is_special else 2, 10, 14)
		if is_special and look[2] > 0.0:
			s.shadow_color = Color(metal, look[2] * 0.6)
			s.shadow_size = 12
		if state == "focus":
			s.draw_center = false
		b.add_theme_stylebox_override(state, s)


## A keyboard key or mouse button as a small cap.
static func key(text: String, size: int = 15) -> PanelContainer:
	var p := PanelContainer.new()
	var s := box(Color(0.14, 0.19, 0.3, 0.95), Color(0.75, 0.86, 1.0, 0.7), 1, 5, 4)
	s.border_width_bottom = 3
	s.content_margin_left = 9
	s.content_margin_right = 9
	p.add_theme_stylebox_override("panel", s)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(label(text, size, Color.WHITE, true))
	return p


## "W A S D  move": caps, then what they do.
static func keys(caps: Array, does: String, size: int = 15) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c: String in caps:
		if c == "or":
			row.add_child(label("or", size, DIM))
		else:
			row.add_child(key(c, size))
	if does != "":
		row.add_child(label(" " + does, size, TEXT))
	return row


static func slider(text: String, setting: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var name_l := label(text, 16)
	name_l.custom_minimum_size.x = 120
	row.add_child(name_l)
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.05
	s.value = float(Settings.values[setting])
	s.custom_minimum_size = Vector2(170, 24)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var groove := box(Color(0.16, 0.21, 0.32), Color(0, 0, 0, 0), 0, 3, 3)
	var fill := box(LINE, Color(0, 0, 0, 0), 0, 3, 3)
	s.add_theme_stylebox_override("slider", groove)
	s.add_theme_stylebox_override("grabber_area", fill)
	s.add_theme_stylebox_override("grabber_area_highlight", fill)
	row.add_child(s)
	var share := label("%d%%" % roundi(s.value * 100.0), 16, GOLD)
	share.custom_minimum_size.x = 52
	row.add_child(share)
	s.value_changed.connect(func(v: float) -> void:
		share.text = "%d%%" % roundi(v * 100.0)
		Settings.change(setting, v)
		if setting == "effects":
			Sound.play(&"click")
		elif setting == "shake":
			Game.shake(0.5))
	return row
