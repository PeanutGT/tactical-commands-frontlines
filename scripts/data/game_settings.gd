class_name GameSettings
extends RefCounted
## What the player set in the settings panel (SettingsPanel): sound, picture,
## camera and developer mode. Kept in user://prefs.cfg beside the other
## preferences. Only what was ever set is applied; the engine keeps its own
## ways (project settings, command line) for the rest.

const SECTION: String = "settings"
## Every setting and what it is until the player changes it. Shares are percent.
## scale_3d and smooth_edges (samples a pixel) start as project.godot has them.
const DEFAULTS: Dictionary[StringName, Variant] = {
	&"master_volume": 100, &"battle_volume": 100,
	&"fullscreen": false, &"vsync": true, &"max_fps": 0, &"scale_3d": 150, &"smooth_edges": 4, &"show_fps": false,
	&"slim_panels": false,
	&"edge_scroll": true, &"pan_speed": 100,
	&"dev_mode": false,
}
## Lowest and highest of the numbers.
const LIMITS: Dictionary[StringName, Vector2i] = {
	&"master_volume": Vector2i(0, 100), &"battle_volume": Vector2i(0, 100),
	&"max_fps": Vector2i(0, 240), &"scale_3d": Vector2i(50, 200), &"smooth_edges": Vector2i(0, 4), &"pan_speed": Vector2i(25, 200),
}
const SILENT_DB: float = -80.0

## The file; tests point it at one of their own.
static var path: String = MapCatalog.PREFS:
	set(value):
		path = value
		_loaded = false
static var _loaded: bool = false
static var _set: Dictionary[StringName, Variant] = {}


static func of(id: StringName) -> Variant:
	_load()
	return _set.get(id, DEFAULTS[id])


static func on(id: StringName) -> bool:
	return bool(of(id))


static func number(id: StringName) -> int:
	return int(of(id))


## Changes setting `id`, keeps it and applies it.
static func put(id: StringName, value: Variant) -> void:
	var v: Variant = _valid(id, value)
	if of(id) == v:
		return
	_set[id] = v
	var cfg: ConfigFile = ConfigFile.new()
	cfg.load(path)
	cfg.set_value(SECTION, id, v)
	cfg.save(path)
	_apply(id)


## Everything but developer mode as it was at first.
static func reset() -> void:
	for id: StringName in DEFAULTS:
		if id != &"dev_mode":
			put(id, DEFAULTS[id])


## Applies what the player has set; call once the window is there.
static func apply_all() -> void:
	_load()
	for id: StringName in _set:
		_apply(id)


## Decibels of a volume setting.
static func volume_db(id: StringName) -> float:
	var share: float = number(id) / 100.0
	return maxf(SILENT_DB, linear_to_db(share)) if share > 0.0 else SILENT_DB


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	_set.clear()
	var cfg: ConfigFile = ConfigFile.new()
	cfg.load(path)
	for id: StringName in DEFAULTS:
		if cfg.has_section_key(SECTION, id):
			_set[id] = _valid(id, cfg.get_value(SECTION, id))


## `value` if it can be one of setting `id`, held to its limits; else the default.
static func _valid(id: StringName, value: Variant) -> Variant:
	if typeof(value) != typeof(DEFAULTS[id]):
		return DEFAULTS[id]
	if LIMITS.has(id):
		return clampi(value, LIMITS[id].x, LIMITS[id].y)
	return value


static func _apply(id: StringName) -> void:
	match id:
		&"master_volume":
			AudioServer.set_bus_volume_db(0, volume_db(id))
		&"fullscreen":
			var full: bool = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
			if full != on(id):
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on(id) else DisplayServer.WINDOW_MODE_WINDOWED)
		&"vsync":
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if on(id) else DisplayServer.VSYNC_DISABLED)
		&"max_fps":
			Engine.max_fps = number(id)
		&"scale_3d":
			var tree: SceneTree = Engine.get_main_loop() as SceneTree
			if tree != null and tree.root != null:
				tree.root.scaling_3d_scale = number(id) / 100.0
		&"smooth_edges":
			var tree: SceneTree = Engine.get_main_loop() as SceneTree
			if tree != null and tree.root != null:
				var samples: int = number(id)
				tree.root.msaa_3d = Viewport.MSAA_4X if samples >= 4 else (Viewport.MSAA_2X if samples >= 2 else Viewport.MSAA_DISABLED)
