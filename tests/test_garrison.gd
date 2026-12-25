extends TestCase
## Infantry in buildings: a squad ordered into a house walks to it and fights
## from inside, out of every side of it; the house shelters the men from
## bullets and shells until it comes down on them. One squad to a building.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const MPC: float = 20.0
## House A is x 12-13, y 4-5; house B x 12-13, y 8-9.
const ROWS: Array[String] = [
	"pp............................ee",
	"pp............................ee",
	"................................",
	"................................",
	"............##..................",
	"............##..................",
	"................................",
	"................................",
	"............##..................",
	"............##..................",
	"................................",
	"................................",
]
const HOUSE: Vector2i = Vector2i(12, 4)
const OTHER: Vector2i = Vector2i(12, 8)


func _sim() -> Simulation:
	var map: GameMap = map_from_rows(ROWS)
	map.config.weight_cap = 60
	return Simulation.new(map, 3)


func _squad(sim: Simulation, cell: Vector2i, side: int = P, card: StringName = &"infantry") -> Squad:
	return sim.field_card(card, side, cell) as Squad


func _step(sim: Simulation, sec: float) -> void:
	for i: int in roundi(sec * Simulation.TICK_RATE):
		sim.step()


func _enter(sim: Simulation, sq: Squad, cell: Vector2i = HOUSE) -> void:
	sim.issue(SimCommand.garrison(sq.side, PackedInt32Array([sq.id]), cell))


## A squad already inside `cell`'s building, every man at his place.
func _inside(sim: Simulation, cell: Vector2i = HOUSE, side: int = P) -> Squad:
	var sq: Squad = _squad(sim, cell + Vector2i(-1, 0), side)
	_enter(sim, sq, cell)
	_step(sim, 25.0)
	return sq


func _men_in(sim: Simulation, sq: Squad, cell: Vector2i) -> int:
	var b: Scenery.Building = sim.scenery.building_on(cell)
	var n: int = 0
	for s: Soldier in sq.soldiers:
		if s.is_ok() and b.rect.has_point(sim.map.cell_of_m(s.ground_pos())):
			n += 1
	return n


func test_a_squad_walks_to_the_house_and_goes_in() -> void:
	var sim: Simulation = _sim()
	var sq: Squad = _squad(sim, Vector2i(5, 5))
	_enter(sim, sq)
	_step(sim, 3.0)
	check(sq.housed == null and not SquadLeader.idle(sq), "still on its way")
	_step(sim, 60.0)
	check(sq.housed == sim.scenery.building_on(HOUSE), "in the house")
	check_eq(_men_in(sim, sq, HOUSE), sq.soldiers.size(), "every man inside")
	check(sim.armies[P] == null or sim.armies[P].is_manual(sq.id), "under the player's orders")


func test_a_move_order_takes_it_out_again() -> void:
	var sim: Simulation = _sim()
	var sq: Squad = _inside(sim)
	check(sq.housed != null, "inside first")
	sim.issue(SimCommand.move(P, PackedInt32Array([sq.id]), Vector2i(20, 2)))
	_step(sim, 60.0)
	check(sq.housed == null, "out")
	check_eq(_men_in(sim, sq, HOUSE), 0, "nobody left behind")
	check(sq.center.distance_to(Vector2(20.5, 2.5) * MPC) < 30.0, "where it was sent: %s" % (sq.center / MPC))


func test_the_way_out_button_and_stop() -> void:
	var sim: Simulation = _sim()
	var sq: Squad = _inside(sim)
	sim.issue(SimCommand.stop(P, PackedInt32Array([sq.id])))
	sim.issue(SimCommand.hold(P, PackedInt32Array([sq.id])))
	_step(sim, 3.0)
	check(sq.housed != null, "stop and hold keep it in the house")
	sim.issue(SimCommand.unload(P, PackedInt32Array([sq.id])))
	_step(sim, 20.0)
	check(sq.housed == null, "out")
	check_eq(_men_in(sim, sq, HOUSE), 0, "all of them")


func test_one_squad_to_a_building_the_next_takes_the_one_nearby() -> void:
	var sim: Simulation = _sim()
	var a: Squad = _squad(sim, Vector2i(9, 4))
	var b: Squad = _squad(sim, Vector2i(9, 7))
	var c: Squad = _squad(sim, Vector2i(8, 9))
	sim.issue(SimCommand.garrison(P, PackedInt32Array([a.id, b.id, c.id]), HOUSE))
	_step(sim, 50.0)
	check(a.housed == sim.scenery.building_on(HOUSE), "the nearest squad gets the house clicked")
	check(b.housed == sim.scenery.building_on(OTHER), "the next the empty one beside it")
	check(c.housed == null, "no room for the third")
	check(c.center.distance_to(Vector2(HOUSE) * MPC) < 80.0, "it waits close by: %s" % (c.center / MPC))


