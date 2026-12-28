class_name BattleRules
extends RefCounted
## Starting values for the two ways to win (VictoryScore) and the match phases
## (docs/core_redesign.md sections 2 and 3). Distances are metres.

## 據點戰線: holding this share of the map's point value for WIN_HOLD_SEC
## wins. On every map with point values a side that takes all the neutral
## points has about 75%, so it needs one of the enemy's own as well.
const WIN_SHARE: float = 0.8
const WIN_HOLD_SEC: float = 300.0
const WIN_HOLD_TICKS: int = int(WIN_HOLD_SEC * Simulation.TICK_RATE)
## Below the line the count runs back at this share of the speed it runs up.
const HOLD_BACK_RATE: float = 0.5
## 雙方士氣: what each side starts with, what it loses for each supply of
## value lost (Battle.lost_value), and a minute at a point share 100% behind.
const MORALE_START: float = 1000.0
const MORALE_PER_VALUE: float = 2.0
const MORALE_DRAIN_PER_MIN: float = 20.0
## Down to this a side is about to lose: an event, and the AI's last throw.
const MORALE_LOW: float = 250.0

## Phases. Deploy: the score stands still. Engage: it counts, to the end of
## the match (no time limit: Peanut). The HQs can be hit all along; what
## stands round them guards them (HqDefence).
const DEPLOY_SEC: float = 180.0

## Recent events kept for the panel.
const EVENTS_KEPT: int = 6
## The results screen's timeline: a sample this often (seconds), and at most this many events of the match.
const TIMELINE_SEC: int = 5
const TIMELINE_EVENTS_KEPT: int = 400
## A destroyed object counts its card's cost, a blueprint this share of it.
const BLUEPRINT_VALUE_SHARE: float = 0.5
