extends TestCase
## Second presses of a number key (DoubleTap).


func test_a_second_press_in_time_is_a_double_tap() -> void:
	var t: DoubleTap = DoubleTap.new()
	check(not t.tap(2, 1000), "first press")
	check(t.tap(2, 1000 + DoubleTap.WITHIN_MS), "second in time")
	check(not t.tap(2, 1100 + DoubleTap.WITHIN_MS), "a third starts over")


func test_another_key_or_too_late_is_not() -> void:
	var t: DoubleTap = DoubleTap.new()
	t.tap(1, 0)
	check(not t.tap(2, 10), "another key")
	check(not t.tap(2, 11 + DoubleTap.WITHIN_MS), "too late")
