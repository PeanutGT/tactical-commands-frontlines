class_name CrossingLevel
extends RefCounted
## Campaign level 1, 渡河 (rough version): three trucks of villagers go from
## 壩下村 over the one-lane bridge to the island at the dam's foot, the next
## bridge breaks before them, and they have FLOOD_SEC to get to the other bank:
## over the bridge once squads repaired it (Bridges.Staged), through the ford
## on foot, or some each way. Places everything, runs the triggers and decides
## who wins; the simulation leaves that to it (Simulation.scripted). Knows
## nothing of the view: main.gd steps it and CrossingHud shows it.

const MAP_DIR: String = "res://maps/hegu288_crossing"

enum Phase { GATHER, DRIVE, CROSS, OVER }

## From the break until the water comes. Wading takes 4 min 5 s from the
## island at best, repairing about 3 min.
const FLOOD_SEC: float = 300.0
const WIN_SAVED: int = 15
const TRUCK_SEATS: int = 9
## A truck obeys once a squad or the car is this near, cells.
const FIND_CELLS: float = 4.0
## Where B's near end is, how near a truck brings it down, and how near and
## how long a squad stands there to have a look at it first.
const BRIDGE_END: Vector2 = Vector2(33.5, 98.5)
const BREAK_CELLS: float = 2.2
const LOOK_CELLS: float = 2.0
const LOOK_SEC: float = 10.0
## Going down to the ford before that brings it down too, cells.
const FORD_WAY: Rect2 = Rect2(30.0, 128.0, 13.0, 16.0)
const FORD: Vector2 = Vector2(43.0, 136.5)
const ONE_LANE: Vector2 = Vector2(31.5, 105.0)
## Safe ground: the road north of B, and the east bank at the ford.
const NORTH: Rect2 = Rect2(20.0, 50.0, 52.0, 43.5)
const EAST: Rect2 = Rect2(47.0, 118.0, 25.0, 45.0)
const NORTH_SIGN: Vector2 = Vector2(36.5, 91.0)
const EAST_SIGN: Vector2 = Vector2(48.5, 136.5)

const TRUCKS_AT: Array[Vector2i] = [Vector2i(29, 113), Vector2i(28, 115), Vector2i(27, 117)]
const SQUADS_AT: Array[Vector2i] = [Vector2i(22, 125), Vector2i(23, 127)]
const CAR_AT: Vector2i = Vector2i(24, 124)
const TRUCKS_AT_BREAK: Array[Vector2i] = [Vector2i(32, 100), Vector2i(31, 101), Vector2i(31, 103)]
const SQUADS_AT_BREAK: Array[Vector2i] = [Vector2i(32, 98), Vector2i(33, 99)]
const CAR_AT_BREAK: Vector2i = Vector2i(33, 102)
## Enemy squads and how many men: two in the wood by the north road, one on
## the east bank at the ford, which only the car can reach in time.
const ENEMIES: Array = [[Vector2i(36, 89), 4], [Vector2i(32, 82), 5], [Vector2i(46, 135), 3]]

var sim: Simulation
var phase: Phase = Phase.GATHER
var bridge: int = -1
var trucks: Array[CombatVehicle] = []
## Who sat in each truck at the start.
var villagers: Array[Squad] = []
var looked_sec: float = 0.0
## Since the bridge broke.
var flood_ticks: int = 0
## What happened, for the player to read, oldest first; the HUD empties it.
var news: Array[String] = []
var won: bool = false
var _lines: PackedStringArray = PackedStringArray()
var _told_walk: bool = false
var _told_drive: bool = false


