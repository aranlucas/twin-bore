extends Node3D

const Gallery = preload("res://scripts/quarry_gallery.gd")
const Gem = preload("res://scripts/quarry_crystals.gd")
const Ground = preload("res://scripts/quarry_ground.gd")
const TINTS: Array[Color] = [Gem.CYAN, Gem.CYAN, Gem.VIOLET, Gem.AMBER]
const STARTS: Array[Vector3] = [
	Vector3(-12, 0, -7), Vector3(13, 0, 12), Vector3(-14, 0, 14), Vector3(12, 0, -6)
]
const REWARD: Array[int] = [0, 150, 450, 900, 1500]
const DRAIN: Array[float] = [0.0, 1.5, 4.5, 8.5, 12.5]
const PANEL := Color(0.045, 0.055, 0.07, 0.9)
var gallery := false
var ground_map: Ground
var route := -1
var tier := 0
var live := 0
var shield := false
var returning := false
var gems: Array[Gem] = []
var pulse := 0.0


func _ready() -> void:
	for i in 4:
		var gem := Gem.new()
		add_child(gem)
		gem.visible = false
		gems.append(gem)


func layout() -> void:
	if route < 0:
		return
	var start := STARTS[route] + Vector3.DOWN * (13.0 + 4 * tier)
	var across := -signf(start.x)
	var bend := -signf(start.z)
	for i in 4:
		gems[i].visible = false
		gems[i].scale = Vector3.ONE
		gems[i].position = start + Vector3(across * i * 4, 0, bend * i * i * 0.48)
		if gallery:
			gems[i].position = Gallery.point(start, i)
		gems[i].set_color(TINTS[i])


func settle(sold: bool) -> void:
	if route < 0 and sold:
		route = 0
	elif live > 0:
		route = (route + 1) % STARTS.size()
		if sold:
			tier = mini(3, tier + 1)
	else:
		return
	live = 0
	returning = false
	gallery = true
	layout()
	Gallery.carve(ground_map, gems[0].position, tier)


func restore(data: Variant) -> bool:
	if not data is Vector3i:
		return false
	var state: Vector3i = data
	if (
		state.x < -1
		or state.x >= STARTS.size()
		or state.y < 0
		or state.y > 3
		or state.z < 0
		or state.z > 4
		or (state.x < 0 and state.z != 0)
	):
		return false
	route = state.x
	tier = state.y
	live = state.z
	layout()
	return true


func update(dt: float, body: Node3D, ground: Ground, audio: Sfx) -> float:
	if route < 0:
		return 0
	if live > 0 and Input.is_key_pressed(KEY_SPACE):
		returning = true
	if live < 4 and Input.is_key_pressed(KEY_F) and not Input.is_key_pressed(KEY_SPACE):
		returning = false
	pulse += dt
	for i in 4:
		var gem := gems[i]
		if i < live:
			gem.visible = true
			gem.scale = Vector3.ONE * 0.39
			gem.position = body.global_transform * Vector3((i - 1.5) * 0.44, 1.66, 1.52)
			gem.glow.light_energy = 0.38
			continue
		gem.glow.light_energy = 1.6
		gem.visible = not ground.blocked(gem.position)
		if gem.visible:
			gem.cluster.rotation.y += dt
			gem.cluster.position.y = 0.09 * sin(pulse * 3)
	if live > 0 and fmod(pulse, 1.6 - 0.3 * live) < dt:
		audio.play("blip", "", 0.64 + 0.11 * live, -13)
	return dt * drain()


func take(audio: Sfx) -> void:
	live += 1
	returning = false
	audio.play("level", "", 0.8 + live * 0.15)


func payout(count: int) -> int:
	return roundi(REWARD[count] * (1.0 + 0.3 * tier))


func drain() -> float:
	return DRAIN[live] * (0.85 if shield else 1.0)


func nearby(rig: Node3D) -> bool:
	return (
		live < 4
		and gems[live].visible
		and gems[live].position.distance_to(rig.position + Vector3.UP) < 2.4
	)


func guide(rig: Node3D) -> String:
	var home := live == 4 or returning
	var target := Vector3(0, 0, -17) if home else gems[live].position
	var offset := rig.basis.inverse() * (target - rig.position)
	var angle := atan2(offset.x, -offset.z)
	var distance := Vector2(offset.x, offset.z).length()
	var action := "D  Right" if angle > 0 else "A  Left"
	if absf(angle) < 0.19:
		action = "W + F  Tunnel" if rig.position.y < -2 else "W  Ahead"
		if gallery and gems[mini(live, 3)].visible and not home and absf(offset.y - 1) < 1.6:
			action = "W  Drive"
	if home:
		if rig.position.y < -1:
			return "SPACE + F   Cut out and sell"
		return "Weigh station   %.0f m   •   %s" % [distance, action]
	if nearby(rig):
		return (
			"Q   Take crystal   •   $%d total   •   Hull drains faster" % payout(live + 1)
			if live
			else "Q   Take crystal   •   $%d   •   Drains hull" % payout(1)
		)
	if distance < 1.9 and (offset.y < 0 or offset.y > 1.5 or not gems[live].visible):
		action = "SPACE  Lift" if offset.y > 1.5 else "F  Dig"
	if rig.position.y > -2:
		return "Crystal   %.0f m   •   %s   •   Up to $%d" % [distance, action, payout(4)]
	return "Crystal   %.0f m   •   %s   •   Depth %d m" % [distance, action, int(-target.y) + 1]


func draw(hud: Control, rig: Node3D, camera: Camera3D, hull: float, show_target: bool) -> void:
	if route < 0:
		return
	if live > 0:
		var remaining := hull / drain()
		var color := Color("ff7862") if remaining < 10 else Gem.AMBER
		hud.draw_rect(Rect2(22, 168, 252, 60), PANEL)
		hud.draw_string(
			ThemeDB.fallback_font,
			Vector2(38, 192),
			"LIVE × %d    $%d    %.1f s" % [live, payout(live), remaining],
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			17,
			color
		)
		hud.draw_string(
			ThemeDB.fallback_font,
			Vector2(38, 215),
			"SPACE + F   Exit and sell" if rig.position.y < -1 else "E   Sell at weigh station",
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			15
		)
	if not show_target or live == 4 or returning:
		return
	var target := gems[live].position
	if rig.position.y > -2:
		target.y = 0.25
	if camera.is_position_behind(target):
		return
	var point := camera.unproject_position(target).clamp(
		Vector2(32, 245), hud.size - Vector2(32, 90)
	)
	var shape := PackedVector2Array()
	for i in 5:
		shape.append(point + Vector2.UP.rotated(i * PI / 2) * (14 + 2 * sin(pulse * 4)))
	hud.draw_polyline(shape, Color.BLACK, 6, true)
	hud.draw_polyline(shape, Gem.CYAN, 3, true)
