extends Node
## Plays every sound effect and the music. Autoloaded as `Sound`.
##   Sound.play(&"kill", position)   effects are files in audio/sfx, by name
##   Sound.climb(&"chain", step)     the same effect, `step` notes higher
##   Sound.music(&"fight", sector)   calm and fight loops of a sector run together and fade
## All files are made by tools/make_sounds.py. Every effect with a pitch is in the key of the music,
## and what is done to it here keeps it there. What burns is heard through FireHum.

const VOICES := 20
const REPEAT_MS := 45          ## the same effect cannot restart sooner than this
const NEAR := 9.0              ## meters from the player at which an effect starts to fade
const FADE_PER_M := 0.55       ## dB
const SECTOR_MUSIC := ["sea", "ember", "loom"]
const SILENT := -60.0
const SLOW_PITCH := 0.75       ## in slow motion everything is a fourth lower
const SPREAD := 0.05           ## effects without a note never sound quite the same twice
const VARIANTS := {&"crunch": 3}
## Effects without a note.
const UNTUNED: Array[StringName] = [&"dash", &"thrust", &"hurt", &"blast", &"broadside", &"hit", &"perfect", &"crash", &"crunch", &"kill",
	&"kill_small", &"explosion", &"mine", &"rock", &"shatter", &"tear", &"thunder", &"fire", &"ignite", &"wind", &"harpoon", &"bite"]
## Octave, fifth and fourth: the steps a tuned effect may be moved by.
const STEPS: Array[float] = [0.5, 0.6667, 0.75, 1.0, 1.3333, 1.5, 2.0]
const SCALE: Array[int] = [0, 3, 5, 7, 10]   ## half tones of the notes a climb goes through
const HIGHEST := 10            ## notes a climb can go up
const RING_AGAIN := 3.0        ## seconds in which the next perfect hit rings a note higher
const RING_NOTES: Array[float] = [1.0, 1.3333, 1.5, 2.0]
## The music makes way for these, in dB.
const DUCK := {&"perfect": 3.5, &"clash": 6.0, &"explosion": 4.5, &"boss": 6.0, &"thunder": 3.0, &"crunch": 2.0}

var _files: Dictionary = {}         ## name -> AudioStream
var _voices: Array[AudioStreamPlayer] = []
var _next: int = 0
var _last: Dictionary = {}          ## name -> msec it last started
var _tracks: Dictionary = {}        ## track name -> MusicTrack
var _playing: StringName = &""      ## track that should be heard
var _duck: float = 0.0
var _rings: int = 0
var _rang_at: int = -100000
var _hum: FireHum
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
	_hum = FireHum.new()
	add_child(_hum)


## Something at `at` is this much quieter for being far from the player, in dB.
func _far(at: Vector3) -> float:
	if not is_instance_valid(Game.player):
		return 0.0
	return maxf(Game.player.global_position.distance_to(at) - NEAR, 0.0) * FADE_PER_M


## The same as a share, 1 = near.
func nearness(at: Vector3) -> float:
	return db_to_linear(-_far(at))


