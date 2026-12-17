class_name InfluenceMap
extends RefCounted
## Section 4 of docs/core_redesign.md: each side's influence per cell, never
## drawn. Sources push influence that falls off linearly with distance (in
## metres) to nothing at their radius; on each cell the two sides cancel and
## the side left ahead by InfluenceRules.MIN_ADVANTAGE takes the lead there;
## it keeps the lead while it stays ahead by InfluenceRules.HOLD_ADVANTAGE
## (hysteresis, section 11). A lead kept for InfluenceRules.CONTROL_TICKS,
## while the leader's supply reaches the cell (`supply`, when linked), makes
## the cell controlled; a shorter one leaves it contested, and no lead leaves
## it neutral. A lead cut off from its supply starts its 20 s again, so an
## isolated enclave drops back to contested. Cells outside the playable area
## are never led or controlled and count for nothing.
##
## Seen from one side there are three zones (zone_at): its own, the enemy's,
## and contested (neutral or contested above).
##
## Cost: influence is sampled once per `step` x `step` cells, and the sample
## rows are split into `update_ticks` bands, one refreshed per update(), so
## every sample is refreshed once per `update_ticks` ticks. Pure grid state.

enum State { NEUTRAL, CONTESTED, CONTROLLED }
enum Zone { OWN, CONTESTED, ENEMY }

const NO_SIDE: int = -1

var width: int = 0
var height: int = 0
var tile_m: float = 20.0
var step: int = 1
var update_ticks: int = 1
## Size of the sample grid.
var cols: int = 0
var rows: int = 0
## Per side, influence per sample (row-major).
var influence: Array[PackedFloat32Array] = []
## Side leading each sample, or NO_SIDE.
var leader: PackedInt32Array = PackedInt32Array()
## Ticks the current leader has kept its lead.
var lead_ticks: PackedInt32Array = PackedInt32Array()
## update() calls so far.
var ticks: int = 0
## When set, a side controls only cells its supply reaches (SupplyNet).
var supply: SupplyNet = null

## Cells each sample stands for (fewer on the right and bottom edges).
var _block_cells: PackedInt32Array = PackedInt32Array()
## Area x location value each sample stands for (m²).
var _block_value: PackedFloat64Array = PackedFloat64Array()
var _rows_per_band: int = 1
## Location value and playable flag of every cell, kept to recount blocks.
var _cell_values: PackedFloat32Array = PackedFloat32Array()
var _playable: PackedByteArray = PackedByteArray()
## Samples with at least one playable cell.
var _sample_playable: PackedByteArray = PackedByteArray()
## Totals, recounted on demand after a refresh changed control.
var _totals_dirty: bool = true
var _ctrl_cells: Array[int] = [0, 0]
var _ctrl_value: Array[float] = [0.0, 0.0]


func _init(p_width: int, p_height: int, p_tile_m: float, p_step: int = InfluenceRules.STEP,
		p_update_ticks: int = InfluenceRules.UPDATE_TICKS) -> void:
	width = p_width
	height = p_height
	tile_m = p_tile_m
	step = maxi(1, p_step)
	update_ticks = maxi(1, p_update_ticks)
	cols = ceili(float(width) / step)
	rows = ceili(float(height) / step)
	_rows_per_band = ceili(float(rows) / update_ticks)
	var n: int = cols * rows
	for s: int in 2:
		var a: PackedFloat32Array = PackedFloat32Array()
		a.resize(n)
		influence.append(a)
	leader.resize(n)
	leader.fill(NO_SIDE)
	lead_ticks.resize(n)
	_playable.resize(width * height)
	_playable.fill(1)
	_cell_values.resize(width * height)
	_cell_values.fill(1.0)
	_recount_blocks()


## Location value of every cell (row-major, width x height).
func set_cell_values(values: PackedFloat32Array) -> void:
	_cell_values = values.duplicate()
	_recount_blocks()


