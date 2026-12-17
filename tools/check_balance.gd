extends SceneTree
## Map balance check (task 9, docs/hegu_rework.md):
##   godot --headless --path . --script res://tools/check_balance.gd -- res://maps/hegu
## Prints, for every point of interest, each side's walking distance from its
## spawn and the supply distance from its home (MapBalance), then the
## value-weighted summary and its gaps, what blowing the main bridge does to
## the player's supply, and how much ground in each belt has cover nearby.

## Belts of docs/hegu_rework.md by cell x (river at 148, highland at 236).
const BELTS: Array = [["1 west spawn", 0, 40], ["2 west bank", 40, 135], ["3 river", 135, 165],
	["4 field+highland", 165, 260], ["5 east bank", 260, 344], ["  east spawn", 344, 384]]
const SIDES: Array[String] = ["W", "E"]


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var dir: String = args[0] if args.size() > 0 else "res://maps/hegu"
	var map: GameMap = MapLoader.load_map(dir)
	if map == null:
		push_error("cannot load %s" % dir)
		quit(1)
		return
	var t0: int = Time.get_ticks_msec()
	var rows: Array[MapBalance.Row] = MapBalance.rows(map)
	print("Balance check %s (%dx%d cells of %.0f m), %d ms" % [dir, map.width, map.height,
		map.config.meters_per_cell, Time.get_ticks_msec() - t0])
	print("walk = infantry path from the spawn zone centre (m); supply = cost-weighted m from spawn+HQ;")
	print("hq = supply the HQ alone hands out there (100 - 0.1/m)")
	print("")
	print("%-2s %-10s %5s %-6s %9s | %7s %7s | %7s %7s | %4s %4s" % ["#", "point", "value", "half",
		"cell", "walk W", "walk E", "sup W", "sup E", "hqW", "hqE"])
	for r: MapBalance.Row in rows:
		var half: String = "-" if r.home == MapConfig.NO_HOME else SIDES[r.home]
		print("%-2d %-10s %5.1f %-6s %9s | %7s %7s | %7.0f %7.0f | %4.0f %4.0f" % [r.index, r.name, r.value,
			half, "(%d,%d)" % [int(r.center.x), int(r.center.y)], _walk(r, 0), _walk(r, 1),
			r.supply_m[0], r.supply_m[1], r.home_supply[0], r.home_supply[1]])
	var s: MapBalance.Summary = MapBalance.summarize(rows)
	print("")
	print("Value-weighted means (W / E, gap = (W-E)/mean):")
	for key: String in ["own_walk", "enemy_walk", "neutral_walk", "own_supply", "enemy_supply", "neutral_supply"]:
		var pair: Array[float] = s.get(key)
		print("  %-15s %7.0f / %7.0f m  gap %+5.1f%%" % [key, pair[0], pair[1], s.gap(pair) * 100.0])
	print("  own half value  %7.1f / %7.1f   unreached %d" % [s.own_value[0], s.own_value[1], s.unreached])
	print("")
	_bridge_cut(map)
	print("")
	_coverage(map)
	quit(0)


func _walk(r: MapBalance.Row, side: int) -> String:
	return "%.0f" % r.walk_m[side] if r.reached[side] else "none"


## Supply to the far-bank points before and after the main bridge (the one
## nearest the trunk road's y) turns to water.
func _bridge_cut(map: GameMap) -> void:
	if map.bridges.is_empty():
		print("No bridges.")
		return
	var main: CellGroup = map.bridges[0]
	var trunk_y: float = map.height * 0.5
	for g: CellGroup in map.bridges:
		if absf(g.center.y - trunk_y) < absf(main.center.y - trunk_y):
			main = g
	var whole: CostMap = CostMap.new(map)
	var before: Array[PackedFloat64Array] = [
		MapBalance.supply_table(whole, MapBalance.home_cells(map, 0)),
		MapBalance.supply_table(whole, MapBalance.home_cells(map, 1))]
	var saved: PackedByteArray = map.terrain.duplicate()
	for c: Vector2i in main.cells:
		map.terrain[map.index_of(c)] = Terrain.Type.WATER
	var cut: CostMap = CostMap.new(map)
	var after: Array[PackedFloat64Array] = [
		MapBalance.supply_table(cut, MapBalance.home_cells(map, 0)),
		MapBalance.supply_table(cut, MapBalance.home_cells(map, 1))]
	map.terrain = saved
	print("Main bridge at (%d,%d) blown: supply distance to each point (m), before -> after" % [
		int(main.center.x), int(main.center.y)])
	for i: int in map.pois.size():
		var ci: int = whole.index_of_cell(Vector2i(map.pois[i].center.floor()))
		var line: String = "  %-10s" % map.poi_name[i]
		for side: int in 2:
			var a: float = before[side][ci]
			var b: float = after[side][ci]
			line += "  %s %5.0f -> %5.0f (%+4.0f%%)" % [SIDES[side], a, b, (b - a) / maxf(a, 1.0) * 100.0]
		print(line)


## Share of playable infantry ground (5 m cells) with cover on it, within
## 5 m and within 10 m, per belt (MapBalance.cover_shares).
func _coverage(map: GameMap) -> void:
	var bands: Array[Vector2i] = []
	for belt: Array in BELTS:
		bands.append(Vector2i(int(belt[1]), int(belt[2])))
	var on: PackedFloat32Array = MapBalance.cover_shares(map, bands, 0.0)
	var near5: PackedFloat32Array = MapBalance.cover_shares(map, bands, 5.0)
	var near10: PackedFloat32Array = MapBalance.cover_shares(map, bands, 10.0)
	print("Ground with cover nearby (share of playable infantry ground, 5 m cells):")
	print("  %-18s %8s %8s %8s" % ["belt", "on it", "<=5 m", "<=10 m"])
	for i: int in BELTS.size():
		print("  %-18s %7.0f%% %7.0f%% %7.0f%%" % [BELTS[i][0], on[i] * 100.0, near5[i] * 100.0, near10[i] * 100.0])
	var zone: PackedFloat32Array = MapBalance.cover_shares(map, [Vector2i(200, 218)], 10.0)
	print("  %-18s %26.0f%%" % ["killing zone x200-218", zone[0] * 100.0])
