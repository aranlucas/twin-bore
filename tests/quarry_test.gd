extends SceneTree
## Drive a loaded rig out of a shaft and sell the load at the north pad.
const Quarry = preload("res://scripts/quarry.gd")


func _initialize() -> void:
	call_deferred("run")


func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func run() -> void:
	var game := Quarry.new()
	game.save_path = ""
	game.strike_seen = true
	root.add_child(game)
	await physics_frame
	game.audio.streams.clear()
	game.motor.stream = null
	key(KEY_F, true)
	var start := game.rig.position
	for i in 270:
		var previous := game.rig.position.y
		await physics_frame
		if i == 14:
			assert(game.rig.position.y == 0 and game.ground.air.is_empty())
		if i >= 55:
			# The cutter must not stop and drop again at each half-metre cell.
			var feed := (previous - game.rig.position.y) * 60.0
			assert(feed > Quarry.BORE_SPEED * 0.5 and feed < Quarry.BORE_SPEED * 1.1)
			assert(absf(game.body.rotation.x) < 0.15)
			assert(game.art.mount.rotation.x < -2.5)
			assert(game.rig.position.x == start.x and game.rig.position.z == start.z)
	assert(game.camera.position.y > game.rig.position.y + 4)
	assert(not game.ground.blocked(game.camera.position))
	key(KEY_F, false)
	assert(game.rig.position.y < -6)
	assert(game.cargo.size() == 3 and game.value() == 180)
	var amount := game.value()
	key(KEY_SPACE, true)
	for i in 120:
		await physics_frame
	assert(game.rig.position.y > 0)
	assert(is_equal_approx(game.art.mount.rotation.x, -PI / 2))
	key(KEY_W, true)
	for i in 50:
		await physics_frame
	key(KEY_SPACE, false)
	for i in 140:
		await physics_frame
	key(KEY_W, false)
	assert(game.station() == 1)
	key(KEY_E, true)
	key(KEY_E, false)
	await physics_frame
	assert(game.shop == 1)
	key(KEY_E, true)
	key(KEY_E, false)
	await physics_frame
	assert(game.cash == 20 + amount and game.cargo.is_empty())
	assert(game.ground.height(Quarry.START) < -6)
	game.queue_free()
	await process_frame
	print("Quarry drill, lift, drive and sale passed")
	await tunnel_test()
	await handling_test()
	await crystal_test()
	await angled_cut_test()
	for duration: int in [160, 185, 210, 225, 360]:
		await gold_test(duration)
	quit()


func tunnel_test() -> void:
	var path := "user://quarry_test_%s.dat" % Time.get_ticks_usec()
	var game := Quarry.new()
	game.save_path = path
	game.strike_seen = true
	root.add_child(game)
	game.audio.streams.clear()
	game.motor.stream = null
	key(KEY_F, true)
	for i in 265:
		await physics_frame
	key(KEY_W, true)
	for i in 240:
		await physics_frame
	key(KEY_W, false)
	key(KEY_F, false)
	for i in 24:
		await physics_frame
	var pos := game.rig.position
	assert(pos.z < 1 and pos.y < -6)
	assert(game.ground.ceiling(pos) < 0)
	assert(game.ground.height(Vector3(pos.x, 1, pos.z)) == 0)
	var amount := game.value()
	var remaining := game.deposits.size()
	game.turbo = true
	game.cash = 725
	game.capacity = 10
	game.queue_free()
	await process_frame
	await process_frame
	assert(FileAccess.file_exists(path))
	var loaded := Quarry.new()
	loaded.save_path = path
	root.add_child(loaded)
	loaded.audio.streams.clear()
	loaded.motor.stream = null
	assert(loaded.rig.position.is_equal_approx(pos))
	assert(loaded.cash == 725 and loaded.capacity == 10 and loaded.turbo)
	assert(loaded.value() == amount and loaded.deposits.size() == remaining)
	assert(loaded.ground.ceiling(pos) < 0)
	key(KEY_SPACE, true)
	for i in 60:
		await physics_frame
	assert(loaded.rig.position.y < loaded.ground.ceiling(pos) - 2.2)
	key(KEY_F, true)
	for i in 140:
		var arm := loaded.camera.position - loaded.rig.position
		await physics_frame
		assert(arm.distance_to(loaded.camera.position - loaded.rig.position) < 0.65)
	key(KEY_F, false)
	key(KEY_SPACE, false)
	assert(loaded.rig.position.y > 0)
	for i in 84:
		var arm := loaded.camera.position - loaded.rig.position
		await physics_frame
		assert(arm.distance_to(loaded.camera.position - loaded.rig.position) < 0.65)
		assert(not loaded.ground.blocked(loaded.camera.position))
	assert(loaded.rig.position.y < -5)
	loaded.save_path = ""
	loaded.queue_free()
	DirAccess.remove_absolute(path)
	await process_frame
	print("Tunnel, solo save, ceiling collision and upward drilling passed")


func handling_test() -> void:
	var game := Quarry.new()
	game.save_path = ""
	game.strike_seen = true
	root.add_child(game)
	key(KEY_W, true)
	for i in 10:
		await physics_frame
	assert(game.speed > 0 and game.speed < 6)
	key(KEY_SHIFT, true)
	for i in 45:
		await physics_frame
	assert(game.speed > 12)
	key(KEY_CTRL, true)
	for i in 24:
		await physics_frame
	assert(absf(game.speed) < 0.01)
	key(KEY_W, false)
	key(KEY_SHIFT, false)
	key(KEY_CTRL, false)
	key(KEY_A, true)
	for i in 16:
		await physics_frame
	key(KEY_A, false)
	assert(game.rig.rotation.y > 0.2)
	key(KEY_S, true)
	for i in 26:
		await physics_frame
	key(KEY_S, false)
	assert(game.speed < -4)
	game.queue_free()
	await process_frame
	print("Acceleration, fast drive, braking, pivot and reverse passed")


