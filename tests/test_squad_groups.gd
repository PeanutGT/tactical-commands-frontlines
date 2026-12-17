extends TestCase
## Groups by squad (docs/core_redesign.md sections 5, 6 and 10): in the
## individual-soldier world a general's group holds squads and single
## vehicles. Weight caps per group under the map's cap, the idle slot, free
## moves between them with the 5 s settling wait, formation bonuses counted
## in squads and vehicles, the general's passive and traits stacking on top,
## and the five-general line-up that needs someone carrying engineers.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const SEC: int = SoldierRules.TICK_RATE
## 賀蘭策 (armour: armour +10% speed; 冒進 +15% speed, +10% damage taken),
## 岑無咎 (guerrilla, carries engineers; +1 weight per member),
## 祁雲舒 (logistics, carries engineers), 嚴懷瑾 (recon), 蘇霽月 (armour).
const LINEUP: Array[StringName] = [&"helan_ce", &"cen_wujiu", &"qi_yunshu", &"yan_huaijin", &"su_jiyue"]
const HELAN: int = 0
const CEN: int = 1
const QI: int = 2
const YAN: int = 3
const SU: int = 4
## Infantry and engineer squads weigh 3; a tank (card weight 8 for a
## platoon of 4) weighs 2 on its own.
const CAPS: PackedInt32Array = [12, 12, 6, 4, 4]
const TOTAL_CAP: int = 40

var world: SoldierWorld


func _setup(caps: PackedInt32Array = CAPS) -> void:
	var rows: Array[String] = []
	for y: int in 20:
		rows.append(".".repeat(60))
	var map: GameMap = map_from_rows(rows, [], 20.0)
	map.config.weight_cap = TOTAL_CAP
	world = SoldierWorld.new(map, 5)
	check_eq(world.setup_army(P, LINEUP, caps), Army.Setup.OK, "line-up accepted")


func _squad(card: StringName = &"infantry", at: Vector2 = Vector2(100, 200)) -> Squad:
	return world.add_squad(P, at, SoldierRules.SQUAD_SIZE, true, true, card)


func _run(ticks: int) -> void:
	for i: int in ticks:
		world.step()


func _join(elements: Array[GroupUnit], g: int) -> void:
	for e: GroupUnit in elements:
		world.assign(P, e.id, g)


func test_squads_and_vehicles_are_group_members_with_their_own_weight() -> void:
	_setup()
	var inf: Squad = _squad()
	var eng: Squad = _squad(&"engineer")
	var tank: CombatVehicle = world.add_vehicle(P, Vector2(300, 200), &"tank")
	check_eq(inf.type.id, &"infantry", "a squad is an infantry squad by default")
	check_eq(eng.type.id, &"engineer", "or the card it came from")
	check_eq(inf.base_weight(), UnitType.of(&"infantry").weight, "a squad weighs its card")
	check_eq(tank.base_weight(), 2, "one tank weighs its platoon card's share: 8 / 4")
	check_eq(world.armies[P].group(inf.id), Army.IDLE, "new squads start idle")
	check_eq(world.field_weight(P), 3 + 3 + 2, "idle squads and vehicles count against the map cap")


func test_group_weight_caps_and_the_map_cap() -> void:
	_setup()
	var squads: Array[GroupUnit] = []
	for i: int in 5:
		squads.append(_squad())
	_join(squads, QI)
	var a: Army = world.armies[P]
	check_eq(a.group_weight(QI, world.group_units()), 6, "two squads fill 祁雲舒's cap of 6")
	check_eq(a.group(squads[2].id), Army.IDLE, "the third does not fit and stays idle")
	check(world.assign(P, squads[2].id, HELAN), "it fits 賀蘭策's 12")
	check(not world.set_cap(P, QI, 3), "a cap cannot drop below what the group holds")
	check(not world.set_cap(P, QI, 9), "12+12+9+4+4 = 41 is over the map's 40")
	check(world.set_cap(P, QI, 8), "40 fits")
	check(not world.assign(P, squads[3].id, QI), "8 still has no room for a third squad of 3")
	check(world.assign(P, squads[0].id, Army.IDLE), "a squad goes back to idle")
	check(world.assign(P, squads[3].id, QI), "and another takes its place")


