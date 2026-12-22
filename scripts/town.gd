class_name Town
extends Node3D
## Сивий Яр by grey morning: streets, yards, landmarks and the houses you can walk into.
## Built from code into a few merged meshes per 40 m chunk; collision is 2D rectangles on the ground.

const CH := 40.0
const CELL := 10.0
## Street lines. Vertical streets run along Z at these X; horizontal ones along X at these Z.
const VX := [-100.0, -30.0, 40.0, 110.0]
const HZ := [-70.0, 0.0, 70.0]
const COLS := [-150.0, -100.0, -30.0, 40.0, 110.0, 150.0]
const ROWS := [-100.0, -70.0, 0.0, 70.0, 100.0]
const ROAD := 4.0
const WALK := 3.0
const EDGE := 7.0
const STREET_NAMES := {
	"v0": "вул. Шкільна", "v1": "вул. Садова", "v2": "вул. Соборна", "v3": "вул. Вокзальна",
	"h0": "вул. Заводська", "h1": "вул. Тиха", "h2": "вул. Річкова",
}
## Where the walk begins: on Тиха in front of the shop door.
const START := Vector2(5.0, 4.6)
const SHOP_X := 5.0
const INTERIOR_X := 1000.0

# colours (they go through the palette grade, so lightness matters most)
const ASPHALT := Color(0.2, 0.2, 0.21)
const KERB := Color(0.46, 0.45, 0.43)
const PAVE := Color(0.36, 0.35, 0.34)
const GRASS := Color(0.24, 0.27, 0.2)
const DIRT := Color(0.3, 0.26, 0.21)
const BRICK := Color(0.42, 0.25, 0.19)
const PLASTER := Color(0.6, 0.56, 0.5)
const PANEL := Color(0.52, 0.52, 0.5)
const WOODC := Color(0.32, 0.22, 0.14)
const ROOF := Color(0.3, 0.27, 0.26)
const IRON := Color(0.16, 0.16, 0.17)
const GLASS := Color(0.08, 0.09, 0.1)
const WARM := Color(1.0, 0.82, 0.55)
const PALE := Color(0.82, 0.86, 0.85)

var rng := RandomNumberGenerator.new()
var _batches := {}
var solids: Array = []
var _grid := {}
## Walkable areas outdoors, as [x0, z0, x1, z1]. Inside a house only its own room counts.
var regions: Array = []
var spots: Array = []
var arts := {}
var interiors := {}
var zones := {}
var glow_meshes: Array[MeshInstance3D] = []
var lamp_heads: Array[Vector3] = []
var npcs: Array = []
var swings: Array[Node3D] = []
var clock_hands: Array[Node3D] = []
var sun: DirectionalLight3D
var env: Environment
var cam: Camera3D
var inside := ""
var found := {}
var night := 1
var _t := 0.0


func _ready() -> void:
	rng.seed = 1985
	_build_env()
	_build_ground()
	_build_streets()
	_build_blocks()
	_build_ravine()
	_build_rails()
	_build_details()
	_build_interiors()
	_build_zones()
	_build_people()
	for k in _batches:
		var pair: Array = _batches[k]
		(pair[0] as MeshBatch).build(self, 0.0, 0.0 if k.x >= 20 else 150.0)
		var g: MeshInstance3D = (pair[1] as MeshBatch).build(self, 1.0, 0.0 if k.x >= 20 else 150.0)
		if g:
			glow_meshes.append(g)
	_batches.clear()
	cam = Camera3D.new()
	cam.fov = 66
	cam.far = 140.0
	cam.near = 0.08
	add_child(cam)
	cam.current = true


func _process(delta: float) -> void:
	_t += delta
	for i in swings.size():
		swings[i].rotation.x = sin(_t * 1.3 + i) * 0.35
	for h in clock_hands:
		# the minute hand twitches as if it wants to move on, then gives up
		h.rotation.z = -deg_to_rad(17.0 * 6.0) - (0.06 if fmod(_t, 7.0) < 0.15 else 0.0)
	for a in arts.values():
		var n: Node3D = a.glint
		if n and n.visible:
			n.rotation.y += delta * 2.0
			n.scale = Vector3.ONE * (0.6 + 0.4 * absf(sin(_t * 2.6 + a.at.x)))


# ----------------------------------------------------------------- building helpers

func B(p: Vector3) -> MeshBatch:
	return _pair(p)[0]


func G(p: Vector3) -> MeshBatch:
	return _pair(p)[1]


func _pair(p: Vector3) -> Array:
	var k := Vector2i(floori(p.x / CH), floori(p.z / CH))
	if not _batches.has(k):
		_batches[k] = [MeshBatch.new(), MeshBatch.new()]
	return _batches[k]


func box(size: Vector3, pos: Vector3, c: Color, solid := false, rot_y := 0.0) -> void:
	B(pos).box(size, pos, c, rot_y)
	if solid:
		var hx := size.x / 2.0
		var hz := size.z / 2.0
		if absf(sin(rot_y)) > 0.7:
			var t := hx
			hx = hz
			hz = t
		solid_rect(pos.x - hx, pos.z - hz, pos.x + hx, pos.z + hz)


func solid_rect(x0: float, z0: float, x1: float, z1: float) -> void:
	var i := solids.size()
	solids.append([minf(x0, x1), minf(z0, z1), maxf(x0, x1), maxf(z0, z1)])
	var s: Array = solids[i]
	for cx in range(floori(s[0] / CELL), floori(s[2] / CELL) + 1):
		for cz in range(floori(s[1] / CELL), floori(s[3] / CELL) + 1):
			var k := Vector2i(cx, cz)
			if not _grid.has(k):
				_grid[k] = []
			_grid[k].append(i)


func solids_near(p: Vector2) -> Array:
	var out := []
	var cx := floori(p.x / CELL)
	var cz := floori(p.y / CELL)
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			var k := Vector2i(cx + dx, cz + dz)
			if _grid.has(k):
				for i in _grid[k]:
					if not out.has(i):
						out.append(i)
	return out


func is_blocked(p: Vector2, r := 0.25) -> bool:
	var cx := floori(p.x / CELL)
	var cz := floori(p.y / CELL)
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			var k := Vector2i(cx + dx, cz + dz)
			if not _grid.has(k):
				continue
			for i in _grid[k]:
				var s: Array = solids[i]
				if p.x > s[0] - r and p.x < s[2] + r and p.y > s[1] - r and p.y < s[3] + r:
					return true
	return false


func in_regions(p: Vector2, r := 0.25) -> bool:
	for g in active_regions():
		if p.x >= g[0] + r and p.x <= g[2] - r and p.y >= g[1] + r and p.y <= g[3] - r:
			return true
	return false


func active_regions() -> Array:
	if inside != "":
		return interiors[inside].regions
	return regions


func label(text: String, pos: Vector3, rot_y := 0.0, px := 0.012, c := Color(0.92, 0.9, 0.84), fs := 48) -> Label3D:
	var l := Gfx.label(self, text, pos, px, c, fs)
	l.rotation.y = rot_y
	l.visibility_range_end = 60.0
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


func spot(id: String, name: String, at: Vector3, kind := "look", verb := "Роздивитися", extra := {}) -> Dictionary:
	var s := {"id": id, "name": name, "at": at, "kind": kind, "verb": verb, "room": _room}
	s.merge(extra)
	spots.append(s)
	return s


func look(id: String, at: Vector3) -> void:
	var d: Array = TownText.LOOKS[id]
	spot(id, d[0], at, "look")


var _room := ""


## A find. It glints softly so it can be spotted, and disappears once taken.
func art(id: String, at: Vector3) -> void:
	var d: Array = TownText.ARTIFACTS[id]
	var n := ArtifactModel.make(d[1])
	n.position = at
	n.rotation.y = rng.randf_range(0, TAU)
	add_child(n)
	var glint := Node3D.new()
	glint.position = at + Vector3(0, 0.32, 0)
	add_child(glint)
	Gfx.box(glint, Vector3(0.05, 0.05, 0.05), Vector3.ZERO, Color(1, 0.95, 0.8), false, 1.6).rotation = Vector3(0.6, 0, 0.6)
	arts[id] = {"node": n, "glint": glint, "at": at, "room": _room}
	spot(id, d[0], at, "art", "Підняти")
	if found.has(id):
		take(id)


func take(id: String) -> void:
	var a: Dictionary = arts[id]
	(a.node as Node3D).visible = false
	(a.glint as Node3D).visible = false
	for s in spots:
		if s.id == id and s.kind == "art":
			spots.erase(s)
			break


# ----------------------------------------------------------------- world

func _build_env() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.5, 0.53, 0.53)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.64, 0.64)
	env.ambient_light_energy = 0.75
	env.fog_enabled = true
	env.fog_light_color = Color(0.5, 0.53, 0.53)
	env.fog_density = 0.022
	env.fog_sky_affect = 1.0
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.light_color = Color(0.9, 0.92, 0.9)
	sun.light_energy = 0.55
	sun.rotation = Vector3(deg_to_rad(-48), deg_to_rad(35), 0)
	add_child(sun)


func set_inside(id: String) -> void:
	inside = id
	sun.visible = id == ""
	env.background_color = Color(0.5, 0.53, 0.53) if id == "" else Color(0.02, 0.02, 0.02)
	env.fog_light_color = env.background_color if id == "" else Color(0.06, 0.06, 0.05)
	env.fog_density = 0.022 if id == "" else 0.035
	env.ambient_light_color = Color(0.62, 0.64, 0.64) if id == "" else Color(0.5, 0.45, 0.38)
	env.ambient_light_energy = 0.75 if id == "" else 0.55


func _build_ground() -> void:
	for cx in range(-4, 4):
		for cz in range(-3, 3):
			var c := Vector3(cx * CH + CH / 2.0, 0.0, cz * CH + CH / 2.0)
			if c.z > 100.0:
				continue
			B(c).flat(Vector2(CH, CH), c, GRASS)
	# the fields beyond the town edge, and patches of bare earth
	for i in 60:
		var p := Vector3(rng.randf_range(-148, 148), 0.01, rng.randf_range(-98, 98))
		B(p).flat(Vector2(rng.randf_range(2, 6), rng.randf_range(2, 6)), p, DIRT.lerp(GRASS, rng.randf()))
	regions.append([-148.0, -111.0, 148.0, 99.4])


func _build_streets() -> void:
	# horizontal streets
	for j in HZ.size():
		var z: float = HZ[j]
		_road(Vector2(-150, z - ROAD), Vector2(150, z + ROAD), true)
		for side in [-1.0, 1.0]:
			_sidewalk(Vector2(-150, z + side * (ROAD + WALK / 2.0)), true)
	for i in VX.size():
		var x: float = VX[i]
		var z1 := 100.0
		_road(Vector2(x - ROAD, -104), Vector2(x + ROAD, z1), false)
		for side in [-1.0, 1.0]:
			_sidewalk(Vector2(x + side * (ROAD + WALK / 2.0), -104), false)
	# crossings
	for x in VX:
		for z in HZ:
			var c := Vector3(x, 0.03, z)
			B(c).flat(Vector2(ROAD * 2 + WALK * 2, ROAD * 2 + WALK * 2), c, ASPHALT.darkened(0.05))
			for k in 5:
				for s in [-1.0, 1.0]:
					var zz: float = z + s * (ROAD + 1.2)
					B(c).flat(Vector2(0.5, 2.2), Vector3(x - 2.4 + k * 1.2, 0.045, zz), PALE.darkened(0.25))
					var xx: float = x + s * (ROAD + 1.2)
					B(c).flat(Vector2(2.2, 0.5), Vector3(xx, 0.045, z - 2.4 + k * 1.2), PALE.darkened(0.25))
	# street furniture along every sidewalk
	for z in HZ:
		var n := 0
		for x in range(-146, 147, 11):
			n += 1
			if _near_crossing(Vector2(x, z), 9.0):
				continue
			var side := 1.0 if n % 2 == 0 else -1.0
			var p := Vector2(x, z + side * (ROAD + WALK - 0.4))
			if n % 2 == 0:
				lamp(p, PI if side > 0 else 0.0)
			elif rng.randf() < 0.6:
				tree(Vector2(x + 3, z - side * (ROAD + WALK - 0.6)), rng.randf_range(0.8, 1.2))
			if n % 3 == 0:
				pole(Vector2(x + 5, z - side * (ROAD + WALK - 0.25)))
			if rng.randf() < 0.18:
				car(Vector2(x + 5.5, z + side * (ROAD - 1.1)), PI / 2.0 if side > 0 else -PI / 2.0)
			if rng.randf() < 0.12:
				manhole(Vector2(x + 2, z + rng.randf_range(-2, 2)))
	for x in VX:
		var n := 0
		for z in range(-100, 97, 11):
			n += 1
			if _near_crossing(Vector2(x, z), 9.0):
				continue
			var side := 1.0 if n % 2 == 0 else -1.0
			var p := Vector2(x + side * (ROAD + WALK - 0.4), z)
			if n % 2 == 0:
				lamp(p, -PI / 2.0 if side > 0 else PI / 2.0)
			elif rng.randf() < 0.6:
				tree(Vector2(x - side * (ROAD + WALK - 0.6), z + 3), rng.randf_range(0.8, 1.2))
			if rng.randf() < 0.18:
				car(Vector2(x + side * (ROAD - 1.1), z + 5.5), 0.0 if side > 0 else PI)
			if rng.randf() < 0.12:
				manhole(Vector2(x + rng.randf_range(-2, 2), z + 2))
	# name plates at every corner
	var vn := ["v0", "v1", "v2", "v3"]
	var hn := ["h0", "h1", "h2"]
	for i in VX.size():
		for j in HZ.size():
			var x: float = VX[i]
			var z: float = HZ[j]
			var p := Vector2(x + ROAD + WALK - 0.2, z + ROAD + WALK - 0.2)
			box(Vector3(0.08, 2.6, 0.08), Vector3(p.x, 1.3, p.y), IRON)
			box(Vector3(1.6, 0.36, 0.04), Vector3(p.x - 0.8, 2.4, p.y), Color(0.12, 0.2, 0.32))
			label(STREET_NAMES[hn[j]], Vector3(p.x - 0.8, 2.4, p.y + 0.03), 0.0, 0.0045, Color(0.95, 0.95, 0.9), 40)
			box(Vector3(0.04, 0.36, 1.6), Vector3(p.x, 2.0, p.y - 0.8), Color(0.12, 0.2, 0.32))
			label(STREET_NAMES[vn[i]], Vector3(p.x + 0.03, 2.0, p.y - 0.8), PI / 2.0, 0.0045, Color(0.95, 0.95, 0.9), 40)


func _near_crossing(p: Vector2, d: float) -> bool:
	for x in VX:
		for z in HZ:
			if absf(p.x - x) < d and absf(p.y - z) < d:
				return true
	return false


func _road(a: Vector2, b: Vector2, horiz: bool) -> void:
	var step := 20.0
	if horiz:
		var x := a.x
		while x < b.x:
			var w := minf(step, b.x - x)
			var c := Vector3(x + w / 2.0, 0.02, (a.y + b.y) / 2.0)
			B(c).flat(Vector2(w, b.y - a.y), c, ASPHALT)
			for k in range(0, int(w), 6):
				B(c).flat(Vector2(3.0, 0.16), Vector3(x + k + 1.5, 0.035, c.z), PALE.darkened(0.3))
			if rng.randf() < 0.5:
				_puddle(Vector3(c.x + rng.randf_range(-8, 8), 0.04, c.z + rng.randf_range(-3, 3)))
			x += w
	else:
		var z := a.y
		while z < b.y:
			var h := minf(step, b.y - z)
			var c := Vector3((a.x + b.x) / 2.0, 0.02, z + h / 2.0)
			B(c).flat(Vector2(b.x - a.x, h), c, ASPHALT)
			for k in range(0, int(h), 6):
				B(c).flat(Vector2(0.16, 3.0), Vector3(c.x, 0.035, z + k + 1.5), PALE.darkened(0.3))
			if rng.randf() < 0.5:
				_puddle(Vector3(c.x + rng.randf_range(-3, 3), 0.04, c.z + rng.randf_range(-8, 8)))
			z += h


