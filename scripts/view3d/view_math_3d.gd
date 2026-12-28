class_name ViewMath3D
extends RefCounted
## Pure maths of the 3D view (docs/map_3d_plan.md section 3): terrain chunk
## indexing, which chunks a ground change touches, cell <-> 3D world, the 2D
## view's world pixels <-> cells, ray picking against a height function,
## camera clamping and 2D figure transforms laid flat on the ground.
##
## 3D world units: 1 unit = 1 cell; x = column, z = row (screen down), y =
## height. Nothing here touches nodes, so all of it is unit-tested.

## Cells per side of one terrain chunk (one MeshInstance3D each).
const CHUNK: int = 32
## Height of one elevation level, in cells.
const LEVEL_H: float = 1.0
## Roof height of a building above its ground, and of a bridge deck.
const BUILDING_H: float = 0.9
const DECK_H: float = 0.12
## Ray marching step when picking, in cells.
const PICK_STEP: float = 0.25
## Step when looking for a hill in front of something, in cells.
const HIDE_STEP: float = 0.5
const NO_HIT: Vector3 = Vector3(INF, INF, INF)


## Chunks across and down for a `width` × `height` map.
static func chunk_count(width: int, height: int) -> Vector2i:
	return Vector2i(ceili(float(width) / CHUNK), ceili(float(height) / CHUNK))


static func chunk_of(cell: Vector2i) -> Vector2i:
	return Vector2i(floori(float(cell.x) / CHUNK), floori(float(cell.y) / CHUNK))


## Row-major index of `chunk` among `chunks`.
static func chunk_index(chunk: Vector2i, chunks: Vector2i) -> int:
	return chunk.y * chunks.x + chunk.x


## Cells covered by `chunk`, clipped to the map.
static func chunk_rect(chunk: Vector2i, width: int, height: int) -> Rect2i:
	var r: Rect2i = Rect2i(chunk * CHUNK, Vector2i(CHUNK, CHUNK))
	return r.intersection(Rect2i(0, 0, width, height))


## Chunks whose mesh must be rebuilt when `cells` change: a cell's corners
## and cliff walls also depend on its eight neighbours, so a change on a
## chunk border dirties the chunk next door too. Sorted by chunk index.
static func dirty_chunks(cells: Array[Vector2i], width: int, height: int) -> Array[Vector2i]:
	var chunks: Vector2i = chunk_count(width, height)
	var seen: Dictionary[int, Vector2i] = {}
	for c: Vector2i in cells:
		for dy: int in range(-1, 2):
			for dx: int in range(-1, 2):
				var n: Vector2i = c + Vector2i(dx, dy)
				if n.x < 0 or n.y < 0 or n.x >= width or n.y >= height:
					continue
				var k: Vector2i = chunk_of(n)
				seen[chunk_index(k, chunks)] = k
	var keys: Array[int] = seen.keys()
	keys.sort()
	var out: Array[Vector2i] = []
	for i: int in keys:
		out.append(seen[i])
	return out


## Cells whose byte differs between two row-major grids of the same size.
static func changed_cells(before: PackedByteArray, after: PackedByteArray, width: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	# Most refreshes change one of the grids only; equal grids compare natively.
	if before == after:
		return out
	# Rows compare natively as well, so only those with a change are read.
	var n: int = mini(before.size(), after.size())
	for from: int in range(0, n, width):
		var to: int = mini(from + width, n)
		if before.slice(from, to) == after.slice(from, to):
			continue
		for i: int in range(from, to):
			if before[i] != after[i]:
				out.append(Vector2i(i - from, from / width))
	return out


## Centre of `cell` at height `y`.
static func cell_to_world(cell: Vector2i, y: float = 0.0) -> Vector3:
	return Vector3(cell.x + 0.5, y, cell.y + 0.5)


static func world_to_cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x), floori(p.z))


## The 2D view's world pixels (cells × cell_px) to cells, and back.
static func px_to_cells(px: Vector2, cell_px: int) -> Vector2:
	return px / float(cell_px)


static func cells_to_px(cells: Vector2, cell_px: int) -> Vector2:
	return cells * float(cell_px)


## First point where the ray from `origin` along `dir` meets the surface
## `height_at(Vector2 cells) -> float`, searched from where the ray comes down
## to `top` until it is below `bottom`; NO_HIT when it never does (it points
## up, or misses the ground in that height band).
static func ray_ground(origin: Vector3, dir: Vector3, height_at: Callable, top: float, bottom: float = -1.0) -> Vector3:
	if dir.y >= -0.0001:
		return NO_HIT
	var d: Vector3 = dir.normalized()
	# Start where the ray crosses `top` (or at the origin if already below).
	var t: float = maxf(0.0, (origin.y - top) / -d.y)
	var t_end: float = (origin.y - bottom) / -d.y
	var step: float = PICK_STEP / maxf(Vector2(d.x, d.z).length(), 0.25)
	var prev_t: float = t
	while t <= t_end:
		var p: Vector3 = origin + d * t
		if p.y <= float(height_at.call(Vector2(p.x, p.z))):
			# Narrow down between the last point above and this one.
			var lo: float = prev_t
			var hi: float = t
			for i: int in 20:
				var mid: float = (lo + hi) * 0.5
				var q: Vector3 = origin + d * mid
				if q.y <= float(height_at.call(Vector2(q.x, q.z))):
					hi = mid
				else:
					lo = mid
			return origin + d * hi
		prev_t = t
		t += step
	return NO_HIT


## Point where the ray meets the flat plane y = `y`; NO_HIT if parallel.
static func ray_plane(origin: Vector3, dir: Vector3, y: float) -> Vector3:
	if absf(dir.y) < 0.000001:
		return NO_HIT
	return origin + dir * ((y - origin.y) / dir.y)