## Places everybody; `at_break` starts on the island as the bridge breaks,
## `looked` with the bridge looked at beforehand.
func setup(p_sim: Simulation, at_break: bool = false, looked: bool = false) -> void:
	sim = p_sim
	sim.scripted = true
	for s: SideState in sim.sides:
		s.supply = 0.0
	bridge = sim.bridges.at(Vector2i(34, 97))
	var side: int = GameMap.Side.PLAYER
	var w: SoldierWorld = sim.squad_world()
	for c: Vector2i in SQUADS_AT_BREAK if at_break else SQUADS_AT:
		sim.spawn_squad(UnitType.infantry(), side, c)
	# One car of the pair a card brings.
	var pair: Array[CombatVehicle] = w.add_section(side, _middle(CAR_AT_BREAK if at_break else CAR_AT), &"scout_car")
	var car: CombatVehicle = pair[0]
	for v: CombatVehicle in pair.slice(1):
		w.remove_vehicle(v)
	car.pos = Vector3(_middle(CAR_AT_BREAK if at_break else CAR_AT).x, _middle(CAR_AT_BREAK if at_break else CAR_AT).y, car.pos.z)
	car.target = car.ground_pos()
	var spots: Array[Vector2i] = TRUCKS_AT_BREAK if at_break else TRUCKS_AT
	for i: int in spots.size():
		var t: CombatVehicle = w.add_section(side, _middle(spots[i]), UnitType.TRUCK)[0]
		t.facing = Vector2(0.4, -1.0).normalized()
		var people: Squad = sim.spawn_squad(UnitType.of(UnitType.VILLAGERS), side, spots[i])
		w.order_board(people, t)
		w._mount(people, t)
		trucks.append(t)
		villagers.append(people)
		if not at_break:
			sim.locked[t.id] = true
	car.facing = Vector2(0.4, -1.0).normalized()
	for e: Array in ENEMIES:
		var sq: Squad = w.add_squad(GameMap.Side.ENEMY, _middle(e[0]), e[1], false, false)
		SquadLoadout.apply(sq)
	if at_break:
		if looked:
			looked_sec = LOOK_SEC
		_break()


## After every step of the simulation.
func update() -> void:
	if phase == Phase.OVER:
		return
	for s: SideState in sim.sides:
		s.supply = 0.0
	_find_trucks()
	if phase == Phase.CROSS:
		flood_ticks += 1
		_look_at_repair()
		if flood_left() <= 0.0:
			_flood()
		elif living() < WIN_SAVED or saved() == living():
			_end()
	else:
		_look_at_bridge()
		if living() < WIN_SAVED:
			_end()
		elif trucks.any(func(t: CombatVehicle) -> bool: return not t.dead and (_cell(t).distance_to(BRIDGE_END) < BREAK_CELLS or FORD_WAY.has_point(_cell(t)))) \
				or villagers.any(func(v: Squad) -> bool: return v.riding == null and v.is_alive() and (_cell(v).distance_to(BRIDGE_END) < BREAK_CELLS or FORD_WAY.has_point(_cell(v)))):
			_break()


func flood_left() -> float:
	return maxf(0.0, FLOOD_SEC - flood_ticks * Simulation.TICK_SEC)


func looked() -> bool:
	return looked_sec >= LOOK_SEC


func found() -> int:
	return trucks.size() - sim.locked.size()


## Villagers still alive (the wounded too).
func living() -> int:
	var n: int = 0
	for v: Squad in villagers:
		n += _alive(v)
	return n


## Villagers on safe ground now.
func saved() -> int:
	var n: int = 0
	for v: Squad in villagers:
		n += saved_of(v)
	return n


func saved_of(v: Squad) -> int:
	var n: int = 0
	for s: Soldier in v.soldiers:
		if s.state != Soldier.State.DEAD and is_safe(_at(s)):
			n += 1
	return n


func trucks_saved() -> int:
	return trucks.filter(func(t: CombatVehicle) -> bool: return not t.dead and is_safe(_cell(t))).size()


## Whether the water does not reach `at` (cells) and it lies on the far bank.
func is_safe(at: Vector2) -> bool:
	return NORTH.has_point(at) or (EAST.has_point(at) and sim.map.terrain_at(Vector2i(at)) not in [Terrain.Type.WATER, Terrain.Type.FORD])


## Whether the water takes what is at `at` (cells): low ground, not yet safe.
func is_flooded(at: Vector2) -> bool:
	return not is_safe(at) and sim.map.elevation_at(Vector2i(at)) == 0


## One line: what to do now.
func objective() -> String:
	match phase:
		Phase.GATHER:
			return "找到三輛載村民的卡車：派步兵或偵察車靠近（%d/%d）" % [found(), trucks.size()]
		Phase.DRIVE:
			return "帶卡車過單線橋，到壩腳的島上，再過下一座橋"
		Phase.CROSS:
			return "洪水來之前，讓至少 %d 位村民到對岸的安全區" % WIN_SAVED
	return ""


