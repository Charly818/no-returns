extends Node
## Entry point. Renders 3D into a low-res viewport, pushes it through the CRT shader,
## layers the UI on top and runs the story of Night One.

signal tapped

const LOW_H := 225
const PAL_SHOP := [Color(0.02, 0.012, 0.01), Color(0.22, 0.12, 0.07), Color(0.74, 0.53, 0.3), Color(0.99, 0.92, 0.76), 0.3, 1.3]
const PAL_MEM := [Color(0.02, 0.0, 0.0), Color(0.32, 0.04, 0.04), Color(0.86, 0.22, 0.16), Color(1.0, 0.86, 0.76), 0.06, 1.6]
const PAL_TOWN := [Color(0.03, 0.035, 0.04), Color(0.2, 0.23, 0.25), Color(0.56, 0.6, 0.58), Color(0.95, 0.94, 0.88), 0.35, 1.2]
const PAL_GUITAR := [Color(0.0, 0.02, 0.01), Color(0.04, 0.17, 0.08), Color(0.36, 0.78, 0.42), Color(0.9, 1.0, 0.86), 0.06, 1.6]
## The guitar lies on the counter neck to the right, strings up.
const GUITAR_SCALE := 0.75
const GUITAR_REST_Y := 1.06 + 0.03 * GUITAR_SCALE + 0.002
const GUITAR_SPOTS := [
	{"local": Vector3(0.055, 0.66, 0.0), "normal": Vector3(0, 0, 1), "text": "Шість кілків, п'ять струн. Першої, найтоншої, немає. Кілок порожній і чистий, ніби її ніколи й не ставили."},
	{"local": Vector3(-0.08, -0.32, 0.036), "normal": Vector3(0, 0, 1), "text": "Наліпка: «СІРИЙ СІЧЕНЬ». Літери вирізані з газети по одній і наклеєні криво."},
	{"local": Vector3(0, -0.22, -0.032), "normal": Vector3(0, 0, -1), "text": "На звороті ключем вишкрябано: «К + Н. Гурт назавжди»."},
]
const BOX_SPOTS := [
	{"local": Vector3(0, -0.012, 0.125), "normal": Vector3(0, 0, 1), "text": "Латунна табличка: «Олі». Літери майже стерті, ніби її роками терли пальцем."},
	{"local": Vector3(0.21, -0.01, 0), "normal": Vector3(1, 0, 0), "text": "Ключ для заводу погнутий. Він не провертається: механізм усередині заклинило."},
	{"local": Vector3(0, -0.075, 0), "normal": Vector3(0, -1, 0), "up": Vector3(0, 0, 1), "text": "На дні щось видряпано ножем. Нерівні літери: «ПРОБАЧ»."},
]

var vp: SubViewport
var screen: TextureRect
var post: ShaderMaterial
var ui: Control
var hud_root: Control
var dlg: DialogueUI
var paper: PaperView
var lock: MusicLock
var inspect: InspectUI
var touch: TouchControls
var card: ColorRect
var card_title: Label
var card_sub: Label
var card_extra: Label
var card_btn: Button
var sfx: Sfx
var shop: Shop
var mem: MemoryBox
var mem2: MemoryGuitar
## Which night to start after a reload ("Далі: ніч друга" on the end card).
static var next_night := 0
const SAVE_PATH := "user://progress.cfg"
var roam: ShopRoam
var town: Town
var walk: TownWalk
var card_btn2: Button
var use_touch := false
var args := {}
var result := {}
var _await_tap := false
var _card_next := 0
## Things from earlier nights standing in the shop, by id ("box", "guitar"); each can be replayed.
var shelf := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.trim_prefix("--").split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_setup_input()
	sfx = Sfx.new()
	add_child(sfx)
	vp = SubViewport.new()
	vp.size = Vector2i(400, LOW_H)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_3d = Viewport.MSAA_DISABLED
	add_child(vp)
	var base := CanvasLayer.new()
	base.layer = 0
	add_child(base)
	screen = TextureRect.new()
	screen.texture = vp.get_texture()
	screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	screen.stretch_mode = TextureRect.STRETCH_SCALE
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post = ShaderMaterial.new()
	post.shader = load("res://shaders/post.gdshader")
	screen.material = post
	base.add_child(screen)
	var top := CanvasLayer.new()
	top.layer = 1
	add_child(top)
	ui = Control.new()
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(ui)
	hud_root = Control.new()
	hud_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(hud_root)
	touch = TouchControls.new()
	touch.visible = false
	ui.add_child(touch)
	inspect = InspectUI.new()
	inspect.sfx = sfx
	ui.add_child(inspect)
	dlg = DialogueUI.new()
	dlg.sfx = sfx
	ui.add_child(dlg)
	inspect.dlg = dlg
	inspect.vp = vp
	paper = PaperView.new()
	ui.add_child(paper)
	lock = MusicLock.new()
	lock.sfx = sfx
	ui.add_child(lock)
	_build_card()
	var scan := ColorRect.new()
	scan.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scan.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/scan.gdshader")
	scan.material = sm
	ui.add_child(scan)
	get_viewport().size_changed.connect(_on_resize)
	_on_resize()
	use_touch = DisplayServer.is_touchscreen_available() or args.has("touch")
	_apply_palette(PAL_SHOP)
	if args.has("test"):
		var t: Node = load("res://tools/autotest.gd").new()
		t.set("main", self)
		add_child(t)
	_run.call_deferred()


