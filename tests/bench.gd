extends SceneTree
## Frame-time benchmark. Needs a window (not --headless) and vsync off to mean anything:
##   godot --path . --script res://tests/bench.gd -- [--frames=600] [--only=NAME]
## Prints one line per scenario, averaged over the measured frames: wall-clock
## frame time (mean and p95), CPU time in physics ticks, in _process + _draw,
## and in render submission, GPU time for all three viewports, and draw calls.

var game: Game
var world: World
var p1: Rig
var p2: Rig
var frames_per := 600
var only := ""
var hide := ""
var _t_phys := 0
var _t_proc := 0
var _t_pre := 0
var _acc_phys := 0
var _acc_proc := 0
var _acc_render := 0
var _vps: Array[RID] = []


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--frames="):
			frames_per = a.substr(9).to_int()
		elif a.begins_with("--only="):
			only = a.substr(7)
		elif a.begins_with("--hide="):
			hide = a.substr(7)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	game = load("res://main.tscn").instantiate()
	game.fixed_seed = 7
	root.add_child(game)
	physics_frame.connect(func() -> void: _t_phys = Time.get_ticks_usec())
	process_frame.connect(_on_process_frame)
	RenderingServer.frame_pre_draw.connect(_on_pre_draw)
	RenderingServer.frame_post_draw.connect(func() -> void:
		_acc_render += Time.get_ticks_usec() - _t_pre)
	_run()


func _on_process_frame() -> void:
	_t_proc = Time.get_ticks_usec()
	if _t_phys > 0:
		_acc_phys += _t_proc - _t_phys
		_t_phys = 0


func _on_pre_draw() -> void:
	_t_pre = Time.get_ticks_usec()
	_acc_proc += _t_pre - _t_proc


func _run() -> void:
	await process_frame
	world = game.world
	p1 = game.rigs[0]
	p2 = game.rigs[1]
	game.elapsed = 20.0 # skip the title card
	game.card_t = 0.0
	_vps.append(root.get_viewport_rid())
	for vp in game.find_children("*", "SubViewport", true, false):
		_vps.append((vp as SubViewport).get_viewport_rid())
	for rid in _vps:
		RenderingServer.viewport_set_measure_render_time(rid, true)
	for h in hide.split(",", false):
		match h:
			"hud": for hd in game.huds: hd.visible = false
			"dark": for hd in game.huds: hd.dark_rect.visible = false; hd.set_process(false)
			"overlay": game.overlay.visible = false
			"rigs": for r in game.rigs: r.visible = false
			"backdrop": world.backdrop.visible = false
			"tiles": world.tilemap.visible = false; world.features.visible = false; world.shadows.visible = false
			"fx": game.fx.visible = false
	print("scenario      mean_ms  p95_ms  physics  process  render  gpu_ms  draw_calls")
	await _scenario("surface", _stage_surface, Callable())
	await _scenario("deep_dig", _stage_deep, _tick_dig)
	await _scenario("particles", _stage_deep, _tick_particles)
	await _scenario("magma", _stage_magma, Callable())
	await _scenario("hollow", _stage_hollow, _tick_dig)
	await _scenario("warden", _stage_warden, Callable())
	quit(0)


func _scenario(scenario_name: String, stage: Callable, tick: Callable) -> void:
	if only != "" and only != scenario_name:
		return
	stage.call()
	for i in 60:
		if tick.is_valid():
			tick.call(i)
		await process_frame
	var times := PackedFloat64Array()
	var gpu := 0.0
	var calls := 0.0
	_acc_phys = 0
	_acc_proc = 0
	_acc_render = 0
	var last := Time.get_ticks_usec()
	for i in frames_per:
		if tick.is_valid():
			tick.call(i)
		await process_frame
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
		for rid in _vps:
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
		calls += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var sorted := times.duplicate()
	sorted.sort()
	var mean := 0.0
	for t in times:
		mean += t
	mean /= times.size()
	var p95 := sorted[int(sorted.size() * 0.95)]
	var n := float(frames_per) * 1000.0
	print("%-12s  %7.3f  %6.3f  %7.3f  %7.3f  %6.3f  %6.3f  %10.0f" % [scenario_name, mean, p95,
		_acc_phys / n, _acc_proc / n, _acc_render / n, gpu / frames_per, calls / frames_per])
	for a in ["p1_down", "p2_down", "p1_right", "p2_left"]:
		Input.action_release(a)


