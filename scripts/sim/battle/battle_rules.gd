class_name BattleRules
extends RefCounted
## Starting values for the battle index and the match phases
## (docs/core_redesign.md sections 2 and 3). Distances are metres.

## Battle index parts (BattleIndex.Part order) and their caps.
const CAPS: Array[float] = [35.0, 25.0, 20.0, 20.0]
const MAX_INDEX: float = 100.0
## Holding the index at or past ±WIN_INDEX for WIN_HOLD_SEC wins.
const WIN_INDEX: float = 80.0
const WIN_HOLD_SEC: float = 60.0
const WIN_HOLD_TICKS: int = int(WIN_HOLD_SEC * Simulation.TICK_RATE)

## Phases. Deploy: HQs shielded, the index stays at 0. Engage: the index
## counts. Decisive: shields drop, from DECISIVE_SEC on or once an enemy
## fighting unit comes within HQ_APPROACH_M of either HQ after deployment.
const DEPLOY_SEC: float = 180.0
const DECISIVE_SEC: float = 720.0
const HQ_APPROACH_M: float = 300.0

## Control: area x location value controlled (InfluenceMap), the lead over
## the enemy as a share of the whole map's value; this share maxes it out.
const CONTROL_FULL_SHARE: float = 0.3
## War: card cost x strength lost, enemy minus own; this much maxes it out.
const WAR_FULL_VALUE: float = 40.0
## Supply: SUPPLY_RATIO_WEIGHT x (share of a side's strength in supply range,
## own minus enemy) + SUPPLY_TRUCK_WEIGHT x (supply trucks the enemy lost
## minus own, over SUPPLY_TRUCK_FULL).
const SUPPLY_RATIO_WEIGHT: float = 0.7
const SUPPLY_TRUCK_WEIGHT: float = 0.3
const SUPPLY_TRUCK_FULL: float = 3.0
## Objective: key sites held (bridges by influence control of most of their
## cells, points of interest on high ground by capture), own minus enemy, over
## all key sites. A point counts as high ground at this height level or above.
const HIGH_GROUND_LEVEL: int = 1

## Recent events kept for the panel.
const EVENTS_KEPT: int = 6
