class_name Settings
extends RefCounted
## What the player can set, saved between visits: volumes, screen shake, tutorial done.

const PATH := "user://settings.cfg"
const DEFAULTS := {"music": 0.8, "effects": 0.9, "shake": 1.0, "tutorial_done": false}

static var values: Dictionary = DEFAULTS.duplicate()


static func load_saved() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		for key: String in DEFAULTS:
			values[key] = cfg.get_value("settings", key, DEFAULTS[key])
	_apply()


static func change(key: String, value: Variant) -> void:
	values[key] = value
	_apply()
	if not OS.get_cmdline_user_args().is_empty():
		return   # a test run
	var cfg := ConfigFile.new()
	for k: String in values:
		cfg.set_value("settings", k, values[k])
	cfg.save(PATH)


static func _apply() -> void:
	for pair: Array in [["Music", "music"], ["Effects", "effects"]]:
		var bus := AudioServer.get_bus_index(pair[0])
		if bus >= 0:
			var share := float(values[pair[1]])
			AudioServer.set_bus_mute(bus, share <= 0.01)
			AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(share * share, 0.0001)))
