extends "res://tests/suite.gd"
const Quarry = preload("res://scripts/quarry.gd")


func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func create_game(path: String) -> Quarry:
	var game := Quarry.new()
	game.save_path = path
	root.add_child(game)
	game.audio.streams.clear()
	game.motor.stream = null
	return game


func execute() -> void:
	var path := "user://discovery_%s.dat" % Time.get_ticks_usec()
	var game := create_game(path)
	game.turbo = true
	game.vein.settle(true)
	game.rig.position = Vector3(-12, 0, -7)
	game.rig.rotation.y = -1.7
	key(KEY_F, true)
	for i in 320:
		await physics_frame
		check(not game.ground.blocked(game.camera.position))
		if i == 225:
			check(game.catching and game.rig.position.y > -14)
			game.save_progress()
			game.queue_free()
			await process_frame
			game = create_game(path)
			check(game.catching and game.vein.gallery)
	check(game.rig.position.y == -14 and game.hull == 100 and not game.drilling)
	check(game.vein.nearby(game.rig) and not game.vein.gems[3].visible)
	key(KEY_F, false)
	key(KEY_W, true)
	for tick in 60:
		await physics_frame
	key(KEY_W, false)
	check(game.rig.position.x > -6 and game.rig.position.y == -14)
	check(game.vein.gems[1].visible and game.vein.gems[2].visible)
	game.queue_free()
	await process_frame
	DirAccess.remove_absolute(path)
	print("Breakthrough, midair reload, safe landing and drive passed")
	await flywheel_test(path)


func flywheel_test(path: String) -> void:
	var game := create_game(path)
	game.turbo = true
	game.strike_seen = true
	game.rig.rotation.y = PI / 2
	key(KEY_F, true)
	for tick in 660:
		await physics_frame
	check(game.rig.position.y == -32 and game.wheel.opened)
	key(KEY_W, true)
	for tick in 119:
		await physics_frame
	key(KEY_W, false)
	check(game.wheel.coupled(game.rig.position))
	for tick in 125:
		await physics_frame
	check(game.wheel.momentum > 0.35 and not game.wheel.awake)
	key(KEY_F, false)
	var momentum := game.wheel.momentum
	for tick in 30:
		await physics_frame
	check(game.wheel.momentum < momentum)
	key(KEY_F, true)
	for tick in 225:
		await physics_frame
	key(KEY_F, false)
	check(game.wheel.awake and game.wheel.charge == 1)
	game.queue_free()
	await process_frame
	game = create_game(path)
	check(game.wheel.awake and game.wheel.charge == 1 and game.wheel.opened)
	key(KEY_W, true)
	key(KEY_F, true)
	for tick in 20:
		await physics_frame
	key(KEY_SHIFT, true)
	for tick in 25:
		await physics_frame
	check(game.wheel.burst > 0 and game.speed > 5)
	for tick in 60:
		await physics_frame
	check(game.wheel.burst == 0 and game.wheel.charge < 0.2)
	key(KEY_SHIFT, false)
	key(KEY_W, false)
	key(KEY_F, false)
	game.queue_free()
	await process_frame
	DirAccess.remove_absolute(path)
	print("Bedrock pulse, wind-down, unlock, persistence and surge passed")
