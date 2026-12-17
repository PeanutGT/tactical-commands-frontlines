extends TestCase
## Same seed and orders, same battle.

const SquadsTest = preload("res://tests/test_squads.gd")


func _battle(seed_value: int) -> int:
	var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), seed_value)
	var a: Squad = w.add_squad(GameMap.Side.PLAYER, Vector2(100.0, 150.0), 9, true, true)
	var b: Squad = w.add_squad(GameMap.Side.PLAYER, Vector2(100.0, 250.0), 9, true, true)
	var c: Squad = w.add_squad(GameMap.Side.ENEMY, Vector2(700.0, 200.0), 9, true, true)
	w.add_vehicle(GameMap.Side.ENEMY, Vector2(720.0, 260.0))
	w.order_move(a, Vector2(450.0, 150.0))
	w.order_move(b, Vector2(450.0, 250.0))
	w.order_move(c, Vector2(500.0, 200.0))
	SquadsTest.run(w, 60.0)
	return w.state_hash()


func test_same_seed_same_result() -> void:
	check_eq(_battle(42), _battle(42), "replays exactly")


func test_different_seed_different_result() -> void:
	check(_battle(42) != _battle(43), "seed matters")
