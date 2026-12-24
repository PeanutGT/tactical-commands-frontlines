extends SceneTree
## Saves how far each spot of a map lies from its roads as they are drawn
## (RoadLines.image), for tools/place_houses.py:
##   godot --headless --path . --script res://tools/save_roads.gd -- <folder> [hegu hewan]


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("needs a folder")
		quit(1)
		return
	var names: PackedStringArray = args.slice(1) if args.size() > 1 else PackedStringArray(["hegu", "hewan"])
	for n: String in names:
		var roads: Image = GroundMasks.new(MapLoader.load_map("res://maps/" + n)).road_image()
		# The street channel is of no use to the tool; opaque keeps R and G.
		roads.convert(Image.FORMAT_RGB8)
		roads.save_png("%s/%s_roads.png" % [args[0], n])
	quit()