func _puddle(p: Vector3) -> void:
	B(p).flat(Vector2(rng.randf_range(0.8, 2.4), rng.randf_range(0.6, 1.8)), p, Color(0.42, 0.45, 0.46))


func _sidewalk(start: Vector2, horiz: bool) -> void:
	if horiz:
		var x := -150.0
		while x < 150.0:
			var c := Vector3(x + 10, 0.07, start.y)
			B(c).box(Vector3(20, 0.14, WALK), c, PAVE)
			B(c).box(Vector3(20, 0.16, 0.2), Vector3(c.x, 0.08, start.y + (WALK / 2.0 - 0.1) * (1.0 if start.y < 0.0 else -1.0) * 0.0), PAVE)
			for k in range(0, 20, 2):
				B(c).flat(Vector2(0.05, WALK), Vector3(x + k, 0.145, start.y), PAVE.darkened(0.12))
			x += 20
	else:
		var z := -104.0
		while z < 100.0:
			var h := minf(20.0, 100.0 - z)
			var c := Vector3(start.x, 0.07, z + h / 2.0)
			B(c).box(Vector3(WALK, 0.14, h), c, PAVE)
			for k in range(0, int(h), 2):
				B(c).flat(Vector2(WALK, 0.05), Vector3(start.x, 0.145, z + k), PAVE.darkened(0.12))
			z += h


# ----------------------------------------------------------------- street things

func lamp(p: Vector2, face: float) -> void:
	var b := B(Vector3(p.x, 0, p.y))
	b.cyl(0.07, 0.1, 5.2, Vector3(p.x, 2.6, p.y), IRON, 5)
	var arm := Vector3(-sin(face), 0, -cos(face)) * -1.0
	var head := Vector3(p.x, 5.1, p.y) + Vector3(sin(face), 0, cos(face)) * 1.1
	b.box(Vector3(0.08, 0.08, 1.2), (Vector3(p.x, 5.15, p.y) + head) / 2.0, IRON, face)
	b.box(Vector3(0.36, 0.14, 0.6), head, IRON, face)
	G(head).box(Vector3(0.28, 0.04, 0.48), head - Vector3(0, 0.08, 0), Color(0.55, 0.52, 0.45), face)
	lamp_heads.append(head)
	solid_rect(p.x - 0.12, p.y - 0.12, p.x + 0.12, p.y + 0.12)
	if arm == Vector3.ZERO:
		pass


var poles: Array[Vector2] = []


func pole(p: Vector2) -> void:
	poles.append(p)
	var b := B(Vector3(p.x, 0, p.y))
	b.cyl(0.11, 0.14, 8.0, Vector3(p.x, 4.0, p.y), WOODC.darkened(0.2), 5)
	b.box(Vector3(1.6, 0.1, 0.1), Vector3(p.x, 7.4, p.y), WOODC.darkened(0.2))
	for s in [-0.7, 0.0, 0.7]:
		b.box(Vector3(0.06, 0.14, 0.06), Vector3(p.x + s, 7.52, p.y), PALE)
	solid_rect(p.x - 0.15, p.y - 0.15, p.x + 0.15, p.y + 0.15)


func tree(p: Vector2, s := 1.0, bare := false) -> void:
	var b := B(Vector3(p.x, 0, p.y))
	var h := 3.2 * s
	b.cyl(0.12 * s, 0.2 * s, h, Vector3(p.x, h / 2.0, p.y), Color(0.24, 0.19, 0.15), 5)
	if bare or rng.randf() < 0.25:
		for i in 4:
			var a := rng.randf_range(0, TAU)
			var q := Vector3(p.x + cos(a) * 0.6 * s, h * rng.randf_range(0.7, 1.0), p.y + sin(a) * 0.6 * s)
			b.box(Vector3(0.06, 1.4 * s, 0.06), q, Color(0.2, 0.16, 0.13), a)
	else:
		var leaf := Color(0.27, 0.31, 0.24).lerp(Color(0.36, 0.33, 0.24), rng.randf())
		b.blob(Vector3(1.5, 1.3, 1.5) * s, Vector3(p.x, h + 0.6 * s, p.y), leaf)
		b.blob(Vector3(1.0, 0.9, 1.0) * s, Vector3(p.x + 0.6 * s, h + 1.5 * s, p.y - 0.3 * s), leaf.lightened(0.06))
	solid_rect(p.x - 0.22 * s, p.y - 0.22 * s, p.x + 0.22 * s, p.y + 0.22 * s)


func bush(p: Vector2, s := 1.0) -> void:
	B(Vector3(p.x, 0, p.y)).blob(Vector3(0.8, 0.6, 0.8) * s, Vector3(p.x, 0.45 * s, p.y), Color(0.25, 0.29, 0.22))


func bench(p: Vector2, rot := 0.0) -> void:
	var c := Vector3(p.x, 0, p.y)
	var bb := Basis(Vector3.UP, rot)
	box(Vector3(1.8, 0.06, 0.45), c + Vector3(0, 0.45, 0), WOODC, false, rot)
	box(Vector3(1.8, 0.4, 0.05), c + bb * Vector3(0, 0.75, 0.22), WOODC, false, rot)
	for s in [-0.8, 0.8]:
		box(Vector3(0.06, 0.45, 0.45), c + bb * Vector3(s, 0.22, 0), IRON, false, rot)
	var w := 0.95
	if absf(sin(rot)) < 0.7:
		solid_rect(p.x - w, p.y - w * 0.5, p.x + w, p.y + w * 0.5)
	else:
		solid_rect(p.x - w * 0.5, p.y - w, p.x + w * 0.5, p.y + w)


func bin(p: Vector2) -> void:
	B(Vector3(p.x, 0, p.y)).cyl(0.25, 0.2, 0.8, Vector3(p.x, 0.4, p.y), Color(0.3, 0.32, 0.28), 6)
	solid_rect(p.x - 0.26, p.y - 0.26, p.x + 0.26, p.y + 0.26)


func manhole(p: Vector2) -> void:
	B(Vector3(p.x, 0, p.y)).cyl(0.4, 0.4, 0.02, Vector3(p.x, 0.04, p.y), IRON.lightened(0.1), 8)


## A parked car, generic 80s saloon. rot 0: nose towards -Z.
func car(p: Vector2, rot := 0.0, col := Color(-1, 0, 0), taxi := false) -> void:
	var c := Vector3(p.x, 0, p.y)
	var bb := Basis(Vector3.UP, rot)
	var k: Color = col if col.r >= 0.0 else [Color(0.5, 0.2, 0.17), Color(0.3, 0.36, 0.4), Color(0.6, 0.58, 0.5), Color(0.25, 0.3, 0.24), Color(0.15, 0.16, 0.18)][rng.randi() % 5]
	box(Vector3(1.7, 0.6, 4.3), c + Vector3(0, 0.6, 0), k, false, rot)
	box(Vector3(1.5, 0.5, 2.1), c + bb * Vector3(0, 1.15, 0.25), k.darkened(0.05), false, rot)
	box(Vector3(1.52, 0.4, 2.0), c + bb * Vector3(0, 1.15, 0.25), GLASS, false, rot)
	for sx in [-0.8, 0.8]:
		for sz in [-1.35, 1.35]:
			box(Vector3(0.22, 0.6, 0.6), c + bb * Vector3(sx, 0.3, sz), Color(0.06, 0.06, 0.06), false, rot)
	box(Vector3(1.6, 0.12, 0.08), c + bb * Vector3(0, 0.55, -2.17), PALE.darkened(0.4), false, rot)
	if taxi:
		box(Vector3(0.6, 0.18, 0.3), c + bb * Vector3(0, 1.5, 0.25), Color(0.9, 0.8, 0.3), false, rot)
	var hx := 0.9
	var hz := 2.2
	if absf(sin(rot)) > 0.7:
		solid_rect(p.x - hz, p.y - hx, p.x + hz, p.y + hx)
	else:
		solid_rect(p.x - hx, p.y - hz, p.x + hx, p.y + hz)


## A straight fence from a to b. kind: "picket", "plank", "iron", "concrete".
func fence(a: Vector2, b: Vector2, kind := "picket", h := 1.2, gap_at := -1.0, gap_w := 1.4) -> void:
	var d := b - a
	var L := d.length()
	if L < 0.1:
		return
	var dir := d / L
	var rot := atan2(dir.x, dir.y) + PI / 2.0
	var col: Color = {"picket": Color(0.4, 0.36, 0.3), "plank": WOODC, "iron": IRON, "concrete": Color(0.5, 0.5, 0.48)}[kind]
	var stepd: float = {"picket": 0.22, "plank": 2.0, "iron": 0.3, "concrete": 2.0}[kind]
	var t := 0.0
	while t < L:
		var mid := a + dir * (t + stepd / 2.0)
		var on_gap := gap_at >= 0.0 and absf(t + stepd / 2.0 - gap_at) < gap_w / 2.0
		if not on_gap:
			var p3 := Vector3(mid.x, h / 2.0, mid.y)
			match kind:
				"picket":
					B(p3).box(Vector3(0.1, h, 0.03), p3, col if rng.randf() > 0.1 else col.darkened(0.3), rot)
				"iron":
					B(p3).box(Vector3(0.03, h, 0.03), p3, col, rot)
				_:
					B(p3).box(Vector3(stepd - 0.04, h, 0.06 if kind == "plank" else 0.12), p3, col.darkened(rng.randf() * 0.15), rot)
		t += stepd
	# rails
	if kind in ["picket", "iron"]:
		var segs: Array = [[0.0, L]] if gap_at < 0.0 else [[0.0, gap_at - gap_w / 2.0], [gap_at + gap_w / 2.0, L]]
		for sg in segs:
			var l0: float = sg[0]
			var l1: float = sg[1]
			if l1 - l0 < 0.1:
				continue
			var m := a + dir * ((l0 + l1) / 2.0)
			for y in [h * 0.3, h * 0.8]:
				B(Vector3(m.x, y, m.y)).box(Vector3(l1 - l0, 0.06, 0.04), Vector3(m.x, y, m.y), col.darkened(0.1), rot)
	# collision
	var segs2: Array = [[0.0, L]] if gap_at < 0.0 else [[0.0, gap_at - gap_w / 2.0], [gap_at + gap_w / 2.0, L]]
	for sg in segs2:
		var p0 := a + dir * float(sg[0])
		var p1 := a + dir * float(sg[1])
		if p0.distance_to(p1) > 0.05:
			solid_rect(minf(p0.x, p1.x) - 0.06, minf(p0.y, p1.y) - 0.06, maxf(p0.x, p1.x) + 0.06, maxf(p0.y, p1.y) + 0.06)


## A building on footprint (x0,z0)-(x1,z1). sides: which facades get windows ("n","s","e","w"; n = -Z).
## roof: "flat", "gable_x", "gable_z". Returns the top height.
func building(x0: float, z0: float, x1: float, z1: float, floors: int, col: Color, roof := "flat", sides := "nsew", lit := 0.18, fh := 3.0) -> float:
	var w := x1 - x0
	var d := z1 - z0
	var h := floors * fh + 0.4
	var c := Vector3((x0 + x1) / 2.0, h / 2.0, (z0 + z1) / 2.0)
	box(Vector3(w, h, d), c, col, true)
	box(Vector3(w + 0.1, 0.5, d + 0.1), Vector3(c.x, 0.25, c.z), col.darkened(0.25))
	match roof:
		"flat":
			box(Vector3(w + 0.3, 0.3, d + 0.3), Vector3(c.x, h + 0.15, c.z), col.darkened(0.3))
		"gable_x":
			B(c).gable(Vector3(w + 0.6, minf(d * 0.45, 3.2), d + 0.8), Vector3(c.x, h, c.z), ROOF, true, col.darkened(0.1))
		"gable_z":
			B(c).gable(Vector3(w + 0.8, minf(w * 0.45, 3.2), d + 0.6), Vector3(c.x, h, c.z), ROOF, false, col.darkened(0.1))
	for f in floors:
		var y := 1.6 + f * fh
		if "s" in sides:
			_window_row(Vector3(x0, y, z1), Vector3(x1, y, z1), 0.0)
		if "n" in sides:
			_window_row(Vector3(x1, y, z0), Vector3(x0, y, z0), PI)
		if "e" in sides:
			_window_row(Vector3(x1, y, z1), Vector3(x1, y, z0), PI / 2.0)
		if "w" in sides:
			_window_row(Vector3(x0, y, z0), Vector3(x0, y, z1), -PI / 2.0)
	_lit_chance = lit
	return h


var _lit_chance := 0.18
var _house_no := 0


func _window_row(a: Vector3, b: Vector3, rot: float) -> void:
	var L := a.distance_to(b)
	var n := int(L / 3.0)
	if n < 1:
		return
	var dir := (b - a) / L
	var out := Vector3(sin(rot), 0, cos(rot))
	for i in n:
		var p := a + dir * ((i + 0.5) * L / n) + out * 0.04
		window(p, rot)


func window(p: Vector3, rot: float, w := 1.1, h := 1.4, lit := -1.0) -> void:
	var out := Vector3(sin(rot), 0, cos(rot))
	var bm := B(p)
	bm.box(Vector3(w + 0.16, h + 0.16, 0.06), p, Color(0.66, 0.64, 0.6), rot)
	var on := rng.randf() < (_lit_chance if lit < 0.0 else lit)
	if on:
		G(p).box(Vector3(w, h, 0.04), p + out * 0.03, WARM.darkened(rng.randf() * 0.35), rot)
	else:
		bm.box(Vector3(w, h, 0.04), p + out * 0.03, GLASS.lightened(rng.randf() * 0.12), rot)
		if rng.randf() < 0.4:
			bm.box(Vector3(w * 0.45, h, 0.03), p + out * 0.05 + Basis(Vector3.UP, rot) * Vector3(-w * 0.27, 0, 0), Color(0.5, 0.44, 0.38), rot)
	bm.box(Vector3(0.04, h, 0.05), p + out * 0.05, Color(0.66, 0.64, 0.6), rot)
	bm.box(Vector3(w + 0.3, 0.08, 0.2), p + out * 0.08 - Vector3(0, h / 2.0 + 0.08, 0), Color(0.5, 0.5, 0.48), rot)


func door(p: Vector3, rot: float, col := WOODC, w := 1.1, h := 2.1) -> void:
	var out := Vector3(sin(rot), 0, cos(rot))
	var c := p + Vector3(0, h / 2.0, 0) + out * 0.04
	B(c).box(Vector3(w + 0.2, h + 0.1, 0.05), c, Color(0.2, 0.18, 0.16), rot)
	B(c).box(Vector3(w, h, 0.05), c + out * 0.02, col, rot)
	B(c).box(Vector3(0.06, 0.06, 0.08), c + out * 0.05 + Basis(Vector3.UP, rot) * Vector3(w * 0.38, -0.1, 0), Color(0.6, 0.5, 0.3), rot)


## A sign board on a wall facing rot.
func wall_sign(text: String, p: Vector3, rot: float, w := 3.0, bg := Color(0.14, 0.18, 0.22), fg := Color(0.95, 0.92, 0.85), lit := false, px := 0.011) -> Label3D:
	var out := Vector3(sin(rot), 0, cos(rot))
	if lit:
		G(p).box(Vector3(w, 0.7, 0.08), p, bg, rot)
	else:
		B(p).box(Vector3(w, 0.7, 0.08), p, bg, rot)
	return label(text, p + out * 0.06, rot, px, fg, 48)


## A poster on a wall: coloured block with bold title and small line.
func poster(p: Vector3, rot: float, title: String, sub := "", bg := Color(0.6, 0.55, 0.45), w := 0.8, h := 1.1) -> void:
	var out := Vector3(sin(rot), 0, cos(rot))
	B(p).box(Vector3(w, h, 0.02), p, bg, rot)
	label(title, p + out * 0.02 + Vector3(0, h * 0.25, 0), rot, 0.0035, Color(0.08, 0.06, 0.05), 40)
	if sub != "":
		var l := label(sub, p + out * 0.02 - Vector3(0, h * 0.15, 0), rot, 0.0022, Color(0.12, 0.1, 0.08), 32)
		l.width = w / 0.0022
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func entrance(id: String, name: String, at: Vector3, room: String) -> void:
	spot(id, name, at, "door", "Увійти", {"to": room})


