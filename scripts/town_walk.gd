class_name TownWalk
extends Node
## Walking Сивий Яр in first person between nights: thoughts by place, people, chance events,
## fifty finds to collect, and a taxi back to the shop that ends the day.

signal finished(how: String)

const EYE := 1.62
const RADIUS := 0.28
const WALK_SPEED := 2.3
const RUN_SPEED := 4.2
const REACH := 2.2
const MOUSE_SENS := 0.0035
const DRAG_SENS := 0.006
const TURN_SPEED := 1.9
const PAD_PITCH_SPEED := 1.4
const EVENT_MIN := 16.0
const EVENT_MAX := 32.0
const PLACE_NAMES := {
	"square": "Площа Годинника", "school": "Школа № 2", "factory": "Завод ЗБВ", "garages": "Гаражі",
	"market": "Ринок", "station": "Станція «Сивий Яр»", "church": "Церква", "khrush": "Хрущовки на Садовій",
	"khrush2": "П'ятиповерхівка на Тихій", "park": "Парк", "pond": "Ставок", "cemetery": "Цвинтар",
	"ravine": "Над яром", "bridge": "Міст через яр", "gastronom": "Гастроном «Колос»",
	"private_w": "Західна околиця", "private_e": "Східна околиця", "kovali": "Дім Ковалів", "hanna": "Дім Ганни",
	"cinema": "Кінотеатр «Зоря»", "poshta": "Пошта", "apteka": "Аптека", "library": "Бібліотека",
	"south_houses": "Садиби над яром", "north_rails": "Колії", "start": "«Скупка»",
}

var main
var town: Town
var sfx: Sfx
var dlg: DialogueUI
var touch: TouchControls
var hud_root: Control
var use_touch := false
var night := 1

var pos := Town.START
var yaw := 0.0
var pitch := -0.05
var busy := true
var done := false
var current = null
var zones_seen := {}
var talked := {}
var elapsed := 0.0
var hud: Hud
var finds: FindsPanel
var _bob := 0.0
var _last_step := 0
var _dragging := false
var _event_in := 10.0
var _last_event := ""
var _subs: Array = []
var _sub_t := 0.0
var phone_ringing := 0.0
var _movers: Array = []
var _rain: CPUParticles3D
var _fx_lights: Array = []
var _figure: Node3D
var _figure_t := 0.0
var events_fired: Array = []
var map: MapPanel
var _idle_in := 45.0
var _idle_i := 0
var _still := 0.0


class Hud:
	extends Control
	var w
	var place: Label
	var count: Label
	var prm: Label
	var sub: Label
	var keys: Label

	func _init(walk) -> void:
		w = walk

	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		place = _lbl(26, Color(0.92, 0.9, 0.84))
		place.position = Vector2(40, 22)
		count = _lbl(20, Color(0.75, 0.72, 0.66))
		count.position = Vector2(40, 56)
		prm = _lbl(28, Color(1, 0.95, 0.86))
		_bottom(prm, -150, -110)
		sub = _lbl(24, Color(0.85, 0.82, 0.76))
		_bottom(sub, -230, -160)
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		keys = _lbl(18, Color(0.62, 0.6, 0.56))
		keys.anchor_top = 1.0
		keys.anchor_bottom = 1.0
		keys.offset_left = 40
		keys.offset_top = -46
		keys.offset_right = 1240
		keys.text = "WASD — хода · Shift — бігти · миша / ←→ — огляд · E — дія · M — мапа · Tab — знахідки · T — таксі"

	func _bottom(l: Label, top: float, bottom: float) -> void:
		l.anchor_left = 0.5
		l.anchor_right = 0.5
		l.anchor_top = 1.0
		l.anchor_bottom = 1.0
		l.offset_left = -480
		l.offset_right = 480
		l.offset_top = top
		l.offset_bottom = bottom
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM

	func _lbl(fs: int, c: Color) -> Label:
		var l := Label.new()
		l.add_theme_font_size_override("font_size", fs)
		l.add_theme_color_override("font_color", c)
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
		l.add_theme_constant_override("shadow_offset_x", 2)
		l.add_theme_constant_override("shadow_offset_y", 2)
		add_child(l)
		return l

	func _process(_d: float) -> void:
		var free: bool = not w.busy and not w.done
		place.visible = free
		count.visible = free
		place.text = w.place_name()
		count.text = "Знахідки: %d / %d" % [w.town.found.size(), TownText.ARTIFACTS.size()]
		var p := ""
		if free and w.current:
			var verb: String = w.current.verb
			if w.current.kind == "phone" and w.phone_ringing > 0.0:
				verb = "Відповісти"
			p = ("" if w.use_touch else "E — ") + verb + ": " + w.current.name
		prm.text = p
		sub.text = w.subtitle()
		sub.visible = not w.done and not w.dlg.visible
		keys.visible = free and not w.use_touch
		queue_redraw()

	func _draw() -> void:
		if w.busy or w.done:
			return
		var c := size / 2.0
		draw_circle(c, 3.0 if w.current == null else 5.0, Color(1, 0.95, 0.88, 0.5 if w.current == null else 0.9))


