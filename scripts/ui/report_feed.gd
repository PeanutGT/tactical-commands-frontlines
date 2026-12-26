class_name ReportFeed
extends Control
## Top-right report feed (戰報, docs/core_redesign.md section 6): the newest
## reports from the player's generals, newest on top, each a vague line (who
## and roughly where). Click one to select that group and jump to it. Reads
## the simulation (or the SoldierWorld, setup_world), never changes it. Layout lives in report_feed.tscn.

signal report_pressed(report: GroupReport)

const SHOWN: int = 5

var side: int = GameMap.Side.PLAYER

var _list: VBoxContainer
var _empty: Label

var _sim: Simulation
var _world: SoldierWorld
## [count, newest tick] of the reports last shown.
var _shown: Array = []


func setup(sim: Simulation) -> void:
	_sim = sim
	_list = %List
	_empty = %Empty
	visible = sim.armies[side] != null


## Shows `p_side`'s reports instead; nobody's for Viewer.ALL.
func show_side(p_side: int) -> void:
	if p_side != Viewer.ALL:
		side = p_side
		_shown = []
	visible = p_side != Viewer.ALL and _sim.armies[side] != null


func setup_world(world: SoldierWorld) -> void:
	_world = world
	_list = %List
	_empty = %Empty
	visible = world.armies[side] != null


## Reports to show, newest first.
static func newest(army: Army, count: int = SHOWN) -> Array[GroupReport]:
	var out: Array[GroupReport] = []
	for i: int in range(army.reports.size() - 1, -1, -1):
		if out.size() >= count:
			break
		out.append(army.reports[i])
	return out


func _process(_delta: float) -> void:
	if (_sim == null and _world == null) or not visible:
		return
	var army: Army = _sim.armies[side] if _sim != null else _world.armies[side]
	var key: Array = [army.reports.size(), army.reports[-1].tick if not army.reports.is_empty() else -1]
	if key == _shown:
		return
	_shown = key
	for c: Node in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	var shown: Array[GroupReport] = newest(army)
	_empty.visible = shown.is_empty()
	for r: GroupReport in shown:
		var b: Button = Button.new()
		b.text = GroupText.report_text(r, army, _sim.map if _sim != null else _world.map)
		b.theme_type_variation = &"SmallButton"
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = "選取這個群組並跳過去"
		b.add_theme_color_override("font_color", UiTheme.HOSTILE if r.kind == GroupReport.Kind.CONTACT else UiTheme.UNKNOWN)
		b.pressed.connect(func() -> void: report_pressed.emit(r))
		_list.add_child(b)
