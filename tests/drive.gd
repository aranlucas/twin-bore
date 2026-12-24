extends SceneTree
## Plays a scene with real key events, prints its state and saves screenshots.
## godot --path . --script tests/drive.gd -- SCENE STEP...
##   W+Shift:60    hold the keys for 60 physics frames, then release them
##   =[cash,hull]  print an expression evaluated on the scene's root node
##   shot=/a/b.png save the view (needs a rendering display driver)

const FRAME := Vector2i(1280, 720)

var view := SubViewport.new()


func _initialize() -> void:
	# A sub-viewport keeps its size and renders even when no window is on screen.
	view.size = FRAME
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	_run.call_deferred()


func _run() -> void:
	var steps := OS.get_cmdline_user_args()
	var scene := load("res://" + steps[0]) as PackedScene if steps.size() > 1 else null
	if not scene:
		_fail("Usage: -- SCENE STEP...")
		return
	var game := scene.instantiate()
	view.add_child(game)
	await _frames(10)
	for step in steps.slice(1):
		var problem := await _play(step, game)
		if problem != "":
			_fail("%s: %s" % [step, problem])
			return
	# Co-op saves on this window event. The quarry saves as it leaves the tree.
	game.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	game.queue_free()
	await process_frame
	quit()


func _play(step: String, game: Node) -> String:
	if step.begins_with("="):
		return _print_value(step.substr(1), game)
	if step.begins_with("shot="):
		return await _shoot(step.substr(5))
	return await _hold(step)


func _print_value(source: String, game: Node) -> String:
	var expression := Expression.new()
	if expression.parse(source) != OK:
		return expression.get_error_text()
	var value: Variant = expression.execute([], game)
	if expression.has_execute_failed():
		return expression.get_error_text()
	print(source, " = ", value)
	return ""


func _shoot(path: String) -> String:
	if DisplayServer.get_name() == "headless":
		return "a headless run draws nothing"
	await RenderingServer.frame_post_draw
	var status := view.get_texture().get_image().save_png(path)
	return "" if status == OK else error_string(status)


func _hold(step: String) -> String:
	var parts := step.split(":")
	if parts.size() != 2 or parts[1].to_int() < 1:
		return "expected KEYS:FRAMES"
	var codes: Array[Key] = []
	for label in parts[0].split("+"):
		var code := OS.find_keycode_from_string(label)
		if code == KEY_NONE:
			return "unknown key " + label
		codes.append(code)
	for code in codes:
		_key(code, true)
	await _frames(parts[1].to_int())
	for code in codes:
		_key(code, false)
	await _frames(2)
	return ""


func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	view.push_input(event)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _fail(message: String) -> void:
	printerr("DRIVE FAILED  ", message)
	quit(1)
