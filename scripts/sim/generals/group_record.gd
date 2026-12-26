class_name GroupRecord
extends RefCounted
## One general's group over the match, for the results screen
## (docs/core_redesign.md section 9): units it destroyed and lost, seconds it
## stood on its own side's controlled ground after deployment, and the times
## its general reported supply cut. Counted by the simulation; the rules never
## read it back.

## Somebody has been in it.
var used: bool = false
## Enemy units destroyed by a member of this group (buildings not counted).
var kills: int = 0
## Members destroyed while in this group.
var losses: int = 0
## Seconds after deployment the group's centre stood on ground its side controls.
var control_sec: int = 0
## 補給斷 reports from its general (GroupReport.Kind.SUPPLY_CUT).
var supply_cuts: int = 0
