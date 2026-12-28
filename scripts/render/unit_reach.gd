class_name UnitReach
extends RefCounted
## The ground a few units see and can fire at from where they stand, cell by
## cell: woods, houses, ridges and smoke cut both short as they do in the
## match (Vision), except for guns that lob over them. Of the enemy only what
## his type is known for, without his generals' bonuses, and only from units
## in sight. Changes nothing in the simulation.

const SEEN: int = 1
const IN_RANGE: int = 2
## Cells per texel of the picture: the steps of the cells are evened out into
## a curve, which moves the edge by less than a cell.
const SMOOTH: int = 2

## Cells covered by `flags`, and SEEN / IN_RANGE per cell of it, row-major.
var area: Rect2i = Rect2i()
var flags: PackedByteArray = PackedByteArray()


## One place looked and fired from. Lengths in cells.
class Post:
	extends RefCounted
	var cell: Vector2i
	var sight: float = 0.0
	var reach: float = 0.0
	var nearest: float = 0.0
	var lobs: bool = false

	func key() -> Array:
		return [cell, roundi(sight * 100.0), roundi(reach * 100.0), lobs]


## The posts of units `ids` that `viewer` may know about.
static func posts(sim: Simulation, viewer: int, ids: PackedInt32Array) -> Array[Post]:
	var out: Array[Post] = []
	for id: int in ids:
		var e: GroupUnit = sim.any_unit(id)
		if e == null or not e.is_alive() or (e is Squad and (e as Squad).riding != null):
			continue
		var u: SimUnit = e as SimUnit
		if u != null and (not u.on_map() or not Viewer.sees(sim.vision, viewer, u) or u.is_blueprint()):
			continue
		if u == null and not Viewer.sees_id(sim.vision, viewer, id, e.side):
			continue
		out.append(_post(sim, e, Viewer.owns(viewer, e.side)))
	return out


static func _post(sim: Simulation, e: GroupUnit, own: bool) -> Post:
	var p: Post = Post.new()
	var at: Vector2 = Vector2((e as SimUnit).pos) / float(Simulation.SUBCELL) if e is SimUnit else sim.world_cells(e)
	p.cell = Vector2i(at.floor()).clamp(Vector2i.ZERO, Vector2i(sim.map.width - 1, sim.map.height - 1))
	if own:
		p.sight = sim.vision.sight_cells(e as SimUnit) if e is SimUnit else sim.world_sight(e)
	else:
		p.sight = sim.map.meters_to_cells(e.type.vision_m * Vision.VISION_SCALE + Vision.HEIGHT_BONUS_M * sim.map.elevation_at(p.cell))
	if e.type.id == &"hq":
		p.sight = sim.map.meters_to_cells(Vision.HQ_SIGHT_M)
	var best: SoldierWeapon = null
	for w: SoldierWeapon in _guns(e, own):
		if (w.vs_soldiers or w.vs_vehicles) and (best == null or w.range_m > best.range_m):
			best = w
	if best != null:
		p.reach = sim.map.meters_to_cells(best.range_m * (e.mods.mult(UnitMods.Stat.RANGE) if own else 1.0))
		p.lobs = best.indirect
		p.nearest = sim.map.meters_to_cells(best.min_range_m) if best.indirect else 0.0
	return p


static func _guns(e: GroupUnit, own: bool) -> Array[SoldierWeapon]:
	var out: Array[SoldierWeapon] = []
	if own and e is Squad:
		for s: Soldier in (e as Squad).soldiers:
			if s.is_ok() and s.weapon != null:
				out.append(s.weapon)
	elif e is SimUnit:
		if e.type.weapon != null:
			out.append(SoldierWeapon.from_card(e.type.weapon))
	else:
		out = UnitRatings.weapons(e.type)
	return out


static func of(vision: Vision, from: Array[Post]) -> UnitReach:
	var r: UnitReach = UnitReach.new()
	var seen: Array[PackedInt32Array] = []
	for p: Post in from:
		var far: int = ceili(maxf(p.sight, p.reach)) + 2 * SMOOTH + 1
		var box: Rect2i = Rect2i(p.cell - Vector2i(far, far), Vector2i(far, far) * 2 + Vector2i.ONE)
		r.area = box if r.area.size == Vector2i.ZERO else r.area.merge(box)
	r.area.size += r.area.size % SMOOTH
	r.flags.resize(r.area.size.x * r.area.size.y)
	for p: Post in from:
		r._add(vision, vision.cells_from(p.cell, p.sight), SEEN, p.cell, 0.0)
		if p.reach > 0.0:
			r._add(vision, vision.disc(Vector2(p.cell) + Vector2(0.5, 0.5), p.reach) if p.lobs else vision.cells_from(p.cell, p.reach), IN_RANGE, p.cell, p.nearest)
	return r


func _add(vision: Vision, cells: PackedInt32Array, flag: int, from: Vector2i, nearest: float) -> void:
	var w: int = vision.map.width
	var skip: int = -area.position.x - area.position.y * area.size.x
	for i: int in cells:
		var x: int = i % w
		var y: int = i / w
		if nearest > 0.0 and Vector2(x - from.x, y - from.y).length() < nearest:
			continue
		var k: int = x + y * area.size.x + skip
		flags[k] = flags[k] | flag


func has(cell: Vector2i, flag: int) -> bool:
	if not area.has_point(cell):
		return false
	var at: Vector2i = cell - area.position
	return flags[at.x + at.y * area.size.x] & flag != 0


## Red: seen; green: in range.
func image() -> Image:
	var data: PackedByteArray = PackedByteArray()
	data.resize(flags.size() * 2)
	for i: int in flags.size():
		if flags[i] != 0:
			data[i * 2] = 255 if flags[i] & SEEN else 0
			data[i * 2 + 1] = 255 if flags[i] & IN_RANGE else 0
	var img: Image = Image.create_from_data(area.size.x, area.size.y, false, Image.FORMAT_RG8, data)
	img.resize(area.size.x / SMOOTH, area.size.y / SMOOTH, Image.INTERPOLATE_BILINEAR)
	return img
