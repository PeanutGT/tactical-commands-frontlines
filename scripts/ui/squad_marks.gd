class_name SquadMarks
extends RefCounted
## Squad and vehicle flags for the soldier world (task 5): a small NATO-style
## box in the side's colour (a cross for infantry, a bar for engineers, an
## oval for vehicles) with one dot per soldier under it, coloured by how
## that soldier is. Presentation only; reads soldiers, changes nothing.

enum Mark { OK, SUPPRESSED, WOUNDED, DEAD }
enum Flag { INFANTRY, ENGINEER, VEHICLE }

const MARK_COUNT: int = 4
const MARK_NAMES: Array[String] = ["可戰", "壓制", "受傷", "陣亡"]
const MARK_COLORS: Array[Color] = [Color("e6e8e3"), Color("ffd24a"), Color("ff8a3d"), Color("4a4f55")]
const FLAG_W: float = 22.0
const FLAG_H: float = 14.0
const DOT: float = 2.5
const DOT_GAP: float = 6.0


## How soldier `s` shows: dead, wounded, pinned down (prone from fire or
## broken) or fine.
static func state_of(s: Soldier) -> Mark:
	if s.state == Soldier.State.DEAD:
		return Mark.DEAD
	if s.state == Soldier.State.WOUNDED:
		return Mark.WOUNDED
	if s.suppression >= SoldierRules.PRONE_AT or s.morale < SoldierRules.MORALE_BREAK:
		return Mark.SUPPRESSED
	return Mark.OK


## Soldiers of `sq` in each Mark.
static func counts(sq: Squad) -> PackedInt32Array:
	var n: PackedInt32Array = PackedInt32Array()
	n.resize(MARK_COUNT)
	for s: Soldier in sq.soldiers:
		n[state_of(s)] += 1
	return n


## "可戰 6｜壓制 2｜受傷 1｜陣亡 1".
static func summary(sq: Squad) -> String:
	var n: PackedInt32Array = counts(sq)
	var parts: PackedStringArray = PackedStringArray()
	for m: int in MARK_COUNT:
		parts.append("%s %d" % [MARK_NAMES[m], n[m]])
	return "｜".join(parts)


static func flag_of(e: GroupUnit) -> Flag:
	if e is CombatVehicle:
		return Flag.VEHICLE
	return Flag.ENGINEER if e.type != null and e.type.id == &"engineer" else Flag.INFANTRY


## Draws `e`'s flag centred on `at` (screen pixels) on `canvas`, its soldier
## dots under it, `label` (the group number) to its left and a ring when
## `selected`.
static func draw(canvas: CanvasItem, at: Vector2, e: GroupUnit, selected: bool, label: String, font: Font) -> void:
	var col: Color = UiTheme.side_color(e.side)
	var box: Rect2 = Rect2(at - Vector2(FLAG_W, FLAG_H) * 0.5, Vector2(FLAG_W, FLAG_H))
	if not e.is_alive():
		col = MARK_COLORS[Mark.DEAD]
	canvas.draw_rect(box, Color(col, 0.35))
	canvas.draw_rect(box, col, false, 1.5)
	match flag_of(e):
		Flag.INFANTRY:
			canvas.draw_line(box.position, box.end, col, 1.5)
			canvas.draw_line(Vector2(box.position.x, box.end.y), Vector2(box.end.x, box.position.y), col, 1.5)
		Flag.ENGINEER:
			canvas.draw_rect(Rect2(box.position + Vector2(4, 5), Vector2(FLAG_W - 8, FLAG_H - 10)), col, false, 1.5)
		Flag.VEHICLE:
			canvas.draw_arc(at, FLAG_H * 0.3, 0.0, TAU, 16, col, 1.5)
	if selected:
		canvas.draw_rect(box.grow(3.0), UiTheme.TEXT, false, 1.0)
	if label != "":
		canvas.draw_string(font, box.position + Vector2(-12, FLAG_H - 2), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
	if e is Squad:
		var sq: Squad = e
		var n: int = sq.soldiers.size()
		var x0: float = at.x - (n - 1) * DOT_GAP * 0.5
		for i: int in n:
			canvas.draw_circle(Vector2(x0 + i * DOT_GAP, box.end.y + 5.0), DOT, MARK_COLORS[state_of(sq.soldiers[i])])
