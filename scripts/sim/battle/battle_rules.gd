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

## Phases. Deploy: HQs shielded, the score stands still. Engage: it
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

## Recent events kept for the panel.
const EVENTS_KEPT: int = 6
## The results screen's timeline: a sample this often (seconds), and at most this many events of the match.
const TIMELINE_SEC: int = 5
const TIMELINE_EVENTS_KEPT: int = 400
## A destroyed object counts its card's cost, a blueprint this share of it.
const BLUEPRINT_VALUE_SHARE: float = 0.5