func test_moving_squads_is_free_and_restarts_the_settling_wait() -> void:
	_setup()
	var inf: Squad = _squad()
	var eng: Squad = _squad(&"engineer")
	var inf2: Squad = _squad()
	var a: Army = world.armies[P]
	_join([inf, inf2, eng] as Array[GroupUnit], CEN)
	check_eq(a.group_weight(CEN, world.group_units()), 3 * 4, "岑無咎 adds 1 to each member: 4 + 4 + 4")
	world.step()
	check_eq(a.formations(CEN, world.group_units(), world.tick), [] as Array[FormationBonus.Kind], "just joined: no 守備 yet")
	_run(5 * SEC)
	check_eq(a.formations(CEN, world.group_units(), world.tick), [FormationBonus.Kind.DEFENSE] as Array[FormationBonus.Kind], "two infantry squads and an engineer squad settled 5 s: 守備")
	check(is_equal_approx(inf.mods.total(UnitMods.Stat.DAMAGE_TAKEN), -0.10), "守備: −10% damage taken on the squad")
	check(world.assign(P, inf2.id, Army.IDLE), "back to idle, free")
	check(world.assign(P, inf2.id, CEN), "and in again")
	world.step()
	check_eq(a.formations(CEN, world.group_units(), world.tick), [] as Array[FormationBonus.Kind], "the squad that came back counts again only after 5 s")
	check(inf2.mods.total(UnitMods.Stat.DAMAGE_TAKEN) == 0.0, "and gets no formation bonus meanwhile")
	_run(5 * SEC)
	check_eq(a.formations(CEN, world.group_units(), world.tick), [FormationBonus.Kind.DEFENSE] as Array[FormationBonus.Kind], "settled again")


func test_assault_counts_single_vehicles_and_bonuses_stack() -> void:
	_setup()
	var t1: CombatVehicle = world.add_vehicle(P, Vector2(300, 200), &"tank")
	var t2: CombatVehicle = world.add_vehicle(P, Vector2(300, 260), &"tank")
	var inf: Squad = _squad()
	_join([t1, t2, inf] as Array[GroupUnit], HELAN)
	_run(5 * SEC + 1)
	check_eq(world.armies[P].formations(HELAN, world.group_units(), world.tick), [FormationBonus.Kind.ASSAULT] as Array[FormationBonus.Kind], "two tanks and a squad: 突擊")
	# Armour passive +10% (armour only), 冒進 +15%, 突擊 +10%.
	check(is_equal_approx(t1.mods.mult(UnitMods.Stat.SPEED), 1.35), "a tank: +35% speed")
	check(is_equal_approx(inf.mods.mult(UnitMods.Stat.SPEED), 1.25), "the squad: +25%, the armour passive is not for it")
	check(is_equal_approx(inf.mods.mult(UnitMods.Stat.DAMAGE_TAKEN), 1.10), "冒進's trade-off: +10% damage taken")
	var idle: Squad = _squad()
	world.step()
	check(idle.mods.is_empty(), "an idle squad gets nothing")


func test_group_bonuses_move_soldiers_faster() -> void:
	_setup()
	var fast: Squad = _squad(&"infantry", Vector2(100, 100))
	var slow: Squad = _squad(&"infantry", Vector2(100, 300))
	world.assign(P, fast.id, HELAN)
	world.order_move(fast, Vector2(900, 100))
	world.order_move(slow, Vector2(900, 300))
	_run(20 * SEC)
	var gained: float = fast.anchor.x - 100.0
	var idle_gained: float = slow.anchor.x - 100.0
	check(gained > idle_gained * 1.1, "賀蘭策's 冒進 (+15%%) squad walks further: %.0f m vs %.0f m" % [gained, idle_gained])


