class_name MemoryBox
extends Node3D
## Memory of the music box: Stepan's flat, 1987. Find the lock code, keep the melody playing,
## reach the nursery, and decide whether the box will play again.

signal finished(result: Dictionary)

const ROOMS := {
	"hall": Rect2(0, 0, 3, 10),
	"living": Rect2(-7, 0, 7, 5.5),
	"kitchen": Rect2(-7, 5.5, 7, 4.5),
	"work": Rect2(3, 4.5, 6, 5.5),
	"nursery": Rect2(3, 0, 6, 4.5),
}
const DOORS := [
	["hall", "living", Vector2(0, 2.6)],
	["hall", "kitchen", Vector2(0, 8.0)],
	["hall", "work", Vector2(3, 7.5)],
	["living", "kitchen", Vector2(-3.5, 5.5)],
]
const WALL_H := 2.6
const LOW_H := 0.45
const PLAYER_SPAWN := Vector3(1.5, 0, 9.0)
const DOLL_HOME := Vector3(3.75, 0, 9.25)
const MONSTER_RESPAWN := Vector3(-6.2, 0, 0.9)
const DRAIN := 100.0 / 26.0
const WIND_RATE := 48.0
const MONSTER_SPEED := 2.45
const PLAYER_SPEED := 3.3

var main
var sfx: Sfx
var dlg: DialogueUI
var paper: PaperView
var lock: MusicLock
var touch: TouchControls
var hud_root: Control
var use_touch := false
var hud: Hud

var cam: Camera3D
var cam_override := false
var player: CharacterBody3D
var pmodel: Node3D
var lamp: OmniLight3D
var monster: CharacterBody3D
var mmodel: Node3D
var mhead: Node3D
var mkey: Node3D
var nursery_pivot: Node3D
var nursery_col: CollisionShape3D
var tv_mat: ShaderMaterial
var tv_light: OmniLight3D
var girl: Node3D
var sparkles := {}

var busy := true
var done := false
var has_box := false
var tension := 0.0
var capacity := 100.0
var silent_latch := false
var playing := false
var hiccup := 0.0
var wind_session := 0.0
var jammed := false
var unjammed := false
var monster_active := false
var nursery_open := false
var in_nursery := false
var lock_seen := false
var drawings: Array = []
var deaths := 0
var objective := ""
var prompt := ""
var unjam := -1.0
var interactables: Array = []
var current = null

var _t := 0.0
var _walk_ph := 0.0
var _last_step := 0
var _wind_tick := 0.0
var _m_jerk := 0.0
var _m_room := "work"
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
		obj.add_theme_color_override("font_color", Color(0.92, 0.84, 0.76))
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
		prm.add_theme_color_override("font_color", Color(1, 0.9, 0.82))
		prm.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
		add_child(prm)
		keys = Label.new()
		keys.anchor_top = 1.0
		keys.anchor_bottom = 1.0
		keys.offset_left = 40
		keys.offset_top = -48
		keys.offset_right = 900
		keys.text = "WASD / стрілки — рух   ·   E — дія   ·   R (утримуй) — завести скриньку"
		keys.add_theme_font_size_override("font_size", 19)
		keys.add_theme_color_override("font_color", Color(0.6, 0.52, 0.48))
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
		if mem.has_box:
			draw_string(font, Vector2(x0, y0 + 18), "ПРУЖИНА", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0.86, 0.3, 0.24))
			var state := "ГРАЄ" if mem.playing else "ТИША"
			if mem.jammed:
				state = "ЗАКЛИНИЛО"
			var sc := Color(0.92, 0.84, 0.76) if mem.playing else Color(1, 0.25, 0.2, 1.0 if fmod(_t, 0.6) < 0.35 else 0.3)
			var sw := font.get_string_size(state, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
			draw_string(font, Vector2(x0 + 340 - sw, y0 + 18), state, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, sc)
			var bar := Rect2(x0, y0 + 30, 340, 18)
			draw_rect(bar, Color(0.07, 0.02, 0.02, 0.85))
			draw_rect(Rect2(bar.position, Vector2(bar.size.x * mem.capacity / 100.0, bar.size.y)), Color(0.2, 0.05, 0.04, 0.9))
			draw_rect(Rect2(bar.position, Vector2(bar.size.x * mem.tension / 100.0, bar.size.y)), Color(0.82, 0.2, 0.15))
			for i in 10:
				draw_line(bar.position + Vector2(i * 34, 0), bar.position + Vector2(i * 34, 18), Color(0, 0, 0, 0.6), 2)
			draw_rect(bar, Color(0.86, 0.3, 0.24), false, 2)
			y0 += 70
		var names := {1: "ЛЯ", 2: "ДО", 3: "МІ", 4: "РЕ"}
		draw_string(font, Vector2(x0, y0 + 18), "МАЛЮНКИ ОЛІ", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0.86, 0.3, 0.24))
		for i in 4:
			var r := Rect2(x0 + i * 88, y0 + 30, 78, 46)
			var got: bool = (i + 1) in mem.drawings
			draw_rect(r, Color(0.82, 0.76, 0.64, 0.92) if got else Color(0.07, 0.02, 0.02, 0.8))
			draw_rect(r, Color(0.5, 0.12, 0.1), false, 2)
			var txt: String = ("%d·%s" % [i + 1, names[i + 1]]) if got else "?"
			var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
			draw_string(font, r.position + Vector2((r.size.x - w) / 2, 31), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0.15, 0.05, 0.04) if got else Color(0.6, 0.5, 0.45))
		if mem.unjam >= 0.0:
			var c := size / 2.0 + Vector2(0, 120)
			var r := Rect2(c - Vector2(220, 14), Vector2(440, 28))
			draw_rect(r, Color(0.07, 0.02, 0.02, 0.9))
			draw_rect(Rect2(r.position, Vector2(r.size.x * mem.unjam, r.size.y)), Color(0.82, 0.2, 0.15))
			draw_rect(r, Color(0.86, 0.3, 0.24), false, 2)
			var tx := "Утримуйте ЗАВЕСТИ" if mem.use_touch else "Утримуйте R"
			var tw := font.get_string_size(tx, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
			draw_string(font, Vector2(c.x - tw / 2, r.position.y - 14), tx, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(1, 0.9, 0.82))


# ----------------------------------------------------------------- build

func _ready() -> void:
	_rng.seed = 1987
	_build_env()
	_build_rooms()
	_build_furniture()
	_build_player()
	_build_doll()
	_build_girl()
	_build_interactables()
	cam = Camera3D.new()
	cam.fov = 46
	add_child(cam)
	cam.global_position = player.global_position + Vector3(0, 7.2, 4.9)
	cam.look_at(player.global_position + Vector3(0, 0.6, 0))
	hud = Hud.new(self)
	hud_root.add_child(hud)


func _exit_tree() -> void:
	if hud:
		hud.queue_free()
	sfx.box_stop()
	sfx.stop_loop("heartbeat", 0.3)


func _build_env() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.0, 0.0, 0.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.4, 0.34, 0.32)
	env.ambient_light_energy = 0.55
	env.fog_enabled = true
	env.fog_light_color = Color(0.03, 0.01, 0.01)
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
		Gfx.box(self, Vector3(b - a, h, 0.15), c, Color(0.5, 0.42, 0.38))
		if h < 1.0:
			Gfx.box(self, Vector3(b - a, 0.03, 0.17), c + Vector3(0, h / 2.0, 0), Color(0.2, 0.15, 0.13))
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
		Gfx.box(self, Vector3(0.15, h, b - a), c, Color(0.5, 0.42, 0.38))
		Gfx.box(self, Vector3(0.17, 0.9, b - a), Vector3(x, 0.45, c.z), Color(0.32, 0.22, 0.17))
		Gfx.collider(self, Vector3(0.15, WALL_H, b - a), Vector3(x, WALL_H / 2.0, c.z))


