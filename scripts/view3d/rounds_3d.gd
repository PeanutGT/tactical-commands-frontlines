class_name Rounds3D
extends Node3D
## What the guns of the soldier world do, in the 3D view: tracers, shells
## and missiles where the simulation has them, muzzle flashes, dust, sparks
## and explosions, and the holes they leave (Craters3D). Read-only on RoundFlight. Everything is one MultiMesh of
## quads that face the camera (shaders/rounds_3d.gdshader).
##
## Heights near the ground are stretched like the figures (HEIGHT_SCALE), so
## that a bullet leaves the drawn rifle and passes the drawn heads.

const HEIGHT_SCALE: float = 5.0
## Above this many metres heights are true again.
const LOW_M: float = 3.0
const MOST: int = 1400
## From the middle of a figure to the end of its gun as drawn, metres.
const MAN_BARREL_M: float = 5.0
const CAR_BARREL_M: float = 22.0
## A burst no higher than this digs a hole, this many times its radius wide.
const CRATER_BELOW_M: float = 2.0
const CRATER_SIZE: float = 1.5
const TRACER_M: float = 26.0
const MIN_WIDTH_PX: float = 2.0
const TRACER: Array[Color] = [Color(1.0, 0.86, 0.5), Color(1.0, 0.62, 0.42)]
const FLASH: Color = Color(1.0, 0.82, 0.45)
const FIRE: Color = Color(1.0, 0.5, 0.14)
const SMOKE: Color = Color(0.2, 0.19, 0.18)
const PALE: Color = Color(0.72, 0.7, 0.66)
## A lost vehicle burns this long and smokes this long (seconds), a puff every
## so often; only so many do at once.
const BURN_SEC: float = 16.0
const SMOKE_SEC: float = 45.0
const BURN_GAP: float = 0.16
const BURN_MOST: int = 10
## Rounds of vehicles that do not fly flat leave the drawn muzzle and are back
## on the way the simulation has them after this many cells.
const JOIN_CELLS: float = 7.0
const EARTH: Color = Color(0.5, 0.42, 0.31)
const SPARK: Color = Color(1.0, 0.85, 0.55)


## One quad with a life of its own. Positions in cells.
class Bit:
	extends RefCounted
	var born: float
	var life: float
	var at: Vector3
	var vel: Vector3
	var fall: float = 0.0
	var size: Vector2          ## at birth and at the end
	var color: Color
	var glow: float = 0.0
	var ragged: float = 0.0
	var streak: float = 0.0    ## length in cells; 0 for a puff
	var stop: float = 0.0      ## share of its speed it loses each second


var _flight: RoundFlight
var _world: SoldierWorld
var _field: HeightField
var _mpc: float = 20.0
var _mm: MultiMesh = MultiMesh.new()
var _bits: Array[Bit] = []
var _read: int = 0
var _used: int = 0
var _ppc: float = 26.0
## The world's clock as drawn, seconds: runs smoothly after its ticks.
var _now: float = 0.0
## Missile id -> where its smoke has got to.
var _trail: Dictionary[int, Vector3] = {}
## Round id -> from where the simulation fires it to the drawn muzzle.
var _aside: Dictionary[int, Vector3] = {}
## Vehicle id -> how its guns are drawn (Soldiers3D.tops).
var tops: Dictionary[int, VehicleTop] = {}
## Blows of thrown turrets to show (Soldiers3D.thuds).
var thuds: Array[Array] = []
var _burn_next: float = 0.0
## Vehicles whose end has been shown.
var _blown: Dictionary[int, bool] = {}
## Callable(at_m: Vector2, side: int) -> bool: whether the viewer sees it;
## unset shows everything.
var shown: Callable
var craters: Craters3D = Craters3D.new()


func setup(world: SoldierWorld, field: HeightField) -> void:
	_world = world
	_flight = world.rounds
	_field = field
	_mpc = world.map.config.meters_per_cell
	_read = _flight.event_count
	_burn_next = 0.0
	_aside.clear()
	_blown.clear()
	_now = world.tick * SoldierRules.TICK_SEC
	craters.setup(world.map, field)
	if get_child_count() > 0:
		return
	add_child(craters)
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2.ONE
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.use_custom_data = true
	_mm.mesh = quad
	_mm.instance_count = MOST
	_mm.visible_instance_count = 0
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = preload("res://shaders/rounds_3d.gdshader")
	mat.render_priority = 2
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.multimesh = _mm
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3(-10000, -100, -10000), Vector3(20000, 200, 20000))
	add_child(node)