func _setup_input() -> void:
	var keys := {
		"move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
		"move_up": [KEY_W, KEY_UP], "move_down": [KEY_S, KEY_DOWN],
		"interact": [KEY_E, KEY_SPACE], "wind": [KEY_R],
		"taxi": [KEY_T], "finds": [KEY_TAB, KEY_I], "run": [KEY_SHIFT], "map": [KEY_M],
		# first person (shop walk): A/D strafe, arrows turn
		"strafe_left": [KEY_A], "strafe_right": [KEY_D],
		"turn_left": [KEY_LEFT], "turn_right": [KEY_RIGHT],
	}
	for a in keys:
		if not InputMap.has_action(a):
			InputMap.add_action(a, 0.25)
		for k in keys[a]:
			var e := InputEventKey.new()
			e.physical_keycode = k
			InputMap.action_add_event(a, e)
	var pads := {"interact": JOY_BUTTON_A, "wind": JOY_BUTTON_X}
	for a in pads:
		var e := InputEventJoypadButton.new()
		e.button_index = pads[a]
		InputMap.action_add_event(a, e)
	for a in ["look_up", "look_down"]:
		if not InputMap.has_action(a):
			InputMap.add_action(a, 0.25)
	for m in [["move_left", JOY_AXIS_LEFT_X, -1.0], ["move_right", JOY_AXIS_LEFT_X, 1.0], ["move_up", JOY_AXIS_LEFT_Y, -1.0], ["move_down", JOY_AXIS_LEFT_Y, 1.0],
			["strafe_left", JOY_AXIS_LEFT_X, -1.0], ["strafe_right", JOY_AXIS_LEFT_X, 1.0],
			["turn_left", JOY_AXIS_RIGHT_X, -1.0], ["turn_right", JOY_AXIS_RIGHT_X, 1.0],
			["look_up", JOY_AXIS_RIGHT_Y, -1.0], ["look_down", JOY_AXIS_RIGHT_Y, 1.0]]:
		var e := InputEventJoypadMotion.new()
		e.axis = m[1]
		e.axis_value = m[2]
		InputMap.action_add_event(m[0], e)


func _build_card() -> void:
	card = ColorRect.new()
	card.color = Color(0.01, 0.005, 0.005)
	card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.visible = false
	ui.add_child(card)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 18)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(box)
	var fv := FontVariation.new()
	fv.base_font = ThemeDB.fallback_font
	fv.spacing_glyph = 6
	card_title = Label.new()
	card_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card_title.add_theme_font_override("font", fv)
	card_title.add_theme_font_size_override("font_size", 52)
	card_title.add_theme_color_override("font_color", Color(0.9, 0.82, 0.74))
	box.add_child(card_title)
	card_sub = Label.new()
	card_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card_sub.add_theme_font_size_override("font_size", 26)
	card_sub.add_theme_color_override("font_color", Color(0.86, 0.27, 0.22))
	box.add_child(card_sub)
	card_extra = Label.new()
	card_extra.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card_extra.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card_extra.add_theme_font_size_override("font_size", 22)
	card_extra.add_theme_color_override("font_color", Color(0.62, 0.55, 0.5))
	box.add_child(card_extra)
	card_btn = Button.new()
	card_btn.text = "  Почати знову  "
	card_btn.add_theme_font_size_override("font_size", 26)
	card_btn.custom_minimum_size = Vector2(0, 64)
	card_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	DialogueUI._style_button(card_btn)
	card_btn.visible = false
	card_btn.pressed.connect(func():
		next_night = _card_next
		get_tree().reload_current_scene())
	box.add_child(card_btn)
	card_btn2 = Button.new()
	card_btn2.text = "  Прогулятися Сивим Яром  "
	card_btn2.add_theme_font_size_override("font_size", 24)
	card_btn2.custom_minimum_size = Vector2(0, 58)
	card_btn2.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	DialogueUI._style_button(card_btn2)
	card_btn2.visible = false
	card_btn2.pressed.connect(_walk_from_card)
	box.add_child(card_btn2)


func _on_resize() -> void:
	var s := get_viewport().get_visible_rect().size
	var aspect := maxf(1.0, s.x / maxf(1.0, s.y))
	vp.size = Vector2i(int(round(LOW_H * aspect)), LOW_H)
	post.set_shader_parameter("res", Vector2(vp.size))


func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch and not use_touch:
		use_touch = true
		if mem:
			mem.use_touch = true
			touch.visible = not paper.visible and not lock.visible
		if roam and not roam.done:
			roam.use_touch = true
			touch.visible = true
		if walk and not walk.done:
			walk.use_touch = true
			touch.visible = true


