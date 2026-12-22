extends Node3D

const SaveData = preload("res://scripts/quarry_save.gd")
const Ground = preload("res://scripts/quarry_ground.gd")
const Art = preload("res://scripts/quarry_art.gd")
const ORES: Array[String] = ["Iron", "Copper", "Silver", "Gold"]
const PRICES: Array[int] = [30, 60, 100, 200]
const COLORS: Array[Color] = [Color("978583"), Color("e17c43"), Color("d1eaff"), Color("ffc326")]
const FOOTPRINT: Array[Vector3] = [
	Vector3.ZERO, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK
]
const BORE_SPEED := 2.35
const CONTACT := 0.75
const START := Vector3(0, 0, 8)
const PANEL := Color(0.045, 0.055, 0.07, 0.88)
const YELLOW := Color("ffcf39")

var vein := preload("res://scripts/quarry_vein.gd").new()
var wheel := preload("res://scripts/quarry_flywheel.gd").new()
var ground := Ground.new()
var art := Art.new()
var body := Node3D.new()
var velocity := Vector3.ZERO
var yaw_speed := 0.0
var spring_offset := 0.0
var spring_velocity := 0.0
var camera_arm := Vector3.ZERO
var camera_yaw := 0.59
var can_save := true
var save_timer := 15.0
var save_path := "user://quarry.dat"
var rig := Node3D.new()
var camera := Camera3D.new()
var lamp := OmniLight3D.new()
var audio := Sfx.new()
var engine := AudioStreamPlayer.new()
var dust: Array[CPUParticles3D] = []
var motor := AudioStreamPlayer.new()
var hud := Control.new()
var deposits: Dictionary[MeshInstance3D,int] = {}
var exposed: Dictionary[MeshInstance3D,bool] = {}
var cargo: Array[int] = []
var cash := 20
var fuel := 100.0
var hull := 100.0
var capacity := 7
var speed := 0.0
var rise := 0.0
var cut_timer := 0.0
var scan := 0.0
var turbo := false
var catching := false
var strike_hold := false
var strike_seen := false
var signal_ore: MeshInstance3D
var notice := ""
var timeout := 0.0
var shop := -1
var pitch := 0.0
var cutting_exit := false
var tunneling := false
var bore_view := 0.0
var drilling := false
var deploy := 0.0
var ore_load := 0.0
var spin := 0.0
var bore_phase := 0.0
var orbit := 0.59
var elevation := 0.0
var spoil: Array[CPUParticles3D] = []
var bite := 0.0
var chips := CPUParticles3D.new()
var last_mark := Vector3.INF


func _ready() -> void:
	add_child(ground)
	vein.ground_map = ground
	add_child(vein)
	add_child(art)
	add_child(wheel)
	wheel.build(art)
	add_child(rig)
	rig.position = START
	rig.add_child(body)
	art.build_rig(body)
	rig.add_child(chips)
	chips.emitting = false
	chips.position = Vector3(0, 0.35, -1.7)
	chips.amount = 85
	chips.lifetime = 0.65
	chips.direction = Vector3.UP
	chips.spread = 70
	chips.initial_velocity_min = 2.5
	chips.initial_velocity_max = 6
	chips.angular_velocity_max = 360
	chips.scale_amount_min = 0.024
	chips.scale_amount_max = 0.14
	var clod := BoxMesh.new()
	clod.size = Vector3(1, 0.7, 0.8)
	var dirt := StandardMaterial3D.new()
	dirt.albedo_color = Color("734425")
	clod.material = dirt
	chips.mesh = clod
	add_child(camera)
	camera.fov = 61
	camera.near = 0.08
	rig.add_child(lamp)
	lamp.position = Vector3(0, 2, -1)
	lamp.light_color = Color("ffd49b")
	lamp.omni_range = 8
	add_child(audio)
	add_child(engine)
	engine.stream = audio.drill
	engine.volume_db = -38
	engine.pitch_scale = 0.39
	art.build_dust(rig, chips, dust, spoil)
	add_child(motor)
	motor.stream = audio.drill
	motor.volume_db = -12
	add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.draw.connect(draw_hud)
	restore_progress()
	if save_path.is_empty() or not FileAccess.file_exists(save_path) or not can_save:
		_seed_ore()
	follow(1.0)


func _spawn_ore(pos: Vector3, kind: int) -> void:
	var rock := SphereMesh.new()
	rock.radial_segments = 6
	rock.rings = 3
	var ore := art.part(self, rock, pos, COLORS[kind])
	ore.scale = Vector3(1.1, 0.42, 0.8)
	ore.rotation = pos
	ore.visible = false
	deposits[ore] = kind


