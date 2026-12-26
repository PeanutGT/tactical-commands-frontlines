class_name SimCommand
extends RefCounted
## A player or AI order. The simulation only changes through these, so a match
## is its seed plus the list of commands (section 3).

## HOLD toggles hold position; ATTACK is a force-attack on `target_unit`.
## DEPLOY plays hand slot `slot` (which must still hold `card`) at `target`.
## LOAD sends infantry to board transport `target_unit`; UNLOAD empties the
## given transports; RETREAT drives units home for a half refund. FIELD_JOB
## sets infantry to work on the bridge they stand on (demolish) or next to
## (repair a broken one), or else to cut barbed wire on and around their cell.
## BUILD sends infantry to dig a trench or lay wire (`works`, a Works.Type)
## along the line `target` -> `target2`. A 運補車隊 DEPLOY also carries the
## cell it drives to in `target2`.
## MOVE with `queued` runs after the unit's current moves (Shift); with
## `attack_move` it is an attack-move. STANCE sets the fire stance `stance`
## (a SimUnit.Stance) and leaves every other order alone.
## ASSIGN moves units to `group` (Army.IDLE for the idle slot), keeping their
## orders. RECRUIT takes on general `general` for GeneralRules.RECRUIT_COST.
## GROUP_ORDER gives `group`'s general the order `order` (a GroupOrder.Kind)
## at `target`; SET_PLAN switches `group` to `plan` (a BattlePlan.Plan);
## RELEASE hands the given units back to their generals (H). Any other order
## naming a group member takes it over for the player.
## A deploy order's DEPLOY (Card.is_deploy) also names the unit type to field
## in `unit_type` and the group it joins in `group` (Army.IDLE for idle).
## SKILL_PICK makes skill slot `slot` the active one; SKILL_USE fires the
## active skill at `target` (a cell) or for `group`, as SkillCard.target says.
## GARRISON sends squads into the building on cell `target`, the ones it has
## no room for into others close by.
## GENERAL_SKILL uses `group`'s general's command skill (GeneralSkills).
## BUILD_OBJECT puts a blueprint of field object `object_id` on cell `target`
## for its supply cost and sends the infantry given there to build it.
## CANCEL_TRAINING calls off the unit in training with id `training`.
enum Kind { MOVE, STOP, ATTACK, HOLD, DEPLOY, RETREAT, LOAD, UNLOAD, FIELD_JOB, BUILD, STANCE, ASSIGN, RECRUIT, GROUP_ORDER, SET_PLAN, RELEASE,
	SKILL_PICK, SKILL_USE, GENERAL_SKILL, SQUAD_POSTURE, SQUAD_FORMATION, GARRISON, BUILD_OBJECT, CANCEL_TRAINING }

var kind: Kind = Kind.STOP
var side: int = GameMap.Side.PLAYER
var unit_ids: PackedInt32Array = PackedInt32Array()
var target: Vector2i = Vector2i.ZERO
var target_unit: int = 0
var target2: Vector2i = Vector2i(-1, -1)
var slot: int = -1
var card: StringName = &""
## DEPLOY of a deploy order: the unit type (UnitType id) it fields.
var unit_type: StringName = &""
## BUILD: Works.Type to build.
var works: int = 0
## BUILD_OBJECT: FieldObject id to build.
var object_id: StringName = &""
## CANCEL_TRAINING: Training.id.
var training: int = 0
var queued: bool = false
var attack_move: bool = false
var stance: int = 0
## MOVE as an attack arrow: attack-move together at the slowest pace.
var arrow: bool = false
## MOVE along the line `target` -> `target2`: the units spread out on it and
## face its left-hand side (drawn left to right on the screen: away from the player).
var line: bool = false
## GROUP_ORDER drawn on the map: the stroke's points (GroupOrder.path).
var path: Array[Vector2i] = []
## ASSIGN: group index (Army.IDLE for idle).
var group: int = -1
## RECRUIT: GeneralCatalog id.
var general: StringName = &""
## GROUP_ORDER: GroupOrder.Kind. SET_PLAN: BattlePlan.Plan.
var order: int = 0
var plan: int = 0
## Tick the command runs on; set by Simulation.issue.
var tick: int = -1


static func _make(p_kind: Kind, p_side: int, ids: PackedInt32Array) -> SimCommand:
	var c: SimCommand = SimCommand.new()
	c.kind = p_kind
	c.side = p_side
	c.unit_ids = ids
	return c


static func move(p_side: int, ids: PackedInt32Array, cell: Vector2i, p_queued: bool = false, p_attack: bool = false) -> SimCommand:
	var c: SimCommand = _make(Kind.MOVE, p_side, ids)
	c.target = cell
	c.queued = p_queued
	c.attack_move = p_attack
	return c


static func arrow_move(p_side: int, ids: PackedInt32Array, cell: Vector2i) -> SimCommand:
	var c: SimCommand = move(p_side, ids, cell, false, true)
	c.arrow = true
	return c


static func line_move(p_side: int, ids: PackedInt32Array, from: Vector2i, to: Vector2i, p_queued: bool = false,
		p_attack: bool = false) -> SimCommand:
	var c: SimCommand = move(p_side, ids, from, p_queued, p_attack)
	c.target2 = to
	c.line = from != to
	return c


static func set_stance(p_side: int, ids: PackedInt32Array, p_stance: int) -> SimCommand:
	var c: SimCommand = _make(Kind.STANCE, p_side, ids)
	c.stance = p_stance
	return c


