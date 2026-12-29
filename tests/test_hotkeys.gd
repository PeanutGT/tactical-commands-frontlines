extends TestCase
## v1.1 keys (docs/core_redesign.md section 12): 1–9 groups, 0 the idle
## slot, F1–F4 hand, F5–F7 deploy orders, Z/X/C/V/Y the group's
## orders, H, Tab. No key does two jobs.

const P: int = GameMap.Side.PLAYER
const Orders = preload("res://tests/test_group_orders.gd")
const MainScript = preload("res://scripts/main.gd")


func test_number_keys_pick_groups_and_the_idle_slot() -> void:
	check_eq(Hotkeys.group(KEY_1), 0, "1 is the first group")
	check_eq(Hotkeys.group(KEY_9), GeneralRules.MAX_GROUPS - 1, "9 the last")
	check_eq(Hotkeys.group(KEY_0), -1, "0 is the idle slot, not a group")
	check_eq(Hotkeys.IDLE_KEY, KEY_0, "0 is the idle slot")


func test_order_keys_match_section_12() -> void:
	check_eq(Hotkeys.order_kind(KEY_Z), GroupOrder.Kind.ATTACK, "Z attack")
	check_eq(Hotkeys.order_kind(KEY_X), GroupOrder.Kind.DEFEND, "X defend")
	check_eq(Hotkeys.order_kind(KEY_C), GroupOrder.Kind.SCREEN, "C screen")
	check_eq(Hotkeys.order_kind(KEY_V), GroupOrder.Kind.FLANK, "V flank")
	check_eq(Hotkeys.order_kind(KEY_Y), GroupOrder.Kind.STANDBY, "Y standby")
	check_eq(Hotkeys.order_kind(KEY_B), -1, "B builds")
	check_eq(Hotkeys.order_kind(KEY_Q), -1, "Q is no order")


func test_orders_go_to_the_selected_group_else_the_current_one() -> void:
	var sim: Simulation = Orders.make_sim()
	var army: Army = sim.armies[P]
	var units: Array[SimUnit] = Orders.grouped(sim, [UnitType.infantry(), UnitType.infantry()])
	var loose: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(3, 3))
	var ids: PackedInt32Array = PackedInt32Array([units[0].id, units[1].id])
	check_eq(Hotkeys.order_group(army, ids, 3), 0, "selection all in group 0")
	check_eq(Hotkeys.order_group(army, PackedInt32Array(), 3), 3, "nothing selected: the current group")
	check_eq(Hotkeys.order_group(army, PackedInt32Array([units[0].id, loose.id]), 2), 2, "mixed selection: the current group")
	check_eq(Hotkeys.order_group(null, ids, 2), -1, "no army, no orders")


func test_tab_goes_round_the_groups_in_use() -> void:
	var used: Array[int] = [0, 2, 5]
	check_eq(Hotkeys.next_group(0, used), 2, "skips the empty one")
	check_eq(Hotkeys.next_group(5, used), 0, "wraps round")
	check_eq(Hotkeys.next_group(1, used), 2, "from an empty one")
	check_eq(Hotkeys.next_group(2, [] as Array[int]), -1, "no groups")


func test_no_key_does_two_jobs() -> void:
	var seen: Dictionary = {}
	for k: Key in Hotkeys.all_keys():
		check(not seen.has(k), "key %s used twice" % OS.get_keycode_string(k))
		seen[k] = true
	for k: Key in HandBar.SLOT_KEYS:
		check(not seen.has(k), "hand key %s clashes" % OS.get_keycode_string(k))
	for k: Key in [MainScript.TOGGLE_VIEW_KEY, MainScript.SUPPLY_KEY, MainScript.ALERT_KEY, MainScript.FIT_KEY, MainScript.DEBUG_KEY, MainScript.PANELS_KEY, KEY_P, KEY_G, KEY_F10, KEY_W, KEY_A, KEY_S, KEY_D,
			CameraRig3D.TURN_LEFT_KEY, CameraRig3D.TURN_RIGHT_KEY, CameraRig3D.HOME_KEY]:
		check(not seen.has(k), "screen key %s clashes" % OS.get_keycode_string(k))
		seen[k] = true
