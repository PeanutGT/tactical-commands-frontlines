extends SceneTree
## Writes the ground the 3D view shows (HeightField) for tools/draw_contours.py:
##   godot --headless --path . --script res://tools/dump_heights.gd -- <folder> <map> [<map> ...]
## Each <map>.f32 holds FINE × FINE float heights a cell (cells), row by row,
## taken in the middle of each face.


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	const F: int = HeightField.FINE
	for name: String in args.slice(1):
		var map: GameMap = MapLoader.load_map("res://maps/" + name)
		var field: HeightField = HeightField.new(map)
		var out: PackedFloat32Array = PackedFloat32Array()
		out.resize(map.width * map.height * F * F)
		for y: int in map.height * F:
			for x: int in map.width * F:
				out[y * map.width * F + x] = field.height_in(Vector2i(x / F, y / F), (x % F + 0.5) / F, (y % F + 0.5) / F)
		var file: FileAccess = FileAccess.open(args[0].path_join(name + ".f32"), FileAccess.WRITE)
		file.store_buffer(out.to_byte_array())
		file.close()
		print(name, " ", map.width, "x", map.height)
	quit()
