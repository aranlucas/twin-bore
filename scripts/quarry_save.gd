extends RefCounted


static func valid(saved: Dictionary, kinds: int) -> bool:
	return valid_fields(saved) and valid_cargo(saved, kinds) and valid_map(saved, kinds)


static func valid_fields(saved: Dictionary) -> bool:
	if (
		saved.get("version") != 1
		or not saved.has_all(
			["position", "yaw", "cargo", "capacity", "cash", "fuel", "hull", "air", "rocks"]
		)
	):
		return false
	if not saved.rocks is Dictionary or not saved.air is Array or not saved.cargo is Array:
		return false
	if not saved.position is Vector3 or not saved.yaw is float:
		return false
	if (
		not saved.capacity is int
		or not saved.cash is int
		or not saved.fuel is float
		or not saved.hull is float
	):
		return false
	return true


static func valid_cargo(saved: Dictionary, kinds: int) -> bool:
	var held: Array = saved.cargo
	if saved.capacity < 7 or held.size() > saved.capacity:
		return false
	for kind: Variant in held:
		if not kind is int or kind < 0 or kind >= kinds:
			return false
	return true


static func valid_map(saved: Dictionary, kinds: int) -> bool:
	var cells: Array = saved.air
	for entry: Variant in cells:
		if not entry is Vector3i:
			return false
		var cell: Vector3i = entry
		if cell.y >= 0 or cell.y < -64 or abs(cell.x) > 23 or abs(cell.z) > 23:
			return false
	var rocks: Dictionary = saved.rocks
	for point: Variant in rocks:
		var kind: Variant = rocks[point]
		if not point is Vector3 or not kind is int or kind < 0 or kind >= kinds:
			return false
	if rocks.size() > 730:
		return false
	return true


static func write(save_path: String, snapshot: Dictionary) -> bool:
	var file := FileAccess.open_compressed(save_path + ".tmp", FileAccess.WRITE)
	if not file:
		return false
	file.store_var(snapshot)
	var status := file.get_error()
	file.close()
	if status != OK or DirAccess.rename_absolute(save_path + ".tmp", save_path) != OK:
		return false
	return true
