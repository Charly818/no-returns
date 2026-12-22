class_name MeshBatch
extends RefCounted
## Collects many coloured primitives into one mesh (one draw call) for the town.
## Colours go into vertex colours; the PS1 material multiplies them in.

var verts := PackedVector3Array()
var norms := PackedVector3Array()
var cols := PackedColorArray()


func is_empty() -> bool:
	return verts.is_empty()


func tri(a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-12:
		return
	n = n.normalized()
	# Godot front faces wind clockwise; callers give counter-clockwise seen from outside
	verts.append_array([a, c, b])
	norms.append_array([n, n, n])
	cols.append_array([col, col, col])


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	tri(a, b, c, col)
	tri(a, c, d, col)


## Axis box (optionally turned about Y), centred at pos.
func box(size: Vector3, pos: Vector3, col: Color, rot_y := 0.0, shade := true) -> void:
	var h := size / 2.0
	var b := Basis(Vector3.UP, rot_y)
	var p := func(x: float, y: float, z: float) -> Vector3: return pos + b * Vector3(x * h.x, y * h.y, z * h.z)
	var top := col
	var side := col.darkened(0.08) if shade else col
	var dark := col.darkened(0.2) if shade else col
	# +Y, -Y
	quad(p.call(-1, 1, 1), p.call(1, 1, 1), p.call(1, 1, -1), p.call(-1, 1, -1), top)
	quad(p.call(-1, -1, -1), p.call(1, -1, -1), p.call(1, -1, 1), p.call(-1, -1, 1), dark)
	# +Z, -Z
	quad(p.call(-1, -1, 1), p.call(1, -1, 1), p.call(1, 1, 1), p.call(-1, 1, 1), side)
	quad(p.call(1, -1, -1), p.call(-1, -1, -1), p.call(-1, 1, -1), p.call(1, 1, -1), side)
	# +X, -X
	quad(p.call(1, -1, 1), p.call(1, -1, -1), p.call(1, 1, -1), p.call(1, 1, 1), dark)
	quad(p.call(-1, -1, -1), p.call(-1, -1, 1), p.call(-1, 1, 1), p.call(-1, 1, -1), dark)


## Vertical cylinder or cone (r_top 0), base centre at pos.y - h/2 like Gfx.cyl.
func cyl(r_top: float, r_bot: float, h: float, pos: Vector3, col: Color, seg := 6) -> void:
	var y0 := pos.y - h / 2.0
	var y1 := pos.y + h / 2.0
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var b0 := Vector3(pos.x, y0, pos.z) + d0 * r_bot
		var b1 := Vector3(pos.x, y0, pos.z) + d1 * r_bot
		var t0 := Vector3(pos.x, y1, pos.z) + d0 * r_top
		var t1 := Vector3(pos.x, y1, pos.z) + d1 * r_top
		var sc := col.darkened(0.06 + 0.12 * absf(sin(a0 * 0.5)))
		if r_top > 0.0:
			quad(b1, b0, t0, t1, sc)
			tri(Vector3(pos.x, y1, pos.z), t1, t0, col)
		else:
			tri(b1, b0, Vector3(pos.x, y1, pos.z), sc)
		tri(Vector3(pos.x, y0, pos.z), b0, b1, col.darkened(0.25))


## Low-poly blob (a squashed octahedron-ish sphere), for tree crowns and bushes.
func blob(r: Vector3, pos: Vector3, col: Color, seg := 7) -> void:
	var rings := 4
	for j in rings:
		var v0 := PI * j / rings
		var v1 := PI * (j + 1) / rings
		for i in seg:
			var a0 := TAU * i / seg
			var a1 := TAU * (i + 1) / seg
			var p := func(v: float, a: float) -> Vector3: return pos + Vector3(sin(v) * cos(a) * r.x, cos(v) * r.y, sin(v) * sin(a) * r.z)
			var c := col.darkened(0.05 * j + 0.06 * (i % 2))
			if j == 0:
				tri(p.call(v0, a0), p.call(v1, a1), p.call(v1, a0), c)
			elif j == rings - 1:
				tri(p.call(v0, a0), p.call(v0, a1), p.call(v1, a0), c)
			else:
				quad(p.call(v0, a0), p.call(v0, a1), p.call(v1, a1), p.call(v1, a0), c)


## Gable roof over a footprint: ridge runs along X if along_x, else along Z.
func gable(size: Vector3, pos: Vector3, col: Color, along_x := true, end_col := Color(-1, 0, 0)) -> void:
	var h := size / 2.0
	var ec := end_col if end_col.r >= 0.0 else col.darkened(0.15)
	var y0 := pos.y
	var y1 := pos.y + size.y
	if along_x:
		var a := Vector3(pos.x - h.x, y0, pos.z + h.z)
		var b := Vector3(pos.x + h.x, y0, pos.z + h.z)
		var c := Vector3(pos.x + h.x, y1, pos.z)
		var d := Vector3(pos.x - h.x, y1, pos.z)
		var e := Vector3(pos.x - h.x, y0, pos.z - h.z)
		var f := Vector3(pos.x + h.x, y0, pos.z - h.z)
		quad(a, b, c, d, col)
		quad(f, e, d, c, col.darkened(0.12))
		tri(b, f, c, ec)
		tri(e, a, d, ec)
	else:
		var a := Vector3(pos.x + h.x, y0, pos.z + h.z)
		var b := Vector3(pos.x + h.x, y0, pos.z - h.z)
		var c := Vector3(pos.x, y1, pos.z - h.z)
		var d := Vector3(pos.x, y1, pos.z + h.z)
		var e := Vector3(pos.x - h.x, y0, pos.z + h.z)
		var f := Vector3(pos.x - h.x, y0, pos.z - h.z)
		quad(a, b, c, d, col)
		quad(f, e, d, c, col.darkened(0.12))
		tri(e, a, d, ec)
		tri(b, f, c, ec)


## Flat horizontal rectangle facing up.
func flat(size: Vector2, pos: Vector3, col: Color) -> void:
	var hx := size.x / 2.0
	var hz := size.y / 2.0
	quad(pos + Vector3(-hx, 0, hz), pos + Vector3(hx, 0, hz), pos + Vector3(hx, 0, -hz), pos + Vector3(-hx, 0, -hz), col)


## Vertical rectangle facing +Z (turned by rot_y).
func panel(size: Vector2, pos: Vector3, col: Color, rot_y := 0.0) -> void:
	var b := Basis(Vector3.UP, rot_y)
	var hx := size.x / 2.0
	var hy := size.y / 2.0
	quad(pos + b * Vector3(-hx, -hy, 0), pos + b * Vector3(hx, -hy, 0), pos + b * Vector3(hx, hy, 0), pos + b * Vector3(-hx, hy, 0), col)


func build(parent: Node, emission := 0.0, vis_end := 0.0) -> MeshInstance3D:
	if verts.is_empty():
		return null
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = Gfx.mat(Color.WHITE, emission, 0.28)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if vis_end > 0.0:
		mi.visibility_range_end = vis_end
		mi.visibility_range_end_margin = 8.0
	parent.add_child(mi)
	return mi