func _unhandled_input(e: InputEvent) -> void:
	if not _await_tap:
		return
	if (e is InputEventMouseButton and e.pressed) or (e is InputEventKey and e.pressed and not e.echo) or (e is InputEventJoypadButton and e.pressed):
		get_viewport().set_input_as_handled()
		tapped.emit()


func wait_tap() -> void:
	_await_tap = true
	await tapped
	_await_tap = false


func wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


# ----------------------------------------------------------------- screen effects

func _set_post(param: String, v) -> void:
	post.set_shader_parameter(param, v)


func _apply_palette(p: Array) -> void:
	for i in 4:
		post.set_shader_parameter("pal%d" % i, p[i])
	post.set_shader_parameter("keep_color", p[4])
	post.set_shader_parameter("gain", p[5])


func tween_post(param: String, from: float, to: float, dur: float) -> void:
	var tw := create_tween()
	tw.tween_method(func(v: float): post.set_shader_parameter(param, v), from, to, dur)
	await tw.finished


func hit_flash() -> void:
	post.set_shader_parameter("flash_color", Color(0.75, 0.02, 0.02))
	tween_post("glitch", 0.9, 0.0, 0.9)
	await tween_post("flash", 0.85, 0.0, 0.7)
	post.set_shader_parameter("flash_color", Color(1, 1, 1))


func set_pulse(v: float) -> void:
	post.set_shader_parameter("pulse", v)


func dive_out() -> void:
	sfx.loop("static", -4.0, 0.8)
	post.set_shader_parameter("flash_color", Color(1, 0.97, 0.94))
	tween_post("glitch", 0.0, 1.0, 1.4)
	await wait(0.9)
	await tween_post("flash", 0.0, 1.0, 0.5)
	post.set_shader_parameter("darken", 1.0)
	post.set_shader_parameter("flash", 0.0)
	post.set_shader_parameter("glitch", 0.0)
	sfx.stop_loop("static", 0.5)


func dive_in() -> void:
	tween_post("glitch", 0.7, 0.0, 1.2)
	await tween_post("darken", 1.0, 0.0, 1.0)


func show_card(title: String, sub: String, hold := 2.2, extra := "") -> void:
	card_title.text = title
	card_sub.text = sub
	card_extra.text = extra
	card.visible = true
	card.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(card, "modulate:a", 1.0, 0.8)
	await tw.finished
	await wait(hold)
	var tw2 := create_tween()
	tw2.tween_property(card, "modulate:a", 0.0, 0.8)
	await tw2.finished
	card.visible = false


func snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)


# ----------------------------------------------------------------- story helpers

func think(lines: Array) -> void:
	for l in lines:
		await dlg.say("", str(l))
	dlg.hide_box()


## "раз / рази / разів" for a count.
static func times_word(n: int) -> String:
	var m10 := n % 10
	var m100 := n % 100
	if m10 == 1 and m100 != 11:
		return "раз"
	if m10 >= 2 and m10 <= 4 and (m100 < 12 or m100 > 14):
		return "рази"
	return "разів"


func talk(who: String, face: String, lines: Array, keep := false) -> void:
	for l in lines:
		await dlg.say(who, str(l), face)
	if not keep:
		dlg.hide_box()


# ----------------------------------------------------------------- the night

func _run() -> void:
	shop = Shop.new()
	shop.sfx = sfx
	vp.add_child(shop)
	sfx.loop("drone_shop", -16.0, 2.0)
	match args.get("start", ""):
		"memory":
			result = await memory_phase()
			await return_phase()
			return
		"return":
			shop.place_item(Shop.make_music_box(true))
			result = {"unjammed": args.get("unjammed", "1") == "1", "deaths": 1}
			await return_phase()
			return
		"night2":
			await night_two()
			return
		"town":
			await day_in_town(int(args.get("next", "2")))
			return
		"guitar":
			result = {"unjammed": true}
			_shelve_box(true)
			await shop.place_item(Shop.make_guitar(5), GUITAR_REST_Y, Basis(Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)).scaled(Vector3.ONE * GUITAR_SCALE))
			result.merge(await guitar_phase(), true)
			await return_two()
			return
	var night := next_night
	next_night = 0
	if night == 0:
		night = await title_screen()
	if night == 2:
		await night_two()
		return
	if night == TOWN:
		await day_in_town(0 if load_progress().get("night2", false) else 2)
		return
	await show_card("НІЧ ПЕРША", "Сивий Яр. 3:17")
	await night_one()


## Title pick that means "walk the town" rather than a night.
const TOWN := 9


static func load_finds() -> Dictionary:
	var cf := ConfigFile.new()
	var out := {}
	if cf.load(SAVE_PATH) == OK and cf.has_section("finds"):
		for k in cf.get_section_keys("finds"):
			if cf.get_value("finds", k, false) and TownText.ARTIFACTS.has(k):
				out[k] = true
	return out


