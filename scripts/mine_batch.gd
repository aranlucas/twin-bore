class_name MineBatch
extends Node3D
## One draw per Blender part, including when hundreds of rock cells share it.
## Static batches update on cell changes. Moving parts use their own small batch.

const KIT := preload("res://assets/mine.glb")
const PAINT := preload("res://scripts/mine.gdshader")

static var meshes: Dictionary[String, Mesh] = {}
var groups: Dictionary[String, MultiMesh] = {}
var counts: Dictionary[String, int] = {}


func _ready() -> void:
	if meshes.is_empty():
		var library := KIT.instantiate()
		var paint := ShaderMaterial.new()
		paint.shader = PAINT
		for child in library.get_children():
			var part := child as MeshInstance3D
			if part:
				part.mesh.surface_set_material(0, paint)
				meshes[part.name] = part.mesh
		library.free()


func begin() -> void:
	counts.clear()
	for group: MultiMesh in groups.values():
		group.visible_instance_count = 0


func _new_group(key: String) -> MultiMesh:
	var node := MultiMeshInstance3D.new()
	node.name = key
	add_child(node)
	var group := MultiMesh.new()
	group.transform_format = MultiMesh.TRANSFORM_3D
	group.use_colors = true
	group.mesh = meshes[key]
	node.multimesh = group
	groups[key] = group
	return group


func put(key: String, pos: Vector3, tint := Color.WHITE, basis_3d := Basis.IDENTITY) -> void:
	var group := groups[key] if groups.has(key) else _new_group(key)
	var i: int = counts.get(key, 0)
	if i >= group.instance_count:
		var old := group.buffer
		group.instance_count = maxi(4, i * 2)
		if i > 0:
			old.resize(group.instance_count * 16)
			group.buffer = old
	group.set_instance_transform(i, Transform3D(basis_3d, pos))
	group.set_instance_color(i, tint.srgb_to_linear())
	counts[key] = i + 1


func finish() -> void:
	for key in counts:
		groups[key].visible_instance_count = counts[key]