func _build_rooms() -> void:
	var floors := {"hall": Color(0.45, 0.38, 0.32), "living": Color(0.38, 0.26, 0.18), "kitchen": Color(0.55, 0.52, 0.48),
		"work": Color(0.32, 0.23, 0.16), "nursery": Color(0.48, 0.4, 0.36)}
	for k in ROOMS:
		var r: Rect2 = ROOMS[k]
		Gfx.plane(self, r.size, Vector3(r.get_center().x, 0, r.get_center().y), floors[k], 0.0, 4)
	for i in 8:
		for j in 9:
			if (i + j) % 2 == 0:
				Gfx.box(self, Vector3(0.5, 0.004, 0.5), Vector3(-6.75 + i * 0.5 + 0.25, 0.003, 5.75 + j * 0.5), Color(0.25, 0.23, 0.22))
	# north wall with the nursery window
	_wall_x(0.0, -7.0, 9.0, WALL_H, [[6.9, 8.1]])
	# the open window is still a wall for the player: no walking out into the fog
	Gfx.collider(self, Vector3(1.2, WALL_H, 0.15), Vector3(7.5, WALL_H / 2.0, 0.0))
	Gfx.box(self, Vector3(1.2, 0.9, 0.15), Vector3(7.5, 0.45, 0.0), Color(0.5, 0.42, 0.38))
	Gfx.box(self, Vector3(1.2, 0.5, 0.15), Vector3(7.5, 2.35, 0.0), Color(0.5, 0.42, 0.38))
	Gfx.box(self, Vector3(3.0, 3.2, 0.1), Vector3(7.5, 1.5, -0.6), Color(0.8, 0.8, 0.78), false, 1.2)
	Gfx.box(self, Vector3(0.06, 1.2, 0.08), Vector3(7.5, 1.5, 0.0), Color(0.2, 0.15, 0.12))
	for x in [6.75, 8.25]:
		Gfx.box(self, Vector3(0.3, 1.8, 0.05), Vector3(x, 1.4, 0.12), Color(0.7, 0.66, 0.6))
	var wl := OmniLight3D.new()
	wl.position = Vector3(7.5, 1.6, 0.6)
	wl.light_color = Color(0.85, 0.85, 0.82)
	wl.light_energy = 1.1
	wl.omni_range = 4.5
	add_child(wl)
	_wall_x(10.0, -7.0, 9.0, LOW_H)
	_wall_z(-7.0, 0.0, 10.0, WALL_H)
	_wall_z(9.0, 0.0, 10.0, WALL_H)
	_wall_z(0.0, 0.0, 10.0, WALL_H, [[2.0, 3.2], [7.4, 8.6]])
	_wall_z(3.0, 0.0, 10.0, WALL_H, [[1.4, 2.6], [6.9, 8.1]])
	_wall_x(5.5, -7.0, 0.0, LOW_H, [[-4.1, -2.9]])
	_wall_x(4.5, 3.0, 9.0, LOW_H)
	# nursery door (locked) hinged at the hall side
	nursery_pivot = Node3D.new()
	nursery_pivot.position = Vector3(3.0, 0, 1.4)
	add_child(nursery_pivot)
	Gfx.box(nursery_pivot, Vector3(0.08, 2.2, 1.2), Vector3(0, 1.1, 0.6), Color(0.58, 0.52, 0.46))
	Gfx.box(nursery_pivot, Vector3(0.1, 0.3, 0.3), Vector3(-0.06, 1.15, 0.9), Color(0.6, 0.46, 0.22))
	var sb := Gfx.collider(self, Vector3(0.12, WALL_H, 1.2), Vector3(3.0, WALL_H / 2.0, 2.0))
	nursery_col = sb.get_child(0) as CollisionShape3D
	Gfx.clock(self, Vector3(1.5, 2.0, 0.1), 0.26)
	Gfx.clock(self, Vector3(6.3, 2.0, 0.1), 0.22)
	Gfx.box(self, Vector3(1.0, 0.02, 0.6), Vector3(1.5, 0.012, 9.5), Color(0.25, 0.1, 0.08))
	for x in [0.95, 2.05]:
		Gfx.box(self, Vector3(0.1, LOW_H + 0.1, 0.2), Vector3(x, (LOW_H + 0.1) / 2.0, 10.0), Color(0.2, 0.13, 0.09))


