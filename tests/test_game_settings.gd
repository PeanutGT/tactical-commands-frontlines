extends TestCase
## The settings of the player (GameSettings) and the panel that sets them.

const FILE: String = "user://test_settings_own.cfg"


func _fresh() -> void:
	DirAccess.remove_absolute(FILE)
	GameSettings.path = FILE


func _done() -> void:
	GameSettings.path = "user://test_settings.cfg"


func test_defaults_then_kept_in_the_file() -> void:
	_fresh()
	check(not GameSettings.on(&"dev_mode"), "developer mode is off at first")
	GameSettings.put(&"pan_speed", 150)
	GameSettings.put(&"dev_mode", true)
	GameSettings.path = FILE
	check_eq(GameSettings.number(&"pan_speed"), 150, "read back")
	check(GameSettings.on(&"dev_mode"), "read back")
	GameSettings.reset()
	check_eq(GameSettings.number(&"pan_speed"), 100, "default again")
	check(GameSettings.on(&"dev_mode"), "developer mode is not reset")
	_done()


func test_panels_are_small_unless_set_to_strips() -> void:
	_fresh()
	check_eq(Hud.panel_scale(), Hud.SCALE, "smaller at first")
	GameSettings.put(&"slim_panels", true)
	check_eq(Hud.panel_scale(), 1.0, "strips are in full size")
	_done()


func test_other_preferences_stay() -> void:
	_fresh()
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value("loadout", "x", [1, 2])
	cfg.save(FILE)
	GameSettings.put(&"edge_scroll", false)
	var back: ConfigFile = ConfigFile.new()
	back.load(FILE)
	check_eq(back.get_value("loadout", "x", []), [1, 2], "untouched")
	_done()


func test_bad_values_in_the_file() -> void:
	_fresh()
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value(GameSettings.SECTION, "scale_3d", 5)
	cfg.set_value(GameSettings.SECTION, "vsync", "yes")
	cfg.save(FILE)
	GameSettings.path = FILE
	check_eq(GameSettings.number(&"scale_3d"), 50, "held to the lowest")
	check(GameSettings.on(&"vsync"), "wrong type: the default")
	_done()


func test_volume_in_decibels() -> void:
	_fresh()
	check_eq(GameSettings.volume_db(&"battle_volume"), 0.0, "full is unchanged")
	GameSettings.put(&"battle_volume", 0)
	check_eq(GameSettings.volume_db(&"battle_volume"), GameSettings.SILENT_DB, "silent, not minus infinity")
	_done()
