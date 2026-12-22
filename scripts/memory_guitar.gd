class_name MemoryGuitar
extends Node3D
## Memory of the guitar: the Koval family house, November 1985. Denys looks for his sister Nika
## the night before their garage band's first gig. Two floors packed with furniture. Now and then
## the Mask crawls out of the dark and comes for him; only music makes it back off.

signal finished(result: Dictionary)

## Upstairs is built to the side of the ground floor, the stairs move you between them.
const UP := 20.0
const ROOMS := {
	"hall": Rect2(4, 0, 3, 8),
	"living": Rect2(0, 0, 4, 5),
	"kitchen": Rect2(0, 5, 4, 3),
	"garage": Rect2(7, 0, 5, 8),
	"landing": Rect2(UP + 4, 0, 3, 8),
	"nika": Rect2(UP, 0, 4, 4),
	"parents": Rect2(UP, 4, 4, 4),
	"denys": Rect2(UP + 7, 0, 4, 8),
}
## [room a, room b, point on a's side, point on b's side]. The stairs are a door with two ends.
const DOORS := [
	["hall", "living", Vector2(4, 2.5), Vector2(4, 2.5)],
	["hall", "kitchen", Vector2(4, 6.5), Vector2(4, 6.5)],
	["living", "kitchen", Vector2(2, 5), Vector2(2, 5)],
	["hall", "garage", Vector2(7, 4), Vector2(7, 4)],
	["hall", "landing", Vector2(5.5, 0.9), Vector2(UP + 5.5, 0.9)],
	["landing", "nika", Vector2(UP + 4, 2), Vector2(UP + 4, 2)],
	["landing", "parents", Vector2(UP + 4, 6), Vector2(UP + 4, 6)],
	["landing", "denys", Vector2(UP + 7, 4), Vector2(UP + 7, 4)],
]
const WALL_H := 2.6
const LOW_H := 0.45
const PLAYER_SPAWN := Vector3(5.5, 0, 7.0)
const HUM_HOME := Vector3(UP + 2.0, 0, 6.2)
const HUM_RESPAWN := Vector3(UP + 9.0, 0, 6.8)
const PLAYER_SPEED := 3.1
const CRAWL_SPEED := 2.2
const FLEE_SPEED := 3.4
## While the guitar plays, the Mask won't come closer than this.
const REPEL := 4.5
## Seconds between its visits.
const AWAY_MIN := 9.0
const AWAY_MAX := 16.0
const CRAWL_MAX := 30.0
const ITEMS := ["deck", "mic", "tape"]
const ITEM_NAMES := {"deck": "МАГНІТОФОН", "mic": "МІКРОФОН", "tape": "КАСЕТА"}

var main
var sfx: Sfx
var dlg: DialogueUI
var paper: PaperView
var touch: TouchControls
var hud_root: Control
var use_touch := false
var hud: Hud

var cam: Camera3D
var cam_override := false
var player: CharacterBody3D
var pmodel: Node3D
var lamp: OmniLight3D
var hum: CharacterBody3D
var hmodel: Node3D
var hhead: Node3D
var garage_col: CollisionShape3D
var garage_pivot: Node3D
var nika: Node3D
var guitar_prop: Node3D
var sparkles := {}

var busy := true
var done := false
var hum_active := false
var garage_open := false
var in_garage := false
var recorded := false
var have: Array = []
var playing := false
var _strum := 0.0
var deaths := 0
var objective := ""
var prompt := ""
var interactables: Array = []
var current = null

var hum_state := "idle"  # idle, away, crawl, flee
var hum_timer := 0.0
var _hum_room := "parents"
var _flee_room := ""
var _decoy := 0.0
var _decoy_at := Vector3.ZERO

var _t := 0.0
var _walk_ph := 0.0
var _last_step := 0
var _rng := RandomNumberGenerator.new()


# ----------------------------------------------------------------- HUD

class Hud:
	extends Control
	var mem
	var obj: Label
	var prm: Label
	var keys: Label
	var _t := 0.0

	func _init(m) -> void:
		mem = m

	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		obj = Label.new()
		obj.position = Vector2(40, 26)
		obj.add_theme_font_size_override("font_size", 24)
		obj.add_theme_color_override("font_color", Color(0.86, 0.94, 0.82))
		obj.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
		add_child(obj)
		prm = Label.new()
		prm.anchor_left = 0.5
		prm.anchor_right = 0.5
		prm.anchor_top = 1.0
		prm.anchor_bottom = 1.0
		prm.offset_left = -300
		prm.offset_right = 300
		prm.offset_top = -120
		prm.offset_bottom = -80
		prm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		prm.add_theme_font_size_override("font_size", 28)
		prm.add_theme_color_override("font_color", Color(0.92, 1.0, 0.88))
		prm.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
		add_child(prm)
		keys = Label.new()
		keys.anchor_top = 1.0
		keys.anchor_bottom = 1.0
		keys.offset_left = 40
		keys.offset_top = -48
		keys.offset_right = 900
		keys.text = "WASD / стрілки — рух   ·   E — дія   ·   R (утримуй) — грати на гітарі"
		keys.add_theme_font_size_override("font_size", 19)
		keys.add_theme_color_override("font_color", Color(0.5, 0.62, 0.5))
		add_child(keys)

	func _process(delta: float) -> void:
		_t += delta
		obj.text = ("— " + mem.objective) if mem.objective != "" else ""
		var p: String = mem.prompt
		if p != "":
			p = (p if mem.use_touch else "E — " + p)
		prm.text = p
		keys.visible = not mem.use_touch
		queue_redraw()

	func _draw() -> void:
		var font := ThemeDB.fallback_font
		var x0 := size.x - 380.0
		var y0 := 30.0
		var hot := Color(0.4, 0.95, 0.5)
		if mem.hum_active:
			var near: bool = mem.hum_state == "crawl"
			draw_string(font, Vector2(x0, y0 + 18), "ГІТАРА", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, hot)
			var state := "ГРАЄ" if mem.playing else ("ВОНО ПОВЗЕ" if near else "ТИША")
			var sc := Color(1, 0.35, 0.3, 1.0 if fmod(_t, 0.6) < 0.35 else 0.3) if near and not mem.playing else Color(0.86, 0.94, 0.82)
			var sw := font.get_string_size(state, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
			draw_string(font, Vector2(x0 + 340 - sw, y0 + 18), state, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, sc)
			var bar := Rect2(x0, y0 + 30, 340, 18)
			draw_rect(bar, Color(0.02, 0.06, 0.03, 0.85))
			# how close it is: full bar = right behind you
			var k: float = mem.danger_level()
			draw_rect(Rect2(bar.position, Vector2(bar.size.x * k, bar.size.y)), Color(0.3, 0.85, 0.4).lerp(Color(1, 0.3, 0.25), k))
			for i in 10:
				draw_line(bar.position + Vector2(i * 34, 0), bar.position + Vector2(i * 34, 18), Color(0, 0, 0, 0.6), 2)
			draw_rect(bar, hot, false, 2)
			y0 += 70
		draw_string(font, Vector2(x0, y0 + 18), "ДЛЯ ЗАПИСУ", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, hot)
		for i in ITEMS.size():
			var id: String = ITEMS[i]
			var r := Rect2(x0 + i * 116, y0 + 30, 106, 46)
			var got: bool = id in mem.have
			draw_rect(r, Color(0.78, 0.86, 0.72, 0.92) if got else Color(0.02, 0.06, 0.03, 0.8))
			draw_rect(r, Color(0.2, 0.45, 0.25), false, 2)
			var txt: String = ITEM_NAMES[id] if got else "?"
			var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
			draw_string(font, r.position + Vector2((r.size.x - w) / 2, 29), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.05, 0.12, 0.06) if got else Color(0.45, 0.6, 0.48))


# ----------------------------------------------------------------- build

func _ready() -> void:
	_rng.seed = 1985
	_build_env()
	_build_floors()
	_build_furniture()
	_build_posters()
	_build_masks()
	_build_player()
	_build_hum()
	_build_nika()
	_build_interactables()
	cam = Camera3D.new()
	cam.fov = 46
	add_child(cam)
	_snap_cam()
	hud = Hud.new(self)
	if hud_root:
		hud_root.add_child(hud)
	if touch:
		touch.set_wind_label("ГРАТИ")


