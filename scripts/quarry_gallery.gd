extends RefCounted

const Ground = preload("res://scripts/quarry_ground.gd")
const PATH: Array[Vector2] = [Vector2.ZERO, Vector2(8, 1), Vector2(15, 5), Vector2(21, 9)]


static func point(start: Vector3, index: int) -> Vector3:
	var offset := PATH[index]
	return start + Vector3(-signf(start.x) * offset.x, 0, -signf(start.z) * offset.y)


# A flat driveable spine under an uneven vault. Stop short of the final
# pocket so that the richest pickup requires a fresh tunnel.
static func carve(ground: Ground, start: Vector3, tier: int) -> void:
	var floor_cell := roundi((start.y - 1) * 2)
	for x in range(-22, 22):
		for z in range(-13, 22):
			var local := Vector2(
				(x + 0.5 - start.x) * -signf(start.x), (z + 0.5 - start.z) * -signf(start.z)
			)
			var distance := INF
			for i in 2:
				var nearest := Geometry2D.get_closest_point_to_segment(local, PATH[i], PATH[i + 1])
				distance = minf(distance, local.distance_to(nearest))
			var wave := sin(x * 0.87 + z * 0.26 + tier) * cos(z * 1.21)
			var radius := 4.3 + 0.48 * wave + 0.38 * sin(local.x * 0.61)
			if distance > radius:
				continue
			var vault := sqrt(maxf(0, 1 - pow(distance / radius, 2)))
			var height := roundi(5 + vault * (7 + 1.8 * sin(local.x * 0.6) + wave))
			for y in range(floor_cell, floor_cell + height):
				ground.carve(Vector3i(x, y, z))
	ground.rebuild()
