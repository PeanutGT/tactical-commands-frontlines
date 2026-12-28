class_name PointRegions
extends RefCounted
## The district each point of interest stands for on the map: the ground
## nearest to it, where rivers, cliffs and woods count as extra distance, so
## borders tend to follow them. Every HQ has a district too, after those of
## the points, so a point lost in front of it does not read as the HQ lost
## (Peanut, 2026-12-28). View-only: a point is still taken inside
## CapturePoints.radius_cells, and an HQ cannot be taken.

const NONE: int = 255
## Steps between cells cost this (straight, diagonal), times the ground.
const STEP: Vector2i = Vector2i(10, 14)
const COST_RIVER: float = 6.0
const COST_CLIFF: float = 5.0
const COST_WOODS: float = 1.35
## Strength and scale (cells) of the wobble that keeps borders from running
## dead straight.
const WOBBLE: float = 0.45
const WOBBLE_CELLS: float = 9.0
## Rounds of majority smoothing of the borders.
const SMOOTH: int = 3
## Border distances are stored in 1/FINE cells, up to 255.
const FINE: float = 16.0

## Free ground round what stands at an HQ that is always in its district (cells).
const HQ_MARGIN: float = 2.0

var width: int = 0
var height: int = 0
## Middle of each district (cells): the points, then the HQs in map.hqs order.
var centres: PackedVector2Array = PackedVector2Array()
## District per cell (index in centres), or NONE.
var ids: PackedByteArray = PackedByteArray()
## Farthest any cell of each district lies from its border (cells, at most
## what the texture holds).
var depth: PackedFloat32Array = PackedFloat32Array()
## Two bytes a cell: id, distance to the border (for the ground shader).
var texture: ImageTexture
## Per point, for the minimap: a white cut-out of the district and where it
## goes (cells).
var shapes: Array[ImageTexture] = []
var boxes: Array[Rect2i] = []


func _init(map: GameMap, radius_cells: float) -> void:
	width = map.width
	height = map.height
	for g: CellGroup in map.pois + map.hqs:
		centres.append(g.center)
	_spread(map)
	for i: int in SMOOTH:
		_smooth(map)
	_keep_hq_sites(map)
	_keep_capture_areas(map, radius_cells)
	_bake(map)


func at(cell: Vector2i) -> int:
	return ids[cell.y * width + cell.x]


## Spreads from every centre at once, cheapest cells first (one bucket of
## cells per whole cost).
func _spread(map: GameMap) -> void:
	var n: int = width * height
	ids.resize(n)
	ids.fill(NONE)
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = 11
	noise.frequency = 1.0 / WOBBLE_CELLS
	var weight: PackedFloat32Array = PackedFloat32Array()
	weight.resize(n)
	for i: int in n:
		var w: float = 1.0 + WOBBLE * noise.get_noise_2d(i % width, i / width) * 1.6
		match map.terrain[i]:
			Terrain.Type.WATER, Terrain.Type.BRIDGE, Terrain.Type.FORD:
				w = COST_RIVER
			Terrain.Type.FOREST:
				w *= COST_WOODS
		weight[i] = w
	var cost: PackedInt32Array = PackedInt32Array()
	cost.resize(n)
	cost.fill(1 << 30)
	var buckets: Array[PackedInt32Array] = [PackedInt32Array()]
	for p: int in centres.size():
		var c: Vector2i = Vector2i(centres[p])
		var i: int = map.index_of(c)
		cost[i] = 0
		ids[i] = p
		buckets[0].append(i)
	var b: int = 0
	while b < buckets.size():
		var k: int = 0
		while k < buckets[b].size():
			var i: int = buckets[b][k]
			k += 1
			if cost[i] != b:
				continue
			var c: Vector2i = Vector2i(i % width, i / width)
			for d: Vector2i in Pathfinder.DIRS:
				var to: Vector2i = c + d
				if not map.is_playable(to):
					continue
				var j: int = map.index_of(to)
				var step: float = STEP.x if d.x == 0 or d.y == 0 else STEP.y
				var w: float = weight[j]
				if map.elevation[i] != map.elevation[j] and map.cliff_between(c, to):
					w = COST_CLIFF
				var next: int = b + maxi(roundi(step * w), 1)
				if next < cost[j]:
					cost[j] = next
					ids[j] = ids[i]
					while buckets.size() <= next:
						buckets.append(PackedInt32Array())
					buckets[next].append(j)
		b += 1


## Each cell takes the district most of its neighbourhood has.
func _smooth(map: GameMap) -> void:
	var from: PackedByteArray = ids.duplicate()
	for y: int in range(1, height - 1):
		for x: int in range(1, width - 1):
			var i: int = y * width + x
			if map.playable[i] == 0:
				continue
			var own: int = from[i]
			if from[i - 1] == own and from[i + 1] == own and from[i - width] == own and from[i + width] == own:
				continue
			var votes: Dictionary[int, int] = {}
			for dy: int in range(-1, 2):
				for dx: int in range(-1, 2):
					var j: int = i + dy * width + dx
					if map.playable[j] == 1:
						votes[from[j]] = votes.get(from[j], 0) + 1
			for v: int in votes:
				if votes[v] >= 5:
					ids[i] = v


