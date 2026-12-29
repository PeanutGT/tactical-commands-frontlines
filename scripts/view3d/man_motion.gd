class_name ManMotion
extends RefCounted
## What one soldier is seen doing: reads his state each frame (step), picks
## the animation that goes with it and keeps its time. The simulation knows
## nothing of it.
##
## In order: down (falls, then lies there), digging, running, getting down on
## his belly or up again, firing, being hit, changing the magazine, and else
## aiming or at the ready. Clips are ManModels' <stance>_<what>; from one to
## the next he passes in BLEND_SEC.

const STANCES: Array[String] = ["stand", "crouch", "prone"]
const BLEND_SEC: float = 0.16
## Shots to a magazine, and how long after the last one he keeps aiming.
const MAGAZINE: int = 7
const AIM_AFTER_SEC: float = 1.2
## How long a burst on the move shows.
const BURST_SEC: float = 0.45
## The shortest time changing the magazine may be squeezed into: it has to
## fit between two shots.
const RELOAD_LEAST_SEC: float = 0.8
## Loss of health that makes him flinch.
const FLINCH_HP: float = 1.0
## Speeds (metres a second) at which running and advancing play as made, and how
## far from that they may go.
const RUN_MPS: float = 7.0
const ADVANCE_MPS: float = 7.0
const RATE_LEAST: float = 0.6
const RATE_MOST: float = 1.35
## Steps are timed by the speed of the last moments, not of one frame.
const SPEED_FOLLOW: float = 6.0
## The same for getting up from where he was thrown.
const RISE_BLEND_SEC: float = 0.45
const PRONE: int = Soldier.Stance.PRONE

## [stance][what] -> clip.
static var _table: Array[Dictionary] = []

var clip: ManModels.Clip
var time: float = 0.0
## Plays at this many times its own speed; below 0 backwards.
var rate: float = 1.0
## Whether he was on his feet, wounded or not, when last seen.
var alive: bool = true
## How he lies when he was thrown down (Ragdoll) instead of falling by an
## animation, and whether he has gone down since somebody looked at this.
var thrown: Ragdoll
var fell: bool = false
## Was on the move when he went down.
var was_moving: bool = false
var _blend: float = BLEND_SEC
var _old_row: int = 0
var _mixed: float = 0.0
var _stance: int = Soldier.Stance.STAND
var _fired: int = -1
var _shots: int = 0
var _since_shot: float = INF
var _hp: float = 0.0
var _down: bool = false
var _at: Vector2 = Vector2.INF
var _speed: float = RUN_MPS


## The clip for `what` (ready, aim, run, advance, advance_fire, fire, reload,
## hit) in `stance`; null when there is none (nobody advances on his belly).
static func clip_of(stance: int, what: StringName) -> ManModels.Clip:
	if _table.is_empty():
		for s: String in STANCES:
			var row: Dictionary[StringName, ManModels.Clip] = {}
			for w: StringName in [&"ready", &"aim", &"run", &"advance", &"advance_fire", &"fire", &"reload", &"hit"] as Array[StringName]:
				row[w] = ManModels.clip(StringName("%s_%s" % [s, w]))
			_table.append(row)
	return _table[stance][what]


## As `s` is right now, in the middle of nothing.
static func of(s: Soldier) -> ManMotion:
	var m: ManMotion = ManMotion.new()
	m._stance = s.stance
	m._fired = s.fired_tick
	m._shots = s.id % MAGAZINE
	m._hp = s.hp
	m._down = s.state != Soldier.State.OK
	m.clip = ManModels.clip(&"wounded") if m._down else clip_of(s.stance, &"ready")
	# Men side by side do not breathe and step as one.
	m.time = fposmod(s.id * 0.37, 1.0) * m.clip.seconds
	return m