func angled_cut_test() -> void:
	var game := Quarry.new()
	game.save_path = ""
	game.strike_seen = true
	root.add_child(game)
	game.audio.streams.clear()
	game.motor.stream = null
	game.rig.rotation.y = PI / 4
	key(KEY_F, true)
	for i in 235:
		await physics_frame
	var start := game.rig.position
	key(KEY_W, true)
	for i in 165:
		await physics_frame
		assert(not game.ground.blocked(game.camera.position))
	var diagonal := game.rig.position
	assert(diagonal.x < start.x - 3 and diagonal.z < start.z - 3)
	assert(absf(diagonal.y - start.y) < 0.7)
	key(KEY_D, true)
	for i in 26:
		await physics_frame
	key(KEY_D, false)
	for i in 78:
		await physics_frame
		if game.bite > 0.55 and i > 45:
			break
	assert(game.rig.position.z < diagonal.z - 1.2)
	var before := game.ground.air.size()
	key(KEY_F, false)
	for i in 20:
		await physics_frame
	assert(game.ground.air.size() == before and not game.drilling)
	assert(game.spin == 0 and game.bite == 0)
	key(KEY_F, true)
	for i in 60:
		await physics_frame
	assert(game.ground.air.size() > before)
	key(KEY_F, false)
	key(KEY_W, false)
	game.queue_free()
	await process_frame
	print("Diagonal tunnel, steering, interrupted cut and restart passed")


func gold_test(duration: int) -> void:
	var game := Quarry.new()
	game.save_path = ""
	game.strike_seen = duration < 360
	root.add_child(game)
	game.audio.streams.clear()
	game.motor.stream = null
	key(KEY_F, true)
	for i in duration:
		await physics_frame
	if duration < 360:
		key(KEY_R, true)
		key(KEY_R, false)
		await physics_frame
	if duration >= 360:
		assert(game.strike_hold and not game.drilling and game.hull == 100)
		assert(is_equal_approx(game.rig.position.y, -4.5))
	key(KEY_F, false)
	assert(game.cargo.size() == 3 and game.scan > 0)
	assert(game.deposits[game.signal_ore] == 3)
	key(KEY_D, true)
	for i in 40:
		await physics_frame
	key(KEY_D, false)
	for i in 12:
		await physics_frame
	key(KEY_W, true)
	key(KEY_F, true)
	for i in 275:
		await physics_frame
	key(KEY_F, false)
	key(KEY_W, false)
	print("Gold route at ", -game.rig.position.y, " m paid $", game.value())
	assert(game.value() == 980)
	game.shop = 1
	game.transact()
	game.shop = 0
	key(KEY_2, true)
	key(KEY_2, false)
	await physics_frame
	assert(game.turbo and game.cash == 200)
	key(KEY_F, true)
	for i in 80:
		await physics_frame
	assert(game.rise < -Quarry.BORE_SPEED)
	key(KEY_F, false)
	game.queue_free()
	await process_frame
	print("Gold detour, sale and turbo upgrade passed")


func crystal_test() -> void:
	var game := Quarry.new()
	var path := "user://quarry_crystal_test_%s.dat" % Time.get_ticks_usec()
	game.save_path = path
	root.add_child(game)
	game.audio.streams.clear()
	game.motor.stream = null
	game.shop = 1
	game.transact()
	assert(game.vein.route == -1)
	game.cargo.append(1)
	game.shop = 1
	game.transact()
	assert(game.vein.route == 0)
	game.cash = 1400
	game.shop = 0
	key(KEY_3, true)
	key(KEY_3, false)
	assert(game.vein.shield and game.cash == 0)
	# Stand where two pickup radii overlap. A held key must only take one.
	game.vein.gems[1].position = game.vein.gems[0].position + Vector3.RIGHT * 4
	var midpoint := game.vein.gems[0].position.lerp(game.vein.gems[1].position, 0.5)
	game.rig.position = midpoint - Vector3.UP
	game.ground.cut(game.rig.position)
	game.cargo.resize(game.capacity)
	game.cargo.fill(0)
	for tick in 3:
		await physics_frame
	assert(game.vein.nearby(game.rig) and game.vein.live == 0)
	key(KEY_Q, true)
	for tick in 60:
		await physics_frame
	key(KEY_Q, false)
	assert(game.vein.live == 1 and game.vein.nearby(game.rig))
	assert(game.hull > 98.6 and game.hull < 98.9)
	key(KEY_Q, true)
	key(KEY_Q, false)
	await physics_frame
	assert(game.vein.live == 2 and game.value() == 660)
	game.queue_free()
	await process_frame
	game = Quarry.new()
	game.save_path = path
	root.add_child(game)
	assert(game.vein.shield and game.vein.live == 2 and game.value() == 660)
	game.shop = 1
	game.transact()
	assert(game.cash == 660 and game.vein.tier == 1 and game.vein.live == 0)
	assert(game.vein.payout(4) == 1950)
	game.vein.live = 3
	game.hull = 0.05
	for tick in 3:
		await physics_frame
	assert(game.vein.live == 0 and game.vein.tier == 1 and game.vein.route == 2)
	assert(game.hull == 100 and game.cash == 660)
	game.queue_free()
	await process_frame
	DirAccess.remove_absolute(path)
	print("Crystal pickup, shielding, persistence, sale and recovery passed")
