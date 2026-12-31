class_name MusicTrack
extends Node
## One loop of the soundtrack. In a browser Godot unpacks a whole track before it plays, and the game
## stands still for that long. So there the browser does it, on the side. A browser that cannot read
## the file, and every other platform, gets a plain AudioStreamPlayer.
## The .ogg files are imported as "Keep File", because the browser needs them as they are.

const PATH := "res://audio/music/%s.ogg"
const JS := """
window.rushMusic ??= (() => {
	const ctx = new AudioContext(), all = {};
	for (const e of ['pointerdown', 'pointerup', 'touchend', 'keydown'])
		addEventListener(e, () => ctx.state === 'running' || ctx.resume(), true);
	return {
		failed: false,
		add(name, base64) {
			const gain = ctx.createGain();
			gain.gain.value = 0;
			gain.connect(ctx.destination);
			const bytes = Uint8Array.from(atob(base64), c => c.charCodeAt(0));
			all[name] = {gain, sound: ctx.decodeAudioData(bytes.buffer)};
			all[name].sound.catch(() => { this.failed = true; });
		},
		start(names) {
			const list = names.split(',').map(n => all[n]);
			Promise.all(list.map(t => t.sound)).then(sounds => {
				const at = ctx.currentTime + 0.05;
				list.forEach((t, i) => {
					if (t.gone) return;
					t.source = ctx.createBufferSource();
					t.source.buffer = sounds[i];
					t.source.loop = true;
					t.source.connect(t.gain);
					t.source.start(at);
				});
			}).catch(() => {});
		},
		level(name, share) { all[name]?.gain.gain.setTargetAtTime(share, ctx.currentTime, 0.015); },
		drop(name) {
			const t = all[name];
			if (!t) return;
			t.gone = true;
			t.source?.stop();
			t.gain.disconnect();
			delete all[name];
		},
	};
})();
"""

static var _browser: JavaScriptObject   ## null where the browser does not play the music

var loud: float = 0.0          ## 0 to 1, before the ducking and the volume setting
var _id: StringName
var _player: AudioStreamPlayer
var _sent: float = -1.0


static func create(id: StringName) -> MusicTrack:
	var t := MusicTrack.new()
	t._id = id
	return t


func _ready() -> void:
	if OS.has_feature("web") and _browser == null:
		JavaScriptBridge.eval(JS, true)
		_browser = JavaScriptBridge.get_interface("rushMusic")
	if _browser != null and not _browser.failed:
		_browser.add(str(_id), Marshalls.raw_to_base64(FileAccess.get_file_as_bytes(PATH % _id)))
	else:
		_use_player()


func _exit_tree() -> void:
	if _player == null:
		_browser.drop(str(_id))


func _use_player() -> void:
	var stream := AudioStreamOggVorbis.load_from_file(PATH % _id)
	stream.loop = true
	_player = AudioStreamPlayer.new()
	_player.stream = stream
	_player.bus = &"Music"
	_player.volume_db = -60.0
	add_child(_player)


## Starts them on the same beat.
static func start(tracks: Array[MusicTrack]) -> void:
	var names := PackedStringArray()
	for t in tracks:
		if t._player != null:
			t._player.play()
		else:
			names.append(str(t._id))
	if not names.is_empty():
		_browser.start(",".join(names))


func set_level(db: float) -> void:
	if _player == null and _browser.failed:
		_use_player()
		_player.play()
	if _player != null:
		_player.volume_db = db
		return
	var bus := AudioServer.get_bus_index(&"Music")
	var share := 0.0 if AudioServer.is_bus_mute(bus) or db <= -60.0 else db_to_linear(db + AudioServer.get_bus_volume_db(bus))
	if absf(share - _sent) > 0.002 or (share == 0.0 and _sent != 0.0):
		_sent = share
		_browser.level(str(_id), share)
