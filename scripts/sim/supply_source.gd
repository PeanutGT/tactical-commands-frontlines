class_name SupplySource
extends RefCounted
## One place that hands out supply (docs/core_redesign.md section 11): an HQ
## or spawn zone, a field camp, a held point, a supply truck or a cell of a
## convoy's route. `supply` is what it has on its own cell; it falls by
## SupplyRules.FALLOFF_PER_M per metre of cost-weighted ground from there.

var side: int = GameMap.Side.PLAYER
var cell: Vector2i = Vector2i.ZERO
var supply: float = 0.0


static func make(p_side: int, p_cell: Vector2i, p_supply: float) -> SupplySource:
	var s: SupplySource = SupplySource.new()
	s.side = p_side
	s.cell = p_cell
	s.supply = p_supply
	return s
