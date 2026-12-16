extends TestCase
## The battle index (docs/core_redesign.md section 3): four capped parts
## summed into −100..+100, and the 60 s hold at ±80 that wins the match.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const SEC: int = Simulation.TICK_RATE


## Every part at `share` of its cap.
func _all(share: float) -> PackedFloat32Array:
	return PackedFloat32Array([share, share, share, share])


## `seconds` once-a-second updates; the side that won, or NO_SIDE.
func _hold(idx: BattleIndex, seconds: int) -> int:
	var won: int = BattleIndex.NO_SIDE
	for i: int in seconds:
		won = idx.advance(SEC)
	return won


func test_each_part_is_capped() -> void:
	var idx: BattleIndex = BattleIndex.new()
	idx.evaluate(PackedFloat32Array([5.0, -5.0, 2.0, -0.5]))
	check_eq(idx.parts, PackedFloat32Array([35.0, -25.0, 20.0, -10.0]), "control ±35, war ±25, supply ±20, objective ±20")
	check_eq(idx.total, 20.0, "sum of the parts")


func test_total_stays_within_100() -> void:
	var idx: BattleIndex = BattleIndex.new()
	idx.evaluate(_all(9.0))
	check_eq(idx.total, 100.0, "every part maxed: +100")
	idx.evaluate(_all(-9.0))
	check_eq(idx.total, -100.0, "and −100 the other way")
	idx.evaluate(_all(0.0))
	check_eq(idx.total, 0.0, "level: 0")


func test_80_held_for_60_seconds_wins() -> void:
	var idx: BattleIndex = BattleIndex.new()
	idx.evaluate(_all(0.8))
	check_eq(idx.total, 80.0, "exactly +80")
	check_eq(_hold(idx, 59), BattleIndex.NO_SIDE, "59 s is not enough")
	check_eq(idx.leader, P, "player holds the lead")
	check_eq(idx.hold_ticks, 59 * SEC, "59 s counted")
	check_eq(idx.advance(SEC), P, "the 60th second wins")


func test_79_never_counts() -> void:
	var idx: BattleIndex = BattleIndex.new()
	idx.evaluate(PackedFloat32Array([0.8, 0.8, 0.8, 0.75]))
	check_eq(_hold(idx, 120), BattleIndex.NO_SIDE, "+79 never wins on the index")
	check_eq(idx.leader, BattleIndex.NO_SIDE, "no lead held")


func test_pulled_back_restarts_the_count() -> void:
	var idx: BattleIndex = BattleIndex.new()
	idx.evaluate(_all(0.9))
	_hold(idx, 50)
	idx.evaluate(_all(0.7))
	check_eq(idx.advance(SEC), BattleIndex.NO_SIDE, "dropped to +70")
	check_eq(idx.hold_ticks, 0, "count cleared")
	idx.evaluate(_all(0.9))
	check_eq(_hold(idx, 59), BattleIndex.NO_SIDE, "back above, 59 s again")
	check_eq(idx.advance(SEC), P, "a fresh 60 s wins")


func test_enemy_wins_at_minus_80() -> void:
	var idx: BattleIndex = BattleIndex.new()
	idx.evaluate(_all(-0.85))
	check_eq(_hold(idx, 59), BattleIndex.NO_SIDE, "59 s")
	check_eq(idx.leader, E, "enemy holds the lead")
	check_eq(idx.advance(SEC), E, "enemy wins")


func test_swinging_across_restarts_for_the_other_side() -> void:
	var idx: BattleIndex = BattleIndex.new()
	idx.evaluate(_all(1.0))
	_hold(idx, 40)
	idx.evaluate(_all(-1.0))
	check_eq(_hold(idx, 59), BattleIndex.NO_SIDE, "the enemy's 60 s start from nothing")
	check_eq(idx.advance(SEC), E, "then the enemy wins")


func test_reset_clears_everything() -> void:
	var idx: BattleIndex = BattleIndex.new()
	idx.evaluate(_all(1.0))
	_hold(idx, 10)
	idx.reset()
	check_eq(idx.total, 0.0, "total")
	check_eq(idx.parts, PackedFloat32Array([0.0, 0.0, 0.0, 0.0]), "parts")
	check_eq(idx.hold_ticks, 0, "hold")
	check_eq(idx.leader, BattleIndex.NO_SIDE, "leader")