func _pocket(c: Vector2i, half: int, rows: int) -> void:
	for dy in rows:
		for dx in range(-half, half + 1):
			world.set_tile(c + Vector2i(dx, -dy), World.AIR)


func _put(r: Rig, c: Vector2i) -> void:
	r.position = world.cell_center(c)
	r.velocity = Vector2.ZERO
	r.state = Rig.State.NORMAL
	r.fuel = r.max_fuel()
	r.hull = r.max_hull()
	r.heat_shield = true


func _snap_cams() -> void:
	for i in 2:
		game.cams[i].position = game.rigs[i].position
		game.cams[i].reset_smoothing()


func _stage_surface() -> void:
	_put(p1, Vector2i(9, -1))
	_put(p2, Vector2i(13, -1))
	_snap_cams()


## Two rigs side by side deep in the Crust, with magma and gas around them.
func _stage_deep() -> void:
	var c := Vector2i(22, 250)
	_pocket(c, 4, 3)
	for dx in range(-8, 9, 3):
		world.set_tile(c + Vector2i(dx, 3), World.MAGMA)
		world.set_tile(c + Vector2i(dx + 1, -5), World.GAS)
	_put(p1, c + Vector2i(-2, 0))
	_put(p2, c + Vector2i(2, 0))
	_snap_cams()


## Both players hold drill-down; refill the rock under them so it never ends.
func _tick_dig(_i: int) -> void:
	for r in game.rigs:
		r.fuel = r.max_fuel()
		r.hull = r.max_hull()
		var below := world.cell_of(r.position) + Vector2i.DOWN
		if world.get_tile(below) == World.AIR:
			world.set_tile(below, World.STONE)
	Input.action_press("p1_down")
	Input.action_press("p2_down")


func _tick_particles(i: int) -> void:
	if i % 4 == 0:
		game.fx.burst(p1.position + Vector2(0, -60), Color("ffb703"), 60, 260.0)
		game.fx.burst(p2.position + Vector2(0, -60), Color("fb5607"), 60, 260.0)
		game.fx.ring(p1.position, Color("ffd166"), 64.0)
		game.fx.text(p2.position + Vector2(0, -30), "+%d" % i, Color("ffd166"))


func _stage_magma() -> void:
	var c := Vector2i(22, 300)
	_pocket(c, 2, 7)
	_put(p1, c + Vector2i(-1, -1))
	_put(p2, c + Vector2i(1, -3))
	p1.carrying_core = true
	game.core_taken(p1)
	game.magma_y = (c.y + 7.5) * World.TILE
	game.magma_speed = 0.0
	game.card_t = 0.0
	_snap_cams()


func _stage_hollow() -> void:
	game.core_recovered = true
	game._load_level(1)
	game.card_t = 0.0
	var c := Vector2i(20, 64)
	_pocket(c, 4, 3)
	for dx in range(-6, 7, 2):
		world.set_tile(c + Vector2i(dx, 2), World.LUMEN)
		world.set_tile(c + Vector2i(dx + 1, -4), World.MOSS)
	_put(p1, c + Vector2i(-2, 0))
	_put(p2, c + Vector2i(2, 0))
	_snap_cams()


func _stage_warden() -> void:
	game.magma_active = false
	game.magma_y = 1.0e9
	var r: Rect2i = world.arena["rect"]
	var floor_row: int = world.arena["floor"]
	_put(p1, Vector2i(r.position.x + 9, floor_row - 1))
	_put(p2, Vector2i(r.end.x - 10, floor_row - 1))
	p1.hull = 99999.0
	p2.hull = 99999.0
	game.warden.wake()
	game.card_t = 0.0
	_snap_cams()