# ----------------------------------------------------------------- blocks

func _build_blocks() -> void:
	_block_shops()
	_block_private(0, 1, "w")
	_block_private(4, 1, "e")
	_block_hanna()
	_block_kovali()
	_block_school()
	_block_khrush(2, 1, true)
	_block_khrush(1, 2, false)
	_block_square()
	_block_church()
	_block_garages()
	_block_factory()
	_block_market()
	_block_station()
	_block_cemetery()
	_block_park()
	_block_pond()
	_block_gastronom()
	_block_south_houses()


## Inner rect of block (col, row) inside the sidewalks.
func inner(col: int, row: int) -> Rect2:
	var x0: float = COLS[col] + (EDGE if col > 0 else 2.0)
	var x1: float = COLS[col + 1] - (EDGE if col < 4 else 2.0)
	var z0: float = ROWS[row] + (EDGE if row > 0 else 0.0)
	var z1: float = ROWS[row + 1] - (EDGE if row < 3 else 1.0)
	return Rect2(x0, z0, x1 - x0, z1 - z0)


func _block_shops() -> void:
	# Тиха, south side: аптека, пошта, СКУПКА, кінотеатр «Зоря»; a courtyard behind
	var r := inner(2, 2)
	var z0 := r.position.y
	# аптека
	building(-23.0, z0, -12.5, z0 + 9.0, 2, Color(0.56, 0.6, 0.56), "flat", "nw")
	door(Vector3(-17.5, 0.14, z0), PI, Color(0.5, 0.56, 0.5), 1.3)
	wall_sign("АПТЕКА «РОМАШКА»", Vector3(-17.5, 3.0, z0 - 0.06), PI, 6.0, Color(0.2, 0.4, 0.3), Color(0.95, 0.98, 0.95), true)
	window(Vector3(-21.0, 1.5, z0 - 0.04), PI, 2.2, 1.6, 0.0)
	window(Vector3(-14.0, 1.5, z0 - 0.04), PI, 2.2, 1.6, 1.0)
	G(Vector3(-17.5, 4.5, z0)).box(Vector3(0.7, 0.7, 0.1), Vector3(-17.5, 4.6, z0 - 0.08), Color(0.3, 0.8, 0.4), PI)
	look("apteka_sign", Vector3(-14.0, 1.4, z0 - 0.6))
	entrance("in_apteka", "Аптека «Ромашка»", Vector3(-17.5, 1.1, z0 - 0.4), "apteka")
	# пошта
	building(-12.0, z0, -2.5, z0 + 10.0, 2, Color(0.55, 0.5, 0.42), "flat", "n")
	door(Vector3(-7.25, 0.14, z0), PI, Color(0.2, 0.25, 0.35), 1.3)
	wall_sign("ПОШТА", Vector3(-7.25, 3.0, z0 - 0.06), PI, 4.0, Color(0.15, 0.22, 0.4), Color(0.95, 0.9, 0.5), false)
	window(Vector3(-10.5, 1.5, z0 - 0.04), PI, 1.6, 1.6, 0.0)
	window(Vector3(-4.0, 1.5, z0 - 0.04), PI, 1.6, 1.6, 0.0)
	# blue post box on the pavement
	box(Vector3(0.5, 0.7, 0.4), Vector3(-9.0, 1.15, z0 - 0.4), Color(0.2, 0.3, 0.55), true)
	box(Vector3(0.08, 0.8, 0.08), Vector3(-9.0, 0.4, z0 - 0.4), IRON)
	look("poshta_box", Vector3(-9.0, 1.2, z0 - 0.8))
	entrance("in_poshta", "Пошта", Vector3(-7.25, 1.1, z0 - 0.4), "poshta")
	# СКУПКА — the shop itself (the same building we spend the nights in)
	building(-2.0, z0, 12.0, z0 + 12.0, 2, Color(0.4, 0.32, 0.26), "gable_x", "", 0.0)
	door(Vector3(SHOP_X, 0.14, z0), PI, Color(0.26, 0.15, 0.09), 1.2, 2.3)
	box(Vector3(14.4, 0.3, 1.6), Vector3(SHOP_X, 3.2, z0 - 0.8), Color(0.22, 0.14, 0.1))
	wall_sign("СКУПКА", Vector3(SHOP_X, 4.3, z0 - 0.08), PI, 5.0, Color(0.18, 0.1, 0.07), Color(0.95, 0.8, 0.55), true, 0.018)
	for wx in [0.6, 9.4]:
		G(Vector3(wx, 1.6, z0)).box(Vector3(3.2, 2.0, 0.04), Vector3(wx, 1.6, z0 - 0.04), Color(0.75, 0.55, 0.32), PI)
		B(Vector3(wx, 1.6, z0)).box(Vector3(3.4, 0.12, 0.3), Vector3(wx, 0.55, z0 - 0.12), Color(0.3, 0.2, 0.12), PI)
	label("ПРАЦЮЄМО ВНОЧІ", Vector3(9.4, 2.4, z0 - 0.08), PI, 0.004, Color(0.2, 0.1, 0.05), 40)
	look("shop_sign", Vector3(SHOP_X - 1.6, 1.6, z0 - 1.5))
	look("shop_window", Vector3(0.6, 1.4, z0 - 0.7))
	spot("shop_door", "Двері «Скупки»", Vector3(SHOP_X, 1.1, z0 - 0.4), "shop", "Повернутися в крамницю")
	art("shop_card", Vector3(11.5, 0.16, z0 - 1.2))
	# кінотеатр «Зоря»
	building(13.0, z0, 33.0, z0 + 20.0, 3, Color(0.5, 0.46, 0.4), "flat", "", 0.0, 3.4)
	for k in 4:
		box(Vector3(0.5, 6.5, 0.5), Vector3(15.5 + k * 5.0, 3.25, z0 - 2.4), Color(0.6, 0.58, 0.54), true)
	box(Vector3(20.5, 0.4, 3.0), Vector3(23.0, 6.7, z0 - 1.4), Color(0.58, 0.55, 0.5))
	wall_sign("ЗОРЯ", Vector3(23.0, 8.0, z0 - 0.08), PI, 7.0, Color(0.5, 0.12, 0.1), Color(1.0, 0.9, 0.6), true, 0.03)
	for dx in [-1.4, 1.4]:
		door(Vector3(23.0 + dx, 0.14, z0), PI, Color(0.3, 0.2, 0.15), 1.2, 2.4)
	poster(Vector3(16.5, 1.8, z0 - 0.05), PI, "ТУМАН НАД ОЗЕРОМ", "жахи · 16+ · сеанси 3:17", Color(0.25, 0.3, 0.32), 1.4, 2.0)
	poster(Vector3(29.5, 1.8, z0 - 0.05), PI, "ПОВЕРНЕННЯ", "драма · квитки в касі", Color(0.55, 0.45, 0.3), 1.4, 2.0)
	look("cinema_poster", Vector3(16.5, 1.6, z0 - 1.0))
	entrance("in_zorya", "Кінотеатр «Зоря»", Vector3(23.0, 1.1, z0 - 0.5), "zorya")
	# courtyard behind: boxes, crates, the shop's back door
	var back := z0 + 12.0
	for i in 6:
		box(Vector3(0.8, 0.6, 0.8), Vector3(rng.randf_range(-1.5, 11.0), 0.3 + (i % 2) * 0.6, back + 1.2 + rng.randf_range(0, 0.6)), WOODC.lightened(0.1), true)
	door(Vector3(SHOP_X, 0.0, back), 0.0, Color(0.25, 0.15, 0.1))
	look("shop_back", Vector3(3.0, 1.0, back + 2.6))
	# the rest of the block: a two-storey house row and yards
	building(-23.0, z0 + 22.0, -5.0, z0 + 32.0, 2, Color(0.55, 0.5, 0.44), "gable_x", "ns")
	building(16.0, z0 + 30.0, 33.0, r.end.y, 2, Color(0.48, 0.47, 0.44), "gable_x", "nw")
	for i in 5:
		tree(Vector2(rng.randf_range(-20, 10), rng.randf_range(z0 + 36, r.end.y - 2)), rng.randf_range(0.9, 1.3))
	fence(Vector2(-23, r.end.y - 0.5), Vector2(14, r.end.y - 0.5), "plank", 1.8)
	bench(Vector2(-10.0, z0 + 17.0), 0.0)
	bin(Vector2(-6.0, z0 + 17.0))
	# bus stop on Тиха in front of the cinema
	_bus_stop(Vector2(-1.0, -ROAD - 1.4), 0.0)


func _bus_stop(p: Vector2, rot: float) -> void:
	var c := Vector3(p.x, 0.14, p.y)
	for s in [-1.6, 1.6]:
		box(Vector3(0.08, 2.4, 0.08), c + Vector3(s, 1.2, -0.6), IRON)
	box(Vector3(3.6, 0.08, 1.6), c + Vector3(0, 2.4, 0), Color(0.3, 0.32, 0.34))
	box(Vector3(3.4, 2.0, 0.05), c + Vector3(0, 1.2, -0.65), Color(0.5, 0.55, 0.56), true)
	box(Vector3(2.6, 0.06, 0.4), c + Vector3(0, 0.5, -0.4), WOODC)
	box(Vector3(0.06, 2.6, 0.06), c + Vector3(2.2, 1.3, 0.4), IRON)
	box(Vector3(0.5, 0.5, 0.04), c + Vector3(2.2, 2.6, 0.4), Color(0.85, 0.8, 0.3))
	label("А", c + Vector3(2.2, 2.6, 0.43), 0.0, 0.01, Color(0.1, 0.1, 0.1), 48)
	poster(c + Vector3(-1.0, 1.4, -0.6), 0.0, "РОЗКЛАД", "№3 Тиха — Міст", PALE, 0.7, 0.9)
	look("bus_stop", c + Vector3(-1.0, 1.3, 0.2))
	art("bus_ticket", c + Vector3(1.2, 0.02, 0.1))
	if rot != 0.0:
		pass


func _house(x: float, z: float, facing: float, col := Color(-1, 0, 0), w := 7.0, d := 8.0, floors := 1) -> void:
	# a private house with a gable roof and a porch, the door facing `facing` (0: +Z south, PI: north)
	var k: Color = col if col.r >= 0.0 else [Color(0.6, 0.58, 0.52), Color(0.52, 0.56, 0.6), Color(0.62, 0.55, 0.42), Color(0.5, 0.46, 0.42), Color(0.58, 0.6, 0.5)][rng.randi() % 5]
	var vertical := absf(sin(facing)) > 0.7
	var hw := (d if vertical else w) / 2.0
	var hd := (w if vertical else d) / 2.0
	var roof := "gable_z" if vertical else "gable_x"
	building(x - hw, z - hd, x + hw, z + hd, floors, k, roof, "nsew", 0.25)
	var out := Vector3(sin(facing), 0, cos(facing))
	var front := Vector3(x, 0, z) + out * (hd if not vertical else hw)
	door(front + Basis(Vector3.UP, facing) * Vector3(1.6, 0, 0), facing, WOODC.lightened(rng.randf() * 0.2))
	box(Vector3(1.8, 0.3, 1.2), front + out * 0.6 + Basis(Vector3.UP, facing) * Vector3(1.6, 0.15, 0), Color(0.45, 0.44, 0.42), false, facing)
	# chimney
	box(Vector3(0.5, 1.4, 0.5), Vector3(x + hw * 0.5, floors * 3.0 + 1.8, z), BRICK)
	# house number by the door
	_house_no += 1
	var plate := front + out * 0.06 + Basis(Vector3.UP, facing) * Vector3(0.2, 2.2, 0)
	B(plate).box(Vector3(0.5, 0.3, 0.03), plate, Color(0.15, 0.25, 0.4), facing)
	label(str(_house_no * 2 + (1 if facing == 0.0 else 0)), plate + out * 0.02, facing, 0.006, PALE, 40)


func _plot(x0: float, z0: float, x1: float, z1: float, front: String, house := true) -> Vector2:
	# a fenced yard; front side faces the street; returns the gate position
	var facing: float = {"n": PI, "s": 0.0, "e": PI / 2.0, "w": -PI / 2.0}[front]
	var kind: String = ["picket", "plank", "picket", "iron"][rng.randi() % 4]
	var gate := Vector2()
	match front:
		"n":
			gate = Vector2((x0 + x1) / 2.0 + 2.5, z0)
			fence(Vector2(x0, z0), Vector2(x1, z0), kind, 1.3, gate.x - x0)
		"s":
			gate = Vector2((x0 + x1) / 2.0 + 2.5, z1)
			fence(Vector2(x0, z1), Vector2(x1, z1), kind, 1.3, gate.x - x0)
		"e":
			gate = Vector2(x1, (z0 + z1) / 2.0 + 2.5)
			fence(Vector2(x1, z0), Vector2(x1, z1), kind, 1.3, gate.y - z0)
		"w":
			gate = Vector2(x0, (z0 + z1) / 2.0 + 2.5)
			fence(Vector2(x0, z0), Vector2(x0, z1), kind, 1.3, gate.y - z0)
	# side fences (plain)
	if front in ["n", "s"]:
		fence(Vector2(x0, z0), Vector2(x0, z1), "plank", 1.4)
	else:
		fence(Vector2(x0, z0), Vector2(x1, z0), "plank", 1.4)
	if house:
		var cx := (x0 + x1) / 2.0
		var cz := (z0 + z1) / 2.0
		var off: Vector2 = {"n": Vector2(0, -2.0), "s": Vector2(0, 2.0), "e": Vector2(2.0, 0), "w": Vector2(-2.0, 0)}[front]
		_house(cx + off.x, cz + off.y, facing)
		# garden beds and a shed at the back
		var back := -off * 2.4
		for i in 3:
			var bp := Vector3(cx + back.x + rng.randf_range(-3, 3), 0.06, cz + back.y + rng.randf_range(-1.5, 1.5))
			B(bp).box(Vector3(2.4, 0.12, 0.8), bp, DIRT.darkened(0.2))
		if rng.randf() < 0.6:
			box(Vector3(2.0, 2.0, 2.0), Vector3(x0 + 1.8, 1.0, (z1 - 1.8) if front == "n" else (z0 + 1.8)), WOODC.darkened(0.1), true)
		if rng.randf() < 0.5:
			tree(Vector2(x1 - 2.0, (z0 + z1) / 2.0 + rng.randf_range(-3, 3)), rng.randf_range(0.8, 1.1), rng.randf() < 0.4)
	return gate


func _block_private(col: int, row: int, tag: String) -> void:
	var r := inner(col, row)
	var x0 := r.position.x
	var x1 := r.end.x
	var z0 := r.position.y
	var z1 := r.end.y
	# yards face north and south streets in two rows
	var w := (x1 - x0) / floorf((x1 - x0) / 15.0)
	var mid := (z0 + z1) / 2.0
	var x := x0
	var i := 0
	while x + w <= x1 + 0.1:
		_plot(x, z0, x + w, mid - 0.5, "n")
		_plot(x, mid + 0.5, x + w, z1, "s")
		x += w
		i += 1
	# a dog house and a well in two of the yards
	var dh := Vector3(x0 + 4.0, 0, z0 + 4.0)
	box(Vector3(1.0, 0.8, 1.2), dh + Vector3(0, 0.4, 0), WOODC, true)
	B(dh).gable(Vector3(1.2, 0.5, 1.4), dh + Vector3(0, 0.8, 0), ROOF, true)
	look("dog_house", dh + Vector3(0, 0.6, -1.0))
	var wl := Vector3(x1 - 5.0, 0, z1 - 4.0)
	B(wl).cyl(0.7, 0.7, 0.9, wl + Vector3(0, 0.45, 0), Color(0.5, 0.48, 0.44), 8)
	B(wl).box(Vector3(1.6, 0.08, 0.08), wl + Vector3(0, 1.8, 0), WOODC)
	for s in [-0.75, 0.75]:
		B(wl).box(Vector3(0.08, 1.8, 0.08), wl + Vector3(s, 0.9, 0), WOODC)
	solid_rect(wl.x - 0.75, wl.z - 0.75, wl.x + 0.75, wl.z + 0.75)
	look("well", wl + Vector3(0, 0.8, -1.1))
	if tag == "w":
		art("glove", Vector3(x0 + 2.0, 1.25, z0 - 0.1))
		look("edge_sign", Vector3(-146.0, 1.4, 1.5))
		_edge_sign(Vector2(-146.5, -5.5), PI / 2.0)
	else:
		_edge_sign(Vector2(146.5, 5.5), -PI / 2.0)
		look("car_wreck", Vector3(x1 - 3.0, 1.0, z0 - 4.5))