func test_nobody_enters_a_house_the_enemy_holds() -> void:
	var sim: Simulation = _sim()
	var foe: Squad = _inside(sim, HOUSE, E)
	check(foe.housed != null, "the enemy is in")
	check(not Garrison.is_free(sim.soldier_world, sim.scenery.building_on(HOUSE)), "taken")
	var sq: Squad = _squad(sim, Vector2i(7, 9))
	_step(sim, 1.0)
	sim.issue(SimCommand.garrison(P, PackedInt32Array([sq.id]), HOUSE))
	sim.step()
	check(sq.house_target != sim.scenery.building_on(HOUSE), "not that one")


func test_vehicles_only_drive_up() -> void:
	var sim: Simulation = _sim()
	var tank: CombatVehicle = sim.field_card(&"tank", P, Vector2i(5, 5)) as CombatVehicle
	sim.issue(SimCommand.garrison(P, PackedInt32Array([tank.id]), HOUSE))
	_step(sim, 1.0)
	check(tank.moving or tank.needs_path, "it moves there")


func test_they_see_and_shoot_out_of_every_side() -> void:
	for from: Vector2i in [Vector2i(5, 5), Vector2i(20, 4), Vector2i(13, 0), Vector2i(12, 7)]:
		var sim: Simulation = _sim()
		var sq: Squad = _inside(sim)
		var foe: Squad = _squad(sim, from, E)
		_step(sim, 2.0)
		check(sim.vision.sees_id(P, foe.id, E), "sees the enemy at %s" % from)
		check(sq.in_contact, "and fights it, %s" % from)
		check(sim.vision.sees_id(E, sq.id, P) == true, "who sees the house is held, %s" % from)
		check(foe.in_contact, "and shoots back, %s" % from)


func test_a_house_still_hides_what_is_behind_it() -> void:
	var sim: Simulation = _sim()
	var world: SoldierWorld = sim.squad_world()
	check(not world.line_of_sight(Vector2(9.5, 4.5) * MPC, Vector2(16.5, 4.5) * MPC), "nobody sees through it")
	check(world.line_of_sight(Vector2(13.5, 4.5) * MPC, Vector2(9.5, 4.5) * MPC), "from its far rooms one does")
	check(not world.line_of_sight(Vector2(12.5, 4.5) * MPC, Vector2(12.5, 11.5) * MPC), "but not through the next house")


## Share of a player squad left after `sec` of fire from an enemy squad.
func _left(housed: bool, seed_value: int, sec: float) -> float:
	var map: GameMap = map_from_rows(ROWS)
	map.config.weight_cap = 60
	var sim: Simulation = Simulation.new(map, seed_value)
	var sq: Squad = _inside(sim) if housed else _squad(sim, Vector2i(12, 2))
	_squad(sim, Vector2i(22, 5) if housed else Vector2i(22, 2), E)
	_step(sim, sec)
	return sq.strength()


func test_walls_keep_bullets_off() -> void:
	var inside: float = 0.0
	var open: float = 0.0
	for s: int in 6:
		inside += _left(true, 10 + s, 30.0) / 6.0
		open += _left(false, 10 + s, 30.0) / 6.0
	check(inside > open + 0.1, "in the house %.2f left, in the open %.2f" % [inside, open])


func test_a_shell_bursts_on_the_wall_and_wears_it() -> void:
	var sim: Simulation = _sim()
	var sq: Squad = _inside(sim)
	var tank: CombatVehicle = sim.field_card(&"tank", E, Vector2i(22, 5)) as CombatVehicle
	var b: Scenery.Building = sim.scenery.building_on(HOUSE)
	_step(sim, 25.0)
	check(tank != null and b.hp < b.max_hp, "the house takes the tank's shells: %.0f of %.0f" % [b.hp, b.max_hp])
	check(sq.is_alive(), "it shelters them for a while")


func test_a_falling_house_hurts_those_inside() -> void:
	var sim: Simulation = _sim()
	var sq: Squad = _inside(sim)
	sim.scenery.damage_cell(HOUSE, 100000.0)
	_step(sim, 1.0)
	check(sq.housed == null, "no house left")
	check_eq(sim.map.terrain_at(HOUSE), Terrain.Type.RUBBLE, "rubble")
	var hurt: float = 0.0
	for s: Soldier in sq.soldiers:
		hurt += SoldierRules.SOLDIER_HP - s.hp
	check(hurt > 0.3 * SoldierRules.SOLDIER_HP * sq.soldiers.size(), "badly hurt: %.0f" % hurt)
	sim.issue(SimCommand.move(P, PackedInt32Array([sq.id]), Vector2i(20, 2)))
	_step(sim, 60.0)
	if sq.is_alive():
		check(sq.anchor.distance_to(Vector2(20.5, 2.5) * MPC) < 40.0, "the rest can walk away")