## Playable area (row-major, 1 = playable), as GameMap.playable.
func set_playable(mask: PackedByteArray) -> void:
	_playable = mask.duplicate()
	_recount_blocks()


func _recount_blocks() -> void:
	var n: int = cols * rows
	_block_cells.resize(n)
	_block_cells.fill(0)
	_block_value.resize(n)
	_block_value.fill(0.0)
	_sample_playable.resize(n)
	_sample_playable.fill(0)
	var area: float = tile_m * tile_m
	for y: int in height:
		for x: int in width:
			var i: int = y * width + x
			if _playable[i] != 1:
				continue
			var b: int = (y / step) * cols + x / step
			_block_cells[b] += 1
			_block_value[b] += _cell_values[i] * area
			_sample_playable[b] = 1
	_totals_dirty = true


## Whether the next update() refreshes the first band, so callers can
## gather sources once per period instead of every tick.
func starts_cycle() -> bool:
	return ticks % update_ticks == 0


## One tick: refreshes the next band of sample rows from `sources`.
func update(sources: Array[InfluenceSource]) -> void:
	var band: int = ticks % update_ticks
	ticks += 1
	var r0: int = band * _rows_per_band
	var r1: int = mini(r0 + _rows_per_band, rows)
	if r0 >= r1:
		return
	for s: int in 2:
		var a: PackedFloat32Array = influence[s]
		for i: int in range(r0 * cols, r1 * cols):
			a[i] = 0.0
	var sample_m: float = tile_m * step
	var half: float = step * 0.5
	for src: InfluenceSource in sources:
		if src.strength <= 0.0 or src.radius_m <= 0.0:
			continue
		# Sample (c, r) stands at ((c * step + step/2) * tile_m, ...).
		var sc: float = src.pos_m.x / sample_m - half / step
		var sr: float = src.pos_m.y / sample_m - half / step
		var reach: float = src.radius_m / sample_m
		var ra: int = maxi(r0, ceili(sr - reach))
		var rb: int = mini(r1 - 1, floori(sr + reach))
		if ra > rb:
			continue
		var ca: int = maxi(0, ceili(sc - reach))
		var cb: int = mini(cols - 1, floori(sc + reach))
		var a: PackedFloat32Array = influence[src.side]
		var r2: float = src.radius_m * src.radius_m
		for r: int in range(ra, rb + 1):
			var dy: float = (r * step + half) * tile_m - src.pos_m.y
			for c: int in range(ca, cb + 1):
				var dx: float = (c * step + half) * tile_m - src.pos_m.x
				var d2: float = dx * dx + dy * dy
				if d2 < r2:
					a[r * cols + c] += src.strength * (1.0 - sqrt(d2) / src.radius_m)
	_refresh_control(r0, r1)


