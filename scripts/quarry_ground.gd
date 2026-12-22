extends Node3D
## One metre across and half a metre vertically. Each chunk draws only the
## boundary between solid earth and air, including the underside of tunnels.
const SIZE := 8
const SCALE := Vector3(1, 0.5, 1)
const AXES: Array[Vector3i] = [Vector3i.RIGHT, Vector3i.UP, Vector3i.BACK]
var air: Dictionary[Vector3i,bool] = {}
var corners_cache: Dictionary[Vector3i,Vector3] = {}
var chunks: Dictionary[Vector3i,MeshInstance3D] = {}
var dirty: Dictionary[Vector3i,bool] = {}
var mat := ShaderMaterial.new()
var marks := Image.create(1024, 1024, false, Image.FORMAT_L8)
var tracks := ImageTexture.create_from_image(marks)


func _ready() -> void:
	mat.shader = preload("res://scripts/soil.gdshader")
	mat.set_shader_parameter("earth", preload("res://assets/quarry/soil_diff.jpg"))
	mat.set_shader_parameter("relief", preload("res://assets/quarry/soil_nor_gl.jpg"))
	mat.set_shader_parameter("packed_map", preload("res://assets/quarry/soil_arm.jpg"))
	mat.set_shader_parameter("tracks", tracks)
	for x in range(-3, 3):
		for z in range(-3, 3):
			dirty[Vector3i(x, -1, z)] = true
	rebuild()


func solid(cell: Vector3i) -> bool:
	return cell.y < 0 and not air.has(cell)


func blocked(p: Vector3) -> bool:
	return solid(Vector3i((p / SCALE).floor()))


func height(p: Vector3) -> float:
	var cell := Vector3i((p / SCALE).floor())
	cell.y = mini(cell.y, 0)
	while cell.y > -64 and not solid(cell + Vector3i.DOWN):
		cell.y -= 1
	return cell.y * 0.5


func ceiling(p: Vector3) -> float:
	var cell := Vector3i((p / SCALE).floor())
	while cell.y < 0:
		if solid(cell):
			return cell.y * 0.5
		cell.y += 1
	return INF


func carve(cell: Vector3i) -> void:
	if air.has(cell):
		return
	air[cell] = true
	for i in 8:
		corners_cache.erase(cell + Vector3i(i & 1, (i >> 1) & 1, (i >> 2) & 1))
	# Normals and smoothed corners depend on the neighbouring samples.
	var lo := Vector3i((Vector3(cell - Vector3i.ONE * 2) / SIZE).floor())
	var hi := Vector3i((Vector3(cell + Vector3i.ONE) / SIZE).floor())
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, mini(-1, hi.y) + 1):
			for z in range(lo.z, hi.z + 1):
				dirty[Vector3i(x, y, z)] = true


func cut(p: Vector3) -> void:
	var center := Vector3i((p / SCALE).floor())
	for x in range(maxi(-23, center.x - 3), mini(23, center.x + 4)):
		for z in range(maxi(-14, center.z - 3), mini(23, center.z + 4)):
			var radius := Vector2(x + 0.5 - p.x, z + 0.5 - p.z).length()
			if radius > 3.15:
				continue
			var lip := maxf(radius - 2.1, 0.0)
			var bottom := maxi(-64, center.y + roundi(lip * lip * 3))
			var top := mini(0, center.y + 11 - roundi(lip * lip * 4))
			for y in range(bottom, top):
				carve(Vector3i(x, y, z))
	rebuild()


# Keep the cutting face just behind the auger tip. Include the width of
# the tracks, even on diagonal headings where a corner can snag on a cell.
func cut_tunnel(p: Vector3, forward: Vector3) -> bool:
	var center := Vector3i((p / SCALE).floor())
	var right := forward.cross(Vector3.UP)
	for z in range(maxi(-14, center.z - 4), mini(23, center.z + 5)):
		for x in range(maxi(-23, center.x - 4), mini(23, center.x + 5)):
			var delta := Vector3(x + 0.5 - p.x, 0, z + 0.5 - p.z)
			var ahead := delta.dot(forward)
			var width := absf(delta.dot(right))
			if ahead < -1.9 or ahead > 2.16 or width > 2.25:
				continue
			var tunnel_rows := 8 if width < 1.85 else 6
			for y in range(center.y, mini(0, center.y + tunnel_rows)):
				carve(Vector3i(x, y, z))
	if dirty.is_empty():
		return false
	rebuild()
	return true


func rebuild() -> void:
	for key in dirty:
		build_chunk(key)
	dirty.clear()


# Smooth the block silhouette by moving each corner toward the mean of the
# incident face centres. Use global coordinates to keep chunk seams watertight.
func corner(v: Vector3i) -> Vector3:
	if corners_cache.has(v):
		return corners_cache[v]
	var delta := Vector3.ZERO
	var count := 0
	for i in 3:
		var a := AXES[(i + 1) % 3]
		var b := AXES[(i + 2) % 3]
		for j in 4:
			var step := a * (j & 1) + b * (j >> 1)
			if solid(v - step) != solid(v - step - AXES[i]):
				delta += Vector3(a + b) * 0.5 - Vector3(step)
				count += 1
	var point := (Vector3(v) + delta / maxi(1, count) * 0.84) * SCALE
	corners_cache[v] = point
	return point


func build_chunk(key: Vector3i) -> void:
	var origin := key * SIZE
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	var lookup: Dictionary[Vector3i,int] = {}
	for x in SIZE:
		for y in SIZE:
			for z in SIZE:
				var cell := origin + Vector3i(x, y, z)
				var inside := solid(cell)
				for i in 3:
					var v := cell + AXES[i]
					if inside == solid(v):
						continue
					var a := AXES[(i + 1) % 3]
					var b := AXES[(i + 2) % 3]
					var corners: Array[Vector3i] = [v, v + b, v + a + b, v + a]
					if not inside:
						corners.reverse()
					for j: int in [0, 1, 2, 0, 2, 3]:
						var c := corners[j]
						if not lookup.has(c):
							lookup[c] = vertices.size()
							vertices.append(corner(c))
						indices.append(lookup[c])
	if indices.is_empty():
		if chunks.has(key):
			chunks[key].mesh = null
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var surface := SurfaceTool.new()
	surface.create_from_arrays(arrays)
	surface.generate_normals()
	if not chunks.has(key):
		var piece := MeshInstance3D.new()
		piece.material_override = mat
		add_child(piece)
		chunks[key] = piece
	chunks[key].mesh = surface.commit()


func imprint(pose: Transform3D) -> void:
	for side: float in [-1.0, 1.0]:
		for i in range(-5, 6):
			var world := pose * Vector3(side * 0.98 + i * 0.046, 0, 0.065 * absf(i / 5.0))
			var pixel := Vector2i((Vector2(world.x, world.z) / 48.0 + Vector2.ONE * 0.5) * 1024)
			marks.fill_rect(Rect2i(pixel, Vector2i(2, 2)), Color.WHITE)
	tracks.update(marks)
