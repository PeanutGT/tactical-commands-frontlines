extends TestCase
## What moves on a vehicle's turret in the 3D view (VehicleTop), and the
## detailed models it moves on (tools/blender/make_cars.py).

const DT: float = 1.0 / 60.0


func _world() -> SoldierWorld:
	var rows: Array[String] = []
	for y: int in 20:
		rows.append(".".repeat(30))
	return SoldierWorld.new(map_from_rows(rows), 5)


func _tank(world: SoldierWorld) -> CombatVehicle:
	return world.add_section(GameMap.Side.PLAYER, Vector2(200.0, 200.0), &"tank")[0]


func test_barrel_runs_back_at_a_shot_and_comes_home() -> void:
	var v: CombatVehicle = _tank(_world())
	var top: VehicleTop = VehicleTop.new()
	check(not top.update(v, v.turret, 0, DT), "no shot yet")
	check_eq(top.recoil, 0.0, "at rest")
	v.gun_tick = 1
	check(top.update(v, v.turret, 1, DT), "sees the shot")
	var most: float = 0.0
	for i: int in 60:
		check(not top.update(v, v.turret, 1, DT), "one shot is seen once")
		most = maxf(most, top.recoil)
	check(most > 0.8, "goes back: %s" % most)
	check(top.recoil < 0.01, "comes home: %s" % top.recoil)


func test_an_old_shot_does_not_kick_when_first_seen() -> void:
	var v: CombatVehicle = _tank(_world())
	v.gun_tick = 50
	check(not VehicleTop.new().update(v, v.turret, 60, DT), "old shot")


func test_bullet_guns_do_not_rock_the_vehicle() -> void:
	var v: CombatVehicle = _tank(_world())
	check(VehicleTop.kicks(v), "a tank gun does")
	v.weapon = SoldierWeapon.vehicle_mg()
	check(not VehicleTop.kicks(v), "a machine gun does not")
	v.weapon = null
	check(not VehicleTop.kicks(v), "nor does no gun")


func test_bullet_guns_run_back_only_briefly() -> void:
	var v: CombatVehicle = _tank(_world())
	v.weapon = SoldierWeapon.vehicle_mg()
	var top: VehicleTop = VehicleTop.new()
	top.update(v, v.turret, 0, DT)
	v.gun_tick = 1
	var most: float = 0.0
	for i: int in 12:
		check(not top.update(v, v.turret, 1, DT), "does not rock it")
		most = maxf(most, top.recoil)
	check(most > 0.5 and top.recoil == 0.0, "back %s and home after 0.2 s: %s" % [most, top.recoil])


func test_two_barrels_fire_in_turn() -> void:
	var v: CombatVehicle = _tank(_world())
	var model: UnitModels.Car = UnitModels.close_car(&"breakthrough_tank")
	var top: VehicleTop = VehicleTop.new()
	top.update(v, v.turret, 0, DT)
	var at: Array[Vector3] = []
	var back: Array[float] = []
	for i: int in 2:
		v.gun_tick = 1 + i
		top.update(v, v.turret, 1 + i, DT)
		top.update(v, v.turret, 1 + i, DT)
		top.draw(model, Transform3D.IDENTITY)
		at.append(top.muzzle(false))
		back.append(top.custom(0).r)
	check(absf(at[0].x - at[1].x) > 0.9, "from one muzzle, then the other: %s" % [at])
	check(back[0] * back[1] < 0.0, "each barrel runs back itself: %s" % [back])


func test_a_vehicle_without_a_roof_gun_fires_all_from_its_main_one() -> void:
	var model: UnitModels.Car = UnitModels.close_car(&"apc")
	var top: VehicleTop = VehicleTop.new()
	top.draw(model, Transform3D.IDENTITY)
	check(model.gun != Vector3.ZERO and top.muzzle(true).is_equal_approx(model.gun), "at %s" % top.muzzle(true))


func test_hatch_shuts_in_contact_and_opens_in_quiet() -> void:
	var v: CombatVehicle = _tank(_world())
	var top: VehicleTop = VehicleTop.new()
	top.update(v, v.turret, 0, DT)
	check_eq(top.open, 1.0, "open in quiet")
	v.in_contact = true
	for i: int in 60:
		top.update(v, v.turret, 0, DT)
	check_eq(top.open, 0.0, "shut")
	v.in_contact = false
	v.hurt_tick = 100
	top.update(v, v.turret, 101, DT)
	check_eq(top.open, 0.0, "stays shut right after a hit")
	for i: int in 120:
		top.update(v, v.turret, 1000, DT)
	check_eq(top.open, 1.0, "opens again")


