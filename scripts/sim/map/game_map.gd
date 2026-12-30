class_name GameMap
extends RefCounted
## A fully parsed, ready-to-simulate map. Integer grids only; nothing here
## touches nodes or rendering, so the simulation can read it deterministically.

enum Side { PLAYER, ENEMY }

## How far past the playable area (metres) the camera and minimap may show.
const VIEW_EDGE_M: float = 100.0

var config: MapConfig
var width: int = 0
var height: int = 0
## Terrain.Type per cell, row-major.
var terrain: PackedByteArray = PackedByteArray()
## Height level 0..3 per cell, row-major.
var elevation: PackedByteArray = PackedByteArray()
## 1 on ramp cells (maps with explicit ramps only), else 0; row-major.
var ramp: PackedByteArray = PackedByteArray()
## Works.Type per cell, row-major (all NONE when the map has no works.png).
var works: PackedByteArray = PackedByteArray()
## Durability left of the works on each cell, row-major; 0 where there are none.
var works_hp: PackedInt32Array = PackedInt32Array()
var pois: Array[CellGroup] = []
var hqs: Array[CellGroup] = []
## How each of `hqs` is spread over the ground (MapLoader); empty on a map
## built from pixels alone, whose HQs stay solid blocks.
var hq_sites: Array[HqSite] = []
var bridges: Array[CellGroup] = []
## Largest spawn zone of each side; null when the map has none.
var player_spawn: CellGroup
var enemy_spawn: CellGroup
var unknown_colors: Array[MapParser.UnknownColor] = []
## Playable-area mask (map format v3); null = the whole map is in play.
var play_area: PlayArea
## Paving of each cell (map format v3, "files.paving"); empty = none. Only looks.
enum Paving { NONE, BRICK, CONCRETE }
var paving: PackedByteArray = PackedByteArray()
## Height of each cell as the 3D view shows it, in levels (map format v3,
## "files.relief", tools/shape_relief.py); empty = `elevation`. Only looks: the
## rules know levels and ramps alone.
var relief: PackedFloat32Array = PackedFloat32Array()
## 1 where a cell is in play, row-major; units never stand or path elsewhere.
var playable: PackedByteArray = PackedByteArray()
## 1 where a mountain stands in the battle zone (PlayArea.rock), row-major;
## empty when the map has none. Out of play, and higher than all other ground.
var mountain: PackedByteArray = PackedByteArray()
const MOUNTAIN_LEVEL: int = 4
## Cover objects (map format v3), read by CoverField.
var cover_objects: Array[CoverObject] = []
var _cover_index: CoverIndex
## Per point (pois order), from map.json "points": location value (0 = the
## map gives none), name and home side (MapConfig.NO_HOME when none).
var poi_value: PackedFloat32Array = PackedFloat32Array()
var poi_name: PackedStringArray = PackedStringArray()
var poi_home: PackedInt32Array = PackedInt32Array()
## Entries of map.json "points" that lie near no point.
var unmatched_point_specs: int = 0

## A spec belongs to the point whose centre is nearest, within this many cells.
const POINT_MATCH_CELLS: float = 4.0