## Smaller lines under it.
func hints() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	match phase:
		Phase.DRIVE:
			out.append("選取卡車和偵察車按「縱列」：走同一條路、保持車距、一起停")
			out.append("下一座橋很舊：" + ("步兵檢查過了" if looked() else "先派一班步兵站到橋頭 %d 秒檢查（%d/%d）" % [LOOK_SEC, looked_sec, LOOK_SEC]))
		Phase.CROSS:
			out.append("安全 %d／存活 %d 位村民　卡車過河 %d 輛" % [saved(), living(), trucks_saved()])
			if sim.bridges.broken[bridge]:
				var st: Bridges.Staged = sim.bridges.staged
				var at_work: int = sim.squad_works.repairing(bridge).size()
				out.append("修橋 %d%%（%d 班在修）：%s" % [floori(st.share() * 100.0), at_work,
					"人可以走過去了，車還不行" if sim.bridges.open_to_walkers(bridge) else "步兵站在橋頭按「修橋」，兩班一起比較快"])
			else:
				out.append("橋修好了，車可以過")
			out.append("淺灘：車開到水邊，村民下車（U）涉水過去，車留在這岸")
	return out


## Places worth a name on the map: [cell, text, whether it is safe ground].
func signs() -> Array:
	var out: Array = []
	for t: CombatVehicle in trucks:
		if sim.locked.has(t.id):
			out.append([_cell(t), "村民的卡車", false])
	if phase == Phase.GATHER:
		return out
	out.append([NORTH_SIGN, "安全區", true])
	if phase == Phase.DRIVE:
		out.append([ONE_LANE, "單線橋", false])
		out.append([BRIDGE_END, "舊橋", false])
	else:
		out.append([Vector2(35.0, 97.0), "斷橋" if sim.bridges.broken[bridge] else "修好的橋", false])
		out.append([FORD, "淺灘（只能步行）", false])
		out.append([EAST_SIGN, "安全區", true])
	return out


## The result: facts only.
func result_text() -> String:
	return "\n".join(_lines)


func _find_trucks() -> void:
	if sim.locked.is_empty():
		return
	var before: int = found()
	for t: CombatVehicle in trucks:
		if not sim.locked.has(t.id):
			continue
		for e: GroupUnit in _escort():
			if _cell(e).distance_to(_cell(t)) <= FIND_CELLS:
				sim.locked.erase(t.id)
				break
	if found() > before:
		news.append("找到 %d 輛卡車，每輛載著 %d 位村民，可以指揮了" % [found() - before, TRUCK_SEATS])
	if sim.locked.is_empty():
		phase = Phase.DRIVE


func _look_at_bridge() -> void:
	if looked():
		return
	for sq: Squad in sim.squads_of(GameMap.Side.PLAYER):
		if sq.type.can_dig() and sq.riding == null and not sq.moving and _cell(sq).distance_to(BRIDGE_END) <= LOOK_CELLS:
			looked_sec += Simulation.TICK_SEC
			if looked():
				looked_sec = LOOK_SEC
				news.append("橋檢查好了：橋面撐不住車重，步兵先架好了一條步行便道")
			return


## The bridge goes as the first truck gets to it; nobody is hurt.
func _break() -> void:
	phase = Phase.CROSS
	sim.locked.clear()
	var w: SoldierWorld = sim.soldier_world
	var cells: Array[Vector2i] = sim.map.bridges[bridge].cells
	# Vehicles on it go down with it: off first.
	for v: CombatVehicle in sim.vehicles_of(GameMap.Side.PLAYER):
		if cells.has(Vector2i(_cell(v))):
			var bank: Vector2 = _middle(Vector2i(NORTH_SIGN) if _cell(v).y < 97.0 else Vector2i(33, 99))
			v.pos = Vector3(bank.x, bank.y, sim.map.elevation_at(sim.map.cell_of_m(bank)))
		sim.columns.halt(v.id)
		w.order_halt(v)
	sim._break_bridge(bridge)
	var st: Bridges.Staged = Bridges.Staged.new()
	st.bridge = bridge
	sim.bridges.staged = st
	news.append("橋斷了！大壩撐不久，洪水 %d 分鐘後到" % roundi(FLOOD_SEC / 60.0))
	if looked():
		st.done_sec = st.walk_sec
		sim.bridges.open_on_foot(bridge)
		sim._cells_changed(cells)
		news.append("先前檢查過，便道還在：人可以先走過去")