func _exit_tree() -> void:
	if hud:
		hud.queue_free()
	if touch:
		touch.set_wind_label("ЗАВЕСТИ")
	if sfx:
		sfx.stop_loop("hum", 0.3)
		sfx.stop_loop("heartbeat", 0.3)
		sfx.stop_loop("static", 0.3)
		sfx.stop_loop("drone_mem", 0.5)


func _build_env() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.0, 0.0, 0.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.38, 0.32)
	env.ambient_light_energy = 0.9
	env.fog_enabled = true
	env.fog_light_color = Color(0.01, 0.03, 0.015)
	env.fog_density = 0.025
	we.environment = env
	add_child(we)


func _wall_x(z: float, x0: float, x1: float, h: float, gaps: Array = []) -> void:
	var cuts := [x0]
	for g in gaps:
		cuts.append(g[0])
		cuts.append(g[1])
	cuts.append(x1)
	for i in range(0, cuts.size(), 2):
		var a: float = cuts[i]
		var b: float = cuts[i + 1]
		if b - a < 0.01:
			continue
		var c := Vector3((a + b) / 2.0, h / 2.0, z)
		Gfx.box(self, Vector3(b - a, h, 0.15), c, Color(0.42, 0.46, 0.4))
		if h < 1.0:
			Gfx.box(self, Vector3(b - a, 0.03, 0.17), c + Vector3(0, h / 2.0, 0), Color(0.14, 0.17, 0.14))
		Gfx.collider(self, Vector3(b - a, WALL_H, 0.15), Vector3(c.x, WALL_H / 2.0, z))


func _wall_z(x: float, z0: float, z1: float, h: float, gaps: Array = []) -> void:
	var cuts := [z0]
	for g in gaps:
		cuts.append(g[0])
		cuts.append(g[1])
	cuts.append(z1)
	for i in range(0, cuts.size(), 2):
		var a: float = cuts[i]
		var b: float = cuts[i + 1]
		if b - a < 0.01:
			continue
		var c := Vector3(x, h / 2.0, (a + b) / 2.0)
		Gfx.box(self, Vector3(0.15, h, b - a), c, Color(0.42, 0.46, 0.4))
		if h >= 1.0:
			Gfx.box(self, Vector3(0.17, 0.9, b - a), Vector3(x, 0.45, c.z), Color(0.22, 0.2, 0.16))
		else:
			Gfx.box(self, Vector3(0.17, 0.03, b - a), Vector3(x, h, c.z), Color(0.14, 0.17, 0.14))
		Gfx.collider(self, Vector3(0.15, WALL_H, b - a), Vector3(x, WALL_H / 2.0, c.z))


func _build_floors() -> void:
	var floors := {"hall": Color(0.36, 0.3, 0.22), "living": Color(0.4, 0.28, 0.18), "kitchen": Color(0.5, 0.5, 0.44),
		"garage": Color(0.3, 0.31, 0.3), "landing": Color(0.36, 0.3, 0.22), "nika": Color(0.34, 0.26, 0.3),
		"parents": Color(0.38, 0.28, 0.2), "denys": Color(0.3, 0.27, 0.22)}
	for k in ROOMS:
		var r: Rect2 = ROOMS[k]
		Gfx.plane(self, r.size, Vector3(r.get_center().x, 0, r.get_center().y), floors[k], 0.0, 4)
	# ground floor
	_wall_x(0.0, 0.0, 12.0, WALL_H)
	_wall_x(8.0, 0.0, 12.0, LOW_H, [[5.0, 6.0]])
	_wall_z(0.0, 0.0, 8.0, WALL_H)
	_wall_z(12.0, 0.0, 8.0, WALL_H)
	_wall_z(4.0, 0.0, 8.0, LOW_H, [[1.9, 3.1], [5.9, 7.1]])
	_wall_x(5.0, 0.0, 4.0, LOW_H, [[1.4, 2.6]])
	_wall_z(7.0, 0.0, 8.0, LOW_H, [[3.4, 4.6]])
	# the garage door (locked), hinged at the hall side
	garage_pivot = Node3D.new()
	garage_pivot.position = Vector3(7.0, 0, 3.4)
	add_child(garage_pivot)
	Gfx.box(garage_pivot, Vector3(0.08, 2.2, 1.2), Vector3(0, 1.1, 0.6), Color(0.3, 0.33, 0.36))
	Gfx.box(garage_pivot, Vector3(0.1, 0.12, 0.2), Vector3(-0.06, 1.1, 1.0), Color(0.7, 0.68, 0.6))
	var sb := Gfx.collider(self, Vector3(0.12, WALL_H, 1.2), Vector3(7.0, WALL_H / 2.0, 4.0))
	garage_col = sb.get_child(0) as CollisionShape3D
	# staircase going up along the hall's north wall
	for i in 6:
		Gfx.box(self, Vector3(1.4, 0.16 * (i + 1), 0.3), Vector3(5.5, 0.08 * (i + 1), 1.9 - i * 0.3), Color(0.32, 0.24, 0.16))
	Gfx.box(self, Vector3(0.06, 1.0, 1.9), Vector3(4.75, 0.9, 1.0), Color(0.2, 0.14, 0.1))
	# upstairs
	_wall_x(0.0, UP, UP + 11.0, WALL_H)
	_wall_x(8.0, UP, UP + 11.0, LOW_H)
	_wall_z(UP, 0.0, 8.0, WALL_H)
	_wall_z(UP + 11.0, 0.0, 8.0, WALL_H)
	_wall_z(UP + 4.0, 0.0, 8.0, LOW_H, [[1.4, 2.6], [5.4, 6.6]])
	_wall_x(4.0, UP, UP + 4.0, LOW_H)
	_wall_z(UP + 7.0, 0.0, 8.0, LOW_H, [[3.4, 4.6]])
	# stairwell opening upstairs (a railing around it)
	Gfx.box(self, Vector3(1.6, 0.02, 1.9), Vector3(UP + 5.5, 0.011, 1.0), Color(0.03, 0.03, 0.03))
	Gfx.box(self, Vector3(0.06, 0.9, 1.9), Vector3(UP + 6.3, 0.45, 1.05), Color(0.2, 0.14, 0.1), true)
	Gfx.box(self, Vector3(1.0, 0.9, 0.06), Vector3(UP + 5.8, 0.45, 2.0), Color(0.2, 0.14, 0.1), true)
	for p in [Vector3(1.5, 2.0, 0.1), Vector3(UP + 9.0, 2.0, 0.1)]:
		Gfx.clock(self, p, 0.24)


func _furn(size: Vector3, pos: Vector3, c: Color) -> MeshInstance3D:
	return Gfx.box(self, size, pos, c, true)


