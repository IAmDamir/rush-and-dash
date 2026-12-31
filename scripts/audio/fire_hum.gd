class_name FireHum
extends Node
## The hum of everything that burns right now. Not one sound per fire: four loops always run in step,
## and more fire brings in the next one, a higher note of the same chord. So ten fires sound like a
## bigger fire, never like the same noise ten times.
## Whatever burns says how much through fire_heat() (1 = a ship on fire next to the player). Enemies are
## asked anyway, anything else has to be in the group "fires".

const LAYERS := 4
const FULL_AT: Array[float] = [1.0, 2.5, 4.5, 8.0]   ## heat at which a layer is all there
const LOOK_EVERY := 0.06       ## seconds between two looks at what burns
const RISE := 9.0              ## how fast the hum follows more heat, and less
const FALL := 2.6
const SILENT := -60.0

var heat: float = 0.0
var _wanted: float = 0.0
var _wait: float = 0.0
var _layers: Array[AudioStreamPlayer] = []


func _ready() -> void:
	for i in LAYERS:
		var p := AudioStreamPlayer.new()
		p.stream = load("res://audio/sfx/fire_hum_%d.wav" % (i + 1))
		p.bus = &"Effects"
		p.volume_db = SILENT
		add_child(p)
		_layers.append(p)


## `pitch`: lower in slow motion, like all effects.
func follow(real: float, pitch: float) -> void:
	_wait -= real
	if _wait <= 0.0:
		_wait = LOOK_EVERY
		_wanted = 0.0 if get_tree().paused else _measure()
	heat = lerpf(heat, _wanted, 1.0 - exp(-real * (RISE if _wanted > heat else FALL)))
	var is_heard := heat > 0.01
	if is_heard != _layers[0].playing:
		for p in _layers:   # all at once, so they stay in step
			if is_heard:
				p.play()
			else:
				p.stop()
	if not is_heard:
		return
	var from := 0.0
	for i in LAYERS:
		var share := clampf((heat - from) / (FULL_AT[i] - from), 0.0, 1.0)
		from = FULL_AT[i]
		_layers[i].volume_db = maxf(linear_to_db(maxf(share, 0.001)), SILENT)
		_layers[i].pitch_scale = lerpf(_layers[i].pitch_scale, pitch, 1.0 - exp(-real * 12.0))


func _measure() -> float:
	var sum := 0.0
	for n in get_tree().get_nodes_in_group("enemies"):
		if n is Enemy:
			sum += (n as Enemy).fire_heat()
	for n in get_tree().get_nodes_in_group("fires"):
		sum += float(n.call("fire_heat"))
	return sum