static func save_find(id: String) -> void:
	var cf := ConfigFile.new()
	cf.load(SAVE_PATH)
	cf.set_value("finds", id, true)
	cf.save(SAVE_PATH)


static func load_progress() -> Dictionary:
	var cf := ConfigFile.new()
	if cf.load(SAVE_PATH) != OK:
		return {}
	return {"night1": cf.get_value("progress", "night1", false), "unjammed": cf.get_value("progress", "unjammed", false),
		"night2": cf.get_value("progress", "night2", false), "recorded": cf.get_value("progress", "recorded", false)}


static func save_progress(p: Dictionary) -> void:
	var cf := ConfigFile.new()
	cf.load(SAVE_PATH)
	for k in p:
		cf.set_value("progress", k, p[k])
	cf.save(SAVE_PATH)


## Returns the night to play: 1, or 2 once Night One has been finished.
func title_screen() -> int:
	post.set_shader_parameter("darken", 0.45)
	card.visible = true
	card.color = Color(0, 0, 0, 0.35)
	card.modulate.a = 1.0
	card_title.text = "ПОВЕРНЕННЮ НЕ ПІДЛЯГАЄ"
	card_sub.text = "прототип · ніч перша"
	card_extra.text = "торкніться, щоб увійти"
	var tw := create_tween().set_loops()
	tw.tween_property(card_extra, "modulate:a", 0.25, 0.9)
	tw.tween_property(card_extra, "modulate:a", 1.0, 0.9)
	await wait_tap()
	tw.kill()
	card_extra.modulate.a = 1.0
	sfx.play("bell", -6.0)
	var tw2 := create_tween()
	tw2.tween_property(card, "modulate:a", 0.0, 1.0)
	await tween_post("darken", 0.45, 1.0, 1.0)
	card.visible = false
	card.color = Color(0.01, 0.005, 0.005)
	post.set_shader_parameter("darken", 0.0)
	if load_progress().get("night1", false):
		var c := await dlg.choose(["Ніч друга", "Ніч перша", "Прогулятися Сивим Яром"])
		dlg.hide_box()
		return [2, 1, TOWN][c]
	return 1


func night_one() -> void:
	await think(["Годинник знову показує 3:17.", "Він завжди показує 3:17. Скільки я себе тут пам'ятаю."])
	await wait(1.0)
	# -- the postman
	var postman := Gfx.person({"height": 1.84, "coat": Color(0.2, 0.22, 0.26), "head": "cap", "bag": true, "skin": Color(0.7, 0.6, 0.52), "hair": Color(0.25, 0.2, 0.15)})
	await shop.customer_enter(postman)
	await talk("Листоноша", "postman", ["Доброї ночі. Вам лист.", "Без зворотної адреси. Я такі не беру, але цей... сам ліг мені в сумку."], true)
	var c := await dlg.choose(["Хто його надіслав?", "Дякую."])
	if c == 0:
		await talk("Листоноша", "postman", ["У Сивому Яру не питають, хто надіслав.", "Питають, кому."])
	else:
		await talk("Листоноша", "postman", ["Не дякуйте. Таку пошту краще не отримувати."])
	sfx.play("paper", -2.0)
	await paper.show_letter(["Власнику крамниці.", "Сивий Яр, вул. Туманна, 3.", "", "", "Не купуй скриньку."])
	shop.curios.letter.visible = true
	await talk("Листоноша", "postman", ["Ну, я пішов. Не засиджуйтеся до ранку.", "...Хоча ранку тут давно ніхто не бачив."])
	await shop.customer_leave()
	await think(["Скриньку?.."])
	await wait(1.5)
	# -- the widow
	var widow := Gfx.person({"height": 1.62, "coat": Color(0.16, 0.13, 0.13), "head": "scarf", "scarf": Color(0.24, 0.1, 0.09), "skin": Color(0.75, 0.66, 0.58)})
	await shop.customer_enter(widow)
	await talk("Ганна", "widow", ["Доброї ночі. Ви ще приймаєте речі?", "У мене є одна. Стара, але гарна."])
	await shop.place_item(Shop.make_music_box(true))
	await talk("Ганна", "widow", ["Музична скринька. Чоловік зробив її для нашої доньки.", "Донька давно виросла й поїхала в місто. А чоловіка вже нема.", "Подивіться, якщо хочете."])
	shop.set_cam_view("counter")
	shop.sway = 0.25
	await wait(0.9)
	inspect.shop = shop
	await inspect.start(BOX_SPOTS, Shop.COUNTER_TOP)
	shop.set_cam_view("home")
	shop.sway = 1.0
	await think(["Дерево тепле. Ніби її щойно тримали в руках."])
	await talk("Ганна", "widow", ["То що? Візьмете?"])
	await think(["Коли я торкаюся старих речей, я бачу, звідки вони прийшли.", "Ніхто в Сивому Яру про це не знає. Навіть вона."])
	await dlg.choose(["Торкнутися скриньки"])
	dlg.hide_box()
	result = await memory_phase()
	await return_phase()