func _edge_sign(p: Vector2, rot: float) -> void:
	for s in [-1.0, 1.0]:
		box(Vector3(0.1, 2.2, 0.1), Vector3(p.x, 1.1, p.y + s * 1.2), IRON)
	box(Vector3(0.06, 1.0, 2.8), Vector3(p.x, 2.3, p.y), Color(0.15, 0.3, 0.45))
	label("СИВИЙ ЯР", Vector3(p.x + 0.05 * signf(sin(rot)), 2.4, p.y), rot, 0.008, Color(0.95, 0.95, 0.9), 48)
	label("лишайтеся", Vector3(p.x + 0.05 * signf(sin(rot)), 2.0, p.y), rot, 0.004, Color(0.95, 0.95, 0.9), 40)


func _block_hanna() -> void:
	# Ганна's two-storey house, the nursery window open on the first floor
	var r := inner(0, 2)
	var x0 := r.position.x
	var z0 := r.position.y
	_plot(x0, z0, x0 + 18.0, z0 + 22.0, "n", false)
	building(x0 + 4.0, z0 + 6.0, x0 + 14.0, z0 + 14.0, 2, Color(0.58, 0.52, 0.45), "gable_x", "nsew", 0.1)
	door(Vector3(x0 + 7.0, 0.0, z0 + 6.0), PI, Color(0.35, 0.25, 0.2))
	# the open nursery window: dark, a curtain hanging out
	var wp := Vector3(x0 + 11.5, 4.6, z0 + 5.94)
	B(wp).box(Vector3(1.3, 1.5, 0.08), wp, Color(0.02, 0.02, 0.02), PI)
	B(wp).box(Vector3(0.5, 1.6, 0.04), wp + Vector3(0.5, -0.1, -0.25), PALE, 0.4)
	look("hanna_window", Vector3(x0 + 11.0, 1.4, z0 + 2.5))
	bench(Vector2(x0 + 3.0, z0 - 1.2), 0.0)
	look("hanna_bench", Vector3(x0 + 3.0, 0.8, z0 - 2.0))
	entrance("in_hanna", "Будинок Ганни", Vector3(x0 + 7.0, 1.1, z0 + 5.6), "hanna")
	art("ball", Vector3(x0 + 15.5, 0.12, z0 + 1.0))
	# swing in the yard
	var sw := Vector3(x0 + 15.0, 0, z0 + 10.0)
	for s in [-0.8, 0.8]:
		box(Vector3(0.1, 2.4, 0.1), sw + Vector3(s, 1.2, 0), IRON)
	box(Vector3(1.8, 0.1, 0.1), sw + Vector3(0, 2.4, 0), IRON)
	solid_rect(sw.x - 0.9, sw.z - 0.3, sw.x + 0.9, sw.z + 0.3)
	_swing(sw + Vector3(0, 2.35, 0))
	# the rest of the block: more yards
	var x := x0 + 19.0
	while x + 14.0 <= r.end.x + 0.1:
		_plot(x, z0, x + 14.0, z0 + 22.0, "n")
		x += 14.0
	x = x0
	while x + 14.0 <= r.end.x + 0.1:
		_plot(x, z0 + 24.0, x + 14.0, r.end.y, "s")
		x += 14.0


func _swing(top: Vector3) -> void:
	var pivot := Node3D.new()
	pivot.position = top
	add_child(pivot)
	for s in [-0.3, 0.3]:
		Gfx.box(pivot, Vector3(0.02, 1.6, 0.02), Vector3(s, -0.8, 0), IRON)
	Gfx.box(pivot, Vector3(0.7, 0.05, 0.3), Vector3(0, -1.6, 0), WOODC)
	swings.append(pivot)


func _block_kovali() -> void:
	# the Koval house from the guitar memory, forty years older; the garage door rusted shut
	var r := inner(4, 2)
	var x0 := r.position.x
	var z0 := r.position.y
	_plot(x0, z0, r.end.x, z0 + 26.0, "n", false)
	building(x0 + 3.0, z0 + 6.0, x0 + 17.0, z0 + 16.0, 2, Color(0.5, 0.52, 0.5), "gable_x", "nsew", 0.0)
	door(Vector3(x0 + 6.0, 0.0, z0 + 6.0), PI, Color(0.3, 0.3, 0.28))
	# garage
	building(x0 + 19.0, z0 + 6.0, x0 + 26.0, z0 + 14.0, 1, Color(0.45, 0.44, 0.42), "flat", "", 0.0)
	B(Vector3(x0 + 22.5, 1.2, z0 + 6.0)).box(Vector3(5.0, 2.4, 0.06), Vector3(x0 + 22.5, 1.2, z0 + 5.96), Color(0.42, 0.25, 0.18), PI)
	label("К + Н", Vector3(x0 + 21.0, 1.6, z0 + 5.9), PI, 0.01, Color(0.9, 0.9, 0.85), 48)
	label("СІРИЙ СІЧЕНЬ", Vector3(x0 + 23.6, 0.8, z0 + 5.9), PI, 0.005, Color(0.85, 0.85, 0.8), 40)
	look("kovali_garage", Vector3(x0 + 22.5, 1.2, z0 + 4.8))
	art("drumstick", Vector3(x0 + 25.5, 0.06, z0 + 5.0))
	box(Vector3(0.4, 0.5, 0.3), Vector3(x0 + 4.0, 1.1, z0 - 0.3), Color(0.25, 0.32, 0.3), true)
	look("kovali_mail", Vector3(x0 + 4.0, 1.1, z0 - 1.0))
	entrance("in_kovali", "Будинок Ковалів", Vector3(x0 + 6.0, 1.1, z0 + 5.6), "kovali")
	var x := x0
	while x + 15.0 <= r.end.x + 0.1:
		_plot(x, z0 + 28.0, x + 15.5, r.end.y, "s")
		x += 15.5


func _block_school() -> void:
	var r := inner(1, 1)
	var x0 := r.position.x
	var z0 := r.position.y
	fence(Vector2(x0, z0), Vector2(r.end.x, z0), "iron", 1.6, 18.0, 3.0)
	fence(Vector2(x0, z0), Vector2(x0, r.end.y), "iron", 1.6)
	fence(Vector2(r.end.x, z0), Vector2(r.end.x, r.end.y), "iron", 1.6, 30.0, 3.0)
	fence(Vector2(x0, r.end.y), Vector2(r.end.x, r.end.y), "iron", 1.6, 40.0, 3.0)
	# main building, three floors, U-shape
	building(x0 + 6.0, z0 + 8.0, x0 + 46.0, z0 + 20.0, 3, Color(0.62, 0.56, 0.46), "flat", "nsew", 0.08)
	building(x0 + 6.0, z0 + 20.0, x0 + 14.0, z0 + 34.0, 3, Color(0.62, 0.56, 0.46), "flat", "ew", 0.05)
	door(Vector3(x0 + 26.0, 0.0, z0 + 8.0), PI, Color(0.4, 0.3, 0.2), 2.0, 2.4)
	box(Vector3(5.0, 0.2, 2.5), Vector3(x0 + 26.0, 2.9, z0 + 6.8), Color(0.5, 0.5, 0.48))
	wall_sign("ШКОЛА № 2", Vector3(x0 + 26.0, 3.6, z0 + 7.94), PI, 5.0, Color(0.2, 0.25, 0.35), PALE)
	look("school_door", Vector3(x0 + 26.0, 1.2, z0 + 6.5))
	# notice board
	box(Vector3(2.0, 1.2, 0.1), Vector3(x0 + 20.0, 1.4, z0 + 4.0), WOODC, true)
	poster(Vector3(x0 + 20.0, 1.45, z0 + 3.93), PI, "ШКІЛЬНИЙ ВЕЧІР", "виступає гурт «Сірий Січень»", PALE, 1.8, 1.0)
	look("school_board", Vector3(x0 + 20.0, 1.3, z0 + 2.8))
	art("diary_page", Vector3(x0 + 22.0, 0.04, z0 + 5.2))
	art("badge", Vector3(x0 + 31.0, 0.04, z0 + 3.0))
	# flag pole and a stadium with goals
	box(Vector3(0.1, 8.0, 0.1), Vector3(x0 + 34.0, 4.0, z0 + 4.0), IRON, true)
	var st := Vector3(x0 + 40.0, 0.02, z0 + 46.0)
	B(st).flat(Vector2(40.0, 22.0), st, GRASS.lightened(0.05))
	for s in [-1.0, 1.0]:
		var g := st + Vector3(s * 18.0, 0, 0)
		box(Vector3(0.1, 2.0, 0.1), g + Vector3(0, 1.0, -2.5), PALE)
		box(Vector3(0.1, 2.0, 0.1), g + Vector3(0, 1.0, 2.5), PALE)
		box(Vector3(0.1, 0.1, 5.0), g + Vector3(0, 2.0, 0), PALE)
	B(st).flat(Vector2(0.2, 22.0), st + Vector3(0, 0.01, 0), PALE.darkened(0.2))
	box(Vector3(4.0, 2.0, 0.2), Vector3(st.x, 2.6, st.z - 12.0), Color(0.15, 0.15, 0.15), true)
	label("3 : 17", Vector3(st.x, 2.6, st.z - 11.88), 0.0, 0.02, Color(0.9, 0.6, 0.3), 48)
	look("stadium", Vector3(st.x, 1.4, st.z - 9.5))
	art("whistle", Vector3(st.x - 6.0, 0.04, st.z + 4.0))
	for i in 6:
		tree(Vector2(x0 + 4.0 + i * 7.0, r.end.y - 3.0), 1.1)


func _block_khrush(col: int, row: int, open_flat: bool) -> void:
	var r := inner(col, row)
	var x0 := r.position.x
	var z0 := r.position.y
	var x1 := r.end.x
	var z1 := r.end.y
	# one long five-storey block along the north street, entrances to the courtyard
	var bz0 := z0 + 3.0
	var bz1 := bz0 + 12.0
	var bx0 := x0 + 4.0
	var bx1 := x1 - 4.0
	building(bx0, bz0, bx1, bz1, 5, PANEL.darkened(rng.randf() * 0.1), "flat", "nsew", 0.22, 2.8)
	# panel seams
	for k in range(int(bx0) + 3, int(bx1), 3):
		B(Vector3(k, 7, bz1)).box(Vector3(0.05, 14.2, 0.04), Vector3(k, 7.1, bz1 + 0.02), PANEL.darkened(0.25))
	# balconies on the street side, laundry on some
	var n := 0
	for x in range(int(bx0) + 3, int(bx1) - 2, 6):
		for f in range(1, 5):
			var y := 1.0 + f * 2.8
			box(Vector3(2.6, 0.12, 1.0), Vector3(x, y, bz0 - 0.5), PANEL.darkened(0.15))
			box(Vector3(2.6, 0.9, 0.06), Vector3(x, y + 0.5, bz0 - 1.0), PANEL.darkened(0.05 + rng.randf() * 0.2))
			n += 1
			if n % 5 == 0:
				for k in 3:
					box(Vector3(0.5, 0.6, 0.02), Vector3(x - 0.8 + k * 0.8, y + 1.3, bz0 - 0.9), [PALE, Color(0.6, 0.4, 0.4), Color(0.4, 0.45, 0.6)][k])
	# entrances on the courtyard side
	var ents := 4
	for e in ents:
		var ex := bx0 + (e + 0.5) * (bx1 - bx0) / ents
		door(Vector3(ex, 0.0, bz1), 0.0, Color(0.3, 0.35, 0.32), 1.2)
		box(Vector3(2.4, 0.15, 1.6), Vector3(ex, 2.6, bz1 + 0.8), PANEL.darkened(0.2))
		label("під'їзд %d" % (e + 1), Vector3(ex, 2.35, bz1 + 0.03), 0.0, 0.004, PALE, 40)
		bench(Vector2(ex + 2.4, bz1 + 2.4), 0.0)
	var flat_door := Vector3(bx0 + 1.5 * (bx1 - bx0) / ents, 1.1, bz1 + 0.4)
	if open_flat:
		entrance("in_flat", "Прочинені двері під'їзду", flat_door, "flat")
		art("lighter", Vector3(flat_door.x + 2.4, 0.5, bz1 + 2.4))
	else:
		art("tin_soldier", Vector3(x0 + 18.4, 0.32, bz1 + 12.4))
	# courtyard: playground, sandbox, laundry lines, bins, a garage or two
	var cz := bz1 + 12.0
	var sb := Vector3(x0 + 18.0, 0, cz)
	for s in [Vector3(-1.5, 0, 0), Vector3(1.5, 0, 0), Vector3(0, 0, -1.5), Vector3(0, 0, 1.5)]:
		box(Vector3(3.2 if s.z != 0 else 0.15, 0.3, 0.15 if s.z != 0 else 3.2), sb + s + Vector3(0, 0.15, 0), WOODC.lightened(0.1))
	B(sb).flat(Vector2(2.9, 2.9), sb + Vector3(0, 0.2, 0), Color(0.6, 0.55, 0.42))
	solid_rect(sb.x - 1.6, sb.z - 1.6, sb.x + 1.6, sb.z + 1.6)
	look("sandbox", sb + Vector3(0, 0.4, -2.2))
	var sw := Vector3(x0 + 26.0, 0, cz)
	for s in [-1.0, 1.0]:
		box(Vector3(0.1, 2.6, 0.1), sw + Vector3(s, 1.3, 0), Color(0.5, 0.3, 0.2))
	box(Vector3(2.2, 0.1, 0.1), sw + Vector3(0, 2.6, 0), Color(0.5, 0.3, 0.2))
	solid_rect(sw.x - 1.1, sw.z - 0.25, sw.x + 1.1, sw.z + 0.25)
	_swing(sw + Vector3(0, 2.55, 0))
	look("playground", sw + Vector3(0, 1.0, -1.6))
	# slide
	box(Vector3(0.8, 2.0, 0.8), Vector3(x0 + 32.0, 1.0, cz), Color(0.4, 0.42, 0.5), true)
	box(Vector3(0.6, 0.06, 3.2), Vector3(x0 + 32.0, 1.0, cz + 1.8), PALE.darkened(0.2), false, 0.0)
	# laundry lines
	for i in 2:
		var lx := x0 + 44.0 + i * 6.0
		box(Vector3(0.08, 2.2, 0.08), Vector3(lx, 1.1, cz - 3.0), IRON, true)
		box(Vector3(0.08, 2.2, 0.08), Vector3(lx, 1.1, cz + 3.0), IRON, true)
		box(Vector3(0.02, 0.02, 6.0), Vector3(lx, 2.1, cz), PALE)
		for k in 4:
			box(Vector3(0.04, 0.8, 0.6), Vector3(lx, 1.65, cz - 2.2 + k * 1.4), [PALE, Color(0.6, 0.6, 0.7), Color(0.7, 0.5, 0.5), PALE.darkened(0.2)][k])
	look("laundry", Vector3(x0 + 44.0, 1.4, cz + 3.8))
	# bins
	for k in 3:
		box(Vector3(1.4, 1.1, 1.0), Vector3(x1 - 6.0 - k * 1.6, 0.55, z1 - 4.0), Color(0.3, 0.38, 0.3), true)
	# ground-floor flat with the TV on
	look("tv_window", Vector3(bx0 + 6.0, 1.4, bz1 + 1.4))
	for i in 5:
		tree(Vector2(x0 + 6.0 + i * 12.0, z1 - 2.0), rng.randf_range(0.9, 1.3))
	if col == 1:
		art("chalk", Vector3(x0 + 12.0, 0.03, cz + 4.0))
		for k in 8:
			B(Vector3(x0 + 12, 0, cz)).flat(Vector2(0.9, 0.9), Vector3(x0 + 10.0 + (k % 2) * 1.0, 0.025, cz + 6.0 + k * 0.9), PALE.darkened(0.35))


