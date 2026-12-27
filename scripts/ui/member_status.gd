class_name MemberStatus
extends RefCounted
## One card on the field as the UI shows it: a squad, a section of vehicles
## or a card unit, with its strength, ammunition and what it is doing. Built
## fresh from the simulation; used by the generals' cards, the member chips,
## the selection readout and the map marks.

enum Doing { IDLE, MOVING, FIGHTING, PINNED, RIDING, ROUTING, HOUSED, REPAIRING }

const DOING_NAMES: Array[String] = ["待命", "移動", "交戰", "壓制", "搭車", "潰退", "駐守建築", "修理"]
const DOING_COLORS: Array[Color] = [Color("a9aea6"), Color("80e0ff"), Color("ffb04a"), Color("ff8080"), Color("a9aea6"), Color("ff8080"), Color("a9aea6"), Color("9be08a")]

var type: UnitType
var side: int = GameMap.Side.PLAYER
var ids: PackedInt32Array = PackedInt32Array()
## Men or vehicles left, and at full strength.
var count: int = 0
var full: int = 0
## 0..1.
var strength: float = 0.0
## 0..1, or -1 for card units, which carry no ammunition.
var ammo: float = -1.0
var doing: Doing = Doing.IDLE
## Middle of it on the map, cells.
var at: Vector2 = Vector2.ZERO


static func of_squad(sq: Squad, mpc: float) -> MemberStatus:
	var m: MemberStatus = MemberStatus.new()
	m.type = sq.type
	m.side = sq.side
	m.ids = PackedInt32Array([sq.id])
	m.full = sq.soldiers.size()
	m.strength = sq.strength()
	m.at = sq.center / mpc
	var fit: int = 0
	var rounds: float = 0.0
	for s: Soldier in sq.soldiers:
		if s.state != Soldier.State.DEAD:
			m.count += 1
		if s.is_ok():
			fit += 1
			rounds += s.weapon.ammo_share()
	m.ammo = rounds / maxi(1, fit)
	if sq.riding != null:
		m.doing = Doing.RIDING
	elif SquadLeader.is_pinned(sq):
		m.doing = Doing.PINNED
	elif sq.in_contact:
		m.doing = Doing.FIGHTING
	elif sq.moving:
		m.doing = Doing.MOVING
	elif sq.housed != null:
		m.doing = Doing.HOUSED
	return m


## `cars`: the vehicles of one section, wrecks included; `tick` the world's.
static func of_section(cars: Array[CombatVehicle], mpc: float, tick: int) -> MemberStatus:
	var m: MemberStatus = MemberStatus.new()
	m.type = cars[0].type
	m.side = cars[0].side
	m.full = cars.size()
	m.ammo = 0.0
	for v: CombatVehicle in cars:
		if v.dead:
			continue
		m.ids.append(v.id)
		m.count += 1
		m.strength += v.strength()
		m.ammo += v.weapon.ammo_share() if v.weapon != null else 1.0
		m.at += v.ground_pos() / mpc
		if v.repairing_until > tick:
			m.doing = Doing.REPAIRING
		elif v.in_contact and v.is_armed():
			m.doing = Doing.FIGHTING
		elif v.moving and m.doing == Doing.IDLE:
			m.doing = Doing.MOVING
	m.strength /= m.full
	m.ammo /= maxi(1, m.count)
	m.at /= maxi(1, m.count)
	return m


static func of_card(u: SimUnit) -> MemberStatus:
	var m: MemberStatus = MemberStatus.new()
	m.type = u.type
	m.side = u.side
	m.ids = PackedInt32Array([u.id])
	m.count = u.figures()
	m.full = u.type.figures
	m.strength = u.strength()
	m.at = Vector2(u.pos) / float(Simulation.SUBCELL)
	if u.routing:
		m.doing = Doing.ROUTING
	elif u.is_suppressed():
		m.doing = Doing.PINNED
	elif u.target_id != 0:
		m.doing = Doing.FIGHTING
	elif u.pos != u.prev_pos:
		m.doing = Doing.MOVING
	return m


## The cards that `units` make up, one entry per squad, section or card
## unit, in the order they first appear. `world` holds the sections' wrecks.
static func list(units: Array[GroupUnit], world: SoldierWorld, mpc: float) -> Array[MemberStatus]:
	var out: Array[MemberStatus] = []
	var wanted: Dictionary[int, bool] = {}
	for e: GroupUnit in units:
		if e is CombatVehicle:
			wanted[e.section_key()] = true
	var cars: Dictionary[int, Array] = {}
	if not wanted.is_empty():
		for v: CombatVehicle in world.vehicles:
			if wanted.has(v.section_key()):
				if not cars.has(v.section_key()):
					cars[v.section_key()] = [] as Array[CombatVehicle]
				cars[v.section_key()].append(v)
	for e: GroupUnit in units:
		if e is Squad:
			out.append(of_squad(e as Squad, mpc))
		elif e is CombatVehicle:
			if wanted.erase(e.section_key()):
				out.append(of_section(cars[e.section_key()], mpc, world.tick))
		elif e is SimUnit:
			out.append(of_card(e as SimUnit))
	return out


## "主戰坦克　3/4輛　兵力 70%　彈 60%　移動".
func text() -> String:
	var t: String = "%s　%d/%d%s　兵力 %d%%" % [type.display_name, count, full, "輛" if type.vehicle else "人", roundi(strength * 100.0)]
	if ammo >= 0.0:
		t += "　彈 %d%%" % roundi(ammo * 100.0)
	return t + "　" + DOING_NAMES[doing]


## Green, yellow under half, red under a quarter.
static func strength_color(f: float) -> Color:
	return UiTheme.NEUTRAL if f > 0.5 else (UiTheme.UNKNOWN if f > 0.25 else UiTheme.HOSTILE)
