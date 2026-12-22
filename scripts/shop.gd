class_name Shop
extends Node3D
## The antique shop: built from primitives, seen from behind the counter.

var sfx: Sfx
var cam: Camera3D
var lamp: OmniLight3D
var lamp_rig: Node3D
var door_pivot: Node3D
var bell_node: Node3D
var outside_light: OmniLight3D
var customer: Node3D
var item: Node3D
## Height of the counter top the customers put items on.
const COUNTER_TOP := 1.06
var clocks: Array[Node3D] = []
var cam_home: Transform3D
var cam_target: Transform3D
var sway := 1.0
var flicker := 1.0
var _t := 0.0
var _rng := RandomNumberGenerator.new()
var girl_outside: Node3D
## First-person walk after the last visitor: ShopRoam drives the camera then.
var roaming := false
var dim := 1.0
var curios := {}

## Shelf places kept free of random clutter: the box and the curios stand here.
const RESERVED := [Vector3(-3.12, 1.33, -2.3), Vector3(-3.12, 1.33, -4.3), Vector3(3.15, 0.75, -2.7), Vector3(3.15, 1.33, -4.5)]

const WOOD := Color(0.3, 0.18, 0.1)
const WOOD_DARK := Color(0.18, 0.1, 0.06)
const WALL := Color(0.36, 0.3, 0.22)
const BRASS := Color(0.62, 0.46, 0.2)


func _ready() -> void:
	_rng.seed = 317
	_build_env()
	_build_room()
	_build_door()
	_build_counter()
	_build_shelves()
	_build_curios()
	cam = Camera3D.new()
	cam.fov = 62
	add_child(cam)
	cam.position = Vector3(0, 1.62, 1.15)
	cam.look_at(Vector3(0, 1.3, -6.0))
	cam_home = cam.transform
	cam_target = cam_home


func _build_env() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.01, 0.008, 0.006)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.26, 0.2)
	env.ambient_light_energy = 0.9
	env.fog_enabled = true
	env.fog_light_color = Color(0.05, 0.04, 0.035)
	env.fog_density = 0.05
	we.environment = env
	add_child(we)


