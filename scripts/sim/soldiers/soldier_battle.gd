class_name SoldierBattle
extends RefCounted
## Sets up a test battle for the soldier prototype: each side gets squads of
## SQUAD_SIZE and one vehicle per VEHICLE_EVERY entities, in rows between its
## spawn and the middle of the map, ordered across to meet the other side.
## Used by the prototype scene and tools/measure_soldiers.gd.

const VEHICLE_EVERY: int = 20
## Each side's front row starts this far from the middle of the line between
## the spawns, and is sent this far past the middle, so the sides meet.
const START_FROM_MIDDLE_M: float = 350.0
const GOAL_PAST_MIDDLE_M: float = 100.0
const SQUAD_GAP_M: float = 60.0
const ROW_GAP_M: float = 70.0
const PER_ROW: int = 10


## A world on `map` with `per_side` entities (soldiers and vehicles) a side.
static func make(map: GameMap, per_side: int, seed_value: int) -> SoldierWorld:
	var w: SoldierWorld = SoldierWorld.new(map, seed_value)
	var p: Vector2 = _spawn_m(map, map.player_spawn, Vector2(0.1, 0.5))
	var e: Vector2 = _spawn_m(map, map.enemy_spawn, Vector2(0.9, 0.5))
	var axis: Vector2 = (e - p).normalized()
	var across: Vector2 = Vector2(-axis.y, axis.x)
	var vehicle_count: int = per_side / VEHICLE_EVERY
	var squads: int = (per_side - vehicle_count) / SoldierRules.SQUAD_SIZE
	for side: int in [GameMap.Side.PLAYER, GameMap.Side.ENEMY]:
		var vehicles: int = vehicle_count
		var k: int = 0 if side == GameMap.Side.PLAYER else 1
		var back: Vector2 = -axis if side == GameMap.Side.PLAYER else axis
		var middle: Vector2 = p.lerp(e, 0.5)
		var start: Vector2 = middle + back * START_FROM_MIDDLE_M
		var shift: Vector2 = -back * (START_FROM_MIDDLE_M + GOAL_PAST_MIDDLE_M)
		var units: int = squads + vehicle_count
		for i: int in units:
			var row: int = i / PER_ROW
			var col: int = i % PER_ROW
			var at: Vector2 = start + back * (row * ROW_GAP_M) + across * ((col - (PER_ROW - 1) * 0.5) * SQUAD_GAP_M)
			# Vehicles spread through the line: one every few squads.
			var vehicle: bool = vehicles > 0 and (i + 1) * vehicle_count / units != i * vehicle_count / units
			at = _passable_near(map, at, vehicle)
			if vehicle:
				vehicles -= 1
				var v: CombatVehicle = w.add_vehicle(side, at)
				w.order_vehicle_move(v, _passable_near(map, at + shift, true))
			else:
				var sq: Squad = w.add_squad(side, at)
				w.order_move(sq, _passable_near(map, at + shift, false))
	return w


static func _spawn_m(map: GameMap, g: CellGroup, fallback: Vector2) -> Vector2:
	var mpc: float = map.config.meters_per_cell
	if g == null:
		return Vector2(map.width, map.height) * fallback * mpc
	return (g.center + Vector2(0.5, 0.5)) * mpc


## Nearest point to `at_m` (a cell centre, or `at_m` itself) that infantry,
## or a vehicle, can stand on.
static func _passable_near(map: GameMap, at_m: Vector2, vehicle: bool) -> Vector2:
	var mpc: float = map.config.meters_per_cell
	var size_m: Vector2 = Vector2(map.width, map.height) * mpc
	at_m = at_m.clamp(Vector2(1, 1), size_m - Vector2(1, 1))
	var c: Vector2i = map.cell_of_m(at_m)
	if Movement.passable(map, c, vehicle):
		return at_m
	for r: int in range(1, 64):
		for dy: int in range(-r, r + 1):
			for dx: int in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var n: Vector2i = c + Vector2i(dx, dy)
				if map.in_bounds(n) and Movement.passable(map, n, vehicle):
					return (Vector2(n) + Vector2(0.5, 0.5)) * mpc
	return at_m