func test_roof_gun_turns_to_its_own_target() -> void:
	var v: CombatVehicle = _tank(_world())
	v.in_contact = true
	v.turret = Vector2.RIGHT
	v.mg_way = Vector2.DOWN
	var top: VehicleTop = VehicleTop.new()
	for i: int in 120:
		top.update(v, v.turret, 0, DT)
	check(absf(top.pivot - PI * 0.5) < 0.01, "right of the turret: %s" % top.pivot)
	var model: UnitModels.Car = UnitModels.close_car(&"tank")
	top.draw(model, Transform3D.IDENTITY)
	var out: Vector3 = top.muzzle(true) - model.mg
	# Models look along +z with +y up, so their right is -x.
	check(out.x < -0.9 and absf(out.z) < 0.05, "its muzzle turns with it: %s" % out)
	check(top.muzzle(false).is_equal_approx(model.gun), "the main gun's stays")


func test_firing_is_noted_by_the_world() -> void:
	var world: SoldierWorld = _world()
	var v: CombatVehicle = _tank(world)
	var foe: CombatVehicle = world.add_vehicle(GameMap.Side.ENEMY, Vector2(300.0, 200.0), &"apc")
	foe.weapon = null
	for i: int in 200:
		world.step()
	check(v.gun_tick > 0, "main gun fired at %d" % v.gun_tick)


func test_thrown_turret_lands_beside_the_hull_and_others_stay_on() -> void:
	var mount: float = UnitModels.close_car(&"tank").mount.y
	var thrown: Transform3D = VehicleTop.lost(3, 10.0, mount)
	check(VehicleTop.is_thrown(3) and absf(thrown.origin.x) > 1.8, "clear of the middle: %s" % thrown.origin)
	check(thrown.origin.y + mount > 0.0 and thrown.origin.y + mount < 1.0, "on the ground: %s" % thrown.origin)
	check(VehicleTop.lost(3, VehicleTop.FLY_SEC * 0.5, mount).origin.y > 1.5, "through the air")
	check_eq(VehicleTop.lost(4, 10.0, mount).origin, Vector3.ZERO, "stays on")


func test_a_tall_launcher_falls_on_its_side() -> void:
	var model: UnitModels.Car = UnitModels.close_car(&"mrl")
	var wide: float = VehicleTop.falls_over(&"mrl", model)
	check(wide > 1.0, "the rocket launcher is tall: %s" % wide)
	check_eq(VehicleTop.falls_over(&"tank", UnitModels.close_car(&"tank")), 0.0, "a tank's turret is not")
	var by: Transform3D = VehicleTop.lost(3, 10.0, model.mount.y, VehicleTop.clear_of(model), wide)
	check(by.basis.y.y < 0.3, "on its side: %s" % by.basis.y)
	check(by.origin.y + model.mount.y > 1.0, "on the ground, not in it")


func test_detailed_models_take_the_place_of_the_ordinary_ones() -> void:
	for id: StringName in UnitModels.CARS:
		if id != &"aa_vehicle" and id != &"bridge_layer":  # not in the game for now
			check(UnitModels.has_close(id), "%s has one" % id)
	check(UnitModels.close_car(&"truck") == UnitModels.car(&"truck"), "others keep theirs")
	for id: StringName in UnitModels.CARS:
		if not UnitModels.has_close(id):
			continue
		var a: UnitModels.Car = UnitModels.car(id)
		var b: UnitModels.Car = UnitModels.close_car(id)
		var size_a: Vector3 = a.hull.get_aabb().size
		var size_b: Vector3 = b.hull.get_aabb().size
		check(absf(size_a.x - size_b.x) < 0.3 and absf(size_a.z - size_b.z) < 0.35, "%s hull %s, was %s" % [id, size_b, size_a])
		check(a.mount.distance_to(b.mount) < 0.05, "%s turret mount %s, was %s" % [id, b.mount, a.mount])
		check((a.turret == null) == (b.turret == null), "%s has a turret if it had one" % id)
		check(b.turret == null or b.gun != Vector3.ZERO, "%s knows its muzzle" % id)
