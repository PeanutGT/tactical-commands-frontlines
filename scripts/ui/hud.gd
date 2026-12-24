class_name Hud
extends CanvasLayer
## Screen-space overlay: the battle panel, the group bar and report feed,
## the selection and its buttons, the result banner, and (F10) map info, the cell under the
## cursor and the controls.
## Layout and the controls text live in hud.tscn.

const TERRAIN_NAMES: Array[String] = [
	"平地", "樹林", "道路", "水域", "建築", "據點", "敵方出兵區", "我方出兵區", "總部", "橋梁", "淺灘", "瓦礫", "倒木", "沼澤", "高作物田", "泥地", "沙地",
]
@onready var _info: Label = %Info
@onready var _help: Label = %Help
@onready var _hint: Label = %Hint
@onready var _battle_panel: BattlePanel = %BattlePanel
@onready var _result: Label = %Result
@onready var minimap: Minimap = %Minimap
@onready var _selection_panel: SelectionPanel = %SelectionPanel
@onready var group_bar: GroupBar = %GroupBar
@onready var report_feed: ReportFeed = %ReportFeed
@onready var unit_actions: UnitActions = %UnitActions

var _map: GameMap
var _zoom: float = 1.0
var _cell: Vector2i = Vector2i(-1, -1)
var _selected: int = 0
var _hq_hp: Array[float] = [0.0, 0.0]
var _difficulty: String = ""
## F10 shows map info and the controls.
var _details: bool = false


func _ready() -> void:
	# The controls list lies over the panels at the bottom, not under them.
	_help.z_index = 50
	_help.add_theme_stylebox_override("normal", UiTheme.panel(UiTheme.GRAPHITE, UiTheme.EDGE, 1))


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo or key.physical_keycode != KEY_F10:
		return
	set_details(not _details)
	get_viewport().set_input_as_handled()


## Shows or hides map info and the controls list.
func set_details(on: bool) -> void:
	_details = on
	_help.visible = on
	_hint.visible = not on
	_refresh()


## The match has started: the minimap, the selection readout, the group bar
## and the report feed go live (the last two only with generals).
func setup_match(sim: Simulation, units: UnitLayer, view: WorldView, style: StylePack) -> void:
	minimap.setup(sim, units, view, style)
	_selection_panel.setup(sim, units)
	group_bar.setup(sim)
	report_feed.setup(sim)


func show_map(map: GameMap) -> void:
	_map = map
	_refresh()


func set_zoom(zoom: float) -> void:
	_zoom = zoom
	_refresh()


## `cell` outside the map hides the cell line.
func set_cursor(cell: Vector2i) -> void:
	_cell = cell
	_refresh()


func set_selection(count: int) -> void:
	_selected = count
	unit_actions.set_selection(count)
	_refresh()


func set_difficulty(name: String) -> void:
	_difficulty = name
	_battle_panel.visible = true
	_refresh()


## Call whenever the simulation has stepped: the panel and HQ health.
func set_battle(sim: Simulation) -> void:
	_battle_panel.set_battle(sim)
	var hp: Array[float] = [sim.hq_hp(0), sim.hq_hp(1)]
	if hp == _hq_hp:
		return
	_hq_hp = hp
	_refresh()


## The match is over: a big banner in the middle of the screen, its top edge
## in the winner's colour (`winner` -1 for a draw).
func show_result(text: String, winner: int = -1) -> void:
	_result.text = text
	var box: StyleBoxFlat = _result.get_theme_stylebox("normal", "ResultBanner").duplicate() as StyleBoxFlat
	_result.add_theme_stylebox_override("normal", box)
	box.border_color = UiTheme.side_color(winner) if winner >= 0 else UiTheme.UNKNOWN
	_result.visible = true


func _refresh() -> void:
	if _map == null:
		return
	var lines: PackedStringArray = PackedStringArray()
	if _difficulty != "":
		lines.append("AI %s" % _difficulty)
	if _details:
		var c: MapConfig = _map.config
		lines.append("%s  %d×%d 格｜%s 公尺/格｜縮放 %.2f" % [c.name, _map.width, _map.height, String.num(c.meters_per_cell), _zoom])
		if _map.in_bounds(_cell):
			lines.append("(%d, %d)  %s｜高度 %d" % [_cell.x, _cell.y, TERRAIN_NAMES[_map.terrain_at(_cell)], _map.elevation_at(_cell)])
		if _difficulty != "":
			lines.append("總部 我方 %d｜敵方 %d" % [ceili(_hq_hp[0]), ceili(_hq_hp[1])])
	_info.text = "\n".join(lines)
	_info.visible = not lines.is_empty()
