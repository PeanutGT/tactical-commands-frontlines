class_name EnemyPanel
extends Control
## Readout of the enemy the player clicked on (UnitLayer.inspected), over
## that of the own selection: what can be seen of it (EnemySighting) and what
## its type beats and fears. Out of sight it greys and keeps the last look
## with its age; nothing newer shows until it is seen again. Reads the
## simulation, never changes it; clicks go through it.

const HEIGHT: float = 108.0
const PAD: float = 10.0
const GAP: float = 6.0
## It goes away this long after the last look.
const KEEP_SEC: float = 20.0
## Lost within this of the last look: it died in front of us.
const DIED_TICKS: int = 10

## The own selection's panel, to stand on top of.
var below: Control
var folded: bool = false:
	set(on):
		folded = on
		clip_contents = on
var _sim: Simulation
var _toggles: ViewToggles
var _units: UnitLayer
var _id: int = 0
var _last: EnemySighting


func setup(sim: Simulation, units: UnitLayer) -> void:
	_sim = sim
	_units = units
	if _toggles == null:
		_toggles = ViewToggles.new()
		add_child(_toggles)
		_toggles.position = Vector2(SelectionPanel.WIDTH - PAD - ViewToggles.WIDTH, 35.0)


func _process(_delta: float) -> void:
	if _sim == null:
		return
	refresh()
	visible = _last != null
	if not visible:
		return
	offset_bottom = below.offset_top - GAP if below.visible else below.offset_bottom
	offset_top = offset_bottom - (SelectionPanel.FOLDED_H if folded else HEIGHT)
	offset_right = offset_left + SelectionPanel.WIDTH
	queue_redraw()


## Takes a new look at what is inspected.
func refresh() -> void:
	var id: int = _units.inspected.keys()[0] if not _units.inspected.is_empty() else 0
	if id != _id:
		_id = id
		_last = null
	if id == 0:
		return
	var now: EnemySighting = EnemySighting.take(_sim, _units.view_side, id)
	if now != null:
		_last = now
	elif _last == null or age_sec() > KEEP_SEC \
			or (_sim.tick - _last.tick <= DIED_TICKS and not EnemySighting.any_left(_sim, id)):
		_units.inspected.clear()
		_id = 0
		_last = null


## Match seconds since it was last seen.
func age_sec() -> float:
	return float(_sim.tick - _last.tick) / Simulation.TICK_RATE


func _draw() -> void:
	if _last == null:
		return
	var s: EnemySighting = _last
	var lost: bool = s.tick != _sim.tick and age_sec() > 0.5
	var w: float = size.x - PAD * 2.0
	draw_style_box(UiTheme.panel(UiTheme.GRAPHITE, UiTheme.HOSTILE if not lost else UiTheme.EDGE, 1), Rect2(Vector2.ZERO, size))
	draw_rect(Rect2(0, 0, 4, size.y), UiTheme.HOSTILE)
	var there: int = s.count(EnemySighting.Body.FIT) + s.count(EnemySighting.Body.WOUNDED)
	UnitReadout.head(self, PAD, w, s.type, s.side, "%d/%d" % [there, s.bodies.size()] if not s.bodies.is_empty() else "")
	if not s.bodies.is_empty():
		var colors: Array[Color] = []
		for b: EnemySighting.Body in s.bodies:
			colors.append(Color(UnitReadout.FIGURE_COLORS[b], 0.3 if b == EnemySighting.Body.UNSEEN else 1.0))
		var foot: bool = s.type.kind == UnitType.Kind.INFANTRY
		UnitReadout.figures(self, Vector2(PAD, 47.0), w - ViewToggles.WIDTH - 6.0, UnitRatings.target_of(s.type), colors, PackedFloat32Array() if foot else s.health)
	var words: String = "%d 秒前看到" % ceili(age_sec()) if lost else MemberStatus.DOING_NAMES[s.doing]
	var ink: Color = UiTheme.UNKNOWN if lost else MemberStatus.DOING_COLORS[s.doing]
	UnitReadout.gauge(self, Vector2(PAD, 60.0), w - 90.0, UnitGlyph.Stat.HEALTH, s.strength, MemberStatus.strength_color(s.strength), str(ceili(s.strength * 100.0)))
	draw_string(UiTheme.text_font(), Vector2(PAD, 73.0), words, HORIZONTAL_ALIGNMENT_RIGHT, w, 13, ink)
	UnitReadout.effects(self, size.x - PAD - ViewToggles.WIDTH - 4.0, 47.0, s.effects)
	UnitReadout.traits(self, PAD, 92.0, w, s.type.id)
	if lost:
		draw_rect(Rect2(Vector2.ZERO, size), Color(UiTheme.GRAPHITE, 0.45))
		draw_string(UiTheme.text_font(), Vector2(PAD, 73.0), words, HORIZONTAL_ALIGNMENT_RIGHT, w, 13, ink)