func test_a_house_that_falls_on_the_way_there_calls_it_off() -> void:
	var sim: Simulation = _sim()
	var sq: Squad = _squad(sim, Vector2i(3, 5))
	_enter(sim, sq)
	_step(sim, 2.0)
	sim.scenery.damage_cell(HOUSE, 100000.0)
	_step(sim, 60.0)
	check(sq.housed == null and sq.house_target == null, "nothing to go into")
	check(SquadLeader.idle(sq), "and it does not wait for it")


func test_squads_inside_do_not_build_or_dig() -> void:
	var sim: Simulation = _sim()
	var sq: Squad = _inside(sim)
	var bp: SimUnit = ObjectWorks.place(sim, P, &"obj_wire", Vector2i(11, 4))
	var left: float = bp.build_left
	_step(sim, 2.0)
	check_eq(bp.build_left, left, "they stay at the windows")
	sim.issue(SimCommand.build(P, PackedInt32Array([sq.id]), Vector2i(10, 4), Vector2i(10, 4), Works.Type.TRENCH))
	_step(sim, 1.0)
	check(sq.housed == null, "ordered to dig, they come out")


func test_supply_and_points_count_them() -> void:
	var sim: Simulation = _sim()
	var sq: Squad = _inside(sim)
	check(sim.world_supplied(sq), "in supply like anyone by the house")
	check(sim._world_presence().size() == 1, "and there for the points")


func test_same_orders_same_match() -> void:
	var hashes: Array[int] = []
	for k: int in 2:
		var sim: Simulation = _sim()
		var sq: Squad = _squad(sim, Vector2i(9, 5))
		_enter(sim, sq)
		_squad(sim, Vector2i(24, 5), E)
		_step(sim, 40.0)
		hashes.append(sim.state_hash())
	check_eq(hashes[0], hashes[1], "replays alike")


# --- Generals ---

func test_a_general_defending_puts_squads_into_houses_close_by() -> void:
	var sim: Simulation = _sim()
	sim.map.config.weight_cap = 40
	check_eq(sim.setup_army(P, [&"helan_ce", &"cen_wujiu", &"qi_yunshu", &"yan_huaijin", &"su_jiyue"], PackedInt32Array([20, 5, 5, 5, 5])), Army.Setup.OK, "line-up")
	var sq: Squad = sim.field_card(&"infantry", P, Vector2i(6, 6), 0) as Squad
	sim.issue(SimCommand.group_order(P, 0, GroupOrder.Kind.DEFEND, Vector2i(14, 6)))
	_step(sim, 60.0)
	check(sq.housed != null, "in a house by the point it holds")
	var was: Scenery.Building = sq.housed
	_step(sim, 20.0)
	check(sq.housed == was, "and stays there")
	sim.issue(SimCommand.group_order(P, 0, GroupOrder.Kind.ATTACK, Vector2i(25, 6)))
	_step(sim, 20.0)
	check(sq.housed == null, "comes out to attack")


# --- The player's side of it ---

func test_a_right_click_on_a_house_sends_infantry_in() -> void:
	var sim: Simulation = _sim()
	var sq: Squad = _squad(sim, Vector2i(9, 5))
	var ctl: SelectionController = preload("res://tests/test_squads_in_match.gd").new()._ctl(sim)
	var view: WorldView = preload("res://tests/test_control_feedback.gd").PlainView.new()
	ctl.view = view
	ctl.select_ids(PackedInt32Array([sq.id]))
	check(ctl.action_state(&"unload")[0] != "", "nothing to leave yet")
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	click.position = Vector2(12.5, 5.5) * float(ctl._style.cell_px)
	ctl._hold_order(click, false)
	ctl._give_held_order()
	check_eq(sim.pending(P)[0].kind, SimCommand.Kind.GARRISON, "goes in")
	check_eq(PendingOrders.routes(sim, P)[sq.id][0], Vector3(12.5, 5.5, 0.0), "shown while the clock stands still")
	_step(sim, 30.0)
	check_eq(MemberStatus.of_squad(sq, MPC).doing, MemberStatus.Doing.HOUSED, "said on its card")
	check_eq(ctl.action_state(&"unload"), ["", false, "離開建築"], "the way out")
	ctl.do_action(&"unload")
	check_eq(sim.pending(P)[0].kind, SimCommand.Kind.UNLOAD, "asked for")
	ctl._layer.free()
	ctl.free()
