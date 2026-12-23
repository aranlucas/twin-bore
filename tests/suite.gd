extends RefCounted

var tree := Engine.get_main_loop() as SceneTree
var root := tree.root
var physics_frame := tree.physics_frame
var process_frame := tree.process_frame
var checks := 0


func execute() -> void:
	push_error("Suite must implement execute()")


func check(condition: bool, label := "") -> void:
	checks += 1
	if not condition:
		push_error("FAIL  " + label)
	elif not label.is_empty():
		print("PASS  " + label)


func finish(suite_name: String) -> void:
	print("PASS  %s checks=%d" % [suite_name, checks])
