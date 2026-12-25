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
## counts. Decisive: shields drop, from DECISIVE_SEC on or once enemy
## fighting units have stayed within HQ_APPROACH_M of either HQ for
## HQ_APPROACH_HOLD_SEC on end after deployment (task 11 balance, was any
## enemy within 300 m: on 河城 and 高台 that dropped the shields around
## minute 4 and most matches ended by HQ in 6–9 minutes).
const DEPLOY_SEC: float = 180.0
## Matches have no time limit (Peanut); most AI matches end within minutes of
## the shields dropping, so this sets how long a match is (was 12 minutes).
const DECISIVE_SEC: float = 1440.0
const HQ_APPROACH_M: float = 150.0
const HQ_APPROACH_HOLD_SEC: int = 30

## Control level shown on the panel instead of a number: the control part
## (of CAPS[CONTROL]) from which 略優 / 優勢 / 大優 show. Dropping back a level
## takes CONTROL_LEVEL_SLACK more, so a level at its edge does not flicker.
const CONTROL_LEVEL_FROM: Array[float] = [5.0, 15.0, 25.0]
const CONTROL_LEVEL_SLACK: float = 1.0

## Control: area x location value controlled (InfluenceMap), the lead over
## the enemy as a share of the whole map's value; this share maxes it out.
const CONTROL_FULL_SHARE: float = 0.3
## War: soldier value lost, enemy minus own; this much maxes it out. A
## soldier (or vehicle) is worth its card's cost over the card's figures
## (Battle.soldier_value) and counts once it is down.
const WAR_FULL_VALUE: float = 40.0
## Supply, three terms, own minus enemy:
## SUPPLY_RATIO_WEIGHT x share of a side's strength in its supply range,
## SUPPLY_LINK_WEIGHT x share of its held points linked to its rear over
## ground the other side does not control (Battle.linked_share), and
## SUPPLY_TRUCK_WEIGHT x supply trucks lost (enemy minus own, over
## SUPPLY_TRUCK_FULL).
const SUPPLY_RATIO_WEIGHT: float = 0.5
const SUPPLY_LINK_WEIGHT: float = 0.2
const SUPPLY_TRUCK_WEIGHT: float = 0.3
const SUPPLY_TRUCK_FULL: float = 3.0
## Objective: key sites held (bridges by influence control of most of their
## cells, points of interest on high ground by capture), own minus enemy, over
## all key sites. A point counts as high ground at this height level or above.
const HIGH_GROUND_LEVEL: int = 1

## Recent events kept for the panel.
const EVENTS_KEPT: int = 6
## The results screen's timeline: a sample of the index this often (seconds)
## from the end of deployment, and at most this many events of the match.
const TIMELINE_SEC: int = 5
const TIMELINE_EVENTS_KEPT: int = 400
## War: a destroyed object counts its card's cost, a blueprint this share of it.
const BLUEPRINT_VALUE_SHARE: float = 0.5