func _seed_ore() -> void:
	# Give the player a choice while there is room left in the hold.
	for i in 3:
		_spawn_ore(Vector3(0, -1.5 - i * 1.5, 8), 1)
	for i in 4:
		_spawn_ore(Vector3(5.5 + i * 1.55, -4.45, 8), 3)
		_spawn_ore(Vector3(0, -11 - i * 1.8, 8), i % 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7482
	for i in 380:
		var pos := Vector3(
			rng.randf_range(-19, 19), -rng.randf_range(1, 30), rng.randf_range(-10, 19)
		)
		if pos.y > -18 and absf(pos.z - 8) < 5 and pos.x > -5 and pos.x < 14:
			continue
		_spawn_ore(pos, rng.randi_range(0, 3 if pos.y < -10 else 2))


func _scan() -> void:
	signal_ore = null
	scan = 10
	var best := -INF
	for ore in deposits:
		var distance := ore.position.distance_to(rig.position)
		if distance > 12:
			continue
		var score := PRICES[deposits[ore]] - distance * 4
		if score > best:
			best = score
			signal_ore = ore


func _guidance() -> String:
	if strike_hold:
		return "Gold vein   •   Release F to turn   •   Press F again to go deeper"
	if not is_instance_valid(signal_ore):
		return "No signal within 12 m"
	var delta := rig.basis.inverse() * (signal_ore.position - rig.position)
	var heading := atan2(delta.x, -delta.z)
	var label := "%s   %.1f m    " % [ORES[deposits[signal_ore]], delta.length()]
	if delta.y < -0.42 and (rig.position.y <= -2 or Vector2(delta.x, delta.z).length() < 2):
		return label + "F   Dig down"
	if delta.y >= 3.9:
		return label + "Above you   •   SPACE to lift"
	if absf(heading) > 0.16:
		var turn := "D   Turn right" if heading > 0 else "A   Turn left"
		return label + ("Release F   •   " if deploy > 0.4 else "") + turn
	return label + "W + F   Tunnel ahead" if rig.position.y <= -2 else label + "W   Drive ahead"


func drive_effects(dt: float, grounded: bool, boost: bool) -> void:
	var power := clampf(absf(speed) / 13.5 + absf(yaw_speed) * 0.12 + float(boost) * 0.9, 0, 1)
	if power > 0.01 and not engine.playing and DisplayServer.get_name() != "headless":
		engine.play()
	elif power <= 0.01 and engine.volume_db < -37:
		engine.stop()
	engine.pitch_scale = lerpf(engine.pitch_scale, 0.39 + power * 0.52, 1 - exp(-dt * 7))
	engine.volume_db = lerpf(engine.volume_db, -38 + power * 19, 1 - exp(-dt * 9))
	for trail in dust:
		trail.emitting = grounded and (power > 0.24 or boost or bite > 0.1)
		trail.position.z = signf(speed) * 1.05
	for debris in spoil:
		debris.emitting = tunneling and bite > 0.12
	art.move_belts(speed, yaw_speed, dt if grounded else 0.0)


func station() -> int:
	for i in 3:
		if (
			rig.position.y < 0.4
			and absf(rig.position.x - (i - 1) * 13) < 3.25
			and absf(rig.position.z + 17) < 3
		):
			return i
	return -1


func say(message: String) -> void:
	notice = message
	timeout = 2.5


func value() -> int:
	var total := vein.payout(vein.live)
	for kind in cargo:
		total += PRICES[kind]
	return total


func transact() -> void:
	match shop:
		0:
			if cash >= 300:
				cash -= 300
				capacity += 3
				say("Cargo rack installed")
			else:
				say("Need $300 for a cargo rack")
		1:
			cash += value()
			say("Sold load  +$%d" % value())
			if value() > 0:
				vein.settle(true)
			cargo.clear()
		2:
			if cash >= 20:
				cash -= 20
				fuel = 100
				hull = 100
				say("Refueled and repaired")
			else:
				say("Need $20 for service")
	shop = -1
	audio.play("coin")
	save_progress()


func recover() -> void:
	catching = false
	vein.settle(false)
	rig.position = Vector3(0, 0, -15)
	velocity = Vector3.ZERO
	yaw_speed = 0
	deploy = 0
	rig.rotation = Vector3.ZERO
	speed = 0
	rise = 0
	cargo.clear()
	fuel = 100
	hull = 100
	say("Recovered at surface  /  cargo lost")


func _unhandled_input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		orbit -= motion.relative.x * 0.006
		elevation = clampf(elevation + motion.relative.y * 0.018, -1.1, 7.0)


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not key or not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_F2:
			get_tree().change_scene_to_file("res://main.tscn")
		KEY_ESCAPE:
			shop = -1
		KEY_E:
			if shop >= 0:
				transact()
			else:
				shop = station()
				if shop >= 0:
					velocity = Vector3.ZERO
					speed = 0
					yaw_speed = 0
		KEY_2:
			if shop == 0 and not turbo:
				if cash >= 800:
					cash -= 800
					turbo = true
					audio.play("level")
					say("Turbo auger installed   •   40% faster drilling")
					save_progress()
				else:
					say("Need $800 for the turbo auger")
				shop = -1
		KEY_Q:
			if shop < 0 and vein.nearby(rig):
				vein.take(audio)
		KEY_3:
			if shop == 0 and not vein.shield:
				if cash >= 1400:
					cash -= 1400
					vein.shield = true
					audio.play("level")
					say("Crystal shielding installed")
					save_progress()
				else:
					say("Need $1400 for shielding")
				shop = -1
		KEY_R:
			_scan()
			audio.play("blip")
		KEY_T:
			if shop < 0:
				recover()


func _physics_process(dt: float) -> void:
	timeout -= dt
	scan -= dt
	save_timer -= dt
	if save_timer <= 0:
		save_progress()
	hud.queue_redraw()
	if shop >= 0:
		chips.emitting = false
		motor.stop()
		engine.stop()
		engine.volume_db = -38
		for trail in dust:
			trail.emitting = false
		for debris in spoil:
			debris.emitting = false
		return
	var gas := float(Input.is_key_pressed(KEY_W)) - float(Input.is_key_pressed(KEY_S))
	var turn := float(Input.is_key_pressed(KEY_A)) - float(Input.is_key_pressed(KEY_D))
	var boost := Input.is_key_pressed(KEY_SPACE)
	var brake := Input.is_key_pressed(KEY_CTRL)
	var p := rig.position
	var support := floor_below(p)
	var grounded := p.y <= support + 0.05
	var load_ratio := float(cargo.size()) / capacity
	var grip := 1.0 if grounded else 0.52
	var drilling_key := Input.is_key_pressed(KEY_F)
	if catching:
		if boost or (grounded and not drilling_key):
			catching = false
		else:
			drilling_key = false
	if not drilling_key:
		strike_hold = false
	if strike_hold:
		scan = 10
		drilling_key = false
	var upward := drilling_key and boost and roof_above(p) < INF
	tunneling = drilling_key and not boost and gas > 0 and p.y <= -2
	var allowed := p.z >= -11 and absf(p.x) <= 20 and p.z <= 20
	drilling = (
		allowed
		and (
			upward
			or (
				drilling_key
				and not boost
				and (tunneling or p.y > -31.99 or wheel.coupled(p))
				and p.y <= support + 0.62
			)
		)
	)
	tunneling = tunneling and drilling
	var downward := drilling and not upward and not tunneling
	if wheel.tick(dt, rig, ground, audio, tunneling or (downward and deploy >= CONTACT)):
		say("Flywheel online   •   Tap Shift while drilling to surge")
		save_progress()
	var surge := 2.25 if wheel.burst > 0 else 1.0
	# A shallow roof may open in a single cut. Finish bringing the camera
	# into the shaft before lifting the rig through that opening.
	var centering := cutting_exit and boost and Vector2(camera_arm.x, camera_arm.z).length() > 2.1
	cutting_exit = (upward and drilling) or centering
	if downward:
		turn = 0
		yaw_speed = 0
	var steering := turn * lerpf(2.48, 1.54, clampf(absf(speed) / 12, 0, 1))
	yaw_speed = move_toward(yaw_speed, steering, dt * (17 if turn == 0 else 12))
	rig.rotate_y(yaw_speed * dt)
	var forward := -rig.basis.z
	animate_bore(dt, downward)
	# Keep the bore centred even when F is pressed while driving at full speed.
	if downward:
		velocity = Vector3.ZERO
		speed = 0
	bite = move_toward(bite, 0, dt * 5.0) if tunneling else 0.0
	var top_speed := 13.5 if Input.is_key_pressed(KEY_SHIFT) else 9.5
	if gas < 0:
		top_speed = 6.0
	if drilling:
		top_speed = (
			2.55 * (1.4 if turbo else 1.0) * (1 - 0.32 * bite) * (1 - smoothstep(0.0, 0.35, deploy))
			if tunneling
			else 0.0
		)
	if tunneling:
		top_speed *= surge
	var desired := 0.0 if brake else gas * top_speed
	var accel := 22.0 - load_ratio * 3
	if brake or desired * speed < 0:
		accel = 42.0
	elif gas == 0:
		accel = 24.0
	var previous := speed
	speed = move_toward(speed, desired, accel * dt * (0.7 + 0.3 * grip))
	var lateral := velocity.slide(forward)
	velocity = forward * speed + lateral * exp(-dt * grip * 13)
	cut_timer -= dt
	# Lead the tracks by a fraction of a cell. Cutting on distance keeps the
	# machine moving through each layer without landing between cuts.
	if downward:
		cut_timer = 0
		if deploy >= CONTACT and p.y - support < 0.08 and support > -32:
			ground.cut(Vector3(p.x, support - 0.5, p.z) + forward * 0.4)
			collect()
	elif tunneling:
		if deploy < 0.35 and ground.cut_tunnel(Vector3(p.x, support, p.z), forward):
			collect()
			if bite < 0.25:
				bite = 1
				spring_velocity -= 0.65
				audio.play("break", "", 0.88, -13)
		chips.position = Vector3(0, 0.82, -2.22)
		chips.emitting = deploy < 0.35 and ground.blocked(p + forward * 2.65 + Vector3.UP * 0.82)
	elif upward and drilling and cut_timer <= 0:
		cut_timer = 0.15
		ground.cut(p + forward * 0.25)
		collect()
	if (
		not downward
		and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
		and (absf(speed) > 0.2 or drilling or turn != 0)
	):
		orbit = lerp_angle(orbit, 0, 1 - exp(-dt * 4.0))
		elevation = lerpf(elevation, 0, 1 - exp(-dt * 4.0))
	if motor.stream and drilling != motor.playing:
		if drilling:
			motor.play()
		else:
			motor.stop()
	# Resolve axes independently so a glancing hit slides along the wall.
	for axis: int in [Vector3.AXIS_X, Vector3.AXIS_Z]:
		var next := p
		next[axis] += velocity[axis] * dt
		if clear_at(next):
			p = next
		else:
			velocity[axis] = 0
	speed = velocity.dot(forward)
	var floor_y := floor_below(p)
	var roof := minf(2.4, roof_above(p) - 2.45)
	if downward and p.y - floor_y > 1.25:
		catching = true
		audio.play("break", "", 0.65)
		timeout = 0
		scan = 0
	if cutting_exit and Vector2(camera_arm.x, camera_arm.z).length() > 2.1:
		rise = 0
	elif boost:
		rise = move_toward(rise, 10.0 - load_ratio * 2.4, dt * 36)
	elif catching:
		rise = move_toward(rise, -3.8, dt * 36)
	elif downward:
		var feed := BORE_SPEED * (1.4 if turbo else 1.0) * smoothstep(CONTACT, 1.0, deploy)
		feed *= 1.0 + 0.055 * sin(bore_phase * 0.25) - ore_load * 0.38
		rise = move_toward(rise, -feed * surge, dt * (15.0 if surge > 1 else 5.4))
	else:
		rise = maxf(-17, rise - dt * (37 if rise > 0 else 22))
	p.y += rise * dt
	if p.y > roof:
		p.y = roof
		rise = 0
	if p.y <= floor_y:
		if rise < -12:
			hull -= 20
			audio.play("clank")
		if rise < -1.5 and deploy < 0.1:
			spring_velocity += maxf(-9, rise) * 0.32
		p.y = floor_y
		rise = 0
	rig.position = p
	if not exposed.is_empty():
		_pickup()
	# The visible hull rides on a damped spring, independent of collision and aim.
	spring_velocity += (-180 * spring_offset - 19 * spring_velocity) * dt
	spring_offset += spring_velocity * dt
	# The rotary head folds down independently, keeping both tracks planted.
	var tilt := smoothstep(0, 1, deploy)
	var rumble := sin(bore_phase) * 0.012 * tilt
	body.position.y = spring_offset + rumble
	var lean := clampf((speed - previous) * 0.16, -0.085, 0.085)
	body.rotation.x = lerpf(body.rotation.x, lerpf(lean, -0.07, tilt), 1 - exp(-dt * 12))
	var cut_center := p + forward * 0.4
	ground.mat.set_shader_parameter("bore", Vector4(cut_center.x, p.y, cut_center.z, tilt))
	body.rotation.z = lerpf(
		body.rotation.z, clampf(yaw_speed * speed * 0.006, -0.095, 0.095), 1 - exp(-dt * 8)
	)
	if grounded and absf(p.y) < 0.12 and p.distance_squared_to(last_mark) > 0.048:
		ground.imprint(rig.transform)
		last_mark = p
	fuel -= dt * (absf(speed) * 0.075 + float(drilling) * 2.0 + float(boost) * 2.5)
	hull -= vein.update(dt, body, ground, audio)
	if fuel <= 0 or hull <= 0:
		recover()
	drive_effects(dt, grounded, boost or (catching and not grounded))
	for rotor in art.rotors:
		rotor.rotate_y(dt * (34 if boost or (catching and not grounded) else 4))
	art.bit.rotate_object_local(Vector3.UP, dt * spin)
	follow(dt)


func animate_bore(dt: float, downward: bool) -> void:
	var previous := deploy
	deploy = move_toward(deploy, float(downward), dt / (0.38 if downward else 0.28))
	var tilt := smoothstep(0, 1, deploy)
	art.set_boom(tilt)
	if previous < CONTACT and deploy >= CONTACT:
		spring_velocity -= 1.1
		audio.play("break", "", 0.78, -7)
	bore_phase = fmod(bore_phase + dt * 24.0, TAU * 4)
	ore_load = move_toward(ore_load, 0, dt * 6)
	var engaged := drilling and (not downward or deploy >= CONTACT)
	chips.emitting = engaged
	chips.position = Vector3(0, 0.24, -1.7 - 0.4 * tilt)
	chips.initial_velocity_max = 6 + tilt * 2
	chips.spread = 70 - tilt * 26
	lamp.position = Vector3(0, 2 + tilt * 0.8, -1 - tilt * 0.6)
	var rpm := 0.0
	if drilling:
		rpm = lerpf(26, 19, tilt) - 4 * ore_load if engaged else 32.0
	spin = move_toward(spin, rpm, dt * 100)
	motor.pitch_scale = 0.62 - 0.18 * bite + spin * 0.018 + 0.018 * sin(bore_phase)

	if wheel.burst > 0:
		motor.pitch_scale *= 1.4
		chips.initial_velocity_max = 11


func floor_below(p: Vector3) -> float:
	var level := -INF
	for dir in FOOTPRINT:
		level = maxf(level, ground.height(p + dir * 1.15))
	return level


func roof_above(p: Vector3) -> float:
	var level := INF
	for dir in FOOTPRINT:
		level = minf(level, ground.ceiling(p + dir * 1.15))
	return level


func clear_at(p: Vector3) -> bool:
	if absf(p.x) > 21 or p.z < -18.3 or p.z > 21:
		return false
	if p.z < -16.7:
		for i in 3:
			var distance := absf(p.x - (i - 1) * 13)
			if distance > 2.5 and distance < 5.0:
				return false
	for dir in FOOTPRINT:
		var probe := p + dir * 1.15
		for h: float in [0.1, 0.55, 1.0, 1.45, 1.9, 2.15]:
			if ground.blocked(probe + Vector3.UP * h):
				return false
	return true


func collect() -> void:
	# A new cut can uncover ore at the far end of the brush as well as
	# directly beneath the tracks. Only exposed deposits need pickup checks.
	for ore in deposits:
		if not ore.visible and not ground.blocked(ore.position):
			ore.visible = true
			exposed[ore] = true
	_pickup()
	for ore in exposed:
		var level := ground.height(ore.position)
		if ore.position.y <= level + 0.2:
			continue
		if cargo.size() < capacity:
			ore.position.y = level + 0.15
			continue
		# Leave uncollected ore in the nearest wall as the face passes it.
		var away := ore.position - rig.position
		away.y = 0
		if away.is_zero_approx():
			away = rig.basis.x
		var step := away.normalized() * 0.2
		var probe := ore.position
		for i in 17:
			if ground.blocked(probe + step):
				ore.position = probe
				break
			probe += step
		if probe != ore.position:
			ore.position.y = level + 0.15


func _pickup() -> void:
	if cargo.size() >= capacity:
		return
	for ore: MeshInstance3D in exposed.keys():
		var delta := ore.position - rig.position
		# Collect across the full height of a tunnel as the cutter clears its face.
		if tunneling and delta.y >= 0 and delta.y <= 4.0:
			delta.y = 0
		if delta.length_squared() > 2.35 * 2.35:
			continue
		var kind := deposits[ore]
		cargo.append(kind)
		ore_load = 1.0
		exposed.erase(ore)
		deposits.erase(ore)
		ore.queue_free()
		var first_strike := (
			not strike_seen
			and cargo.count(1) == 3
			and deploy >= CONTACT
			and ore.position.is_equal_approx(Vector3(0, -4.5, 8))
		)
		if signal_ore == ore or first_strike:
			_scan()
		if first_strike and is_instance_valid(signal_ore) and deposits[signal_ore] == 3:
			# This cut has already opened the layer at -4.5. Settle on it,
			# then require a fresh press before drilling through the vein.
			strike_hold = true
			strike_seen = true
			audio.play("level")
		audio.play("ore")
		say("+1 %s    $%d" % [ORES[kind], PRICES[kind]])
		if cargo.size() >= capacity:
			break


func follow(dt: float) -> void:
	var depth := absf(minf(0, rig.position.y))
	lamp.light_energy = 0.17 + minf(3.2, depth)
	var blend := 1 - exp(-dt * 9)
	bore_view = move_toward(bore_view, float(deploy >= CONTACT), dt * 1.28)
	var yaw := rig.rotation.y + orbit
	camera_yaw = lerp_angle(camera_yaw, yaw, blend)
	var back := Vector3.BACK.rotated(Vector3.UP, camera_yaw)
	var target := rig.position + Vector3.UP * 1.45
	var corridor := ground.ceiling(target) < INF
	# Look down before crossing the rim. The chase arm needs time to clear
	# the wall when falling back down an open shaft at terminal velocity.
	var predicted_depth := depth
	if rise < 0 and floor_below(rig.position) < -1:
		predicted_depth = maxf(depth, -rig.position.y - rise * 0.32 + 1.08)
	var desired_pitch := maxf(smoothstep(0, 3.6, predicted_depth), smoothstep(0, 1, bore_view))
	if (
		corridor
		or tunneling
		or catching
		or (
			vein.gallery
			and depth > 6
			and ground.ceiling(target + back * 3.2) < INF
			and not ground.blocked(target + back * 3.2)
		)
	):
		desired_pitch = lerpf(0.30, 0.9, bore_view)
	if catching:
		desired_pitch = maxf(
			desired_pitch, smoothstep(1.5, 4.5, rig.position.y - floor_below(rig.position))
		)
	if cutting_exit:
		desired_pitch = 1.0
	pitch = move_toward(pitch, desired_pitch, dt * (3.5 if rise < -4 else 1.55))
	# Enter the shaft gradually, settling just above the fan housings.
	var zoom := smoothstep(0.5, 6.0, depth)
	var arm_height := lerpf(5.9, 4.45, zoom)
	var offset := (
		back * lerpf(6.25, 1.72, pitch) + Vector3.UP * lerpf(2.12 + elevation, arm_height, pitch)
	)
	if cutting_exit:
		offset = back * 1.45 + Vector3.UP * arm_height
	if corridor or cutting_exit:
		offset.y = minf(offset.y, ground.ceiling(target) - target.y - 0.38)
	camera_arm = camera_arm.lerp(offset, blend)
	var arm := camera_arm
	for i in range(1, 33):
		var sample := target + arm * i / 32.0
		if (corridor or cutting_exit) and sample.y > target.y:
			var base := Vector3(sample.x, target.y, sample.z)
			if not ground.blocked(base):
				var clearance := ground.ceiling(base) - target.y - 0.22
				arm.y = minf(arm.y, clearance * 32.0 / i)
				sample = target + arm * i / 32.0
		if (
			ground.blocked(sample)
			or absf(sample.x) > 23
			or absf(sample.z) > 23
			or (sample.z < -17 and sample.y < 4.8)
		):
			arm *= maxf(0.01, (i - 1) / 32.0)
			break
	if arm.length() < 2.6 and not cutting_exit and not catching:
		var clearance := ground.ceiling(target) - target.y - 0.35
		arm = back * 0.36 + Vector3.UP * minf(5.5, clearance)
	if corridor or cutting_exit:
		# Keep the arm under the old roof while the new shaft opens.
		camera_arm.y = minf(camera_arm.y, arm.y)
	camera.position = target + arm
	var look_ahead := smoothstep(1.5, 6.25, arm.dot(back))
	var focus := target - back * look_ahead * 3.2
	focus -= back * 0.24 * pitch
	camera.look_at(focus, Vector3.UP)
	camera.fov = lerpf(camera.fov, 61 + absf(speed) * 0.54, blend)


func caption(x: float, y: float, label: String, px := 16, color := Color.WHITE) -> void:
	hud.draw_string(
		ThemeDB.fallback_font, Vector2(x, y), label, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color
	)


func draw_hud() -> void:
	var w := hud.size.x
	var h := hud.size.y
	var cx := w / 2
	var cy := h / 2
	hud.draw_rect(Rect2(22, 22, 252, 91), PANEL)
	caption(38, 47, "FUEL                       %3d / 100" % ceili(fuel))
	hud.draw_rect(Rect2(38, 56, fuel * 2.2, 9), YELLOW)
	for i in range(1, 10):
		hud.draw_rect(Rect2(38 + i * 22, 56, 2, 9), PANEL)
	caption(38, 88, "HULL                      %3d / 100" % ceili(hull))
	hud.draw_rect(Rect2(38, 97, hull * 2.2, 4), Color.WHITE)
	hud.draw_rect(Rect2(w - 246, 22, 224, 91), PANEL)
	caption(w - 230, 56, "$%d" % cash, 28, Color("99f5bb"))
	caption(w - 230, 82, "CARGO   %d / %d     •     $%d" % [cargo.size(), capacity, value()])
	hud.draw_rect(Rect2(w - 230, 95, 192.0 * cargo.size() / capacity, 6), YELLOW)
	hud.draw_rect(Rect2(cx - 62, 22, 124, 35), PANEL)
	caption(cx - 49, 46, "↓  %05.1f m" % absf(minf(0, rig.position.y)), 17)
	if scan > 0 and cargo.size() < capacity and shop < 0:
		var hint := _guidance()
		var span := ThemeDB.fallback_font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		hud.draw_rect(Rect2(cx - span / 2 - 16, 60, span + 32, 33), PANEL)
		caption(cx - span / 2, 82, hint, 16, YELLOW)
		if is_instance_valid(signal_ore) and not camera.is_position_behind(signal_ore.position):
			var point := camera.unproject_position(signal_ore.position)
			point = point.clamp(Vector2(28, 164), Vector2(w - 28, h - 86))
			hud.draw_arc(point, 13, 0, TAU, 32, Color.BLACK, 5, true)
			hud.draw_arc(point, 13, 0, TAU, 32, YELLOW, 3, true)
			hud.draw_circle(point, 4, YELLOW)
	if shop < 0:
		vein.draw(hud, rig, camera, hull, scan <= 0 or cargo.size() >= capacity)
	var prompt := ""
	if wheel.awake and shop < 0:
		hud.draw_rect(Rect2(w - 246, 121, 224, 42), PANEL)
		caption(
			w - 230,
			146,
			(
				"SHIFT   Surge ready"
				if wheel.charge >= 1
				else "Surge   %d%%" % roundi(wheel.charge * 100)
			),
			16,
			wheel.ICE
		)
		hud.draw_rect(Rect2(w - 230, 152, 192 * wheel.charge, 3), wheel.ICE)
	if catching and vein.nearby(rig):
		prompt = "Release F   •   Q  Take crystal   •   Drains hull"
	elif catching:
		prompt = "Fans engaged   •   Release F to drive"
	elif wheel.hint(rig) != "" and vein.live == 0:
		prompt = wheel.hint(rig)
	elif timeout > 0 and not notice.begins_with("+1"):
		prompt = notice
	elif station() >= 0:
		prompt = "[E]   " + Art.SIGNS[station()]
	elif (
		vein.route >= 0
		and (scan <= 0 or cargo.size() >= capacity or vein.nearby(rig))
		and (vein.live > 0 or cargo.size() < capacity or rig.position.y < -1)
	):
		prompt = vein.guide(rig)
	elif timeout > 0:
		prompt = notice
	elif scan > 0 and cargo.size() < capacity:
		prompt = ""
	elif cargo.size() >= capacity and rig.position.y > -1:
		var depot := rig.basis.inverse() * (Vector3(0, 0, -17) - rig.position)
		var angle := atan2(depot.x, -depot.z)
		var way := (
			"W   Drive ahead"
			if absf(angle) < 0.16
			else ("D   Turn right" if angle > 0 else "A   Turn left")
		)
		prompt = "Weigh station   %.0f m   •   " % depot.length() + way
	elif ground.ceiling(rig.position) < INF:
		prompt = "W + F   Bore ahead     •     SPACE + F   Cut exit"
	elif deploy > 0.1 and rig.position.y < -2:
		prompt = "W + F   Bore ahead     •     SPACE   Lift"
	elif cargo.size() >= capacity:
		prompt = "Hold full  •  Return to weigh station"
	elif rig.position.y < -1:
		prompt = "SPACE    Lift to surface"
	elif rig.position.z < -11 or absf(rig.position.x) > 20 or rig.position.z > 20:
		prompt = "Move into the yard to drill"
	if prompt != "":
		var width := (
			ThemeDB.fallback_font.get_string_size(prompt, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		)
		hud.draw_rect(Rect2(cx - width / 2 - 16, 98, width + 32, 40), PANEL)
		caption(cx - width / 2, 124, prompt, 18, YELLOW)
	hud.draw_rect(Rect2(cx - 363, h - 59, 726, 39), PANEL)
	hud.draw_rect(Rect2(22, 124, 252, 38), PANEL)
	caption(
		38,
		150,
		(
			"%02d km/h    %s"
			% [
				roundi(Vector2(speed, rise).length() * 3.6),
				"BRAKE" if Input.is_key_pressed(KEY_CTRL) else "Shift Fast   Ctrl Brake"
			]
		),
		14
	)
	caption(
		cx - 347,
		h - 34,
		(
			"W S   Drive      A D   Steer      F   Drill      SPACE   Lift"
			+ "      R   Scan      T   Recover      F2   Co-op"
		),
		15
	)
	if shop >= 0:
		hud.draw_rect(Rect2(cx - 205, cy - 135, 410, 270), PANEL)
		caption(cx - 180, cy - 92, Art.SIGNS[shop], 25, YELLOW)
		if shop == 1:
			for i in 4:
				caption(
					cx - 180,
					cy - 62 + i * 19,
					"%s     × %d     $%d" % [ORES[i], cargo.count(i), cargo.count(i) * PRICES[i]],
					16,
					COLORS[i]
				)
			if vein.live > 0:
				caption(
					cx - 180,
					cy + 16,
					"Live crystals   × %d   $%d" % [vein.live, vein.payout(vein.live)],
					16,
					vein.Gem.CYAN
				)
		else:
			caption(
				cx - 180,
				cy - 50,
				"Add three cargo slots" if shop == 0 else "Full tank and hull repair",
				19
			)
		if shop == 0:
			caption(
				cx - 180,
				cy - 17,
				"Turbo auger installed" if turbo else "[2]   Turbo auger   +40% speed   $800",
				17,
				YELLOW
			)
			caption(
				cx - 180,
				cy + 14,
				(
					"Crystal shielding installed"
					if vein.shield
					else "[3]   Shield   −15% hull drain   $1400"
				),
				17,
				vein.Gem.CYAN
			)
		hud.draw_rect(Rect2(cx - 180, cy + 41, 360, 44), YELLOW)
		var action: String = [
			"Install rack   $300", "Sell load   $%d" % value(), "Service rig   $20"
		][shop]
		caption(cx - 164, cy + 70, "[E]   " + action, 19, Color.BLACK)
		caption(cx - 180, cy + 114, "ESC    Leave")


func _exit_tree() -> void:
	engine.stop()
	motor.stop()
	save_progress()


func save_progress() -> void:
	save_timer = 15
	if save_path.is_empty() or not can_save:
		return
	var rocks: Dictionary[Vector3,int] = {}
	for ore in deposits:
		rocks[ore.position] = deposits[ore]
	var snapshot := {
		"version": 1,
		"shield": vein.shield,
		"returning": vein.returning,
		"awake": wheel.awake,
		"opened": wheel.opened,
		"charge": wheel.charge,
		"gallery": vein.gallery,
		"catching": catching,
		"vein": Vector3i(vein.route, vein.tier, vein.live),
		"position": rig.position,
		"yaw": rig.rotation.y,
		"cargo": cargo,
		"capacity": capacity,
		"turbo": turbo,
		"strike_seen": strike_seen,
		"cash": cash,
		"fuel": fuel,
		"hull": hull,
		"air": ground.air.keys(),
		"rocks": rocks,
	}
	if not SaveData.write(save_path, snapshot):
		say("Could not save quarry")


func restore_progress() -> void:
	if save_path.is_empty() or not FileAccess.file_exists(save_path):
		return
	# Never overwrite a damaged or newer save with the fallback starting state.
	can_save = false
	say("Could not load quarry. Saving disabled.")
	var file := FileAccess.open_compressed(save_path, FileAccess.READ)
	if not file:
		return
	var data: Variant = file.get_var()
	if not data is Dictionary:
		return
	var saved: Dictionary = data
	if not SaveData.valid(saved, ORES.size()):
		return
	var held: Array = saved.cargo
	var rocks: Dictionary = saved.rocks
	vein.gallery = saved.get("gallery", false) == true
	catching = saved.get("catching", false) == true
	if not vein.restore(saved.get("vein", Vector3i(-1, 0, 0))):
		return
	wheel.opened = saved.get("opened", false) == true
	wheel.awake = saved.get("awake", false) == true
	if saved.get("charge") is float:
		var stored_charge: float = saved.charge
		wheel.charge = clampf(stored_charge, 0, 1)
	vein.returning = vein.live > 0 and saved.get("returning", false) == true
	vein.shield = saved.get("shield", false) == true
	turbo = saved.get("turbo", false) == true
	strike_seen = saved.get("strike_seen", false) == true
	for pos: Vector3 in rocks:
		var kind: int = rocks[pos]
		_spawn_ore(pos, kind)
	for cell: Vector3i in saved.air:
		ground.carve(cell)
	ground.rebuild()
	for ore in deposits:
		ore.visible = not ground.blocked(ore.position)
		if ore.visible:
			exposed[ore] = true
	rig.position = saved.position
	rig.rotation.y = saved.yaw
	camera_yaw = rig.rotation.y
	orbit = 0
	cargo.assign(held)
	capacity = saved.capacity
	cash = saved.cash
	fuel = saved.fuel
	hull = saved.hull
	can_save = true
	if strike_seen and cargo.count(1) == 3 and cargo.size() < capacity:
		_scan()
	say("Quarry restored")