## The house is crammed: three generations never threw anything away.
func _build_furniture() -> void:
	var wood := Color(0.34, 0.22, 0.13)
	var dark := Color(0.2, 0.14, 0.1)
	var cloth := Color(0.3, 0.36, 0.3)
	var card := Color(0.5, 0.42, 0.3)
	# hall
	_furn(Vector3(0.5, 1.9, 0.5), Vector3(4.35, 0.95, 7.6), dark)
	_furn(Vector3(0.45, 0.8, 0.9), Vector3(6.7, 0.4, 6.0), wood)
	Gfx.box(self, Vector3(0.25, 0.14, 0.2), Vector3(6.7, 0.87, 5.8), Color(0.1, 0.1, 0.1))
	_furn(Vector3(0.6, 0.6, 0.6), Vector3(4.4, 0.3, 4.6), card)
	_furn(Vector3(0.5, 0.45, 0.5), Vector3(4.4, 0.83, 4.6), card)
	Gfx.box(self, Vector3(1.4, 0.012, 3.0), Vector3(5.5, 0.01, 5.2), Color(0.4, 0.12, 0.1))
	# living room: a sofa wall, cupboards, boxes, a piano nobody plays
	_furn(Vector3(2.2, 0.45, 0.9), Vector3(1.4, 0.225, 0.6), cloth)
	Gfx.box(self, Vector3(2.2, 0.5, 0.2), Vector3(1.4, 0.7, 0.25), cloth)
	_furn(Vector3(0.9, 1.3, 0.5), Vector3(3.3, 0.65, 0.4), Color(0.08, 0.06, 0.05))
	_furn(Vector3(0.6, 2.0, 1.4), Vector3(0.35, 1.0, 2.6), wood)
	# a low table in the middle of the room, buried in vinyl
	_furn(Vector3(1.2, 0.45, 0.7), Vector3(1.9, 0.225, 2.5), wood)
	for i in 7:
		var rec := Gfx.box(self, Vector3(0.31, 0.012 + 0.004 * i, 0.31), Vector3(1.55 + (i % 3) * 0.32, 0.46 + 0.012 * (i / 3), 2.4 + (i % 2) * 0.18),
			[Color(0.8, 0.3, 0.2), Color(0.15, 0.15, 0.16), Color(0.85, 0.8, 0.5), Color(0.3, 0.45, 0.6)][i % 4])
		rec.rotation.y = _rng.randf_range(-0.5, 0.5)
	# the record player on a bedside cabinet by the wall
	_furn(Vector3(0.5, 0.6, 0.45), Vector3(3.6, 0.3, 3.2), dark)
	Gfx.box(self, Vector3(0.42, 0.1, 0.36), Vector3(3.6, 0.65, 3.2), Color(0.55, 0.45, 0.32))
	var platter := Gfx.cyl(self, 0.15, 0.15, 0.015, Vector3(3.58, 0.71, 3.2), Color(0.06, 0.06, 0.06), 12)
	platter.name = "Platter"
	Gfx.cyl(platter, 0.05, 0.05, 0.004, Vector3(0, 0.01, 0), Color(0.85, 0.3, 0.2), 8)
	Gfx.box(self, Vector3(0.02, 0.02, 0.22), Vector3(3.74, 0.73, 3.18), Color(0.75, 0.75, 0.72)).rotation.y = 0.3
	_furn(Vector3(0.5, 0.5, 0.5), Vector3(3.5, 0.25, 4.4), card)
	_furn(Vector3(0.5, 0.5, 0.5), Vector3(0.5, 0.25, 4.4), card)
	_furn(Vector3(0.7, 0.9, 0.5), Vector3(1.2, 0.45, 4.5), dark)
	Gfx.box(self, Vector3(0.5, 0.36, 0.3), Vector3(1.2, 1.08, 4.5), Color(0.16, 0.16, 0.17))
	var screen := Gfx.box(self, Vector3(0.4, 0.28, 0.02), Vector3(1.2, 1.08, 4.34), Color(0.45, 0.6, 0.5), false, 0.8)
	screen.name = "TV"
	# kitchen
	_furn(Vector3(3.6, 0.9, 0.6), Vector3(1.9, 0.45, 7.6), Color(0.52, 0.52, 0.48))
	_furn(Vector3(0.6, 1.7, 0.6), Vector3(0.35, 0.85, 5.4), Color(0.75, 0.76, 0.72))
	_furn(Vector3(1.2, 0.75, 0.8), Vector3(2.2, 0.375, 6.3), wood)
	for x in [1.5, 2.9]:
		_furn(Vector3(0.4, 0.45, 0.4), Vector3(x, 0.225, 6.3), dark)
	_furn(Vector3(0.5, 0.5, 0.5), Vector3(3.5, 0.25, 5.4), card)
	# garage: drum kit, amps, a sofa, the rehearsal corner
	Gfx.box(self, Vector3(4.8, 0.01, 7.8), Vector3(9.5, 0.006, 4.0), Color(0.24, 0.25, 0.24))
	_furn(Vector3(0.7, 0.9, 0.5), Vector3(11.4, 0.45, 1.0), Color(0.08, 0.08, 0.08))
	Gfx.box(self, Vector3(0.5, 0.5, 0.02), Vector3(11.4, 0.55, 1.26), Color(0.2, 0.2, 0.2))
	_furn(Vector3(0.6, 0.7, 0.45), Vector3(7.9, 0.35, 0.6), Color(0.08, 0.08, 0.08))
	for d in [[Vector3(9.4, 0.3, 1.0), 0.32], [Vector3(10.0, 0.5, 1.1), 0.2], [Vector3(8.9, 0.5, 1.2), 0.18]]:
		Gfx.cyl(self, d[1], d[1], 0.3, d[0], Color(0.55, 0.12, 0.1), 10)
	Gfx.collider(self, Vector3(1.6, 1.0, 0.9), Vector3(9.4, 0.5, 1.0))
	Gfx.cyl(self, 0.22, 0.22, 0.01, Vector3(10.4, 0.95, 0.8), Color(0.75, 0.62, 0.3), 10)
	_furn(Vector3(2.0, 0.45, 0.8), Vector3(9.5, 0.225, 7.4), Color(0.3, 0.2, 0.22))
	_furn(Vector3(0.5, 1.6, 2.0), Vector3(11.7, 0.8, 5.5), Color(0.3, 0.3, 0.32))
	Gfx.box(self, Vector3(0.6, 0.01, 0.4), Vector3(8.6, 0.012, 3.2), Color(0.05, 0.05, 0.05))
	# upstairs: Nika's room
	var u := UP
	_furn(Vector3(0.9, 0.45, 1.9), Vector3(u + 0.5, 0.225, 1.2), Color(0.5, 0.42, 0.5))
	_furn(Vector3(1.0, 0.75, 0.55), Vector3(u + 2.6, 0.375, 0.35), wood)
	_furn(Vector3(0.6, 1.9, 0.5), Vector3(u + 3.6, 0.95, 3.6), dark)
	_furn(Vector3(0.5, 0.5, 0.5), Vector3(u + 1.5, 0.25, 3.5), card)
	Gfx.box(self, Vector3(1.4, 0.012, 1.0), Vector3(u + 2.0, 0.01, 2.2), Color(0.25, 0.3, 0.45))
	# parents' room: wardrobes, a bed, boxes stacked to the ceiling
	_furn(Vector3(1.6, 0.5, 2.0), Vector3(u + 1.2, 0.25, 6.6), Color(0.5, 0.44, 0.38))
	_furn(Vector3(0.6, 2.2, 1.6), Vector3(u + 0.35, 1.1, 4.9), wood)
	_furn(Vector3(1.2, 2.2, 0.6), Vector3(u + 2.9, 1.1, 4.35), wood)
	_furn(Vector3(0.5, 1.0, 0.5), Vector3(u + 3.5, 0.5, 7.5), card)
	_furn(Vector3(0.5, 0.6, 0.5), Vector3(u + 2.7, 0.3, 7.6), card)
	_furn(Vector3(0.6, 0.5, 0.6), Vector3(u + 2.3, 0.25, 5.6), card)
	# landing: a dresser and more boxes
	_furn(Vector3(0.5, 1.0, 1.0), Vector3(u + 4.35, 0.5, 4.0), wood)
	_furn(Vector3(0.5, 0.5, 0.5), Vector3(u + 6.6, 0.25, 7.5), card)
	_furn(Vector3(0.5, 0.5, 0.5), Vector3(u + 6.6, 0.25, 5.2), card)
	# Denys's room: a mattress, drum pads, cassette towers
	_furn(Vector3(1.0, 0.25, 2.0), Vector3(u + 10.4, 0.125, 6.8), Color(0.4, 0.38, 0.36))
	_furn(Vector3(1.2, 0.75, 0.6), Vector3(u + 9.0, 0.375, 0.35), wood)
	_furn(Vector3(0.4, 1.4, 0.4), Vector3(u + 7.4, 0.7, 7.5), Color(0.1, 0.1, 0.1))
	_furn(Vector3(0.4, 1.4, 0.4), Vector3(u + 10.7, 0.7, 2.6), Color(0.1, 0.1, 0.1))
	_furn(Vector3(0.6, 0.6, 0.6), Vector3(u + 8.4, 0.3, 4.6), card)
	Gfx.cyl(self, 0.18, 0.18, 0.06, Vector3(u + 9.6, 0.4, 3.4), Color(0.2, 0.2, 0.2), 10)
	# guitars hung on the walls: the ones that work, the ones that don't, and dad's old acoustic
	for g in [[Vector3(11.85, 1.5, 6.6), -PI / 2, 6], [Vector3(11.85, 1.5, 7.3), -PI / 2, 4], [Vector3(4.12, 1.45, 1.4), PI / 2, 6],
			[Vector3(u + 10.85, 1.5, 1.3), -PI / 2, 6], [Vector3(u + 7.6, 1.5, 0.12), 0.0, 3], [Vector3(0.12, 1.55, 3.9), PI / 2, 6]]:
		var gt := Shop.make_guitar(g[2])
		gt.position = g[0]
		gt.rotation = Vector3(0, g[1], 0)
		add_child(gt)