func _build_room() -> void:
	Gfx.plane(self, Vector2(7.2, 9.4), Vector3(0, 0, -2.75), Color(0.26, 0.17, 0.11), 0.0, 8)
	for i in 14:
		Gfx.box(self, Vector3(0.01, 0.005, 9.4), Vector3(-3.5 + i * 0.5, 0.003, -2.75), Color(0.12, 0.07, 0.04))
	Gfx.plane(self, Vector2(1.7, 2.6), Vector3(0, 0.01, -2.4), Color(0.34, 0.07, 0.06))
	Gfx.box(self, Vector3(1.5, 0.012, 2.4), Vector3(0, 0.012, -2.4), Color(0.22, 0.05, 0.04))
	var ceil := Gfx.plane(self, Vector2(7.2, 9.4), Vector3(0, 3.2, -2.75), Color(0.16, 0.14, 0.12))
	ceil.rotation.x = PI
	for x in [-3.6, 3.6]:
		Gfx.box(self, Vector3(0.1, 3.2, 9.4), Vector3(x, 1.6, -2.75), WALL)
		Gfx.box(self, Vector3(0.12, 1.0, 9.4), Vector3(x * 0.99, 0.5, -2.75), WOOD_DARK)
	Gfx.box(self, Vector3(7.2, 3.2, 0.1), Vector3(0, 1.6, 1.95), WALL)
	# back wall with a door opening and a shop window
	Gfx.box(self, Vector3(1.0, 3.2, 0.12), Vector3(-3.1, 1.6, -7.3), WALL)
	Gfx.box(self, Vector3(0.8, 3.2, 0.12), Vector3(-1.0, 1.6, -7.3), WALL)
	Gfx.box(self, Vector3(1.2, 1.0, 0.12), Vector3(-2.0, 0.5, -7.3), WALL)
	Gfx.box(self, Vector3(1.2, 0.95, 0.12), Vector3(-2.0, 2.725, -7.3), WALL)
	Gfx.box(self, Vector3(3.0, 3.2, 0.12), Vector3(2.1, 1.6, -7.3), WALL)
	Gfx.box(self, Vector3(1.2, 1.0, 0.12), Vector3(0.0, 2.7, -7.3), WALL)
	for x in [-2.1, 2.1]:
		Gfx.box(self, Vector3(3.0, 1.0, 0.14), Vector3(x, 0.5, -7.28), WOOD_DARK)
	# shop window: frosted glass glowing with fog, mirrored sign
	Gfx.box(self, Vector3(1.2, 1.25, 0.02), Vector3(-2.0, 1.625, -7.36), Color(0.55, 0.58, 0.58), false, 0.9)
	Gfx.box(self, Vector3(0.06, 1.25, 0.08), Vector3(-2.0, 1.625, -7.3), WOOD_DARK)
	Gfx.box(self, Vector3(1.2, 0.06, 0.08), Vector3(-2.0, 1.8, -7.3), WOOD_DARK)
	var sign_lbl := Gfx.label(self, "СКУПКА", Vector3(-2.0, 2.05, -7.33), 0.0032, Color(0.15, 0.08, 0.06), 64)
	sign_lbl.scale.x = -1
	sign_lbl.double_sided = true
	# clock and notice on the back wall
	clocks.append(Gfx.clock(self, Vector3(1.9, 2.35, -7.22), 0.32))
	Gfx.box(self, Vector3(1.0, 0.34, 0.01), Vector3(1.9, 1.5, -7.235), Color(0.82, 0.78, 0.66))
	Gfx.label(self, "ТОВАР ПОВЕРНЕННЮ\nНЕ ПІДЛЯГАЄ", Vector3(1.9, 1.5, -7.225), 0.0022, Color(0.12, 0.08, 0.06), 48)
	# grandfather clock and covered mirror
	Gfx.box(self, Vector3(0.6, 2.3, 0.45), Vector3(3.15, 1.15, -6.6), WOOD_DARK)
	clocks.append(Gfx.clock(self, Vector3(3.15, 1.85, -6.36), 0.2))
	Gfx.box(self, Vector3(0.5, 0.9, 0.05), Vector3(3.15, 0.75, -6.36), Color(0.08, 0.05, 0.03))
	Gfx.box(self, Vector3(0.9, 1.9, 0.12), Vector3(-3.1, 0.95, -6.7), Color(0.62, 0.6, 0.55))
	Gfx.box(self, Vector3(1.0, 0.25, 0.2), Vector3(-3.1, 1.95, -6.7), Color(0.5, 0.48, 0.44))
	# dress form near the counter
	var form := Node3D.new()
	form.position = Vector3(2.5, 0, -1.6)
	add_child(form)
	Gfx.cyl(form, 0.02, 0.02, 1.0, Vector3(0, 0.5, 0), WOOD_DARK, 6)
	Gfx.cyl(form, 0.18, 0.24, 0.7, Vector3(0, 1.3, 0), Color(0.5, 0.42, 0.36), 7)
	Gfx.ball(form, 0.07, Vector3(0, 1.72, 0), WOOD_DARK, 6)
	# the hanging lamp
	lamp_rig = Node3D.new()
	lamp_rig.position = Vector3(0, 3.2, -0.5)
	add_child(lamp_rig)
	Gfx.cyl(lamp_rig, 0.008, 0.008, 0.7, Vector3(0, -0.35, 0), Color(0.05, 0.05, 0.05), 4)
	Gfx.cyl(lamp_rig, 0.05, 0.3, 0.2, Vector3(0, -0.78, 0), Color(0.18, 0.28, 0.2), 10)
	Gfx.ball(lamp_rig, 0.06, Vector3(0, -0.86, 0), Color(1.0, 0.85, 0.6), 8, 3.0)
	lamp = OmniLight3D.new()
	lamp.position = Vector3(0, -0.95, 0)
	lamp.light_color = Color(1.0, 0.8, 0.52)
	lamp.light_energy = 3.2
	lamp.omni_range = 8.0
	lamp.omni_attenuation = 1.1
	lamp_rig.add_child(lamp)
	var back := OmniLight3D.new()
	back.position = Vector3(0, 2.6, -5.0)
	back.light_color = Color(0.9, 0.75, 0.55)
	back.light_energy = 0.8
	back.omni_range = 5.0
	add_child(back)


