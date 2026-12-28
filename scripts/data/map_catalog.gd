class_name MapCatalog
extends RefCounted
## Maps the player can pick before a match: every folder under res://maps
## with a map.json (those of campaign levels aside), plus the last pick (kept in user://prefs.cfg with the AI
## difficulty and the way to win).

const ROOT: String = "res://maps"
const DEFAULT_DIR: String = "res://maps/gaotai"
const PREFS: String = "user://prefs.cfg"


class Entry:
	var dir: String
	var name: String

	func _init(p_dir: String, p_name: String) -> void:
		dir = p_dir
		name = p_name


## All maps, the default first, then by folder name.
static func list() -> Array[Entry]:
	var out: Array[Entry] = []
	var dirs: PackedStringArray = DirAccess.get_directories_at(ROOT)
	dirs.sort()
	for d: String in dirs:
		var dir: String = ROOT.path_join(d)
		var text: String = FileAccess.get_file_as_string(dir.path_join("map.json"))
		if text == "":
			continue
		var json: Variant = JSON.parse_string(text)
		if not (json is Dictionary) or (json as Dictionary).get("campaign", false):
			continue
		var e: Entry = Entry.new(dir, str((json as Dictionary).get("name", d)))
		if dir == DEFAULT_DIR:
			out.push_front(e)
		else:
			out.append(e)
	return out


static func saved_map() -> String:
	var dir: String = str(_prefs().get_value("match", "map", DEFAULT_DIR))
	return dir if FileAccess.file_exists(dir.path_join("map.json")) else DEFAULT_DIR


static func saved_difficulty() -> int:
	return int(_prefs().get_value("match", "difficulty", AiPlayer.Difficulty.NORMAL))


static func saved_mode() -> VictoryScore.Mode:
	return clampi(int(_prefs().get_value("match", "victory", VictoryScore.Mode.FRONT)), 0, VictoryScore.Mode.size() - 1) as VictoryScore.Mode


static func save(map_dir: String, difficulty: int, mode: VictoryScore.Mode) -> void:
	var cfg: ConfigFile = _prefs()
	cfg.set_value("match", "map", map_dir)
	cfg.set_value("match", "difficulty", difficulty)
	cfg.set_value("match", "victory", mode)
	cfg.save(PREFS)


static func _prefs() -> ConfigFile:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.load(PREFS)
	return cfg