## Posters of the bands the kids loved. All invented: Mryakove's own tape-trading scene.
func _build_posters() -> void:
	var posters := [
		# [pos, facing (rot_y), size, bg, ink, title, sub]
		[Vector3(0.09, 1.6, 1.2), PI / 2, Vector2(0.6, 0.85), Color(0.75, 0.7, 0.2), Color(0.1, 0.08, 0.05), "ТИХИЙ\nГУЛ", "ТУР «БЕТОН» 85"],
		[Vector3(11.9, 1.7, 3.0), -PI / 2, Vector2(0.7, 0.9), Color(0.18, 0.2, 0.22), Color(0.85, 0.85, 0.8), "СІРИЙ\nСІЧЕНЬ", "ПЕРШИЙ КОНЦЕРТ · СУБОТА"],
		[Vector3(9.5, 1.7, 0.09), 0.0, Vector2(0.8, 0.6), Color(0.6, 0.15, 0.12), Color(0.95, 0.9, 0.75), "МОКРИЙ\nАСФАЛЬТ", "альбом «ІРЖА»"],
		[Vector3(UP + 1.5, 1.6, 0.09), 0.0, Vector2(0.6, 0.85), Color(0.3, 0.45, 0.62), Color(0.95, 0.95, 0.9), "КИСІЛЬ", "«ДОВГА ЗИМА»"],
		[Vector3(UP + 0.09, 1.6, 2.6), PI / 2, Vector2(0.55, 0.75), Color(0.85, 0.82, 0.75), Color(0.2, 0.15, 0.12), "СІРИЙ\nСІЧЕНЬ", "Ніка · Кред · Льоха"],
		[Vector3(UP + 10.9, 1.6, 4.5), -PI / 2, Vector2(0.7, 0.9), Color(0.12, 0.12, 0.12), Color(0.85, 0.3, 0.25), "БЕЗ\nСИГНАЛУ", "МАГНІТИЗДАТ · 1984"],
		[Vector3(UP + 8.4, 1.7, 0.09), 0.0, Vector2(0.6, 0.6), Color(0.65, 0.55, 0.3), Color(0.15, 0.1, 0.05), "ТИХИЙ\nГУЛ", "«ПЛІВКА»"],
		[Vector3(4.09, 1.7, 4.0), PI / 2, Vector2(0.55, 0.75), Color(0.4, 0.5, 0.35), Color(0.95, 0.95, 0.85), "ГАРАЖ №7", "щочетверга · вхід вільний"],
	]
	for p in posters:
		var n := Node3D.new()
		n.position = p[0]
		n.rotation.y = p[1]
		add_child(n)
		var sz: Vector2 = p[2]
		Gfx.box(n, Vector3(sz.x, sz.y, 0.01), Vector3.ZERO, p[3])
		# a torn corner and a band of noise: photocopied, glued up, peeled off and glued back
		Gfx.box(n, Vector3(sz.x * 0.9, sz.y * 0.12, 0.012), Vector3(0, -sz.y * 0.22, 0.001), (p[3] as Color).darkened(0.35))
		Gfx.label(n, p[5], Vector3(0, sz.y * 0.12, 0.012), 0.0026, p[4], 40)
		Gfx.label(n, p[6], Vector3(0, -sz.y * 0.38, 0.012), 0.0014, p[4], 32)


## Masks for the gig, papier-mache over balloons: the band was going to play without faces.
func _build_masks() -> void:
	var u := UP
	var masks := [
		[Vector3(u + 7.12, 1.7, 1.2), PI / 2, 0], [Vector3(u + 7.12, 1.7, 2.2), PI / 2, 1], [Vector3(u + 7.12, 1.7, 6.0), PI / 2, 2],
		[Vector3(u + 9.6, 1.75, 0.12), 0.0, 3], [Vector3(u + 10.85, 1.7, 5.6), -PI / 2, 1], [Vector3(u + 6.85, 1.75, 5.0), -PI / 2, 0],
		[Vector3(u + 6.85, 1.75, 6.4), -PI / 2, 3],
	]
	for m in masks:
		var n := Node3D.new()
		n.position = m[0]
		n.rotation.y = m[1]
		add_child(n)
		_mask(n, m[2])


func _mask(n: Node3D, style: int) -> void:
	var hole := Color(0.01, 0.01, 0.01)
	match style:
		0:  # bone-white, stitched shut mouth
			Gfx.box(n, Vector3(0.24, 0.32, 0.04), Vector3.ZERO, Color(0.86, 0.84, 0.76))
			for side in [-1.0, 1.0]:
				Gfx.box(n, Vector3(0.06, 0.035, 0.01), Vector3(side * 0.055, 0.05, 0.022), hole)
			Gfx.box(n, Vector3(0.12, 0.006, 0.01), Vector3(0, -0.08, 0.022), Color(0.3, 0.05, 0.05))
			for i in 5:
				Gfx.box(n, Vector3(0.004, 0.03, 0.01), Vector3(-0.05 + i * 0.025, -0.08, 0.023), Color(0.2, 0.15, 0.12))
		1:  # sackcloth with a long crooked nose
			Gfx.box(n, Vector3(0.26, 0.34, 0.05), Vector3.ZERO, Color(0.55, 0.45, 0.3))
			for side in [-1.0, 1.0]:
				Gfx.ball(n, 0.03, Vector3(side * 0.06, 0.06, 0.02), hole, 6)
			var nose := Gfx.cyl(n, 0.005, 0.03, 0.18, Vector3(0.01, -0.02, 0.1), Color(0.6, 0.5, 0.34), 5)
			nose.rotation = Vector3(PI / 2 - 0.3, 0, 0.2)
		2:  # rubber, with a tube where the mouth should be
			Gfx.box(n, Vector3(0.24, 0.3, 0.05), Vector3.ZERO, Color(0.12, 0.12, 0.12))
			for side in [-1.0, 1.0]:
				Gfx.cyl(n, 0.045, 0.045, 0.02, Vector3(side * 0.06, 0.05, 0.03), Color(0.5, 0.7, 0.55), 8, 0.4).rotation.x = PI / 2
			Gfx.cyl(n, 0.035, 0.04, 0.12, Vector3(0, -0.08, 0.07), Color(0.18, 0.18, 0.18), 6).rotation.x = PI / 2
		3:  # a doll's face, cracked, with one eye painted shut
			Gfx.ball(n, 0.15, Vector3.ZERO, Color(0.92, 0.86, 0.82), 8).scale = Vector3(1, 1.2, 0.35)
			Gfx.ball(n, 0.025, Vector3(-0.05, 0.04, 0.05), hole, 6)
			Gfx.box(n, Vector3(0.05, 0.006, 0.01), Vector3(0.05, 0.04, 0.052), Color(0.3, 0.1, 0.1))
			Gfx.box(n, Vector3(0.004, 0.16, 0.01), Vector3(0.02, -0.02, 0.052), Color(0.2, 0.1, 0.08)).rotation.z = 0.3
			Gfx.box(n, Vector3(0.06, 0.01, 0.01), Vector3(0, -0.08, 0.05), Color(0.5, 0.1, 0.1))


