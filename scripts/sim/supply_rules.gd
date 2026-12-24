class_name SupplyRules
extends RefCounted
## Starting values for supply, the shared cost map and their timing
## (docs/core_redesign.md section 11, docs/soldiers_supply.md). Distances are
## metres; supply amounts are plain numbers with no unit.

## Cost of crossing one metre of each Terrain.Type (enum order: plain,
## forest, road, water, building, point, enemy spawn, player spawn, HQ,
## bridge, ford, rubble, felled woods, marsh, crops, mud, sand). Roads and bridges are cheap, plain ground costs 1, woods
## more, rivers far more. A broken bridge turns into water.
const TERRAIN_COST: Array[float] = [1.0, 2.0, 0.5, 8.0, 1.5, 1.0, 1.0, 1.0, 1.0, 0.5, 2.5, 1.5, 1.4, 2.5, 1.1, 1.6, 1.3]
## Extra cost per metre for each height level (hills and mountains).
const HEIGHT_COST_PER_LEVEL: float = 0.5
## A coarse cell holding any road or bridge costs no more than this: the
## road runs through it.
const ROAD_THROUGH_COST: float = 0.5

## Supply falls by this much per metre of cost-weighted distance from its
## source (plain ground: 0.1 per metre, so 10 per 100 m).
const FALLOFF_PER_M: float = 0.1
## Supply at each kind of source. The spawn zone counts as the HQ.
const HQ_SUPPLY: float = 100.0
const CAMP_SUPPLY: float = 50.0
const POINT_SUPPLY: float = 30.0
const TRUCK_SUPPLY: float = 30.0
## Cells along a convoy's route (the road it drives) also carry supply.
const ROUTE_SUPPLY: float = 16.0
## A cell with at least this much supply is in supply range (units there
## regain organization, fire at full strength and may be reinforced).
const IN_SUPPLY_MIN: float = 10.0
## A group's extra supply range (補給 plan, logistics: +50% and so on) is
## that share of this many metres past the edge of its supply range.
const STRETCH_BASE_M: float = 150.0

## The supply field is worked out again every PERIOD_SEC; each pass is
## spread over ticks, POPS_PER_TICK coarse cells taken off the queue a tick
## (both sides together), so no single tick pays for all of it.
const PERIOD_SEC: float = 2.0
const PERIOD_TICKS: int = int(PERIOD_SEC * Simulation.TICK_RATE)
const POPS_PER_TICK: int = 1500