func _block_square() -> void:
	var r := inner(3, 1)
	var c := Vector3(r.get_center().x, 0, r.get_center().y)
	# paving
	B(c).box(Vector3(r.size.x, 0.12, r.size.y), c + Vector3(0, 0.06, 0), PAVE.lightened(0.05))
	for i in range(-6, 7):
		B(c).flat(Vector2(r.size.x, 0.05), c + Vector3(0, 0.125, i * 4.0), PAVE.darkened(0.1))
	# clock tower in the middle
	var tw := c + Vector3(0, 0, -6.0)
	box(Vector3(4.0, 14.0, 4.0), tw + Vector3(0, 7.0, 0), BRICK.lightened(0.05), true)
	box(Vector3(4.6, 0.4, 4.6), tw + Vector3(0, 14.2, 0), BRICK.darkened(0.2))
	B(tw).cyl(0.0, 3.0, 4.0, tw + Vector3(0, 16.4, 0), ROOF, 4)
	for face in [0.0, PI, PI / 2.0, -PI / 2.0]:
		var out := Vector3(sin(face), 0, cos(face))
		var cl := Gfx.clock(self, tw + Vector3(0, 11.5, 0) + out * 2.05, 1.2)
		cl.rotation.y = face
		var mh := cl.get_child(cl.get_child_count() - 2) as Node3D
		clock_hands.append(mh)
		if face == 0.0:
			door(tw + out * 2.0, face, Color(0.25, 0.18, 0.12))
	look("clock_tower", tw + Vector3(0, 1.4, 3.4))
	# fountain
	var fn := c + Vector3(0, 0, 12.0)
	B(fn).cyl(4.0, 4.2, 0.7, fn + Vector3(0, 0.45, 0), Color(0.55, 0.54, 0.5), 12)
	B(fn).cyl(3.6, 3.6, 0.1, fn + Vector3(0, 0.75, 0), Color(0.3, 0.3, 0.28), 12)
	B(fn).cyl(0.4, 0.6, 2.2, fn + Vector3(0, 1.6, 0), Color(0.55, 0.54, 0.5), 6)
	B(fn).cyl(1.2, 0.3, 0.4, fn + Vector3(0, 2.8, 0), Color(0.55, 0.54, 0.5), 8)
	solid_rect(fn.x - 3.9, fn.z - 3.9, fn.x + 3.9, fn.z + 3.9)
	look("fountain", fn + Vector3(0, 0.8, -4.6))
	art("coin_85", fn + Vector3(-3.0, 0.82, -1.8))
	# kiosk
	var ks := c + Vector3(-22.0, 0, 18.0)
	box(Vector3(3.0, 2.6, 2.4), ks + Vector3(0, 1.3, 0), Color(0.4, 0.5, 0.45), true)
	box(Vector3(3.4, 0.2, 2.8), ks + Vector3(0, 2.7, 0), Color(0.3, 0.35, 0.32))
	G(ks).box(Vector3(2.4, 0.9, 0.04), ks + Vector3(0, 1.6, -1.22), WARM.darkened(0.4))
	wall_sign("ПРЕСА", ks + Vector3(0, 2.95, -1.25), PI, 2.4, Color(0.6, 0.2, 0.15), PALE)
	look("kiosk", ks + Vector3(0, 1.3, -2.0))
	# payphone
	var pp := c + Vector3(-26.0, 0, 6.0)
	box(Vector3(1.1, 2.3, 1.1), pp + Vector3(0, 1.15, 0), Color(0.55, 0.2, 0.15), true)
	B(pp).box(Vector3(0.9, 1.4, 0.04), pp + Vector3(0, 1.3, 0.56), GLASS.lightened(0.1))
	label("ТАКСОФОН", pp + Vector3(0, 2.15, 0.57), 0.0, 0.0035, PALE, 40)
	spot("payphone", "Таксофон", pp + Vector3(0, 1.2, 1.0), "phone", "Зняти трубку")
	# empty pedestal, honour board, benches, flowerbeds
	var pd := c + Vector3(20.0, 0, 6.0)
	box(Vector3(2.0, 2.4, 2.0), pd + Vector3(0, 1.2, 0), Color(0.5, 0.5, 0.48), true)
	look("monument", pd + Vector3(0, 1.4, 1.8))
	var hb := c + Vector3(22.0, 0, 22.0)
	box(Vector3(6.0, 2.4, 0.2), hb + Vector3(0, 1.6, 0), Color(0.5, 0.15, 0.12), true)
	for k in 6:
		B(hb).box(Vector3(0.6, 0.8, 0.02), hb + Vector3(-2.5 + k, 1.8, -0.11), PALE)
	label("ДОШКА ПОШАНИ", hb + Vector3(0, 2.55, -0.11), PI, 0.005, Color(0.95, 0.85, 0.5), 40)
	look("honour_board", hb + Vector3(0, 1.4, -1.2))
	for k in 4:
		bench(Vector2(c.x - 12.0 + k * 8.0, c.z + 24.0), 0.0)
	for k in 4:
		var fb := c + Vector3(-12.0 + k * 8.0, 0, -20.0)
		box(Vector3(5.0, 0.4, 1.6), fb + Vector3(0, 0.2, 0), Color(0.5, 0.48, 0.45), true)
		B(fb).flat(Vector2(4.8, 1.4), fb + Vector3(0, 0.41, 0), DIRT)
	for k in 6:
		tree(Vector2(r.position.x + 3.0, r.position.y + 4.0 + k * 10.0), 1.2)
		tree(Vector2(r.end.x - 3.0, r.position.y + 4.0 + k * 10.0), 1.2)


func _block_church() -> void:
	var r := inner(3, 2)
	var x0 := r.position.x
	var z0 := r.position.y
	fence(Vector2(x0, z0), Vector2(x0 + 40.0, z0), "iron", 1.6, 20.0, 3.0)
	fence(Vector2(x0, z0), Vector2(x0, z0 + 34.0), "iron", 1.6)
	fence(Vector2(x0 + 40.0, z0), Vector2(x0 + 40.0, z0 + 34.0), "iron", 1.6)
	fence(Vector2(x0, z0 + 34.0), Vector2(x0 + 40.0, z0 + 34.0), "iron", 1.6)
	var c := Vector3(x0 + 20.0, 0, z0 + 20.0)
	box(Vector3(10.0, 8.0, 16.0), c + Vector3(0, 4.0, 0), PALE.darkened(0.1), true)
	B(c).gable(Vector3(10.6, 3.5, 16.4), c + Vector3(0, 8.0, 0), Color(0.3, 0.36, 0.32), false)
	box(Vector3(5.0, 13.0, 5.0), c + Vector3(0, 6.5, -9.5), PALE.darkened(0.1), true)
	B(c).cyl(1.6, 1.8, 1.0, c + Vector3(0, 13.5, -9.5), Color(0.3, 0.36, 0.32), 8)
	B(c).blob(Vector3(1.8, 2.2, 1.8), c + Vector3(0, 15.4, -9.5), Color(0.62, 0.56, 0.35), 8)
	B(c).box(Vector3(0.12, 2.0, 0.12), c + Vector3(0, 18.4, -9.5), Color(0.7, 0.6, 0.35))
	B(c).box(Vector3(1.0, 0.12, 0.12), c + Vector3(0, 18.8, -9.5), Color(0.7, 0.6, 0.35))
	B(c).blob(Vector3(1.2, 1.5, 1.2), c + Vector3(0, 10.6, 3.0), Color(0.62, 0.56, 0.35), 8)
	door(c + Vector3(0, 0, -12.0), PI, Color(0.35, 0.22, 0.12), 1.8, 2.8)
	for k in 3:
		window(c + Vector3(5.04, 4.5, -4.0 + k * 4.0), PI / 2.0, 0.9, 2.2, 1.0)
		window(c + Vector3(-5.04, 4.5, -4.0 + k * 4.0), -PI / 2.0, 0.9, 2.2, 1.0)
	look("church_door", c + Vector3(0, 1.4, -13.2))
	art("candle", c + Vector3(1.6, 0.05, -12.8))
	art("belfry_key", c + Vector3(-2.6, 1.3, -12.05))
	for i in 6:
		tree(Vector2(x0 + 4.0 + (i % 3) * 16.0, z0 + 4.0 + (i / 3) * 26.0), 1.3)
	# library on the other half of the block
	building(x0 + 44.0, z0 + 2.0, r.end.x - 2.0, z0 + 16.0, 2, Color(0.6, 0.5, 0.4), "gable_x", "nsew", 0.3)
	var lx := (x0 + 44.0 + r.end.x - 2.0) / 2.0
	door(Vector3(lx, 0.0, z0 + 2.0), PI, Color(0.35, 0.25, 0.15), 1.4)
	wall_sign("БІБЛІОТЕКА", Vector3(lx, 3.0, z0 + 1.94), PI, 4.5, Color(0.3, 0.2, 0.15), PALE)
	poster(Vector3(lx + 3.0, 1.5, z0 + 1.96), PI, "ПОВЕРНІТЬ КНИЖКИ", "до 17 березня", PALE, 0.9, 1.1)
	look("library_board", Vector3(lx + 3.0, 1.4, z0 + 0.8))
	entrance("in_library", "Бібліотека", Vector3(lx, 1.1, z0 + 1.6), "library")
	building(x0 + 44.0, z0 + 30.0, r.end.x - 2.0, r.end.y, 3, Color(0.5, 0.48, 0.45), "flat", "nsew", 0.2)


func _block_garages() -> void:
	var r := inner(0, 0)
	var x0 := r.position.x
	var z0 := r.position.y
	for row in 2:
		var gz := z0 + 3.0 + row * 13.0
		for i in 12:
			var gx := x0 + 2.0 + i * 3.6
			if gx + 3.4 > r.end.x:
				break
			box(Vector3(3.4, 2.6, 6.0), Vector3(gx + 1.7, 1.3, gz + 3.0), Color(0.48, 0.46, 0.43).darkened(rng.randf() * 0.1), true)
			box(Vector3(3.6, 0.15, 6.3), Vector3(gx + 1.7, 2.68, gz + 3.0), ROOF.darkened(0.2))
			var dc: Color = [Color(0.3, 0.38, 0.32), Color(0.42, 0.25, 0.18), Color(0.3, 0.32, 0.4), Color(0.25, 0.25, 0.25)][rng.randi() % 4]
			var dz := gz + 6.04 if row == 0 else gz - 0.04
			var rot := 0.0 if row == 0 else PI
			B(Vector3(gx + 1.7, 1.1, dz)).box(Vector3(2.8, 2.2, 0.05), Vector3(gx + 1.7, 1.1, dz), dc, rot)
			if row == 0 and i == 5:
				# the open one: a car on bricks, an amplifier and wires
				B(Vector3(gx + 1.7, 1.1, dz)).box(Vector3(2.8, 2.2, 0.06), Vector3(gx + 1.7, 1.1, dz + 0.01), Color(0.03, 0.03, 0.03))
				look("garage_open", Vector3(gx + 1.7, 1.2, dz + 1.2))
				art("cassette_bs", Vector3(gx + 0.6, 0.05, dz + 0.7))
			if row == 1 and i == 2:
				label("К + Н. ГУРТ НАЗАВЖДИ", Vector3(gx + 1.7, 2.0, dz - 0.04), PI, 0.0045, Color(0.85, 0.85, 0.8), 40)
				look("garage_graffiti", Vector3(gx + 1.7, 1.4, dz - 1.2))
	for i in 3:
		car(Vector2(x0 + 6.0 + i * 12.0, z0 + 11.5), PI / 2.0)


func _block_factory() -> void:
	var r1 := inner(1, 0)
	var r2 := inner(2, 0)
	var x0 := r1.position.x
	var x1 := r2.end.x
	var z0 := r1.position.y
	var z1 := r1.end.y
	# the street between the two blocks is closed off by the factory wall
	fence(Vector2(x0, z1), Vector2(-10.0, z1), "concrete", 2.6)
	fence(Vector2(-4.0, z1), Vector2(x1, z1), "concrete", 2.6)
	fence(Vector2(x0, z0 - 2.0), Vector2(x0, z1), "concrete", 2.6)
	fence(Vector2(x1, z0 - 2.0), Vector2(x1, z1), "concrete", 2.6)
	# gate and the checkpoint
	for s in [-10.0, -4.0]:
		box(Vector3(0.6, 3.6, 0.6), Vector3(s, 1.8, z1), BRICK, true)
	B(Vector3(-7, 3.6, z1)).box(Vector3(6.6, 0.8, 0.2), Vector3(-7.0, 3.8, z1), Color(0.3, 0.32, 0.36))
	label("СИВОЯРСЬКИЙ ЗАВОД ЗБВ", Vector3(-7.0, 3.8, z1 + 0.12), 0.0, 0.006, PALE, 40)
	box(Vector3(3.6, 2.4, 2.4), Vector3(-13.0, 1.2, z1 - 1.4), Color(0.5, 0.5, 0.46), true)
	look("factory_gate", Vector3(-7.0, 1.4, z1 + 1.5))
	art("pass_0317", Vector3(-11.6, 0.05, z1 + 0.6))
	# shop hangars, a chimney, a water tower, tanks
	building(x0 + 4.0, z0 + 2.0, x0 + 40.0, z0 + 18.0, 3, BRICK, "gable_x", "s", 0.1, 3.6)
	building(-26.0, z0 + 2.0, 20.0, z0 + 14.0, 2, PANEL.darkened(0.15), "flat", "s", 0.12, 4.0)
	var ch := Vector3(26.0, 0, z0 + 8.0)
	B(ch).cyl(1.3, 2.2, 42.0, ch + Vector3(0, 21.0, 0), BRICK.darkened(0.1), 8)
	for k in 3:
		B(ch).cyl(1.55 - k * 0.15, 1.55 - k * 0.15, 0.6, ch + Vector3(0, 30.0 + k * 4.0, 0), PALE.darkened(0.3), 8)
	solid_rect(ch.x - 2.2, ch.z - 2.2, ch.x + 2.2, ch.z + 2.2)
	look("chimney", ch + Vector3(0, 1.4, 3.4))
	var wt := Vector3(x0 + 50.0, 0, z0 + 20.0)
	for s in [Vector2(-2, -2), Vector2(2, -2), Vector2(-2, 2), Vector2(2, 2)]:
		box(Vector3(0.3, 12.0, 0.3), wt + Vector3(s.x, 6.0, s.y), IRON, true)
	B(wt).cyl(3.4, 3.4, 4.0, wt + Vector3(0, 14.0, 0), Color(0.42, 0.3, 0.24), 10)
	B(wt).cyl(0.0, 3.6, 1.8, wt + Vector3(0, 16.9, 0), ROOF, 10)
	look("water_tower", wt + Vector3(0, 1.4, 3.2))
	for k in 3:
		var tk := Vector3(x1 - 8.0 - k * 7.0, 0, z1 - 8.0)
		B(tk).cyl(2.5, 2.5, 5.0, tk + Vector3(0, 2.5, 0), PALE.darkened(0.35), 10)
		solid_rect(tk.x - 2.5, tk.z - 2.5, tk.x + 2.5, tk.z + 2.5)
	# stacks of concrete slabs
	for k in 5:
		box(Vector3(6.0, 0.3 * (k % 3 + 1), 1.8), Vector3(x0 + 10.0 + k * 7.0, 0.15 * (k % 3 + 1), z1 - 6.0), Color(0.55, 0.55, 0.52), true)
	art("brick", Vector3(x0 + 26.0, 0.06, z1 - 3.0))
	art("flashlight", Vector3(x0 + 6.0, 0.06, z0 + 20.5))


