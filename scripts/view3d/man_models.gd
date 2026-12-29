class_name ManModels
extends RefCounted
## Foot soldiers with a skeleton, read from art/models/men.glb (made by
## tools/blender/make_men.py): one mesh a kind and one skeleton for all.
##
## Hundreds of them are drawn as MultiMeshes, which have no skeleton of their
## own. So every frame of every animation is written once into a texture, a row a
## frame with three texels a bone (the top three rows of its matrix from the
## rest pose), and shaders/man_model.gdshader moves the corners by it. A soldier
## then costs one instance, whatever he is doing; which frame he shows is in his
## custom data (custom_of), worked out by ManMotion.
##
## A new animation needs no code here: an action in men.glb becomes a Clip of
## its name (one that ends in "_loop" repeats; the import drops the ending).

const MODELS: PackedScene = preload("res://art/models/men.glb")
const SHADER: Shader = preload("res://shaders/man_model.gdshader")
const FPS: float = 30.0
const TEXELS_PER_BONE: int = 3
## Rows of the second texture: how many men can lie there as they fell
## (Ragdoll) at once; the others fall by an animation.
const FALLEN_MOST: int = 96


class Clip:
	extends RefCounted
	var name: StringName
	## Rows of the texture: its first, and how many.
	var first: int = 0
	var frames: int = 1
	var seconds: float = 0.0
	var loops: bool = false

	## The row to show `t` seconds into it.
	func row(t: float) -> int:
		var f: int = floori(t * FPS)
		return first + (posmod(f, frames) if loops else clampi(f, 0, frames - 1))


static var _clips: Dictionary[StringName, Clip] = {}
## Meshes by kind and distance, null for kinds without a skeleton:
## asked for once a man and frame.
static var _meshes: Array[ArrayMesh] = []
static var _material: ShaderMaterial
static var _bone_of: Dictionary[StringName, int] = {}
static var _rest: Array[Transform3D] = []
static var _rest_inv: Array[Transform3D] = []
## The animation texture as numbers, to read poses from.
static var _data: PackedFloat32Array
static var _fallen: PackedFloat32Array
static var _fallen_texture: ImageTexture
static var _fallen_new: bool = false
static var _free_rows: PackedInt32Array = PackedInt32Array()


## Whether figures of `kind` have a skeleton (the others are UnitModels.man).
static func has(kind: UnitModels.Man) -> bool:
	if _material == null:
		_load()
	return _meshes[kind * 2] != null


static func mesh(kind: UnitModels.Man, far: bool = false) -> ArrayMesh:
	if _material == null:
		_load()
	return _meshes[kind * 2 + int(far)]


## Null when there is none of that name.
static func clip(name: StringName) -> Clip:
	_load()
	return _clips.get(name)


static func clips() -> Array[Clip]:
	_load()
	return _clips.values()


## The material all of them share.
static func material() -> ShaderMaterial:
	if _material == null:
		_load()
	return _material


static func bone(name: StringName) -> int:
	return _bone_of[name]


## Where the bones are in the model's rest pose, in the model's space.
static func rest() -> Array[Transform3D]:
	_load()
	return _rest


## Where the bones are in what `row_of` shows (custom_of).
static func pose(shown: int) -> Array[Transform3D]:
	_load()
	var from: PackedFloat32Array = _data if shown >= 0 else _fallen
	var i: int = (shown if shown >= 0 else -shown - 1) * _rest.size() * TEXELS_PER_BONE * 4
	var out: Array[Transform3D] = []
	for b: int in _rest.size():
		out.append(Transform3D(Vector3(from[i], from[i + 4], from[i + 8]), Vector3(from[i + 1], from[i + 5], from[i + 9]),
			Vector3(from[i + 2], from[i + 6], from[i + 10]), Vector3(from[i + 3], from[i + 7], from[i + 11])) * _rest[b])
		i += 12
	return out


## A row of the second texture for one man alone; -1 when there is none left.
static func take_row() -> int:
	_load()
	if _free_rows.is_empty():
		return -1
	# The one given back longest ago: somebody may still be getting up from the last.
	var r: int = _free_rows[0]
	_free_rows.remove_at(0)
	return r


