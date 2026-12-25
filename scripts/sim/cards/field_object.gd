class_name FieldObject
extends RefCounted
## Field objects (docs/core_redesign.md section 7 物件): static data. Any
## infantry squad builds them straight from the command panel for supply, no
## card needed (Peanut, 2026-12-25). The order puts down a blueprint, a
## building of the side that does nothing until infantry on the spot has
## built it (ObjectWorks has the rules). Objects are buildings like the HQ
## (UnitType.structure) but hidden by fog, and each names its kind
## (UnitType.object_id). Numbers are starting values.

## Work to build one, in seconds for a single squad; a second one on
## the spot halves it, more do not help (MAX_BUILDERS).
const BUILD_SEC: float = 8.0
const MAX_BUILDERS: int = 2
const BUILD_TICKS: float = BUILD_SEC * Simulation.TICK_RATE
## A squad builds when it stands (not moving) within this of the blueprint.
const BUILD_REACH_M: float = 40.0
## A blueprint starts at this share of its health and fills up as it is built.
const BLUEPRINT_HP_SHARE: float = 0.2
## Damage an unfinished blueprint takes (twice as much).
const BLUEPRINT_DAMAGE_TAKEN: float = 2.0
## No blueprint within this of another object (either side's).
const GAP_M: float = 30.0
## 野戰營地: units may deploy within this of a built camp.
const CAMP_DEPLOY_M: float = 80.0
## 野戰醫院: own infantry within this regains this share of its full
## strength a second, unless hit in the last HOSPITAL_CALM_SEC.
const HOSPITAL_RADIUS_M: float = 150.0
const HOSPITAL_HEAL_PER_SEC: float = 0.02
const HOSPITAL_CALM_SEC: float = 5.0
## One wounded man of a squad there gets back up this often.
const HOSPITAL_RAISE_SEC: float = 5.0
## 通訊站: own units within this get their group's bonuses (general, plan,
## formation) this much stronger (命令效果 +10%).
const COMM_RADIUS_M: float = 300.0
const COMM_BOOST: float = 0.1
## 鐵絲網: wire on every cell within this many cells (a 3×3 patch).
const WIRE_REACH_CELLS: int = 1

## Columns: object id, name, cost, health, armour, sight (standard cells),
## weapon (damage, range in standard cells, cooldown s, penetration,
## suppression, targets; empty for none), map letter, what it does.
const OBJECTS: Array = [
	[&"obj_camp", "野戰營地", 4, 400, 1, 6, [], "營",
		"補給節點（補給 50），周圍 80 m 可部署單位"],
	[&"obj_mg", "機槍陣地", 3, 300, 1, 8, [14, 8, 0.5, 2, 30, Weapon.Targets.GROUND], "機",
		"固定機槍，射程 8 格，壓制步兵"],
	[&"obj_at_gun", "反坦克炮陣地", 3, 250, 1, 8, [60, 10, 4.0, 22, 20, Weapon.Targets.ARMOR_ONLY], "反",
		"固定反坦克炮，射程 10 格，只打裝甲"],
	[&"obj_obs_post", "觀測哨", 2, 150, 0, 18, [], "觀",
		"視野 18 格（360 m）"],
	[&"obj_hospital", "野戰醫院", 3, 300, 0, 6, [], "醫",
		"150 m 內己方步兵每秒回復 2% 兵力（5 秒內沒被打）"],
	[&"obj_wire", "鐵絲網", 1, 120, 0, 0, [], "網",
		"建好後在 3×3 格拉鐵絲網（步兵通過時速度只剩 20%）"],
	[&"obj_comm", "通訊站", 3, 200, 0, 8, [], "通",
		"300 m 內己方單位的編組加成（將領、計畫、編制）+10%"],
]


static func ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for row: Array in OBJECTS:
		out.append(row[0])
	return out


static func is_object(id: StringName) -> bool:
	return _row(id) != null


static func cost(id: StringName) -> int:
	var row: Variant = _row(id)
	return 0 if row == null else row[2]


static func display_name(id: StringName) -> String:
	var row: Variant = _row(id)
	return "" if row == null else row[1]


## One letter drawn on the map symbol.
static func letter(id: StringName) -> String:
	var row: Variant = _row(id)
	return "" if row == null else row[7]


static func text(id: StringName) -> String:
	var row: Variant = _row(id)
	return "" if row == null else row[8]


## A fresh building type for object `id`; null for anything else.
static func type_of(id: StringName) -> UnitType:
	var row: Variant = _row(id)
	if row == null:
		return null
	var t: UnitType = UnitType.new(id, row[1], UnitType.Kind.ARMOR, 0.0)
	t.object_id = id
	t.structure = true
	t.faction = &"common"
	t.echelon = UnitType.Echelon.PLATOON
	t.figures = 1
	t.cost = row[2]
	t.weight = 0
	t.max_hp = row[3]
	t.armor = row[4]
	t.max_org = 1000000.0
	t.vision_m = MapScale.standard_cells_to_meters(row[5])
	var w: Array = row[6]
	if not w.is_empty():
		t.weapon = Weapon.new(w[0], MapScale.standard_cells_to_meters(w[1]), w[2], w[3], w[4])
		t.weapon.targets = w[5]
	return t


static func _row(id: StringName) -> Variant:
	for row: Array in OBJECTS:
		if row[0] == id:
			return row
	return null
