class_name Vision
extends RefCounted
## Fog of war and line of sight (sections 4.2 and 10), one view per side.
## Every cell is unexplored, explored (seen before) or visible now; a match
## starts with the whole map explored, so the ground is known but enemies are
## not. Sight is
## traced along grid rays from each unit's cell: forest, buildings and HQs
## stop a ray (the blocking cell itself is still seen), and a cell in between
## that is higher than both the viewer and the cell looked at hides it (ridge).
## Pure grid state, recomputed by the simulation; drawing lives in the view.

enum Fog { UNEXPLORED, EXPLORED, VISIBLE }

## Section 4.2: each height level adds two standard cells of sight.
const HEIGHT_BONUS_M: float = 40.0
## Section 10: a unit in forest is only seen from this close (ambush).
const FOREST_REVEAL_M: float = 60.0
## Section 4.2: from two or more levels below, a unit is only seen this close.
const HIGH_GROUND_REVEAL_M: float = 80.0
const HIGH_GROUND_LEVELS: int = 2
## Unit sight is the card's vision times this (Peanut asked for longer sight;
## raised from 1.5 for the wide maps of Phase 2).
const VISION_SCALE: float = 2.0
## Each HQ watches this far around its centre for its side (starting value).
const HQ_SIGHT_M: float = 800.0
## A held point watches this far around its centre for its holder (starting value).
const POINT_SIGHT_M: float = 500.0
## What a cell sees is worked out once per sight radius and kept until the
## ground near it changes (invalidate); the cache starts over past this many
## views.
const MAX_CACHED_VIEWS: int = 4096
const MAX_CACHED_RAYS: int = 64
## Recon squads and vehicles (Peanut, 2026-12-27; numbers are starting
## values): one standing still that has not fired for FLASH_SEC is picked out
## only from this share of a viewer's sight; whoever they see is marked for
## the guns of their side; and whoever fires within their sight shows
## himself to them for FLASH_SEC, whatever he hides in but smoke.
const RECON_SPOT: float = 0.5
const FLASH_SEC: float = 4.0

var map: GameMap
## Fog per side (GameMap.Side), one Fog value per cell, row-major.
var fog: Array[PackedByteArray] = []
## Enemy unit ids each side can see right now.
var seen: Array[Dictionary] = [{}, {}]
## Those of them a recon squad or vehicle of the side has eyes on.
var marked: Array[Dictionary] = [{}, {}]
## Bumped on every recompute, so the view knows when to redraw.
var revision: int = 0
## 煙霧彈 clouds over each cell (count), and the clouds as Vector3(x, y, radius)
## in cells. Smoke stops sight like forest and hides units inside it.
var smoke: PackedByteArray = PackedByteArray()
var smoke_zones: Array[Vector3] = []
## 無人機偵察 per side: Vector3(x, y, radius) in cells. A drone looks down,
## so it sees every cell in its circle; forest and smoke still hide units.
var drones: Array[Array] = [[], []]
## 破譯 (a general's command skill) running per side (count): while above 0,
## the side sees every enemy unit on the map, wherever it stands.
var reveal: PackedInt32Array = PackedInt32Array([0, 0])

## Cells lit by the last recompute, per side, to dim them on the next one.
var _eyes: Array[Eye] = []
## Per side, its card units the other has not seen in this recompute.
var _cards: Array[Array] = [[], []]
## Side → bucket → eyes there (_bucket_eyes).
var _eye_buckets: Array[Dictionary] = [{}, {}]
## Side of a bucket of eyes, in cells.
const EYE_BUCKET: float = 16.0
var _lit: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array()]
## Viewer serial number per cell; tells which cells the current viewer sees.
var _stamp: PackedInt32Array = PackedInt32Array()
var _serial: int = 0
## The match's buildings: one looks out of a whole house, not only out of the
## cell one stands on, and sees a whole house, not only its near side.
var scenery: Scenery
## Cell indices seen from a cell: Vector3i(cell index, radius in 1/100
## cells, cells around the origin that do not block) -> PackedInt32Array.
var _views: Dictionary[Vector3i, PackedInt32Array] = {}
## Per cached view, the cells its rays pass without seeing them (behind a
## ridge); only for views that have any.
var _views_passed: Dictionary[Vector3i, PackedInt32Array] = {}
## Those of the last trace, and its own visited marks.
var _passed: PackedInt32Array = PackedInt32Array()
var _trace_mark: PackedInt32Array = PackedInt32Array()
var _trace_serial: int = 0
## Sight radius in cells -> its rays.
var _rays: Dictionary[float, Rays] = {}
var _tops: PackedByteArray = PackedByteArray()
## Looking out over an HQ's own tents and vehicles.
var _over_hq: bool = false


