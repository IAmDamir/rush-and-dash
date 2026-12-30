class_name Tutorial
extends Node3D
## The first flight: eight short lessons in the arena, each done by doing it. One instruction at
## a time, with the numbers behind it. Enter skips the rest.

signal finished

const DUMMY := "res://data/enemies/gunboat.tres"
const DRONE := "res://data/enemies/drone.tres"
const BOSS := "res://data/enemies/dreadnought.tres"
const ROCK_SCENE: PackedScene = preload("res://scenes/hazards/floating_rock.tscn")
const COLOR := StateLook.DASH_BLUE

var arena: Arena
var player: Player

var _step: int = -1
var _panel: CanvasLayer
var _count_l: Label
var _keys_box: HBoxContainer
var _title_l: Label
var _body: RichTextLabel
var _done_l: Label
var _mark: MeshInstance3D       ## the ring to fly to, or the band to dash from
var _mark_mat: StandardMaterial3D
var _targets: Array[Enemy] = []
var _rock: FloatingRock
var _boss: Dreadnought
var _was_blue: bool = false     ## the boss could be broken a moment ago
var _count: int = 0             ## progress inside a step
var _before: int = 0            ## a player counter when the step began
var _busy: bool = false         ## between two steps
var _was_dashing: bool = false


## title, keys, text
func _lesson(i: int) -> Array:
	match i:
		0: return ["Fly to the ring", ["W", "A", "S", "D"], "Your ship flies in any direction. The mouse only turns the prow."]
		1: return ["Dash through the ring", ["Mouse", "Space", "or", "Left click"], "The dash goes where the prow points, %.1f m far. Nothing can hurt you while you dash." % player.strength.reach()]
		2: return ["Land a perfect dash", ["Space", "or", "Left click"], "Start from the blue band and go straight through the ship. The middle of a dash deals its full %d damage. Too close or too far it drops to %d." % [roundi(player.hits.damage), roundi(player.hits.damage * player.strength.weakest)]]
		3: return ["Finish it: fly into it", ["W", "A", "S", "D"], "A smoking ship is crippled, and one touch destroys it for free. With healthy ships only the prow is safe: your sides and rear take damage."]
		4: return ["Thrust twice" if _count == 0 else "Thrust once more", ["W", "A", "S", "D", "Shift", "or", "Right click"], "A dash costs 1 charge, a thrust 1/3. The right arc around your ship shows your %d charges. Every use stops the refill for %.1f s, then a charge takes %.1f s. The left arc is your hull. Nothing can hurt you while you thrust." % [player.energy.max_charges, player.energy.pause, player.energy.recharge_time]]
		5: return ["Blue light: dash into it", ["Space", "or", "Left click"], "Whatever glows blue takes your dash at full strength from any distance. It turns bright when a dash would reach it. Throw this rock at the ship for %d damage." % roundi(FloatingRock.SHIP_DAMAGE)]
		6: return ["Destroy all ships", ["Space", "or", "Left click"], "Ships you knock away glow blue too: dash one again before it stops for full damage. Drones die to any hit and give back a little charge."]
		_:
			if _count == 0:
				return ["Bosses: dash into the blue lane", ["Space", "or", "Left click"], "A shut boss hardly feels your dash. Fly out of its red lanes. When a lane turns blue, dash into it head-on: that cracks the boss open."]
			return ["Tear it apart", ["Space", "or", "Left click"], "It lies open for a moment. Each of its parts takes one dash, and a perfect hit gives the charge back."]


const LESSONS := 8


func _ready() -> void:
	_build_panel()
	_mark = MeshInstance3D.new()
	_mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mark.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_mark_mat = StandardMaterial3D.new()
	_mark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mark_mat.albedo_color = Color(COLOR, 0.8)
	_mark.material_override = _mark_mat
	add_child(_mark)
	_next()


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode in [KEY_ENTER, KEY_KP_ENTER]:
		get_viewport().set_input_as_handled()
		_finish()


# --- Lessons ----------------------------------------------------------------------------

func _next() -> void:
	_step += 1
	_count = 0
	_busy = false
	_was_dashing = false
	if _step >= LESSONS:
		_finish()
		return
	_mark.visible = false
	match _step:
		0:
			_place_ring(_ahead(10.0, 0.0), 2.6)
		1:
			_place_ring(_ahead(8.0, 2.2), 2.6)
		2:
			_spawn_dummy(_ahead(11.0, 1.0))
		3:
			if _alive().is_empty():
				_spawn_dummy(_ahead(9.0, 0.0), true)
		4:
			_before = int(player.stats.boosts)
		5:
			_set_up_rock()
		6:
			_spawn_wave()
		7:
			_spawn_boss()
	_show()