func _build_door() -> void:
	Gfx.box(self, Vector3(0.1, 2.25, 0.2), Vector3(-0.6, 1.12, -7.3), WOOD_DARK)
	Gfx.box(self, Vector3(0.1, 2.25, 0.2), Vector3(0.6, 1.12, -7.3), WOOD_DARK)
	Gfx.box(self, Vector3(1.3, 0.1, 0.2), Vector3(0, 2.25, -7.3), WOOD_DARK)
	door_pivot = Node3D.new()
	door_pivot.position = Vector3(-0.55, 0, -7.3)
	add_child(door_pivot)
	Gfx.box(door_pivot, Vector3(1.1, 2.2, 0.06), Vector3(0.55, 1.1, 0), Color(0.24, 0.14, 0.08))
	Gfx.box(door_pivot, Vector3(0.6, 0.7, 0.07), Vector3(0.55, 1.6, 0), Color(0.6, 0.62, 0.62), false, 0.7)
	Gfx.box(door_pivot, Vector3(0.05, 0.05, 0.1), Vector3(0.98, 1.05, 0.05), BRASS)
	bell_node = Node3D.new()
	bell_node.position = Vector3(0.35, 2.2, -7.15)
	add_child(bell_node)
	Gfx.cyl(bell_node, 0.003, 0.003, 0.1, Vector3(0, -0.05, 0), Color(0.1, 0.1, 0.1), 4)
	Gfx.cyl(bell_node, 0.02, 0.06, 0.08, Vector3(0, -0.12, 0), BRASS, 8)
	# what lies beyond the door: only fog
	Gfx.box(self, Vector3(6.0, 4.0, 0.1), Vector3(0, 1.8, -9.2), Color(0.55, 0.57, 0.56), false, 1.1)
	Gfx.plane(self, Vector2(6.0, 2.0), Vector3(0, 0, -8.2), Color(0.3, 0.3, 0.3))
	outside_light = OmniLight3D.new()
	outside_light.position = Vector3(0, 1.8, -8.0)
	outside_light.light_color = Color(0.75, 0.8, 0.82)
	outside_light.light_energy = 0.0
	outside_light.omni_range = 5.0
	add_child(outside_light)


func _build_counter() -> void:
	Gfx.box(self, Vector3(3.2, 1.0, 0.7), Vector3(0, 0.5, 0.05), WOOD_DARK)
	Gfx.box(self, Vector3(3.4, 0.06, 0.82), Vector3(0, 1.03, 0.05), WOOD)
	for x in [-1.2, -0.4, 0.4, 1.2]:
		Gfx.box(self, Vector3(0.7, 0.7, 0.02), Vector3(x, 0.5, -0.31), Color(0.22, 0.13, 0.08))
	# cash register
	var reg := Node3D.new()
	reg.position = Vector3(-1.15, 1.06, 0.05)
	add_child(reg)
	Gfx.box(reg, Vector3(0.5, 0.22, 0.42), Vector3(0, 0.11, 0), Color(0.4, 0.38, 0.32))
	Gfx.box(reg, Vector3(0.46, 0.18, 0.16), Vector3(0, 0.3, -0.12), Color(0.36, 0.34, 0.3))
	for i in 12:
		Gfx.box(reg, Vector3(0.05, 0.03, 0.05), Vector3(-0.18 + (i % 4) * 0.12, 0.24, 0.02 + (i / 4) * 0.08), Color(0.8, 0.78, 0.7))
	# ledger and call bell
	Gfx.box(self, Vector3(0.5, 0.03, 0.36), Vector3(0.85, 1.075, 0.15), Color(0.85, 0.8, 0.68)).rotation.y = 0.15
	Gfx.box(self, Vector3(0.02, 0.035, 0.36), Vector3(0.85, 1.08, 0.15), Color(0.3, 0.1, 0.08)).rotation.y = 0.15
	Gfx.cyl(self, 0.06, 0.07, 0.05, Vector3(1.35, 1.085, 0.2), BRASS, 10)
	Gfx.ball(self, 0.05, Vector3(1.35, 1.12, 0.2), BRASS, 8)