## A squad or vehicle of the soldiers' world, as sight sees it: where it
## stands (cells), how far it sees, and whether it is infantry (trenches
## hide infantry).
class Eye:
	var id: int
	var side: int
	var pos: Vector2
	var cell: Vector2i
	var sight: float
	var infantry: bool
	var recon: bool
	var moving: bool
	## Fired within FLASH_SEC.
	var flash: bool
	var mods: UnitMods
	## Filled in by Vision._bucket_eyes, for Vision._spot_eyes: its cell's index
	## and height; closer than `reveal` cells anybody finds it; in forest or
	## smoke (`clouded`) nobody does from further off; `veiled`, it is found
	## only from `veil` x `hide` of a viewer's sight. `hides`: hidden().
	var index: int
	var level: int
	var hide: float
	var reveal: float
	var veil: float
	var veiled: bool
	var clouded: bool
	var smokeless: bool
	var hides: bool
	## Already in `seen` and `marked` of the other side.
	var noticed: bool
	var marked: bool

	func hidden() -> bool:
		return recon and not moving and not flash


func _init(p_map: GameMap) -> void:
	map = p_map
	var n: int = map.width * map.height
	for s: int in 2:
		var f: PackedByteArray = PackedByteArray()
		f.resize(n)
		f.fill(Fog.EXPLORED)
		fog.append(f)
	_stamp.resize(n)
	_stamp.fill(0)
	_trace_mark.resize(n)
	_trace_mark.fill(0)
	smoke.resize(n)


func fog_at(side: int, cell: Vector2i) -> Fog:
	return fog[side][map.index_of(cell)] as Fog


func cell_visible(side: int, cell: Vector2i) -> bool:
	return fog[side][map.index_of(cell)] == Fog.VISIBLE


## Whether `side` sees squad or vehicle `id` (its own always).
func sees_id(side: int, id: int, owner_side: int) -> bool:
	return owner_side == side or seen[side].has(id)


## Own units and HQs are always known; enemies (objects too) only while
## someone has eyes on them.
func sees(side: int, u: SimUnit) -> bool:
	return u.side == side or (u.type.structure and not u.type.is_object()) or seen[side].has(u.id)


func add_smoke(centre: Vector2, r: float) -> void:
	smoke_zones.append(Vector3(centre.x, centre.y, r))
	for i: int in _disc(centre, r):
		smoke[i] += 1


func remove_smoke(centre: Vector2, r: float) -> void:
	smoke_zones.erase(Vector3(centre.x, centre.y, r))
	for i: int in _disc(centre, r):
		smoke[i] -= 1


func add_drone(side: int, centre: Vector2, r: float) -> void:
	drones[side].append(Vector3(centre.x, centre.y, r))


func remove_drone(side: int, centre: Vector2) -> void:
	for k: int in drones[side].size():
		var d: Vector3 = drones[side][k]
		if Vector2(d.x, d.y) == centre:
			drones[side].remove_at(k)
			return


## Cell indices whose centres lie within `r` of `centre`.
func _disc(centre: Vector2, r: float) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	for y: int in range(floori(centre.y - r), ceili(centre.y + r) + 1):
		for x: int in range(floori(centre.x - r), ceili(centre.x + r) + 1):
			var c: Vector2i = Vector2i(x, y)
			if map.in_bounds(c) and (Vector2(c) + Vector2(0.5, 0.5)).distance_to(centre) <= r:
				out.append(map.index_of(c))
	return out


