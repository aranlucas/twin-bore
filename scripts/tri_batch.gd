class_name TriBatch
extends RefCounted
## Collects untextured shapes into one triangle list, so a whole _draw() costs
## a single draw call. With the stock draw_* calls every circle, arc, polygon
## and polyline is a draw call of its own, and the world is drawn twice (once
## per split-screen viewport).
##
## Shapes are painted in the order they are added. Call flush() before drawing
## anything textured (text, sprites) that must sit on top, then keep adding.

## Unit circles as triangle fans, by segment count.
static var _circles: Dictionary[int, PackedVector2Array] = {}
static var _dot: ImageTexture

## Applied to every shape as it is added, like CanvasItem.draw_set_transform().
var xform := Transform2D.IDENTITY

var _points := PackedVector2Array()
var _colors := PackedColorArray()


## A white disc on a clear background. Many small circles drawn with
## draw_texture_rect(dot(), ...) batch into one draw call, which is cheaper
## than building their triangles in script every frame.
static func dot() -> ImageTexture:
	if _dot == null:
		var n := 16
		var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
		for y in n:
			for x in n:
				if Vector2(x - 7.5, y - 7.5).length() < 8.0:
					img.set_pixel(x, y, Color.WHITE)
		_dot = ImageTexture.create_from_image(img)
	return _dot


func is_empty() -> bool:
	return _points.is_empty()


## Sends everything added so far to `item` as one draw command, then empties
## the batch.
func flush(item: RID) -> void:
	if _points.is_empty():
		return
	RenderingServer.canvas_item_add_triangle_array(item, PackedInt32Array(), _points, _colors)
	_points = PackedVector2Array()
	_colors = PackedColorArray()


## Adds a ready-made triangle list in one colour.
func triangles(tris: PackedVector2Array, c: Color) -> void:
	var n := tris.size()
	if n == 0:
		return
	_points.append_array(tris if xform == Transform2D.IDENTITY else xform * tris)
	var cols := PackedColorArray()
	cols.resize(n)
	cols.fill(c)
	_colors.append_array(cols)


func tri(a: Vector2, b: Vector2, d: Vector2, c: Color) -> void:
	triangles(PackedVector2Array([a, b, d]), c)


func rect(r: Rect2, c: Color) -> void:
	var a := r.position
	var b := r.end
	triangles(PackedVector2Array([a, Vector2(b.x, a.y), b, a, b, Vector2(a.x, b.y)]), c)


## An outline centred on the rect's edges, like draw_rect(r, c, false, width).
func rect_outline(r: Rect2, c: Color, width := 1.0) -> void:
	var a := r.position
	var b := r.end
	polyline(PackedVector2Array([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)]), c, width, true)


func line(a: Vector2, b: Vector2, c: Color, width := 1.0) -> void:
	var d := b - a
	if d.is_zero_approx():
		return
	var n := d.normalized().orthogonal() * (width * 0.5)
	triangles(PackedVector2Array([a + n, b + n, b - n, a + n, b - n, a - n]), c)


## A convex polygon (any vertex order), as a fan from its first point.
func convex(pts: PackedVector2Array, c: Color) -> void:
	var n := pts.size()
	if n < 3:
		return
	var tris := PackedVector2Array()
	tris.resize((n - 2) * 3)
	for i in range(1, n - 1):
		tris[(i - 1) * 3] = pts[0]
		tris[(i - 1) * 3 + 1] = pts[i]
		tris[(i - 1) * 3 + 2] = pts[i + 1]
	triangles(tris, c)


## A convex polygon with a colour per vertex, like draw_polygon(pts, colors).
func convex_shaded(pts: PackedVector2Array, cols: PackedColorArray) -> void:
	var n := pts.size()
	if n < 3:
		return
	for i in range(1, n - 1):
		_points.append(xform * pts[0])
		_points.append(xform * pts[i])
		_points.append(xform * pts[i + 1])
		_colors.append(cols[0])
		_colors.append(cols[i])
		_colors.append(cols[i + 1])


## Any simple polygon, concave included.
func polygon(pts: PackedVector2Array, c: Color) -> void:
	var idx := Geometry2D.triangulate_polygon(pts)
	var tris := PackedVector2Array()
	tris.resize(idx.size())
	for i in idx.size():
		tris[i] = pts[idx[i]]
	triangles(tris, c)


func circle(center: Vector2, radius: float, c: Color) -> void:
	var segs := 12 if radius < 5.0 else (20 if radius < 16.0 else 32)
	var unit: PackedVector2Array = _circles.get(segs, PackedVector2Array())
	if unit.is_empty():
		unit = _unit_circle(segs)
		_circles[segs] = unit
	triangles(Transform2D(0.0, Vector2(radius, radius), 0.0, center) * unit, c)


## Like draw_arc(): `point_count` points from `start` to `end` radians.
func arc(
	center: Vector2,
	radius: float,
	start: float,
	end: float,
	point_count: int,
	c: Color,
	width := 1.0
) -> void:
	var full := absf(end - start) >= TAU - 0.001
	var n := point_count - 1 if full else point_count
	var pts := PackedVector2Array()
	pts.resize(n)
	var step := (end - start) / (point_count - 1)
	for i in n:
		pts[i] = center + Vector2.from_angle(start + step * i) * radius
	polyline(pts, c, width, full)


## A thick line through `pts`, mitred at the joints.
func polyline(pts: PackedVector2Array, c: Color, width := 1.0, closed := false) -> void:
	var n := pts.size()
	if n < 2:
		return
	var hw := width * 0.5
	var offs := PackedVector2Array()
	offs.resize(n)
	for i in n:
		var has_prev := closed or i > 0
		var has_next := closed or i < n - 1
		var na := Vector2.ZERO
		var nb := Vector2.ZERO
		if has_prev:
			na = (pts[i] - pts[(i - 1 + n) % n]).normalized().orthogonal()
		if has_next:
			nb = (pts[(i + 1) % n] - pts[i]).normalized().orthogonal()
		if not has_prev:
			na = nb
		if not has_next:
			nb = na
		var m := na + nb
		if m.length_squared() < 1e-6:
			offs[i] = na * hw
			continue
		m = m.normalized()
		offs[i] = m * (hw / maxf(m.dot(na), 0.35))
	var segs := n if closed else n - 1
	var tris := PackedVector2Array()
	tris.resize(segs * 6)
	for i in segs:
		var j := (i + 1) % n
		var k := i * 6
		tris[k] = pts[i] + offs[i]
		tris[k + 1] = pts[j] + offs[j]
		tris[k + 2] = pts[j] - offs[j]
		tris[k + 3] = pts[i] + offs[i]
		tris[k + 4] = pts[j] - offs[j]
		tris[k + 5] = pts[i] - offs[i]
	triangles(tris, c)


static func _unit_circle(segs: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(segs * 3)
	for i in segs:
		out[i * 3] = Vector2.ZERO
		out[i * 3 + 1] = Vector2.from_angle(TAU * i / segs)
		out[i * 3 + 2] = Vector2.from_angle(TAU * (i + 1) / segs)
	return out
