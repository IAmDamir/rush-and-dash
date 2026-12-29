extends Node
## Plays every sound effect and the music. Autoloaded as `Sound`.
##   Sound.play(&"kill", position)   effects are files in audio/sfx, by name
##   Sound.music(&"fight", sector)   calm and fight loops of a sector run together and fade
## All files are made by tools/make_sounds.py.

const VOICES := 20
const REPEAT_MS := 45          ## the same effect cannot restart sooner than this
const NEAR := 9.0              ## meters from the player at which an effect starts to fade
const FADE_PER_M := 0.55       ## dB
const SECTOR_MUSIC := ["sea", "ember", "loom"]
const SILENT := -60.0

var _files: Dictionary = {}         ## name -> AudioStream
var _voices: Array[AudioStreamPlayer] = []
var _next: int = 0
var _last: Dictionary = {}          ## name -> msec it last started
var _tracks: Dictionary = {}        ## track name -> AudioStreamPlayer
var _playing: StringName = &""      ## track that should be heard
var _off: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Bots run faster than real time and nobody listens.
	_off = DisplayServer.get_name() == "headless" or "--mute" in OS.get_cmdline_user_args()
	for bus: String in ["Effects", "Music"]:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
	Settings.load_saved()
	if _off:
		return
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = &"Effects"
		add_child(p)
		_voices.append(p)


## `at` makes far away effects quieter. `pitch` 1 is as recorded; a little spread is added.
func play(id: StringName, at: Variant = null, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	if _off:
		return
	var now := Time.get_ticks_msec()
	if now - int(_last.get(id, -1000)) < REPEAT_MS:
		return
	_last[id] = now
	if at is Vector3 and is_instance_valid(Game.player):
		var away := Game.player.global_position.distance_to(at as Vector3)
		volume_db -= maxf(away - NEAR, 0.0) * FADE_PER_M
	if not _files.has(id):
		_files[id] = load("res://audio/sfx/%s.wav" % id)
	var p := _voices[_next]
	_next = (_next + 1) % VOICES
	p.stream = _files[id]
	p.volume_db = volume_db
	# Slow motion can be heard as well as seen.
	p.pitch_scale = pitch * randf_range(0.96, 1.04) * (0.75 if Game.is_focused() and not get_tree().paused else 1.0)
	p.play()


## kind: &"calm", &"fight" or &"boss".
func music(kind: StringName, sector: int = 0) -> void:
	if _off:
		return
	var place: String = SECTOR_MUSIC[clampi(sector, 0, SECTOR_MUSIC.size() - 1)]
	var wanted := StringName("boss" if kind == &"boss" else "%s_%s" % [place, kind])
	if wanted == _playing:
		return
	_playing = wanted
	if kind == &"boss":
		_start([&"boss"])
	else:
		_start([StringName(place + "_calm"), StringName(place + "_fight")])


## Starts the tracks that are not running yet, together, so a sector's two loops stay in step.
func _start(names: Array[StringName]) -> void:
	var missing := names.filter(func(n: StringName) -> bool: return not _tracks.has(n))
	if missing.is_empty():
		return
	for n in names:
		if _tracks.has(n):
			(_tracks[n] as AudioStreamPlayer).queue_free()
		var p := AudioStreamPlayer.new()
		var stream: AudioStreamOggVorbis = load("res://audio/music/%s.ogg" % n)
		stream.loop = true
		p.stream = stream
		p.bus = &"Music"
		p.volume_db = SILENT
		add_child(p)
		_tracks[n] = p
	for n in names:
		(_tracks[n] as AudioStreamPlayer).play()


func _process(delta: float) -> void:
	if _off:
		return
	var real := minf(delta / maxf(Engine.time_scale, 0.05), 0.1)
	for n: StringName in _tracks.keys():
		var p := _tracks[n] as AudioStreamPlayer
		var loud := db_to_linear(p.volume_db)
		var level := 0.0
		if n == _playing:
			level = 1.0
			if get_tree().paused:
				level = 0.45
			elif Game.is_focused():
				level = 0.35
		loud = move_toward(loud, level, real * (1.1 if level > loud else 0.8))
		p.volume_db = maxf(linear_to_db(maxf(loud, 0.001)), SILENT)
		# A track of another sector (or the boss) is dropped once it cannot be heard.
		if loud <= 0.002 and n != _playing and not _pairs_with(n, _playing):
			p.queue_free()
			_tracks.erase(n)


func _pairs_with(a: StringName, b: StringName) -> bool:
	return str(a).get_slice("_", 0) == str(b).get_slice("_", 0)
