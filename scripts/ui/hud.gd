class_name Hud
extends CanvasLayer
## Screen-space overlay: the battle panel, the group bar and report feed,
## the selection and its buttons, the result banner, and (F10) map info, the cell under the
## cursor and the controls.
## Layout and the controls text live in hud.tscn.

const TERRAIN_NAMES: Array[String] = [
	"平地", "樹林", "道路", "水域", "建築", "據點", "敵方出兵區", "我方出兵區", "總部", "橋梁", "淺灘", "瓦礫", "倒木", "沼澤", "高作物田", "泥地", "沙地",
]
const WATCH_HELP: String = """視野　1 全部　2 藍軍　3 紅軍（單看一方時，顯示它的迷霧、群組命令與戰報）
時間　P 暫停　－／＋ 遊戲速度（0.5～3 倍）
鏡頭　滾輪縮放；中鍵或空白鍵＋左鍵拖曳；WASD／方向鍵／邊緣捲動；點小地圖跳過去
　　　旋轉（3D）：按住 Q 或 E；按住 Alt 左右移動滑鼠；Alt＋滾輪；斜線「/」轉回我方在下。拉遠是正上方俯視，越拉近視角越低
J 跳到下一處交火　M 全圖　L 補給範圍與控制區邊界（看全部時顯示藍軍的）
G 格線　F9 2D／3D　F10 收起說明　Esc 選單與設定　F12 除錯面板（設定裡開啟開發模式後）"""
@onready var _info: Label = %Info
@onready var _help: Label = %Help
@onready var _hint: Label = %Hint
@onready var _battle_panel: BattlePanel = %BattlePanel
@onready var _result: Label = %Result
@onready var minimap: Minimap = %Minimap
@onready var selection_panel: SelectionPanel = %SelectionPanel
@onready var enemy_panel: EnemyPanel = %EnemyPanel
@onready var group_bar: GroupBar = %GroupBar
@onready var report_feed: ReportFeed = %ReportFeed
@onready var unit_actions: UnitActions = %UnitActions

## The enemy's cards, under the report feed.
var card_notices: CardNotices = CardNotices.new()
## The legend lies this far below the end of the battle panel, which grows with
## the match's goals and its events (the panel starts 10 px down).
const LEGEND_GAP: float = 16.0

## How far the side panels of a watched match push down what is below them.
var _watch_top: float = 0.0
var _map: GameMap
## What the L overlay's colours and lines mean, shown with it.
var range_legend: RangeLegend = RangeLegend.new()
var _zoom: float = 1.0
var _cell: Vector2i = Vector2i(-1, -1)
var _selected: int = 0
var _hq_hp: Array[float] = [0.0, 0.0]
var _difficulty: String = ""
## F10 shows map info and the controls.
var _details: bool = false
## Frames a second as shown (GameSettings show_fps), and when that was read (ms).
var _fps: int = 0
var _fps_ms: int = 0
const FPS_EVERY_MS: int = 500


func _ready() -> void:
	card_notices.name = "CardNotices"
	add_child(card_notices)
	move_child(card_notices, report_feed.get_index() + 1)
	# The controls list lies over the panels at the bottom, not under them.
	_help.z_index = 50
	range_legend.visible = false
	range_legend.add_theme_stylebox_override("panel", UiTheme.panel(UiTheme.GRAPHITE, UiTheme.EDGE, 1))
	add_child(range_legend)
	range_legend.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	range_legend.grow_horizontal = Control.GROW_DIRECTION_BOTH
	range_legend.offset_top = LEGEND_GAP + BattlePanel.HEAD_H + BattlePanel.SCORE_H
	_help.add_theme_stylebox_override("normal", UiTheme.panel(UiTheme.GRAPHITE, UiTheme.EDGE, 1))


func _process(_delta: float) -> void:
	if GameSettings.on(&"show_fps") and Time.get_ticks_msec() - _fps_ms >= FPS_EVERY_MS:
		_fps_ms = Time.get_ticks_msec()
		_fps = roundi(Engine.get_frames_per_second())
		_refresh()
	var feed: Rect2 = report_feed.get_rect()
	var top: float = feed.end.y + 8.0 if report_feed.visible else feed.position.y
	card_notices.position = Vector2(card_notices.get_viewport_rect().size.x - 12.0 - card_notices.size.x, top)


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo or key.physical_keycode != KEY_F10:
		return
	set_details(not _details)
	get_viewport().set_input_as_handled()