## What somebody in `cell` sees `r` cells far, for the view (UnitReach).
func cells_from(cell: Vector2i, r: float) -> PackedInt32Array:
	return _view(cell, r, 0)


## All ground within `r` cells of `centre`, whatever stands between.
func disc(centre: Vector2, r: float) -> PackedInt32Array:
	return _disc(centre, r)


## Forgets every cached view with a ray through one of `cells`, after their
## terrain changed; what no ray reaches cannot change a view.
func invalidate(cells: Array[Vector2i]) -> void:
	if _views.is_empty() or cells.is_empty():
		return
	var drop: Array[Vector3i] = []
	for key: Vector3i in _views:
		var o: Vector2i = Vector2i(key.x % map.width, key.x / map.width)
		var reach: float = key.y / 100.0 + 1.0
		for c: Vector2i in cells:
			if float((c - o).length_squared()) > reach * reach:
				continue
			var i: int = map.index_of(c)
			if _views[key].has(i) or (_views_passed.has(key) and _views_passed[key].has(i)):
				drop.append(key)
				break
	for key: Vector3i in drop:
		_views.erase(key)
		_views_passed.erase(key)


## Number of views in the cache (for tests and measurements).
func cached_views() -> int:
	return _views.size()


## Sight radius of `u` in cells on this map, high ground and its group's
## bonuses included.
func sight_cells(u: SimUnit) -> float:
	var mpc: float = map.config.meters_per_cell
	var bonus_m: float = HEIGHT_BONUS_M * map.elevation_at(u.cell())
	var own_m: float = u.type.vision_m * VISION_SCALE * u.mods.mult(UnitMods.Stat.VISION)
	if not u.is_moving():
		own_m *= u.mods.mult(UnitMods.Stat.VISION_STILL)
	if map.terrain_at(u.cell()) == Terrain.Type.FOREST:
		own_m *= u.mods.mult(UnitMods.Stat.VISION_FOREST)
	var r: float = MapScale.meters_to_cells(own_m + bonus_m, mpc)
	if u.type.kind == UnitType.Kind.INFANTRY and map.works_at(u.cell()) == Works.Type.OBS_POST:
		r *= FieldWorks.OBS_POST_SIGHT
	return r


