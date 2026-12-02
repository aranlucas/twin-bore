extends SceneTree
## Prints the GDScript warnings project.godot leaves switched on, one per line
## as "WARN <name>", for tools/lint.sh.


func _initialize() -> void:
	for p: Dictionary in ProjectSettings.get_property_list():
		var key: String = p["name"]
		if not key.begins_with("debug/gdscript/warnings/") or p["type"] != TYPE_INT:
			continue
		var level: int = ProjectSettings.get_setting(key)
		if level != 0:
			print("WARN ", key.get_slice("/", 3))
	quit()