func _furn(size: Vector3, pos: Vector3, c: Color) -> MeshInstance3D:
	return Gfx.box(self, size, pos, c, true)


func _build_furniture() -> void:
	var wood := Color(0.36, 0.22, 0.13)
	var cloth := Color(0.45, 0.2, 0.16)
	# hall
	_furn(Vector3(0.4, 1.8, 0.4), Vector3(0.35, 0.9, 9.4), Color(0.15, 0.1, 0.07))
	Gfx.box(self, Vector3(0.5, 0.9, 0.3), Vector3(0.38, 1.2, 9.2), Color(0.25, 0.25, 0.27))
	_furn(Vector3(0.5, 0.8, 1.2), Vector3(2.65, 0.4, 5.5), wood)
	_furn(Vector3(0.5, 0.8, 0.6), Vector3(2.6, 0.4, 3.8), wood)
	Gfx.box(self, Vector3(0.25, 0.1, 0.2), Vector3(2.6, 0.86, 3.8), Color(0.08, 0.08, 0.08))
	Gfx.box(self, Vector3(0.2, 0.05, 0.06), Vector3(2.6, 0.94, 3.75), Color(0.1, 0.1, 0.1))
	Gfx.box(self, Vector3(1.6, 0.012, 3.0), Vector3(1.5, 0.01, 6.0), Color(0.42, 0.14, 0.1))
	# living room
	_furn(Vector3(2.4, 0.45, 0.9), Vector3(-4.5, 0.225, 0.6), cloth)
	Gfx.box(self, Vector3(2.4, 0.5, 0.2), Vector3(-4.5, 0.7, 0.25), cloth)
	_furn(Vector3(0.8, 0.5, 0.8), Vector3(-2.2, 0.25, 1.0), cloth)
	Gfx.box(self, Vector3(0.8, 0.45, 0.15), Vector3(-2.2, 0.7, 0.68), cloth)
	_furn(Vector3(1.0, 0.45, 0.6), Vector3(-4.2, 0.225, 1.9), wood)
	_furn(Vector3(1.6, 2.0, 0.5), Vector3(-1.1, 1.0, 0.35), Color(0.3, 0.18, 0.1))
	Gfx.box(self, Vector3(3.0, 0.012, 2.0), Vector3(-4.0, 0.01, 2.4), Color(0.5, 0.12, 0.1))
	_furn(Vector3(0.6, 0.5, 1.0), Vector3(-6.6, 0.25, 3.0), wood)
	Gfx.box(self, Vector3(0.6, 0.55, 0.65), Vector3(-6.6, 0.78, 3.0), Color(0.18, 0.16, 0.14))
	var screen := Gfx.box(self, Vector3(0.02, 0.38, 0.48), Vector3(-6.29, 0.8, 3.0), Color(0.7, 0.75, 0.8), false, 1.0)
	tv_mat = Gfx.mat(Color(0.7, 0.75, 0.8), 1.0).duplicate() as ShaderMaterial
	screen.material_override = tv_mat
	tv_light = OmniLight3D.new()
	tv_light.position = Vector3(-5.9, 1.0, 3.0)
	tv_light.light_color = Color(0.7, 0.8, 1.0)
	tv_light.omni_range = 3.5
	tv_light.light_energy = 0.8
	add_child(tv_light)
	# kitchen
	_furn(Vector3(1.4, 0.75, 0.9), Vector3(-5.0, 0.375, 8.7), wood)
	for p in [Vector3(-5.9, 0.25, 8.7), Vector3(-4.1, 0.25, 8.7), Vector3(-5.0, 0.25, 7.9)]:
		_furn(Vector3(0.45, 0.5, 0.45), p, Color(0.3, 0.2, 0.12))
	for p in [Vector3(-5.3, 0.78, 8.5), Vector3(-4.7, 0.78, 8.9), Vector3(-5.0, 0.78, 8.35)]:
		Gfx.cyl(self, 0.12, 0.1, 0.03, p, Color(0.85, 0.82, 0.76), 8)
	_furn(Vector3(0.6, 0.9, 0.6), Vector3(-6.6, 0.45, 6.1), Color(0.75, 0.73, 0.7))
	_furn(Vector3(0.65, 1.8, 0.65), Vector3(-6.6, 0.9, 7.2), Color(0.85, 0.84, 0.8))
	_furn(Vector3(1.6, 0.9, 0.6), Vector3(-2.2, 0.45, 9.6), Color(0.7, 0.68, 0.64))
	var kl := OmniLight3D.new()
	kl.position = Vector3(-3.5, 2.0, 7.5)
	kl.light_color = Color(0.9, 0.8, 0.7)
	kl.light_energy = 0.35
	kl.omni_range = 4.0
	add_child(kl)
	# workshop
	_furn(Vector3(0.9, 0.9, 2.6), Vector3(8.5, 0.45, 7.2), Color(0.4, 0.26, 0.15))
	for i in 7:
		Gfx.box(self, Vector3(0.12, 0.05, 0.04), Vector3(8.4 + _rng.randf_range(-0.2, 0.2), 0.93, 6.2 + i * 0.3), Color(0.45, 0.45, 0.45))
	_furn(Vector3(0.6, 2.0, 1.0), Vector3(8.6, 1.0, 5.2), Color(0.3, 0.2, 0.12))
	for i in 9:
		var y := 0.5 + (i % 3) * 0.6
		Gfx.ball(self, 0.08, Vector3(8.35, y, 4.85 + (i / 3) * 0.3), Color(0.88, 0.85, 0.8), 6)
	Gfx.cyl(self, 0.02, 0.02, 0.6, Vector3(8.6, 1.2, 6.4), Color(0.1, 0.1, 0.1), 4)
	Gfx.cyl(self, 0.05, 0.16, 0.14, Vector3(8.5, 1.5, 6.4), Color(0.2, 0.3, 0.22), 8)
	var bl := OmniLight3D.new()
	bl.position = Vector3(8.3, 1.4, 6.4)
	bl.light_color = Color(1.0, 0.8, 0.5)
	bl.light_energy = 0.9
	bl.omni_range = 4.0
	add_child(bl)
	_furn(Vector3(0.45, 0.5, 0.45), Vector3(7.6, 0.25, 6.0), Color(0.3, 0.2, 0.12))
	# nursery
	_furn(Vector3(1.9, 0.5, 0.95), Vector3(4.35, 0.25, 0.6), Color(0.6, 0.55, 0.5))
	Gfx.box(self, Vector3(0.8, 0.12, 0.9), Vector3(3.8, 0.55, 0.6), Color(0.9, 0.88, 0.85))
	Gfx.box(self, Vector3(0.9, 0.08, 0.98), Vector3(5.0, 0.56, 0.65), Color(0.55, 0.35, 0.4)).rotation.z = 0.15
	_furn(Vector3(0.45, 0.6, 0.4), Vector3(5.6, 0.3, 0.35), Color(0.55, 0.42, 0.3))
	_furn(Vector3(0.6, 2.0, 1.2), Vector3(8.65, 1.0, 2.8), Color(0.5, 0.4, 0.32))
	Gfx.box(self, Vector3(2.4, 0.012, 1.6), Vector3(6.2, 0.01, 2.4), Color(0.55, 0.45, 0.5))
	var horse := Node3D.new()
	horse.position = Vector3(7.2, 0, 3.4)
	horse.rotation.y = 0.6
	add_child(horse)
	Gfx.box(horse, Vector3(0.6, 0.25, 0.18), Vector3(0, 0.5, 0), Color(0.85, 0.8, 0.72))
	Gfx.box(horse, Vector3(0.15, 0.3, 0.14), Vector3(-0.32, 0.7, 0), Color(0.85, 0.8, 0.72))
	Gfx.box(horse, Vector3(0.8, 0.05, 0.3), Vector3(0, 0.12, 0), Color(0.4, 0.25, 0.15))
	for i in 5:
		Gfx.box(self, Vector3(0.14, 0.14, 0.14), Vector3(5.6 + i * 0.25, 0.07, 3.6 + (i % 2) * 0.2), [Color(0.7, 0.2, 0.15), Color(0.85, 0.8, 0.7), Color(0.3, 0.35, 0.5)][i % 3]).rotation.y = i * 0.4


