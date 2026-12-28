class_name ViewOptions
extends RefCounted
## What the player has switched on to be shown of the selected units beyond
## their sight and range; kept between matches with the other preferences.

enum Option { AIM, PATHS }

const KEYS: Array[String] = ["aim_lines", "shot_paths"]
const SECTION: String = "view"

static var _on: Array[bool] = []


static func is_on(o: Option) -> bool:
	if _on.is_empty():
		var cfg: ConfigFile = _prefs()
		for key: String in KEYS:
			_on.append(bool(cfg.get_value(SECTION, key, false)))
	return _on[o]


static func set_on(o: Option, on: bool) -> void:
	if is_on(o) == on:
		return
	_on[o] = on
	var cfg: ConfigFile = _prefs()
	cfg.set_value(SECTION, KEYS[o], on)
	cfg.save(MapCatalog.PREFS)


static func _prefs() -> ConfigFile:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.load(MapCatalog.PREFS)
	return cfg