func _shelf_item(parent: Node3D, pos: Vector3) -> void:
	var k := _rng.randi_range(0, 7)
	var c: Color = [Color(0.55, 0.42, 0.2), Color(0.78, 0.76, 0.7), Color(0.25, 0.35, 0.28), Color(0.4, 0.12, 0.1), Color(0.3, 0.26, 0.4)][_rng.randi_range(0, 4)]
	match k:
		0:
			var h := _rng.randf_range(0.18, 0.4)
			Gfx.cyl(parent, 0.04, 0.08, h, pos + Vector3(0, h / 2, 0), c, 7)
		1:
			for i in _rng.randi_range(3, 7):
				var h := _rng.randf_range(0.2, 0.3)
				Gfx.box(parent, Vector3(0.25, h, 0.05), pos + Vector3(0, h / 2, -0.15 + i * 0.055), [WOOD_DARK, Color(0.35, 0.1, 0.08), Color(0.2, 0.22, 0.3)][i % 3])
		2:
			Gfx.ball(parent, 0.09, pos + Vector3(0, 0.09, 0), Color(0.85, 0.8, 0.74), 7)
			Gfx.box(parent, Vector3(0.12, 0.02, 0.02), pos + Vector3(0, 0.11, -0.085), Color(0.05, 0.02, 0.02))
		3:
			Gfx.cyl(parent, 0.1, 0.12, 0.2, pos + Vector3(0, 0.1, 0), BRASS, 8)
			Gfx.cyl(parent, 0.06, 0.1, 0.12, pos + Vector3(0, 0.26, 0), BRASS, 8)
			Gfx.ball(parent, 0.03, pos + Vector3(0, 0.35, 0), WOOD_DARK, 6)
		4:
			Gfx.box(parent, Vector3(0.22, 0.28, 0.03), pos + Vector3(0, 0.14, 0), Color(0.55, 0.4, 0.15)).rotation.z = 0.08
			Gfx.box(parent, Vector3(0.15, 0.2, 0.035), pos + Vector3(0, 0.15, 0), Color(0.15, 0.1, 0.08)).rotation.z = 0.08
		5:
			Gfx.cyl(parent, 0.18, 0.015, 0.3, pos + Vector3(0, 0.3, 0), BRASS, 10).rotation.z = 0.6
			Gfx.box(parent, Vector3(0.24, 0.12, 0.24), pos + Vector3(0.05, 0.06, 0), WOOD)
		6:
			Gfx.cyl(parent, 0.07, 0.07, 0.14, pos + Vector3(0, 0.07, 0), Color(0.3, 0.4, 0.32), 8)
			Gfx.cyl(parent, 0.05, 0.05, 0.02, pos + Vector3(0, 0.15, 0), Color(0.15, 0.1, 0.08), 8)
		7:
			Gfx.box(parent, Vector3(0.24, 0.24, 0.12), pos + Vector3(0, 0.12, 0), WOOD_DARK)
			var cl := Gfx.cyl(parent, 0.08, 0.08, 0.01, pos + Vector3(0, 0.14, 0.061), Color(0.82, 0.78, 0.68), 10)
			cl.rotation.x = PI / 2


func _build_shelves() -> void:
	for side in [-1.0, 1.0]:
		var unit := Node3D.new()
		unit.position = Vector3(side * 3.25, 0, -3.6)
		unit.rotation.y = side * PI / 2
		add_child(unit)
		for lv in 5:
			Gfx.box(unit, Vector3(4.6, 0.04, 0.5), Vector3(0, 0.15 + lv * 0.58, 0), WOOD)
		for x in [-2.3, -0.75, 0.75, 2.3]:
			Gfx.box(unit, Vector3(0.05, 2.8, 0.5), Vector3(x, 1.4, 0), WOOD_DARK)
		for lv in 5:
			var x := -2.05
			while x < 2.1:
				var lp := Vector3(x, 0.17 + lv * 0.58, 0.0)
				if _rng.randf() < 0.75 and not _reserved(unit.transform * lp):
					_shelf_item(unit, lp)
				x += _rng.randf_range(0.32, 0.5)


func _reserved(wp: Vector3) -> bool:
	for r in RESERVED:
		if absf(wp.y - r.y) < 0.3 and Vector2(wp.x, wp.z).distance_to(Vector2(r.x, r.z)) < 0.42:
			return true
	return false