## The list of the fifty finds. Tap a found one to read about it again.
class FindsPanel:
	extends ColorRect
	signal closed
	var w
	var grid: GridContainer
	var detail: Label
	var title: Label

	func _init(walk) -> void:
		w = walk

	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		color = Color(0.02, 0.02, 0.02, 0.92)
		mouse_filter = Control.MOUSE_FILTER_STOP
		visible = false
		var v := VBoxContainer.new()
		v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		v.offset_left = 60
		v.offset_right = -60
		v.offset_top = 30
		v.offset_bottom = -24
		v.add_theme_constant_override("separation", 10)
		add_child(v)
		title = Label.new()
		title.add_theme_font_size_override("font_size", 32)
		title.add_theme_color_override("font_color", Color(0.92, 0.88, 0.8))
		v.add_child(title)
		var sc := ScrollContainer.new()
		sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		v.add_child(sc)
		grid = GridContainer.new()
		grid.columns = 3
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_theme_constant_override("h_separation", 10)
		grid.add_theme_constant_override("v_separation", 6)
		sc.add_child(grid)
		detail = Label.new()
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		detail.custom_minimum_size = Vector2(0, 96)
		detail.add_theme_font_size_override("font_size", 22)
		detail.add_theme_color_override("font_color", Color(0.85, 0.8, 0.72))
		v.add_child(detail)
		var close := Button.new()
		close.text = "  Закрити  "
		close.add_theme_font_size_override("font_size", 24)
		close.custom_minimum_size = Vector2(0, 56)
		close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		DialogueUI._style_button(close)
		close.pressed.connect(hide_panel)
		v.add_child(close)

	func show_panel() -> void:
		for c in grid.get_children():
			c.queue_free()
		var n := 0
		for id in TownText.ARTIFACTS:
			var d: Array = TownText.ARTIFACTS[id]
			var b := Button.new()
			var got: bool = w.town.found.has(id)
			b.text = d[0] if got else "· · ·"
			b.disabled = not got
			b.clip_text = true
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.custom_minimum_size = Vector2(0, 46)
			b.add_theme_font_size_override("font_size", 19)
			DialogueUI._style_button(b)
			b.pressed.connect(func(): detail.text = d[0] + "\n" + " ".join(d[2]))
			grid.add_child(b)
			if got:
				n += 1
		title.text = "ЗНАХІДКИ  %d / %d" % [n, TownText.ARTIFACTS.size()]
		detail.text = "Речі, які місто загубило. Торкніться знайденої, щоб згадати, що з нею не так." if n > 0 else "Поки що нічого. Шукайте те, що ледь поблискує."
		visible = true

	func hide_panel() -> void:
		visible = false
		closed.emit()

	func _unhandled_input(e: InputEvent) -> void:
		if visible and (e.is_action_pressed("ui_cancel") or e.is_action_pressed("finds")):
			get_viewport().set_input_as_handled()
			hide_panel()


## A hand-drawn map of the town: streets, places, houses you can enter, and where you are.
class MapPanel:
	extends ColorRect
	signal closed
	var w

	func _init(walk) -> void:
		w = walk

	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		color = Color(0.03, 0.03, 0.03, 0.94)
		mouse_filter = Control.MOUSE_FILTER_STOP
		visible = false

	func open() -> void:
		visible = true
		queue_redraw()

	func _gui_input(e: InputEvent) -> void:
		if visible and ((e is InputEventMouseButton and e.pressed) or (e is InputEventScreenTouch and e.pressed)):
			accept_event()
			visible = false
			closed.emit()

	func _unhandled_input(e: InputEvent) -> void:
		if visible and (e.is_action_pressed("ui_cancel") or e.is_action_pressed("map") or e.is_action_pressed("interact")):
			get_viewport().set_input_as_handled()
			visible = false
			closed.emit()

	func to_map(p: Vector2) -> Vector2:
		var r := _rect()
		return r.position + Vector2((p.x + 150.0) / 300.0 * r.size.x, (p.y + 112.0) / 262.0 * r.size.y)

	func _rect() -> Rect2:
		var m := 50.0
		var h := size.y - m * 2.0 - 30.0
		var wd := minf(size.x - m * 2.0, h * 300.0 / 262.0)
		h = wd * 262.0 / 300.0
		return Rect2((size.x - wd) / 2.0, m, wd, h)

	func _draw() -> void:
		var r := _rect()
		var paper := Color(0.78, 0.74, 0.64)
		var ink := Color(0.22, 0.18, 0.15)
		draw_rect(r.grow(10), Color(0.55, 0.5, 0.42))
		draw_rect(r, paper)
		var font := ThemeDB.fallback_font
		var k := r.size.x / 300.0
		# the ravine and the river
		draw_rect(Rect2(to_map(Vector2(-150, 100)), Vector2(r.size.x, 50 * k)), Color(0.55, 0.58, 0.58))
		draw_line(to_map(Vector2(-150, 125)), to_map(Vector2(150, 125)), Color(0.35, 0.45, 0.55), 4.0)
		# rails
		draw_line(to_map(Vector2(-150, -106)), to_map(Vector2(150, -106)), ink, 2.0)
		for x in range(-148, 150, 6):
			draw_line(to_map(Vector2(x, -107.5)), to_map(Vector2(x, -104.5)), ink, 1.0)
		# streets
		for z in Town.HZ:
			draw_line(to_map(Vector2(-150, z)), to_map(Vector2(150, z)), Color(0.4, 0.38, 0.36), 8.0 * k * 2.0)
		for x in Town.VX:
			draw_line(to_map(Vector2(x, -104)), to_map(Vector2(x, 100)), Color(0.4, 0.38, 0.36), 8.0 * k * 2.0)
		draw_line(to_map(Vector2(40, 100)), to_map(Vector2(40, 148)), Color(0.45, 0.42, 0.38), 6.0 * k * 2.0)
		for i in Town.HZ.size():
			draw_string(font, to_map(Vector2(-146, Town.HZ[i] - 5)), Town.STREET_NAMES["h%d" % i], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, ink)
		for i in Town.VX.size():
			var p := to_map(Vector2(Town.VX[i] + 5, -96))
			draw_set_transform(p, PI / 2.0)
			draw_string(font, Vector2.ZERO, Town.STREET_NAMES["v%d" % i], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, ink)
			draw_set_transform(Vector2.ZERO)
		# places
		for id in w.PLACE_NAMES:
			if not w.town.zones.has(id) or id in ["start", "north_rails"]:
				continue
			var z: Dictionary = w.town.zones[id]
			var p := to_map(z.at)
			var name: String = w.PLACE_NAMES[id]
			var sz := font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 15)
			draw_circle(p, 3.0, ink)
			draw_string(font, p + Vector2(-sz.x / 2.0, -6), name, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, ink)
		# doors you can walk into, and the shop
		for s in w.town.spots:
			if s.kind == "door":
				var p := to_map(Vector2(s.at.x, s.at.z))
				draw_rect(Rect2(p - Vector2(4, 4), Vector2(8, 8)), Color(0.55, 0.25, 0.15))
		var shop := to_map(Vector2(Town.SHOP_X, 7))
		draw_rect(Rect2(shop - Vector2(6, 6), Vector2(12, 12)), Color(0.6, 0.15, 0.1))
		draw_string(font, shop + Vector2(10, 18), "СКУПКА", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(0.6, 0.15, 0.1))
		# you
		var me: Vector2 = w.pos if w.town.inside == "" else w.town.interiors[w.town.inside].exit
		var mp := to_map(me)
		var f := Vector2(-sin(w.yaw), -cos(w.yaw))
		var side := Vector2(f.y, -f.x)
		draw_colored_polygon(PackedVector2Array([mp + f * 14.0, mp - f * 7.0 + side * 7.0, mp - f * 7.0 - side * 7.0]), Color(0.75, 0.1, 0.08))
		draw_string(font, Vector2(r.position.x, r.end.y + 34), "СИВИЙ ЯР · ■ — можна зайти · ▲ — ви тут · торкніться, щоб закрити", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.8, 0.76, 0.68))