func _build_player() -> void:
	player = CharacterBody3D.new()
	player.collision_layer = 2
	player.collision_mask = 1 | 4
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.26
	cap.height = 1.7
	cs.shape = cap
	cs.position.y = 0.85
	player.add_child(cs)
	add_child(player)
	player.global_position = PLAYER_SPAWN
	# Denys: long light hair, a striped shirt two sizes too big, torn jeans
	var hair := Color(0.86, 0.78, 0.52)
	pmodel = Gfx.person({"height": 1.78, "coat": Color(0.62, 0.3, 0.22), "head": "long", "hair": hair, "skin": Color(0.84, 0.74, 0.66), "legs": Color(0.32, 0.4, 0.55)})
	player.add_child(pmodel)
	var body: Node3D = pmodel.get_node("Body")
	for i in 4:
		Gfx.cyl(body, 0.215 + i * 0.016, 0.225 + i * 0.016, 0.06, Vector3(0, 0.75 + i * 0.18, 0), Color(0.86, 0.8, 0.62), 6)
	Gfx.box(pmodel.get_node("Body/Head"), Vector3(0.26, 0.42, 0.08), Vector3(0, -0.24, 0.1), hair)
	lamp = OmniLight3D.new()
	lamp.position = Vector3(0.3, 1.1, -0.1)
	lamp.light_color = Color(0.85, 1.0, 0.85)
	lamp.light_energy = 3.4
	lamp.omni_range = 9.0
	lamp.omni_attenuation = 1.2
	pmodel.add_child(lamp)


## The Mask: something long and thin that crawls on all fours, face hidden behind a mask of
## papier-mache, rivets and a zip for a mouth. It can't stand music.
func _build_hum() -> void:
	hum = CharacterBody3D.new()
	hum.collision_layer = 4
	hum.collision_mask = 1
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.26
	cap.height = 1.0
	cs.shape = cap
	cs.position.y = 0.5
	hum.add_child(cs)
	add_child(hum)
	hum.global_position = HUM_HOME
	hmodel = Node3D.new()
	add_child(hmodel)
	hmodel.top_level = true
	hmodel.global_position = HUM_HOME
	var skin := Color(0.5, 0.52, 0.48)
	var torso := Gfx.box(hmodel, Vector3(0.34, 0.22, 1.0), Vector3(0, 0.55, 0.1), skin)
	torso.rotation.x = -0.15
	Gfx.box(hmodel, Vector3(0.3, 0.06, 0.9), Vector3(0, 0.68, 0.12), Color(0.2, 0.2, 0.18))
	# four long legs, bent the wrong way
	for corner in [[-1.0, -0.3], [1.0, -0.3], [-1.0, 0.5], [1.0, 0.5]]:
		var leg := Node3D.new()
		leg.name = "Leg"
		leg.position = Vector3(corner[0] * 0.17, 0.6, corner[1])
		hmodel.add_child(leg)
		var up := Gfx.box(leg, Vector3(0.05, 0.6, 0.05), Vector3(corner[0] * 0.14, 0.12, 0), skin)
		up.rotation.z = corner[0] * -1.0
		var low := Gfx.box(leg, Vector3(0.045, 0.7, 0.045), Vector3(corner[0] * 0.36, -0.22, 0), skin)
		low.rotation.z = corner[0] * 0.35
	hhead = Node3D.new()
	hhead.position = Vector3(0, 0.62, -0.5)
	hmodel.add_child(hhead)
	# the mask: bone white, riveted, with a zip for a mouth and a nose of a rubber tube
	Gfx.box(hhead, Vector3(0.3, 0.36, 0.06), Vector3(0, 0, -0.04), Color(0.88, 0.85, 0.76), false, 0.35)
	for side in [-1.0, 1.0]:
		Gfx.box(hhead, Vector3(0.07, 0.03, 0.02), Vector3(side * 0.07, 0.06, -0.075), Color(0.01, 0.01, 0.01))
		Gfx.ball(hhead, 0.012, Vector3(side * 0.07, 0.06, -0.08), Color(0.5, 1.0, 0.55), 5, 2.0)
	Gfx.cyl(hhead, 0.02, 0.03, 0.08, Vector3(0, -0.01, -0.11), Color(0.15, 0.15, 0.15), 5).rotation.x = PI / 2
	Gfx.box(hhead, Vector3(0.18, 0.025, 0.02), Vector3(0, -0.1, -0.075), Color(0.4, 0.38, 0.34))
	for i in 7:
		Gfx.box(hhead, Vector3(0.008, 0.035, 0.022), Vector3(-0.08 + i * 0.027, -0.1, -0.078), Color(0.15, 0.13, 0.12))
	for p in [Vector2(-0.12, 0.15), Vector2(0.12, 0.15), Vector2(-0.13, -0.14), Vector2(0.13, -0.14), Vector2(0, 0.16)]:
		Gfx.ball(hhead, 0.012, Vector3(p.x, p.y, -0.075), Color(0.55, 0.55, 0.52), 4)
	# long hair-like cables hanging from the top of the mask
	for i in 5:
		Gfx.box(hhead, Vector3(0.015, 0.4, 0.015), Vector3(-0.1 + i * 0.05, 0.0, 0.03), Color(0.05, 0.05, 0.05))
	hhead.scale = Vector3.ONE * 1.5
	hmodel.visible = false
func _build_nika() -> void:
	nika = Gfx.person({"height": 1.66, "coat": Color(0.62, 0.66, 0.6), "skin": Color(0.86, 0.84, 0.8), "head": "long",
		"hair": Color(0.92, 0.86, 0.6), "legs": Color(0.25, 0.28, 0.36)})
	# long hair down the back
	var head: Node3D = nika.get_node("Body/Head")
	Gfx.box(head, Vector3(0.26, 0.55, 0.08), Vector3(0, -0.3, 0.1), Color(0.92, 0.86, 0.6))
	nika.position = Vector3(10.2, 0, 3.6)
	nika.rotation.y = PI * 0.5
	nika.visible = false
	add_child(nika)
	# her guitar against the amp: five strings, the thinnest one is missing
	guitar_prop = Shop.make_guitar(5)
	guitar_prop.position = Vector3(11.3, 0.62, 2.0)
	guitar_prop.rotation = Vector3(0, -PI / 2, -0.25)
	add_child(guitar_prop)


func _sparkle(id: String, pos: Vector3) -> void:
	var s := Gfx.box(self, Vector3(0.09, 0.09, 0.09), pos, Color(0.9, 1.0, 0.85), false, 2.0)
	s.rotation = Vector3(0.6, 0.6, 0)
	sparkles[id] = s


func _add(id: String, pos: Vector3, r: float, label: String, act: Callable, cond := Callable()) -> void:
	interactables.append({"id": id, "pos": pos, "r": r, "label": label, "act": act, "cond": cond})