## Things on the shelves that belong to nights still to come. Each faces +Z before it is turned to the room.
func _build_curios() -> void:
	# a wedding ring in a velvet box
	var ring := Node3D.new()
	Gfx.box(ring, Vector3(0.09, 0.05, 0.09), Vector3(0, 0.025, 0), Color(0.28, 0.05, 0.07))
	var lid := Gfx.box(ring, Vector3(0.09, 0.05, 0.012), Vector3(0, 0.075, -0.045), Color(0.28, 0.05, 0.07))
	lid.rotation.x = -0.25
	var tm := TorusMesh.new()
	tm.inner_radius = 0.014
	tm.outer_radius = 0.02
	tm.rings = 10
	tm.ring_segments = 6
	var band := Gfx.mi(ring, tm, Vector3(0, 0.07, 0.005), Color(0.85, 0.66, 0.3), 0.15)
	band.rotation.x = PI / 2
	_curio("ring", ring, Vector3(-3.12, 1.33, -4.3), PI / 2)
	# a radio with a cut cord
	var radio := Node3D.new()
	Gfx.box(radio, Vector3(0.42, 0.26, 0.2), Vector3(0, 0.13, 0), Color(0.3, 0.17, 0.09))
	Gfx.box(radio, Vector3(0.2, 0.18, 0.01), Vector3(-0.08, 0.13, 0.1), Color(0.62, 0.55, 0.42))
	Gfx.box(radio, Vector3(0.14, 0.06, 0.01), Vector3(0.12, 0.17, 0.1), Color(0.85, 0.8, 0.62), false, 0.2)
	Gfx.box(radio, Vector3(0.004, 0.05, 0.012), Vector3(0.1, 0.17, 0.105), Color(0.7, 0.1, 0.08))
	for x in [0.08, 0.16]:
		var k := Gfx.cyl(radio, 0.022, 0.022, 0.02, Vector3(x, 0.07, 0.11), Color(0.12, 0.08, 0.05), 8)
		k.rotation.x = PI / 2
	Gfx.cyl(radio, 0.005, 0.005, 0.25, Vector3(0.2, 0.01, -0.12), Color(0.08, 0.08, 0.08), 4).rotation.z = 1.3
	_curio("radio", radio, Vector3(3.15, 0.75, -2.7), -PI / 2)
	# a camera with one frame left
	var camera := Node3D.new()
	Gfx.box(camera, Vector3(0.17, 0.1, 0.07), Vector3(0, 0.05, 0), Color(0.1, 0.09, 0.08))
	Gfx.box(camera, Vector3(0.17, 0.02, 0.072), Vector3(0, 0.035, 0), Color(0.45, 0.42, 0.38))
	var lens := Gfx.cyl(camera, 0.032, 0.036, 0.06, Vector3(0, 0.05, 0.06), Color(0.06, 0.06, 0.06), 10)
	lens.rotation.x = PI / 2
	var glass := Gfx.cyl(camera, 0.022, 0.022, 0.004, Vector3(0, 0.05, 0.091), Color(0.3, 0.32, 0.4), 10, 0.3)
	glass.rotation.x = PI / 2
	Gfx.box(camera, Vector3(0.05, 0.03, 0.04), Vector3(0, 0.115, -0.005), Color(0.1, 0.09, 0.08))
	Gfx.box(camera, Vector3(0.03, 0.02, 0.004), Vector3(-0.055, 0.075, 0.036), Color(0.9, 0.9, 0.85), false, 0.4)
	_curio("camera", camera, Vector3(3.15, 1.33, -4.5), -PI / 2)
	# the postman's letter, left on the counter
	var letter := Node3D.new()
	Gfx.box(letter, Vector3(0.21, 0.004, 0.15), Vector3.ZERO, Color(0.86, 0.82, 0.72))
	Gfx.box(letter, Vector3(0.06, 0.005, 0.04), Vector3(0.06, 0.0, -0.04), Color(0.5, 0.12, 0.1))
	_curio("letter", letter, Vector3(-0.45, 1.062, 0.25), 0.3)
	letter.visible = false


func _curio(id: String, n: Node3D, at: Vector3, rot_y: float) -> void:
	add_child(n)
	n.position = at
	n.rotation.y = rot_y
	curios[id] = n


