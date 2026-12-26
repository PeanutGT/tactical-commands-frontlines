extends TestCase
## v1.1 keys (docs/core_redesign.md section 12): 1–5 generals' groups, 0 the
## idle slot, F1–F4 hand, F5–F7 skills, Space fires, Z/X/C/V/B the general's
## orders, H, Tab. No key does two jobs.

const P: int = GameMap.Side.PLAYER
const Orders = preload("res://tests/test_group_orders.gd")
const MainScript = preload("res://scripts/main.gd")


func test_number_keys_pick_generals_and_the_idle_slot() -> void:
	check_eq(Hotkeys.general_group(KEY_1), 0, "1 is the first general")
	check_eq(Hotkeys.general_group(KEY_5), 4, "5 is the fifth")
	check_eq(Hotkeys.general_group(KEY_1, true), 5, "Alt+1 is the sixth")
	check_eq(Hotkeys.general_group(KEY_6, true), -1, "Alt+6 is nobody")
	check_eq([Hotkeys.general_key_text(2), Hotkeys.general_key_text(6), Hotkeys.general_key_text(10)], ["3", "Alt＋2", ""], "as shown on the cards")
	check_eq(Hotkeys.general_group(KEY_6), -1, "6 is no general")
	check_eq(Hotkeys.general_group(KEY_0), -1, "0 is the idle slot, not a general")
	check_eq(Hotkeys.IDLE_KEY, KEY_0, "0 is the idle slot")
	check_eq(Hotkeys.control_group(KEY_6), 5, "6-9 stay the player's own control groups")
	check_eq(Hotkeys.control_group(KEY_3), -1, "3 belongs to a general")


func test_order_keys_match_section_12() -> void:
	check_eq(Hotkeys.order_kind(KEY_Z), GroupOrder.Kind.ATTACK, "Z attack")
	check_eq(Hotkeys.order_kind(KEY_X), GroupOrder.Kind.DEFEND, "X defend")
	check_eq(Hotkeys.order_kind(KEY_C), GroupOrder.Kind.SCREEN, "C screen")
	check_eq(Hotkeys.order_kind(KEY_V), GroupOrder.Kind.FLANK, "V flank")
	check_eq(Hotkeys.order_kind(KEY_B), GroupOrder.Kind.STANDBY, "B standby")
	check_eq(Hotkeys.order_kind(KEY_Q), -1, "Q is no general's order")
	check_eq(Hotkeys.skill_slot(KEY_F5), 0, "F5 first skill")
	check_eq(Hotkeys.skill_slot(KEY_F7), 2, "F7 third skill")
	check_eq(Hotkeys.skill_slot(KEY_F4), -1, "F4 is a hand card")


func test_orders_go_to_the_selected_group_else_the_current_one() -> void:
	var sim: Simulation = Orders.make_sim()
	var army: Army = sim.armies[P]
	var units: Array[SimUnit] = Orders.grouped(sim, [UnitType.infantry(), UnitType.infantry()])
	var loose: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(3, 3))
	var ids: PackedInt32Array = PackedInt32Array([units[0].id, units[1].id])
	check_eq(Hotkeys.order_group(army, ids, 3), 0, "selection all in group 0")
	check_eq(Hotkeys.order_group(army, PackedInt32Array(), 3), 3, "nothing selected: the current general")
	check_eq(Hotkeys.order_group(army, PackedInt32Array([units[0].id, loose.id]), 2), 2, "mixed selection: the current general")
	check_eq(Hotkeys.order_group(null, ids, 2), -1, "no army, no orders")


func test_tab_cycles_the_generals() -> void:
	check_eq(Hotkeys.next_general(0, 5), 1, "next")
	check_eq(Hotkeys.next_general(4, 5), 0, "wraps round")
	check_eq(Hotkeys.next_general(2, 0), -1, "no generals")


func test_no_key_does_two_jobs() -> void:
	var seen: Dictionary = {}
	for k: Key in Hotkeys.all_keys():
		check(not seen.has(k), "key %s used twice" % OS.get_keycode_string(k))
		seen[k] = true
	for k: Key in HandBar.SLOT_KEYS:
		check(not seen.has(k), "hand key %s clashes" % OS.get_keycode_string(k))
	for k: Key in [MainScript.TOGGLE_VIEW_KEY, MainScript.SUPPLY_KEY, MainScript.ALERT_KEY, KEY_P, KEY_G, KEY_F, KEY_F10, KEY_W, KEY_A, KEY_S, KEY_D,
			CameraRig3D.TURN_LEFT_KEY, CameraRig3D.TURN_RIGHT_KEY, CameraRig3D.HOME_KEY]:
		check(not seen.has(k), "screen key %s clashes" % OS.get_keycode_string(k))
		seen[k] = true