static func give_row(r: int) -> void:
	_free_rows.append(r)


## Bones of the man in row `r` of the second texture (flush() shows them).
static func write_row(r: int, bones: Array[Transform3D]) -> void:
	var i: int = r * _rest.size() * TEXELS_PER_BONE * 4
	for b: int in bones.size():
		var d: Transform3D = bones[b] * _rest_inv[b]
		_fallen[i] = d.basis.x.x
		_fallen[i + 1] = d.basis.y.x
		_fallen[i + 2] = d.basis.z.x
		_fallen[i + 3] = d.origin.x
		_fallen[i + 4] = d.basis.x.y
		_fallen[i + 5] = d.basis.y.y
		_fallen[i + 6] = d.basis.z.y
		_fallen[i + 7] = d.origin.y
		_fallen[i + 8] = d.basis.x.z
		_fallen[i + 9] = d.basis.y.z
		_fallen[i + 10] = d.basis.z.z
		_fallen[i + 11] = d.origin.z
		i += 12
	_fallen_new = true


## Sends what write_row changed to the graphics card (once a frame).
static func flush() -> void:
	if _fallen_new:
		_fallen_new = false
		_fallen_texture.update(_fallen_image())


static func _fallen_image() -> Image:
	return Image.create_from_data(_rest.size() * TEXELS_PER_BONE, FALLEN_MOST, false, Image.FORMAT_RGBAF, _fallen.to_byte_array())


## Instance data of a man of `side` who shows texture row `row`, with a share
## `mixed` (0..1) of row `old` left from what he did before. Rows below 0 are
## those of the second texture: -1 is its first.
static func custom_of(side: int, row: int, old: int = 0, mixed: float = 0.0) -> Color:
	return Color(row, old, mixed, side)


static func _load() -> void:
	if _material != null:
		return
	var scene: Node = MODELS.instantiate()
	var bones: Skeleton3D = scene.find_children("*", "Skeleton3D", true, false)[0]
	for kind: String in UnitModels.Man.keys():
		for end: String in ["", "_far"] as Array[String]:
			var found: Array[Node] = scene.find_children("man_%s%s" % [kind.to_lower(), end], "MeshInstance3D", true, false)
			_meshes.append(null if found.is_empty() else _bind(found[0] as MeshInstance3D, bones))
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter(&"frames", _bake(bones, scene.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer))
	_fallen.resize(_rest.size() * TEXELS_PER_BONE * 4 * FALLEN_MOST)
	_fallen_texture = ImageTexture.create_from_image(_fallen_image())
	_material.set_shader_parameter(&"fallen", _fallen_texture)
	for r: int in FALLEN_MOST:
		_free_rows.append(r)
	_material.set_shader_parameter(&"own_side", _rgb(Soldiers3D.SIDE_COLORS[GameMap.Side.PLAYER]))
	_material.set_shader_parameter(&"foe_side", _rgb(Soldiers3D.SIDE_COLORS[GameMap.Side.ENEMY]))
	scene.free()


static func _rgb(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)