func begin() -> void:
	hud = Hud.new(self)
	hud_root.add_child(hud)
	finds = FindsPanel.new(self)
	hud_root.add_child(finds)
	map = MapPanel.new(self)
	hud_root.add_child(map)
	touch.look_enabled = true
	touch.show_wind = false
	touch.set_town_buttons(true)
	touch.visible = use_touch
	sfx.loop("wind", -20.0, 2.0)
	_apply_cam()


func end_walk() -> void:
	done = true
	for n in ["wind", "engine", "rain", "ring", "static"]:
		sfx.stop_loop(n, 0.6)
	if hud:
		hud.queue_free()
	if finds:
		finds.queue_free()
	if map:
		map.queue_free()
	touch.set_town_buttons(false)
	touch.look_enabled = false
	touch.show_wind = true
	touch.visible = false
	touch.release_all()
	_release_mouse()


# ----------------------------------------------------------------- frame

func _unhandled_input(e: InputEvent) -> void:
	if busy or done or use_touch:
		return
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_dragging = e.pressed
		if e.pressed and not captured:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif e is InputEventMouseMotion and (captured or _dragging):
		look(e.relative * (MOUSE_SENS if captured else DRAG_SENS))
	elif e.is_action_pressed("ui_cancel") and captured:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_viewport().set_input_as_handled()


func look(d: Vector2) -> void:
	yaw = wrapf(yaw - d.x, -PI, PI)
	pitch = clampf(pitch - d.y, -0.9, 0.6)


func move_input() -> Vector2:
	if use_touch and touch and touch.stick_vec.length() > 0.15:
		return Vector2(touch.stick_vec.x, -touch.stick_vec.y)
	return Vector2(Input.get_axis("strafe_left", "strafe_right"), -Input.get_axis("move_up", "move_down"))


func _release_mouse() -> void:
	_dragging = false
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _process(delta: float) -> void:
	if done:
		return
	_update_subs(delta)
	_update_movers(delta)
	town.update_people(delta, pos)
	_update_phone(delta)
	_update_figure(delta)
	if busy:
		_release_mouse()
		return
	elapsed += delta
	step(delta)
	_pick_target()
	_check_zones()
	_event_in -= delta
	if _event_in <= 0.0 and town.inside == "":
		_event_in = randf_range(EVENT_MIN, EVENT_MAX)
		random_event()
	_idle_thoughts(delta)
	if Input.is_action_just_pressed("finds"):
		_open_finds()
	elif Input.is_action_just_pressed("map"):
		open_map()
	elif Input.is_action_just_pressed("taxi"):
		call_taxi()
	elif current and Input.is_action_just_pressed("interact"):
		interact(current)


func step(delta: float) -> void:
	var mv := move_input()
	look(Vector2(Input.get_axis("turn_left", "turn_right") * TURN_SPEED * delta,
		Input.get_axis("look_up", "look_down") * PAD_PITCH_SPEED * delta))
	if touch and touch.look_delta != Vector2.ZERO:
		look(touch.look_delta * DRAG_SENS)
		touch.look_delta = Vector2.ZERO
	var f := Vector2(-sin(yaw), -cos(yaw))
	var r := Vector2(cos(yaw), -sin(yaw))
	var v := f * mv.y + r * mv.x
	var amount := v.length()
	if amount > 1.0:
		v = v.normalized()
	var running := Input.is_action_pressed("run") or (use_touch and touch.stick_vec.length() > 0.92)
	var spd := RUN_SPEED if running else WALK_SPEED
	pos = move_to(pos, pos + v * spd * delta)
	if amount > 0.1:
		_bob += delta * (9.5 if running else 7.5) * minf(amount, 1.0)
		var stp := int(_bob / PI)
		if stp != _last_step:
			_last_step = stp
			sfx.play("step", -18.0, randf_range(0.85, 1.05))
	_apply_cam()