## Rebuilds both sides' views from the units on the map, the HQs, the points
## each side holds (`poi_owner`, map.pois order) and drones.
func update(units: Array[SimUnit], poi_owner: Array[int] = [], eyes: Array[Eye] = []) -> void:
	_eyes = eyes
	_bucket_eyes()
	revision += 1
	for side: int in 2:
		var f: PackedByteArray = fog[side]
		for i: int in _lit[side]:
			f[i] = Fog.EXPLORED
		_lit[side] = PackedInt32Array()
		seen[side] = {}
		marked[side] = {}
	# From the bunker's roof, over the rest of the site.
	_over_hq = true
	for hq: CellGroup in map.hqs:
		_watch(hq.owner, _view(Vector2i(hq.center.floor()), map.meters_to_cells(HQ_SIGHT_M), 1), units, hq.center, map.meters_to_cells(HQ_SIGHT_M))
	_over_hq = false
	for i: int in poi_owner.size():
		if poi_owner[i] != CellGroup.NO_OWNER:
			var p: CellGroup = map.pois[i]
			_watch(poi_owner[i], _view(Vector2i(p.center.floor()), map.meters_to_cells(POINT_SIGHT_M), 0), units, p.center, map.meters_to_cells(POINT_SIGHT_M))
	for side: int in 2:
		for d: Vector3 in drones[side]:
			_watch(side, _disc(Vector2(d.x, d.y), d.z), units)
	for side: int in 2:
		if reveal[side] > 0:
			for t: SimUnit in units:
				if t.side != side and t.on_map() and t.is_alive():
					seen[side][t.id] = true
			for e: Eye in eyes:
				if e.side != side:
					seen[side][e.id] = true
					e.noticed = true
	# Card units of each side nobody on the other has seen yet.
	_cards = [[], []]
	for t: SimUnit in units:
		if t.on_map() and t.is_alive() and not seen[1 - t.side].has(t.id):
			var e: Eye = Eye.new()
			e.id = t.id
			e.pos = at_of(t)
			e.cell = t.cell()
			e.infantry = t.type.kind == UnitType.Kind.INFANTRY
			e.mods = t.mods
			_note_cover(e)
			_cards[t.side].append(e)
	for u: SimUnit in units:
		if not u.on_map() or not u.is_alive() or u.type.kind == UnitType.Kind.AIR:
			continue
		# The HQ has its own lookout above; a built object sees like a unit.
		if u.type.structure and (not u.type.is_object() or u.is_blueprint()):
			continue
		_serial += 1
		var sight: float = sight_cells(u)
		var at: Vector2 = Vector2(u.pos) / Simulation.SUBCELL
		_light_view(u.side, _view(u.cell(), sight, 0))
		_spot_cards(u.side, at, u.cell(), sight)
		_spot_eyes(u.side, at, u.cell(), sight)
	# Eyes of one side in one cell seeing as far (a section's vehicles, squads
	# side by side) see the same: only the first looks.
	var looked: Dictionary[Array, bool] = {}
	for e: Eye in eyes:
		var key: Array = [e.side, e.cell.x, e.cell.y, roundi(e.sight * 100.0), e.recon]
		if looked.has(key):
			continue
		looked[key] = true
		_serial += 1
		_light_view(e.side, _view(e.cell, e.sight, 0))
		_spot_cards(e.side, e.pos, e.cell, e.sight)
		_spot_eyes(e.side, e.pos, e.cell, e.sight, e.recon)


static func at_of(u: SimUnit) -> Vector2:
	return Vector2(u.pos) / Simulation.SUBCELL


## Squads and vehicles of the other side a viewer of `side` at `at` picks out;
## a `recon` one marks them too. _spots_at, written out flat with what only
## depends on the target worked out beforehand (_bucket_eyes): this runs for
## every pair within reach.
func _spot_eyes(side: int, at: Vector2, cell: Vector2i, sight: float, recon: bool = false) -> void:
	# Beyond sight (and the forest reveal) nothing is picked out: only the
	# buckets within reach are looked through.
	var reach: float = maxf(sight, map.meters_to_cells(FOREST_REVEAL_M)) + 1.0
	var reach2: float = reach * reach
	var lo: Vector2i = Vector2i(((at - Vector2(reach, reach)) / EYE_BUCKET).floor())
	var hi: Vector2i = Vector2i(((at + Vector2(reach, reach)) / EYE_BUCKET).floor())
	var foes: Dictionary = _eye_buckets[1 - side]
	var now: Dictionary = seen[side]
	var mark: Dictionary = marked[side]
	var hidden_from: float = sight * RECON_SPOT
	var level: int = map.elevation_at(cell)
	var high: float = map.meters_to_cells(HIGH_GROUND_REVEAL_M)
	for by: int in range(lo.y, hi.y + 1):
		for bx: int in range(lo.x, hi.x + 1):
			var b: Vector2i = Vector2i(bx, by)
			if not foes.has(b):
				continue
			for t: Eye in foes[b]:
				if t.marked if recon else t.noticed:
					continue
				var d2: float = t.pos.distance_squared_to(at)
				if d2 > reach2:
					continue
				var d: float = t.pos.distance_to(at)
				if (t.hides and d > hidden_from) or (d > t.reveal and _stamp[t.index] != _serial):
					continue
				var got: bool = d <= t.reveal
				if not got and _stamp[t.index] == _serial and not t.clouded:
					got = not (t.veiled and d > sight * t.veil * t.hide) and not (t.level - level >= HIGH_GROUND_LEVELS and d > high)
					got = got or (recon and t.flash and t.smokeless)
				elif not got and recon and t.flash:
					got = t.smokeless and _stamp[t.index] == _serial
				if got:
					now[t.id] = true
					t.noticed = true
					if recon:
						mark[t.id] = true
						t.marked = true


