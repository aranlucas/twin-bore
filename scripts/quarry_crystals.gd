extends Node3D
## A faceted mineral cluster. The world marker and the pickup effect share
## the same geometry so the player can identify the prize from a distance.
const CYAN := Color("58f6ed")
const VIOLET := Color("b9a3ff")
const AMBER := Color("ffc764")

var cluster := Node3D.new()
var glow := OmniLight3D.new()
var haze := StandardMaterial3D.new()


func _ready() -> void:
	add_child(cluster)
	cluster.add_child(glow)
	glow.omni_range = 4.5
	glow.light_energy = 1.6
	haze.emission_enabled = true
	haze.emission_energy_multiplier = 1.3
	haze.roughness = 0.22
	haze.metallic = 0.33
	for i in 6:
		var gem := MeshInstance3D.new()
		var cutter := SurfaceTool.new()
		cutter.begin(Mesh.PRIMITIVE_TRIANGLES)
		cutter.set_smooth_group(-1)
		for j in 6:
			var a := Vector3.RIGHT.rotated(Vector3.UP, j * TAU / 6) * 0.23
			var b := a.rotated(Vector3.UP, TAU / 6)
			var tip := Vector3(0.08, 0.92, 0)
			var root := Vector3(0, -0.71, 0)
			for corner: Vector3 in [a, tip, b, b, root, a]:
				cutter.add_vertex(corner)
		cutter.generate_normals()
		gem.mesh = cutter.commit()
		gem.material_override = haze
		cluster.add_child(gem)
		if i > 0:
			var angle := TAU * i / 5
			gem.position = Vector3(0.31, -0.15, 0).rotated(Vector3.UP, angle)
			gem.rotation = Vector3(0, angle, -0.55)
			gem.scale = Vector3.ONE * (0.54 + i * 0.05)
	set_color(CYAN)


func set_color(color: Color) -> void:
	glow.light_color = color
	haze.albedo_color = color
	haze.emission = color * 0.52