## Whether `ground`, the point of the ground (cells) under the pointer, is on a
## figure standing at `foot`, `high` cells high and `wide` round, seen by a
## camera whose sight lines run `lean` further on for each cell of height.
static func on_figure(ground: Vector2, foot: Vector2, high: float, wide: float, lean: Vector2) -> bool:
	return Geometry2D.get_closest_point_to_segment(ground, foot, foot + lean * high).distance_to(ground) <= wide


## Whether the ground `height_at(Vector2 cells) -> float` stands between a
## camera (`lean` as for on_figure) and the point `y` high at `at`; nothing
## is higher than `top`.
static func behind_ground(at: Vector2, y: float, lean: Vector2, height_at: Callable, top: float) -> bool:
	var rise: float = HIDE_STEP / maxf(lean.length(), 0.01)
	var n: int = 1
	while y + rise * n < top:
		if float(height_at.call(at - lean * (rise * n))) > y + rise * n:
			return true
		n += 1
	return false


## Keeps a camera looking at `target` (cells on the ground) with a ground
## footprint of `footprint` cells inside a `map_size` map; on an axis where
## the footprint is bigger than the map, centres the map instead.
static func clamp_target(target: Vector2, footprint: Vector2, map_size: Vector2) -> Vector2:
	return clamp_target_in(target, footprint, Rect2(Vector2.ZERO, map_size))


## clamp_target inside `rect` (cells), e.g. the playable area and its edge.
static func clamp_target_in(target: Vector2, footprint: Vector2, rect: Rect2) -> Vector2:
	var out: Vector2 = target
	for axis: int in 2:
		var half: float = footprint[axis] * 0.5
		if rect.size[axis] <= footprint[axis]:
			out[axis] = rect.position[axis] + rect.size[axis] * 0.5
		else:
			out[axis] = clampf(target[axis], rect.position[axis] + half, rect.end[axis] - half)
	return out


## Ground footprint in cells of an orthographic camera tilted `tilt_deg`
## down from horizontal, `size` cells tall, on a view of `view` pixels.
static func footprint(view: Vector2, size: float, tilt_deg: float) -> Vector2:
	var ppu: float = view.y / size
	return Vector2(view.x / ppu, size / sin(deg_to_rad(tilt_deg)))


## A step on screen (x right, y down, in ground cells) as a step on the map
## plane, for a camera turned `yaw` round the vertical axis.
static func screen_to_ground(step: Vector2, yaw: float) -> Vector2:
	return step.rotated(-yaw)


## The turn (radians, a quarter at a time) that puts `own` at the bottom of
## the screen and `enemy` at the top. When they lie on a diagonal two turns do,
## and the map keeps the way up it was drawn if that is one of them.
static func home_yaw(own: Vector2, enemy: Vector2) -> float:
	var ahead: Vector2 = enemy - own
	var most: float = maxf(absf(ahead.x), absf(ahead.y)) * 0.9
	for yaw: float in [0.0, -PI * 0.5, PI * 0.5, PI]:
		if ahead.dot(screen_to_ground(Vector2.UP, yaw)) >= most:
			return yaw
	return 0.0


## home_yaw for the player's side of `map`, by where the headquarters are.
static func home_yaw_of(map: GameMap) -> float:
	var at: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
	for hq: CellGroup in map.hqs:
		if hq.owner == GameMap.Side.PLAYER or hq.owner == GameMap.Side.ENEMY:
			at[hq.owner] = hq.center
	return home_yaw(at[GameMap.Side.PLAYER], at[GameMap.Side.ENEMY])


## `rect` (map plane) with room for a view turned `yaw` to go `above` past its
## edge at the top of the screen and `below` past the one at the bottom, so
## the panels there never hide ground for good.
static func with_room(rect: Rect2, above: float, below: float, yaw: float) -> Rect2:
	var down: Vector2 = screen_to_ground(Vector2.DOWN, yaw)
	return rect.merge(Rect2(rect.position + down * below, rect.size)).merge(Rect2(rect.position - down * above, rect.size))


## Size of the upright box around a `size` box turned by `yaw`.
static func turned_extent(size: Vector2, yaw: float) -> Vector2:
	var c: float = absf(cos(yaw))
	var s: float = absf(sin(yaw))
	return Vector2(size.x * c + size.y * s, size.x * s + size.y * c)


## The part of a turned camera's `footprint` to keep on the map: a box along
## the map's axes that fits inside the turned footprint, so with the view
## pushed into a corner of the map that corner still shows. The footprint
## itself (sides swapped as needed) at every quarter turn.
static func turned_footprint(footprint: Vector2, yaw: float) -> Vector2:
	var box: Vector2 = turned_extent(footprint, yaw)
	var reach: Vector2 = turned_extent(box, yaw)
	return box * minf(1.0, minf(footprint.x / reach.x, footprint.y / reach.y))


## Orthographic size that shows the whole `map_size` on `view` pixels.
static func fit_size(view: Vector2, map_size: Vector2, tilt_deg: float) -> float:
	var across: float = map_size.x * view.y / view.x
	var down: float = map_size.y * sin(deg_to_rad(tilt_deg))
	return maxf(across, down)


## A flat picture drawn by the 2D view with transform `xf` (cells, y down,
## picture facing -y) in a `box` × `box` square, laid on the ground at
## height `y`: a 1 × 1 quad facing up is turned and scaled to match.
static func figure_transform(xf: Transform2D, box: float, y: float) -> Transform3D:
	var basis: Basis = Basis(Vector3.UP, -xf.get_rotation()).scaled_local(Vector3(box, 1.0, box))
	return Transform3D(basis, Vector3(xf.origin.x, y, xf.origin.y))
