class_name ResultText
extends RefCounted
## Why the match ended, in one short line for the results screen.


## `winner` is a GameMap.Side or Simulation.DRAW.
static func reason(end: Simulation.End, winner: int) -> String:
	var draw: bool = winner == Simulation.DRAW
	match end:
		Simulation.End.POINTS:
			return "%s守住據點 %d 分鐘" % [SideNames.of(winner), roundi(BattleRules.WIN_HOLD_SEC / 60.0)]
		Simulation.End.MORALE:
			return "雙方士氣同時歸零" if draw else "%s士氣歸零" % SideNames.of(1 - winner)
		Simulation.End.HQ_DESTROYED:
			return "雙方總部同時被摧毀" if draw else "%s總部被摧毀" % SideNames.of(1 - winner)
		Simulation.End.TIME:
			return "時間到，平手" if draw else "時間到，%s領先" % SideNames.of(winner)
	return ""