## Only what is in here (cells) is drawn; empty: everything.
var seen: Rect2 = Rect2()


func set_zoom(px_per_cell: float) -> void:
	_ppc = maxf(px_per_cell, 0.5)


## Quads drawn this frame.
func drawn() -> int:
	return _used


## Call once a frame with the time that passed in the match.
func refresh(delta: float) -> void:
	if _flight == null:
		return
	var tick_at: float = _world.tick * SoldierRules.TICK_SEC
	_now = clampf(_now + delta, tick_at - SoldierRules.TICK_SEC * 1.5, tick_at)
	_take_events()
	_burn(delta)
	for t: Array in thuds:
		_thud(t[0], t[1])
	thuds.clear()
	_used = 0
	var left: Array[Bit] = []
	for b: Bit in _bits:
		if _now < b.born + b.life:
			left.append(b)
			if _now >= b.born:
				_draw_bit(b)
	_bits = left
	_draw_flying()
	_mm.visible_instance_count = _used


## A point of the simulation (metres) in the view (cells).
func place(p: Vector3) -> Vector3:
	var at: Vector2 = Vector2(p.x, p.y)
	var up: float = p.z - _flight.ground(at)
	up = up * HEIGHT_SCALE if up < LOW_M else LOW_M * HEIGHT_SCALE + up - LOW_M
	return Vector3(p.x / _mpc, _field.ground_at(at / _mpc) + maxf(up, 0.0) / _mpc, p.y / _mpc)


func _sees(p: Vector3, side: int) -> bool:
	return not shown.is_valid() or shown.call(Vector2(p.x, p.y), side)


# --- Events ---

func _take_events() -> void:
	var fresh: int = mini(_flight.event_count - _read, _flight.events.size())
	_read = _flight.event_count
	for i: int in range(_flight.events.size() - fresh, _flight.events.size()):
		var e: ShotEvent = _flight.events[i]
		if _bits.size() > MOST - 100 and e.kind != ShotEvent.Kind.BURST:
			continue
		var born: float = e.tick * SoldierRules.TICK_SEC
		if _sees(e.at, e.side) or _sees(e.to, e.side):
			_show(e, born)


## Dust and clods where a turret strikes the ground, `speed` metres a second.
func _thud(at: Vector3, speed: float) -> void:
	if _bits.size() > MOST - 200:
		return
	var hard: float = clampf(speed / 8.0, 0.25, 1.0)
	for k: int in 7:
		var out: Vector2 = Vector2.from_angle(TAU * (k + randf()) / 7.0)
		var dust: Bit = _puff(at, _now, randf_range(0.7, 1.3), Vector2(0.12, 0.7) * (0.5 + hard), Color(EARTH.lightened(0.15), 0.5 * hard))
		dust.vel = Vector3(out.x, 0.25, out.y) * 1.3 * hard
		dust.stop = 0.7
	_burst_out(at, _now, int(8 * hard), 1.6 * hard, EARTH, 0.0, 0.5)


## Fire and smoke over vehicles lost lately.
func _burn(delta: float) -> void:
	if delta <= 0.0:
		return
	var puff: bool = _now >= _burn_next
	if puff:
		_burn_next = _now + BURN_GAP
	var n: int = 0
	for v: CombatVehicle in _world.vehicles:
		if not v.dead or (not puff and _blown.has(v.id)):
			continue
		var age: float = (_world.tick - v.dead_tick) * SoldierRules.TICK_SEC
		var fresh: bool = not _blown.has(v.id) and age < 1.0
		_blown[v.id] = true
		if v.flat or age > SMOKE_SEC or n >= BURN_MOST or _bits.size() > MOST - 200:
			continue
		var at: Vector3 = place(v.pos)
		if (seen.has_area() and not seen.grow(1.0).has_point(Vector2(at.x, at.z))) or not _sees(v.pos, v.side):
			continue
		n += 1
		var wide: float = v.half.y / _mpc
		at += Vector3(randf_range(-0.5, 0.5) * wide, 1.4 * wide, randf_range(-0.5, 0.5) * wide)
		if fresh:
			_explode(at, _now, wide * 1.3)
		var left: float = 1.0 - age / SMOKE_SEC
		if age < BURN_SEC:
			var fire: Bit = _puff(at, _now, randf_range(0.35, 0.6), Vector2(wide * 0.9, wide * 0.3), Color(FIRE, 0.9))
			fire.vel = Vector3(0.0, wide * 2.0, 0.0)
			fire.glow = 0.8
		var dark: Bit = _puff(at + Vector3(0.0, wide * 0.6, 0.0), _now, randf_range(2.2, 3.4), Vector2(wide * 0.7, wide * 2.4), Color(SMOKE, 0.25 + 0.4 * left))
		dark.vel = Vector3(randf_range(0.1, 0.3), 0.75, randf_range(-0.1, 0.1))
		dark.stop = 0.15