func _refresh_control(r0: int, r1: int) -> void:
	var p: PackedFloat32Array = influence[GameMap.Side.PLAYER]
	var e: PackedFloat32Array = influence[GameMap.Side.ENEMY]
	# Same grid as the supply's coarse cells (as in Simulation): read its
	# distance tables straight instead of asking per sample.
	var fast: bool = supply != null and supply.costs.factor == step and supply.costs.cols == cols \
		and supply.costs.rows == rows
	var dist: Array[PackedInt32Array] = []
	var every: Array[bool] = [false, false]
	var pw: int = 0
	var reach: int = 0
	if fast:
		dist = [supply.dist_table(GameMap.Side.PLAYER), supply.dist_table(GameMap.Side.ENEMY)]
		every = [supply.everywhere(GameMap.Side.PLAYER), supply.everywhere(GameMap.Side.ENEMY)]
		pw = supply.pad_width()
		reach = supply.reach_bound()
	for i: int in range(r0 * cols, r1 * cols):
		# _lead, inlined (this loop runs for every sample of the band).
		var net: float = p[i] - e[i]
		var held: int = leader[i]
		var lead: int = NO_SIDE
		if _sample_playable[i] != 1:
			pass
		elif held == GameMap.Side.PLAYER and net >= InfluenceRules.HOLD_ADVANTAGE:
			lead = held
		elif held == GameMap.Side.ENEMY and -net >= InfluenceRules.HOLD_ADVANTAGE:
			lead = held
		elif net >= InfluenceRules.MIN_ADVANTAGE:
			lead = GameMap.Side.PLAYER
		elif -net >= InfluenceRules.MIN_ADVANTAGE:
			lead = GameMap.Side.ENEMY
		var was_controlled: bool = lead_ticks[i] >= InfluenceRules.CONTROL_TICKS
		var linked: bool = true
		if lead != NO_SIDE and supply != null:
			if fast:
				linked = every[lead] or dist[lead][(i / cols + 1) * pw + i % cols + 1] < reach
			else:
				linked = _connected(lead, i)
		if lead == NO_SIDE:
			lead_ticks[i] = 0
		elif not linked:
			lead_ticks[i] = 0
		elif lead == leader[i]:
			lead_ticks[i] = mini(lead_ticks[i] + update_ticks, InfluenceRules.CONTROL_TICKS)
		else:
			lead_ticks[i] = update_ticks
		if leader[i] != lead or was_controlled != (lead_ticks[i] >= InfluenceRules.CONTROL_TICKS):
			_totals_dirty = true
		leader[i] = lead


## Whether `side`'s supply reaches sample `i` (always, with no supply linked).
func _connected(side: int, i: int) -> bool:
	if supply == null:
		return true
	return supply.reaches(side, Vector2i((i % cols) * step, (i / cols) * step))


func _sample(cell: Vector2i) -> int:
	return (cell.y / step) * cols + cell.x / step


func influence_at(side: int, cell: Vector2i) -> float:
	return influence[side][_sample(cell)]


## Player influence minus enemy influence.
func net_at(cell: Vector2i) -> float:
	var i: int = _sample(cell)
	return influence[GameMap.Side.PLAYER][i] - influence[GameMap.Side.ENEMY][i]


## Side ahead on the cell, or NO_SIDE.
func leader_at(cell: Vector2i) -> int:
	return leader[_sample(cell)]


func state_at(cell: Vector2i) -> State:
	var i: int = _sample(cell)
	if leader[i] == NO_SIDE:
		return State.NEUTRAL
	return State.CONTROLLED if lead_ticks[i] >= InfluenceRules.CONTROL_TICKS else State.CONTESTED


## Side controlling the cell, or NO_SIDE (neutral or contested).
func controller_at(cell: Vector2i) -> int:
	return leader_at(cell) if state_at(cell) == State.CONTROLLED else NO_SIDE


## The cell seen from `side`: its own zone, the enemy's, or contested
## (neutral or contested).
func zone_at(side: int, cell: Vector2i) -> Zone:
	var c: int = controller_at(cell)
	if c == NO_SIDE:
		return Zone.CONTESTED
	return Zone.OWN if c == side else Zone.ENEMY


## Cells `side` controls.
func controlled_cells(side: int) -> int:
	_recount()
	return _ctrl_cells[side]


## Sum over the cells `side` controls of area (m²) x location value.
func controlled_value(side: int) -> float:
	_recount()
	return _ctrl_value[side]


## Area x location value of the whole map (m²).
func total_value() -> float:
	var v: float = 0.0
	for b: float in _block_value:
		v += b
	return v


func hash_parts() -> Array:
	return [ticks, leader, lead_ticks]


func _recount() -> void:
	if not _totals_dirty:
		return
	_totals_dirty = false
	_ctrl_cells = [0, 0]
	_ctrl_value = [0.0, 0.0]
	for i: int in leader.size():
		if leader[i] != NO_SIDE and lead_ticks[i] >= InfluenceRules.CONTROL_TICKS:
			_ctrl_cells[leader[i]] += _block_cells[i]
			_ctrl_value[leader[i]] += _block_value[i]
