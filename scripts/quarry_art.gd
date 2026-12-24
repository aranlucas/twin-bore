extends Node3D

const STEEL := Color("313841")
const RUBBER := Color("171a20")
const GOLD := Color("ffb615")
const ALLOY := Color("929ca5")
const PAINT: Array[Color] = [Color("30768a"), Color("427c49"), Color("cf5424")]
const SIGNS: Array[String] = ["WORKSHOP", "WEIGH STATION", "FUEL DEPOT"]
const RUN := 1.88
const RADIUS := 0.36
const PADS := 30
var phases: Array[float] = [0.0, 0.0]
var belts: Array[MultiMesh] = []
var rotors: Array[Node3D] = []
var ram := Node3D.new()
var mount := Node3D.new()
var bit := Node3D.new()
var materials: Dictionary[Color,StandardMaterial3D] = {}


func part(parent: Node3D, shape: Mesh, p: Vector3, color: Color) -> MeshInstance3D:
	var obj := MeshInstance3D.new()
	obj.mesh = shape
	if not materials.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.64
		mat.metallic = 0.35 if color == STEEL else 0.08
		materials[color] = mat
	obj.material_override = materials[color]
	parent.add_child(obj)
	obj.position = p
	return obj


func box(parent: Node3D, p: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = size
	return part(parent, shape, p, color)


func drum(
	parent: Node3D, p: Vector3, r: float, h: float, color: Color, top := 1.0
) -> MeshInstance3D:
	var shape := CylinderMesh.new()
	shape.radial_segments = 16
	shape.bottom_radius = r
	shape.top_radius = r * top
	shape.height = h
	return part(parent, shape, p, color)


func sign_text(parent: Node3D, p: Vector3, caption: String, scale_px: float) -> void:
	var label := Label3D.new()
	label.text = caption
	label.position = p
	label.font_size = 64
	label.pixel_size = scale_px
	label.outline_size = 5
	parent.add_child(label)


## Joins the direct mesh children of source into one surface per material.
func join(source: Node3D) -> Dictionary[Material, SurfaceTool]:
	var batches: Dictionary[Material, SurfaceTool] = {}
	for child in source.get_children():
		var piece := child as MeshInstance3D
		if not piece:
			continue
		var mat := piece.material_override
		if not batches.has(mat):
			batches[mat] = SurfaceTool.new()
		batches[mat].append_from(piece.mesh, 0, piece.transform)
	return batches


## Replaces the static meshes directly under parent with one per material.
## Every separate mesh costs a draw call in the view and in each shadow split.
func fuse(parent: Node3D) -> void:
	var batches := join(parent)
	for child in parent.get_children():
		if child is MeshInstance3D:
			child.free()
	for mat in batches:
		var merged := MeshInstance3D.new()
		merged.mesh = batches[mat].commit()
		merged.material_override = mat
		parent.add_child(merged)


## Bakes the direct children of source into one mesh per material on target.
func merge(source: Node3D, target: Node3D) -> void:
	var batches := join(source)
	for mat in batches:
		var merged := MeshInstance3D.new()
		merged.mesh = batches[mat].commit()
		var finish := mat as StandardMaterial3D
		if finish and not finish.emission_enabled:
			var enamel := ShaderMaterial.new()
			enamel.shader = preload("res://scripts/enamel.gdshader")
			enamel.set_shader_parameter("paint", finish.albedo_color)
			enamel.set_shader_parameter("metal", finish.metallic)
			enamel.set_shader_parameter("dirt", preload("res://assets/quarry/soil_diff.jpg"))
			merged.material_override = enamel
		else:
			merged.material_override = mat
		target.add_child(merged)
	source.free()


func pipe(parent: Node3D, from: Vector3, to: Vector3, r := 0.04) -> void:
	var tube := drum(parent, (from + to) / 2, r, from.distance_to(to) + r, STEEL)
	tube.quaternion = Quaternion(Vector3.UP, from.direction_to(to))


func glow(piece: MeshInstance3D, mat: StandardMaterial3D) -> void:
	piece.material_override = mat


func glow_material(color: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat


func build_belts(rig: Node3D) -> void:
	var pads := Node3D.new()
	box(pads, Vector3.ZERO, Vector3(0.52, 0.06, 0.16), STEEL)
	box(pads, Vector3.UP * 0.04, Vector3(0.5, 0.04, 0.045), RUBBER)
	for pad: MeshInstance3D in pads.get_children():
		var belt := MultiMeshInstance3D.new()
		belt.multimesh = MultiMesh.new()
		belt.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		belt.multimesh.mesh = pad.mesh
		belt.material_override = pad.material_override
		belt.multimesh.instance_count = PADS * 2
		rig.add_child(belt)
		belts.append(belt.multimesh)
	pads.free()
	move_belts(0, 0, 0)


func move_belts(speed: float, yaw: float, dt: float) -> void:
	var half_loop := RUN + PI * RADIUS
	for track in 2:
		var side := track * 2.0 - 1.0
		var travel := speed + side * yaw * 0.98
		phases[track] = fposmod(phases[track] - travel * dt, half_loop * 2)
		for i in PADS:
			var s := fposmod(i * half_loop * 2 / PADS + phases[track], half_loop * 2)
			var back := s >= half_loop
			if back:
				s -= half_loop
			var angle := maxf(0, s - RUN) / RADIUS
			var spot := Vector3(
				0, RADIUS * cos(angle), minf(s, RUN) - RUN / 2 + RADIUS * sin(angle)
			)
			if back:
				spot = -spot
				angle += PI
			var pose := Transform3D(
				Basis(Vector3.RIGHT, angle), Vector3(side * 0.98, 0.42, 0) + spot
			)
			var index := track * PADS + i
			belts[0].set_instance_transform(index, pose)
			belts[1].set_instance_transform(index, pose.translated_local(Vector3.UP * 0.04))


func build_track(hull: Node3D, x: float) -> void:
	var side := signf(x)
	box(hull, Vector3(x, 0.42, 0), Vector3(0.44, 0.66, RUN), RUBBER)
	for z: float in [-RUN / 2, RUN / 2]:
		drum(hull, Vector3(x, 0.42, z), 0.33, 0.44, RUBBER).rotation.z = PI / 2
	for i in 5:
		var z := (i - 2) * 0.47
		var r := 0.23 if i in [0, 4] else 0.17
		var y := 0.42 if i in [0, 4] else 0.32
		drum(hull, Vector3(side * 1.21, y, z), r, 0.06, GOLD).rotation.z = PI / 2
		drum(hull, Vector3(side * 1.225, y, z), r * 0.45, 0.06, STEEL).rotation.z = PI / 2
	box(hull, Vector3(x, 0.9, -0.02), Vector3(0.54, 0.07, 2.2), GOLD)
	for end: float in [-1.0, 1.0]:
		var flap := box(hull, Vector3(x, 0.84, end * 1.19), Vector3(0.54, 0.06, 0.3), GOLD)
		flap.rotation.x = end * 0.45


func build_fan(rig: Node3D, hull: Node3D, side: float) -> void:
	var hub := Vector3(side * 0.98, 1.61, 0.64)
	drum(hull, hub - Vector3(0, 0.17, 0), 0.4, 0.24, GOLD)
	drum(hull, hub - Vector3(0, 0.05, 0), 0.37, 0.02, RUBBER)
	drum(hull, hub - Vector3(0, 0.49, 0), 0.17, 0.42, STEEL)
	var lip := TorusMesh.new()
	lip.inner_radius = 0.345
	lip.outer_radius = 0.42
	lip.rings = 24
	lip.ring_segments = 8
	part(hull, lip, hub + Vector3(0, 0.02, 0), GOLD)
	for i in 2:
		var arm := Vector3(0.37, 0, 0).rotated(Vector3.UP, PI / 4 + i * PI / 2)
		var rise := Vector3(0, 0.075, 0)
		pipe(hull, hub + rise - arm, hub + rise + arm, 0.014)
	var rotor := Node3D.new()
	rig.add_child(rotor)
	rotor.position = hub
	rotors.append(rotor)
	var blades := Node3D.new()
	drum(blades, Vector3.ZERO, 0.075, 0.07, GOLD)
	for i in 6:
		var turn := Basis(Vector3.UP, i * PI / 3)
		var blade := box(blades, turn * Vector3(0.2, 0, 0), Vector3(0.27, 0.018, 0.12), ALLOY)
		blade.basis = turn * Basis(Vector3.RIGHT, 0.32)
	merge(blades, rotor)


## Tapered screw flight, wound so increasing rotation.y carries spoil rearward.
func auger_flight() -> ArrayMesh:
	const STEPS := 54
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var last: Array[Vector3] = []
	for i in STEPS + 1:
		var t := float(i) / STEPS
		var spoke := Vector3.RIGHT.rotated(Vector3.UP, t * TAU * 3)
		var y := 0.17 + t * 0.8
		var root := spoke * lerpf(0.34, 0.03, t)
		var rim := spoke * lerpf(0.67, 0.13, t) + Vector3(0, y, 0)
		var ring: Array[Vector3] = [
			root + Vector3(0, y + 0.06, 0), rim, root + Vector3(0, y - 0.06, 0)
		]
		if i:
			for k in 2:
				for v: Vector3 in [
					last[k], last[k + 1], ring[k], ring[k], last[k + 1], ring[k + 1]
				]:
					st.add_vertex(v)
		last = ring
	st.generate_normals()
	return st.commit()


func build_auger(rig: Node3D) -> void:
	# The mount holds the tilt, so bit.rotation.y is a pure spin about the shaft.
	rig.add_child(ram)
	box(ram, Vector3(0, 0, -0.5), Vector3(0.47, 0.32, 1.0), STEEL)
	for side: float in [-1.0, 1.0]:
		drum(ram, Vector3(0.34 * side, 0, -0.5), 0.083, 1.0, ALLOY).rotation.x = PI / 2
		drum(ram, Vector3(0.34 * side, 0, -0.21), 0.13, 0.42, GOLD).rotation.x = PI / 2
	ram.position = Vector3(0, 0.82, -1.1)
	rig.add_child(mount)
	drum(mount, Vector3.ZERO, 0.17, 1.15, GOLD).rotation.z = PI / 2
	mount.position = Vector3(0, 0.82, -1.32)
	set_boom(0.0)
	mount.add_child(bit)
	var steel := Node3D.new()
	drum(steel, Vector3(0, 0.05, 0), 0.56, 0.14, STEEL)
	drum(steel, Vector3(0, 0.6, 0), 0.4, 1.0, STEEL, 0.05)
	part(steel, auger_flight(), Vector3.ZERO, GOLD)
	for i in 8:
		var turn := Basis(Vector3.UP, i * TAU / 8)
		box(steel, turn * Vector3(0.56, 0.08, 0), Vector3(0.14, 0.16, 0.09), ALLOY).basis = turn
	merge(steel, bit)


func set_boom(deploy: float) -> void:
	mount.position = Vector3(0, 0.82, -1.32).lerp(Vector3(0, 0.57, -1.94), deploy)
	mount.rotation.x = lerpf(-PI / 2, -PI + 0.25, deploy)
	var reach := mount.position - ram.position
	ram.rotation.x = atan2(reach.y, -reach.z)
	ram.scale.z = reach.length()


func build_rig(rig: Node3D) -> void:
	build_belts(rig)
	var beam := SpotLight3D.new()
	rig.add_child(beam)
	beam.position = Vector3(0, 2.04, -1.22)
	beam.rotation.x = -0.26
	beam.spot_range = 12
	beam.spot_angle = 43
	beam.spot_attenuation = 1.55
	beam.light_energy = 4.8
	beam.light_color = Color("ffe4b8")
	beam.shadow_enabled = true
	var hull := Node3D.new()
	var tail := glow_material(Color("ff2414"), 2.2)
	var lamp := glow_material(Color("fff0c4"), 1.6)
	var amber := glow_material(Color("ff7a14"), 1.4)
	# Chassis, engine deck and the sloped tail plate.
	box(hull, Vector3(0, 0.6, 0), Vector3(1.48, 0.56, 2.6), STEEL)
	box(hull, Vector3(0, 1.08, 0.42), Vector3(1.44, 0.44, 1.92), GOLD)
	box(hull, Vector3(0, 1.46, 0.6), Vector3(1.08, 0.34, 0.92), GOLD)
	var wedge := PrismMesh.new()
	wedge.size = Vector3(0.3, 0.33, 1.08)
	wedge.left_to_right = 1
	part(hull, wedge, Vector3(0, 1.465, 1.21), GOLD).rotation.y = PI / 2
	sign_text(rig, Vector3(0, 1.475, 1.225), "TB  /  07", 0.0032)
	(rig.get_child(-1) as Node3D).rotation.x = -atan2(0.3, 0.33)
	# Cab.
	box(hull, Vector3(0, 1.57, -0.41), Vector3(1.32, 0.91, 1.17), Color("183748"))
	box(hull, Vector3(0, 1.2, -0.41), Vector3(1.4, 0.24, 1.25), GOLD)
	box(hull, Vector3(0, 2.05, -0.41), Vector3(1.52, 0.12, 1.38), GOLD)
	box(hull, Vector3(0, 2.12, -0.5), Vector3(0.9, 0.04, 0.8), STEEL)
	drum(hull, Vector3(0, 2.16, -0.42), 0.16, 0.06, RUBBER)
	glow(drum(hull, Vector3(0, 2.26, -0.42), 0.12, 0.16, RUBBER, 0.8), amber)
	# Louvred vents: tail grille and engine deck.
	box(hull, Vector3(0, 1.07, 1.385), Vector3(0.82, 0.34, 0.02), RUBBER)
	box(hull, Vector3(0, 1.635, 0.62), Vector3(0.7, 0.02, 0.66), RUBBER)
	for i in 5:
		var slat := box(hull, Vector3(0, 0.95 + i * 0.06, 1.4), Vector3(0.8, 0.012, 0.05), ALLOY)
		slat.rotation.x = 0.5
		slat = box(hull, Vector3(0, 1.65, 0.38 + i * 0.12), Vector3(0.68, 0.014, 0.07), STEEL)
		slat.rotation.x = 0.4
	# Four socket collars on the rear crossbar, clear of the lift rotors.
	box(hull, Vector3(0, 1.37, 1.48), Vector3(1.82, 0.1, 0.32), STEEL)
	for i in 4:
		var socket := Vector3((i - 1.5) * 0.44, 1.45, 1.52)
		drum(hull, socket, 0.19, 0.1, ALLOY)
		drum(hull, socket + Vector3.UP * 0.045, 0.15, 0.04, RUBBER)
	# Rear bumper.
	box(hull, Vector3(0, 0.62, 1.36), Vector3(1.4, 0.2, 0.12), GOLD)
	for i in 5:
		box(hull, Vector3((i - 2) * 0.28, 0.62, 1.425), Vector3(0.1, 0.19, 0.01), RUBBER)
	for side: float in [-1.0, 1.0]:
		build_track(hull, side * 0.98)
		build_fan(rig, hull, side)
		drum(hull, Vector3(side * 0.57, 1.1, 1.4), 0.135, 0.07, RUBBER).rotation.x = PI / 2
		var lens := drum(hull, Vector3(side * 0.57, 1.1, 1.435), 0.1, 0.05, RUBBER)
		lens.rotation.x = PI / 2
		glow(lens, tail)
		box(hull, Vector3(side * 0.52, 2.02, -1.12), Vector3(0.28, 0.15, 0.1), RUBBER)
		glow(box(hull, Vector3(side * 0.52, 2.02, -1.175), Vector3(0.22, 0.1, 0.02), RUBBER), lamp)
		for z: float in [-0.98, 0.16]:
			box(hull, Vector3(side * 0.67, 1.6, z), Vector3(0.09, 0.84, 0.12), GOLD)
		# Roll cage: roof, over the deck, then down to the tail.
		var x := side * 0.49
		pipe(hull, Vector3(x, 2.13, -0.9), Vector3(x, 2.13, 0.3))
		pipe(hull, Vector3(x, 2.13, 0.3), Vector3(x, 1.93, 0.95))
		pipe(hull, Vector3(x, 1.93, 0.95), Vector3(x, 1.3, 1.4))
		pipe(hull, Vector3(x, 1.93, 0.95), Vector3(x, 1.6, 0.95))
		drum(hull, Vector3(side * 0.42, 1.75, 0.27), 0.055, 0.34, ALLOY)
		pipe(hull, Vector3(side * 0.6, 0.6, -1.1), Vector3(side * 0.4, 0.75, -1.34), 0.07)
	for z: float in [0.3, 0.95]:
		var y := 2.13 if z < 0.5 else 1.93
		pipe(hull, Vector3(-0.49, y, z), Vector3(0.49, y, z))
	drum(hull, Vector3(0, 0.82, -1.27), 0.44, 0.14, GOLD).rotation.x = PI / 2
	merge(hull, rig)
	build_auger(rig)


func _ready() -> void:
	var sun := DirectionalLight3D.new()
	add_child(sun)
	sun.rotation_degrees = Vector3(-32, -54, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 65
	sun.light_color = Color("fff0d5")
	sun.light_energy = 0.94
	var sky := Environment.new()
	add_child(preload("res://assets/quarry/works.glb").instantiate())
	get_viewport().msaa_3d = Viewport.MSAA_4X
	sky.background_mode = Environment.BG_SKY
	sky.sky = Sky.new()
	var panorama := PanoramaSkyMaterial.new()
	panorama.panorama = preload("res://assets/quarry/clouds.hdr")
	panorama.energy_multiplier = 2.1
	sky.sky.sky_material = panorama
	sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color = Color("b7d2ff")
	sky.ambient_light_energy = 0.28
	sky.fog_sky_affect = 0.08
	sky.tonemap_exposure = 0.82
	sky.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	sky.fog_enabled = true
	sky.fog_density = 0.0018
	sky.fog_light_color = Color("c1dbee")
	get_world_3d().environment = sky
	var rng := RandomNumberGenerator.new()
	rng.seed = 152
	for i in 4:
		var edge := Node3D.new()
		add_child(edge)
		edge.rotation.y = i * PI / 2
		box(edge, Vector3(0, 1, -24), Vector3(48, 2.2, 0.16), Color("45667a"))
		box(edge, Vector3(0, 2.1, -24), Vector3(48, 0.12, 0.22), Color.SILVER)
		for x in range(-24, 25, 3):
			box(edge, Vector3(x, 1, -23.9), Vector3(0.14, 2.3, 0.2), STEEL)
		for x in range(-35, 36, 10):
			var floors := rng.randi_range(1, 4)
			var z: float = -rng.randf_range(54, 79)
			box(edge, Vector3(x, floors * 1.5, z), Vector3(9, floors * 3, 9), Color("aaa69e"))
			for j in floors:
				box(edge, Vector3(x, j * 3 + 1.7, z), Vector3(9.04, 1.85, 9.04), Color("436178"))
			for k in range(-4, 5, 2):
				box(
					edge,
					Vector3(x + k, floors * 1.5, z + 4.54),
					Vector3(0.2, floors * 3, 0.1),
					Color("b6b5ac")
				)
		fuse(edge)
	for i in 3:
		var bay := Node3D.new()
		add_child(bay)
		bay.position = Vector3((i - 1) * 13, 0, -17)
		box(bay, Vector3(0, 2, -5), Vector3(8, 4, 1.4), PAINT[i])
		box(bay, Vector3(0, 4, -3), Vector3(8.4, 0.25, 5), STEEL)
		box(bay, Vector3(0, 3.86, -0.55), Vector3(8.5, 1.24, 0.32), PAINT[i])
		sign_text(bay, Vector3(0, 3.85, -0.36), SIGNS[i], 0.012)
		box(bay, Vector3(0, 0.03, 0), Vector3(7, 0.16, 6), STEEL)
		for side: float in [-1.0, 1.0]:
			box(bay, Vector3(side * 3.8, 1.9, -1), Vector3(0.28, 3.8, 0.28), STEEL)
			box(bay, Vector3(side * 3.8, 0.63, -1), Vector3(0.35, 1.26, 0.35), GOLD)
			box(bay, Vector3(side * 3.32, 0.13, 0), Vector3(0.3, 0.05, 6), GOLD)
			drum(bay, Vector3(side * 4, 0.42, 3), 0.33, 0.85, Color.ORANGE_RED, 0.12)
			drum(bay, Vector3(side * 4, 0.48, 3), 0.18, 0.15, Color.WHITE, 0.8)
			for j in 16:
				var stripe := box(
					bay, Vector3(j * 0.4 - 3, 0.135, side * 2.76), Vector3(0.21, 0.04, 0.51), GOLD
				)
				stripe.rotation.y = -0.45
		for j in 6:
			box(bay, Vector3(j - 2.5, 0.12, 0), Vector3(0.04, 0.03, 5), RUBBER)
		fuse(bay)


func build_dust(
	rig: Node3D, chips: CPUParticles3D, dust: Array[CPUParticles3D], spoil: Array[CPUParticles3D]
) -> void:
	var falloff := GradientTexture2D.new()
	falloff.fill = GradientTexture2D.FILL_RADIAL
	falloff.fill_from = Vector2(0.5, 0.5)
	falloff.fill_to = Vector2(1, 0.5)
	falloff.gradient = Gradient.new()
	falloff.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	var dust_mat := StandardMaterial3D.new()
	dust_mat.albedo_texture = falloff
	dust_mat.vertex_color_use_as_albedo = true
	dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dust_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	dust_mat.billboard_keep_scale = true
	var puff := QuadMesh.new()
	puff.material = dust_mat
	for side: float in [-1.0, 1.0]:
		var trail := CPUParticles3D.new()
		trail.emitting = false
		trail.mesh = puff
		trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		trail.amount = 24
		trail.lifetime = 0.62
		trail.initial_velocity_min = 0.45
		trail.initial_velocity_max = 1.6
		trail.direction = Vector3.UP
		trail.gravity = Vector3(0, -0.35, 0)
		trail.spread = 68
		trail.scale_amount_min = 0.7
		trail.scale_amount_max = 1.5
		trail.color_ramp = Gradient.new()
		trail.color_ramp.colors = PackedColorArray(
			[Color(0.67, 0.49, 0.33, 0.32), Color(0.64, 0.52, 0.43, 0)]
		)
		rig.add_child(trail)
		trail.position = Vector3(0.98 * side, 0.18, 1.05)
		dust.append(trail)
		var debris := CPUParticles3D.new()
		debris.mesh = chips.mesh
		debris.emitting = false
		debris.local_coords = false
		debris.amount = 44
		debris.lifetime = 0.63
		debris.direction = Vector3(side * 0.12, 0.62, 1).normalized()
		debris.spread = 14
		debris.initial_velocity_min = 3.5
		debris.initial_velocity_max = 5.4
		debris.angular_velocity_max = 480
		debris.scale_amount_min = 0.055
		debris.scale_amount_max = 0.17
		rig.add_child(debris)
		debris.position = Vector3(side * 1.32, 0.55, -1.25)
		spoil.append(debris)
	# The dust shader compiles when its first live particle is drawn, which froze
	# the first drive for 0.1 s. Draw one puff at load, hidden under the ground.
	var warmup := dust[0].duplicate() as CPUParticles3D
	warmup.one_shot = true
	warmup.finished.connect(warmup.queue_free)
	rig.add_child(warmup)
	warmup.position = Vector3.DOWN * 3
	warmup.emitting = true
	warmup.request_particles_process(0.3)