## Nika's home-made electric guitar. Origin at its centre, neck up (+Y), front faces +Z.
## `strings` of the six are fitted; the empty pegs show which ones are missing (from the thin side).
static func make_guitar(strings := 6) -> Node3D:
	var g := Node3D.new()
	var paint := Color(0.78, 0.74, 0.66)
	var dark := Color(0.08, 0.07, 0.07)
	var chrome := Color(0.75, 0.75, 0.72)
	var body := Node3D.new()
	body.name = "Body"
	g.add_child(body)
	Gfx.box(body, Vector3(0.34, 0.3, 0.06), Vector3(0, -0.24, 0), paint)
	Gfx.box(body, Vector3(0.28, 0.16, 0.06), Vector3(0.02, -0.04, 0), paint)
	Gfx.box(body, Vector3(0.08, 0.12, 0.06), Vector3(-0.14, 0.0, 0), paint).rotation.z = 0.4
	Gfx.box(body, Vector3(0.16, 0.2, 0.004), Vector3(0.05, -0.2, 0.032), dark)
	for y in [-0.12, -0.25]:
		Gfx.box(body, Vector3(0.12, 0.03, 0.01), Vector3(0, y, 0.036), chrome)
	Gfx.box(body, Vector3(0.1, 0.025, 0.012), Vector3(0, -0.34, 0.036), Color(0.2, 0.2, 0.2))
	for p in [Vector3(0.11, -0.3, 0.035), Vector3(0.12, -0.36, 0.035)]:
		Gfx.cyl(body, 0.012, 0.012, 0.012, p, dark, 6).rotation.x = PI / 2
	# a sticker: the band's name, cut letter by letter out of a newspaper
	var st := Gfx.box(body, Vector3(0.11, 0.045, 0.003), Vector3(-0.08, -0.32, 0.033), Color(0.9, 0.88, 0.8))
	st.rotation.z = 0.2
	st.name = "Sticker"
	var l := Gfx.label(body, "СІРИЙ СІЧЕНЬ", Vector3(-0.08, -0.32, 0.036), 0.00045, Color(0.1, 0.08, 0.06), 32)
	l.rotation.z = 0.2
	# the back: scratched with a key
	var back := Gfx.label(body, "К + Н\nгурт назавжди", Vector3(0, -0.22, -0.032), 0.0007, Color(0.95, 0.92, 0.85), 32)
	back.rotation.y = PI
	back.name = "Back"
	Gfx.box(g, Vector3(0.05, 0.5, 0.025), Vector3(0, 0.3, 0.012), Color(0.3, 0.18, 0.1))
	for i in 6:
		Gfx.box(g, Vector3(0.05, 0.003, 0.004), Vector3(0, 0.1 + i * 0.075, 0.026), Color(0.7, 0.7, 0.65))
	Gfx.box(g, Vector3(0.08, 0.15, 0.025), Vector3(0, 0.62, 0.0), dark)
	var pegs := Node3D.new()
	pegs.name = "Pegs"
	g.add_child(pegs)
	for i in 6:
		var side := -1.0 if i < 3 else 1.0
		var y := 0.57 + (i % 3) * 0.045
		var has := i < strings
		Gfx.cyl(pegs, 0.008, 0.008, 0.035, Vector3(side * 0.055, y, 0), chrome if has else Color(0.3, 0.28, 0.25), 5).rotation.z = PI / 2
	var strs := Node3D.new()
	strs.name = "Strings"
	g.add_child(strs)
	for i in 6:
		if i >= strings:
			continue
		var x := -0.018 + i * 0.0072
		Gfx.box(strs, Vector3(0.0016, 0.88, 0.002), Vector3(x, 0.12, 0.03), Color(0.85, 0.85, 0.8), false, 0.2)
	return g


