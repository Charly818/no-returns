class_name Gfx
extends RefCounted
## Building blocks for the low-poly world: cached PS1 materials, primitive meshes, people.

static var _shader: Shader
static var _cache := {}


static func mat(c: Color, emission := 0.0, grime := 0.3) -> ShaderMaterial:
	var key := "%s|%.2f|%.2f" % [c.to_html(), emission, grime]
	if _cache.has(key):
		return _cache[key]
	if _shader == null:
		_shader = load("res://shaders/ps1.gdshader")
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("albedo", c)
	m.set_shader_parameter("emission", emission)
	m.set_shader_parameter("grime", grime)
	_cache[key] = m
	return m


static func mi(parent: Node, mesh: Mesh, pos: Vector3, c: Color, emission := 0.0, grime := 0.3) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat(c, emission, grime)
	m.position = pos
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)
	return m


static func box(parent: Node, size: Vector3, pos: Vector3, c: Color, collide := false, emission := 0.0) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	var m := mi(parent, bm, pos, c, emission)
	if collide:
		collider(parent, size, pos)
	return m


static func collider(parent: Node, size: Vector3, pos: Vector3, rot_y := 0.0) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.position = pos
	sb.rotation.y = rot_y
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	sb.add_child(cs)
	parent.add_child(sb)
	return sb


static func cyl(parent: Node, r_top: float, r_bot: float, h: float, pos: Vector3, c: Color, seg := 8, emission := 0.0) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = seg
	cm.rings = 1
	return mi(parent, cm, pos, c, emission)


static func ball(parent: Node, r: float, pos: Vector3, c: Color, seg := 8, emission := 0.0) -> MeshInstance3D:
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = seg
	sm.rings = maxi(3, seg / 2)
	return mi(parent, sm, pos, c, emission)


static func plane(parent: Node, size: Vector2, pos: Vector3, c: Color, emission := 0.0, sub := 0) -> MeshInstance3D:
	var pm := PlaneMesh.new()
	pm.size = size
	pm.subdivide_width = sub
	pm.subdivide_depth = sub
	return mi(parent, pm, pos, c, emission, 0.35)


static func label(parent: Node, text: String, pos: Vector3, px := 0.004, c := Color(0.9, 0.85, 0.75), fs := 48) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.position = pos
	l.pixel_size = px
	l.modulate = c
	l.font_size = fs
	l.outline_size = 0
	l.shaded = false
	l.double_sided = false
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	parent.add_child(l)
	return l


## A clock face with hands frozen at 3:17. Faces +Z.
static func clock(parent: Node, pos: Vector3, r := 0.3) -> Node3D:
	var c := Node3D.new()
	c.position = pos
	parent.add_child(c)
	var body := cyl(c, r, r, 0.08, Vector3.ZERO, Color(0.25, 0.16, 0.09), 12)
	body.rotation.x = PI / 2
	var face := cyl(c, r * 0.86, r * 0.86, 0.02, Vector3(0, 0, 0.04), Color(0.85, 0.8, 0.68), 12)
	face.rotation.x = PI / 2
	for i in 12:
		var a := i * TAU / 12.0
		box(c, Vector3(0.015, 0.05, 0.01) * (r / 0.3), Vector3(sin(a), cos(a), 0) * r * 0.72 + Vector3(0, 0, 0.055), Color(0.1, 0.08, 0.06)).rotation.z = -a
	var hour := Node3D.new()
	hour.position.z = 0.06
	c.add_child(hour)
	box(hour, Vector3(0.025, r * 0.5, 0.01), Vector3(0, r * 0.25, 0), Color(0.06, 0.05, 0.04))
	hour.rotation.z = -deg_to_rad((3.0 + 17.0 / 60.0) * 30.0)
	var minute := Node3D.new()
	minute.position.z = 0.065
	c.add_child(minute)
	box(minute, Vector3(0.018, r * 0.75, 0.01), Vector3(0, r * 0.37, 0), Color(0.06, 0.05, 0.04))
	minute.rotation.z = -deg_to_rad(17.0 * 6.0)
	var sec := Node3D.new()
	sec.name = "Sec"
	sec.position.z = 0.07
	c.add_child(sec)
	box(sec, Vector3(0.008, r * 0.8, 0.01), Vector3(0, r * 0.35, 0), Color(0.55, 0.08, 0.06))
	return c