func _build_interactables() -> void:
	var u := UP
	_add("front", Vector3(5.5, 0, 7.6), 0.9, "Вхідні двері", func(): await _says(["Відчиняю двері. За порогом — туман, густий, як вата.", "Якщо я вийду, то не знайду дороги назад. Ніка теж не знайшла."]))
	_add("answer", Vector3(6.4, 0, 5.8), 1.0, "Телефон", _answering_machine)
	_add("up", Vector3(5.5, 0, 2.3), 0.8, "Сходи нагору", func(): await _stairs(true))
	_add("down", Vector3(u + 5.5, 0, 2.5), 0.8, "Сходи вниз", func(): await _stairs(false))
	_add("garage", Vector3(6.5, 0, 4.0), 0.9, "Двері гаража", _garage_door, func(): return not garage_open)
	_add("tv", Vector3(1.6, 0, 3.8), 1.0, "Телевізор", func(): await _decoy_on(Vector3(1.2, 0, 4.2), ["Вмикаю телевізор на повну. Сніг і шипіння.", "Хай слухає його, а не мене."]))
	_add("records", Vector3(1.9, 0, 3.3), 0.8, "Платівки", func(): await _says(["Платівки від фарцовщиків, виміняні на базарі за джинси. «Тихий Гул — Дух підлітка», «Мокрий Асфальт — Іржа».", "Ніка затерла «Дух підлітка» до дірок. Казала, що це про нас."]))
	_add("player", Vector3(3.2, 0, 3.4), 0.8, "Програвач", func(): await _decoy_on(Vector3(3.6, 0, 3.2), ["Ставлю платівку й піднімаю голку на повну. Тріск, а потім гітари.", "Хай слухає музику, а не мене."], true))
	_add("radio", Vector3(1.9, 0, 6.9), 1.0, "Радіо на підвіконні", func(): await _decoy_on(Vector3(1.9, 0, 7.5), ["Кручу ручку гучності до упору. Між станціями — тільки шум."]))
	_add("fridge", Vector3(0.9, 0, 5.5), 0.8, "Холодильник", func(): await _says(["На холодильнику магніт і записка маминим почерком:", "«Діти, ми у бабусі до неділі. Не сваріться!»"]))
	_add("piano", Vector3(3.3, 0, 1.0), 0.9, "Піаніно", func(): await _says(["Бабусине піаніно. На кришці — мої медіатори й касети, звалені купою.", "Ніка вчила на ньому мелодії, а я підбирав їх на гітарі."]))
	_add("tape", Vector3(u + 2.6, 0, 1.0), 0.9, "Касета на столі", _take_tape, func(): return not ("tape" in have))
	_add("nika_bed", Vector3(u + 1.3, 0, 1.6), 0.9, "Ліжко Ніки", func(): await _says(["Ліжко застелене. На подушці — довга світла волосина.", "Під подушкою — зошит з текстами пісень. На останній сторінці: «Кред — придурок». І сердечко."]))
	_add("window", Vector3(u + 0.6, 0, 3.0), 0.8, "Вікно", func(): await _says(["За вікном нічого не видно. Тільки біле.", "На склі з того боку — відбиток долоні. Маленької."]))
	_add("deck", Vector3(u + 2.9, 0, 5.1), 0.9, "Шафа", _take_deck, func(): return not ("deck" in have))
	_add("p_bed", Vector3(u + 1.2, 0, 5.4), 0.9, "Батьківське ліжко", func(): await _says(["На ліжку — коробки з бабусиним посудом. Тут ніхто не спить уже років п'ять."]))
	_add("mic", Vector3(u + 9.0, 0, 1.0), 0.9, "Шухляда", _take_mic, func(): return not ("mic" in have))
	_add("drum", Vector3(u + 9.6, 0, 3.0), 0.8, "Підсилювач", func(): await _says(["Мій саморобний підсилювач. Я грав через нього щоночі, поки Ніка не стукала мені в стіну.", "Сьогодні вона не стукала."]))
	_add("masks", Vector3(u + 7.6, 0, 1.7), 0.8, "Маски", func(): await _says(["Маски для концерту. Ми ліпили їх з газет на повітряних кульках, три вечори поспіль.", "Ніка сказала: «Хай слухають музику, а не дивляться на наші пики»."]))
	_add("tapes", Vector3(u + 10.3, 0, 2.6), 0.8, "Касети", func(): await _says(["Сотні касет, переписаних з касет, переписаних з касет. Магнітиздат.", "Кожну я підписував сам. Ніка казала, що в мене почерк, як у лікаря."]))
	_add("nika", Vector3(9.6, 0, 3.6), 1.1, "Ніка", _finale, func(): return in_garage and not done)
	_sparkle("tape", Vector3(u + 2.6, 0.95, 0.4))
	_sparkle("deck", Vector3(u + 2.9, 1.0, 4.75))
	_sparkle("mic", Vector3(u + 9.0, 0.95, 0.4))
	Gfx.box(self, Vector3(0.11, 0.02, 0.07), Vector3(u + 2.6, 0.76, 0.4), Color(0.85, 0.85, 0.8)).name = "TapeProp"


# ----------------------------------------------------------------- flow

func begin() -> void:
	busy = true
	objective = "Знайди Ніку."
	sfx.loop("drone_mem", -10.0, 2.0, 0.8)
	await get_tree().create_timer(1.0).timeout
	await _says(["1985 рік. Листопад. Ніч перед нашим першим концертом у будинку культури.", "Ми з Нікою посварилися через дурницю. Через струну.", "Струни зараз не дістанеш. Вона грюкнула дверима й пішла в туман — до Льохи, у нього є запасні. Минуло три години."])
	busy = false


func _says(lines: Array, who := "Кред", face := "denys") -> void:
	var was := busy
	busy = true
	if touch:
		touch.release_all()
	for l in lines:
		await dlg.say(who, str(l), face)
	dlg.hide_box()
	busy = was


func _answering_machine() -> void:
	sfx.play("static", -10.0)
	await _says(["Телефон дзеленчить. Знімаю слухавку — тріск, як з телефонної будки.", "«Креде, це я... Льохи нема вдома. Тут такий туман, я не бачу ліхтарів...»", "«...Я чую, як ти граєш. Я йду на звук. Не вимикай...»", "Далі — тільки гул. Низький, як із колонки, коли висмикнеш шнур."])
	if not hum_active:
		await _wake_hum()


func _wake_hum() -> void:
	busy = true
	sfx.play("stinger", -8.0, 0.8)
	hum_active = true
	_hide_mask()
	hum_timer = 4.0
	await _says(["Нагорі щось важко пересунулося. Потім — шкряботіння, ніби по підлозі повзе щось довге.", "Я бачив його краєм ока: на чотирьох, а замість обличчя — маска. Біла, з заклепками, із застібкою замість рота.", "Я схопив татову гітару зі стіни. Коли я торкнувся струн, воно смикнулося й поповзло геть.", "Якщо Ніка йде на звук — треба дати їй звук. Записати репетицію й крутити в гаражі на повну, поки вона не почує.", "Магнітофон, мікрофон, чиста касета. Усе десь у цьому смітнику."])
	await _says([("Утримуйте ГРАТИ" if use_touch else "Утримуйте R") + ", щоб грати на татовій гітарі: поки вона звучить, Маска не підповзе. Під час гри стоїте на місці. Телевізор, радіо чи програвач на якийсь час відволікають її."], "", "")
	_update_objective()
	busy = false


func _update_objective() -> void:
	if have.size() < ITEMS.size():
		objective = "Знайди для запису: магнітофон, мікрофон, касету (%d/3)." % have.size()
	elif not garage_open:
		objective = "Іди в гараж, запиши репетицію."
	else:
		objective = "Гараж."


func _take(id: String, lines: Array, loud := 0.0) -> void:
	busy = true
	if touch:
		touch.release_all()
	if sparkles.has(id):
		sparkles[id].queue_free()
		sparkles.erase(id)
	if loud > 0.0:
		make_noise(loud)
	sfx.play("paper", -4.0, 1.2)
	have.append(id)
	await _says(lines)
	if not hum_active:
		await _wake_hum()
	_update_objective()
	busy = false


func _take_tape() -> void:
	var prop := get_node_or_null("TapeProp")
	if prop:
		prop.queue_free()
	await _take("tape", ["Чиста касета, ще в плівці. На вкладиші почерком Ніки: «СІРИЙ СІЧЕНЬ — ПЕРШИЙ КОНЦЕРТ».", "Вона купила її, щоб записати нас у суботу. Відклала зі стипендії."])


func _take_deck() -> void:
	sfx.play("door", -8.0, 1.4)
	await _take("deck", ["Шафа скрипнула на весь дім.", "Магнітофон «Весна», батьків. Мама сховала його сюди, бо ми «гримимо до півночі». Важкий, але живий."], 55.0)


func _take_mic() -> void:
	await _take("mic", ["Мікрофон, перемотаний ізоляцією. У шухляді, під зошитами.", "А під ним — запасна струна, ще в конверті. Перша, найтонша.", "Я сховав її від Ніки. Хотів, щоб вона попросила. Тепер я навіть не пам'ятаю, через що ми сварилися."])


func _stairs(up: bool) -> void:
	busy = true
	if touch:
		touch.release_all()
	make_noise(30.0)
	sfx.play("creak", -6.0, 0.9)
	await main.tween_post("darken", 0.0, 1.0, 0.25)
	player.global_position = Vector3(UP + 5.5, 0, 3.0) if up else Vector3(5.5, 0, 3.0)
	player.velocity = Vector3.ZERO
	_snap_cam()
	await main.tween_post("darken", 1.0, 0.0, 0.25)
	busy = false


