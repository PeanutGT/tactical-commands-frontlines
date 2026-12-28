class_name ZoneImage
extends RefCounted
## Where one side may place objects (its control zone and its spawn zone,
## Simulation.blueprint_cell_ok) as an L8 image the size of the map: 255
## inside, 0 outside. The views draw its border with the supply range (the L
## key). Display only: it reads the simulation and changes nothing.

var _side: int = -1
var _map: GameMap
## Map indices of the side's spawn zone, which never changes.
var _spawn: PackedInt32Array = PackedInt32Array()


## Changes whenever the control zone may have (once per full pass of the
## influence map).
static func revision(sim: Simulation) -> int:
	return sim.influence.ticks / maxi(sim.influence.update_ticks, 1)


func draw(sim: Simulation, side: int) -> Image:
	var map: GameMap = sim.map
	if _map != map or _side != side:
		_map = map
		_side = side
		_spawn = _spawn_cells(sim, side)
	var inf: InfluenceMap = sim.influence
	var coarse: PackedByteArray = PackedByteArray()
	coarse.resize(inf.cols * inf.rows)
	# InfluenceMap.controller_at, inlined: once a second over the whole map.
	var leader: PackedInt32Array = inf.leader
	var lead_ticks: PackedInt32Array = inf.lead_ticks
	var i: int = leader.find(side)
	while i >= 0:
		if lead_ticks[i] >= InfluenceRules.CONTROL_TICKS:
			coarse[i] = 255
		i = leader.find(side, i + 1)
	var img: Image = Image.create_from_data(inf.cols, inf.rows, false, Image.FORMAT_L8, coarse)
	img.resize(inf.cols * inf.step, inf.rows * inf.step, Image.INTERPOLATE_NEAREST)
	if img.get_width() != map.width or img.get_height() != map.height:
		img = img.get_region(Rect2i(0, 0, map.width, map.height))
	var cells: PackedByteArray = img.get_data()
	for ci: int in _spawn:
		cells[ci] = 255
	return Image.create_from_data(map.width, map.height, false, Image.FORMAT_L8, cells)


static func _spawn_cells(sim: Simulation, side: int) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	for ci: int in sim.map.terrain.size():
		if sim.map.terrain[ci] == sim._spawn_terrain(side):
			out.append(ci)
	return out
