extends TestCase
## 防空車 and 架橋車 cannot be brought to a battle (DeployOrder.SHELVED).


func test_nobody_can_pick_them() -> void:
	for id: StringName in DeployOrder.SHELVED:
		check_eq(DeployOrder.order_for(id), &"", "%s: no order" % id)
		check(not BattleSetup.unit_ids().has(id), "%s: not in the setup" % id)
	for order: StringName in Card.deploy_ids():
		var types: Array[StringName] = DeployOrder.class_types(order)
		check(types.size() >= DeployOrder.PICKS, "%s still has enough types: %s" % [order, types])


func test_a_saved_roster_with_them_is_mended() -> void:
	var old: Dictionary[StringName, Array] = DeployOrder.default_roster()
	old[&"deploy_medium"] = [&"aa_vehicle", &"spg", &"bridge_layer", &"ifv"]
	check(DeployOrder.validate_roster(old) != "", "no longer legal")
	var now: Dictionary[StringName, Array] = DeployOrder.mended_roster(old)
	check_eq(DeployOrder.validate_roster(now), "", "legal again")
	check(now[&"deploy_medium"].has(&"spg") and now[&"deploy_medium"].has(&"ifv"), "the rest is kept")


func test_the_ai_never_brings_them() -> void:
	for s: int in 40:
		var l: Loadout = AiLoadout.make(GeneralCatalog.shared(), 8, s)
		check_eq(DeployOrder.validate_roster(l.roster), "", "legal, seed %d" % s)