## `at` makes far away effects quieter. `pitch` 1 is as recorded. An effect with a note moves by the
## nearest step that stays in key, any other gets a little spread.
func play(id: StringName, at: Variant = null, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	if _off:
		return
	var now := Time.get_ticks_msec()
	if now - int(_last.get(id, -1000)) < REPEAT_MS:
		return
	_last[id] = now
	if id in UNTUNED:
		pitch *= randf_range(1.0 - SPREAD, 1.0 + SPREAD)
	else:
		pitch = _in_key(pitch)
	_start_voice(id, at, volume_db, pitch)


## The same effect `step` notes higher, for things that add up.
func climb(id: StringName, step: int, at: Variant = null, volume_db: float = 0.0) -> void:
	var now := Time.get_ticks_msec()
	if _off or now - int(_last.get(id, -1000)) < REPEAT_MS:
		return
	_last[id] = now
	step = clampi(step, 0, HIGHEST)
	var half_tones := SCALE[step % SCALE.size()] + 12 * (step / SCALE.size())
	_start_voice(id, at, volume_db, pow(2.0, half_tones / 12.0))


## The blow of a perfect hit and its ring. Hits in quick succession ring up a chord.
func perfect_hit(at: Vector3) -> void:
	if _off:
		return
	var now := Time.get_ticks_msec()
	if now - int(_last.get(&"perfect", -1000)) < REPEAT_MS:
		return
	_rings = _rings + 1 if now - _rang_at < RING_AGAIN * 1000.0 else 0
	_rang_at = now
	play(&"perfect", at)
	_start_voice(&"perfect_ring", at, 0.0, RING_NOTES[mini(_rings, RING_NOTES.size() - 1)])


## Two ships run into each other. `force` 0 to 1: a hard crash is louder and deeper.
func crunch(at: Vector3, force: float) -> void:
	play(&"crunch", at, lerpf(-5.0, 1.0, force), lerpf(1.18, 0.86, force))


func _in_key(pitch: float) -> float:
	var best := 1.0
	for step in STEPS:
		if absf(log(step / pitch)) < absf(log(best / pitch)):
			best = step
	return best


func _start_voice(id: StringName, at: Variant, volume_db: float, pitch: float) -> void:
	if at is Vector3:
		volume_db -= _far(at as Vector3)
	_duck = maxf(_duck, float(DUCK.get(id, 0.0)) * minf(db_to_linear(volume_db), 1.0))
	var file := str(id) if not VARIANTS.has(id) else "%s_%d" % [id, randi_range(1, VARIANTS[id])]
	if not _files.has(file):
		_files[file] = load("res://audio/sfx/%s.wav" % file)
	var p := _free_voice()
	p.stream = _files[file]
	p.volume_db = volume_db
	p.pitch_scale = pitch * _speed()
	p.play()


## One that is silent, or else the one that started first: a long ring is not cut off for nothing.
func _free_voice() -> AudioStreamPlayer:
	for i in VOICES:
		var p := _voices[(_next + i) % VOICES]
		if not p.playing:
			_next = (_next + i + 1) % VOICES
			return p
	_next = (_next + 1) % VOICES
	return _voices[_next - 1]


## Slow motion can be heard as well as seen.
func _speed() -> float:
	return SLOW_PITCH if Game.is_focused() and not get_tree().paused else 1.0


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
	var together: Array[MusicTrack] = []
	for n in names:
		if _tracks.has(n):
			(_tracks[n] as MusicTrack).free()   # at once: the new one has the same name
		var t := MusicTrack.create(n)
		add_child(t)
		_tracks[n] = t
		together.append(t)
	MusicTrack.start(together)


func _process(delta: float) -> void:
	if _off:
		return
	var real := minf(delta / maxf(Engine.time_scale, 0.05), 0.1)
	_hum.follow(real, _speed())
	_duck = move_toward(_duck, 0.0, real * 14.0)
	for n: StringName in _tracks.keys():
		var t := _tracks[n] as MusicTrack
		var level := 0.0
		if n == _playing:
			level = 1.0
			if get_tree().paused:
				level = 0.45
			elif Game.is_focused():
				level = 0.35
		t.loud = move_toward(t.loud, level, real * (1.1 if level > t.loud else 0.8))
		t.set_level(maxf(linear_to_db(maxf(t.loud, 0.001)) - _duck, SILENT))
		# A track of another sector (or the boss) is dropped once it cannot be heard.
		if t.loud <= 0.002 and n != _playing and not _pairs_with(n, _playing):
			t.free()   # at once, before a new one can take its name
			_tracks.erase(n)


func _pairs_with(a: StringName, b: StringName) -> bool:
	return str(a).get_slice("_", 0) == str(b).get_slice("_", 0)