func _garage_door() -> void:
	busy = true
	if have.size() < ITEMS.size():
		await _says(["Гараж. Без магнітофона, мікрофона й касети там нічого робити.", "Бракує: %s." % ", ".join(ITEMS.filter(func(i): return not (i in have)).map(func(i): return (ITEM_NAMES[i] as String).to_lower()))])
		busy = false
		return
	garage_open = true
	garage_col.set_deferred("disabled", true)
	sfx.play("click", -2.0)
	var tw := create_tween()
	tw.tween_property(garage_pivot, "rotation:y", 1.5, 1.2).set_trans(Tween.TRANS_SINE)
	sfx.play("door", -6.0, 0.9)
	await _says(["Замок клацнув. З гаража пахне холодом, бензином і нашими цигарками."])
	_update_objective()
	busy = false


func _enter_garage() -> void:
	in_garage = true
	busy = true
	if touch:
		touch.release_all()
	hum_active = false
	hum_state = "idle"
	hmodel.visible = false
	hum.global_position = HUM_RESPAWN
	sfx.stop_loop("hum", 0.8)
	sfx.stop_loop("heartbeat", 0.3)
	var tw := create_tween()
	tw.tween_property(garage_pivot, "rotation:y", 0.0, 0.8).set_trans(Tween.TRANS_SINE)
	garage_col.set_deferred("disabled", false)
	sfx.play("thud", -4.0)
	await get_tree().create_timer(0.6).timeout
	sfx.play("click", -4.0)
	sfx.loop("static", -18.0, 1.0)
	await _says(["Ставлю «Весну» на підсилювач. Касета, мікрофон, червона кнопка «ЗАПИС».", "Шипіння плівки. Рахую на чотири й граю нашу пісню. Сам, за двох."])
	sfx.play("riff", -4.0)
	await get_tree().create_timer(2.5).timeout
	nika.visible = true
	sfx.play("stinger", -14.0, 0.7)
	await _says(["Коли я підняв очі, вона стояла біля підсилювача. Спиною до мене. Волосся мокре від туману."])
	objective = "Ніка."
	busy = false


func _finale() -> void:
	busy = true
	if touch:
		touch.release_all()
	await dlg.say("Кред", "Ніко?.. Ти повернулася.", "denys")
	await dlg.say("Ніка", "Я йшла на звук. Довго йшла. А потім ти перестав грати.", "nika")
	await dlg.say("Кред", "Плівка ще крутиться. Червона кнопка горить. Я можу сказати в мікрофон що завгодно.", "denys")
	var pick := await dlg.choose(["«Ніко, пробач. Вертайся додому»", "Мовчки дограти пісню"])
	dlg.hide_box()
	done = true
	objective = ""
	cam_override = true
	var view := Transform3D(Basis(), Vector3(8.4, 3.4, 6.6)).looking_at(Vector3(10.4, 1.0, 3.2))
	var tw := create_tween()
	tw.tween_property(cam, "global_transform", view, 2.0).set_trans(Tween.TRANS_SINE)
	await tw.finished
	if pick == 0:
		recorded = true
		await _says(["Нахиляюся до мікрофона. Голос не слухається.", "«Ніко... Пробач мені. За струну, за все. Вертайся додому. Я буду грати, поки ти не прийдеш»."])
		var tg := create_tween()
		tg.tween_property(nika, "rotation:y", PI, 1.6).set_trans(Tween.TRANS_SINE)
		await tg.finished
		sfx.stop_loop("static", 0.4)
		sfx.play("chord", -2.0)
		await get_tree().create_timer(1.8).timeout
		await _says(["Вона обернулася. Вона почула.", "Касета ще довго крутилася вхолосту, а я все грав і грав."])
	else:
		sfx.play("riff", -6.0)
		await get_tree().create_timer(1.2).timeout
		sfx.play("static", -12.0)
		var tg := create_tween()
		tg.tween_property(nika, "position:x", 12.6, 3.2)
		await tg.finished
		nika.visible = false
		sfx.stop_loop("static", 0.6)
		await _says(["Я дограв до кінця. Без жодного слова.", "Коли я підняв очі, її вже не було. Тільки мокрі сліди до воріт, у туман."])
	await _says(["Тієї ночі я так і не сказав їй «пробач». Через дурну сварку, через струну.", "Вона пішла в туман, щоб дістати свою. І туман її не віддав.", "Наш перший концерт так і не відбувся."])
	finished.emit({"recorded": recorded, "deaths": deaths})


# ----------------------------------------------------------------- the Mask

## 0..1: how close the Mask is, for the HUD.
func danger_level() -> float:
	if not hum_active or hum_state != "crawl" or _floor_of(hum.global_position) != _floor_of(player.global_position):
		return 0.0
	return clampf(1.0 - (hum.global_position.distance_to(player.global_position) - 1.0) / 9.0, 0.0, 1.0)


## Kept for interactions that make a racket: it brings the Mask sooner.
func make_noise(amount: float, _at := Vector3.INF) -> void:
	if hum_active and hum_state == "away":
		hum_timer = maxf(0.5, hum_timer - amount / 10.0)


func _decoy_on(at: Vector3, lines: Array, record := false) -> void:
	busy = true
	await _says(lines)
	_decoy = 9.0 if record else 7.0
	_decoy_at = at
	sfx.play("static", -6.0)
	if record:
		sfx.play("riff", -6.0)
	busy = false


func _floor_of(p: Vector3) -> int:
	return 1 if p.x >= UP - 2.0 else 0


## The room on the player's floor that is farthest from them (where the Mask comes from).
func _far_room(from: Vector3) -> String:
	var best := ""
	var best_d := -1.0
	for k in ROOMS:
		if k == "garage":
			continue
		var c: Vector2 = (ROOMS[k] as Rect2).get_center()
		var cp := Vector3(c.x, 0, c.y)
		if _floor_of(cp) != _floor_of(from):
			continue
		var d := cp.distance_to(from)
		if d > best_d:
			best_d = d
			best = k
	return best


func _spawn_mask() -> void:
	var room := _far_room(player.global_position)
	var c: Vector2 = (ROOMS[room] as Rect2).get_center()
	hum.global_position = Vector3(c.x, 0, c.y)
	hmodel.global_position = hum.global_position
	_hum_room = room
	hum_state = "crawl"
	hum_timer = CRAWL_MAX
	hmodel.visible = true
	sfx.play("creak", -2.0, 0.6)
	sfx.loop("hum", -20.0, 1.0)


func _hide_mask() -> void:
	hum_state = "away"
	hum_timer = _rng.randf_range(AWAY_MIN, AWAY_MAX)
	hmodel.visible = false
	sfx.stop_loop("hum", 1.0)
	sfx.stop_loop("heartbeat", 0.6)


func _snap_cam() -> void:
	cam.global_position = player.global_position + Vector3(0, 7.2, 4.9)
	cam.look_at(player.global_position + Vector3(0, 0.6, 0))


func _face_angle(from: Vector3, to: Vector3) -> float:
	var d := to - from
	return atan2(-d.x, -d.z)


static func room_of(p: Vector3) -> String:
	for k in ROOMS:
		var r: Rect2 = ROOMS[k]
		if r.grow(-0.05).has_point(Vector2(p.x, p.z)):
			return k
	return ""