func _build_player() -> void:
	player = CharacterBody3D.new()
	player.collision_layer = 2
	player.collision_mask = 1 | 4
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.28
	cap.height = 1.7
	cs.shape = cap
	cs.position.y = 0.85
	player.add_child(cs)
	add_child(player)
	player.global_position = PLAYER_SPAWN
	pmodel = Gfx.person({"height": 1.8, "coat": Color(0.4, 0.38, 0.35), "head": "short", "hair": Color(0.22, 0.18, 0.15), "skin": Color(0.78, 0.68, 0.6)})
	player.add_child(pmodel)
	var arm: Node3D = pmodel.get_node("Body/ArmR")
	Gfx.box(arm, Vector3(0.1, 0.14, 0.1), Vector3(0, -0.75, -0.02), Color(0.2, 0.15, 0.1))
	Gfx.ball(arm, 0.045, Vector3(0, -0.75, -0.02), Color(1, 0.85, 0.6), 6, 2.0)
	lamp = OmniLight3D.new()
	lamp.position = Vector3(0.3, 1.1, -0.1)
	lamp.light_color = Color(1.0, 0.82, 0.6)
	lamp.light_energy = 3.0
	lamp.omni_range = 8.5
	lamp.omni_attenuation = 1.2
	pmodel.add_child(lamp)