func _block_market() -> void:
	var r := inner(3, 0)
	var x0 := r.position.x
	var z0 := r.position.y
	for row in 3:
		for i in 7:
			var p := Vector3(x0 + 5.0 + i * 8.0, 0, z0 + 3.0 + row * 7.0)
			if p.x + 3 > r.end.x:
				break
			box(Vector3(4.0, 0.9, 1.4), p + Vector3(0, 0.45, 0), WOODC.lightened(0.1), true)
			for s in [-1.9, 1.9]:
				box(Vector3(0.08, 2.4, 0.08), p + Vector3(s, 1.2, -0.6), IRON)
			var aw: Color = [Color(0.6, 0.3, 0.25), Color(0.35, 0.45, 0.55), Color(0.6, 0.55, 0.35), PALE][rng.randi() % 4]
			B(p).box(Vector3(4.2, 0.06, 2.2), p + Vector3(0, 2.4, 0.2), aw, 0.0)
			if rng.randf() < 0.5:
				for k in 3:
					box(Vector3(0.5, 0.3, 0.4), p + Vector3(-1.2 + k * 1.2, 1.05, 0), [Color(0.5, 0.35, 0.2), Color(0.3, 0.35, 0.25), Color(0.55, 0.5, 0.3)][k])
	var sc := Vector3(x0 + 13.0, 0, z0 + 3.0)
	box(Vector3(0.5, 0.25, 0.4), sc + Vector3(0, 1.05, 0), PALE.darkened(0.2))
	look("market_scales", sc + Vector3(0, 1.0, 1.4))
	art("weight", sc + Vector3(0.6, 0.95, 0.1))
	art("seeds", Vector3(x0 + 29.0, 0.95, z0 + 10.0))
	fence(Vector2(x0, z0 - 2.0), Vector2(r.end.x, z0 - 2.0), "plank", 2.0)


func _block_station() -> void:
	var r := inner(4, 0)
	var x0 := r.position.x
	var z0 := r.position.y
	var c := Vector3(x0 + 15.0, 0, z0 + 10.0)
	building(c.x - 10.0, c.z - 5.0, c.x + 10.0, c.z + 5.0, 2, Color(0.62, 0.55, 0.42), "gable_x", "nsew", 0.2)
	door(Vector3(c.x, 0.0, c.z + 5.0), 0.0, Color(0.3, 0.25, 0.2), 1.6, 2.4)
	wall_sign("СИВИЙ ЯР", Vector3(c.x, 5.0, c.z + 5.06), 0.0, 5.0, Color(0.3, 0.2, 0.15), PALE)
	var cl := Gfx.clock(self, Vector3(c.x, 3.4, c.z + 5.1), 0.6)
	clock_hands.append(cl.get_child(cl.get_child_count() - 2) as Node3D)
	look("station_clock", Vector3(c.x - 1.6, 1.4, c.z + 6.6))
	entrance("in_station", "Вокзал", Vector3(c.x, 1.1, c.z + 5.4), "station")
	# platform on the north side, by the rails
	var pz := z0 - 2.5
	box(Vector3(30.0, 0.5, 4.0), Vector3(c.x, 0.25, pz), Color(0.5, 0.5, 0.48))
	box(Vector3(30.0, 0.04, 0.3), Vector3(c.x, 0.52, pz - 1.8), Color(0.75, 0.7, 0.3))
	poster(Vector3(c.x + 6.0, 1.6, c.z - 5.04), PI, "РОЗКЛАД ПОТЯГІВ", "прибуття: —  відправлення: —", PALE, 1.4, 1.2)
	look("timetable", Vector3(c.x + 6.0, 1.4, c.z - 6.4))
	art("station_ticket", Vector3(c.x - 8.0, 0.52, pz))
	for k in 3:
		bench(Vector2(c.x - 6.0 + k * 6.0, c.z - 6.8), PI)


func _build_rails() -> void:
	var z := -106.0
	for x in range(-148, 149, 2):
		var p := Vector3(x, 0.05, z)
		B(p).box(Vector3(0.3, 0.1, 2.6), p, WOODC.darkened(0.3))
	for s in [-0.75, 0.75]:
		for x in range(-150, 150, 20):
			var p := Vector3(x + 10, 0.16, z + s)
			B(p).box(Vector3(20, 0.12, 0.1), p, Color(0.55, 0.55, 0.55))
	# level crossing at Соборна
	var lc := Vector3(40.0, 0, z + 3.0)
	box(Vector3(0.2, 1.2, 0.2), lc + Vector3(-5.0, 0.6, 0), Color(0.6, 0.2, 0.15), true)
	box(Vector3(9.0, 0.12, 0.12), lc + Vector3(-0.5, 1.1, 0), PALE)
	G(lc).box(Vector3(0.3, 0.3, 0.1), lc + Vector3(-5.0, 1.5, 0.12), Color(0.9, 0.2, 0.15))
	look("rails", lc + Vector3(-3.0, 1.2, 1.4))
	solid_rect(-148.0, -111.0, 148.0, z + 1.6)


func _block_cemetery() -> void:
	var r := inner(0, 3)
	var x0 := r.position.x
	var z0 := r.position.y
	fence(Vector2(x0, z0), Vector2(r.end.x, z0), "iron", 1.5, 22.0, 2.4)
	for i in 50:
		var p := Vector3(x0 + 3.0 + (i % 10) * 4.2, 0, z0 + 3.0 + (i / 10) * 3.6 + rng.randf_range(-0.3, 0.3))
		if p.z > r.end.y - 1.0:
			continue
		if rng.randf() < 0.5:
			box(Vector3(0.12, 1.2, 0.12), p + Vector3(0, 0.6, 0), IRON.lightened(0.15))
			box(Vector3(0.7, 0.1, 0.1), p + Vector3(0, 0.95, 0), IRON.lightened(0.15))
		else:
			box(Vector3(0.7, 1.0, 0.18), p + Vector3(0, 0.5, 0), Color(0.45, 0.45, 0.44).darkened(rng.randf() * 0.2))
		B(p).box(Vector3(0.9, 0.12, 1.8), p + Vector3(0, 0.06, 1.0), Color(0.36, 0.36, 0.34))
		solid_rect(p.x - 0.45, p.z - 0.1, p.x + 0.45, p.z + 1.9)
	look("grave_ring", Vector3(x0 + 15.6, 0.8, z0 + 2.0))
	art("plastic_flower", Vector3(x0 + 15.6, 0.12, z0 + 2.4))
	var ch := Vector3(r.end.x - 4.0, 0, z0 + 8.0)
	box(Vector3(4.0, 4.0, 5.0), ch + Vector3(0, 2.0, 0), PALE.darkened(0.25), true)
	B(ch).gable(Vector3(4.4, 2.0, 5.4), ch + Vector3(0, 4.0, 0), ROOF, false)
	door(ch + Vector3(-2.0, 0, 0), -PI / 2.0, WOODC.darkened(0.3))
	for k in 3:
		box(Vector3(0.06, 0.15, 1.4), ch + Vector3(-2.08, 0.6 + k * 0.6, 0), WOODC, false, 0.3 * (k - 1))
	look("chapel", ch + Vector3(-3.2, 1.2, 0))
	for i in 5:
		tree(Vector2(x0 + 2.0 + i * 9.0, r.end.y - 1.5), 1.2, i % 2 == 0)


func _block_park() -> void:
	var r := inner(1, 3)
	var x0 := r.position.x
	var z0 := r.position.y
	var c := Vector3(r.get_center().x, 0, r.get_center().y)
	B(c).flat(Vector2(r.size.x - 4, 2.0), Vector3(c.x, 0.02, c.z), DIRT.lightened(0.1))
	B(c).flat(Vector2(2.0, r.size.y), Vector3(c.x, 0.02, c.z), DIRT.lightened(0.1))
	for i in 18:
		var p := Vector2(rng.randf_range(x0 + 2, r.end.x - 2), rng.randf_range(z0 + 2, r.end.y - 1))
		if absf(p.x - c.x) < 3 or absf(p.y - c.z) < 3:
			continue
		if Vector2(p.x - (x0 + 12), p.y - (z0 + 8)).length() < 9:
			continue
		tree(p, rng.randf_range(1.0, 1.5), rng.randf() < 0.3)
	for k in 4:
		bench(Vector2(c.x + 3.0, z0 + 3.0 + k * 5.0), PI / 2.0)
	# the unfinished ferris wheel
	var fw := Vector3(x0 + 12.0, 0, z0 + 8.0)
	for s in [-1.5, 1.5]:
		box(Vector3(0.3, 9.0, 0.3), fw + Vector3(0, 4.5, s), IRON, true, 0.0)
	var ring := Node3D.new()
	ring.position = fw + Vector3(0, 8.8, 0)
	add_child(ring)
	for i in 12:
		var a := TAU * i / 12.0
		var q := Vector3(0, cos(a) * 7.0, sin(a) * 7.0)
		var spoke := Gfx.box(ring, Vector3(0.12, 7.0, 0.12), q * 0.5, IRON)
		spoke.rotation.x = -a
		if i % 2 == 0:
			var cab := Gfx.box(ring, Vector3(1.2, 1.2, 1.2), q - Vector3(0, 0.8, 0), Color(0.5, 0.35, 0.3))
			if i == 4:
				Gfx.box(ring, Vector3(0.25, 0.25, 0.25), q - Vector3(0, 0.6, 0), WARM, false, 1.5)
			cab.rotation.x = 0.0
	look("ferris", fw + Vector3(3.0, 1.4, 0))
	# gazebo
	var gz := Vector3(r.end.x - 10.0, 0, z0 + 10.0)
	for i in 6:
		var a := TAU * i / 6.0
		box(Vector3(0.18, 2.6, 0.18), gz + Vector3(cos(a) * 2.6, 1.3, sin(a) * 2.6), PALE.darkened(0.2), true)
	B(gz).cyl(0.0, 3.4, 1.6, gz + Vector3(0, 3.4, 0), ROOF, 6)
	B(gz).cyl(2.7, 2.7, 0.2, gz + Vector3(0, 0.1, 0), WOODC, 6)
	look("gazebo", gz + Vector3(0, 0.8, 0))
	art("locket", gz + Vector3(1.0, 0.22, 0.6))
	art("hole_stone", Vector3(c.x + 1.0, 0.06, r.end.y - 3.0))


func _block_pond() -> void:
	var r := inner(2, 3)
	var c := Vector3(r.get_center().x, 0, r.get_center().y)
	var pc := c + Vector3(0, 0, 0)
	B(pc).cyl(14.0, 14.0, 0.05, pc + Vector3(0, 0.03, 0), Color(0.2, 0.24, 0.26), 14)
	B(pc).cyl(15.0, 15.0, 0.02, pc + Vector3(0, 0.01, 0), DIRT, 14)
	solid_rect(pc.x - 12.5, pc.z - 6.0, pc.x + 12.5, pc.z + 6.0)
	solid_rect(pc.x - 8.0, pc.z - 10.0, pc.x + 8.0, pc.z + 10.0)
	# a little jetty
	box(Vector3(1.6, 0.15, 6.0), Vector3(pc.x - 6.0, 0.3, pc.z - 12.0), WOODC)
	look("pond_edge", Vector3(pc.x - 6.0, 0.6, pc.z - 12.0))
	for i in 10:
		var a := TAU * i / 10.0
		tree(Vector2(pc.x + cos(a) * 17.5, pc.z + sin(a) * 9.5), rng.randf_range(1.0, 1.4), i % 3 == 0)
	for i in 6:
		B(pc).box(Vector3(0.05, 1.0, 0.05), pc + Vector3(rng.randf_range(-12, 12), 0.5, rng.randf_range(4, 8)), Color(0.35, 0.36, 0.26))


func _block_gastronom() -> void:
	var r := inner(3, 3)
	var x0 := r.position.x
	var z0 := r.position.y
	building(x0 + 1.0, z0 + 2.0, x0 + 22.0, z0 + 14.0, 2, Color(0.56, 0.52, 0.45), "flat", "ew", 0.2)
	door(Vector3(x0 + 11.5, 0.0, z0 + 2.0), PI, Color(0.35, 0.3, 0.28), 1.8, 2.3)
	wall_sign("ГАСТРОНОМ «КОЛОС»", Vector3(x0 + 11.5, 3.2, z0 + 1.94), PI, 8.0, Color(0.5, 0.2, 0.12), Color(1, 0.85, 0.5), true)
	for wx in [-6.0, 6.0]:
		G(Vector3(x0 + 11.5 + wx, 1.4, z0 + 2.0)).box(Vector3(4.0, 1.8, 0.04), Vector3(x0 + 11.5 + wx, 1.5, z0 + 1.96), WARM.darkened(0.3), PI)
	entrance("in_gastronom", "Гастроном «Колос»", Vector3(x0 + 11.5, 1.1, z0 + 1.6), "gastronom")
	# a row of small shops: хлібна, перукарня, відеосалон
	var names := [["ХЛІБ", "bakery", Color(0.55, 0.45, 0.3)], ["ПЕРУКАРНЯ «ЛОКОН»", "barber", Color(0.45, 0.5, 0.55)], ["ВІДЕОСАЛОН", "video_salon", Color(0.3, 0.25, 0.4)]]
	for i in 3:
		var bx := x0 + 23.0 + i * 11.0
		building(bx, z0 + 2.0, bx + 10.5, z0 + 12.0, 2, (names[i][2] as Color).lightened(0.25), "flat", "", 0.2)
		door(Vector3(bx + 2.2, 0.0, z0 + 2.0), PI, Color(0.3, 0.25, 0.2))
		wall_sign(names[i][0], Vector3(bx + 5.25, 3.0, z0 + 1.94), PI, 8.0 if i == 1 else 5.0, names[i][2], PALE, i != 1)
		window(Vector3(bx + 6.8, 1.5, z0 + 1.96), PI, 3.6, 1.6, 0.8)
		look(names[i][1], Vector3(bx + 6.8, 1.4, z0 + 0.8))
	art("video_flyer", Vector3(x0 + 50.0, 0.16, z0 + 0.6))
	# the ravine edge behind
	for i in 5:
		tree(Vector2(x0 + 4.0 + i * 13.0, r.end.y - 4.0), 1.2, true)


func _block_south_houses() -> void:
	var r := inner(4, 3)
	var x := r.position.x
	while x + 15.0 <= r.end.x + 0.1:
		_plot(x, r.position.y, x + 15.5, r.end.y - 0.5, "n")
		x += 15.5