func memory_phase() -> Dictionary:
	await dive_out()
	vp.remove_child(shop)
	sfx.stop_loop("drone_shop", 0.5)
	await show_card("СПОГАД", "Музична скринька · 1987")
	mem = MemoryBox.new()
	mem.main = self
	mem.sfx = sfx
	mem.dlg = dlg
	mem.paper = paper
	mem.lock = lock
	mem.touch = touch
	mem.hud_root = hud_root
	mem.use_touch = use_touch
	vp.add_child(mem)
	mem.cam.make_current()
	_apply_palette(PAL_MEM)
	touch.visible = use_touch
	await dive_in()
	mem.begin()
	var res: Dictionary = await mem.finished
	touch.visible = false
	touch.release_all()
	set_pulse(0.0)
	await dive_out()
	mem.queue_free()
	mem = null
	vp.add_child(shop)
	shop.cam.make_current()
	_apply_palette(PAL_SHOP)
	sfx.loop("drone_shop", -16.0, 1.5)
	# the box comes back the way the memory left it
	if shop.item:
		shop.item.queue_free()
	var nb := Shop.make_music_box(not res.get("unjammed", false))
	shop.add_child(nb)
	nb.position = Vector3(0, 1.14, -0.12)
	shop.item = nb
	await dive_in()
	return res


func return_phase() -> void:
	var unjammed: bool = result.get("unjammed", false)
	if shop.customer == null:
		var widow := Gfx.person({"height": 1.62, "coat": Color(0.16, 0.13, 0.13), "head": "scarf", "scarf": Color(0.24, 0.1, 0.09), "skin": Color(0.75, 0.66, 0.58)})
		shop.add_child(widow)
		widow.position = Vector3(0, 0, -0.95)
		widow.rotation.y = PI
		shop.customer = widow
	if unjammed:
		shop.set_box_playing(true)
		sfx.box_volume = -9.0
		sfx.box_speed = 0.9
		sfx.box_start()
		await think(["...Скринька грає.", "Ключ, щойно погнутий, тепер рівний. Те, що я змінив там, лишилося тут."])
		await talk("Ганна", "widow", ["Вона... грає?", "Сорок років мовчала. Він стільки разів пробував її полагодити."], true)
	else:
		await talk("Ганна", "widow", ["Ви так довго тримали її в руках. Ніби заснули."], true)
	var c := await dlg.choose(["Ваша донька не поїхала в місто.", "Скільки ви за неї хочете?"])
	if c == 0:
		await talk("Ганна", "widow", ["...", "Звідки ви знаєте?", "Тієї ночі він завів їй скриньку. А зранку ліжко було порожнє, і вікно — навстіж.", "Він потім усе життя робив ці скриньки. Казав: якщо мелодія колись заграє знову, Оля почує й прийде додому."])
	else:
		await talk("Ганна", "widow", ["Гроші мені не потрібні. Мені потрібно, щоб її не було в моєму домі."])
	if unjammed:
		await talk("Ганна", "widow", ["Нехай грає тут. У мене вдома її ніхто не почує.", "А тут... може, хтось і почує."])
	else:
		await talk("Ганна", "widow", ["Заберіть її. Я більше не можу слухати цю тишу."])
	await shop.customer_leave()
	await shop.move_item_to_shelf()
	shelf["box"] = shop.item
	await think(["Ще одна річ на полиці.", "Товар поверненню не підлягає."])
	var how := await roam_until_done(1)
	unjammed = result.get("unjammed", false)
	var deaths: int = result.get("deaths", 0)
	var stat := "Музика стихала у спогаді %d %s." % [deaths, times_word(deaths)] if deaths > 0 else "Ви жодного разу не дали музиці стихнути."
	if unjammed:
		shop.show_girl_at_door(true)
		shop.set_cam_view("door")
		await wait(0.6)
		await shop.open_door()
		await wait(1.0)
		await talk("Дівчинка", "girl", ["...Ви чуєте?", "Хтось грає мою пісню."])
		await dive_out()
		sfx.box_stop()
		await end_screen("Скринька заграла знову. Хтось прийшов на звук.", stat, 1)
	else:
		await wait(0.6)
		sfx.play("bell", -4.0)
		shop._swing_bell()
		if how == "door":
			await think(["Я вже взявся за ключ, коли над дверима дзенькнув дзвоник.", "Але за склом тільки туман."])
		else:
			await think(["Дзвоник над дверима. Але за склом тільки туман."])
		await dive_out()
		await end_screen("Скринька мовчить. Ніхто не прийшов.", stat, 1)


## Walks the shop until the night ends; touching a shelved thing again replays its memory first.
func roam_until_done(night: int) -> String:
	var intro := true
	while true:
		var how := await roam_phase(night, intro)
		intro = false
		if not how.begins_with("replay_"):
			return how
		await replay(how.trim_prefix("replay_"))
	return "time"