## Builds a map from map.json plus decoded RGBA8 pixels. `height_rgba` and
## `works_rgba` may be empty (no such PNG). The terrain PNG sets the size; a
## size in map.json must agree with it. Returns null and logs an error when
## sizes disagree.
static func build(p_config: MapConfig, terrain_rgba: PackedByteArray, p_width: int, p_height: int,
		height_rgba: PackedByteArray = PackedByteArray(), works_rgba: PackedByteArray = PackedByteArray()) -> GameMap:
	if p_config.size == Vector2i.ZERO:
		p_config.size = Vector2i(p_width, p_height)
	if Vector2i(p_width, p_height) != p_config.size:
		push_error("%s: terrain is %dx%d, map.json says %dx%d" % [p_config.id, p_width, p_height, p_config.size.x, p_config.size.y])
		return null
	if not height_rgba.is_empty() and height_rgba.size() != terrain_rgba.size():
		push_error("%s: height map size does not match terrain %dx%d" % [p_config.id, p_width, p_height])
		return null
	if not works_rgba.is_empty() and works_rgba.size() != terrain_rgba.size():
		push_error("%s: works map size does not match terrain %dx%d" % [p_config.id, p_width, p_height])
		return null

	var m: GameMap = GameMap.new()
	m.config = p_config
	m.width = p_width
	m.height = p_height
	var grid: MapParser.TerrainGrid = MapParser.parse_terrain(terrain_rgba, p_width, p_height)
	m.terrain = grid.terrain
	m.unknown_colors = grid.unknown_colors
	if height_rgba.is_empty():
		m.elevation.resize(p_width * p_height)
		m.ramp.resize(p_width * p_height)
	elif p_config.explicit_ramps:
		MapParser.parse_height_with_ramps(height_rgba, p_width, p_height, m.elevation, m.ramp)
	else:
		m.elevation = MapParser.parse_height(height_rgba, p_width, p_height)
		m.ramp.resize(p_width * p_height)
	if works_rgba.is_empty():
		m.works.resize(p_width * p_height)
	else:
		m.works = MapParser.parse_works(works_rgba, p_width, p_height)
	m.works_hp.resize(p_width * p_height)
	m.playable.resize(p_width * p_height)
	m.playable.fill(1)
	for i: int in m.works.size():
		m.works_hp[i] = Works.START_HP[m.works[i]]

	m.player_spawn = m._largest(Terrain.Type.PLAYER_SPAWN)
	m.enemy_spawn = m._largest(Terrain.Type.ENEMY_SPAWN)
	m.pois = MapParser.group_cells(m.terrain, p_width, Terrain.Type.POI)
	# A POI on a bridge (the north and south bridges of 河城) is bridge deck too.
	var bridge_connectors: Array[int] = [Terrain.Type.POI]
	m.bridges = MapParser.group_cells(m.terrain, p_width, Terrain.Type.BRIDGE, bridge_connectors)
	# Section 4.1: an HQ belongs to whichever spawn zone it is closer to.
	m.hqs = MapParser.group_cells(m.terrain, p_width, Terrain.Type.HQ)
	for hq: CellGroup in m.hqs:
		var dp: float = INF if m.player_spawn == null else hq.center.distance_squared_to(m.player_spawn.center)
		var de: float = INF if m.enemy_spawn == null else hq.center.distance_squared_to(m.enemy_spawn.center)
		hq.owner = Side.PLAYER if dp <= de else Side.ENEMY
	m.match_points()
	return m


## Gives each point the value, name and home of the map.json "points" entry
## nearest to it (within POINT_MATCH_CELLS); points with none keep value 0.
func match_points() -> void:
	var n: int = pois.size()
	poi_value.resize(n)
	poi_value.fill(0.0)
	poi_name.resize(n)
	poi_name.fill("")
	poi_home.resize(n)
	poi_home.fill(MapConfig.NO_HOME)
	unmatched_point_specs = 0
	for spec: MapConfig.PointSpec in config.points:
		var best: int = -1
		var best_d: float = POINT_MATCH_CELLS
		for i: int in n:
			var d: float = pois[i].center.distance_to(spec.at)
			if d <= best_d:
				best_d = d
				best = i
		if best < 0:
			unmatched_point_specs += 1
			continue
		poi_value[best] = spec.value
		poi_name[best] = spec.name
		poi_home[best] = spec.home


func in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height


func index_of(cell: Vector2i) -> int:
	return cell.y * width + cell.x


func terrain_at(cell: Vector2i) -> int:
	return terrain[cell.y * width + cell.x]


func elevation_at(cell: Vector2i) -> int:
	return elevation[cell.y * width + cell.x]


func is_mountain(cell: Vector2i) -> bool:
	return not mountain.is_empty() and mountain[index_of(cell)] == 1


## Level up to which the cell with index `i` hides and stops what passes over it.
func top_level(i: int) -> int:
	return MOUNTAIN_LEVEL if not mountain.is_empty() and mountain[i] == 1 else elevation[i]


func is_ramp(cell: Vector2i) -> bool:
	return ramp[index_of(cell)] == 1


## Whether the step between neighbouring cells `a` and `b` is a cliff
## (section 4.2): two levels or more always; one level too on a map with
## explicit ramps, unless either cell is a ramp.
func cliff_between(a: Vector2i, b: Vector2i) -> bool:
	var ia: int = index_of(a)
	var ib: int = index_of(b)
	var d: int = absi(elevation[ia] - elevation[ib])
	if d >= Movement.CLIFF_STEP:
		return true
	if d == 0 or not config.explicit_ramps:
		return false
	return ramp[ia] == 0 and ramp[ib] == 0


## Whether `cell` is inside the playable area (true on maps without a mask).
func is_playable(cell: Vector2i) -> bool:
	return in_bounds(cell) and playable[index_of(cell)] == 1


## `cell` clamped to the map, or, when that is outside the playable area,
## the playable cell nearest to it (ties: first in row order). Searches
## outwards ring by ring, so the cost grows with the distance to play.
func nearest_playable(cell: Vector2i) -> Vector2i:
	var c: Vector2i = Vector2i(clampi(cell.x, 0, width - 1), clampi(cell.y, 0, height - 1))
	if playable[index_of(c)] == 1:
		return c
	for r: int in range(1, maxi(width, height)):
		var best: Vector2i = c
		var best_d: int = -1
		for y: int in range(maxi(c.y - r, 0), mini(c.y + r, height - 1) + 1):
			var edge_row: bool = absi(y - c.y) == r
			var step: int = 1 if edge_row else 2 * r
			var x: int = c.x - r
			while x <= c.x + r:
				if x >= 0 and x < width and playable[y * width + x] == 1:
					var d: int = (x - c.x) * (x - c.x) + (y - c.y) * (y - c.y)
					if best_d < 0 or d < best_d:
						best_d = d
						best = Vector2i(x, y)
				x += step
		if best_d >= 0:
			return best
	return c