## The next point on the way from room `from` to room `to`: a doorway, or the goal itself.
## Returns [point, teleport_to] where teleport_to is the far end of the stairs (or INF).
static func next_waypoint(from: String, to: String, here: Vector3, goal: Vector3) -> Array:
	if from == "" or to == "" or from == to:
		return [goal, Vector3.INF]
	var prev := {from: ""}
	var queue := [from]
	while queue.size() > 0:
		var cur: String = queue.pop_front()
		if cur == to:
			break
		for d in DOORS:
			var nxt := ""
			if d[0] == cur:
				nxt = d[1]
			elif d[1] == cur:
				nxt = d[0]
			if nxt != "" and not prev.has(nxt):
				prev[nxt] = cur
				queue.append(nxt)
	if not prev.has(to):
		return [goal, Vector3.INF]
	var step := to
	while prev[step] != from:
		step = prev[step]
	for d in DOORS:
		var fwd: bool = d[0] == from and d[1] == step
		var back: bool = d[1] == from and d[0] == step
		if not (fwd or back):
			continue
		var near_p: Vector2 = d[2] if fwd else d[3]
		var far_p: Vector2 = d[3] if fwd else d[2]
		var door := Vector3(near_p.x, 0, near_p.y)
		if Vector2(here.x, here.z).distance_to(near_p) < 0.5:
			if near_p.distance_to(far_p) > 1.0:
				return [door, Vector3(far_p.x, 0, far_p.y)]
			var rc: Vector2 = (ROOMS[step] as Rect2).get_center()
			return [door + (Vector3(rc.x, 0, rc.y) - door).normalized() * 1.5, Vector3.INF]
		return [door, Vector3.INF]
	return [goal, Vector3.INF]


func _update_hum(delta: float) -> void:
	if hum_state == "away":
		hum_timer -= delta
		if hum_timer <= 0.0:
			_spawn_mask()
		return
	var hr := room_of(hum.global_position)
	if hr != "":
		_hum_room = hr
	var same := _floor_of(hum.global_position) == _floor_of(player.global_position)
	var dist := hum.global_position.distance_to(player.global_position)
	var goal := player.global_position
	var speed := CRAWL_SPEED
	if hum_state == "crawl":
		hum_timer -= delta
		if _decoy > 0.0:
			goal = _decoy_at
		if playing and same and dist < REPEL:
			# the guitar: it screeches and runs
			hum_state = "flee"
			_flee_room = _far_room(player.global_position)
			sfx.play("stinger", -10.0, 1.6)
			sfx.stop_loop("heartbeat", 0.6)
		elif hum_timer <= 0.0:
			hum_state = "flee"
			_flee_room = _far_room(player.global_position)
	if hum_state == "flee":
		speed = FLEE_SPEED
		var rc: Vector2 = (ROOMS[_flee_room] as Rect2).get_center()
		goal = Vector3(rc.x, 0, rc.y)
		if _hum_room == _flee_room or not same or dist > 9.0:
			_hide_mask()
			return
	elif playing and same and dist < REPEL + 0.5:
		speed = 0.0
	var wp := next_waypoint(_hum_room, room_of(goal) if room_of(goal) != "" else _hum_room, hum.global_position, goal)
	var tele: Vector3 = wp[1]
	if tele != Vector3.INF:
		hum.global_position = tele
		hmodel.global_position = tele
		return
	var d: Vector3 = (wp[0] as Vector3) - hum.global_position
	d.y = 0
	if d.length() > 0.05:
		d = d.normalized()
	hum.velocity = d * speed
	hum.move_and_slide()
	hmodel.global_position = hmodel.global_position.lerp(hum.global_position, minf(1.0, delta * 8.0))
	if d.length() > 0.1 and speed > 0.0:
		hmodel.rotation.y = lerp_angle(hmodel.rotation.y, atan2(-d.x, -d.z), minf(1.0, delta * 6.0))
	# a jerky crawl: legs twitch in turn, the mask tilts
	var ph := _t * (14.0 if speed > 0.0 else 3.0)
	var i := 0
	for leg in hmodel.get_children():
		if leg.name.begins_with("Leg"):
			(leg as Node3D).rotation.x = sin(ph + i * 1.7) * 0.45
			i += 1
	hhead.rotation.z = sin(_t * 2.3) * 0.35
	if hum_state == "crawl" and same and dist < 5.0 and not playing:
		sfx.loop("heartbeat", -4.0, 0.3)
	sfx.set_loop_volume("hum", clampf(-4.0 - dist * 2.2, -30.0, -4.0) if same else -32.0)
	if hum_state == "crawl" and same and dist < 0.9:
		_die()


func _die() -> void:
	busy = true
	deaths += 1
	if touch:
		touch.release_all()
	sfx.stop_loop("heartbeat", 0.2)
	sfx.play("thud", 2.0)
	sfx.play("stinger", -4.0, 1.4)
	main.hit_flash()
	var lines := [["Маска опинилася просто перед обличчям. Застібка на роті поповзла вбік."], ["Воно знову мене дістало. Треба грати, щойно чую скрип."], ["Грай, Креде. Воно не терпить музики."]]
	await _says(lines[mini(deaths - 1, 2)], "", "")
	player.global_position = PLAYER_SPAWN
	player.velocity = Vector3.ZERO
	_snap_cam()
	hum.global_position = HUM_RESPAWN
	hmodel.global_position = HUM_RESPAWN
	_hide_mask()
	busy = false


# ----------------------------------------------------------------- per-frame

func _physics_process(delta: float) -> void:
	if busy or done:
		player.velocity = Vector3.ZERO
		if playing:
			playing = false
		return
	var v := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if touch and touch.stick_vec.length() > 0.15:
		v = touch.stick_vec
	if v.length() > 1.0:
		v = v.normalized()
	playing = hum_active and Input.is_action_pressed("wind")
	if playing:
		v = Vector2.ZERO
		_strum -= delta
		if _strum <= 0.0:
			_strum = 1.15
			sfx.play("chord", -10.0, _rng.randf_range(0.97, 1.03))
	else:
		_strum = 0.0
	player.velocity = Vector3(v.x, 0, v.y) * PLAYER_SPEED
	player.move_and_slide()
	var moving := v.length() > 0.1
	if moving:
		pmodel.rotation.y = lerp_angle(pmodel.rotation.y, atan2(-v.x, -v.y), minf(1.0, delta * 12.0))
		_walk_ph += delta * 9.0 * v.length()
		Gfx.animate_walk(pmodel, _walk_ph, 1.0)
		var stp := int(_walk_ph / PI)
		if stp != _last_step:
			_last_step = stp
			sfx.play("step", -12.0, randf_range(0.9, 1.1))
			if _rng.randf() < 0.2:
				sfx.play("creak", -16.0, randf_range(0.8, 1.2))
	else:
		Gfx.animate_walk(pmodel, 0.0, 0.0)
	if _decoy > 0.0:
		_decoy -= delta
	if hum_active:
		_update_hum(delta)
	if garage_open and not in_garage and room_of(player.global_position) == "garage" and player.global_position.x > 7.5:
		_enter_garage()
		return
	_update_interact()


func _update_interact() -> void:
	current = null
	var best := 1e9
	for it in interactables:
		if it.cond.is_valid() and not it.cond.call():
			continue
		var d: float = Vector2(it.pos.x, it.pos.z).distance_to(Vector2(player.global_position.x, player.global_position.z))
		if d < it.r and d < best:
			best = d
			current = it
	prompt = current.label if current else ""
	if current and Input.is_action_just_pressed("interact"):
		prompt = ""
		var act: Callable = current.act
		busy = true
		await act.call()
		busy = false


func _process(delta: float) -> void:
	_t += delta
	var tv := get_node_or_null("TV") as MeshInstance3D
	if tv and _decoy > 0.0:
		tv.scale = Vector3.ONE * (1.0 + _rng.randf() * 0.05)
	var platter := get_node_or_null("Platter") as Node3D
	if platter and _decoy > 0.0:
		platter.rotation.y += delta * 3.5
	var danger := hum_active and hum_state == "hunt"
	lamp.light_energy = 3.4 * (1.0 if _rng.randf() > (0.12 if danger else 0.01) else _rng.randf_range(0.2, 0.6))
	for k in sparkles:
		var s: MeshInstance3D = sparkles[k]
		s.rotation.y += delta * 2.0
		s.scale = Vector3.ONE * (0.8 + sin(_t * 4.0) * 0.25)
	if main:
		main.set_pulse(0.35 + sin(_t * 7.0) * 0.15 if danger else 0.0)
	if not cam_override:
		var want := player.global_position + Vector3(0, 7.2, 4.9)
		cam.global_position = cam.global_position.lerp(want, minf(1.0, delta * 4.0))
