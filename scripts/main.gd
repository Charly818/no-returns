extends Node
## Entry point. Renders 3D into a low-res viewport, pushes it through the CRT shader,
## layers the UI on top and runs the story of Night One.

signal tapped

const LOW_H := 225
const PAL_SHOP := [Color(0.02, 0.012, 0.01), Color(0.22, 0.12, 0.07), Color(0.74, 0.53, 0.3), Color(0.99, 0.92, 0.76), 0.3, 1.3]
const PAL_MEM := [Color(0.02, 0.0, 0.0), Color(0.32, 0.04, 0.04), Color(0.86, 0.22, 0.16), Color(1.0, 0.86, 0.76), 0.06, 1.6]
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
var roam: ShopRoam
var use_touch := false
var args := {}
var result := {}
var _await_tap := false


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
	card_btn.pressed.connect(func(): get_tree().reload_current_scene())
	box.add_child(card_btn)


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
	await title_screen()
	await show_card("НІЧ ПЕРША", "Мрякове. 3:17")
	await night_one()


func title_screen() -> void:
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


func night_one() -> void:
	await think(["Годинник знову показує 3:17.", "Він завжди показує 3:17. Скільки я себе тут пам'ятаю."])
	await wait(1.0)
	# -- the postman
	var postman := Gfx.person({"height": 1.84, "coat": Color(0.2, 0.22, 0.26), "head": "cap", "bag": true, "skin": Color(0.7, 0.6, 0.52), "hair": Color(0.25, 0.2, 0.15)})
	await shop.customer_enter(postman)
	await talk("Листоноша", "postman", ["Доброї ночі. Вам лист.", "Без зворотної адреси. Я такі не беру, але цей... сам ліг мені в сумку."], true)
	var c := await dlg.choose(["Хто його надіслав?", "Дякую."])
	if c == 0:
		await talk("Листоноша", "postman", ["У Мряковому не питають, хто надіслав.", "Питають, кому."])
	else:
		await talk("Листоноша", "postman", ["Не дякуйте. Таку пошту краще не отримувати."])
	sfx.play("paper", -2.0)
	await paper.show_letter(["Власнику крамниці.", "Мрякове, вул. Туманна, 3.", "", "", "Не купуй скриньку."])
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
	await think(["Коли я торкаюся старих речей, я бачу, звідки вони прийшли.", "Ніхто в Мряковому про це не знає. Навіть вона."])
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
	if res.get("unjammed", false):
		if shop.item:
			shop.item.queue_free()
		var nb := Shop.make_music_box(false)
		shop.add_child(nb)
		nb.position = Vector3(0, 1.14, -0.12)
		shop.item = nb
	if shop.item:
		shop.item.rotation = Vector3.ZERO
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
	await think(["Ще одна річ на полиці.", "Товар поверненню не підлягає."])
	var how := await roam_phase()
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
		await end_screen("Скринька заграла знову. Хтось прийшов на звук.", stat)
	else:
		await wait(0.6)
		sfx.play("bell", -4.0)
		shop._swing_bell()
		if how == "door":
			await think(["Я вже взявся за ключ, коли над дверима дзенькнув дзвоник.", "Але за склом тільки туман."])
		else:
			await think(["Дзвоник над дверима. Але за склом тільки туман."])
		await dive_out()
		await end_screen("Скринька мовчить. Ніхто не прийшов.", stat)


## Free walk around the shop before dawn. Returns "door" (closed early) or "time".
func roam_phase() -> String:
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
	add_child(roam)
	roam.begin()
	inspect.shop = shop
	await tween_post("darken", 1.0, 0.0, 0.8)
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


func end_screen(sub: String, stat: String) -> void:
	sfx.stop_loop("drone_shop", 1.0)
	card.visible = true
	card.modulate.a = 0.0
	card_title.text = "НІЧ ПЕРША ЗАВЕРШЕНО"
	card_sub.text = sub
	card_extra.text = stat + "\n\nЦе прототип. Далі буде."
	card_btn.visible = true
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var tw := create_tween()
	tw.tween_property(card, "modulate:a", 1.0, 1.2)
	await tw.finished
	card_btn.grab_focus()
