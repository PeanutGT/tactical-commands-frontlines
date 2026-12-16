class_name InfluenceMap
extends RefCounted
## Section 4 of docs/core_redesign.md: each side's influence per cell, never
## drawn. Sources push influence that falls off linearly with distance (in
## metres) to nothing at their radius; on each cell the two sides cancel and
## the side left ahead by InfluenceRules.MIN_ADVANTAGE leads there. A lead
## kept for InfluenceRules.CONTROL_TICKS makes the cell controlled; a shorter
## one leaves it contested, and no lead leaves it neutral.
##
## Cost: influence is sampled once per `step` x `step` cells, and the sample
## rows are split into `update_ticks` bands, one refreshed per update(), so
## every sample is refreshed once per `update_ticks` ticks. Pure grid state.

enum State { NEUTRAL, CONTESTED, CONTROLLED }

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

## Cells each sample stands for (fewer on the right and bottom edges).
var _block_cells: PackedInt32Array = PackedInt32Array()
## Area x location value each sample stands for (m²).
var _block_value: PackedFloat64Array = PackedFloat64Array()
var _rows_per_band: int = 1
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
	_block_cells.resize(n)
	for r: int in rows:
		for c: int in cols:
			var bw: int = mini(step, width - c * step)
			var bh: int = mini(step, height - r * step)
			_block_cells[r * cols + c] = bw * bh
	var ones: PackedFloat32Array = PackedFloat32Array()
	ones.resize(width * height)
	ones.fill(1.0)
	set_cell_values(ones)


## Location value of every cell (row-major, width x height).
func set_cell_values(values: PackedFloat32Array) -> void:
	_block_value.resize(cols * rows)
	_block_value.fill(0.0)
	var area: float = tile_m * tile_m
	for y: int in height:
		for x: int in width:
			_block_value[(y / step) * cols + x / step] += values[y * width + x] * area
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
	for i: int in range(r0 * cols, r1 * cols):
		var net: float = p[i] - e[i]
		var lead: int = NO_SIDE
		if net >= InfluenceRules.MIN_ADVANTAGE:
			lead = GameMap.Side.PLAYER
		elif -net >= InfluenceRules.MIN_ADVANTAGE:
			lead = GameMap.Side.ENEMY
		var was_controlled: bool = lead_ticks[i] >= InfluenceRules.CONTROL_TICKS
		if lead == NO_SIDE:
			lead_ticks[i] = 0
		elif lead == leader[i]:
			lead_ticks[i] = mini(lead_ticks[i] + update_ticks, InfluenceRules.CONTROL_TICKS)
		else:
			lead_ticks[i] = update_ticks
		if leader[i] != lead or was_controlled != (lead_ticks[i] >= InfluenceRules.CONTROL_TICKS):
			_totals_dirty = true
		leader[i] = lead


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