## Lives a shelved thing's memory again. The new outcome replaces the old one, here and in the save.
func replay(id: String) -> void:
	var node: Node3D = shelf[id]
	var xf := node.transform
	var saved: Node3D = shop.item
	shop.item = node
	sfx.box_stop()
	await think(["Речі пам'ятають усе. І щоразу дають ще одну спробу."])
	if id == "box":
		var res := await memory_phase()
		result["unjammed"] = res.get("unjammed", false)
		save_progress({"unjammed": result.unjammed})
	else:
		var res := await guitar_phase()
		result["recorded"] = res.get("recorded", false)
		if load_progress().get("night2", false):
			save_progress({"recorded": result.recorded})
	var nn: Node3D = shop.item
	nn.transform = xf
	shelf[id] = nn
	shop.item = nn if saved == node else saved
	if result.get("unjammed", false):
		nn = shelf.get("box")
		if nn:
			nn.set_meta("playing", true)
			(nn.get_node("Lid") as Node3D).rotation.x = -1.3
		sfx.box_start()
	await think(["Я знову в крамниці. Годинник, як і завжди, показує 3:17."])


## Free walk around the shop before dawn. Returns "door" (closed early), "time" or "replay_<id>".
func roam_phase(night := 1, intro := true) -> String:
	await tween_post("darken", 0.0, 1.0, 0.6)
	roam = ShopRoam.new()
	roam.main = self
	roam.shop = shop
	roam.sfx = sfx
	roam.dlg = dlg
	roam.paper = paper
	roam.inspect = inspect
	roam.touch = touch
	roam.hud_root = hud_root
	roam.use_touch = use_touch
	roam.unjammed = result.get("unjammed", false)
	roam.recorded = result.get("recorded", false)
	roam.items = shelf
	roam.night = night
	add_child(roam)
	roam.begin()
	inspect.shop = shop
	await tween_post("darken", 1.0, 0.0, 0.8)
	if intro:
		await think(["До світанку ще є час.", "Можна пройтися крамницею. Подивитися, що в мене назбиралося."])
	roam.busy = false
	var how: String = await roam.finished
	await tween_post("darken", 0.0, 1.0, 0.7)
	roam.end_roam()
	roam.queue_free()
	roam = null
	sfx.box_volume = -9.0
	await tween_post("darken", 1.0, 0.0, 0.7)
	return how


func end_screen(sub: String, stat: String, night := 1) -> void:
	sfx.stop_loop("drone_shop", 1.0)
	card.visible = true
	card.modulate.a = 0.0
	card_title.text = "НІЧ ПЕРША ЗАВЕРШЕНО" if night == 1 else "НІЧ ДРУГА ЗАВЕРШЕНО"
	card_sub.text = sub
	if night == 1:
		save_progress({"night1": true, "unjammed": result.get("unjammed", false)})
		card_extra.text = stat
		card_btn.text = "  Далі: ніч друга  "
		_card_next = 2
	else:
		save_progress({"night2": true, "recorded": result.get("recorded", false)})
		card_extra.text = stat + "\n\nЦе прототип. Далі буде."
		card_btn.text = "  Почати знову  "
		_card_next = 1
	card_btn.visible = true
	card_btn2.visible = true
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var tw := create_tween()
	tw.tween_property(card, "modulate:a", 1.0, 1.2)
	await tw.finished
	card_btn.grab_focus()


# ----------------------------------------------------------------- night two: the guitar

## Night One's music box on its shelf, playing or silent the way the player left it.
func _shelve_box(unjammed: bool) -> void:
	var b := Shop.make_music_box(not unjammed)
	shelf["box"] = b
	shop.add_child(b)
	b.position = Vector3(-2.9, 1.42, -2.3)
	b.rotation = Vector3(0, PI / 2, 0)
	if unjammed:
		b.set_meta("playing", true)
		(b.get_node("Lid") as Node3D).rotation.x = -1.3


static func make_nika() -> Node3D:
	var hair := Color(0.92, 0.86, 0.6)
	var p := Gfx.person({"height": 1.66, "coat": Color(0.5, 0.56, 0.5), "skin": Color(0.84, 0.82, 0.8), "head": "long", "hair": hair, "legs": Color(0.25, 0.28, 0.36)})
	Gfx.box(p.get_node("Body/Head"), Vector3(0.26, 0.55, 0.08), Vector3(0, -0.3, 0.1), hair)
	# wet: a dark puddle grows where she stands
	var puddle := Gfx.cyl(p, 0.42, 0.42, 0.004, Vector3(0, 0.004, 0), Color(0.05, 0.06, 0.07), 10)
	puddle.name = "Puddle"
	puddle.scale = Vector3(0.2, 1, 0.2)
	return p


