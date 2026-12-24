class_name WaterFlow
extends RefCounted
## Which way and how fast the water of a map runs, for drawing it. Each body of
## water that crosses the map's edge in two places or more is solved like a
## current in a sheet: pressure 1 where it comes in, 0 where it leaves, none
## through the banks. So it runs along bends, splits round islands and stands
## still in side arms and ponds. The place farthest down the map (largest row,
## then column) is where it leaves.

## Rounds of the solver; it starts from the distance along the water, so few do.
const ROUNDS: int = 160
const OVER_RELAX: float = 1.8
const STEPS: Array[int] = [-1, 1, 0, 0]


## Direction × speed per cell (1 = the usual speed of that river), carried a
## little past the banks. `wet`: 1 per cell that is water.
static func solve(wet: PackedByteArray, width: int, height: int) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	out.resize(wet.size())
	var seen: PackedByteArray = PackedByteArray()
	seen.resize(wet.size())
	for i: int in wet.size():
		if wet[i] == 1 and seen[i] == 0:
			_solve_body(fill(PackedInt32Array([i]), wet, seen, width, height), width, height, out)
	for pass_n: int in 2:
		_spread(out, width, height)
	return out


## Cells reached from `from` over cells that are 1 in `on`, marked in `seen`.
static func fill(from: PackedInt32Array, on: PackedByteArray, seen: PackedByteArray, width: int, height: int) -> PackedInt32Array:
	var cells: PackedInt32Array = from.duplicate()
	for i: int in from:
		seen[i] = 1
	var k: int = 0
	while k < cells.size():
		var x: int = cells[k] % width
		var y: int = cells[k] / width
		k += 1
		for d: int in 4:
			var nx: int = x + STEPS[d]
			var ny: int = y + STEPS[3 - d]
			if nx < 0 or ny < 0 or nx >= width or ny >= height:
				continue
			var n: int = ny * width + nx
			if on[n] == 1 and seen[n] == 0:
				seen[n] = 1
				cells.append(n)
	return cells


static func _solve_body(cells: PackedInt32Array, width: int, height: int, out: PackedVector2Array) -> void:
	# Where it crosses the map's edge, in runs of touching cells.
	var rim: PackedByteArray = PackedByteArray()
	rim.resize(out.size())
	var on: PackedByteArray = rim.duplicate()
	var rims: PackedInt32Array = PackedInt32Array()
	for i: int in cells:
		on[i] = 1
		var x: int = i % width
		var y: int = i / width
		if x == 0 or y == 0 or x == width - 1 or y == height - 1:
			rim[i] = 1
			rims.append(i)
	rims.sort()
	var mouths: Array[PackedInt32Array] = []
	var used: PackedByteArray = PackedByteArray()
	used.resize(out.size())
	for i: int in rims:
		if used[i] == 0:
			mouths.append(fill(PackedInt32Array([i]), rim, used, width, height))
	if mouths.size() < 2:
		return
	# Distance to the outlet as a first guess of the pressure.
	var pressure: PackedFloat32Array = PackedFloat32Array()
	pressure.resize(out.size())
	var fixed: PackedByteArray = PackedByteArray()
	fixed.resize(out.size())
	var reached: PackedByteArray = PackedByteArray()
	reached.resize(out.size())
	var order: PackedInt32Array = fill(mouths[-1], on, reached, width, height)
	for k: int in order.size():
		pressure[order[k]] = float(k) / order.size()
	for m: int in mouths.size():
		for i: int in mouths[m]:
			fixed[i] = 1
			pressure[i] = 0.0 if m == mouths.size() - 1 else 1.0
	# Neighbours that are water, listed once.
	var links: Array[PackedInt32Array] = []
	var free: PackedInt32Array = PackedInt32Array()
	for i: int in cells:
		if fixed[i] == 1:
			continue
		var near: PackedInt32Array = PackedInt32Array()
		for n: int in [i - 1, i + 1, i - width, i + width]:
			if on[n] == 1:
				near.append(n)
		free.append(i)
		links.append(near)
	for r: int in ROUNDS:
		for k: int in free.size():
			var sum: float = 0.0
			for n: int in links[k]:
				sum += pressure[n]
			var i: int = free[k]
			pressure[i] += OVER_RELAX * (sum / links[k].size() - pressure[i])
	var speeds: PackedFloat32Array = PackedFloat32Array()
	for i: int in cells:
		var x: int = i % width
		var y: int = i / width
		var v: Vector2 = Vector2.ZERO
		if x > 0 and on[i - 1] == 1:
			v.x += pressure[i - 1] - pressure[i]
		if x < width - 1 and on[i + 1] == 1:
			v.x += pressure[i] - pressure[i + 1]
		if y > 0 and on[i - width] == 1:
			v.y += pressure[i - width] - pressure[i]
		if y < height - 1 and on[i + width] == 1:
			v.y += pressure[i] - pressure[i + width]
		out[i] = v
		if v.length() > 0.00001:
			speeds.append(v.length())
	if speeds.is_empty():
		return
	speeds.sort()
	var usual: float = speeds[speeds.size() / 2]
	for i: int in cells:
		out[i] = (out[i] / usual).limit_length(1.8)


## Smooths the current and carries it one cell past the banks.
static func _spread(v: PackedVector2Array, width: int, height: int) -> void:
	var was: PackedVector2Array = v.duplicate()
	var touched: Dictionary[int, bool] = {}
	for i: int in was.size():
		if was[i] == Vector2.ZERO:
			continue
		for dy: int in range(-1, 2):
			for dx: int in range(-1, 2):
				var x: int = i % width + dx
				var y: int = i / width + dy
				if x >= 0 and y >= 0 and x < width and y < height:
					touched[y * width + x] = true
	for i: int in touched:
		var sum: Vector2 = Vector2.ZERO
		var n: int = 0
		for dy: int in range(maxi(-1, -(i / width)), mini(2, height - i / width)):
			for dx: int in range(maxi(-1, -(i % width)), mini(2, width - i % width)):
				var o: Vector2 = was[i + dy * width + dx]
				if o != Vector2.ZERO:
					sum += o
					n += 1
		v[i] = sum / n


## The current as a texture for the water shader: R, G = x, z.
static func image(v: PackedVector2Array, offshore: PackedFloat32Array, width: int, height: int) -> Image:
	var data: PackedFloat32Array = PackedFloat32Array()
	for i: int in v.size():
		data.append_array(PackedFloat32Array([v[i].x, v[i].y, offshore[i]]))
	return Image.create_from_data(width, height, false, Image.FORMAT_RGBF, data.to_byte_array())
