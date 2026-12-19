class_name SquadOverlay
extends Control
## Screen overlay for the soldier prototype: a flag with soldier dots
## (SquadMarks) over every squad and vehicle, the player's group number
## beside each, a ring on the selected ones, the target of an order waiting
## for its click, and a line per selected squad with its soldiers' states.
## Presentation only.

var world: SoldierWorld
## Ground metres -> screen pixels.
var to_screen: Callable
var selected: Dictionary[int, bool] = {}
## Text shown under the readout while an order waits for its click.
var prompt: String = ""


func _process(_delta: float) -> void:
	if world != null and visible:
		queue_redraw()


func _draw() -> void:
	if world == null or not to_screen.is_valid():
		return
	var font: Font = UiTheme.text_font()
	var army: Army = world.armies[GameMap.Side.PLAYER]
	var view: Rect2 = get_viewport_rect().grow(40.0)
	for e: GroupUnit in world.group_units():
		if not e.is_alive() or (e is Squad and (e as Squad).riding != null):
			continue
		var at: Vector2 = to_screen.call(SquadLeader.pos_of(e))
		if not view.has_point(at):
			continue
		var label: String = ""
		if army != null and e.side == army.side:
			var g: int = army.group(e.id)
			label = "閒" if g == Army.IDLE else str(g + 1)
			if army.is_manual(e.id):
				label += "手"
		SquadMarks.draw(self, at, e, selected.has(e.id), label, font)
	var lines: PackedStringArray = PackedStringArray()
	if prompt != "":
		lines.append(prompt)
	for id: int in selected:
		var e: GroupUnit = world.group_unit(id)
		if e is Squad:
			lines.append("班 %d：%s" % [id, SquadMarks.summary(e as Squad)])
		elif e is CombatVehicle:
			var v: CombatVehicle = e
			lines.append("載具 %d：%s" % [id, "被擊毀" if v.dead else "車體 %d%%" % roundi(100.0 * v.hp / SoldierRules.VEHICLE_HP)])
		if lines.size() >= 9:
			break
	var y: float = size.y - 18.0 * lines.size() - 12.0
	for line: String in lines:
		draw_string(font, Vector2(12, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UiTheme.TEXT)
		y += 18.0