## Slide along walls: try the full step, then each axis on its own.
func move_to(from: Vector2, to: Vector2) -> Vector2:
	if _free(to):
		return to
	var a := Vector2(to.x, from.y)
	if _free(a):
		return a
	var b := Vector2(from.x, to.y)
	if _free(b):
		return b
	return from


func _free(p: Vector2) -> bool:
	return town.in_regions(p, RADIUS) and not town.is_blocked(p, RADIUS)


func _apply_cam() -> void:
	var b := Basis.from_euler(Vector3(pitch, yaw, 0.0))
	var y := EYE + sin(_bob) * 0.03 + (0.14 if town.inside == "" and town._on_pavement(pos) else 0.0)
	town.cam.global_transform = Transform3D(b, Vector3(pos.x, y, pos.y))


func _pick_target() -> void:
	var f := Vector2(-sin(yaw), -cos(yaw))
	var best = null
	var best_score := -1.0
	for s in town.spots:
		if s.room != town.inside:
			continue
		var at: Vector3 = s.at
		var d := Vector2(at.x, at.z) - pos
		var dist := d.length()
		if dist > REACH + 0.4:
			continue
		var facing := f.dot(d / maxf(dist, 0.001)) if dist > 0.3 else 1.0
		if facing < 0.75:
			continue
		var score := facing - dist * 0.2
		if score > best_score:
			best_score = score
			best = s
	current = best


func place_name() -> String:
	if town.inside != "":
		return town.interiors[town.inside].name
	var best := ""
	var bd := INF
	for id in town.zones:
		var z: Dictionary = town.zones[id]
		var d: float = (z.at as Vector2).distance_to(pos) / float(z.r)
		if d < 1.6 and d < bd and PLACE_NAMES.has(id):
			bd = d
			best = PLACE_NAMES[id]
	if best != "":
		return best
	for i in Town.HZ.size():
		if absf(pos.y - Town.HZ[i]) < Town.ROAD + Town.WALK + 1.0:
			return Town.STREET_NAMES["h%d" % i]
	for i in Town.VX.size():
		if absf(pos.x - Town.VX[i]) < Town.ROAD + Town.WALK + 1.0:
			return Town.STREET_NAMES["v%d" % i]
	return "Сивий Яр"


# ----------------------------------------------------------------- thoughts without stopping

## Lines that drift by at the bottom of the screen while you keep walking.
func murmur(lines: Array, replace := false) -> void:
	if replace and _subs.size() > 1:
		# a new place speaks over the old one; keep only the line on screen
		_subs = [_subs[0]]
	for l in lines:
		_subs.append(str(l))


func subtitle() -> String:
	return _subs[0] if not _subs.is_empty() else ""


func _update_subs(delta: float) -> void:
	if _subs.is_empty():
		_sub_t = 0.0
		return
	_sub_t += delta
	var need := 2.2 + (_subs[0] as String).length() * 0.045
	if _sub_t >= need:
		_sub_t = 0.0
		_subs.pop_front()


func _check_zones() -> void:
	if town.inside != "":
		return
	for id in town.zones:
		if zones_seen.has(id):
			continue
		var z: Dictionary = town.zones[id]
		if (z.at as Vector2).distance_to(pos) < z.r:
			zones_seen[id] = true
			murmur(z.lines, true)


# ----------------------------------------------------------------- doing things

func interact(s: Dictionary) -> void:
	busy = true
	_release_mouse()
	match s.kind:
		"look":
			sfx.play("tick", -12.0, 0.9)
			await main.think(TownText.LOOKS[s.id][1])
		"art":
			await _pick_up(s.id)
		"npc":
			await _talk(s.who)
		"door":
			await _enter(s.to)
		"exit":
			await _leave()
		"phone":
			await _phone()
		"shop":
			await main.think(["Повертаюся. Скоро знову стемніє, і хтось подзвонить у дзвоник."])
			busy = false
			_finish("shop")
			return
	busy = false


func _pick_up(id: String) -> void:
	var d: Array = TownText.ARTIFACTS[id]
	sfx.play("paper", -6.0, 1.1)
	town.found[id] = true
	town.take(id)
	main.save_find(id)
	await main.think(["Знахідка: %s." % d[0]] + d[2])
	if town.found.size() == TownText.ARTIFACTS.size():
		await main.think(["П'ятдесят речей. Усе, що Сивий Яр загубив, тепер у мене в кишенях.", "Тепер я знаю місто краще, ніж воно знає себе. Можна повертатися."])
	elif town.found.size() % 10 == 0:
		murmur(["Уже %d знахідок. Кишені важчають, а місто — ні." % town.found.size()])


func _talk(who: String) -> void:
	var d: Array = TownText.PEOPLE[who]
	var lines: Array = d[1] if not talked.has(who) else d[2]
	talked[who] = true
	await main.talk(d[0], "", lines)


func _enter(room: String) -> void:
	sfx.play("door", -6.0)
	await main.tween_post("darken", 0.0, 1.0, 0.45)
	var it: Dictionary = town.interiors[room]
	town.set_inside(room)
	pos = it.spawn
	yaw = 0.0
	pitch = -0.05
	sfx.set_loop_volume("wind", -36.0)
	_apply_cam()
	await main.tween_post("darken", 1.0, 0.0, 0.5)
	if not zones_seen.has("in_" + room):
		zones_seen["in_" + room] = true
		murmur([_inside_thought(room)])