func _show(e: ShotEvent, born: float) -> void:
	var at: Vector3 = place(e.at)
	match e.kind:
		ShotEvent.Kind.TRACER:
			var to: Vector3 = place(e.to)
			var way: Vector3 = (to - at).normalized()
			var car: bool = e.at.z - _flight.ground(Vector2(e.at.x, e.at.y)) > 1.8
			var muzzle: Vector3 = tops[e.by].muzzle(true) if car and tops.has(e.by) else Vector3.INF
			if muzzle.is_finite():
				at = muzzle
				way = (to - at).normalized()
			else:
				at += way * minf(CAR_BARREL_M * 0.6 if car else MAN_BARREL_M, _mpc) / _mpc
			var far: float = at.distance_to(to)
			_flash(at, way, 0.16 + 0.18 * e.size, born)
			var t: Bit = _bit(at, born, maxf(0.04, e.seconds), Vector2(0.035, 0.035) * (0.7 + e.size), TRACER[e.side])
			t.vel = way * far / t.life
			t.streak = minf(TRACER_M / _mpc, far * 0.5)
			t.glow = 0.85
			_impact(to, way, int(e.extra), e.size, born + e.seconds)
		ShotEvent.Kind.MUZZLE:
			var way: Vector3 = (place(e.at + (e.to - e.at) * 0.02) - at).normalized()
			var car: bool = e.at.z - _flight.ground(Vector2(e.at.x, e.at.y)) > 1.8
			var muzzle: Vector3 = tops[e.by].muzzle(false) if car and tops.has(e.by) else Vector3.INF
			if muzzle.is_finite():
				at = muzzle
			else:
				at += way * (CAR_BARREL_M if car else MAN_BARREL_M) / _mpc
			_flash(at, way, 0.9 * e.size, born)
			for k: int in 4:
				var s: Bit = _puff(at + way * 0.18 * k, born, 0.9 + 0.2 * k, Vector2(0.25, 0.9) * e.size, Color(PALE, 0.4))
				s.vel = way * 0.5 + Vector3(0.0, 0.15, 0.0)
				s.stop = 0.8
		ShotEvent.Kind.DUST:
			craters.add(Vector2(at.x, at.z), 0.55 * e.size)
			_impact(at, Vector3.UP, 1, 1.6 * e.size, born)
			_burst_out(at, born, 5, 1.6 * e.size, EARTH, 0.0, 0.5)
		ShotEvent.Kind.SPARK:
			_impact(at, Vector3.UP, 2, 1.5 * e.size, born)
			_burst_out(at, born, 7, 2.2, SPARK, 1.0, 0.35)
		ShotEvent.Kind.PIERCE:
			_flash(at, Vector3.UP, 1.1 * e.size, born)
			_burst_out(at, born, 10, 2.6, SPARK, 1.0, 0.45)
			for k: int in 3:
				var s: Bit = _puff(at, born + 0.08 * k, 1.8, Vector2(0.3, 1.1) * e.size, Color(SMOKE, 0.65))
				s.vel = Vector3(randf_range(-0.2, 0.2), 0.6, randf_range(-0.2, 0.2))
		ShotEvent.Kind.GLANCE:
			var to: Vector3 = place(e.to)
			var t: Bit = _bit(at, born + e.extra, e.seconds * 2.0, Vector2(0.04, 0.02), SPARK)
			t.vel = (to - at) / t.life
			t.streak = 0.45
			t.glow = 1.0
		ShotEvent.Kind.BURST:
			var r: float = (8.0 + e.size * 0.4) / _mpc
			if e.at.z - _flight.ground(Vector2(e.at.x, e.at.y)) < CRATER_BELOW_M:
				craters.add(Vector2(at.x, at.z), r * CRATER_SIZE)
			_explode(at, born, r)