func _build_doll() -> void:
	monster = CharacterBody3D.new()
	monster.collision_layer = 4
	monster.collision_mask = 1
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.26
	cap.height = 2.0
	cs.shape = cap
	cs.position.y = 1.0
	monster.add_child(cs)
	add_child(monster)
	monster.global_position = DOLL_HOME
	mmodel = Node3D.new()
	add_child(mmodel)
	mmodel.top_level = true
	mmodel.global_position = DOLL_HOME
	var porcelain := Color(0.9, 0.87, 0.82)
	var dress := Color(0.72, 0.68, 0.64)
	for side in [-1.0, 1.0]:
		Gfx.box(mmodel, Vector3(0.07, 1.15, 0.07), Vector3(side * 0.09, 0.575, 0), porcelain)
		Gfx.ball(mmodel, 0.06, Vector3(side * 0.09, 0.6, 0), porcelain, 6)
	Gfx.cyl(mmodel, 0.14, 0.44, 0.95, Vector3(0, 1.45, 0), dress, 7)
	Gfx.box(mmodel, Vector3(0.38, 0.14, 0.2), Vector3(0, 1.95, 0), dress)
	for side in [-1.0, 1.0]:
		var arm := Node3D.new()
		arm.position = Vector3(side * 0.23, 1.95, 0)
		arm.rotation.z = side * 0.08
		mmodel.add_child(arm)
		Gfx.box(arm, Vector3(0.06, 1.25, 0.06), Vector3(0, -0.62, 0), porcelain)
		Gfx.box(arm, Vector3(0.09, 0.16, 0.05), Vector3(0, -1.3, 0), porcelain)
	Gfx.cyl(mmodel, 0.03, 0.03, 0.2, Vector3(0, 2.1, 0), porcelain, 5)
	mhead = Node3D.new()
	mhead.position = Vector3(0, 2.32, 0)
	mhead.rotation = Vector3(0.6, 0, 0.3)
	mmodel.add_child(mhead)
	Gfx.ball(mhead, 0.17, Vector3.ZERO, porcelain, 8)
	var dark := Color(0.02, 0.01, 0.01)
	for side in [-1.0, 1.0]:
		Gfx.box(mhead, Vector3(0.055, 0.04, 0.02), Vector3(side * 0.06, 0.02, -0.155), dark)
		Gfx.ball(mhead, 0.025, Vector3(side * 0.09, -0.06, -0.13), Color(0.8, 0.3, 0.28), 5)
	Gfx.box(mhead, Vector3(0.012, 0.1, 0.02), Vector3(0.02, -0.03, -0.16), dark).rotation.z = 0.3
	Gfx.box(mhead, Vector3(0.36, 0.1, 0.34), Vector3(0, 0.12, 0.02), Color(0.12, 0.08, 0.06))
	Gfx.box(mhead, Vector3(0.34, 0.45, 0.1), Vector3(0, -0.12, 0.14), Color(0.12, 0.08, 0.06))
	mkey = Node3D.new()
	mkey.position = Vector3(0, 1.72, 0.18)
	mmodel.add_child(mkey)
	Gfx.cyl(mkey, 0.025, 0.025, 0.25, Vector3(0, 0, 0.1), Color(0.6, 0.45, 0.2), 6).rotation.x = PI / 2
	for side in [-1.0, 1.0]:
		var wing := Gfx.cyl(mkey, 0.12, 0.12, 0.025, Vector3(0, side * 0.12, 0.24), Color(0.6, 0.45, 0.2), 8)
		wing.rotation.x = PI / 2
	mmodel.rotation.y = PI * 0.75


func _build_girl() -> void:
	girl = Gfx.person({"height": 1.2, "coat": Color(0.85, 0.83, 0.8), "skin": Color(0.9, 0.86, 0.82), "head": "long", "legs": Color(0.8, 0.78, 0.74)})
	girl.position = Vector3(7.5, 0, 0.45)
	girl.visible = false
	add_child(girl)


func _sparkle(id: String, pos: Vector3) -> void:
	var s := Gfx.box(self, Vector3(0.09, 0.09, 0.09), pos, Color(1, 0.95, 0.85), false, 2.0)
	s.rotation = Vector3(0.6, 0.6, 0)
	sparkles[id] = s


func _add(id: String, pos: Vector3, r: float, label: String, act: Callable, cond := Callable()) -> void:
	interactables.append({"id": id, "pos": pos, "r": r, "label": label, "act": act, "cond": cond})


func _build_interactables() -> void:
	_add("front", Vector3(1.5, 0, 9.6), 1.0, "Вхідні двері", func(): await _says(["Двері не відчиняються.", "З того боку на них тисне туман. Я чую, як він дихає."]))
	_add("hall_clock", Vector3(1.5, 0, 0.6), 1.2, "Годинник", func(): await _says(["3:17. Секундна стрілка тремтить, але не йде."]))
	_add("phone", Vector3(2.2, 0, 3.8), 1.0, "Телефон", _phone)
	_add("nursery", Vector3(2.5, 0, 1.75), 0.9, "Двері дитячої", _nursery_door, func(): return not nursery_open)
	_add("tv", Vector3(-5.7, 0, 3.0), 1.3, "Телевізор", func(): await _says(["На екрані сніг. На мить мені здалося, що в шумі хтось стоїть і дивиться на мене."]))
	_add("table", Vector3(-5.0, 0, 7.6), 1.1, "Стіл", func(): await _says(["Три тарілки. В Оліній — недоїдена каша.", "Вона ніколи не доїдала кашу."]))
	_add("shelf", Vector3(7.9, 0, 5.2), 1.0, "Полиця", func(): await _says(["Голови, руки, скляні очі. Я робив ляльок на замовлення.", "Одну, найбільшу, так і не закінчив."]))
	_add("box", Vector3(7.75, 0, 7.0), 1.1, "Музична скринька", _pickup_box, func(): return not has_box)
	_add("d1", Vector3(-4.0, 0, 1.3), 1.0, "Малюнок", func(): await _drawing(1), func(): return not (1 in drawings))
	_add("d2", Vector3(-5.9, 0, 7.2), 1.0, "Малюнок на холодильнику", func(): await _drawing(2), func(): return not (2 in drawings))
	_add("d3", Vector3(7.75, 0, 8.3), 1.0, "Малюнок", func(): await _drawing(3), func(): return not (3 in drawings))
	_add("d4", Vector3(2.35, 0, 2.95), 0.8, "Малюнок під дверима", func(): await _drawing(4), func(): return not (4 in drawings))
	_add("bed", Vector3(4.3, 0, 1.6), 0.9, "Ліжко", func(): await _says(["Ковдру відкинуто. Простирадло холодне.", "Вона встала сама. Я не чув жодного звуку."]), func(): return in_nursery)
	_add("clock2", Vector3(6.4, 0, 0.9), 0.7, "Годинник", func(): await _says(["Знову 3:17. Усі годинники в цьому домі зупинилися разом."]), func(): return in_nursery)
	_add("window", Vector3(7.5, 0, 1.0), 0.9, "Вікно", func(): await _says(["Вікно відчинене навстіж. Туман заходить у кімнату, як вода.", "Внизу, у білому, ледь видно маленькі сліди."]), func(): return in_nursery)
	_add("stand", Vector3(5.55, 0, 1.0), 0.7, "Тумбочка", _nightstand, func(): return in_nursery and not done)
	_sparkle("box", Vector3(8.35, 1.15, 7.0))
	_sparkle("d1", Vector3(-4.0, 0.75, 0.75))
	_sparkle("d2", Vector3(-6.2, 1.5, 7.2))
	_sparkle("d3", Vector3(8.35, 1.1, 8.3))
	_sparkle("d4", Vector3(2.6, 0.2, 2.5))
	# the props the sparkles point at
	Gfx.box(self, Vector3(0.36, 0.12, 0.24), Vector3(8.35, 0.96, 7.0), Color(0.4, 0.14, 0.08)).name = "BoxProp"
	Gfx.box(self, Vector3(0.3, 0.01, 0.22), Vector3(-4.0, 0.46, 0.75), Color(0.9, 0.88, 0.82)).name = "D1"
	Gfx.box(self, Vector3(0.01, 0.3, 0.22), Vector3(-6.26, 1.2, 7.2), Color(0.9, 0.88, 0.82)).name = "D2"
	Gfx.box(self, Vector3(0.3, 0.01, 0.22), Vector3(8.3, 0.91, 8.3), Color(0.9, 0.88, 0.82)).name = "D3"
	Gfx.box(self, Vector3(0.22, 0.01, 0.3), Vector3(2.65, 0.01, 2.35), Color(0.9, 0.88, 0.82)).name = "D4"