func _leave() -> void:
	sfx.play("door", -6.0)
	await main.tween_post("darken", 0.0, 1.0, 0.45)
	var it: Dictionary = town.interiors[town.inside]
	town.set_inside("")
	pos = it.exit
	yaw = PI if pos.y < 1.0 or pos.y > 100.0 else _face_street(pos)
	sfx.set_loop_volume("wind", -20.0)
	_apply_cam()
	await main.tween_post("darken", 1.0, 0.0, 0.5)


func _face_street(p: Vector2) -> float:
	# turn to face the nearest street so stepping out of a door looks onto it
	var best := INF
	var y := yaw
	for z in Town.HZ:
		if absf(p.y - z) < best:
			best = absf(p.y - z)
			y = 0.0 if p.y > z else PI
	for x in Town.VX:
		if absf(p.x - x) < best:
			best = absf(p.x - x)
			y = -PI / 2.0 if p.x > x else PI / 2.0
	return y


func _inside_thought(room: String) -> String:
	return {
		"apteka": "Пахне йодом і пилом. На прилавку — дзвоник, як у мене.",
		"poshta": "Сотні конвертів у шухлядках. На всіх — без зворотної адреси.",
		"zorya": "У фойє тепло, ніби щойно закінчився сеанс. Із залу долинає шурхіт плівки.",
		"hanna": "Ганнин дім. Тут досі пахне кашею й нафталіном. І дитячим милом.",
		"kovali": "Меблі під простирадлами. Плакати на місці. Сорок років — і ніхто не зняв.",
		"flat": "Двері не замкнені. Телевізор показує сітку. Хтось вийшов на хвилинку. Давно.",
		"library": "Тиша така, що чути, як шелестять сторінки. Хоча ніхто не читає.",
		"gastronom": "Вітрини світяться, продавчинь нема. Хліб теплий.",
		"station": "Зал очікування. Тут, мабуть, і чекають — тільки не знають чого.",
	}.get(room, "")


func open_map() -> void:
	busy = true
	_release_mouse()
	map.open()
	await map.closed
	busy = false


## Every so often, when nothing else is being said, a stray thought.
func _idle_thoughts(delta: float) -> void:
	if not _subs.is_empty():
		return
	_idle_in -= delta
	if _idle_in <= 0.0:
		_idle_in = randf_range(40.0, 70.0)
		murmur([TownText.IDLE[_idle_i % TownText.IDLE.size()]])
		_idle_i += 1


func _open_finds() -> void:
	busy = true
	_release_mouse()
	finds.show_panel()
	await finds.closed
	busy = false


func _finish(how: String) -> void:
	if done:
		return
	finished.emit(how)


# ----------------------------------------------------------------- the taxi home

func call_taxi() -> void:
	if busy or done:
		return
	busy = true
	_release_mouse()
	if town.inside != "":
		await main.think(["Спершу треба вийти на вулицю."])
		busy = false
		return
	await main.think(["Далеко я забрів. Додому пішки — до ночі не дійду."])
	var c: int = await dlg.choose(["Викликати таксі до «Скупки»", "Ще погуляю"])
	dlg.hide_box()
	if c != 0:
		busy = false
		return
	await taxi_ride()
	_finish("taxi")


## A taxi comes up the nearest street, stops beside you, and the day fades out on the way to the shop.
func taxi_ride() -> void:
	var lane := _nearest_lane(pos)
	var stop: Vector2 = lane[0]
	var dir: Vector2 = lane[1]
	var car := _make_car(Color(0.82, 0.74, 0.3), true)
	var from := stop - dir * 40.0
	car.position = Vector3(from.x, 0, from.y)
	car.rotation.y = atan2(-dir.x, -dir.y)
	town.add_child(car)
	sfx.loop("engine", -14.0, 1.0)
	var look_from := yaw
	var to_car := stop - pos
	var tw := create_tween().set_parallel()
	tw.tween_property(car, "position", Vector3(stop.x, 0, stop.y), 3.6).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_method(func(a: float):
		yaw = a
		_apply_cam(), look_from, look_from + wrapf(atan2(-to_car.x, -to_car.y) - look_from, -PI, PI), 1.2)
	await tw.finished
	sfx.set_loop_volume("engine", -22.0)
	await main.talk("Таксист", "", ["Куди вам?"], true)
	await main.think(["Тиха, сім. «Скупка»."])
	await main.talk("Таксист", "", ["А, та крамниця... Сідайте. Тільки я до дверей не під'їжджатиму.", "Не ображайтеся. Там речі у вікнах дивляться."])
	sfx.play("door", -6.0, 1.2)
	await main.tween_post("darken", 0.0, 1.0, 1.4)
	sfx.stop_loop("engine", 1.5)
	car.queue_free()


## The nearest point on the right-hand lane of the closest street, and the way the traffic goes there.
func _nearest_lane(p: Vector2) -> Array:
	var best := INF
	var out := [p, Vector2(1, 0)]
	for z in Town.HZ:
		var d := absf(p.y - z)
		if d < best:
			best = d
			out = [Vector2(clampf(p.x, -140, 140), z + 2.0), Vector2(-1, 0)] if p.y > z else [Vector2(clampf(p.x, -140, 140), z - 2.0), Vector2(1, 0)]
	for x in Town.VX:
		var d := absf(p.x - x)
		if d < best:
			best = d
			out = [Vector2(x + 2.0, clampf(p.y, -95, 95)), Vector2(0, 1)] if p.x > x else [Vector2(x - 2.0, clampf(p.y, -95, 95)), Vector2(0, -1)]
	return out