## Card units of the other side the current viewer picks out.
func _spot_cards(side: int, at: Vector2, cell: Vector2i, sight: float) -> void:
	var foes: Array = _cards[1 - side]
	var k: int = 0
	while k < foes.size():
		var t: Eye = foes[k]
		var d: float = t.pos.distance_to(at)
		if (d <= t.reveal or _stamp[t.index] == _serial) and _spots_at(t.pos, t.cell, t.infantry, t.mods, at, cell, sight):
			seen[side][t.id] = true
			foes.remove_at(k)
		else:
			k += 1


## Eyes of each side by EYE_BUCKET-cell square, for _spot_eyes.
func _bucket_eyes() -> void:
	_eye_buckets = [{}, {}]
	for e: Eye in _eyes:
		var b: Vector2i = Vector2i((e.pos / EYE_BUCKET).floor())
		var d: Dictionary = _eye_buckets[e.side]
		if not d.has(b):
			d[b] = []
		d[b].append(e)
		_note_cover(e)


## Works out what hides `e` from everybody.
func _note_cover(e: Eye) -> void:
	e.index = map.index_of(e.cell)
	e.level = map.elevation[e.index]
	var ground: int = map.terrain[e.index]
	var works: int = map.works[e.index]
	var in_crops: bool = e.infantry and ground == Terrain.Type.CROPS
	var covered: bool = in_crops or ground == Terrain.Type.FOREST or works != Works.Type.NONE
	e.hide = e.mods.mult(UnitMods.Stat.SPOTTED_IN_COVER) if covered else 1.0
	e.reveal = map.meters_to_cells(FOREST_REVEAL_M) * e.hide
	e.smokeless = smoke[e.index] == 0
	e.clouded = ground == Terrain.Type.FOREST or not e.smokeless
	e.veil = 1.0
	if e.infantry and (works == Works.Type.TRENCH or ground == Terrain.Type.BUILDING):
		e.veil = FieldWorks.TRENCH_SPOT
	if in_crops:
		e.veil = minf(e.veil, Terrain.CROPS_SPOT)
	e.veiled = e.veil < 1.0 or e.hide < 1.0
	e.hides = e.hidden()
	e.noticed = false
	e.marked = false


## Whether the current viewer looks at `cell` and no smoke lies on it.
func _lit_up(cell: Vector2i) -> bool:
	var i: int = map.index_of(cell)
	return _stamp[i] == _serial and smoke[i] == 0


## A fixed lookout (HQ, held point, drone) lights `cells` for `side` and spots
## the enemies standing in them, except in forest or smoke. One on the ground
## at `at` seeing `sight` cells misses hidden recon further off; a drone
## (no `sight`) does not.
func _watch(side: int, cells: PackedInt32Array, units: Array[SimUnit], at: Vector2 = Vector2.ZERO, sight: float = 0.0) -> void:
	_serial += 1
	_light_view(side, cells)
	for t: SimUnit in units:
		if t.side == side or not t.on_map() or not t.is_alive():
			continue
		var i: int = map.index_of(t.cell())
		if _stamp[i] == _serial and map.terrain_at(t.cell()) != Terrain.Type.FOREST and smoke[i] == 0:
			seen[side][t.id] = true
	for e: Eye in _eyes:
		if e.side == side or (sight > 0.0 and e.hidden() and e.pos.distance_to(at) > sight * RECON_SPOT):
			continue
		var j: int = map.index_of(e.cell)
		if _stamp[j] == _serial and map.terrain_at(e.cell) != Terrain.Type.FOREST and smoke[j] == 0:
			seen[side][e.id] = true
			e.noticed = true