func _build_ravine() -> void:
	# railing along the edge, the slope going down into the fog, the river far below
	for x in range(-148, 148, 2):
		if absf(x - 40.0) < 4.5:
			continue
		var p := Vector3(x + 1.0, 0.0, 99.6)
		B(p).box(Vector3(0.06, 1.1, 0.06), p + Vector3(-1.0, 0.55, 0), IRON)
		B(p).box(Vector3(2.0, 0.05, 0.05), p + Vector3(0, 1.05, 0), IRON)
	for cx in range(-4, 4):
		var c := Vector3(cx * CH + CH / 2.0, 0, 100.0)
		B(c).quad(Vector3(c.x - CH / 2.0, 0, 100.0), Vector3(c.x + CH / 2.0, 0, 100.0), Vector3(c.x + CH / 2.0, -16.0, 112.0), Vector3(c.x - CH / 2.0, -16.0, 112.0), DIRT.darkened(0.3))
		B(c).flat(Vector2(CH, 26.0), Vector3(c.x, -16.0, 125.0), Color(0.22, 0.26, 0.28))
		B(c).quad(Vector3(c.x + CH / 2.0, 0, 150.0), Vector3(c.x - CH / 2.0, 0, 150.0), Vector3(c.x - CH / 2.0, -16.0, 138.0), Vector3(c.x + CH / 2.0, -16.0, 138.0), DIRT.darkened(0.35))
		B(c).flat(Vector2(CH, 30.0), Vector3(c.x, 0, 165.0), GRASS.darkened(0.2))
	for i in 30:
		var p := Vector3(rng.randf_range(-140, 140), 0, rng.randf_range(102, 110))
		var d := (p.z - 100.0) / 12.0 * 16.0
		B(p).blob(Vector3(1.2, 1.0, 1.2), Vector3(p.x, -d, p.z), Color(0.24, 0.26, 0.21))
	var sg := Vector3(52.0, 0, 98.5)
	box(Vector3(0.08, 1.8, 0.08), sg + Vector3(0, 0.9, 0), IRON)
	box(Vector3(1.8, 0.8, 0.05), sg + Vector3(0, 1.7, 0), Color(0.85, 0.85, 0.8))
	label("ОБЕРЕЖНО! ОБРИВ", sg + Vector3(0, 1.85, -0.04), PI, 0.0045, Color(0.6, 0.1, 0.1), 40)
	label("купання заборонено", sg + Vector3(0, 1.55, -0.04), PI, 0.003, Color(0.2, 0.2, 0.2), 32)
	look("ravine_sign", sg + Vector3(0, 1.2, -1.2))
	art("ribbon", Vector3(30.0, 1.0, 99.4))
	# the bridge on Соборна
	var bz0 := 99.0
	var bz1 := 150.0
	for z in range(int(bz0), int(bz1), 2):
		var p := Vector3(40.0, -0.1, z + 1.0)
		B(p).box(Vector3(7.0, 0.3, 2.0), p, Color(0.45, 0.44, 0.42))
		for s in [-3.4, 3.4]:
			B(p).box(Vector3(0.08, 1.1, 0.08), p + Vector3(s, 0.6, 0), IRON)
			B(p).box(Vector3(0.06, 0.06, 2.0), p + Vector3(s, 1.1, 0), IRON)
	for z in [110.0, 125.0, 140.0]:
		B(Vector3(40, -8, z)).box(Vector3(2.0, 16.0, 2.0), Vector3(40.0, -8.1, z), Color(0.4, 0.4, 0.38))
	regions.append([36.8, 98.0, 43.2, 147.0])
	look("bridge_end", Vector3(40.0, 1.3, 145.0))
	art("hook", Vector3(42.6, 0.08, 118.0))
	art("bottle_note", Vector3(37.6, 0.12, 132.0))


# ----------------------------------------------------------------- small things that make streets lived in

func _build_details() -> void:
	# telephone wires along the pole lines of the horizontal streets
	for z in HZ:
		for side in [-1.0, 1.0]:
			var zz: float = z - side * (ROAD + WALK - 0.25)
			var has := poles.any(func(p: Vector2): return absf(p.y - zz) < 0.1)
			if not has:
				continue
			for k in 3:
				for seg in range(-150, 150, 30):
					var c := Vector3(seg + 15, 7.52 - 0.15 * (k % 2), zz + (k - 1) * 0.7)
					B(c).box(Vector3(30.0, 0.025, 0.025), c, Color(0.1, 0.1, 0.1))
	# notes on poles, birds on the crossbars
	var notes := ["pole_note", "pole_note2", "pole_note3"]
	for i in poles.size():
		var p := poles[i]
		if i % 4 == 0:
			var id: String = notes[(i / 4) % notes.size()]
			var face := 0.0 if p.y > 0.0 else PI
			var at := Vector3(p.x, 1.6, p.y) + Vector3(sin(face), 0, cos(face)) * 0.16
			B(at).box(Vector3(0.3, 0.4, 0.01), at, PALE.darkened(0.1), face)
			B(at).box(Vector3(0.22, 0.3, 0.012), at + Vector3(0.04, -0.12, 0.0) + Vector3(sin(face), 0, cos(face)) * 0.01, Color(0.85, 0.85, 0.75), face)
			look(id, at + Vector3(sin(face), 0, cos(face)) * 0.8)
		if i % 3 == 1:
			for k in rng.randi_range(2, 5):
				var b := Vector3(p.x + rng.randf_range(-0.7, 0.7), 7.62, p.y)
				B(b).box(Vector3(0.12, 0.12, 0.2), b, Color(0.05, 0.05, 0.06))
	# cats on benches, sills and fences
	for c in [Vector3(-10.0, 0.5, 24.0), Vector3(66.0, 0.5, -16.0), Vector3(-90.5, 1.35, 9.0), Vector3(118.0, 0.5, -93.0), Vector3(-37.0, 0.5, 30.0)]:
		B(c).box(Vector3(0.18, 0.2, 0.36), c + Vector3(0, 0.1, 0), Color(0.42, 0.42, 0.4))
		B(c).box(Vector3(0.14, 0.13, 0.13), c + Vector3(0, 0.26, -0.18), Color(0.42, 0.42, 0.4))
		B(c).box(Vector3(0.04, 0.24, 0.04), c + Vector3(0, 0.18, 0.2), Color(0.38, 0.38, 0.36))
		look("cat", c + Vector3(0, 0.3, 0))
	# rubbish by the bins of the courtyards: a dumped TV, tyres, boxes
	var tv := Vector3(-48.0, 0.0, 65.0)
	box(Vector3(0.7, 0.55, 0.6), tv + Vector3(0, 0.28, 0), Color(0.25, 0.22, 0.2), true)
	G(tv).box(Vector3(0.5, 0.4, 0.02), tv + Vector3(0, 0.3, -0.31), Color(0.25, 0.3, 0.32))
	look("tv_dump", tv + Vector3(0, 0.4, -1.2))
	for i in 24:
		var p := Vector3(rng.randf_range(-145, 145), 0, rng.randf_range(-95, 95))
		if _on_road(Vector2(p.x, p.z)):
			continue
		match i % 3:
			0:
				B(p).cyl(0.35, 0.35, 0.22, p + Vector3(0, 0.11, 0), Color(0.08, 0.08, 0.08), 8)
			1:
				B(p).box(Vector3(0.6, 0.4, 0.5), p + Vector3(0, 0.2, 0), Color(0.5, 0.42, 0.3), rng.randf() * TAU)
			_:
				B(p).blob(Vector3(0.6, 0.15, 0.5), p + Vector3(0, 0.05, 0), Color(0.36, 0.3, 0.2))
	# smoke from the factory chimney and a few house chimneys
	for sp in [Vector3(26.0, 42.0, -92.0)]:
		var sm := CPUParticles3D.new()
		sm.position = sp
		sm.amount = 24
		sm.lifetime = 9.0
		sm.direction = Vector3(0.3, 1, 0)
		sm.spread = 12.0
		sm.gravity = Vector3(0.25, 0.3, 0)
		sm.initial_velocity_min = 0.6
		sm.initial_velocity_max = 1.2
		sm.scale_amount_min = 2.0
		sm.scale_amount_max = 4.5
		var sph := SphereMesh.new()
		sph.radius = 0.6
		sph.height = 1.2
		sph.radial_segments = 6
		sph.rings = 3
		sm.mesh = sph
		sm.material_override = Gfx.mat(Color(0.62, 0.64, 0.64), 0.0, 0.0)
		add_child(sm)


func _on_road(p: Vector2) -> bool:
	for z in HZ:
		if absf(p.y - z) < ROAD + WALK + 0.5:
			return true
	for x in VX:
		if absf(p.x - x) < ROAD + WALK + 0.5:
			return true
	return false


# ----------------------------------------------------------------- interiors

## One room per house, far off to the side of the town where the fog hides it.
func _room_origin(i: int) -> Vector3:
	return Vector3(INTERIOR_X + i * 40.0, 0, 0)


func _build_interiors() -> void:
	var list := ["apteka", "poshta", "zorya", "hanna", "kovali", "flat", "library", "gastronom", "station"]
	for i in list.size():
		_room = list[i]
		var o := _room_origin(i)
		call("_in_" + list[i], o)
	_room = ""


## A plain room: floor, walls, ceiling, a lamp. Returns nothing; registers the region and the exit.
func _room_shell(id: String, name: String, o: Vector3, w: float, d: float, wall: Color, floor_c: Color, exit_to: Vector3, h := 3.0, lamp_c := Color(1.0, 0.85, 0.6)) -> void:
	var c := o + Vector3(0, 0, 0)
	B(c).flat(Vector2(w, d), c + Vector3(0, 0.01, 0), floor_c)
	var ceil_c := wall.darkened(0.35)
	B(c).quad(c + Vector3(-w / 2, h, -d / 2), c + Vector3(w / 2, h, -d / 2), c + Vector3(w / 2, h, d / 2), c + Vector3(-w / 2, h, d / 2), ceil_c)
	B(c).box(Vector3(w, h, 0.2), c + Vector3(0, h / 2, -d / 2 - 0.1), wall)
	B(c).box(Vector3(w, h, 0.2), c + Vector3(0, h / 2, d / 2 + 0.1), wall)
	B(c).box(Vector3(0.2, h, d), c + Vector3(-w / 2 - 0.1, h / 2, 0), wall.darkened(0.06))
	B(c).box(Vector3(0.2, h, d), c + Vector3(w / 2 + 0.1, h / 2, 0), wall.darkened(0.06))
	B(c).box(Vector3(w, 0.9, 0.05), c + Vector3(0, 0.45, -d / 2 + 0.01), wall.darkened(0.25))
	# the way out, in the middle of the south wall
	door(c + Vector3(0, 0, d / 2), PI, WOODC)
	var lt := OmniLight3D.new()
	lt.light_color = lamp_c
	lt.light_energy = 1.6
	lt.omni_range = maxf(w, d) * 0.9
	lt.position = c + Vector3(0, h - 0.4, 0)
	add_child(lt)
	G(c).box(Vector3(0.3, 0.2, 0.3), c + Vector3(0, h - 0.15, 0), lamp_c)
	interiors[id] = {"name": name, "regions": [[c.x - w / 2, c.z - d / 2, c.x + w / 2, c.z + d / 2]],
		"spawn": Vector2(c.x, c.z + d / 2 - 0.8), "exit": Vector2(exit_to.x, exit_to.z), "exit_yaw": 0.0, "light": lt}
	spot("out_" + id, "Вихід на вулицю", c + Vector3(0, 1.1, d / 2 - 0.3), "exit", "Вийти")


func _shelf_wall(p: Vector3, len_: float, rot: float, items := true, h := 2.2) -> void:
	var bb := Basis(Vector3.UP, rot)
	box(Vector3(len_, h, 0.45), p + Vector3(0, h / 2, 0), WOODC.darkened(0.15), true, rot)
	for k in 4:
		B(p).box(Vector3(len_ - 0.1, 0.04, 0.5), p + Vector3(0, 0.3 + k * 0.55, 0) + bb * Vector3(0, 0, 0.02), WOODC.lightened(0.1), rot)
		if items:
			var n := int(len_ / 0.3)
			for i in n:
				if rng.randf() < 0.75:
					var ih := rng.randf_range(0.15, 0.4)
					var col: Color = [Color(0.6, 0.55, 0.45), Color(0.4, 0.3, 0.25), Color(0.3, 0.35, 0.4), PALE, Color(0.55, 0.3, 0.25)][rng.randi() % 5]
					B(p).box(Vector3(0.18, ih, 0.25), p + bb * Vector3(-len_ / 2 + 0.2 + i * 0.3, 0.33 + k * 0.55 + ih / 2, 0.05), col, rot)


func _in_apteka(o: Vector3) -> void:
	_room_shell("apteka", "Аптека «Ромашка»", o, 8.0, 6.0, Color(0.7, 0.75, 0.72), Color(0.5, 0.52, 0.5), Vector3(-17.5, 0, ROWS[2] + EDGE - 1.0), 3.0, Color(0.9, 1.0, 0.95))
	box(Vector3(6.0, 1.0, 0.7), o + Vector3(0, 0.5, -0.8), Color(0.6, 0.62, 0.6), true)
	B(o).box(Vector3(6.0, 0.6, 0.05), o + Vector3(0, 1.3, -0.5), GLASS.lightened(0.3))
	_shelf_wall(o + Vector3(0, 0, -2.7), 7.4, 0.0)
	box(Vector3(0.5, 0.15, 0.4), o + Vector3(2.0, 1.08, -0.8), PALE)
	poster(o + Vector3(-3.9, 1.6, 1.0), PI / 2.0, "МИЙТЕ РУКИ", "і не виходьте в туман", PALE, 0.8, 1.0)
	art("prescription", o + Vector3(-1.5, 1.02, -0.6))
	art("thermometer", o + Vector3(2.8, 1.02, -0.6))


func _in_poshta(o: Vector3) -> void:
	_room_shell("poshta", "Пошта", o, 9.0, 7.0, Color(0.6, 0.58, 0.5), Color(0.4, 0.33, 0.26), Vector3(-7.25, 0, ROWS[2] + EDGE - 1.0))
	box(Vector3(7.0, 1.1, 0.8), o + Vector3(0, 0.55, -1.0), WOODC, true)
	for k in 3:
		B(o).box(Vector3(1.2, 1.0, 0.05), o + Vector3(-2.4 + k * 2.4, 1.6, -0.62), GLASS.lightened(0.2))
		label(["ПРИЙМАННЯ", "ВИДАЧА", "ТЕЛЕГРАМИ"][k], o + Vector3(-2.4 + k * 2.4, 2.25, -0.6), 0.0, 0.004, PALE, 40)
	# pigeonholes full of letters
	for i in 12:
		for j in 5:
			var p := o + Vector3(-3.0 + i * 0.5, 1.0 + j * 0.35, -3.35)
			B(p).box(Vector3(0.46, 0.32, 0.25), p, WOODC.lightened(0.1))
			if rng.randf() < 0.7:
				B(p).box(Vector3(0.3, 0.2, 0.02), p + Vector3(0, 0, 0.13), PALE)
	art("old_letter", o + Vector3(-1.0, 1.12, -0.8))
	art("stamp", o + Vector3(2.6, 1.12, -0.7))
	art("telegram", o + Vector3(3.8, 0.02, 2.0))
	bench(Vector2(o.x - 3.0, o.z + 2.0), 0.0)


func _in_zorya(o: Vector3) -> void:
	_room_shell("zorya", "Кінотеатр «Зоря»", o, 12.0, 9.0, Color(0.45, 0.2, 0.18), Color(0.3, 0.2, 0.18), Vector3(23.0, 0, ROWS[2] + EDGE - 1.0), 4.0, Color(1.0, 0.75, 0.5))
	# ticket booth, posters, the hall door with the lit EXIT sign
	box(Vector3(2.4, 2.2, 1.6), o + Vector3(-4.0, 1.1, -3.0), WOODC, true)
	B(o).box(Vector3(1.2, 0.6, 0.04), o + Vector3(-4.0, 1.4, -2.18), GLASS.lightened(0.2))
	label("КАСА", o + Vector3(-4.0, 1.95, -2.17), 0.0, 0.005, PALE, 40)
	for k in 3:
		poster(o + Vector3(-1.0 + k * 2.2, 1.8, -4.38), 0.0, ["ТУМАН НАД ОЗЕРОМ", "НІЧ ПІСЛЯ НОЧІ", "СІРИЙ СВІТАНОК"][k], ["жахи", "мелодрама", "документальний"][k], [Color(0.3, 0.35, 0.38), Color(0.55, 0.35, 0.35), PALE.darkened(0.2)][k], 1.4, 2.0)
	door(o + Vector3(5.0, 0, -4.5), 0.0, Color(0.35, 0.12, 0.1), 2.0, 2.6)
	G(o).box(Vector3(1.0, 0.3, 0.05), o + Vector3(5.0, 3.0, -4.45), Color(0.3, 0.9, 0.4))
	label("ЗАЛ", o + Vector3(5.0, 3.0, -4.4), 0.0, 0.006, Color(0.05, 0.1, 0.05), 40)
	for k in 4:
		box(Vector3(0.5, 0.45, 0.5), o + Vector3(-5.0 + k * 0.6, 0.22, 3.6), Color(0.5, 0.15, 0.12), true)
	art("cinema_ticket", o + Vector3(-3.0, 0.02, -1.8))
	art("film_strip", o + Vector3(4.4, 0.02, 1.0))