func _make_car(col: Color, taxi := false) -> Node3D:
	var n := Node3D.new()
	Gfx.box(n, Vector3(1.7, 0.6, 4.3), Vector3(0, 0.6, 0), col)
	Gfx.box(n, Vector3(1.5, 0.5, 2.1), Vector3(0, 1.15, 0.25), col.darkened(0.05))
	Gfx.box(n, Vector3(1.52, 0.4, 2.0), Vector3(0, 1.15, 0.25), Town.GLASS)
	for sx in [-0.8, 0.8]:
		for sz in [-1.35, 1.35]:
			Gfx.box(n, Vector3(0.22, 0.6, 0.6), Vector3(sx, 0.3, sz), Color(0.05, 0.05, 0.05))
		Gfx.box(n, Vector3(0.3, 0.2, 0.05), Vector3(sx * 0.75, 0.65, -2.16), Color(1.0, 0.95, 0.8), false, 1.5)
	if taxi:
		Gfx.box(n, Vector3(0.7, 0.2, 0.32), Vector3(0, 1.5, 0.25), Color(0.95, 0.9, 0.5), false, 0.8)
		var l := Gfx.label(n, "ТАКСІ", Vector3(0, 1.5, 0.42), 0.004, Color(0.1, 0.1, 0.1), 40)
		l.rotation.y = 0.0
		var l2 := Gfx.label(n, "ТАКСІ", Vector3(0, 1.5, 0.08), 0.004, Color(0.1, 0.1, 0.1), 40)
		l2.rotation.y = PI
		for k in 6:
			Gfx.box(n, Vector3(0.012, 0.12, 0.12), Vector3(0.86, 0.7, -1.2 + k * 0.24), Color(0.1, 0.1, 0.1) if k % 2 == 0 else Color(0.9, 0.9, 0.85))
	return n


# ----------------------------------------------------------------- chance events

const EVENTS := ["car", "dog", "crows", "phone", "toll", "figure", "lamps", "rain", "train", "radio", "ball", "blackout", "passerby", "fog", "paper", "mask"]


func random_event(force := "") -> String:
	var pool: Array = EVENTS.duplicate()
	pool.erase(_last_event)
	if night < 2:
		pool.erase("mask")
	if _rain:
		pool.erase("rain")
	if phone_ringing > 0.0 or (town.spots.filter(func(s): return s.kind == "phone")[0].at as Vector3).distance_to(Vector3(pos.x, 1.2, pos.y)) > 70.0:
		pool.erase("phone")
	var ev: String = force if force != "" else pool[randi() % pool.size()]
	_last_event = ev
	events_fired.append(ev)
	call("_ev_" + ev)
	return ev


## A point ahead of the player on open ground, roughly `dist` metres away.
func _ahead(dist: float, spread := 0.5) -> Vector2:
	for i in 12:
		var a := yaw + randf_range(-spread, spread)
		var p := pos + Vector2(-sin(a), -cos(a)) * dist * randf_range(0.8, 1.1)
		if _free(p):
			return p
	return pos + Vector2(-sin(yaw), -cos(yaw)) * 3.0


func _mover(node: Node3D, from: Vector3, to: Vector3, dur: float, spin := Vector3.ZERO, walk := false) -> void:
	node.position = from
	var d := to - from
	if d.length() > 0.01:
		node.rotation.y = atan2(-d.x, -d.z)
	town.add_child(node)
	_movers.append({"n": node, "from": from, "to": to, "dur": dur, "t": 0.0, "spin": spin, "walk": walk})


func _update_movers(delta: float) -> void:
	for m in _movers.duplicate():
		m.t += delta
		var k: float = clampf(m.t / m.dur, 0.0, 1.0)
		var n: Node3D = m.n
		if not is_instance_valid(n):
			_movers.erase(m)
			continue
		n.position = (m.from as Vector3).lerp(m.to, k)
		if m.spin != Vector3.ZERO:
			n.rotation += (m.spin as Vector3) * delta
		if m.walk:
			Gfx.animate_walk(n, m.t * 9.0, 1.0)
		if k >= 1.0:
			n.queue_free()
			_movers.erase(m)


func _ev_car() -> void:
	var lane := _nearest_lane(pos)
	var p: Vector2 = lane[0]
	var dir: Vector2 = lane[1]
	var car := _make_car([Color(0.5, 0.2, 0.17), Color(0.3, 0.36, 0.4), Color(0.6, 0.58, 0.5)][randi() % 3])
	_mover(car, Vector3(p.x, 0, p.y) - Vector3(dir.x, 0, dir.y) * 60.0, Vector3(p.x, 0, p.y) + Vector3(dir.x, 0, dir.y) * 60.0, 9.0)
	sfx.loop("engine", -18.0, 2.0)
	get_tree().create_timer(7.0).timeout.connect(func(): sfx.stop_loop("engine", 2.0))
	murmur(["Машина. Фари світять, а за кермом нікого не видно. Туман, мабуть."])


func _ev_dog() -> void:
	var p := _ahead(9.0)
	var dog := Node3D.new()
	Gfx.box(dog, Vector3(0.3, 0.3, 0.8), Vector3(0, 0.5, 0), Color(0.3, 0.26, 0.2))
	Gfx.box(dog, Vector3(0.22, 0.22, 0.3), Vector3(0, 0.7, -0.5), Color(0.3, 0.26, 0.2))
	for s in [Vector2(-0.1, -0.3), Vector2(0.1, -0.3), Vector2(-0.1, 0.3), Vector2(0.1, 0.3)]:
		Gfx.box(dog, Vector3(0.07, 0.36, 0.07), Vector3(s.x, 0.18, s.y), Color(0.25, 0.2, 0.16))
	var side := Vector3(cos(yaw), 0, -sin(yaw))
	_mover(dog, Vector3(p.x, 0, p.y) - side * 12.0, Vector3(p.x, 0, p.y) + side * 12.0, 3.2)
	sfx.play("bark", -8.0, randf_range(0.9, 1.1))
	murmur(["Собака. Перша жива душа за день. Біжить, наче за нею хтось женеться."])