func _physics_process(_delta: float) -> void:
	if _busy or player.is_dead:
		return
	# Nobody is shot down while learning.
	if player.hull.health < player.hull.max_health * 0.5:
		player.hull.heal(player.hull.max_health)
	var at := Geo.to(player.global_position, _mark.global_position)
	match _step:
		0:
			if at.length() < 2.6:
				_count += 1
				_ding()
				if _count >= 2:
					_done()
				else:
					_place_ring(_ahead(11.0, 2.4), 2.6)
		1:
			if player.is_dashing and at.length() < 2.4:
				_ding()
				_done()
		2:
			_teach_perfect()
		3:
			if _alive().is_empty():
				_done()
		4:
			var n := int(player.stats.boosts) - _before
			if n != _count:
				_count = n
				if _count >= 2:
					_done()
				else:
					_ding()
					_show()
		5:
			if not is_instance_valid(_rock) or _rock._gone:
				if _alive().is_empty() or _hurt(_targets[0]):
					_done()
				else:
					_miss("Missed. Line up the rock and the ship, then dash again.")
					_set_up_rock()
			elif _alive().is_empty() or (_hurt(_targets[0]) and not _rock.is_thrown()):
				_done()
			elif not _rock.is_thrown() and _count == 1:
				_miss("Missed. Line up the rock and the ship, then dash again.")
				_set_up_rock()
			elif _rock.is_thrown():
				_count = 1
		6:
			if _alive().is_empty():
				_done()
		7:
			_teach_clash()
	_was_dashing = player.is_dashing


## The band to start from moves with the target. Anything but a perfect hit repairs it.
func _teach_perfect() -> void:
	if _alive().is_empty():
		_spawn_dummy(_ahead(11.0, 1.0))
		return
	var ship := _targets[0]
	_mark.global_position = Vector3(ship.global_position.x, -0.35, ship.global_position.z)
	var share := ship.health / ship.max_health
	if int(player.stats.full_hits) > _before:
		_done()
	elif share < 0.999 and not player.is_dashing:
		_miss("Weak hit: %d damage. Start from the blue band." % roundi(ship.max_health - ship.health))
		ship.health = ship.max_health
	elif _was_dashing and not player.is_dashing:
		_miss("Missed. Point the prow at the ship from the blue band.")


## First its guard, then two of its parts.
func _teach_clash() -> void:
	var is_open := _boss.mode == TornBoss.Mode.RUN
	if _count == 0:
		if is_open:
			_count = 1
			_ding()
			_show()
		elif _was_blue and not _boss.shows_blue() and _boss.mode == TornBoss.Mode.FIGHT:
			_miss("Missed. Dash the moment the lane turns blue.")
		_was_blue = _boss.shows_blue()
	elif _boss.run.hits >= 2 or not is_open and _boss.run.hits > 0:
		_done()
	elif not is_open:   # it shut before a part was hit
		_count = 0
		_was_blue = false
		_show()


func _done() -> void:
	if _busy:
		return
	_busy = true
	_mark.visible = false
	_done_l.text = "Well done" if _step < LESSONS - 1 else "You are ready"
	_done_l.add_theme_color_override("font_color", UiKit.GOOD)
	Sound.play(&"upgrade", null, -4.0)
	Fx.ring(self, player.global_position, UiKit.GOOD, 5.0, 0.4)
	await get_tree().create_timer(1.1, false).timeout
	if is_inside_tree():
		_next()


func _finish() -> void:
	set_physics_process(false)
	set_process_unhandled_input(false)
	Settings.change("tutorial_done", true)
	_panel.queue_free()
	if is_instance_valid(_boss):
		Game.end_focus()
		Fx.wreckage(self, _boss.global_position, _boss.color, 16, 18.0, 0.5)
		Fx.ring(self, _boss.global_position, _boss.color, 12.0, 0.5)
		Fx.flash(self, _boss.global_position, _boss.color, 7.0, 20.0, 0.6)
		Sound.play(&"explosion", _boss.global_position)
	for e in _alive():
		e.queue_free()
	if is_instance_valid(_rock) and not _rock._gone:
		_rock.remove()
	finished.emit()
	queue_free()


# --- Setting the scene ------------------------------------------------------------------

## A point `far` meters from the player toward the middle of the arena, turned by `turn`.
func _ahead(far: float, turn: float) -> Vector3:
	var from := Geo.flat(player.global_position)
	var dir := -from.normalized() if from.length() > 3.0 else Vector3(0.0, 0.0, -1.0)
	return (from + dir.rotated(Vector3.UP, turn * (0.5 if from.length() > 14.0 else 1.0)) * far).limit_length(Game.ARENA_RADIUS - 7.0)


func _place_ring(at: Vector3, radius: float) -> void:
	var torus := TorusMesh.new()
	torus.inner_radius = radius - 0.16
	torus.outer_radius = radius
	torus.rings = 48
	torus.ring_segments = 6
	_mark.mesh = torus
	_mark_mat.albedo_color = Color(COLOR, 0.9)
	_mark.global_position = at
	_mark.visible = true
	Fx.ring(self, at, COLOR, radius + 1.5, 0.35)


