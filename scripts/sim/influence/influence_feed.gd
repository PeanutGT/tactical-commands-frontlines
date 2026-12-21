class_name InfluenceFeed
extends RefCounted
## Turns simulation state into influence sources and location values
## (docs/core_redesign.md section 4). Numbers are in InfluenceRules.
## Keeps the list of cells with field works, rebuilt when the map changes
## (Simulation.map_revision), so it does not scan every cell each time.

## Cells (map index) holding a work, and the map revision they were read at.
var _works_cells: PackedInt32Array = PackedInt32Array()
var _works_revision: int = -1


## Location value of every cell (row-major): base and height, bridges, and
## each point's value (map.json, else VALUE_POINT) on its cells and within
## pointValueRadiusM of its centre.
static func cell_values(map: GameMap) -> PackedFloat32Array:
	var v: PackedFloat32Array = PackedFloat32Array()
	v.resize(map.width * map.height)
	for i: int in v.size():
		v[i] = InfluenceRules.VALUE_BASE + InfluenceRules.VALUE_PER_LEVEL * map.elevation[i]
	for g: CellGroup in map.bridges:
		for c: Vector2i in g.cells:
			v[map.index_of(c)] = maxf(v[map.index_of(c)], InfluenceRules.VALUE_BRIDGE)
	var r: float = map.config.point_value_radius_m / map.config.meters_per_cell
	for k: int in map.pois.size():
		var g: CellGroup = map.pois[k]
		var pv: float = map.poi_value[k] if k < map.poi_value.size() and map.poi_value[k] > 0.0 else InfluenceRules.VALUE_POINT
		for c: Vector2i in g.cells:
			v[map.index_of(c)] = maxf(v[map.index_of(c)], pv)
		if r <= 0.0:
			continue
		# Map value spread round the point (map.json pointValueRadiusM).
		for y: int in range(maxi(0, floori(g.center.y - r)), mini(map.height, ceili(g.center.y + r) + 1)):
			for x: int in range(maxi(0, floori(g.center.x - r)), mini(map.width, ceili(g.center.x + r) + 1)):
				if Vector2(x + 0.5, y + 0.5).distance_to(g.center) <= r:
					v[y * map.width + x] = maxf(v[y * map.width + x], pv)
	return v


## Everything pushing influence this tick: units on the map (by weight and
## the share of figures left; routing ones count less), HQs, held points,
## supply trucks, built objects (ObjectWorks.sources) and field works
## someone stands by.
func sources(sim: Simulation) -> Array[InfluenceSource]:
	var out: Array[InfluenceSource] = []
	var tile_m: float = sim.map.config.meters_per_cell
	var ground: Array[SimUnit] = []
	for u: SimUnit in sim.units:
		if not u.on_map() or not u.is_alive():
			continue
		var at: Vector3 = unit_pos_m(u, tile_m)
		if u.type.id == &"hq":
			out.append(InfluenceSource.make(u.side, at, InfluenceRules.HQ_STRENGTH, InfluenceRules.HQ_RADIUS_M))
		elif u.type.id == &"supply_truck":
			out.append(InfluenceSource.make(u.side, at, InfluenceRules.TRUCK_STRENGTH, InfluenceRules.TRUCK_RADIUS_M))
		elif not u.type.structure:
			var s: float = InfluenceRules.UNIT_PER_WEIGHT * u.type.weight * u.strength()
			if u.routing:
				s *= InfluenceRules.UNIT_ROUTING
			out.append(InfluenceSource.make(u.side, at, s, InfluenceRules.UNIT_RADIUS_M))
			ground.append(u)
	# Squads and vehicles: their share of the card's weight.
	for side: int in 2:
		for e: GroupUnit in Battle._world_units(sim, side):
			var p: Vector2 = SquadLeader.pos_of(e)
			out.append(InfluenceSource.make(e.side, Vector3(p.x, p.y, 0.0),
				InfluenceRules.UNIT_PER_WEIGHT * e.base_weight() * e.strength(), InfluenceRules.UNIT_RADIUS_M))
	for i: int in sim.map.pois.size():
		var side: int = sim.poi_owner[i]
		if side == CellGroup.NO_OWNER:
			continue
		var c: Vector2 = sim.map.pois[i].center
		out.append(InfluenceSource.make(side, Vector3(c.x * tile_m, c.y * tile_m, 0.0),
			InfluenceRules.POINT_STRENGTH, InfluenceRules.POINT_RADIUS_M))
	out.append_array(ObjectWorks.sources(sim))
	if _works_revision != sim.map_revision or _works_revision < 0:
		_works_revision = sim.map_revision
		_works_cells.clear()
		for i: int in sim.map.works.size():
			if sim.map.works[i] != Works.Type.NONE:
				_works_cells.append(i)
	_add_works(sim.map, _works_cells, ground, tile_m, out)
	return out


## World metres of a unit (height unused for now).
static func unit_pos_m(u: SimUnit, tile_m: float) -> Vector3:
	var p: Vector2 = Vector2(u.pos) / Simulation.SUBCELL * tile_m
	return Vector3(p.x, p.y, 0.0)


## A work counts for the side whose nearest ground unit stands within
## WORKS_HOLD_M of it; nobody there, or both sides as near, and it counts
## for nobody.
static func _add_works(map: GameMap, cells: PackedInt32Array, ground: Array[SimUnit], tile_m: float,
		out: Array[InfluenceSource]) -> void:
	if ground.is_empty():
		return
	var hold2: float = InfluenceRules.WORKS_HOLD_M * InfluenceRules.WORKS_HOLD_M
	var w: int = map.width
	var at_m: PackedVector2Array = PackedVector2Array()
	for u: SimUnit in ground:
		var p: Vector3 = unit_pos_m(u, tile_m)
		at_m.append(Vector2(p.x, p.y))
	for i: int in cells:
		var kind: int = map.works[i]
		if kind == Works.Type.NONE:
			continue
		var at: Vector2 = Vector2((i % w) + 0.5, (i / w) + 0.5) * tile_m
		var best: Array[float] = [INF, INF]
		for k: int in ground.size():
			var d2: float = at.distance_squared_to(at_m[k])
			if d2 <= hold2 and d2 < best[ground[k].side]:
				best[ground[k].side] = d2
		var side: int = InfluenceMap.NO_SIDE
		if best[0] < best[1]:
			side = 0
		elif best[1] < best[0]:
			side = 1
		if side != InfluenceMap.NO_SIDE:
			out.append(InfluenceSource.make(side, Vector3(at.x, at.y, 0.0),
				InfluenceRules.WORKS_STRENGTH[kind], InfluenceRules.WORKS_RADIUS_M))
