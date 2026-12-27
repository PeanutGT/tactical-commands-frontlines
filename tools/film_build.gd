extends SceneTree
## Films infantry building field objects on open ground (not headless):
##   godot --path . --resolution 1280x720 --fixed-fps 30 --write-movie <out>.avi --script res://tools/film_build.gd -- --map=hegu [--sec=24] [--wide=11] [--shots=<folder>]
## Two squads get the machine gun nest, the camp and the hospital one after
## another. With --shots a picture is saved every 3 seconds.

var _main: Node
var _frames: int = 0
var _sec: float = 24.0
var _wide: float = 11.0
var _shots: String = ""
var _at: Vector2 = Vector2.ZERO


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--sec="):
			_sec = float(arg.trim_prefix("--sec="))
		elif arg.begins_with("--wide="):
			_wide = float(arg.trim_prefix("--wide="))
		elif arg.begins_with("--shots="):
			_shots = arg.trim_prefix("--shots=")
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	root.gui_disable_input = true


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 8:
		_begin()
	if _frames > 8:
		_main.view.frame(_at * _main.style.cell_px, _wide * _main.style.cell_px)
		if _shots != "" and _frames % 90 == 0:
			root.get_texture().get_image().save_png(_shots.path_join("build_%03d.png" % (_frames / 30)))
	return _frames > 8 + _sec * 30.0


func _begin() -> void:
	var map: GameMap = _main.map
	_main._formation.visible = false
	_main.start_match(Loadout.starter(map.config.deck_size, GeneralCatalog.shared()), AiPlayer.Difficulty.NORMAL)
	_main._end_setup()
	(_main._hud as CanvasLayer).visible = false
	var sim: Simulation = _main.sim
	sim.sides[0].supply = 100.0
	var c: Vector2i = _open_ground(sim)
	_at = Vector2(c) + Vector2(0.5, 0.5)
	var ids: PackedInt32Array = PackedInt32Array()
	for dy: int in [-1, 2]:
		ids.append((sim.field_card(&"infantry", 0, c + Vector2i(-4, dy)) as Squad).id)
	_main._after_setup_change()
	sim.step()
	var k: int = 0
	for id: StringName in [&"obj_mg", &"obj_camp", &"obj_hospital"]:
		sim.issue(SimCommand.build_object(0, ids, id, c + Vector2i(-2 + 2 * k, 0)))
		k += 1


## Nearest home, a plain patch where all three may go.
func _open_ground(sim: Simulation) -> Vector2i:
	var home: Vector2i = Vector2i(sim.home_centre(0))
	for off: Vector2i in Simulation.slot_offsets(5000):
		var c: Vector2i = home + off
		var ok: bool = true
		for y: int in range(-2, 3):
			for x: int in range(-5, 4):
				ok = ok and sim.map.in_bounds(c + Vector2i(x, y)) and sim.map.terrain_at(c + Vector2i(x, y)) == Terrain.Type.PLAIN \
					and ObjectWorks.can_place(sim, 0, &"obj_mg", c + Vector2i(x, y))
			if not ok:
				break
		if ok:
			return c
	return home