## What stands at an HQ, its guns included, always lies in its district.
func _keep_hq_sites(map: GameMap) -> void:
	for k: int in map.hqs.size():
		var keep: PackedVector2Array = PackedVector2Array()
		for c: Vector2i in map.hqs[k].cells:
			keep.append(Vector2(c))
		for s: HqSite in map.hq_sites:
			if s.side == map.hqs[k].owner:
				for g: HqDefence.Gun in s.guns:
					keep.append(Vector2(g.cell))
		var r: int = ceili(HQ_MARGIN)
		var hull: PackedVector2Array = Geometry2D.convex_hull(keep)
		var box: Rect2 = Rect2(centres[map.pois.size() + k], Vector2.ZERO)
		for at: Vector2 in keep:
			box = box.expand(at)
		for y: int in range(floori(box.position.y) - r, ceili(box.end.y) + r + 1):
			for x: int in range(floori(box.position.x) - r, ceili(box.end.x) + r + 1):
				var c: Vector2i = Vector2i(x, y)
				if map.is_playable(c) and _near_hull(hull, Vector2(c)):
					ids[map.index_of(c)] = map.pois.size() + k


## Whether `at` lies in the outline `hull` or within HQ_MARGIN of it.
static func _near_hull(hull: PackedVector2Array, at: Vector2) -> bool:
	if Geometry2D.is_point_in_polygon(at, hull):
		return true
	for i: int in hull.size() - 1:
		if Geometry2D.get_closest_point_to_segment(at, hull[i], hull[i + 1]).distance_to(at) <= HQ_MARGIN:
			return true
	return false


## The ground a point is really taken from always lies in its district.
func _keep_capture_areas(map: GameMap, radius_cells: float) -> void:
	var r: float = radius_cells + 1.0
	for y: int in height:
		for x: int in width:
			var best: float = r
			for p: int in map.pois.size():
				var d: float = map.pois[p].center.distance_to(Vector2(x + 0.5, y + 0.5))
				if d < best and map.is_playable(Vector2i(x, y)):
					best = d
					ids[y * width + x] = p


func _bake(map: GameMap) -> void:
	var n: int = width * height
	var far: PackedFloat32Array = PackedFloat32Array()
	far.resize(n)
	for y: int in height:
		for x: int in width:
			var i: int = y * width + x
			var own: int = ids[i]
			var edge: bool = x == 0 or y == 0 or x == width - 1 or y == height - 1 \
					or ids[i - 1] != own or ids[i + 1] != own or ids[i - width] != own or ids[i + width] != own
			far[i] = 0.5 if edge else 1000.0
	for y: int in range(1, height - 1):
		for x: int in range(1, width - 1):
			var i: int = y * width + x
			far[i] = minf(far[i], minf(minf(far[i - 1], far[i - width]) + 1.0, minf(far[i - width - 1], far[i - width + 1]) + 1.414))
	for y: int in range(height - 2, 0, -1):
		for x: int in range(width - 2, 0, -1):
			var i: int = y * width + x
			far[i] = minf(far[i], minf(minf(far[i + 1], far[i + width]) + 1.0, minf(far[i + width + 1], far[i + width - 1]) + 1.414))
	var data: PackedByteArray = PackedByteArray()
	data.resize(n * 2)
	depth.resize(centres.size())
	depth.fill(1.0)
	var lo: Array[Vector2i] = []
	var hi: Array[Vector2i] = []
	for p: int in centres.size():
		lo.append(Vector2i(width, height))
		hi.append(Vector2i.ZERO)
	for i: int in n:
		var id: int = ids[i]
		data[i * 2] = id
		data[i * 2 + 1] = mini(roundi(far[i] * FINE), 255)
		if id != NONE:
			var c: Vector2i = Vector2i(i % width, i / width)
			depth[id] = maxf(depth[id], minf(far[i], 255.0 / FINE))
			lo[id] = lo[id].min(c)
			hi[id] = hi[id].max(c + Vector2i.ONE)
	texture = ImageTexture.create_from_image(Image.create_from_data(width, height, false, Image.FORMAT_RG8, data))
	for p: int in centres.size():
		var box: Rect2i = Rect2i(lo[p], hi[p] - lo[p])
		var img: Image = Image.create_empty(box.size.x, box.size.y, false, Image.FORMAT_LA8)
		for y: int in box.size.y:
			for x: int in box.size.x:
				var i: int = (box.position.y + y) * width + box.position.x + x
				if ids[i] == p:
					img.set_pixel(x, y, Color(1, 1, 1, 1.0 if far[i] < 1.0 else 0.45))
		boxes.append(box)
		shapes.append(ImageTexture.create_from_image(img))