func _ev_crows() -> void:
	var p := _ahead(10.0)
	for i in 7:
		var b := Node3D.new()
		Gfx.box(b, Vector3(0.25, 0.08, 0.12), Vector3.ZERO, Color(0.04, 0.04, 0.05))
		Gfx.box(b, Vector3(0.08, 0.06, 0.25), Vector3.ZERO, Color(0.04, 0.04, 0.05))
		var from := Vector3(p.x + randf_range(-2, 2), 0.3, p.y + randf_range(-2, 2))
		_mover(b, from, from + Vector3(randf_range(-20, 20), randf_range(14, 24), randf_range(-20, 20)), randf_range(3.0, 4.5), Vector3(0, 0, 6.0))
	sfx.play("crow", -6.0)
	murmur(["Ворони злетіли всі разом. Ніби їх хтось злякав. Я нікого не бачу."])


func _ev_phone() -> void:
	phone_ringing = 30.0
	murmur(["Десь на площі дзвонить таксофон."])


func _update_phone(delta: float) -> void:
	if phone_ringing <= 0.0:
		return
	phone_ringing -= delta
	var pp: Vector3 = town.spots.filter(func(s): return s.kind == "phone")[0].at
	var d := Vector2(pp.x, pp.z).distance_to(pos)
	var vol := lerpf(-6.0, -40.0, clampf(d / 70.0, 0.0, 1.0))
	if town.inside != "":
		vol -= 14.0
	sfx.loop("ring", vol, 0.2)
	if phone_ringing <= 0.0:
		sfx.stop_loop("ring", 0.4)


func _phone() -> void:
	if phone_ringing > 0.0:
		phone_ringing = 0.0
		sfx.stop_loop("ring", 0.1)
		sfx.play("click", -4.0)
		sfx.loop("static", -22.0, 0.5)
		var call: Array = TownText.PHONE_CALLS[randi() % TownText.PHONE_CALLS.size()]
		await main.talk("Голос у трубці", "", call)
		sfx.stop_loop("static", 0.5)
		await main.think(["Я поклав трубку. Вона ще довго була теплою."])
	else:
		sfx.play("click", -6.0)
		sfx.loop("static", -26.0, 0.3)
		await main.think(["Гудка нема. Тільки шипіння, ніби на тому кінці дихає туман."])
		sfx.stop_loop("static", 0.5)


func _ev_toll() -> void:
	for i in 3:
		get_tree().create_timer(i * 2.4).timeout.connect(func(): sfx.play("toll", -10.0))
	murmur(["Дзвонять у церкві. Тричі. Потім ще раз — один. Потім сім.", "Навіть дзвони тут знають, котра година."])


func _ev_figure() -> void:
	var p := _ahead(20.0, 0.2)
	_figure = Gfx.person({"coat": Color(0.04, 0.04, 0.05), "skin": Color(0.12, 0.12, 0.12), "head": "long", "hair": Color(0.03, 0.03, 0.03)})
	_figure.position = Vector3(p.x, 0, p.y)
	var d := pos - p
	_figure.rotation.y = atan2(-d.x, -d.y)
	town.add_child(_figure)
	sfx.play("heartbeat", -10.0)
	murmur(["У кінці вулиці хтось стоїть. Не рухається. Дивиться на мене."])
	_figure_t = 12.0


func _update_figure(delta: float) -> void:
	if _figure == null:
		return
	_figure_t -= delta
	var near := Vector2(_figure.position.x, _figure.position.z).distance_to(pos) < 16.0
	if near or _figure_t <= 0.0:
		_figure.queue_free()
		_figure = null
		if near:
			murmur(["...І нікого. Тільки туман поворухнувся на тому місці."])


func _ev_lamps() -> void:
	var near: Array = town.lamp_heads.filter(func(h: Vector3): return Vector2(h.x, h.z).distance_to(pos) < 35.0)
	near.shuffle()
	for h in near.slice(0, 4):
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.85, 0.6)
		l.light_energy = 0.0
		l.omni_range = 9.0
		l.position = h - Vector3(0, 0.3, 0)
		town.add_child(l)
		_fx_lights.append(l)
		var bulb := Gfx.box(town, Vector3(0.3, 0.06, 0.5), h - Vector3(0, 0.1, 0), Color(1.0, 0.9, 0.65), false, 2.0)
		l.tree_exited.connect(bulb.queue_free)
		var tw := create_tween()
		for k in 6:
			tw.tween_property(l, "light_energy", randf_range(1.2, 2.2), 0.08)
			tw.tween_property(l, "light_energy", 0.1, randf_range(0.05, 0.3))
		tw.tween_property(l, "light_energy", 1.8, 0.2)
		tw.tween_interval(8.0)
		tw.tween_property(l, "light_energy", 0.0, 1.0)
		tw.tween_callback(l.queue_free)
	sfx.play("buzz", -14.0)
	murmur(["Ліхтарі увімкнулися серед дня. Хтось вирішив, що вже ніч.", "Може, він і правий."])