## The band around a ship from which a dash lands with its full strength.
func _place_band() -> void:
	var length := player.strength.reach()
	var tip := player.hull_length * 0.5
	var torus := TorusMesh.new()
	torus.inner_radius = tip + length * player.strength.ramp_end + 0.4
	torus.outer_radius = tip + length * player.strength.fade_start - 0.4
	torus.rings = 64
	torus.ring_segments = 4
	_mark.mesh = torus
	_mark.scale = Vector3(1.0, 0.03, 1.0)
	_mark_mat.albedo_color = Color(COLOR, 0.16)
	_mark.visible = true


func _spawn_dummy(at: Vector3, crippled: bool = false) -> void:
	_targets.clear()
	var ship := arena.spawner.spawn(load(DUMMY), at)
	ship.ai_off = true
	ship.contact_damage = 0.0
	_targets.append(ship)
	if crippled:
		ship.health = ship.max_health * 0.15
	else:
		_before = int(player.stats.full_hits)
	if _step == 2:
		_place_band()


func _set_up_rock() -> void:
	_count = 0
	for e in _alive():
		e.queue_free()
	if is_instance_valid(_rock) and not _rock._gone:
		_rock.remove()
	var from := Geo.flat(player.global_position)
	var spot := _ahead(7.5, 0.0)
	var dir := (spot - from).normalized()
	_spawn_dummy(spot + dir * 7.0)
	_rock = ROCK_SCENE.instantiate()
	_rock.radius = 1.7
	arena.add_child(_rock)
	_rock.global_position = spot
	_rock.reset_physics_interpolation()


func _spawn_wave() -> void:
	_targets.clear()
	var center := _ahead(13.0, 0.0)
	for i in 5:
		var a := TAU * i / 5.0
		_targets.append(arena.spawner.spawn(load(DRONE), center + Vector3(cos(a), 0.0, sin(a)) * 2.4))
	_targets.append(arena.spawner.spawn(load(DUMMY), _ahead(16.0, 0.9)))
	player.energy.refund(9.0)


## A Dreadnought that does nothing but charge.
func _spawn_boss() -> void:
	_boss = arena.spawner.spawn(load(BOSS), _ahead(20.0, 0.0)) as Dreadnought
	_boss.is_drill = true
	_boss.far_view = 1.6   # the panel must not hide it
	_targets.assign([_boss])
	_was_blue = false
	player.energy.refund(9.0)


func _alive() -> Array[Enemy]:
	# Ships that are gone must be dropped before the list is filtered.
	var out: Array[Enemy] = []
	for i in _targets.size():
		if is_instance_valid(_targets[i]) and not _targets[i].is_dead and not _targets[i].is_queued_for_deletion():
			out.append(_targets[i])
	_targets = out
	return out.duplicate()


func _hurt(ship: Enemy) -> bool:
	return ship.health < ship.max_health - 1.0


func _ding() -> void:
	Sound.play(&"refund")


# --- The panel --------------------------------------------------------------------------

func _build_panel() -> void:
	_panel = CanvasLayer.new()
	_panel.layer = 5
	add_child(_panel)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", UiKit.box(Color(0.03, 0.05, 0.1, 0.82), Color(UiKit.LINE, 0.5), 1, 8, 16))
	frame.set_anchors_preset(Control.PRESET_CENTER_TOP)
	frame.offset_left = -390
	frame.offset_right = 390
	frame.offset_top = 16
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(frame)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 7)
	frame.add_child(box)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(top)
	_count_l = UiKit.label("", 14, UiKit.LINE)
	_count_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_count_l)
	top.add_child(UiKit.keys(["Enter"], "skip tutorial", 13))
	_title_l = UiKit.label("", 24, Color.WHITE)
	box.add_child(_title_l)
	_body = UiKit.rich("", 16)
	box.add_child(_body)
	var bottom := HBoxContainer.new()
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(bottom)
	_keys_box = HBoxContainer.new()
	_keys_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_keys_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(_keys_box)
	_done_l = UiKit.label("", 16, UiKit.GOOD)
	bottom.add_child(_done_l)


func _show() -> void:
	var lesson := _lesson(_step)
	_count_l.text = "TUTORIAL  %d / %d" % [_step + 1, LESSONS]
	_title_l.text = lesson[0]
	_body.text = UiKit.highlight(lesson[2], UiKit.GOLD)
	for c in _keys_box.get_children():
		_keys_box.remove_child(c)
		c.queue_free()
	_keys_box.add_child(UiKit.keys(lesson[1], ""))
	_done_l.text = ""


func _miss(text: String) -> void:
	_done_l.text = text
	_done_l.add_theme_color_override("font_color", UiKit.GOLD)
	player.energy.refund(1.0)