func _look_at_repair() -> void:
	if not _told_walk and sim.bridges.open_to_walkers(bridge):
		_told_walk = true
		if not looked():
			news.append("便道架好了：人可以走過去，車還要等")
	if not _told_drive and not sim.bridges.broken[bridge]:
		_told_drive = true
		news.append("橋修好了，車可以過")


## The water comes: all on low ground on this side of safety is lost.
func _flood() -> void:
	var w: SoldierWorld = sim.soldier_world
	_note_result(true)
	for sq: Squad in w.squads:
		for s: Soldier in sq.soldiers:
			if s.state != Soldier.State.DEAD and is_flooded(_at(s)):
				w.kill(s)
	for v: CombatVehicle in w.vehicles:
		if not v.dead and is_flooded(_cell(v)):
			w.damage_vehicle(v, v.shield + v.hp)
	_finish()


func _end() -> void:
	_note_result(false)
	_finish()


func _finish() -> void:
	phase = Phase.OVER
	sim.winner = GameMap.Side.PLAYER if won else GameMap.Side.ENEMY


func _note_result(flood: bool) -> void:
	won = saved() >= WIN_SAVED
	var all: int = 0
	for v: Squad in villagers:
		all += v.soldiers.size()
	_lines.append("村民過河 %d／%d 位　卡車過河 %d／%d 輛" % [saved(), all, trucks_saved(), trucks.size()])
	if phase == Phase.CROSS:
		var used: int = roundi(flood_ticks * Simulation.TICK_SEC)
		_lines.append("洪水到了" if flood else "橋斷後 %d 分 %d 秒" % [used / 60, used % 60])
	for i: int in villagers.size():
		var v: Squad = villagers[i]
		var dead: int = 0
		var swept: int = 0
		var stayed: int = 0
		for s: Soldier in v.soldiers:
			if s.state == Soldier.State.DEAD:
				dead += 1
			elif not is_safe(_at(s)):
				if flood and is_flooded(_at(s)):
					swept += 1
				else:
					stayed += 1
		var parts: PackedStringArray = PackedStringArray()
		if swept > 0:
			parts.append("%d 位被洪水沖走（%s）" % [swept, _where(v)])
		if stayed > 0:
			parts.append("%d 位沒有過河（%s）" % [stayed, _where(v)])
		if dead > 0:
			parts.append("%d 位在路上死去" % dead)
		_lines.append("第 %d 車：%s" % [i + 1, "全員過河" if parts.is_empty() else "、".join(parts)])


func _where(v: Squad) -> String:
	var at: Vector2 = _cell(v.riding if v.riding != null else v as GroupUnit)
	var on: String = "在車上" if v.riding != null else "步行"
	if Rect2(28.0, 94.0, 8.0, 12.0).has_point(at):
		return "%s，在島上" % on
	if sim.map.terrain_at(Vector2i(at)) == Terrain.Type.FORD:
		return "%s，在水裡" % on
	return "%s，在西岸" % on


## The player's soldiers and car, who find the trucks.
func _escort() -> Array[GroupUnit]:
	var out: Array[GroupUnit] = []
	for sq: Squad in sim.squads_of(GameMap.Side.PLAYER):
		if sq.type.id != UnitType.VILLAGERS and sq.is_alive():
			out.append(sq)
	for v: CombatVehicle in sim.vehicles_of(GameMap.Side.PLAYER):
		if v.type.id != UnitType.TRUCK:
			out.append(v)
	return out


static func _alive(v: Squad) -> int:
	return v.soldiers.filter(func(s: Soldier) -> bool: return s.state != Soldier.State.DEAD).size()


func _at(s: Soldier) -> Vector2:
	return (s.squad.riding.ground_pos() if s.mounted and s.squad.riding != null else s.ground_pos()) / sim.map.config.meters_per_cell


func _cell(e: GroupUnit) -> Vector2:
	return sim.world_cells(e)


func _middle(c: Vector2i) -> Vector2:
	return (Vector2(c) + Vector2(0.5, 0.5)) * sim.map.config.meters_per_cell