# ----------------------------------------------------------------- flow

func begin() -> void:
	busy = true
	objective = "Знайди Олю."
	sfx.loop("drone_mem", -8.0, 2.0)
	await get_tree().create_timer(1.0).timeout
	await _says(["1987 рік. Ніч.", "Оля не відповідає. З дитячої щойно лунала її колискова, а тепер — тиша.", "Двері дитячої замкнені."])
	busy = false


func _says(lines: Array, who := "Степан", face := "stepan") -> void:
	var was := busy
	busy = true
	touch.release_all()
	for l in lines:
		await dlg.say(who, str(l), face)
	dlg.hide_box()
	busy = was


func _phone() -> void:
	sfx.play("static", -10.0)
	await _says(["Знімаю слухавку. Гудок...", "...а за ним — тихий дитячий голос. Хтось наспівує мою мелодію.", "Кладу слухавку. Руки тремтять."])


func _drawing(id: int) -> void:
	busy = true
	touch.release_all()
	sfx.play("paper", -2.0)
	var prop := get_node_or_null("D%d" % id)
	if prop:
		prop.queue_free()
	if sparkles.has("d%d" % id):
		sparkles["d%d" % id].queue_free()
		sparkles.erase("d%d" % id)
	touch.visible = false
	await paper.show_drawing(id)
	touch.visible = use_touch
	drawings.append(id)
	var text := {
		1: ["Тато, мама і я. Під сонцем.", "У кутку — цифра 1 і нота ЛЯ."],
		2: ["Скринька, з якої вилітають ноти.", "Цифра 2. Нота ДО."],
		3: ["Наш будинок у тумані. У вікні — вона.", "Цифра 3. Нота МІ."],
		4: ["Висока лялька з ключем на спині стоїть біля ліжка. Очі червоні.", "Цифра 4. Нота РЕ."],
	}
	await _says(text[id])
	if drawings.size() == 4:
		await _says(["ЛЯ, ДО, МІ, РЕ. Це початок її колискової.", "Вона весь час підказувала мені код."])
		objective = "Відчини дитячу: ЛЯ · ДО · МІ · РЕ."
	elif not has_box:
		objective = "Знайди всі малюнки Олі (%d/4)." % drawings.size()
	else:
		objective = "Малюнки Олі: %d/4. Не дай музиці стихнути." % drawings.size()
	busy = false


func _pickup_box() -> void:
	busy = true
	touch.release_all()
	var prop := get_node_or_null("BoxProp")
	if prop:
		prop.queue_free()
	sparkles["box"].queue_free()
	sparkles.erase("box")
	has_box = true
	await _says(["Скринька, яку я зробив для Олі. Вона засинала тільки під цю мелодію."])
	tension = 100.0
	playing = true
	sfx.box_start()
	await get_tree().create_timer(2.5).timeout
	sfx.play("stinger", -6.0)
	var tw := create_tween()
	tw.tween_property(mhead, "rotation", Vector3(-0.1, 0.0, 0.15), 1.6).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(mmodel, "rotation:y", _face_angle(mmodel.global_position, player.global_position), 1.6)
	await tw.finished
	await _says(["Лялька в кутку... Я не пам'ятаю, щоб вона на мене так дивилася.", "Поки грає музика, вона стоїть. Не можна дати мелодії стихнути."])
	await _says([("Утримуйте кнопку ЗАВЕСТИ, щоб підкрутити пружину." if use_touch else "Утримуйте R, щоб підкрутити пружину.") + " Поки крутите — стоїте на місці. Пружина зношується."], "", "")
	monster_active = true
	_m_room = "work"
	if drawings.size() == 4:
		objective = "Відчини дитячу: ЛЯ · ДО · МІ · РЕ."
	else:
		objective = "Знайди малюнки Олі (%d/4). Не дай музиці стихнути." % drawings.size()
	busy = false


