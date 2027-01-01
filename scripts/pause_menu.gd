class_name PauseMenu
extends Control
## Esc (or P) pauses: Resume / Restart / Quit, plus a controls reference.
## Runs while the tree is paused; either player can drive it.

const ITEMS: Array[String] = ["Resume", "Restart (new map)", "Save and quit"]
## One row per control: what Player 1 presses, then Player 2.
const CONTROLS: Array[Array] = [
	["A/D move, S drill down", "Left/Right move, Down drill down"],
	["W thrust", "Up thrust"],
	["Q/E drill nearer / farther", "K/L drill nearer / farther"],
	["F blast charge / shop / lift", "/ blast charge / shop / lift"],
	["G pass cargo / ping", ". pass cargo / ping"],
	["hold G: recall (Sync 5)", "hold .: recall (Sync 5)"],
	["both hold assist: Sync Burst", "both hold assist: Sync Burst"],
]

var game: Game
var index := 0
var font: Font


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR  # for the MSDF font
	font = Game.ui_font()
	visible = false


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.physical_keycode == KEY_ESCAPE or key.physical_keycode == KEY_P:
		toggle()
		get_viewport().set_input_as_handled()


func toggle() -> void:
	visible = not visible
	get_tree().paused = visible
	index = 0
	queue_redraw()


## Reads keys on the physics tick, like the rigs, and after them in the tree: a
## press that closes the menu is spent before they run again.
func _physics_process(_dt: float) -> void:
	if not visible:
		return
	if _pressed("up"):
		index = (index - 1 + ITEMS.size()) % ITEMS.size()
		game.sfx.play("blip")
	if _pressed("down"):
		index = (index + 1) % ITEMS.size()
		game.sfx.play("blip")
	if _pressed("action") or Input.is_action_just_pressed("ui_accept"):
		_choose()
	queue_redraw()


func _pressed(what: String) -> bool:
	return Input.is_action_just_pressed("p1_" + what) or Input.is_action_just_pressed("p2_" + what)


func _choose() -> void:
	match index:
		0:
			toggle()
		1:
			# A new map, not the saved run: drop the save so the reload doesn't offer it.
			SaveGame.erase(game.save_path)
			get_tree().paused = false
			get_tree().reload_current_scene()
		2:
			game.save_now()
			get_tree().quit()


func _draw() -> void:
	if not visible:
		return
	var sz := size
	draw_rect(Rect2(Vector2.ZERO, sz), Color(0, 0, 0, 0.6))
	var w := 760.0
	var h := 530.0
	var r := Rect2(sz * 0.5 - Vector2(w, h) * 0.5, Vector2(w, h))
	draw_rect(r, Color(0.05, 0.05, 0.09, 1.0))
	draw_rect(r, Color("ffd166"), false, 2.0)
	_center(r.position.y + 48, "PAUSED", 38, Color("ffd166"))
	for i in ITEMS.size():
		var y := r.position.y + 112 + i * 44
		var sel := i == index
		if sel:
			draw_rect(Rect2(r.position.x + 190, y - 31, w - 380, 42), Color(1, 1, 1, 0.12))
		_center(
			y,
			("> %s <" % ITEMS[i]) if sel else ITEMS[i],
			26,
			Color.WHITE if sel else Color("adb5bd")
		)

	var x1 := r.position.x + 50
	var x2 := r.position.x + 400
	var y0 := r.position.y + 272
	_text(Vector2(x1, y0), "PLAYER 1", 19, Game.PLAYERS[0]["color"])
	_text(Vector2(x2, y0), "PLAYER 2", 19, Game.PLAYERS[1]["color"])
	for i in CONTROLS.size():
		var p1: String = CONTROLS[i][0]
		var p2: String = CONTROLS[i][1]
		_text(Vector2(x1, y0 + 30 + i * 26), p1, 17, Color("e0e1dd"))
		_text(Vector2(x2, y0 + 30 + i * 26), p2, 17, Color("e0e1dd"))
	_center(r.end.y - 18, "Up/Down choose   F or / select   Esc resume", 16, Color("8d99ae"))


func _text(pos: Vector2, s: String, fs: int, col: Color) -> void:
	draw_string(font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _center(y: float, s: String, fs: int, col: Color) -> void:
	draw_string(font, Vector2(0, y), s, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, col)