func _ev_rain() -> void:
	_rain = CPUParticles3D.new()
	_rain.amount = 420
	_rain.lifetime = 0.9
	_rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain.emission_box_extents = Vector3(9, 0.5, 9)
	_rain.direction = Vector3(0.05, -1, 0)
	_rain.spread = 2.0
	_rain.gravity = Vector3(0, -18, 0)
	_rain.initial_velocity_min = 9.0
	_rain.initial_velocity_max = 12.0
	_rain.local_coords = false
	var dm := BoxMesh.new()
	dm.size = Vector3(0.025, 0.4, 0.025)
	_rain.mesh = dm
	_rain.material_override = Gfx.mat(Color(0.78, 0.82, 0.86), 0.25, 0.0)
	_rain.position = Vector3(0, 7, 0)
	town.cam.add_child(_rain)
	sfx.loop("rain", -14.0, 3.0)
	murmur(["Дощ. Теплий, як із чайника.", "Тут навіть дощ не холодний. Тут холодно тільки від туману."])
	var r := _rain
	get_tree().create_timer(40.0).timeout.connect(func():
		if is_instance_valid(r):
			r.emitting = false
			get_tree().create_timer(1.5).timeout.connect(r.queue_free)
		_rain = null
		sfx.stop_loop("rain", 3.0))


func _ev_train() -> void:
	sfx.play("horn", -12.0 if pos.y < -60.0 else -20.0)
	murmur(["Гудок потяга. Довгий, як зітхання.", "Потяги тут не зупиняються. Але гудуть, ніби хочуть попрощатися."])


func _ev_radio() -> void:
	sfx.play("riff", -16.0)
	get_tree().create_timer(3.6).timeout.connect(func(): sfx.play("riff", -18.0, 0.97))
	murmur(["З чийогось вікна — гітара. Той самий риф, що крутився на програвачі в домі Ковалів.", "Хтось і досі слухає «Сірий Січень»."])


func _ev_ball() -> void:
	var p := _ahead(7.0)
	var b := Node3D.new()
	Gfx.ball(b, 0.12, Vector3(0, 0.12, 0), Color(0.65, 0.18, 0.15), 8)
	var side := Vector3(cos(yaw), 0, -sin(yaw))
	_mover(b, Vector3(p.x, 0, p.y) - side * 8.0, Vector3(p.x, 0, p.y) + side * 10.0, 3.0, Vector3(6.0, 0, 0))
	sfx.play("thud", -16.0, 1.6)
	murmur(["М'ячик покотився через дорогу. Звідки — не бачу. Ніхто за ним не біжить."])


func _ev_blackout() -> void:
	for g in town.glow_meshes:
		g.visible = false
	sfx.play("buzz", -10.0, 0.6)
	murmur(["Світло у вікнах згасло все разом.", "...Ні, повернулося. Хтось там перевіряє, чи я дивлюся."])
	get_tree().create_timer(5.0).timeout.connect(func():
		for g in town.glow_meshes:
			g.visible = true)


func _ev_passerby() -> void:
	var p := _ahead(14.0, 0.4)
	var who := Gfx.person({"coat": [Color(0.3, 0.28, 0.25), Color(0.25, 0.3, 0.35), Color(0.4, 0.33, 0.3)][randi() % 3], "head": ["cap", "scarf", "short", "long"][randi() % 4]})
	var side := Vector3(cos(yaw), 0, -sin(yaw)) * (1.0 if randf() < 0.5 else -1.0)
	_mover(who, Vector3(p.x, 0, p.y) - side * 10.0, Vector3(p.x, 0, p.y) + side * 10.0, 14.0, Vector3.ZERO, true)
	murmur([TownText.PASSERBY[randi() % TownText.PASSERBY.size()]])


func _ev_fog() -> void:
	var tw := create_tween()
	tw.tween_property(town.env, "fog_density", 0.07, 4.0)
	tw.tween_interval(10.0)
	tw.tween_property(town.env, "fog_density", 0.022, 6.0)
	murmur(["Туман густішає. Я вже не бачу власних рук.", "Стою й рахую до ста. Так мене вчила мати."])


func _ev_paper() -> void:
	var p := _ahead(6.0)
	var sh := Node3D.new()
	Gfx.box(sh, Vector3(0.5, 0.01, 0.7), Vector3.ZERO, Color(0.8, 0.78, 0.7))
	var side := Vector3(cos(yaw), 0, -sin(yaw))
	_mover(sh, Vector3(p.x, 0.6, p.y) - side * 10.0, Vector3(p.x, 2.0, p.y) + side * 14.0, 5.0, Vector3(3.0, 1.0, 4.0))
	sfx.play("paper", -10.0, 0.8)
	murmur(["Повз мене пролетіла газета. Заголовок: «ТУМАН. БЕЗ ЗМІН»."])


func _ev_mask() -> void:
	var p := _ahead(34.0, 0.3)
	var m := Node3D.new()
	Gfx.box(m, Vector3(0.5, 0.35, 1.6), Vector3(0, 0.5, 0), Color(0.5, 0.52, 0.48))
	for s in [Vector2(-0.35, -0.6), Vector2(0.35, -0.6), Vector2(-0.35, 0.6), Vector2(0.35, 0.6)]:
		Gfx.box(m, Vector3(0.1, 0.8, 0.1), Vector3(s.x, 0.4, s.y), Color(0.45, 0.47, 0.43))
	Gfx.box(m, Vector3(0.42, 0.5, 0.12), Vector3(0, 0.7, -0.85), Color(0.92, 0.9, 0.85), false, 0.35)
	var side := Vector3(cos(yaw), 0, -sin(yaw))
	_mover(m, Vector3(p.x, 0, p.y) - side * 14.0, Vector3(p.x, 0, p.y) + side * 14.0, 5.5)
	sfx.play("hum", -14.0)
	murmur(["Там, у тумані, щось довге проповзло через дорогу. Біла маска. Заклепки.", "Воно ж лишилося в спогаді. У вісімдесят п'ятому. Правда ж?"])