## The music box. Origin at its centre; front faces +Z (towards whoever holds it).
static func make_music_box(jammed: bool) -> Node3D:
	var b := Node3D.new()
	var wood := Color(0.36, 0.13, 0.08)
	var brass := Color(0.7, 0.52, 0.22)
	Gfx.box(b, Vector3(0.34, 0.12, 0.24), Vector3(0, -0.015, 0), wood)
	Gfx.box(b, Vector3(0.345, 0.012, 0.245), Vector3(0, -0.07, 0), Color(0.2, 0.07, 0.04))
	Gfx.box(b, Vector3(0.345, 0.012, 0.245), Vector3(0, 0.02, 0), brass)
	var lid := Node3D.new()
	lid.name = "Lid"
	lid.position = Vector3(0, 0.045, -0.12)
	b.add_child(lid)
	Gfx.box(lid, Vector3(0.35, 0.035, 0.25), Vector3(0, 0.0175, 0.125), wood)
	Gfx.box(lid, Vector3(0.2, 0.004, 0.12), Vector3(0, 0.036, 0.125), Color(0.55, 0.3, 0.15))
	for x in [-0.16, 0.16]:
		for z in [0.01, 0.24]:
			Gfx.box(lid, Vector3(0.035, 0.04, 0.035), Vector3(x, 0.018, z), brass)
	Gfx.box(b, Vector3(0.1, 0.035, 0.006), Vector3(0, -0.012, 0.122), brass)
	Gfx.label(b, "Олі", Vector3(0, -0.012, 0.1255), 0.0006, Color(0.2, 0.1, 0.05), 40)
	var key := Node3D.new()
	key.name = "Key"
	key.position = Vector3(0.17, -0.01, 0)
	b.add_child(key)
	Gfx.cyl(key, 0.009, 0.009, 0.05, Vector3(0.025, 0, 0), brass, 6).rotation.z = PI / 2
	var wing := Gfx.box(key, Vector3(0.006, 0.06, 0.035), Vector3(0.05, 0, 0), brass)
	wing.rotation.x = 0.0 if not jammed else 0.5
	if jammed:
		key.rotation.z = 0.25
	var engraving := Gfx.label(b, "ПРОБАЧ", Vector3(0, -0.079, 0), 0.0009, Color(0.85, 0.72, 0.55), 48)
	engraving.rotation.x = PI / 2
	engraving.double_sided = true
	# inside: the comb, the cylinder and a tiny dancing girl
	Gfx.cyl(b, 0.02, 0.02, 0.2, Vector3(0, 0.0, -0.03), brass, 8).rotation.z = PI / 2
	var fig := Node3D.new()
	fig.name = "Figure"
	fig.position = Vector3(0.0, 0.03, 0.05)
	b.add_child(fig)
	Gfx.cyl(fig, 0.004, 0.02, 0.04, Vector3(0, 0.02, 0), Color(0.9, 0.88, 0.85), 6)
	Gfx.ball(fig, 0.01, Vector3(0, 0.048, 0), Color(0.9, 0.85, 0.8), 6)
	Gfx.ball(fig, 0.011, Vector3(0, 0.05, 0.002), Color(0.05, 0.03, 0.03), 6).scale = Vector3(1, 1.1, 0.8)
	return b


func _process(delta: float) -> void:
	_t += delta
	flicker = 1.0
	if _rng.randf() < 0.012:
		flicker = _rng.randf_range(0.2, 0.7)
	lamp.light_energy = lerpf(lamp.light_energy, 3.2 * flicker * dim, 0.5)
	lamp_rig.rotation.z = sin(_t * 0.7) * 0.03
	lamp_rig.rotation.x = sin(_t * 0.53) * 0.02
	for c in clocks:
		var sec: Node3D = c.get_node("Sec")
		sec.rotation.z = -deg_to_rad(54.0) + (0.0 if fmod(_t, 1.0) < 0.85 else -0.05)
	if roaming:
		_spin_figure(delta)
		return
	var target := cam_target
	if sway > 0.0:
		target = target.translated_local(Vector3(sin(_t * 0.4) * 0.015, sin(_t * 0.6) * 0.01, 0) * sway)
	cam.transform = cam.transform.interpolate_with(target, minf(1.0, delta * 3.0))
	_spin_figure(delta)


func _spin_figure(delta: float) -> void:
	if item and item.has_meta("playing") and item.get_meta("playing"):
		var fig: Node3D = item.get_node_or_null("Figure")
		if fig:
			fig.rotation.y += delta * 1.5


func set_cam_view(view: String) -> void:
	match view:
		"home":
			cam_target = cam_home
		"counter":
			var t := Transform3D(Basis(), Vector3(0, 1.5, 0.5))
			cam_target = t.looking_at(Vector3(0, 1.13, -0.12))
		"door":
			var t := Transform3D(Basis(), Vector3(0, 1.62, 1.15))
			cam_target = t.looking_at(Vector3(0, 1.5, -7.0))
		"shelf":
			var t := Transform3D(Basis(), Vector3(0.3, 1.62, 1.0))
			cam_target = t.looking_at(Vector3(-3.0, 1.3, -2.6))