static func stop(p_side: int, ids: PackedInt32Array) -> SimCommand:
	return _make(Kind.STOP, p_side, ids)


static func attack(p_side: int, ids: PackedInt32Array, target_id: int) -> SimCommand:
	var c: SimCommand = _make(Kind.ATTACK, p_side, ids)
	c.target_unit = target_id
	return c


static func hold(p_side: int, ids: PackedInt32Array) -> SimCommand:
	return _make(Kind.HOLD, p_side, ids)


static func deploy(p_side: int, p_slot: int, p_card: StringName, cell: Vector2i, cell2: Vector2i = Vector2i(-1, -1)) -> SimCommand:
	var c: SimCommand = _make(Kind.DEPLOY, p_side, PackedInt32Array())
	c.slot = p_slot
	c.card = p_card
	c.target = cell
	c.target2 = cell2
	return c


## Plays deploy order `p_card` from hand slot `p_slot`: trains a `p_unit_type`
## at the point `cell` lies near, joining group `p_group` (Army.IDLE for the idle slot).
static func deploy_order(p_side: int, p_slot: int, p_card: StringName, cell: Vector2i, p_unit_type: StringName,
		p_group: int = -1) -> SimCommand:
	var c: SimCommand = deploy(p_side, p_slot, p_card, cell)
	c.unit_type = p_unit_type
	c.group = p_group
	return c


static func cancel_training(p_side: int, p_training: int) -> SimCommand:
	var c: SimCommand = _make(Kind.CANCEL_TRAINING, p_side, PackedInt32Array())
	c.training = p_training
	return c


static func pick_skill(p_side: int, p_slot: int) -> SimCommand:
	var c: SimCommand = _make(Kind.SKILL_PICK, p_side, PackedInt32Array())
	c.slot = p_slot
	return c


## Fires the active skill at `cell` (SkillCard.Target.SEEN_CELL) or for group
## `p_group` (Target.GROUP).
static func use_skill(p_side: int, cell: Vector2i, p_group: int = -1) -> SimCommand:
	var c: SimCommand = _make(Kind.SKILL_USE, p_side, PackedInt32Array())
	c.target = cell
	c.group = p_group
	return c


static func field_job(p_side: int, ids: PackedInt32Array) -> SimCommand:
	return _make(Kind.FIELD_JOB, p_side, ids)


static func build(p_side: int, ids: PackedInt32Array, from: Vector2i, to: Vector2i, p_works: int) -> SimCommand:
	var c: SimCommand = _make(Kind.BUILD, p_side, ids)
	c.target = from
	c.target2 = to
	c.works = p_works
	return c


static func build_object(p_side: int, ids: PackedInt32Array, p_object: StringName, cell: Vector2i) -> SimCommand:
	var c: SimCommand = _make(Kind.BUILD_OBJECT, p_side, ids)
	c.object_id = p_object
	c.target = cell
	return c


static func retreat(p_side: int, ids: PackedInt32Array) -> SimCommand:
	return _make(Kind.RETREAT, p_side, ids)


## Squads' posture (Squad.Posture) in `stance`.
static func squad_posture(p_side: int, ids: PackedInt32Array, posture: int) -> SimCommand:
	var c: SimCommand = _make(Kind.SQUAD_POSTURE, p_side, ids)
	c.stance = posture
	return c


## Squads' formation (Squad.Shape) in `stance`.
static func squad_formation(p_side: int, ids: PackedInt32Array, shape: int) -> SimCommand:
	var c: SimCommand = _make(Kind.SQUAD_FORMATION, p_side, ids)
	c.stance = shape
	return c


static func board(p_side: int, ids: PackedInt32Array, transport_id: int) -> SimCommand:
	var c: SimCommand = _make(Kind.LOAD, p_side, ids)
	c.target_unit = transport_id
	return c


static func garrison(p_side: int, ids: PackedInt32Array, cell: Vector2i) -> SimCommand:
	var c: SimCommand = _make(Kind.GARRISON, p_side, ids)
	c.target = cell
	return c


static func unload(p_side: int, ids: PackedInt32Array) -> SimCommand:
	return _make(Kind.UNLOAD, p_side, ids)


static func assign(p_side: int, ids: PackedInt32Array, p_group: int) -> SimCommand:
	var c: SimCommand = _make(Kind.ASSIGN, p_side, ids)
	c.group = p_group
	return c


static func recruit(p_side: int, p_general: StringName) -> SimCommand:
	var c: SimCommand = _make(Kind.RECRUIT, p_side, PackedInt32Array())
	c.general = p_general
	return c


static func group_order(p_side: int, p_group: int, p_order: int, cell: Vector2i = Vector2i(-1, -1),
		p_path: Array[Vector2i] = []) -> SimCommand:
	var c: SimCommand = _make(Kind.GROUP_ORDER, p_side, PackedInt32Array())
	c.group = p_group
	c.order = p_order
	c.target = cell
	c.path = p_path
	return c


static func set_plan(p_side: int, p_group: int, p_plan: int) -> SimCommand:
	var c: SimCommand = _make(Kind.SET_PLAN, p_side, PackedInt32Array())
	c.group = p_group
	c.plan = p_plan
	return c


static func general_skill(p_side: int, p_group: int) -> SimCommand:
	var c: SimCommand = _make(Kind.GENERAL_SKILL, p_side, PackedInt32Array())
	c.group = p_group
	return c


static func release(p_side: int, ids: PackedInt32Array) -> SimCommand:
	return _make(Kind.RELEASE, p_side, ids)