## The mesh with its two strongest bones a corner in CUSTOM0 (bone, bone,
## share of the second), where a MultiMesh's shader can read them.
static func _bind(from: MeshInstance3D, bones: Skeleton3D) -> ArrayMesh:
	var old: Array = from.mesh.surface_get_arrays(0)
	var at: PackedInt32Array = old[Mesh.ARRAY_BONES]
	var share: PackedFloat32Array = old[Mesh.ARRAY_WEIGHTS]
	var n: int = (old[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var per: int = at.size() / n
	var bone_of: PackedInt32Array = PackedInt32Array()
	for i: int in from.skin.get_bind_count():
		var bone: int = from.skin.get_bind_bone(i)
		bone_of.append(bone if bone >= 0 else bones.find_bone(from.skin.get_bind_name(i)))
	var custom: PackedFloat32Array = PackedFloat32Array()
	custom.resize(n * 3)
	for v: int in n:
		var a: int = 0
		var b: int = 0
		var wa: float = 0.0
		var wb: float = 0.0
		for k: int in range(v * per, v * per + per):
			if share[k] > wa:
				b = a
				wb = wa
				a = at[k]
				wa = share[k]
			elif share[k] > wb:
				b = at[k]
				wb = share[k]
		custom[v * 3] = bone_of[a]
		custom[v * 3 + 1] = bone_of[b]
		custom[v * 3 + 2] = wb / maxf(wa + wb, 0.0001)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	for part: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_INDEX]:
		arrays[part] = old[part]
	arrays[Mesh.ARRAY_CUSTOM0] = custom
	var out: ArrayMesh = ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return out


## Writes all animations into one texture and notes where each one is.
static func _bake(bones: Skeleton3D, player: AnimationPlayer) -> ImageTexture:
	var count: int = bones.get_bone_count()
	for b: int in count:
		_bone_of[bones.get_bone_name(b)] = b
		_rest.append(bones.get_bone_global_rest(b))
		_rest_inv.append(_rest[b].affine_inverse())
	var data: PackedFloat32Array = PackedFloat32Array()
	var rows: int = 0
	for name: StringName in player.get_animation_list():
		var anim: Animation = player.get_animation(name)
		var c: Clip = Clip.new()
		c.loops = anim.loop_mode != Animation.LOOP_NONE
		c.name = name
		c.first = rows
		c.frames = maxi(1, roundi(anim.length * FPS) + (0 if c.loops else 1))
		c.seconds = c.frames / FPS
		_clips[c.name] = c
		rows += c.frames
		_bake_clip(bones, anim, c, _rest_inv, data)
	_data = data
	var image: Image = Image.create_from_data(count * TEXELS_PER_BONE, rows, false, Image.FORMAT_RGBAF, data.to_byte_array())
	return ImageTexture.create_from_image(image)


static func _bake_clip(bones: Skeleton3D, anim: Animation, c: Clip, rest_inv: Array[Transform3D], data: PackedFloat32Array) -> void:
	var count: int = bones.get_bone_count()
	var tracks: PackedInt32Array = PackedInt32Array()
	tracks.resize(count * 3)
	tracks.fill(-1)
	for t: int in anim.get_track_count():
		var bone: int = bones.find_bone(anim.track_get_path(t).get_concatenated_subnames())
		if bone < 0:
			continue
		match anim.track_get_type(t):
			Animation.TYPE_POSITION_3D: tracks[bone * 3] = t
			Animation.TYPE_ROTATION_3D: tracks[bone * 3 + 1] = t
			Animation.TYPE_SCALE_3D: tracks[bone * 3 + 2] = t
	var pose: Array[Transform3D] = []
	pose.resize(count)
	for f: int in c.frames:
		var at: float = f / FPS
		for b: int in count:
			var rest: Transform3D = bones.get_bone_rest(b)
			var place: Vector3 = anim.position_track_interpolate(tracks[b * 3], at) if tracks[b * 3] >= 0 else rest.origin
			var way: Quaternion = anim.rotation_track_interpolate(tracks[b * 3 + 1], at) if tracks[b * 3 + 1] >= 0 else rest.basis.get_rotation_quaternion()
			var size: Vector3 = anim.scale_track_interpolate(tracks[b * 3 + 2], at) if tracks[b * 3 + 2] >= 0 else Vector3.ONE
			var m: Transform3D = Transform3D(Basis(way) * Basis.from_scale(size), place)
			var parent: int = bones.get_bone_parent(b)
			pose[b] = pose[parent] * m if parent >= 0 else m
			var d: Transform3D = pose[b] * rest_inv[b]
			data.append_array([d.basis.x.x, d.basis.y.x, d.basis.z.x, d.origin.x,
				d.basis.x.y, d.basis.y.y, d.basis.z.y, d.origin.y,
				d.basis.x.z, d.basis.y.z, d.basis.z.z, d.origin.z])