func open_door() -> void:
	sfx.play("door", -6.0, 1.0)
	var tw := create_tween().set_parallel()
	tw.tween_property(door_pivot, "rotation:y", 1.25, 1.1).set_trans(Tween.TRANS_SINE)
	tw.tween_property(outside_light, "light_energy", 1.4, 1.1)
	await get_tree().create_timer(0.15).timeout
	sfx.play("bell", -3.0, 1.0)
	_swing_bell()
	await tw.finished


func close_door() -> void:
	var tw := create_tween().set_parallel()
	tw.tween_property(door_pivot, "rotation:y", 0.0, 1.0).set_trans(Tween.TRANS_SINE)
	tw.tween_property(outside_light, "light_energy", 0.0, 1.0)
	await tw.finished
	sfx.play("thud", -10.0, 1.4)
	sfx.play("bell", -12.0, 1.0)
	_swing_bell()


func _swing_bell() -> void:
	var tw := create_tween()
	for i in 6:
		tw.tween_property(bell_node, "rotation:z", 0.5 * (1.0 - i / 6.0) * (1 if i % 2 == 0 else -1), 0.12)
	tw.tween_property(bell_node, "rotation:z", 0.0, 0.12)


func walk(p: Node3D, to: Vector3, speed := 1.4) -> void:
	var from := p.position
	var dist := from.distance_to(to)
	var dur := dist / speed
	var e := 0.0
	var last_step := 0
	while e < dur:
		e += get_process_delta_time()
		var k := minf(e / dur, 1.0)
		p.position = from.lerp(to, k)
		var ph := e * 5.2
		Gfx.animate_walk(p, ph, 1.0)
		var stp := int(ph / PI)
		if stp != last_step:
			last_step = stp
			sfx.play("step", -16.0 + p.position.z * 0.8, randf_range(0.9, 1.1))
		await get_tree().process_frame
	Gfx.animate_walk(p, 0.0, 0.0)


func customer_enter(p: Node3D) -> void:
	customer = p
	add_child(p)
	p.position = Vector3(0, 0, -8.4)
	p.rotation.y = PI
	await open_door()
	await walk(p, Vector3(0, 0, -6.6))
	close_door()
	await walk(p, Vector3(0, 0, -0.95))


func customer_leave() -> void:
	var p := customer
	var tw := create_tween()
	tw.tween_property(p, "rotation:y", 0.0, 0.6)
	await tw.finished
	await walk(p, Vector3(0, 0, -6.8))
	await open_door()
	await walk(p, Vector3(0, 0, -8.6))
	await close_door()
	p.queue_free()
	customer = null


## Puts an item on the counter. rest_y: height of its origin when it lies there; b: how it lies.
func place_item(it: Node3D, rest_y := 1.14, b := Basis.IDENTITY) -> void:
	item = it
	add_child(it)
	it.position = Vector3(0, rest_y + 0.16, -0.75)
	it.basis = b
	var tw := create_tween()
	tw.tween_property(it, "position", Vector3(0, rest_y, -0.12), 0.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await tw.finished
	sfx.play("thud", -14.0, 2.0)


func set_box_playing(on: bool) -> void:
	if item == null:
		return
	item.set_meta("playing", on)
	var lid: Node3D = item.get_node("Lid")
	var tw := create_tween()
	tw.tween_property(lid, "rotation:x", -1.3 if on else 0.0, 0.8).set_trans(Tween.TRANS_SINE)


func move_item_to_shelf() -> void:
	if item == null:
		return
	var tw := create_tween()
	tw.tween_property(item, "position", Vector3(-2.9, 1.42, -2.3), 1.4).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(item, "rotation", Vector3(0, PI / 2, 0), 1.4)
	await tw.finished


func show_girl_at_door(on: bool) -> void:
	if on and girl_outside == null:
		girl_outside = Gfx.person({"height": 1.25, "coat": Color(0.8, 0.78, 0.74), "skin": Color(0.88, 0.84, 0.8), "head": "long", "legs": Color(0.7, 0.68, 0.64)})
		girl_outside.position = Vector3(0, 0, -8.5)
		girl_outside.rotation.y = PI
		add_child(girl_outside)
	elif not on and girl_outside:
		girl_outside.queue_free()
		girl_outside = null
