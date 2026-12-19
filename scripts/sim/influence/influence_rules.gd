class_name InfluenceRules
extends RefCounted
## Starting values for the influence map (docs/core_redesign.md section 4).
## All distances are metres and are turned into cells per map.

## Resolution: one influence sample per STEP x STEP cells.
const STEP: int = 2
## Every sample is refreshed once per UPDATE_TICKS ticks; the rows are split
## into that many bands and one band is refreshed each tick.
const UPDATE_TICKS: int = 10
## A side must lead a cell by at least this much to take the lead there,
## and keeps the lead while it stays ahead by HOLD_ADVANTAGE (hysteresis:
## harder to take than to keep, so a front does not flicker).
const MIN_ADVANTAGE: float = 1.0
const HOLD_ADVANTAGE: float = 0.4
## A lead kept this long turns a cell from contested into controlled.
const CONTROL_SEC: float = 20.0
const CONTROL_TICKS: int = int(CONTROL_SEC * Simulation.TICK_RATE)

## Units: strength x weight x share of figures left.
const UNIT_PER_WEIGHT: float = 4.0
const UNIT_RADIUS_M: float = 300.0
## Routing units count for this share.
const UNIT_ROUTING: float = 0.25
## Headquarters.
const HQ_STRENGTH: float = 40.0
const HQ_RADIUS_M: float = 500.0
## Points of interest, for the side holding them.
const POINT_STRENGTH: float = 20.0
const POINT_RADIUS_M: float = 300.0
## Supply trucks.
const TRUCK_STRENGTH: float = 6.0
const TRUCK_RADIUS_M: float = 150.0
## Field works (Works.Type order). Works belong to nobody on the map, so a
## work counts for the side whose nearest unit stands within WORKS_HOLD_M;
## nobody there (or both sides as near) and it counts for nobody.
## Built objects (object cards, FieldObject); a field camp counts as much as
## a held point.
const OBJECT_STRENGTH: float = 8.0
const OBJECT_RADIUS_M: float = 200.0
const CAMP_STRENGTH: float = 20.0
const CAMP_RADIUS_M: float = 300.0
const WORKS_STRENGTH: Array[float] = [0.0, 3.0, 1.0, 8.0, 4.0]
const WORKS_RADIUS_M: float = 80.0
const WORKS_HOLD_M: float = 60.0

## Location value per cell (control area x value): every cell is worth
## VALUE_BASE, a point's cells VALUE_POINT, a bridge's VALUE_BRIDGE, plus
## VALUE_PER_LEVEL per height level.
const VALUE_BASE: float = 1.0
const VALUE_POINT: float = 3.0
const VALUE_BRIDGE: float = 2.0
const VALUE_PER_LEVEL: float = 0.25