## What a small round does where it ends: `into` 0 a man, 1 earth or stone, 2 armour.
func _impact(at: Vector3, way: Vector3, into: int, size: float, born: float) -> void:
	if into == 2:
		_flash(at, way, 0.22 + 0.15 * size, born)
		_burst_out(at, born, 3, 1.5, SPARK, 1.0, 0.22)
		return
	var c: Color = EARTH.lightened(0.15) if into == 1 else Color(0.42, 0.16, 0.12)
	var p: Bit = _puff(at, born, 0.55, Vector2(0.1, 0.42) * (0.6 + size), Color(c, 0.6))
	p.vel = Vector3(0.0, 0.5, 0.0)
	p.stop = 0.7


func _explode(at: Vector3, born: float, r: float) -> void:
	at.y += r * 0.35
	var flash: Bit = _bit(at, born, 0.08, Vector2(r * 2.2, r * 1.6), Color(1.0, 0.9, 0.65))
	flash.glow = 1.0
	for k: int in 5:
		var out: Vector3 = Vector3(randf_range(-1, 1), randf_range(-0.1, 0.9), randf_range(-1, 1)) * r * 0.45
		var fire: Bit = _puff(at + out * 0.5, born + 0.015 * k, 0.38 + 0.05 * k, Vector2(r * 0.8, r * 1.7), Color(FIRE, 0.95))
		fire.vel = out * 2.0
		fire.stop = 0.8
		fire.glow = 0.75
	for k: int in 7:
		var out: Vector3 = Vector3(randf_range(-1, 1), randf_range(0.1, 1.0), randf_range(-1, 1)) * r * 0.6
		var dark: Bit = _puff(at + out, born + 0.1 + 0.03 * k, randf_range(1.8, 3.0), Vector2(r * 0.9, r * 2.6),
			Color((SMOKE if k % 2 == 0 else EARTH.darkened(0.25)), 0.6))
		dark.vel = Vector3(out.x * 0.7, r * randf_range(0.5, 1.1), out.z * 0.7)
		dark.stop = 0.45
	_burst_out(at, born, 12, 3.2 * sqrt(r), EARTH.darkened(0.3), 0.0, 0.8)
	_burst_out(at, born, 8, 4.5 * sqrt(r), FIRE, 1.0, 0.45)


func _flash(at: Vector3, way: Vector3, size: float, born: float) -> void:
	var f: Bit = _bit(at, born, 0.07, Vector2(size, size * 0.6), FLASH)
	f.glow = 1.0
	var tongue: Bit = _bit(at, born, 0.06, Vector2(size * 0.35, size * 0.2), FLASH)
	tongue.vel = way * 0.01
	tongue.streak = size * 1.3
	tongue.glow = 1.0


## `n` bits thrown up and out from `at`.
func _burst_out(at: Vector3, born: float, n: int, speed: float, color: Color, glow: float, life: float) -> void:
	for i: int in n:
		var a: Vector2 = Vector2.from_angle(randf() * TAU) * randf_range(0.3, 1.0)
		var b: Bit = _bit(at, born, life * randf_range(0.6, 1.2), Vector2(0.06, 0.03), color)
		b.vel = Vector3(a.x, randf_range(0.5, 1.5), a.y) * speed
		b.fall = 7.0
		b.streak = 0.16 if glow > 0.0 else 0.1
		b.glow = glow


func _bit(at: Vector3, born: float, life: float, size: Vector2, color: Color) -> Bit:
	var b: Bit = Bit.new()
	b.at = at
	b.born = born
	b.life = life
	b.size = size
	b.color = color
	_bits.append(b)
	return b


func _puff(at: Vector3, born: float, life: float, size: Vector2, color: Color) -> Bit:
	var b: Bit = _bit(at, born, life, size, color)
	b.ragged = 0.9
	return b


# --- Drawing ---

func _draw_bit(b: Bit) -> void:
	var age: float = _now - b.born
	var f: float = age / b.life
	var run: float = age if b.stop <= 0.0 else (1.0 - exp(-b.stop * 3.0 * age)) / (b.stop * 3.0)
	var at: Vector3 = b.at + b.vel * run
	if seen.has_area() and not seen.has_point(Vector2(at.x, at.z)):
		return
	at.y -= b.fall * age * age * 0.5
	var color: Color = b.color
	if b.streak > 0.0:
		var way: Vector3 = b.vel - Vector3(0.0, b.fall * age, 0.0)
		if b.fall > 0.0:
			color.a *= 1.0 - f * f
		_streak(at, way.normalized(), b.streak, lerpf(b.size.x, b.size.y, f), color, b.glow)
		return
	color.a *= 1.0 - f * f if b.glow > 0.0 else minf(1.0, age * 12.0) * (1.0 - f)
	var grown: float = 1.0 - (1.0 - f) * (1.0 - f)
	_add(Transform3D(Basis.from_scale(Vector3.ONE * lerpf(b.size.x, b.size.y, grown)), at), color,
		Color(0.0, b.glow, b.ragged, fposmod(b.born * 7.31 + b.at.x, 1.0)))


