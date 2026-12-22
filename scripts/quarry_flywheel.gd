extends Node3D
const Art = preload("res://scripts/quarry_art.gd")
const Ground = preload("res://scripts/quarry_ground.gd")
const HUB := Vector3(-8, -32, 8)
const BRASS := Color("bd7845")
const ICE := Color("4fffee")
var rotor := Node3D.new()
var light := OmniLight3D.new()
var lit: StandardMaterial3D
var awake := false
var opened := false
var momentum := 0.0
var charge := 0.0
var burst := 0.0
var beat := 0.0
var pressed := false


func build(art: Art) -> void:
	position = HUB
	add_child(rotor)
	add_child(light)
	light.position = Vector3.UP * 1.6
	light.light_color = ICE
	light.omni_range = 7
	lit = art.glow_material(ICE, 0.6)
	var wheel := Node3D.new()
	art.drum(wheel, Vector3.ZERO, 3.45, 0.13, Art.STEEL)
	art.drum(wheel, Vector3.UP * 0.12, 0.98, 0.21, BRASS)
	art.glow(art.drum(wheel, Vector3.UP * 0.23, 0.71, 0.04, ICE), lit)
	art.drum(wheel, Vector3.UP * 0.26, 0.53, 0.08, Art.STEEL)
	for i in 48:
		var angle := i * TAU / 48
		var axis := Vector3.RIGHT.rotated(Vector3.UP, angle)
		var tooth := art.box(
			wheel, axis * 3.24 + Vector3.UP * 0.12, Vector3(0.56, 0.16, 0.33), BRASS
		)
		tooth.rotation.y = angle
		if i % 4 == 0:
			var spoke := art.box(
				wheel, axis * 1.97 + Vector3.UP * 0.12, Vector3(2.12, 0.14, 0.36), Art.ALLOY
			)
			spoke.rotation.y = angle
			art.drum(wheel, axis * 2.78 + Vector3.UP * 0.19, 0.18, 0.13, Art.STEEL)
			var strip := art.box(
				wheel, axis * 1.86 + Vector3.UP * 0.2, Vector3(1.25, 0.04, 0.085), ICE
			)
			strip.rotation.y = angle
			art.glow(strip, lit)
	art.merge(wheel, rotor)
	visible = false


func chamber(ground: Ground) -> void:
	for x in range(-14, -2):
		for z in range(2, 14):
			var r := Vector2(x + 0.5 - HUB.x, z + 0.5 - HUB.z).length()
			if r < 5.65:
				for y in range(-64, -55 - roundi(3 * smoothstep(4.2, 5.65, r))):
					ground.carve(Vector3i(x, y, z))
	ground.rebuild()
	opened = true


func coupled(p: Vector3) -> bool:
	return not awake and p.y < -31.94 and p.distance_to(HUB) < 2.45


func tick(dt: float, rig: Node3D, ground: Ground, audio: Sfx, cutting: bool) -> bool:
	var p := rig.position
	if not opened and p.y < -19:
		chamber(ground)
	visible = opened and p.distance_to(HUB) < 10
	var shift := Input.is_key_pressed(KEY_SHIFT)
	if awake:
		burst = maxf(0, burst - dt)
		if cutting and burst <= 0:
			charge = minf(1, charge + dt / 5)
			if shift and not pressed and charge >= 1:
				burst = 1.2
				charge = 0
				audio.play("revive", "", 1.25)
		pressed = shift
		rotor.rotate_y(dt * 0.44)
		light.light_energy = 1.2
		return false
	var engaged := coupled(p) and cutting and not Input.is_key_pressed(KEY_W)
	momentum = move_toward(momentum, float(engaged), dt * (0.25 if engaged else 0.16))
	rotor.rotate_y(dt * momentum * momentum * 8)
	var proximity := 1 - smoothstep(1, 15, p.distance_to(HUB))
	beat = maxf(0, beat - dt)
	if beat <= 0 and proximity > 0 and p.y < -19:
		var local := rig.basis.inverse() * (HUB - p)
		var bus := "P1" if local.x < 0 else "P2"
		audio.play("ore", bus, 0.095 + momentum * 0.45, -15 + proximity * 8)
		beat = lerpf(1.7, 0.62, proximity) - momentum * 0.46
	lit.emission_energy_multiplier = 0.6 + momentum * 4 + maxf(0, 0.4 - beat)
	light.light_energy = 1.7 + momentum * 4
	if momentum >= 1:
		awake = true
		charge = 1
		audio.play("level")
		return true
	return false


func hint(rig: Node3D) -> String:
	var p := rig.position
	if awake:
		return ""
	if coupled(p):
		return "Hold F   •   Flywheel   %d%%" % roundi(momentum * 100)
	if p.y < -28 and p.distance_to(HUB) < 13:
		if p.y > -31.94:
			return "Metallic pulse   •   F   Dig to bedrock"
		var local := rig.basis.inverse() * (HUB - p)
		var turn := atan2(local.x, -local.z)
		if absf(turn) > 0.18:
			return "Metallic pulse   •   D   Right" if turn > 0 else "Metallic pulse   •   A   Left"
		return "Metallic pulse   •   W + F    Follow the sound"
	return ""