## A low-poly person facing -Z. Options: height, coat, skin, legs, head ("scarf", "cap", "long", "bald", "short").
static func person(o: Dictionary) -> Node3D:
	var root := Node3D.new()
	var s: float = o.get("height", 1.75) / 1.75
	var coat: Color = o.get("coat", Color(0.25, 0.22, 0.2))
	var skin: Color = o.get("skin", Color(0.78, 0.68, 0.6))
	var legs_c: Color = o.get("legs", Color(0.12, 0.1, 0.1))
	var body := Node3D.new()
	body.name = "Body"
	root.add_child(body)
	var shadow := cyl(root, 0.3 * s, 0.3 * s, 0.01, Vector3(0, 0.006, 0), Color(0.0, 0.0, 0.0), 8)
	shadow.material_override = mat(Color(0.01, 0.01, 0.01), 0.0, 0.0)
	for side in [-1.0, 1.0]:
		var leg := Node3D.new()
		leg.position = Vector3(side * 0.09 * s, 0.78 * s, 0)
		leg.name = "LegL" if side < 0 else "LegR"
		body.add_child(leg)
		box(leg, Vector3(0.13, 0.78, 0.14) * s, Vector3(0, -0.39 * s, 0), legs_c)
	cyl(body, 0.2 * s, 0.28 * s, 0.86 * s, Vector3(0, 1.04 * s, 0), coat, 6)
	box(body, Vector3(0.46, 0.2, 0.26) * s, Vector3(0, 1.4 * s, 0), coat)
	for side in [-1.0, 1.0]:
		var arm := Node3D.new()
		arm.position = Vector3(side * 0.28 * s, 1.46 * s, 0)
		arm.name = "ArmL" if side < 0 else "ArmR"
		body.add_child(arm)
		box(arm, Vector3(0.1, 0.62, 0.11) * s, Vector3(0, -0.3 * s, 0), coat)
		ball(arm, 0.055 * s, Vector3(0, -0.63 * s, 0), skin, 6)
	cyl(body, 0.05 * s, 0.055 * s, 0.1 * s, Vector3(0, 1.54 * s, 0), skin, 6)
	var head := Node3D.new()
	head.name = "Head"
	head.position = Vector3(0, 1.67 * s, 0)
	body.add_child(head)
	ball(head, 0.12 * s, Vector3.ZERO, skin, 8)
	var eye_c := Color(0.04, 0.02, 0.02)
	for side in [-1.0, 1.0]:
		box(head, Vector3(0.035, 0.018, 0.01) * s, Vector3(side * 0.045 * s, 0.01 * s, -0.112 * s), eye_c)
	box(head, Vector3(0.05, 0.008, 0.01) * s, Vector3(0, -0.06 * s, -0.106 * s), Color(0.3, 0.12, 0.1))
	var hc: Color = o.get("hair", Color(0.08, 0.06, 0.05))
	match o.get("head", "short"):
		"scarf":
			var sc: Color = o.get("scarf", Color(0.2, 0.1, 0.09))
			ball(head, 0.135 * s, Vector3(0, 0.02 * s, 0.02 * s), sc, 8).scale = Vector3(1, 1.05, 1)
			box(head, Vector3(0.27, 0.05, 0.05) * s, Vector3(0, 0.07 * s, -0.08 * s), sc)
			box(head, Vector3(0.08, 0.1, 0.05) * s, Vector3(0, -0.15 * s, -0.04 * s), sc)
			cyl(head, 0.13 * s, 0.17 * s, 0.25 * s, Vector3(0, -0.12 * s, 0.05 * s), sc, 6)
		"cap":
			cyl(head, 0.14 * s, 0.13 * s, 0.07 * s, Vector3(0, 0.1 * s, 0), Color(0.14, 0.15, 0.18), 8)
			box(head, Vector3(0.2, 0.015, 0.1) * s, Vector3(0, 0.07 * s, -0.14 * s), Color(0.05, 0.05, 0.06))
			box(head, Vector3(0.1, 0.02, 0.012) * s, Vector3(0, -0.035 * s, -0.115 * s), hc)
		"long":
			ball(head, 0.128 * s, Vector3(0, 0.025 * s, 0.015 * s), hc, 8)
			box(head, Vector3(0.25, 0.34, 0.1) * s, Vector3(0, -0.12 * s, 0.07 * s), hc)
			box(head, Vector3(0.22, 0.05, 0.03) * s, Vector3(0, 0.07 * s, -0.1 * s), hc)
		"short":
			ball(head, 0.124 * s, Vector3(0, 0.03 * s, 0.02 * s), hc, 8).scale = Vector3(1, 0.8, 1)
		_:
			pass
	if o.get("bag", false):
		box(body, Vector3(0.08, 0.3, 0.28) * s, Vector3(0.3 * s, 1.0 * s, 0), Color(0.18, 0.12, 0.08))
		box(body, Vector3(0.5, 0.04, 0.03) * s, Vector3(0, 1.35 * s, -0.14 * s), Color(0.18, 0.12, 0.08)).rotation.z = 0.7
	return root


## Simple walk cycle: phase in radians, amount 0..1.
static func animate_walk(p: Node3D, phase: float, amount: float) -> void:
	var body := p.get_node_or_null("Body")
	if body == null:
		return
	body.position.y = absf(sin(phase)) * 0.04 * amount
	var sw := sin(phase) * 0.5 * amount
	for n in [["LegL", sw], ["LegR", -sw], ["ArmL", -sw * 0.7], ["ArmR", sw * 0.7]]:
		var part: Node3D = body.get_node_or_null(n[0])
		if part:
			part.rotation.x = n[1]
