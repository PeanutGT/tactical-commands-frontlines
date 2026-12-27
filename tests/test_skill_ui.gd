extends TestCase
## Deploy orders and skill cards on screen (section 7): the hand bar's
## always-there orders on F5–F7 and the deploy order's unit picker.

const P: int = GameMap.Side.PLAYER
const LINEUP: Array[StringName] = [&"helan_ce", &"cen_wujiu", &"qi_yunshu", &"yan_huaijin"]


func _sim() -> Simulation:
	var rows: Array[String] = []
	rows.append("pppp" + ".".repeat(26))
	rows.append("pppp" + ".".repeat(26))
	for i: int in 6:
		rows.append(".".repeat(30))
	rows.append(".".repeat(26) + "eeee")
	var map: GameMap = map_from_rows(rows)
	map.config.weight_cap = 40
	map.config.hand_size = 4
	map.config.supply_cap = 30
	var sim: Simulation = Simulation.new(map, 4)
	sim.setup_side(P, DeckStore.starter(8), DeployOrder.default_roster())
	sim.setup_army(P, LINEUP)
	return sim


func test_hand_bar_offers_three_orders_and_the_skill_hand() -> void:
	var sim: Simulation = _sim()
	var bar: HandBar = (load("res://scenes/ui/hand_bar.tscn") as PackedScene).instantiate() as HandBar
	# The runner's tree has not started, so the bar is made ready by hand.
	bar.request_ready()
	bar.notification(Node.NOTIFICATION_READY)
	bar._sim = sim
	check_eq(HandBar.DEPLOY_KEYS, [KEY_F5, KEY_F6, KEY_F7] as Array[Key], "on F5–F7")
	for i: int in 3:
		check(bar._pick_up(HandBar.DEPLOY_SLOT + i), "order %d can be picked up" % i)
		check_eq(bar.drag_card(), Card.deploy_ids()[i], "the right one")
	bar._end_drag()
	check_eq(bar.drag_card(), SideState.EMPTY, "put down")
	check(bar._pick_up(0), "a skill card too")
	check_eq(bar.drag_card(), sim.sides[P].hand[0], "from the hand")
	bar.free()


func test_card_keys_do_nothing_while_the_hand_is_hidden() -> void:
	var bar: HandBar = (load("res://scenes/ui/hand_bar.tscn") as PackedScene).instantiate() as HandBar
	bar.request_ready()
	bar.notification(Node.NOTIFICATION_READY)
	bar._sim = _sim()
	bar.visible = false
	for k: Key in HandBar.SLOT_KEYS + HandBar.DEPLOY_KEYS:
		var key: InputEventKey = InputEventKey.new()
		key.physical_keycode = k
		key.pressed = true
		bar._unhandled_key_input(key)
		check_eq(bar.dragging_slot, -1, "%s picks nothing up" % OS.get_keycode_string(k))
	bar.free()


func test_picker_lists_what_was_brought() -> void:
	var sim: Simulation = _sim()
	var s: SideState = sim.sides[P]
	s.hand = [&"deploy_heavy", SideState.EMPTY] as Array[StringName]
	s.supply = 20.0
	var opts: Array = DeployPicker.options(sim, P, 0, &"deploy_heavy", Vector2i(1, 1), 0)
	var ids: Array = opts.map(func(o: Array) -> StringName: return o[0])
	check_eq(ids.size(), DeployOrder.PICKS, "all four heavy units")
	var light: Array = DeployPicker.options(sim, P, 0, &"deploy_light", Vector2i(1, 1), Army.IDLE).map(func(o: Array) -> StringName: return o[0])
	check_eq(light.size(), DeployOrder.PICKS, "the idle slot: the four that were brought")
	for o: Array in opts:
		if o[0] == &"breakthrough_tank":
			check_eq(o[1], Simulation.Deploy.OK, "a breakthrough tank fits")
	for i: int in 12:
		sim.armies[P].assign(sim.spawn(UnitType.of(&"scout_car"), P, Vector2i(2, 2)), 4, 0)
	for o: Array in DeployPicker.options(sim, P, 0, &"deploy_heavy", Vector2i(1, 1), 4):
		check(o[1] != Simulation.Deploy.BAD_UNIT, "a group of twelve still takes %s" % o[0])