func test_line_up_needs_five_generals_and_someone_with_engineers() -> void:
	_setup()
	var no_eng: Array[StringName] = [&"helan_ce", &"valerian_thorne", &"su_jiyue", &"yan_huaijin", &"dora_vane"]
	check_eq(world.setup_army(E, no_eng, CAPS), Army.Setup.NO_ENGINEERS, "nobody carries engineers: refused")
	check(world.armies[E] == null, "and nothing set")
	check_eq(world.setup_army(E, LINEUP.slice(0, 4), CAPS.slice(0, 4)), Army.Setup.WRONG_COUNT, "four generals: refused")
	check_eq(world.setup_army(E, LINEUP, PackedInt32Array([20, 20, 1, 0, 0])), Army.Setup.CAPS_OVER_TOTAL, "caps over the map's cap: refused")


func test_groups_are_part_of_the_state_hash() -> void:
	_setup()
	var inf: Squad = _squad()
	var before: int = world.state_hash()
	world.assign(P, inf.id, QI)
	check(world.state_hash() != before, "moving a squad changes the hash")


func test_dead_squads_and_vehicles_leave_their_group() -> void:
	_setup()
	var inf: Squad = _squad()
	var tank: CombatVehicle = world.add_vehicle(P, Vector2(300, 200), &"tank")
	_join([inf, tank] as Array[GroupUnit], HELAN)
	for s: Soldier in inf.soldiers:
		world.kill(s)
	world.damage_vehicle(tank, 1.0e9)
	world.step()
	check_eq(world.armies[P].group(inf.id), Army.IDLE, "a wiped-out squad leaves")
	check_eq(world.armies[P].group(tank.id), Army.IDLE, "a destroyed vehicle leaves")
	check_eq(world.armies[P].group_weight(HELAN, world.group_units()), 0, "the group is empty")


func test_range_and_hit_chance_bonuses() -> void:
	var w: SoldierWeapon = SoldierWeapon.rifle()
	var beyond: float = w.range_m * 1.05
	check_eq(SoldierCombat.hit_chance(w, beyond, 0.0, Soldier.Stance.STAND, 0.0, false), 0.0, "out of range without a bonus")
	check(SoldierCombat.hit_chance(w, beyond, 0.0, Soldier.Stance.STAND, 0.0, false, 1.10) > 0.0, "砲兵's +10% range reaches it")
	var base: float = SoldierCombat.hit_chance(w, 10.0, 0.0, Soldier.Stance.STAND, 0.0, false)
	check(is_equal_approx(SoldierCombat.hit_chance(w, 10.0, 0.0, Soldier.Stance.STAND, 0.0, false, 1.0, 1.10), minf(1.0, base * 1.10)), "+10% hit chance")
	check_eq(SoldierCombat.hit_chance(w, 10.0, 0.0, Soldier.Stance.STAND, 0.0, false, 1.0, 50.0), 1.0, "never above 1")


func test_hit_damage_with_group_bonuses() -> void:
	var w: SoldierWeapon = SoldierWeapon.rifle()
	var none: UnitMods = UnitMods.new()
	var base: float = SoldierCombat.damage(w, false)
	check_eq(SoldierCombat.shot_damage(w, none, none, 0.5, false), base, "no bonuses: the weapon's damage")
	var shooter: UnitMods = UnitMods.new()
	shooter.add(UnitMods.Stat.FIREPOWER, -0.05)
	shooter.add(UnitMods.Stat.DAMAGE_VS_INFANTRY, 0.10)
	var target: UnitMods = UnitMods.new()
	target.add(UnitMods.Stat.DAMAGE_TAKEN, 0.10)
	target.add(UnitMods.Stat.DAMAGE_TAKEN, -0.10)
	target.add(UnitMods.Stat.DAMAGE_TAKEN_OPEN, 0.10)
	check(is_equal_approx(SoldierCombat.shot_damage(w, shooter, target, 0.5, false), base * 0.95 * 1.10),
		"firepower −5% and +10% against infantry multiply; +10% and −10% damage taken cancel")
	check(is_equal_approx(SoldierCombat.shot_damage(w, shooter, target, 0.0, false), base * 0.95 * 1.10 * 1.10),
		"in the open (no cover) +10% more")
	check(is_equal_approx(SoldierCombat.shot_damage(w, shooter, target, 0.0, true), SoldierCombat.damage(w, true) * 0.95 * 1.10),
		"a vehicle: firepower and open ground, not the bonus against infantry")
