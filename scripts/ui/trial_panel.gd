class_name TrialPanel
extends CanvasLayer
## What a trial asks for and how it is going, at the top of the screen. Once the goal has been read,
## only the count and the clock stay, so that nothing hides the fight.

const READING := 4.5
const WIDE := 330.0
const SMALL := 190.0

var info: Dictionary
var unit: String = ""          ## what the count counts, if it is not plain

var _frame: PanelContainer
var _goal_l: Control
var _reading: float = READING

var _count_l: Label
var _time_l: Label
var _bar: ProgressBar
var _flawless_l: Label


func _ready() -> void:
	layer = 5
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", UiKit.box(Color(0.03, 0.05, 0.1, 0.82), Color(UiKit.LINE, 0.5), 1, 8, 14))
	frame.set_anchors_preset(Control.PRESET_CENTER_TOP)
	frame.offset_left = -WIDE
	frame.offset_right = WIDE
	frame.offset_top = 14
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	_frame = frame
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 6)
	frame.add_child(box)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(top)
	var title := UiKit.label(info.name, 24, Color.WHITE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	_count_l = UiKit.label("", 24, UiKit.GOLD)
	top.add_child(_count_l)
	_goal_l = UiKit.rich(info.goal, 16)
	box.add_child(_goal_l)
	var bottom := HBoxContainer.new()
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_theme_constant_override("separation", 12)
	box.add_child(bottom)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.max_value = 1.0
	_bar.step = 0.001
	_bar.custom_minimum_size = Vector2(0, 8)
	_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.add_theme_stylebox_override("background", UiKit.box(Color(1, 1, 1, 0.1), Color.TRANSPARENT, 0, 4, 0))
	_bar.add_theme_stylebox_override("fill", UiKit.box(UiKit.LINE, Color.TRANSPARENT, 0, 4, 0))
	bottom.add_child(_bar)
	_time_l = UiKit.label("", 16)
	_time_l.custom_minimum_size.x = 34
	bottom.add_child(_time_l)
	_flawless_l = UiKit.label("Flawless: " + str(info.flawless), 16, UiKit.GOLD)
	box.add_child(_flawless_l)


func show_state(count: int, need: int, share: float, left: float, is_flawless: bool) -> void:
	_put(_count_l, (unit + " %d / %d" % [mini(count, need), need]).strip_edges())
	_put(_time_l, "%d s" % ceili(left))
	_bar.value = share
	if not is_flawless:
		_put(_flawless_l, "Not flawless any more")
		_flawless_l.modulate = Color(1.0, 1.0, 1.0, 0.45)


func _process(delta: float) -> void:
	if _reading <= 0.0:
		return
	_reading -= delta
	if _reading <= 0.0:
		_goal_l.hide()
		_flawless_l.hide()
		_frame.offset_left = -SMALL
		_frame.offset_right = SMALL
		_frame.offset_bottom = _frame.offset_top


func _put(l: Label, text: String) -> void:
	if l.text != text:
		l.text = text
