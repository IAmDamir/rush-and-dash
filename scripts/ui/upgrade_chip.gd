class_name UpgradeChip
extends PanelContainer
## An owned upgrade as a small chip. Pointing at it opens a note with everything it does.

const NOTE_WIDTH := 320.0
const GAP := 8.0

var id: StringName
var owned: Dictionary
var _note: PanelContainer = null


static func make(what: StringName, upgrades: Dictionary) -> UpgradeChip:
	var chip := UpgradeChip.new()
	chip.id = what
	chip.owned = upgrades
	return chip


func _ready() -> void:
	_paint(false)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 7)
	row.add_child(Emblem.make(id, 27.0))
	row.add_child(UiKit.label(Upgrades.name_of(id, int(owned[id])), 15, _color()))
	add_child(row)
	mouse_entered.connect(_open)
	mouse_exited.connect(_close)


func _color() -> Color:
	return Upgrades.TYPE_COLORS[Upgrades.type_of(id)]


## Its frame shows the tier, like the frame of its card.
func _metal() -> Color:
	return UiKit.TIERS[Upgrades.tier(id)]


func _paint(is_lit: bool) -> void:
	var s := UiKit.box(Color(0.12, 0.17, 0.28) if is_lit else Color(0.07, 0.1, 0.18), Color(_metal(), 1.0 if is_lit else 0.6), 1, 6, 3)
	s.content_margin_left = 5
	s.content_margin_right = 9
	add_theme_stylebox_override("panel", s)


func _open() -> void:
	_close()
	_paint(true)
	_note = PanelContainer.new()
	_note.top_level = true
	_note.z_index = 10
	_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_note.add_theme_stylebox_override("panel", UiKit.box(Color(0.04, 0.06, 0.12, 0.98), _metal(), 2, 8, 14))
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.custom_minimum_size.x = NOTE_WIDTH
	box.add_theme_constant_override("separation", 6)
	box.add_child(UiKit.label(Upgrades.name_of(id, int(owned[id])), 18, Color.WHITE))
	var text := UiKit.card_text(Upgrades.describe_owned(id, owned), 15)
	text.custom_minimum_size.x = NOTE_WIDTH   # so that it knows its height at once
	box.add_child(text)
	_note.add_child(box)
	_note.modulate.a = 0.0   # until it knows its size
	add_child(_note)
	await get_tree().process_frame
	_place()


## Above the chip, or below it where there is no room, and never off the screen.
func _place() -> void:
	if _note == null:
		return
	_note.reset_size()
	var view := get_viewport_rect().size
	var tall := _note.size.y
	var at := Vector2(global_position.x + (size.x - _note.size.x) * 0.5, global_position.y - tall - GAP)
	if at.y < GAP:
		at.y = global_position.y + size.y + GAP
	at.x = clampf(at.x, GAP, maxf(view.x - _note.size.x - GAP, GAP))
	_note.global_position = at
	_note.modulate.a = 1.0


func _close() -> void:
	_paint(false)
	if _note != null:
		_note.queue_free()
		_note = null