func _nursery_door() -> void:
	busy = true
	if not lock_seen:
		lock_seen = true
		await _says(["Замкнено. Це мій музичний замок: сім клавіш, чотири ноти.", "Код знала тільки Оля. Вона завжди підказувала його мені... по-своєму."])
	touch.visible = false
	touch.release_all()
	var ok: bool = await lock.open()
	touch.visible = use_touch
	if ok:
		nursery_open = true
		nursery_col.set_deferred("disabled", true)
		var tw := create_tween()
		tw.tween_property(nursery_pivot, "rotation:y", -1.5, 1.2).set_trans(Tween.TRANS_SINE)
		sfx.play("door", -6.0, 1.2)
		await _says(["Замок клацнув. Двері прочинилися самі."])
		objective = "Увійди до дитячої."
	busy = false


func _enter_nursery() -> void:
	in_nursery = true
	busy = true
	touch.release_all()
	monster_active = false
	var tw := create_tween()
	tw.tween_property(nursery_pivot, "rotation:y", 0.0, 0.8).set_trans(Tween.TRANS_SINE)
	nursery_col.set_deferred("disabled", false)
	sfx.play("thud", -4.0)
	await get_tree().create_timer(0.5).timeout
	mmodel.visible = false
	monster.global_position = Vector3(-6.5, 0, 9.5)
	sfx.stop_loop("heartbeat", 0.3)
	if has_box:
		sfx.box_stop()
		jammed = true
		playing = false
		sfx.play("jam", 0.0)
		await _says(["Скринька клацнула й замовкла.", "Механізм заклинило. Так само, як тієї ночі."])
	objective = "Дитяча кімната."
	busy = false


func _nightstand() -> void:
	busy = true
	touch.release_all()
	await dlg.say("Степан", "Тут, на тумбочці, вона стояла щовечора. Я заводив її, і Оля засинала.", "stepan")
	var pick := await dlg.choose(["Розклинити механізм", "Залишити тишу"])
	dlg.hide_box()
	done = true
	objective = ""
	cam_override = true
	var view := Transform3D(Basis(), Vector3(6.6, 3.4, 4.6)).looking_at(Vector3(7.3, 1.0, 0.5))
	var tw := create_tween()
	tw.tween_property(cam, "global_transform", view, 2.0).set_trans(Tween.TRANS_SINE)
	if pick == 0:
		unjam = 0.0
		while unjam < 1.0:
			if Input.is_action_pressed("wind"):
				unjam = minf(1.0, unjam + get_process_delta_time() / 2.4)
				_wind_tick -= get_process_delta_time()
				if _wind_tick <= 0.0:
					_wind_tick = 0.12
					sfx.play("tick", -6.0, randf_range(0.5, 0.7))
			await get_tree().process_frame
		unjam = -1.0
		sfx.play("unlock", 0.0)
		jammed = false
		unjammed = true
		tension = 100.0
		playing = true
		sfx.box_start()
		sfx.box_speed = 0.85
		await get_tree().create_timer(1.2).timeout
		girl.visible = true
		girl.rotation.y = 0.0
		sfx.play("static", -12.0)
		await get_tree().create_timer(2.0).timeout
		var tg := create_tween()
		tg.tween_property(girl, "rotation:y", PI, 2.4).set_trans(Tween.TRANS_SINE)
		await tg.finished
		await _says(["Вона зупинилася. Вона почула."])
	else:
		await get_tree().create_timer(1.0).timeout
		girl.visible = true
		girl.rotation.y = 0.0
		sfx.play("static", -12.0)
		var tg := create_tween()
		tg.tween_property(girl, "position:z", -1.2, 3.5)
		await tg.finished
		girl.visible = false
		await _says(["Тиша. Вона пішла в туман, і ніщо її не покликало."])
	await _says(["Того вечора я завів скриньку, щоб Оля заснула.", "О 3:17 музика замовкла. А вікно було відчинене.", "Вона пішла на звук. А я спав.", "Пробач мені, Ганно."])
	sfx.box_stop()
	finished.emit({"unjammed": unjammed, "deaths": deaths})


func _face_angle(from: Vector3, to: Vector3) -> float:
	var d := to - from
	return atan2(-d.x, -d.z)


func _room_of(p: Vector3) -> String:
	for k in ROOMS:
		var r: Rect2 = ROOMS[k]
		if r.grow(-0.05).has_point(Vector2(p.x, p.z)):
			return k
	return ""


func _monster_target() -> Vector3:
	var pr := _room_of(player.global_position)
	var mr := _room_of(monster.global_position)
	if mr != "":
		_m_room = mr
	if pr == "" or pr == _m_room or pr == "nursery":
		return player.global_position
	# breadth-first search over the rooms
	var prev := {_m_room: ""}
	var queue := [_m_room]
	while queue.size() > 0:
		var cur: String = queue.pop_front()
		if cur == pr:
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
	if not prev.has(pr):
		return player.global_position
	var step := pr
	while prev[step] != _m_room:
		step = prev[step]
	for d in DOORS:
		if (d[0] == _m_room and d[1] == step) or (d[1] == _m_room and d[0] == step):
			var dp: Vector2 = d[2]
			var door := Vector3(dp.x, 0, dp.y)
			var mp := monster.global_position
			if Vector2(mp.x, mp.z).distance_to(dp) < 0.5:
				var rc: Vector2 = (ROOMS[step] as Rect2).get_center()
				return door + (Vector3(rc.x, 0, rc.y) - door).normalized() * 1.5
			return door
	return player.global_position