## Whether a viewer at `v_at` (cell `v_cell`) seeing `v_sight` cells picks out
## a target at `t_at` (cell `c`): very close always; otherwise its cell must be
## in view, and forest or much higher ground hides it until close. A unit
## whose group hides well in cover (游擊) is picked out in forest or on field
## works only from that much closer.
func _spots_at(t_at: Vector2, c: Vector2i, t_infantry: bool, t_mods: UnitMods, v_at: Vector2, v_cell: Vector2i, v_sight: float) -> bool:
	var d: float = t_at.distance_to(v_at)
	var in_crops: bool = t_infantry and map.terrain_at(c) == Terrain.Type.CROPS
	var covered: bool = in_crops or map.terrain_at(c) == Terrain.Type.FOREST or map.works_at(c) != Works.Type.NONE
	var hide: float = t_mods.mult(UnitMods.Stat.SPOTTED_IN_COVER) if covered else 1.0
	if d <= map.meters_to_cells(FOREST_REVEAL_M) * hide:
		return true
	if hide < 1.0 and map.terrain_at(c) != Terrain.Type.FOREST and d > v_sight * hide:
		return false
	if _stamp[map.index_of(c)] != _serial:
		return false
	if map.terrain_at(c) == Terrain.Type.FOREST or smoke[map.index_of(c)] > 0:
		return false
	if map.elevation_at(c) - map.elevation_at(v_cell) >= HIGH_GROUND_LEVELS and d > map.meters_to_cells(HIGH_GROUND_REVEAL_M):
		return false
	# Infantry down in a trench is picked out only from closer (FieldWorks).
	if t_infantry and map.works[map.index_of(c)] == Works.Type.TRENCH and d > v_sight * FieldWorks.TRENCH_SPOT * hide:
		return false
	# So are men at the windows of a house.
	if t_infantry and map.terrain_at(c) == Terrain.Type.BUILDING and d > v_sight * FieldWorks.TRENCH_SPOT * hide:
		return false
	# Standing crops hide a man, not a vehicle.
	if in_crops and d > v_sight * Terrain.CROPS_SPOT * hide:
		return false
	return true


## Cells seen from `o` within `r` cells, cached while no smoke is near.
## Blockers within `inner` cells of `o` (an HQ's own block) do not stop sight.
## (An HQ's middle is no other lookout's, so the cache keeps them apart.)
func _view(o: Vector2i, r: float, inner: int) -> PackedInt32Array:
	for z: Vector3 in smoke_zones:
		if Vector2(o).distance_to(Vector2(z.x, z.y)) <= r + z.z + 1.0:
			return _trace(o, r, inner)
	var key: Vector3i = Vector3i(map.index_of(o), roundi(r * 100.0), inner)
	if _views.has(key):
		return _views[key]
	var cells: PackedInt32Array = _trace(o, r, inner)
	if _views.size() >= MAX_CACHED_VIEWS:
		_views.clear()
		_views_passed.clear()
	_views[key] = cells
	if not _passed.is_empty():
		_views_passed[key] = _passed
	return cells


## Lights `cells` for `side` and stamps them with the current viewer.
func _light_view(side: int, cells: PackedInt32Array) -> void:
	var f: PackedByteArray = fog[side]
	for i: int in cells:
		_stamp[i] = _serial
		if f[i] != Fog.VISIBLE:
			f[i] = Fog.VISIBLE
			_lit[side].append(i)


