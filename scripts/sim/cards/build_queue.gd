class_name BuildQueue
extends RefCounted
## Object blueprints the infantry squads were told to build (BUILD_OBJECT):
## each squad works through its own list, the oldest first. A blueprint is
## paid for the moment it goes down, so a further build order goes behind the
## ones still open; any other order calls the whole list off. A squad walks
## until the blueprint is within reach, stands there until it is done
## (ObjectWorks does the building) and goes on to the next. State lives here,
## keyed by squad id, as in SquadWorks.

## How often one that stands too far off is sent again.
const RESEND_TICKS: int = Simulation.TICK_RATE

var _sim: Simulation
## Squad id -> ids of its blueprints, the one in hand first.
var _open: Dictionary[int, PackedInt32Array] = {}
## Squad id -> blueprint it did some work on this tick (ObjectWorks); for the view.
var at_work: Dictionary[int, int] = {}


func _init(sim: Simulation) -> void:
	_sim = sim


func busy(id: int) -> bool:
	return _open.has(id)


## Blueprints squad `id` still has to build, the one in hand among them.
func count(id: int) -> int:
	return _open[id].size() if _open.has(id) else 0


## The blueprint squad `id` is on, or null.
func current(id: int) -> SimUnit:
	return _sim.unit(_open[id][0]) if _open.has(id) else null


func add(sq: Squad, blueprint: SimUnit) -> void:
	var list: PackedInt32Array = _open.get(sq.id, PackedInt32Array())
	list.append(blueprint.id)
	_open[sq.id] = list
	if list.size() == 1:
		_send(sq, blueprint)


func cancel(id: int) -> void:
	_open.erase(id)


## Nobody is at work on what has just gone off the field (wire laid, a
## blueprint shot up): the view looks up what `at_work` names.
func drop_gone() -> void:
	for id: int in at_work.keys():
		if _sim.unit(at_work[id]) == null:
			at_work.erase(id)


func update() -> void:
	for id: int in _open.keys():
		var sq: Squad = _sim.squad(id)
		if sq == null or sq.is_wiped_out() or sq.riding != null or _led_again(sq):
			_open.erase(id)
			continue
		var list: PackedInt32Array = _open[id]
		var before: int = list[0]
		while not list.is_empty() and not _is_open(_sim.unit(list[0])):
			list.remove_at(0)
		if list.is_empty():
			_open.erase(id)
			continue
		_open[id] = list
		var b: SimUnit = _sim.unit(list[0])
		if b.id != before:
			_send(sq, b)
		elif (_sim.tick + id) % RESEND_TICKS == 0 and not sq.moving and not sq.needs_path and not sq.in_contact \
				and not ObjectWorks.in_reach(_sim, sq, b):
			_send(sq, b)


## Its general has it back.
func _led_again(sq: Squad) -> bool:
	var army: Army = _sim.armies[sq.side]
	return army != null and army.under_orders(sq.id)


static func _is_open(b: SimUnit) -> bool:
	return b != null and b.is_alive() and b.is_blueprint()


## Walks `sq` to a free place beside `b`, or stops it where it can work from.
## It goes to that very place: one a friend's spot pushed further off would
## stand there with the blueprint out of reach.
func _send(sq: Squad, b: SimUnit) -> void:
	var taken: Array[Vector2i] = []
	for id: int in _open:
		var other: Squad = _sim.squad(id)
		if id != sq.id and other != null and _open[id][0] == b.id:
			var to: Vector2 = other.target if other.moving or other.needs_path else other.anchor
			taken.append(_sim.map.cell_of_m(to))
	var post: Vector2i = ObjectWorks.post_for(_sim, sq.id, b.cell(), taken)
	var w: SoldierWorld = _sim.soldier_world
	if post.x < 0:
		w.order_halt(sq)
	else:
		w.order_move(sq, (Vector2(post) + Vector2(0.5, 0.5)) * _sim.map.config.meters_per_cell, true)


func hash_parts() -> Array:
	var out: Array = []
	var ids: Array = _open.keys()
	ids.sort()
	for id: int in ids:
		out.append([id, _open[id]])
	return out
