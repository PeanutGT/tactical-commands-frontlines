extends TestCase
## Vehicles drive along their hull (Driving): no sliding sideways, wheeled
## ones turn only while rolling and back up where there is no room.

const SquadsTest = preload("res://tests/test_squads.gd")
const P: int = GameMap.Side.PLAYER


class Trip:
	extends RefCounted
	var seconds: float = 0.0
	## Most it went sideways in half a second, as a share of the way it rolled, and
	## most it turned for each metre rolled.
	var sideways: float = 0.0
	var turned: float = 0.0
	var backed: float = 0.0
	var fastest: float = 0.0
	var helped: int = 0


## Runs until `v` has stopped, at most `limit` seconds.
func _trip(w: SoldierWorld, v: CombatVehicle, limit: float) -> Trip:
	var t: Trip = Trip.new()
	var rolled: float = 0.0
	var aside: float = 0.0
	for i: int in roundi(limit * SoldierRules.TICK_RATE):
		if i % 10 == 0:
			if rolled > 1.0:
				t.sideways = maxf(t.sideways, absf(aside) / rolled)
			rolled = 0.0
			aside = 0.0
		var axle: Vector2 = v.ground_pos() - v.facing * v.wheels.y
		var way: Vector2 = v.facing
		w.step()
		var d: Vector2 = v.ground_pos() - v.facing * v.wheels.y - axle
		if w.tick <= v.assist_until:
			t.helped += 1
		elif d.length() > 0.1:
			rolled += d.length()
			aside += d.dot(v.facing.orthogonal())
			t.turned = maxf(t.turned, absf(way.cross(v.facing)) / maxf(d.length(), absf(v.speed) * SoldierRules.TICK_SEC))
		t.fastest = maxf(t.fastest, d.length() * SoldierRules.TICK_RATE)
		if v.speed < 0.0:
			t.backed += d.length()
		if not v.moving and not v.needs_path:
			t.seconds = i * SoldierRules.TICK_SEC
			break
	return t


func _car(w: SoldierWorld, at: Vector2, card: StringName) -> CombatVehicle:
	var v: CombatVehicle = w.add_vehicle(P, at, card)
	v.speed_mps = v.type.field_mps()
	return v


func _check_trip(t: Trip, v: CombatVehicle, to: Vector2, limit: float) -> void:
	var who: String = "%s (%.1f s, sideways %.2f, turns %.3f, backed %.0f m, helped %d)" % [v.type.id, t.seconds, t.sideways, t.turned, t.backed, t.helped]
	check(not v.moving and v.ground_pos().distance_to(to) < 5.0, "%s got there: %s" % [who, v.ground_pos()])
	check(t.seconds < limit, "%s in time" % who)
	check(t.sideways < 0.35, "%s does not slide" % who)
	check_eq(t.helped, 0, "%s by itself" % who)
	if v.wheels.x > 0.0:
		check(t.turned < 1.8 / v.wheels.x, "%s keeps to its turning circle" % who)


func test_goes_round_to_a_place_behind_it() -> void:
	for card: StringName in [&"scout_car", &"apc", &"mrl", &"tank", &"breakthrough_tank"] as Array[StringName]:
		var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 1)
		var v: CombatVehicle = _car(w, Vector2(400.0, 200.0), card)
		w.order_vehicle_move(v, Vector2(120.0, 200.0))
		var t: Trip = _trip(w, v, 90.0)
		_check_trip(t, v, Vector2(120.0, 200.0), 280.0 / v.speed_mps + 12.0)
		check(t.backed < 1.0, "%s has room to go round, backed %.0f m" % [card, t.backed])
		check(v.facing.x < -0.9, "%s ends up facing west: %s" % [card, v.facing])
		check(absf(t.fastest - v.speed_mps) < v.speed_mps * 0.03, "%s reaches its speed: %.1f of %.1f" % [card, t.fastest, v.speed_mps])


## A dead straight street one cell wide.
func _street() -> SoldierWorld:
	var rows: Array[String] = []
	for y: int in 5:
		rows.append((".." if y != 2 else "..") + ("#" if y != 2 else ".").repeat(24) + "..")
	return SoldierWorld.new(map_from_rows(rows), 1)


func test_backs_up_to_turn_in_a_street() -> void:
	for card: StringName in [&"scout_car", &"apc", &"mrl", &"tank"] as Array[StringName]:
		var w: SoldierWorld = _street()
		var v: CombatVehicle = _car(w, Vector2(400.0, 50.0), card)
		w.order_vehicle_move(v, Vector2(120.0, 50.0))
		var t: Trip = _trip(w, v, 90.0)
		_check_trip(t, v, Vector2(120.0, 50.0), 60.0)
		if v.wheels.x > 0.0:
			check(t.backed > 5.0, "%s backed %.0f m" % [card, t.backed])


func test_drives_round_a_street_corner() -> void:
	var rows: Array[String] = []
	for y: int in 14:
		rows.append(".".repeat(14) if y == 0 else "#".repeat(13) + ".")
	for card: StringName in [&"scout_car", &"apc", &"mrl", &"tank", &"heavy_tank"] as Array[StringName]:
		var w: SoldierWorld = SoldierWorld.new(map_from_rows(rows), 1)
		var v: CombatVehicle = _car(w, Vector2(30.0, 10.0), card)
		w.order_vehicle_move(v, Vector2(270.0, 250.0))
		var t: Trip = _trip(w, v, 90.0)
		_check_trip(t, v, Vector2(270.0, 250.0), 480.0 / v.speed_mps + 8.0)
		check(t.backed < 1.0, "%s without backing, %.0f m" % [card, t.backed])


func test_short_hops_all_round() -> void:
	for card: StringName in [&"scout_car", &"apc", &"mrl", &"tank"] as Array[StringName]:
		for k: int in 12:
			for far: float in [12.0, 30.0, 60.0] as Array[float]:
				var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 1)
				var from: Vector2 = Vector2(300.0, 200.0)
				var v: CombatVehicle = _car(w, from, card)
				var to: Vector2 = from + Vector2.from_angle(TAU * k / 12.0) * far
				w.order_vehicle_move(v, to)
				var t: Trip = _trip(w, v, 60.0)
				_check_trip(t, v, to, 18.0)
				if OS.has_environment("TRIPS"):
					print("%s %d deg %.0f m: %.1f s, sideways %.2f, backed %.0f, off %.1f" % [card, k * 30, far, t.seconds, t.sideways, t.backed, v.ground_pos().distance_to(to)])


func test_a_wheeled_one_shuffles_round_to_face_a_threat() -> void:
	var w: SoldierWorld = SoldierWorld.new(SquadsTest.open_map(), 1)
	var v: CombatVehicle = _car(w, Vector2(300.0, 200.0), &"apc")
	v.threat = Vector2(300.0, 20.0)
	v.face_until = 1000000
	var turned: float = 0.0
	for i: int in 20 * SoldierRules.TICK_RATE:
		var was: Vector2 = v.facing
		var speed: float = absf(v.speed)
		w.step()
		turned = maxf(turned, absf(was.cross(v.facing)) if speed < 0.01 and absf(v.speed) < 0.01 else 0.0)
	check(v.facing.dot(Vector2.UP) > 0.99, "faces it: %s" % v.facing)
	check(turned < 0.01, "never on the spot")
	check(v.ground_pos().distance_to(Vector2(300.0, 200.0)) < 20.0, "about where it was: %s" % v.ground_pos())