## Before a match the screens over the map have no use for the hints.
func set_in_match(on: bool) -> void:
	_info.get_parent_control().visible = on
	_hint.visible = on and not _details


## Shows or hides map info and the controls list.
func set_details(on: bool) -> void:
	_details = on
	_help.visible = on
	_hint.visible = not on
	_refresh()


## Two AIs are being watched: nothing that gives orders, the controls list
## for a viewer, and room at the top corners for both sides' status.
func setup_watch(sim: Simulation, units: UnitLayer, view: WorldView, style: StylePack) -> void:
	minimap.setup(sim, units, view, style)
	report_feed.setup(sim)
	card_notices.setup(sim)
	_help.text = WATCH_HELP


## Both sides' panels grow with their groups; what lies below them follows.
func keep_below(panels: Array[SideStatus]) -> void:
	var follow: Callable = func() -> void:
		var top: float = 0.0
		for p: SideStatus in panels:
			top = maxf(top, p.custom_minimum_size.y + 8.0)
		_info.get_parent_control().position.y += top - _watch_top
		report_feed.position.y += top - _watch_top
		_watch_top = top
	for p: SideStatus in panels:
		p.minimum_size_changed.connect(follow)
	follow.call()


## The match has started: the minimap, the selection readout, the group bar
## and the report feed go live (the last two only with generals).
func setup_match(sim: Simulation, units: UnitLayer, view: WorldView, style: StylePack) -> void:
	minimap.setup(sim, units, view, style)
	_make_room_for_minimap()
	selection_panel.setup(sim, units)
	enemy_panel.setup(sim, units)
	enemy_panel.below = selection_panel
	group_bar.setup(sim)
	report_feed.setup(sim)
	card_notices.setup(sim)


## A tall minimap pushes the command panel up.
func _make_room_for_minimap() -> void:
	var box: Vector2 = minimap.box_size(minimap.shown_cells())
	if box.y <= Minimap.MAX_SHORT_PX + Minimap.BORDER_PX:
		return
	var up: float = -Minimap.MARGIN_PX - box.y - UnitActions.PAD - 8.0
	unit_actions.offset_top = up
	unit_actions.offset_bottom = up


func show_map(map: GameMap) -> void:
	_map = map
	_refresh()


func set_zoom(zoom: float) -> void:
	_zoom = zoom
	_refresh()


## A setting shown here changed.
func refresh_settings() -> void:
	_refresh()


## `cell` outside the map hides the cell line.
func set_cursor(cell: Vector2i) -> void:
	_cell = cell
	_refresh()


func set_selection(count: int) -> void:
	_selected = count
	unit_actions.set_selection(count)
	_refresh()


## The deployment panel is up: a shorter selection readout fits below it.
func set_setting_up(on: bool) -> void:
	selection_panel.max_rows = SelectionPanel.SETUP_ROWS if on else SelectionPanel.MAX_ROWS


func set_difficulty(name: String) -> void:
	_difficulty = name
	_battle_panel.visible = true
	_refresh()


## Call whenever the simulation has stepped: the panel and HQ health.
func set_battle(sim: Simulation) -> void:
	_battle_panel.set_battle(sim)
	range_legend.offset_top = LEGEND_GAP + BattlePanel.height(sim) + BattlePanel.EVENT_H * BattlePanel.recent_events(sim).size()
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
	var head: PackedStringArray = PackedStringArray()
	if _difficulty != "":
		head.append("AI %s" % _difficulty)
	if GameSettings.on(&"show_fps"):
		head.append("%d FPS" % _fps)
	if GameSettings.on(&"dev_mode"):
		head.append("開發模式：F12 除錯面板")
	if not head.is_empty():
		lines.append("｜".join(head))
	if _details:
		var c: MapConfig = _map.config
		lines.append("%s  %d×%d 格｜%s 公尺/格｜縮放 %.2f" % [c.name, _map.width, _map.height, String.num(c.meters_per_cell), _zoom])
		if _map.in_bounds(_cell):
			lines.append("(%d, %d)  %s｜高度 %d" % [_cell.x, _cell.y, TERRAIN_NAMES[_map.terrain_at(_cell)], _map.elevation_at(_cell)])
		if _difficulty != "":
			lines.append("總部 %s %d｜%s %d" % [SideNames.of(0), ceili(_hq_hp[0]), SideNames.of(1), ceili(_hq_hp[1])])
	_info.text = "\n".join(lines)
	_info.visible = not lines.is_empty()
