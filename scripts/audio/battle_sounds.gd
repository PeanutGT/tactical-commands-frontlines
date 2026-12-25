class_name BattleSounds
extends RefCounted
## Which sounds the fighting makes. Reads what the rounds did
## (RoundFlight.events), as Rounds3D does for the picture; the simulation
## knows nothing of it. Whoever plays them asks `hearing` how loud and from
## which side a place on the screen is heard.
##
## SHORTCUT: what a bullet does where it ends is heard at once, not after its
## flight (under half a second); queue the cue by ShotEvent.seconds if it shows.

const IDS: Array[StringName] = [&"rifle", &"mg", &"cannon", &"explosion", &"near_miss",
	&"armor_ping", &"armor_bounce", &"armor_pierce"]
## These keep one voice per gun; the others take any recording each time.
const GUNS: Array[StringName] = [&"rifle", &"mg", &"cannon"]
## A gun is known by where it stands, to this many metres.
const VOICE_M: float = 8.0
## At or below this a sound is not worth playing.
const SILENT_DB: float = -40.0
## Quieter at the edge of the screen, and gone this many half screens out
## with the whole map in view and zoomed right in.
const EDGE_DB: float = -5.0
const GONE_AT_FAR: float = 2.0
const GONE_AT_CLOSE: float = 4.0
## Quieter and duller with the whole map in view.
const FAR_DB: float = -20.0
const FAR_CUTOFF: float = 1600.0
const CLOSE_CUTOFF: float = 20000.0
## A burst of this radius (m) and up is a big one.
const BIG_BURST_M: float = 20.0


class Cue:
	extends RefCounted
	var id: StringName
	var at_m: Vector2
	## Whose round it was (GameMap.Side).
	var side: int
	var db: float
	var pitch: float
	## Which kind of recording a gun has (modulo how many there are); -1 any.
	var voice: int = -1

	func _init(p_id: StringName, at: Vector3, p_side: int, p_db: float = 0.0, p_pitch: float = 1.0) -> void:
		id = p_id
		at_m = Vector2(at.x, at.y)
		side = p_side
		db = p_db
		pitch = p_pitch
		if GUNS.has(id):
			voice = absi(hash(Vector2i((at_m / VOICE_M).floor())))


static var _rifle_size: float = RoundFlight._caliber(SoldierWeapon.rifle())

var _flight: RoundFlight
var _read: int = 0


## The sounds of everything that happened since the last call.
func fresh(flight: RoundFlight) -> Array[Cue]:
	if flight != _flight:
		_flight = flight
		_read = 0
	var out: Array[Cue] = []
	var count: int = mini(flight.event_count - _read, flight.events.size())
	_read = flight.event_count
	for i: int in range(flight.events.size() - count, flight.events.size()):
		out.append_array(cues_of(flight.events[i]))
	return out


static func cues_of(e: ShotEvent) -> Array[Cue]:
	match e.kind:
		ShotEvent.Kind.TRACER:
			var out: Array[Cue] = [Cue.new(&"rifle" if is_equal_approx(e.size, _rifle_size) else &"mg", e.at, e.side)]
			if int(e.extra) == 1:
				out.append(Cue.new(&"near_miss", e.to, e.side))
			elif int(e.extra) == 2:
				out.append(Cue.new(&"armor_ping", e.to, e.side))
			return out
		ShotEvent.Kind.MUZZLE:
			return [_sized(&"cannon", e, inverse_lerp(0.3, 1.4, e.size))]
		ShotEvent.Kind.BURST:
			return [_sized(&"explosion", e, e.size / BIG_BURST_M)]
		ShotEvent.Kind.SPARK:
			return [_sized(&"armor_bounce", e, inverse_lerp(0.3, 1.4, e.size))]
		ShotEvent.Kind.PIERCE:
			return [_sized(&"armor_pierce", e, inverse_lerp(0.3, 1.4, e.size))]
	return []


## A small shell (`big` 0) is quieter and higher than a big one (1).
static func _sized(id: StringName, e: ShotEvent, big: float) -> Cue:
	var b: float = clampf(big, 0.0, 1.0)
	return Cue.new(id, e.at, e.side, lerpf(-8.0, 0.0, b), lerpf(1.3, 0.95, b))


## Loudness (dB, x) and side (-1 left to 1 right, y) of something at
## `screen` in a view of `size`. `close` is 1 zoomed right in, 0 with the
## whole map showing: a close view covers little ground, so what lies beyond
## its edge is still near.
static func hearing(screen: Vector2, size: Vector2, close: float) -> Vector2:
	var off: Vector2 = (screen - size * 0.5) / (size * 0.5)
	var out: float = maxf(absf(off.x), absf(off.y))
	var pan: float = clampf(off.x, -1.0, 1.0)
	var gone: float = lerpf(GONE_AT_FAR, GONE_AT_CLOSE, clampf(close, 0.0, 1.0))
	if out >= gone:
		return Vector2(SILENT_DB, pan)
	return Vector2(EDGE_DB * out * out if out <= 1.0 else lerpf(EDGE_DB, SILENT_DB, (out - 1.0) / (gone - 1.0)), pan)


## How much quieter the whole battle is at this zoom.
static func zoom_db(close: float) -> float:
	return FAR_DB * (1.0 - clampf(close, 0.0, 1.0))


## Distance swallows the high notes: nothing above this (Hz) at this zoom.
static func zoom_cutoff(close: float) -> float:
	return FAR_CUTOFF * pow(CLOSE_CUTOFF / FAR_CUTOFF, clampf(close, 0.0, 1.0))