func _die() -> void:
	busy = true
	deaths += 1
	touch.release_all()
	sfx.box_stop()
	sfx.stop_loop("heartbeat", 0.2)
	sfx.play("thud", 2.0)
	sfx.play("stinger", -4.0, 1.4)
	main.hit_flash()
	var lines := [["Музика стихла. Вона була зовсім поруч."], ["Холодні порцелянові пальці. І знову тиша."], ["Не дай мелодії замовкнути."]]
	await _says(lines[mini(deaths - 1, 2)], "", "")
	player.global_position = PLAYER_SPAWN
	player.velocity = Vector3.ZERO
	monster.global_position = MONSTER_RESPAWN
	mmodel.global_position = MONSTER_RESPAWN
	_m_room = "living"
	tension = capacity
	silent_latch = false
	playing = true
	sfx.box_start()
	busy = false


# ----------------------------------------------------------------- per-frame

func _physics_process(delta: float) -> void:
	if busy or done:
		player.velocity = Vector3.ZERO
		_update_music(delta, false)
		return
	var v := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if touch and touch.stick_vec.length() > 0.15:
		v = touch.stick_vec
	if v.length() > 1.0:
		v = v.normalized()
	var winding := has_box and not jammed and Input.is_action_pressed("wind")
	if winding:
		v = Vector2.ZERO
		var before := tension
		tension = minf(capacity, tension + WIND_RATE * delta)
		wind_session += tension - before
		_wind_tick -= delta
		if _wind_tick <= 0.0 and tension < capacity:
			_wind_tick = 0.09
			sfx.play("tick", -8.0, randf_range(1.3, 1.5))
		if tension >= 20.0:
			silent_latch = false
	elif wind_session > 0.0:
		if wind_session > 12.0:
			capacity = maxf(55.0, capacity - 4.0)
		wind_session = 0.0
	player.velocity = Vector3(v.x, 0, v.y) * PLAYER_SPEED
	player.move_and_slide()
	if v.length() > 0.1:
		pmodel.rotation.y = lerp_angle(pmodel.rotation.y, atan2(-v.x, -v.y), minf(1.0, delta * 12.0))
		_walk_ph += delta * 9.0 * v.length()
		Gfx.animate_walk(pmodel, _walk_ph, 1.0)
		var stp := int(_walk_ph / PI)
		if stp != _last_step:
			_last_step = stp
			sfx.play("step", -12.0, randf_range(0.9, 1.1))
	else:
		Gfx.animate_walk(pmodel, 0.0, 0.0)
	_update_music(delta, true)
	if monster_active:
		_update_monster(delta)
	if nursery_open and not in_nursery and player.global_position.x > 3.5 and _room_of(player.global_position) == "nursery":
		_enter_nursery()
		return
	_update_interact()


func _update_music(delta: float, live: bool) -> void:
	if not has_box or jammed:
		return
	if live and tension > 0.0:
		tension = maxf(0.0, tension - DRAIN * delta)
		if tension <= 0.0:
			silent_latch = true
	if hiccup > 0.0:
		hiccup -= delta
	elif live and capacity < 80.0 and tension > 0.0 and _rng.randf() < delta * (80.0 - capacity) / 150.0:
		hiccup = 0.45
	var on := tension > 0.0 and not silent_latch and hiccup <= 0.0
	if done:
		on = playing
	elif on != playing:
		playing = on
		if on:
			sfx.box_start(false)
			sfx.stop_loop("heartbeat", 0.4)
		else:
			sfx.box_stop()
			if monster_active and hiccup <= 0.0:
				sfx.loop("heartbeat", -2.0, 0.3)
	sfx.box_speed = lerpf(0.6, 1.0, clampf(tension / 100.0, 0.0, 1.0))
	sfx.box_pitch = 1.0 - maxf(0.0, (25.0 - tension) / 25.0) * 0.06


func _update_monster(delta: float) -> void:
	if playing:
		monster.velocity = Vector3.ZERO
		return
	var target := _monster_target()
	var d := target - monster.global_position
	d.y = 0
	if d.length() > 0.05:
		d = d.normalized()
	monster.velocity = d * MONSTER_SPEED
	monster.move_and_slide()
	_m_jerk -= delta
	if _m_jerk <= 0.0:
		_m_jerk = 0.13
		mmodel.global_position = monster.global_position
		mmodel.rotation.y = _face_angle(monster.global_position, player.global_position)
		mkey.rotation.z += 0.7
		mhead.rotation.z = _rng.randf_range(-0.3, 0.3)
		var dist := monster.global_position.distance_to(player.global_position)
		sfx.play("tick", clampf(2.0 - dist * 1.6, -30.0, 0.0), randf_range(0.8, 1.0))
	if monster.global_position.distance_to(player.global_position) < 0.95:
		_die()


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
	tv_mat.set_shader_parameter("emission", 0.6 + _rng.randf() * 0.8)
	tv_light.light_energy = 0.5 + _rng.randf() * 0.5
	var danger := monster_active and not playing
	lamp.light_energy = 3.0 * (1.0 if _rng.randf() > (0.12 if danger else 0.01) else _rng.randf_range(0.2, 0.6))
	for k in sparkles:
		var s: MeshInstance3D = sparkles[k]
		s.rotation.y += delta * 2.0
		s.scale = Vector3.ONE * (0.8 + sin(_t * 4.0) * 0.25)
	main.set_pulse(0.35 + sin(_t * 7.0) * 0.15 if danger else 0.0)
	if not cam_override:
		var want := player.global_position + Vector3(0, 7.2, 4.9)
		cam.global_position = cam.global_position.lerp(want, minf(1.0, delta * 4.0))