func night_two() -> void:
	var prog := load_progress()
	result = {"unjammed": prog.get("unjammed", false)}
	_shelve_box(result.unjammed)
	if result.unjammed:
		sfx.box_volume = -16.0
		sfx.box_start()
	await show_card("НІЧ ДРУГА", "Сивий Яр. 3:17")
	await think(["Знову 3:17.", "Скринька на полиці ледь чутно дзенькає. Ганна по неї так і не повернулася." if prog.get("unjammed", false) else "Скринька на полиці мовчить. Ганна по неї так і не повернулася."])
	await wait(0.8)
	sfx.play("paper", -2.0)
	await think(["Під дверима шурхотить конверт. Знову без зворотної адреси."])
	await paper.show_letter(["Власнику крамниці.", "", "", "Не слухай, що вона принесе."])
	shop.curios.letter.visible = true
	await think(["«Не слухай»?.."])
	await wait(1.0)
	var nika := make_nika()
	await shop.customer_enter(nika)
	var tw := create_tween()
	tw.tween_property(nika.get_node("Puddle"), "scale", Vector3.ONE, 6.0)
	await talk("Ніка", "nika", ["Доброї ночі. Ви ж скуповуєте старі речі?", "Вибачте, з мене тече. Там такий туман, що з волосся капає.", "Візьміть оце. Гітару. Ми з братом зробили її самі, з дверцят від шафи."], true)
	var g := Shop.make_guitar(5)
	await shop.place_item(g, GUITAR_REST_Y, Basis(Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)).scaled(Vector3.ONE * GUITAR_SCALE))
	var c := await dlg.choose(["Чому ви її продаєте?", "На ній бракує струни."])
	if c == 0:
		await talk("Ніка", "nika", ["Брат казав, що вона приносить нещастя.", "Ми посварилися через неї. Давно. Я пішла з дому й... не дійшла назад."])
	else:
		await talk("Ніка", "nika", ["Першої. Найтоншої. Її тоді ніде не можна було дістати.", "Я пішла шукати. Шукаю досі."])
	await talk("Ніка", "nika", ["Подивіться, якщо хочете. Тільки обережно: вона мокра."])
	shop.set_cam_view("counter")
	shop.sway = 0.25
	await wait(0.9)
	inspect.shop = shop
	await inspect.start(GUITAR_SPOTS, Shop.COUNTER_TOP)
	shop.set_cam_view("home")
	shop.sway = 1.0
	await think(["Гриф холодний і вологий, ніби гітару довго несли крізь туман.", "Коли я торкаюся старих речей, я бачу, звідки вони прийшли. Цього разу я майже чую."])
	await talk("Ніка", "nika", ["То що, візьмете?"])
	await dlg.choose(["Торкнутися гітари"])
	dlg.hide_box()
	result.merge(await guitar_phase(), true)
	await return_two()


func guitar_phase() -> Dictionary:
	sfx.box_stop()
	await dive_out()
	vp.remove_child(shop)
	sfx.stop_loop("drone_shop", 0.5)
	await show_card("СПОГАД", "Гітара · 1985")
	mem2 = MemoryGuitar.new()
	mem2.main = self
	mem2.sfx = sfx
	mem2.dlg = dlg
	mem2.paper = paper
	mem2.touch = touch
	mem2.hud_root = hud_root
	mem2.use_touch = use_touch
	vp.add_child(mem2)
	mem2.cam.make_current()
	_apply_palette(PAL_GUITAR)
	touch.visible = use_touch
	await dive_in()
	mem2.begin()
	var res: Dictionary = await mem2.finished
	touch.visible = false
	touch.release_all()
	set_pulse(0.0)
	await dive_out()
	mem2.queue_free()
	mem2 = null
	vp.add_child(shop)
	shop.cam.make_current()
	_apply_palette(PAL_SHOP)
	sfx.loop("drone_shop", -16.0, 1.5)
	var old_tape := shop.item.get_node_or_null("Tape") if shop.item else null
	if old_tape:
		old_tape.free()
	if result.get("unjammed", false):
		sfx.box_start()
	if res.get("recorded", false) and shop.item:
		# what was changed there is here now: a cassette tucked under the strings
		var tape := Gfx.box(shop.item, Vector3(0.1, 0.064, 0.012), Vector3(0.0, 0.0, 0.04), Color(0.86, 0.84, 0.78))
		tape.name = "Tape"
		Gfx.label(tape, "НІКО,\nВЕРТАЙСЯ", Vector3(0, 0.0, 0.007), 0.0004, Color(0.15, 0.1, 0.08), 32)
	await dive_in()
	return res


## The guitar goes up on the wall by the left shelves, neck up.
func shelve_guitar() -> void:
	var g: Node3D = shop.item
	if g == null:
		return
	var to := Transform3D(Basis(Vector3.UP, PI / 2).scaled(Vector3.ONE * GUITAR_SCALE), Vector3(-2.85, 1.45, -3.5))
	var tw := create_tween()
	tw.tween_property(g, "transform", to, 1.2).set_trans(Tween.TRANS_SINE)
	await tw.finished
	shelf["guitar"] = g
	shop.item = null