## Finer test at a point in world metres: reads the mask itself, which may be
## finer than the cells.
func is_playable_m(p: Vector2) -> bool:
	if play_area != null:
		return play_area.contains_m(p)
	return in_bounds(cell_of_m(p))


## Sets the playable-area mask from RGBA8 pixels covering the whole map.
## Returns an error message (and changes nothing) when it does not fit.
func set_play_mask(rgba: PackedByteArray, mask_w: int, mask_h: int) -> String:
	var tile: float = config.meters_per_cell
	var err: Array[String] = []
	var area: PlayArea = PlayArea.from_rgba(rgba, mask_w, mask_h, Vector2(width, height) * tile, tile, err)
	if area == null:
		return err[0]
	play_area = area
	playable = area.cells_in_play(width, height, tile)
	mountain = area.cells_of_rock(width, height, tile)
	return ""


## Size of the tactical grid (cover objects, mask detail) in its cells.
func tactical_size() -> Vector2i:
	return _grid_size(config.tactical_m)


## Size of the coarse grid (supply, influence, control) in its cells.
func coarse_size() -> Vector2i:
	return _grid_size(config.coarse_m)


## Rectangle (metres) around the playable ground, grown by `edge_m` on every
## side and kept on the map; the camera and minimap stay inside it.
func play_bounds_m(edge_m: float) -> Rect2:
	var whole: Rect2 = Rect2(Vector2.ZERO, Vector2(width, height) * config.meters_per_cell)
	if play_area == null:
		return whole
	var r: Rect2 = play_area.bounds_m()
	if r.size == Vector2.ZERO:
		return whole
	return r.grow(edge_m).intersection(whole)


## play_bounds_m in cells.
func play_bounds_cells(edge_m: float) -> Rect2:
	var r: Rect2 = play_bounds_m(edge_m)
	var mpc: float = config.meters_per_cell
	return Rect2(r.position / mpc, r.size / mpc)


## Where the cover objects are (made on first use).
func cover_index() -> CoverIndex:
	if _cover_index == null or _cover_index.count != cover_objects.size():
		_cover_index = CoverIndex.new(cover_objects)
	return _cover_index


func works_at(cell: Vector2i) -> int:
	return works[cell.y * width + cell.x]


## Cell under a point given in world metres (x east, y south).
func cell_of_m(p: Vector2) -> Vector2i:
	var mpc: float = config.meters_per_cell
	return Vector2i(floori(p.x / mpc), floori(p.y / mpc))


## Metres to cells on this map.
func meters_to_cells(meters: float) -> float:
	return MapScale.meters_to_cells(meters, config.meters_per_cell)


## Standard cells (20 m, what units, their ranges and their pictures are
## measured in) to cells of this map.
func std_cells(cells: float) -> float:
	return meters_to_cells(MapScale.standard_cells_to_meters(cells))


## Metres the ground rises from one height level to the next.
func level_height_m() -> float:
	return SoldierRules.LEVEL_HEIGHT_M * config.size_scale


func _grid_size(cell_m: float) -> Vector2i:
	var size_m: Vector2 = Vector2(width, height) * config.meters_per_cell
	return Vector2i(ceili(size_m.x / cell_m - 0.001), ceili(size_m.y / cell_m - 0.001))


func _largest(type: int) -> CellGroup:
	var best: CellGroup = null
	for g: CellGroup in MapParser.group_cells(terrain, width, type):
		if best == null or g.cells.size() > best.cells.size():
			best = g
	return best


## Reads the relief picture (RGBA, one pixel per cell): red and green are the
## high and low byte of the height, 0-65535 for level 0 to the highest.
func set_relief(rgba: PackedByteArray) -> void:
	relief.resize(width * height)
	for i: int in relief.size():
		relief[i] = (rgba[i * 4] * 256 + rgba[i * 4 + 1]) / 65535.0 * (Terrain.HEIGHT_LEVELS.size() - 1)


## Reads the paving picture (RGBA, one pixel per cell): red is brick, any
## other light colour concrete, black nothing.
func set_paving(rgba: PackedByteArray) -> void:
	paving.resize(width * height)
	for i: int in paving.size():
		var r: int = rgba[i * 4]
		if r < 64:
			paving[i] = Paving.NONE
		else:
			paving[i] = Paving.BRICK if rgba[i * 4 + 1] < r / 2 else Paving.CONCRETE