func _in_hanna(o: Vector3) -> void:
	_room_shell("hanna", "Будинок Ганни", o, 10.0, 8.0, Color(0.55, 0.5, 0.42), Color(0.35, 0.24, 0.16), Vector3(inner(0, 2).position.x + 7.0, 0, inner(0, 2).position.y + 4.6))
	# kitchen corner, table, the stairs up (blocked), a fridge with a photo
	box(Vector3(1.0, 1.8, 0.7), o + Vector3(-4.4, 0.9, -3.5), PALE.darkened(0.1), true)
	B(o).box(Vector3(0.3, 0.2, 0.01), o + Vector3(-4.4, 1.3, -3.14), Color(0.6, 0.55, 0.4))
	box(Vector3(2.6, 0.9, 0.6), o + Vector3(-2.4, 0.45, -3.6), WOODC.lightened(0.1), true)
	box(Vector3(1.6, 0.06, 1.0), o + Vector3(0.0, 0.78, -0.5), WOODC, true)
	for s in [Vector3(-0.9, 0, 0), Vector3(0.9, 0, 0)]:
		box(Vector3(0.4, 0.45, 0.4), o + s + Vector3(0, 0.22, -0.5), WOODC.darkened(0.1))
	for k in 8:
		box(Vector3(1.0, 0.2, 0.3), o + Vector3(4.2, 0.1 + k * 0.2, -1.0 - k * 0.3), WOODC.darkened(0.1), true)
	B(o).box(Vector3(1.2, 0.8, 0.05), o + Vector3(4.2, 2.6, -3.0), Color(0.03, 0.03, 0.03))
	# a little bed in the corner: the bear lies on it
	box(Vector3(0.9, 0.4, 1.8), o + Vector3(-4.3, 0.2, 2.6), Color(0.6, 0.5, 0.5), true)
	B(o).blob(Vector3(0.18, 0.2, 0.14), o + Vector3(-4.3, 0.55, 2.0), Color(0.45, 0.32, 0.2))
	poster(o + Vector3(-1.5, 1.6, -3.98), 0.0, "Олин малюнок", "будинок з відчиненими вікнами", PALE, 0.7, 0.6)
	art("fridge_photo", o + Vector3(-4.4, 1.82, -3.4))
	art("crayon", o + Vector3(0.3, 0.82, -0.4))
	art("bear_button", o + Vector3(-2.0, 0.92, -3.6))


func _in_kovali(o: Vector3) -> void:
	_room_shell("kovali", "Будинок Ковалів", o, 10.0, 8.0, Color(0.42, 0.42, 0.38), Color(0.3, 0.24, 0.18), Vector3(inner(4, 2).position.x + 6.0, 0, inner(4, 2).position.y + 4.6), 3.0, Color(0.85, 0.95, 0.85))
	# dust sheets over the furniture, faded posters, an empty guitar stand
	for p in [Vector3(-3.0, 0, -2.6), Vector3(2.5, 0, -2.8), Vector3(-3.5, 0, 1.5)]:
		box(Vector3(2.0, 0.9, 1.0), o + p + Vector3(0, 0.45, 0), PALE.darkened(0.25), true)
	poster(o + Vector3(-2.0, 1.8, -3.98), 0.0, "СІРИЙ СІЧЕНЬ", "перший концерт · шкільний вечір", Color(0.45, 0.5, 0.45), 1.0, 1.3)
	poster(o + Vector3(0.0, 1.8, -3.98), 0.0, "ТИХИЙ ГУЛ", "тур «Сутінки»", Color(0.4, 0.4, 0.5), 1.0, 1.3)
	poster(o + Vector3(2.0, 1.8, -3.98), 0.0, "МОКРИЙ АСФАЛЬТ", "", Color(0.5, 0.42, 0.35), 1.0, 1.3)
	box(Vector3(0.5, 0.8, 0.5), o + Vector3(4.0, 0.4, -0.5), IRON, true)
	B(o).box(Vector3(0.6, 0.4, 0.05), o + Vector3(4.0, 1.1, -0.5), IRON)
	B(o).box(Vector3(1.0, 0.04, 1.0), o + Vector3(0.5, 0.75, 1.0), WOODC)
	box(Vector3(1.0, 0.72, 1.0), o + Vector3(0.5, 0.36, 1.0), WOODC.darkened(0.2), true)
	art("pick_ss", o + Vector3(4.0, 0.84, -0.4))
	art("setlist", o + Vector3(0.5, 0.79, 1.1))
	art("string_pack", o + Vector3(-3.4, 0.02, 3.2))


func _in_flat(o: Vector3) -> void:
	var r := inner(2, 1)
	var bx0 := r.position.x + 4.0
	var bx1 := r.end.x - 4.0
	var bz1 := r.position.y + 15.0
	_room_shell("flat", "Квартира на першому поверсі", o, 8.0, 7.0, Color(0.55, 0.48, 0.38), Color(0.4, 0.28, 0.2), Vector3(bx0 + 1.5 * (bx1 - bx0) / 4.0, 0, bz1 + 1.0))
	# carpet on the wall, a sofa, the TV with the test card, a sideboard
	B(o).box(Vector3(3.0, 1.8, 0.03), o + Vector3(0, 1.6, -3.48), Color(0.5, 0.15, 0.12))
	B(o).box(Vector3(2.6, 1.4, 0.04), o + Vector3(0, 1.6, -3.46), Color(0.6, 0.4, 0.15))
	box(Vector3(2.4, 0.8, 0.9), o + Vector3(0, 0.4, -2.9), Color(0.35, 0.3, 0.4), true)
	box(Vector3(0.8, 0.6, 0.6), o + Vector3(-3.2, 0.9, 1.5), Color(0.2, 0.18, 0.16), true)
	box(Vector3(0.9, 0.6, 0.6), o + Vector3(-3.2, 0.3, 1.5), WOODC, false)
	G(o).box(Vector3(0.04, 0.42, 0.55), o + Vector3(-2.8, 0.9, 1.5), Color(0.6, 0.65, 0.7))
	box(Vector3(2.4, 1.8, 0.5), o + Vector3(3.6, 0.9, -1.0), WOODC.darkened(0.1), true, PI / 2.0)
	box(Vector3(0.6, 1.7, 0.6), o + Vector3(3.6, 0.85, 2.4), PALE.darkened(0.1), true)
	art("tree_toy", o + Vector3(3.6, 1.82, -1.0))
	art("fridge_note", o + Vector3(3.3, 1.2, 2.4))


func _in_library(o: Vector3) -> void:
	var r := inner(3, 2)
	var lx := (r.position.x + 44.0 + r.end.x - 2.0) / 2.0
	_room_shell("library", "Бібліотека", o, 12.0, 9.0, Color(0.5, 0.44, 0.36), Color(0.32, 0.22, 0.14), Vector3(lx, 0, r.position.y + 1.0), 3.4)
	for k in 3:
		_shelf_wall(o + Vector3(-3.5 + k * 3.5, 0, -1.5), 2.6, PI / 2.0, true, 2.4)
	_shelf_wall(o + Vector3(0, 0, -4.2), 11.4, 0.0, true, 2.6)
	box(Vector3(2.4, 0.78, 1.2), o + Vector3(-2.0, 0.39, 2.2), WOODC, true)
	G(o).box(Vector3(0.2, 0.3, 0.2), o + Vector3(-2.6, 0.95, 2.2), Color(0.9, 0.85, 0.55))
	box(Vector3(1.2, 1.2, 0.6), o + Vector3(4.6, 0.6, 2.8), WOODC.darkened(0.2), true)
	for i in 4:
		for j in 4:
			B(o).box(Vector3(0.26, 0.24, 0.02), o + Vector3(4.15 + i * 0.3, 0.3 + j * 0.28, 2.49), WOODC.lightened(0.2))
	art("library_card", o + Vector3(4.6, 1.22, 2.8))
	art("bookmark", o + Vector3(-1.6, 0.8, 2.3))
	art("map_no_ravine", o + Vector3(-5.4, 0.02, 3.6))


func _in_gastronom(o: Vector3) -> void:
	var r := inner(3, 3)
	_room_shell("gastronom", "Гастроном «Колос»", o, 14.0, 8.0, Color(0.62, 0.6, 0.55), Color(0.45, 0.45, 0.42), Vector3(r.position.x + 11.5, 0, r.position.y + 1.0), 3.4, Color(0.9, 0.95, 1.0))
	for k in 3:
		box(Vector3(3.6, 1.0, 0.8), o + Vector3(-4.5 + k * 4.5, 0.5, -1.6), PALE.darkened(0.15), true)
		B(o).box(Vector3(3.6, 0.5, 0.05), o + Vector3(-4.5 + k * 4.5, 1.25, -1.25), GLASS.lightened(0.25))
	label("ХЛІБ", o + Vector3(-4.5, 2.8, -3.9), 0.0, 0.008, Color(0.5, 0.2, 0.1), 48)
	label("МОЛОКО", o + Vector3(0, 2.8, -3.9), 0.0, 0.008, Color(0.2, 0.3, 0.5), 48)
	label("БАКАЛІЯ", o + Vector3(4.5, 2.8, -3.9), 0.0, 0.008, Color(0.3, 0.3, 0.2), 48)
	_shelf_wall(o + Vector3(0, 0, -3.7), 13.0, 0.0)
	for i in 8:
		B(o).blob(Vector3(0.22, 0.12, 0.14), o + Vector3(-5.8 + i * 0.4, 1.1, -1.6), Color(0.55, 0.4, 0.22))
	box(Vector3(1.0, 1.0, 0.8), o + Vector3(5.6, 0.5, 2.6), Color(0.5, 0.2, 0.15), true)
	label("КАСА", o + Vector3(5.6, 1.2, 2.19), PI, 0.005, PALE, 40)
	art("milk_coupon", o + Vector3(0.4, 1.02, -1.4))
	art("lemonade", o + Vector3(-6.4, 0.02, 3.4))


func _in_station(o: Vector3) -> void:
	var r := inner(4, 0)
	var c := Vector3(r.position.x + 15.0, 0, r.position.y + 10.0)
	_room_shell("station", "Зал очікування", o, 14.0, 8.0, Color(0.55, 0.5, 0.42), Color(0.42, 0.4, 0.36), Vector3(c.x, 0, c.z + 6.0), 4.0)
	for k in 3:
		bench(Vector2(o.x - 4.0 + k * 4.0, o.z - 0.5), 0.0)
		bench(Vector2(o.x - 4.0 + k * 4.0, o.z + 1.5), PI)
	# luggage lockers
	for i in 6:
		for j in 3:
			B(o).box(Vector3(0.6, 0.6, 0.5), o + Vector3(-6.6 + 0.25, 0.4 + j * 0.65, -3.0 + i * 0.65), Color(0.4, 0.42, 0.44), PI / 2.0)
	solid_rect(o.x - 7.0, o.z - 3.4, o.x - 6.3, o.z + 0.9)
	label("17", o + Vector3(-6.32, 1.05, -2.35), PI / 2.0, 0.004, PALE, 40)
	box(Vector3(3.0, 1.1, 0.8), o + Vector3(4.5, 0.55, -3.4), WOODC, true)
	label("КАСА · КВИТКИ НАЗАД НЕ ПРОДАЮТЬСЯ", o + Vector3(4.5, 2.4, -3.95), 0.0, 0.004, PALE, 40)
	art("locker_token", o + Vector3(-6.0, 0.02, -1.5))
	art("scarf", o + Vector3(0.0, 0.5, -0.5))


# ----------------------------------------------------------------- zones and people

func _build_zones() -> void:
	for id in TownText.ZONES:
		var z: Array = TownText.ZONES[id]
		zones[id] = {"at": Vector2(z[0], z[1]), "r": z[2], "lines": z[3]}


func _build_people() -> void:
	# people stand about the town; some walk a short beat back and forth
	var place := {
		"postman": [Vector2(-5.0, ROWS[2] + EDGE - 3.0), PI, Vector2(-14.0, ROWS[2] + EDGE - 3.0)],
		"grandma": [Vector2(-40.0, 26.5), 0.0, Vector2.ZERO],
		"janitor": [Vector2(64.0, -12.0), PI / 2.0, Vector2(84.0, -12.0)],
		"fisher": [Vector2(41.5, 122.0), PI / 2.0, Vector2.ZERO],
		"kioskwoman": [Vector2(53.0, -18.5), PI, Vector2.ZERO],
		"boy": [Vector2(-80.0, 26.0), 0.0, Vector2(-60.0, 26.0)],
		"woman_window": [Vector2(-8.0, 78.8), PI, Vector2.ZERO],
		"priest": [Vector2(64.0, 13.5), PI, Vector2(68.0, 13.5)],
	}
	var looks := {
		"postman": {"coat": Color(0.2, 0.24, 0.32), "head": "cap", "bag": true},
		"grandma": {"coat": Color(0.4, 0.3, 0.3), "head": "scarf", "height": 1.58, "scarf": Color(0.5, 0.4, 0.35)},
		"janitor": {"coat": Color(0.35, 0.38, 0.3), "head": "cap"},
		"fisher": {"coat": Color(0.3, 0.32, 0.25), "head": "cap", "height": 1.8},
		"kioskwoman": {"coat": Color(0.5, 0.35, 0.35), "head": "short", "hair": Color(0.5, 0.3, 0.15)},
		"boy": {"coat": Color(0.3, 0.32, 0.45), "head": "long", "height": 1.45, "hair": Color(0.75, 0.68, 0.5)},
		"woman_window": {"coat": PALE.darkened(0.1), "head": "long", "hair": Color(0.2, 0.15, 0.1)},
		"priest": {"coat": Color(0.05, 0.05, 0.06), "head": "short", "hair": Color(0.4, 0.4, 0.4), "height": 1.82},
	}
	for id in place:
		var pl: Array = place[id]
		var p := Gfx.person(looks[id])
		var at: Vector2 = pl[0]
		p.position = Vector3(at.x, 0.14 if _on_pavement(at) else 0.0, at.y)
		p.rotation.y = pl[1]
		add_child(p)
		var d: Array = TownText.PEOPLE[id]
		var s := spot("npc_" + id, d[0], p.position + Vector3(0, 1.5, 0), "npc", "Заговорити", {"who": id})
		npcs.append({"id": id, "node": p, "a": at, "b": pl[2], "spot": s, "t": rng.randf() * 10.0})


func _on_pavement(p: Vector2) -> bool:
	for z in HZ:
		if absf(p.y - z) > ROAD and absf(p.y - z) < ROAD + WALK:
			return true
	for x in VX:
		if absf(p.x - x) > ROAD and absf(p.x - x) < ROAD + WALK:
			return true
	return false


## Walkers pace their beat and stop to face you when you come close.
func update_people(delta: float, player: Vector2) -> void:
	for n in npcs:
		var node: Node3D = n.node
		var here := Vector2(node.position.x, node.position.z)
		if n.b == Vector2.ZERO or here.distance_to(player) < 3.0:
			if here.distance_to(player) < 4.0:
				var d := player - here
				node.rotation.y = lerp_angle(node.rotation.y, atan2(-d.x, -d.y), delta * 4.0)
			Gfx.animate_walk(node, 0.0, 0.0)
			continue
		n.t += delta
		var period := (n.a as Vector2).distance_to(n.b) / 1.1
		var k := pingpong(n.t / period, 1.0)
		var dir := 1.0 if fmod(n.t / period, 2.0) < 1.0 else -1.0
		var q: Vector2 = (n.a as Vector2).lerp(n.b, k)
		node.position.x = q.x
		node.position.z = q.y
		var v: Vector2 = ((n.b as Vector2) - (n.a as Vector2)).normalized() * dir
		node.rotation.y = atan2(-v.x, -v.y)
		Gfx.animate_walk(node, n.t * 6.0, 1.0)
		n.spot.at = node.position + Vector3(0, 1.5, 0)