## A line of light whose head is at `head`.
func _streak(head: Vector3, way: Vector3, long: float, width: float, color: Color, glow: float) -> void:
	var thick: float = maxf(width, MIN_WIDTH_PX / _ppc)
	_add(Transform3D(Basis(way * long, Vector3.UP * thick, Vector3.BACK), head - way * long * 0.5), color, Color(1.0, glow, 0.0, 0.0))


func _add(xf: Transform3D, color: Color, custom: Color) -> void:
	if _used >= MOST:
		return
	_mm.set_instance_transform(_used, xf)
	_mm.set_instance_color(_used, color)
	_mm.set_instance_custom_data(_used, custom)
	_used += 1


func _draw_flying() -> void:
	var f: float = clampf(_now / SoldierRules.TICK_SEC - (_world.tick - 1), 0.0, 1.0)
	var seen: Dictionary[int, Vector3] = {}
	var aside: Dictionary[int, Vector3] = {}
	for r: Round in _flight.flying:
		if not _sees(r.pos, r.side):
			continue
		var at: Vector3 = place(r.last.lerp(r.pos, f))
		var behind: Vector3 = place(r.last.lerp(r.pos, f) - r.vel * 0.02)
		var out: float = INF  # how far it is from the drawn muzzle
		if r.weapon.flight != SoldierWeapon.Flight.SHELL and tops.has(r.by):
			var from: Vector3 = place(r.from)
			if not _aside.has(r.id):
				var muzzle: Vector3 = tops[r.by].muzzle(false)
				_aside[r.id] = muzzle - from if muzzle.is_finite() else Vector3.ZERO
			aside[r.id] = _aside[r.id]
			behind += _aside[r.id] * maxf(0.0, 1.0 - behind.distance_to(from) / JOIN_CELLS)
			at += _aside[r.id] * maxf(0.0, 1.0 - at.distance_to(from) / JOIN_CELLS)
			out = at.distance_to(from + _aside[r.id])
		var way: Vector3 = (at - behind).normalized()
		if way == Vector3.ZERO:
			continue
		match r.weapon.flight:
			SoldierWeapon.Flight.SHELL:
				# Nothing of it shows before it is out of the barrel.
				var muzzle: Vector3 = tops[r.by].muzzle(false) if tops.has(r.by) else Vector3.INF
				out = (at - muzzle).dot(way) if muzzle.is_finite() else INF
				if out > 0.0:
					_streak(at, way, minf(1.5, out), 0.13, TRACER[r.side].lightened(0.3), 0.9)
			SoldierWeapon.Flight.LOB:
				_streak(at, way, minf(0.7, out), 0.12, Color(0.16, 0.15, 0.14), 0.0)
				if tops.has(r.by) and tops[r.by].rockets:
					_streak(at - way * minf(0.5, out), way, minf(0.8, out), 0.22, FIRE.lightened(0.3), 1.0)
					_smoke_trail(r.id, at - way * minf(0.8, out), seen)
				else:
					_streak(at, way, minf(1.6, out), 0.05, Color(PALE, 0.5), 0.0)
			_:
				_streak(at, way, 0.55, 0.12, Color(0.85, 0.85, 0.8), 0.0)
				_streak(at - way * 0.4, way, 0.6, 0.2, FIRE.lightened(0.3), 1.0)
				_smoke_trail(r.id, at - way * 0.6, seen)
	_trail = seen
	_aside = aside


func _smoke_trail(id: int, at: Vector3, seen: Dictionary[int, Vector3]) -> void:
	const GAP: float = 0.28
	var from: Vector3 = _trail.get(id, at)
	var far: float = from.distance_to(at)
	var n: int = mini(12, int(far / GAP))
	for i: int in n:
		from = from.move_toward(at, GAP)
		var p: Bit = _puff(from, _now, 1.5, Vector2(0.14, 0.5), Color(PALE, 0.5))
		p.vel = Vector3(0.0, 0.08, 0.0)
	seen[id] = from