func return_two() -> void:
	var recorded: bool = result.get("recorded", false)
	if shop.customer == null:
		var n := make_nika()
		shop.add_child(n)
		n.position = Vector3(0, 0, -0.95)
		n.rotation.y = PI
		shop.customer = n
	if recorded:
		await think(["...Під струнами гітари — касета. Її тут не було.", "На вкладиші мій... ні, його почерк: «НІКО, ВЕРТАЙСЯ». Те, що я змінив там, лишилося тут."])
		await talk("Ніка", "nika", ["Це... це його касета.", "Увімкніть. Будь ласка."], true)
		sfx.play("click", -4.0)
		await wait(0.6)
		sfx.loop("static", -18.0, 0.6)
		sfx.play("riff", -8.0)
		await think(["Із радіоприймача на полиці, без шнура, без батарейок, шипить плівка.", "Хлопчачий голос, хрипкий від хвилювання: «Ніко... Пробач мені. Вертайся додому»."])
		sfx.stop_loop("static", 1.0)
	else:
		await talk("Ніка", "nika", ["Ви так довго тримали її в руках. Ніби слухали щось."], true)
	var c := await dlg.choose(["Ваш брат чекав вас усе життя.", "Скільки ви за неї хочете?"])
	if c == 0:
		await talk("Ніка", "nika", ["...", "Кред?", "Я бачила його вогник у вікні гаража. Щоночі. Але туман не пускав мене назад."])
	else:
		await talk("Ніка", "nika", ["Нічого. Мені не треба грошей. Мені треба, щоб мене хтось почув."])
	if recorded:
		await talk("Ніка", "nika", ["Він сказав «пробач». Він ніколи не казав «пробач».", "Залиште гітару тут. А я... я, здається, нарешті чую дорогу."])
	else:
		await talk("Ніка", "nika", ["Візьміть її. Може, хоч у вас вона колись заграє."])
	await shop.customer_leave()
	await shelve_guitar()
	await think(["На підлозі біля прилавка лишилася калюжа. Вона не висихає.", "Ще одна річ у крамниці. Товар поверненню не підлягає."])
	await roam_until_done(2)
	recorded = result.get("recorded", false)
	var deaths: int = result.get("deaths", 0)
	var stat := "Маска діставала вас %d %s." % [deaths, times_word(deaths)] if deaths > 0 else "Маска жодного разу вас не дістала."
	if recorded:
		shop.set_cam_view("door")
		await wait(0.8)
		await shop.open_door()
		sfx.play("chord", -10.0)
		await think(["Десь у тумані хтось бере акорд. Потім ще один. Раз, два, три, чотири.", "Хтось нарешті почав концерт."])
		await dive_out()
		await end_screen("Касета дограла. Ніка пішла на звук — і цього разу дійшла.", stat, 2)
	else:
		await wait(0.6)
		sfx.play("bell", -4.0)
		shop._swing_bell()
		await think(["Дзвоник над дверима. За склом — тільки туман і далекий гул, як із колонки без сигналу."])
		await dive_out()
		await end_screen("Гітара мовчить. Туман не відпустив її.", stat, 2)


# ----------------------------------------------------------------- the day: walking Сивий Яр

func _walk_from_card() -> void:
	card_btn.visible = false
	card_btn2.visible = false
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw := create_tween()
	tw.tween_property(card, "modulate:a", 0.0, 0.8)
	await tw.finished
	card.visible = false
	await day_in_town(_card_next if _card_next == 2 else 0)


## Walk the town until the taxi or the shop door; then the next night (or the title) begins.
func day_in_town(next := 2) -> void:
	post.set_shader_parameter("darken", 1.0)
	sfx.stop_loop("drone_shop", 1.0)
	sfx.box_stop()
	var how := await town_phase()
	await show_card("НАСТУПНОЇ НОЧІ" if next == 2 else "ЩЕ ОДИН ДЕНЬ МИНУВ", "«Скупка» знову відчиняється о 3:17",
		2.4, "Знахідок: %d з %d" % [town.found.size() if town else load_finds().size(), TownText.ARTIFACTS.size()])
	if how == "test":
		return
	next_night = next
	get_tree().reload_current_scene()


func town_phase() -> String:
	await tween_post("darken", post.get_shader_parameter("darken"), 1.0, 0.4)
	if shop:
		# the shop's own environment would darken the town, and the day ends with a fresh scene anyway
		shop.queue_free()
		shop = null
	town = Town.new()
	town.found = load_finds()
	var prog := load_progress()
	town.night = 2 if prog.get("night2", false) else 1
	vp.add_child(town)
	_apply_palette(PAL_TOWN)
	walk = TownWalk.new()
	walk.main = self
	walk.town = town
	walk.sfx = sfx
	walk.dlg = dlg
	walk.touch = touch
	walk.hud_root = hud_root
	walk.use_touch = use_touch
	walk.night = town.night
	add_child(walk)
	walk.begin()
	await wait(0.2)
	await tween_post("darken", 1.0, 0.0, 1.4)
	walk.busy = false
	var how: String = await walk.finished
	if how != "taxi":
		await tween_post("darken", 0.0, 1.0, 0.9)
	walk.end_walk()
	return how
