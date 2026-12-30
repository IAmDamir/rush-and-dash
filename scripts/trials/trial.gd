class_name Trial
extends Node3D
## One trial while it is played: the clock, the count and the end. The kinds of trials fill in what
## has to be done. Nothing takes hull in a trial: a hit costs something else, see _was_hit().

signal finished(passed: bool, flawless: bool)

const LEAD_IN := 1.4           ## seconds to read the goal
const TALLY_TIME := 1.1

var id: StringName
var arena: Arena
var player: Player
var sector: int = 0
var need: int = 1
var count: int = 0
var count_name: String = ""    ## shown before the count
var time: float = 25.0         ## seconds for the whole trial
var is_flawless: bool = true

var _left: float = 25.0
var _wait: float = LEAD_IN
var _is_over: bool = false
var _panel: TrialPanel
var _tally: Label3D            ## the count, over the ship for a moment
var _tally_left: float = 0.0


func _ready() -> void:
	add_to_group("trials")
	_set_up()
	_left = time
	player.hull.is_sparring = true
	player.hull.struck.connect(_on_struck)
	player.energy.fill()
	_panel = TrialPanel.new()
	_panel.info = Trials.ALL[id]
	_panel.unit = count_name
	add_child(_panel)
	_tally = Label3D.new()
	_tally.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tally.no_depth_test = true
	_tally.font_size = 72
	_tally.outline_size = 18
	_tally.pixel_size = 0.0125
	_tally.top_level = true
	_tally.visible = false
	_tally.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_tally)


func _physics_process(delta: float) -> void:
	if _is_over or player.is_dead:
		return
	if _wait > 0.0:
		_wait -= delta
		if _wait <= 0.0:
			_begin()
		return
	_left = maxf(_left - delta, 0.0)
	_tick(delta)
	if not _is_over and _left <= 0.0:
		_time_up()


func _process(delta: float) -> void:
	_panel.show_state(count, need, _left / time, _left, is_flawless)
	_tally_left -= delta
	_tally.visible = _tally_left > 0.0
	_tally.modulate.a = clampf(_tally_left / 0.4, 0.0, 1.0)
	_tally.outline_modulate.a = _tally.modulate.a
	_tally.global_position = player.get_global_transform_interpolated().origin + Vector3(0.0, 0.5, -4.2)


# --- What a kind of trial fills in -----------------------------------------------------------

## Sets need and time.
func _set_up() -> void:
	pass


func _begin() -> void:
	pass


func _tick(_delta: float) -> void:
	pass


## Something hit the player.
func _was_hit() -> void:
	pass


func _time_up() -> void:
	end(false)


## Puts back what the trial changed.
func _clean_up() -> void:
	pass


# --- Progress --------------------------------------------------------------------------------

## By how hard the sector is.
func by_sector(values: Array) -> Variant:
	return values[clampi(sector, 0, values.size() - 1)]


func gain(by: int = 1) -> void:
	count += by
	_say("%d / %d" % [mini(count, need), need], UiKit.GOOD)
	Sound.play(&"chain", null, 0.0, 1.0 + 0.08 * mini(count, 12))
	if count >= need:
		end(true)


## The try is no longer flawless.
func spoil(text: String) -> void:
	is_flawless = false
	_say(text, UiKit.BAD)


func _say(text: String, color: Color) -> void:
	_tally.text = text
	_tally.modulate = color
	_tally_left = TALLY_TIME


func _on_struck() -> void:
	if not _is_over and _wait <= 0.0:
		_was_hit()


func end(passed: bool) -> void:
	if _is_over:
		return
	_is_over = true
	player.hull.is_sparring = false
	player.hull.struck.disconnect(_on_struck)
	_clean_up()
	Sound.play(&"upgrade" if passed else &"empty")
	Fx.ring(player, player.global_position, UiKit.GOOD if passed else UiKit.BAD, 8.0, 0.5)
	_panel.hide()
	finished.emit(passed, passed and is_flawless)
	queue_free()