## Moves on by `dt` seconds of the match. `walks` and `works`: Soldiers3D has
## him walk to, or dig at, his squad's building site. `at`: where he is
## drawn, metres; his steps keep up with it.
func step(s: Soldier, dt: float, walks: bool, works: bool, at: Vector2 = Vector2.INF) -> void:
	if dt > 0.0:
		if at.is_finite() and _at.is_finite():
			_speed = lerpf(_speed, at.distance_to(_at) / dt, 1.0 - exp(-SPEED_FOLLOW * dt))
		_at = at
	time += dt * rate
	_since_shot += dt
	_mixed = maxf(0.0, _mixed - dt / _blend)
	var fired: bool = s.fired_tick != _fired
	_fired = s.fired_tick
	if fired:
		_since_shot = 0.0
		_shots += 1
	var hurt: bool = s.hp < _hp - FLINCH_HP
	_hp = s.hp
	if s.state != Soldier.State.OK:
		if not _down:
			_down = true
			_fall(s)
		elif _over() and clip.name != &"wounded":
			play(ManModels.clip(&"wounded"))
		return
	if _down:
		# On his feet again, by way of his belly.
		_down = false
		_stance = PRONE
		var up: bool = thrown != null
		play(clip_of(PRONE, &"ready"))
		thrown = null
		_blend = RISE_BLEND_SEC if up else BLEND_SEC
	if works:
		_keep(ManModels.clip(&"dig"))
		_stance = Soldier.Stance.STAND
		return
	if walks or s.moving:
		_stance = Soldier.Stance.STAND if walks else s.stance as int
		_move(s, walks)
		return
	if s.stance != _stance:
		var drop: bool = s.stance == PRONE
		var rise: bool = _stance == PRONE
		_stance = s.stance
		if drop or rise:
			play(ManModels.clip(&"go_prone"), 1.0 if drop else -1.0)
			return
	if clip.name == &"go_prone" and not _over():
		return
	if fired:
		play(clip_of(_stance, &"fire"))
	elif hurt:
		play(clip_of(_stance, &"hit"))
	elif clip.loops or _over():
		if _shots >= MAGAZINE and _since_shot > 0.3:
			_shots = 0
			var reload: ManModels.Clip = clip_of(_stance, &"reload")
			play(reload, clampf(reload.seconds / maxf(s.cooldown, RELOAD_LEAST_SEC), 1.0, 2.0))
		else:
			_keep(clip_of(_stance, &"aim" if s.aim != Vector2.ZERO or _since_shot < AIM_AFTER_SEC else &"ready"))


## Runs, or walks with the weapon up while he has a target; the steps go on
## when he changes from one walk to the other.
func _move(s: Soldier, walks: bool) -> void:
	var what: StringName = &"run"
	if not walks and _stance != PRONE and (s.aim != Vector2.ZERO or _since_shot < AIM_AFTER_SEC):
		what = &"advance_fire" if _since_shot < BURST_SEC else &"advance"
	var next: ManModels.Clip = clip_of(_stance, what)
	var again: bool = clip.loops and clip.frames == next.frames
	var t: float = time
	_keep(next)
	if again:
		time = t
	rate = clampf(_speed / (RUN_MPS if what == &"run" else ADVANCE_MPS), RATE_LEAST, RATE_MOST)


## Dead: falls unless he lies already.
func die(s: Soldier) -> void:
	alive = false
	if not _down:
		_down = true
		_fall(s)


## Only lets time pass (the dead).
func lie(dt: float) -> void:
	time += dt * rate
	_mixed = maxf(0.0, _mixed - dt / _blend)


## Begins `next` from its start (its end, backwards).
func play(next: ManModels.Clip, at_rate: float = 1.0) -> void:
	_old_row = shown()
	_mixed = 1.0
	_blend = BLEND_SEC
	clip = next
	rate = at_rate
	time = 0.0 if at_rate >= 0.0 else next.seconds


func custom(side: int) -> Color:
	return ManModels.custom_of(side, shown(), _old_row, _mixed)


## The row he shows (ManModels.custom_of).
func shown() -> int:
	return clip.row(time) if thrown == null else -1 - thrown.row


## The row he showed before he did what he does now.
func shown_before() -> int:
	return _old_row


func _keep(loop: ManModels.Clip) -> void:
	if clip != loop:
		play(loop)
	rate = 1.0


func _over() -> bool:
	return not clip.loops and (time >= clip.seconds if rate >= 0.0 else time <= 0.0)


func _fall(s: Soldier) -> void:
	fell = true
	was_moving = clip in [clip_of(_stance, &"run"), clip_of(_stance, &"advance"), clip_of(_stance, &"advance_fire")] and _stance != PRONE
	var back: bool = _stance != PRONE and s.id % 5 < 3
	play(ManModels.clip(&"die_back" if back else &"die_front"))
	if _stance == PRONE:
		time = clip.seconds * 0.7