## Rays to each cell on the edge of a square around `o`, walked outwards
## until they leave the sight circle or hit a blocker. Written out flat, with
## the steps of the rays worked out beforehand (Rays): a fallen house has
## dozens of these done again in one tick.
func _trace(o: Vector2i, r: float, inner: int) -> PackedInt32Array:
	_trace_serial += 1
	var serial: int = _trace_serial
	var rays: Rays = _rays_for(r)
	var steps: PackedInt32Array = rays.steps
	var ends: PackedInt32Array = rays.ends
	var xs: PackedInt32Array = rays.xs
	var w: int = map.width
	var h: int = map.height
	var home: int = map.index_of(o)
	var eo: int = map.elevation_at(o)
	var tops: PackedByteArray = map.elevation if map.mountain.is_empty() else _mountain_tops()
	var terrain: PackedByteArray = map.terrain
	var clouds: PackedByteArray = smoke
	var blocks: PackedByteArray = _blockers()
	var reach: int = ceili(r)
	var near_edge: bool = o.x < reach or o.y < reach or o.x + reach >= w or o.y + reach >= h
	var out: PackedInt32Array = PackedInt32Array([home])
	var behind: PackedInt32Array = PackedInt32Array()
	# Packed arrays are values: change a local copy and put it back.
	var mark: PackedInt32Array = _trace_mark
	_trace_mark = PackedInt32Array()
	mark[home] = serial
	var from: int = 0
	for end: int in ends:
		# Highest cell passed so far, not counting the viewer's own.
		var ridge: int = -1
		for k: int in range(from, end):
			var i: int = home + steps[k]
			if near_edge:
				var x: int = o.x + xs[k]
				# Off the top or bottom the index is off the map as well.
				if x < 0 or x >= w or i < 0 or i >= mark.size():
					break
			var ec: int = tops[i]
			var shown: bool = ridge <= eo or ridge <= ec
			if mark[i] != serial:
				if shown:
					mark[i] = serial
					out.append(i)
				elif mark[i] != -serial:
					mark[i] = -serial
					behind.append(i)
			# A ray goes one cell further out each step.
			if (blocks[terrain[i]] == 1 or clouds[i] > 0) and k - from >= inner:
				var house: Scenery.Building = null
				if scenery != null and terrain[i] == Terrain.Type.BUILDING:
					house = scenery.building_on(Vector2i(i % w, i / w))
				if house == null:
					break
				if clouds[i] > 0 or not house.rect.has_point(o):
					if shown:
						for c: Vector2i in house.cells():
							var hi: int = map.index_of(c)
							if mark[hi] != serial:
								mark[hi] = serial
								out.append(hi)
					break
			if ec > ridge:
				ridge = ec
		from = end
	_trace_mark = mark
	_passed = behind
	return out


## The steps of every ray of a sight circle, one ray after the other.
class Rays:
	## Cell index of each step, from the middle's.
	var steps: PackedInt32Array = PackedInt32Array()
	## Cells of each step to the right of the middle.
	var xs: PackedInt32Array = PackedInt32Array()
	## Where each ray ends in `steps`.
	var ends: PackedInt32Array = PackedInt32Array()

	func _init(r: float, width: int) -> void:
		var reach: int = ceili(r)
		for k: int in range(-reach, reach):
			_add(Vector2i(k, -reach), r * r, width)
			_add(Vector2i(reach, k), r * r, width)
			_add(Vector2i(-k, reach), r * r, width)
			_add(Vector2i(-reach, -k), r * r, width)

	## Bresenham walk towards `to`, as far as the circle goes.
	func _add(to: Vector2i, r2: float, width: int) -> void:
		var dx: int = absi(to.x)
		var dy: int = -absi(to.y)
		var err: int = dx + dy
		var c: Vector2i = Vector2i.ZERO
		while c != to:
			var e2: int = 2 * err
			if e2 >= dy:
				err += dy
				c.x += 1 if to.x > 0 else -1
			if e2 <= dx:
				err += dx
				c.y += 1 if to.y > 0 else -1
			if float(c.length_squared()) > r2:
				break
			steps.append(c.y * width + c.x)
			xs.append(c.x)
		ends.append(steps.size())


func _rays_for(r: float) -> Rays:
	if not _rays.has(r):
		if _rays.size() >= MAX_CACHED_RAYS:
			_rays.clear()
		_rays[r] = Rays.new(r, map.width)
	return _rays[r]


## Per Terrain.Type: 1 where it stops sight.
func _blockers() -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	for t: int in Terrain.BLOCKS_SIGHT.size():
		out.append(1 if Terrain.BLOCKS_SIGHT[t] and not (_over_hq and t == Terrain.Type.HQ) else 0)
	return out


## GameMap.top_level of every cell (heights stay as they are in a match).
func _mountain_tops() -> PackedByteArray:
	if _tops.is_empty():
		_tops.resize(map.width * map.height)
		for i: int in _tops.size():
			_tops[i] = map.top_level(i)
	return _tops
