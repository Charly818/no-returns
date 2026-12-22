class_name ShopRoam
extends Node
## After the last visitor: walk the shop in first person and look at what it holds.

signal finished(reason: String)

const ROAM_TIME := 150.0
const SPEED := 1.6
const EYE := 1.6
const RADIUS := 0.25
const REACH := 1.55
const START := Vector2(0.0, 1.15)
## Solid footprints in the shop, as x0, z0, x1, z1 on the floor.
const SOLIDS := [
	[-1.7, -0.36, 1.7, 0.46],      # counter
	[-3.6, -5.9, -3.0, -1.3],      # left shelves
	[3.0, -5.9, 3.6, -1.3],        # right shelves
	[2.85, -6.83, 3.45, -6.37],    # grandfather clock
	[-3.55, -6.85, -2.65, -6.55],  # covered mirror
	[2.3, -1.8, 2.7, -1.4],        # dress form
]
const BOUNDS := [-3.5, -7.15, 3.5, 1.85]

var main
var shop: Shop
var sfx: Sfx
var dlg: DialogueUI
var paper: PaperView
var inspect: InspectUI
var touch: TouchControls
var hud_root: Control
var use_touch := false
var unjammed := false

var pos := START
var yaw := 0.0
var pitch := -0.08
var busy := true
var done := false
var elapsed := 0.0
var spots: Array = []
var current = null
var seen := {}
var hud: Hud
var lantern: OmniLight3D
var _bob := 0.0
var _last_step := 0
var _dragging := false
var _radio_on := false
var _events := {}
## Things brought in on earlier nights, by id ("box", "guitar"). Touching one again replays its memory.
var items := {}
var night := 1
var recorded := false


class Hud:
	extends Control
	var roam
	var obj: Label
	var prm: Label
	var keys: Label

	func _init(r) -> void:
		roam = r

	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		obj = _lbl(24, Color(0.92, 0.84, 0.76))
		obj.position = Vector2(40, 26)
		prm = _lbl(28, Color(1, 0.9, 0.82))
		prm.anchor_left = 0.5
		prm.anchor_right = 0.5
		prm.anchor_top = 1.0
		prm.anchor_bottom = 1.0
		prm.offset_left = -420
		prm.offset_right = 420
		prm.offset_top = -120
		prm.offset_bottom = -80
		prm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		keys = _lbl(19, Color(0.6, 0.52, 0.48))
		keys.anchor_top = 1.0
		keys.anchor_bottom = 1.0
		keys.offset_left = 40
		keys.offset_top = -48
		keys.offset_right = 1100
		keys.text = "WASD — хода   ·   миша / ←→ — огляд (клік — захопити, Esc — відпустити)   ·   E — роздивитися"

	func _lbl(fs: int, c: Color) -> Label:
		var l := Label.new()
		l.add_theme_font_size_override("font_size", fs)
		l.add_theme_color_override("font_color", c)
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
		add_child(l)
		return l

	func _process(_d: float) -> void:
		var free: bool = not roam.busy and not roam.done
		obj.visible = free
		obj.text = "— Крамниця до світанку. Оглянуто: %d / %d\n— Двері: зачинити на ніч" % [roam.seen.size(), roam.spots.size()]
		var p := ""
		if free and roam.current:
			p = ("" if roam.use_touch else "E — ") + roam.current.verb + ": " + roam.current.name
		prm.text = p
		keys.visible = free and not roam.use_touch
		queue_redraw()

	func _draw() -> void:
		if roam.busy or roam.done:
			return
		var c := size / 2.0
		draw_circle(c, 3.0 if roam.current == null else 5.0, Color(1, 0.88, 0.8, 0.55 if roam.current == null else 0.9))


func begin() -> void:
	shop.roaming = true
	shop.curios.letter.visible = true
	_build_spots()
	lantern = OmniLight3D.new()
	lantern.light_color = Color(1.0, 0.78, 0.5)
	lantern.light_energy = 0.9
	lantern.omni_range = 3.2
	lantern.position = Vector3(0.15, -0.25, -0.1)
	shop.cam.add_child(lantern)
	hud = Hud.new(self)
	hud_root.add_child(hud)
	touch.look_enabled = true
	touch.show_wind = false
	touch.visible = use_touch
	_apply_cam()


func end_roam() -> void:
	done = true
	if _radio_on:
		sfx.stop_loop("static", 0.3)
	if lantern:
		lantern.queue_free()
	if hud:
		hud.queue_free()
	touch.look_enabled = false
	touch.show_wind = true
	touch.visible = false
	touch.release_all()
	shop.roaming = false
	shop.dim = 1.0
	shop.cam_target = shop.cam_home
	shop.cam.transform = shop.cam_home


func _spot(id: String, name: String, at: Vector3, verb := "Роздивитися") -> Dictionary:
	var s := {"id": id, "name": name, "at": at, "verb": verb}
	spots.append(s)
	return s


func _build_spots() -> void:
	_spot("letter", "Лист без зворотної адреси", Vector3(-0.45, 1.07, 0.25), "Перечитати")
	_spot("ledger", "Книга обліку", Vector3(0.85, 1.08, 0.15), "Відкрити")
	_spot("callbell", "Дзвоник на прилавку", Vector3(1.35, 1.1, 0.2), "Натиснути")
	if items.get("box"):
		_spot("box", "Музична скринька", (items.box as Node3D).global_position)
	if items.get("guitar"):
		_spot("guitar", "Гітара Ніки", (items.guitar as Node3D).global_position)
	_spot("ring", "Обручка", shop.curios.ring.global_position)
	_spot("radio", "Радіоприймач", shop.curios.radio.global_position)
	_spot("camera", "Фотоапарат", shop.curios.camera.global_position)
	_spot("form", "Манекен", Vector3(2.5, 1.3, -1.6))
	_spot("gclock", "Підлоговий годинник", Vector3(3.15, 1.2, -6.6))
	_spot("notice", "Табличка", Vector3(1.9, 1.5, -7.23))
	_spot("mirror", "Завішене дзеркало", Vector3(-3.1, 1.0, -6.7))
	_spot("window", "Вітрина", Vector3(-2.0, 1.6, -7.3))
	_spot("door", "Двері", Vector3(0.0, 1.1, -7.3), "Підійти")


# ----------------------------------------------------------------- movement

const MOUSE_SENS := 0.0035
const DRAG_SENS := 0.006
const TURN_SPEED := 1.9
const PAD_PITCH_SPEED := 1.4
const PITCH_MIN := -0.9
const PITCH_MAX := 0.55


func _unhandled_input(e: InputEvent) -> void:
	if busy or done or use_touch:
		return
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_dragging = e.pressed
		# first click grabs the mouse for free look (Esc lets it go)
		if e.pressed and not captured:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif e is InputEventMouseMotion and (captured or _dragging):
		look(e.relative * (MOUSE_SENS if captured else DRAG_SENS))
	elif e.is_action_pressed("ui_cancel") and captured:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_viewport().set_input_as_handled()


## Turn the view by a screen-space delta in radians (x: yaw, y: pitch).
func look(d: Vector2) -> void:
	yaw = wrapf(yaw - d.x, -PI, PI)
	pitch = clampf(pitch - d.y, PITCH_MIN, PITCH_MAX)


## Movement intent from the current input: x = strafe (right +), y = forward (+).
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
		_release_mouse()
		return
	_update_audio()
	if busy:
		# close-ups, dialogue and papers need the cursor
		_release_mouse()
		return
	elapsed += delta
	step(delta)
	_pick_target()
	_timed_events()
	if current and Input.is_action_just_pressed("interact"):
		_interact(current)
	elif elapsed >= ROAM_TIME:
		_finish("time")


## One frame of first-person movement and turning (split out for tests).
func step(delta: float) -> void:
	var mv := move_input()
	var fwd := mv.y
	var strafe := mv.x
	look(Vector2(Input.get_axis("turn_left", "turn_right") * TURN_SPEED * delta,
		Input.get_axis("look_up", "look_down") * PAD_PITCH_SPEED * delta))
	if touch and touch.look_delta != Vector2.ZERO:
		look(touch.look_delta * DRAG_SENS)
		touch.look_delta = Vector2.ZERO
	var f := Vector2(-sin(yaw), -cos(yaw))
	var r := Vector2(cos(yaw), -sin(yaw))
	var v := f * fwd + r * strafe
	if v.length() > 1.0:
		v = v.normalized()
	pos = _resolve(pos + v * SPEED * delta)
	if v.length() > 0.1:
		_bob += delta * 7.5 * v.length()
		var stp := int(_bob / PI)
		if stp != _last_step:
			_last_step = stp
			if sfx:
				sfx.play("step", -20.0, randf_range(0.85, 1.05))
	_apply_cam()


func _apply_cam() -> void:
	var b := Basis.from_euler(Vector3(pitch, yaw, 0.0))
	shop.cam.global_transform = Transform3D(b, Vector3(pos.x, EYE + sin(_bob) * 0.022, pos.y))


func _resolve(p: Vector2) -> Vector2:
	for s in SOLIDS:
		var x0: float = s[0] - RADIUS
		var z0: float = s[1] - RADIUS
		var x1: float = s[2] + RADIUS
		var z1: float = s[3] + RADIUS
		if p.x > x0 and p.x < x1 and p.y > z0 and p.y < z1:
			var dl := p.x - x0
			var dr := x1 - p.x
			var dt := p.y - z0
			var db := z1 - p.y
			var m := minf(minf(dl, dr), minf(dt, db))
			if m == dl:
				p.x = x0
			elif m == dr:
				p.x = x1
			elif m == dt:
				p.y = z0
			else:
				p.y = z1
	p.x = clampf(p.x, BOUNDS[0] + RADIUS, BOUNDS[2] - RADIUS)
	p.y = clampf(p.y, BOUNDS[1] + RADIUS, BOUNDS[3] - RADIUS)
	return p


func _pick_target() -> void:
	var f := Vector2(-sin(yaw), -cos(yaw))
	var best = null
	var best_score := -1.0
	for s in spots:
		var at: Vector3 = s.at
		var d := Vector2(at.x, at.z) - pos
		var dist := d.length()
		if dist > REACH + 0.35:
			continue
		var facing := f.dot(d / maxf(dist, 0.001))
		if facing < 0.8:
			continue
		var score := facing - dist * 0.15
		if score > best_score:
			best_score = score
			best = s
	current = best


func _update_audio() -> void:
	# the music box is louder the closer you stand; the radio hisses when you pass it
	if unjammed and items.get("box"):
		var bp: Vector3 = (items.box as Node3D).global_position
		var d := Vector2(bp.x, bp.z).distance_to(pos)
		sfx.box_volume = lerpf(-5.0, -19.0, clampf(d / 7.0, 0.0, 1.0))
	var rp: Vector3 = shop.curios.radio.global_position
	var near := Vector2(rp.x, rp.z).distance_to(pos) < 1.8 and not done
	if near != _radio_on:
		_radio_on = near
		if near:
			sfx.loop("static", -24.0, 1.2, 0.8)
		else:
			sfx.stop_loop("static", 1.0)


func _timed_events() -> void:
	if elapsed > 45.0 and not _events.has("blackout"):
		_events["blackout"] = true
		sfx.play("buzz", -10.0, 0.8)
		var tw := create_tween()
		tw.tween_property(shop, "dim", 0.04, 0.15)
		tw.tween_interval(1.3)
		tw.tween_property(shop, "dim", 1.0, 0.4)
	if elapsed > 95.0 and not _events.has("knock"):
		_events["knock"] = true
		for i in 3:
			get_tree().create_timer(i * 0.38).timeout.connect(func(): sfx.play("thud", -5.0, 0.9))


func _finish(reason: String) -> void:
	busy = true
	finished.emit(reason)


# ----------------------------------------------------------------- looking at things

func _think(lines: Array) -> void:
	for l in lines:
		await dlg.say("", str(l))
	dlg.hide_box()


func _interact(s: Dictionary) -> void:
	busy = true
	_dragging = false
	touch.release_all()
	seen[s.id] = true
	match s.id:
		"letter":
			sfx.play("paper", -2.0)
			await paper.show_letter(["Власнику крамниці.", "Сивий Яр, вул. Туманна, 3.", "", "", "Не купуй скриньку."])
			await _think(["Хтось знав про скриньку раніше, ніж Ганна відчинила двері."])
		"ledger":
			sfx.play("paper", -4.0, 0.9)
			if night >= 2:
				await _think(["Книга обліку. Нова сторінка:", "«Гітара саморобна. Ніка. Ціна: 0».", "І знову рядком нижче, тим самим чорнилом: «Обручка». Вона ще чекає."])
			else:
				await _think(["Книга обліку. Остання сторінка:", "«Музична скринька. Ганна. Ціна: 0».", "Почерк мій. Але я цього ще не писав.", "Рядком нижче, тим самим чорнилом: «Обручка»."])
		"callbell":
			sfx.play("bell", -6.0, 1.7)
			if not _events.has("callbell"):
				_events["callbell"] = true
				await _think(["Дзень.", "З підсобки ніхто не вийде. Я тут один. Завжди був один."])
		"box":
			if unjammed:
				await _closeup(items.box, 0.5, ["Вона все ще грає. Фігурка крутиться, ніби когось виглядає.", "Ключ рівний. Наче його ніколи й не гнули."])
			else:
				await _closeup(items.box, 0.5, ["Мовчить. Ключ так і лишився погнутим.", "На дні те саме слово: «ПРОБАЧ». Тепер я знаю, кому він це писав."])
			if await _offer_replay("скриньки"):
				_finish("replay_box")
				return
		"guitar":
			if recorded:
				await _closeup(items.guitar, 0.6, ["Під струнами — касета: «НІКО, ВЕРТАЙСЯ».", "Якщо прислухатися, гітара ледь чутно гуде. Ніби хтось грає на ній дуже далеко."])
			else:
				await _closeup(items.guitar, 0.6, ["П'ять струн. Гриф досі вологий.", "На звороті: «К + Н. Гурт назавжди». Гурт, який так і не зіграв жодного концерту."])
			if await _offer_replay("гітари"):
				_finish("replay_guitar")
				return
		"ring":
			await _closeup(shop.curios.ring, 0.24, ["Обручка в оксамитовій коробочці. Не пам'ятаю, хто її приніс.", "Коробочка зсередини вогка. Від неї пахне річковою водою."])
		"radio":
			await _closeup(shop.curios.radio, 0.75, ["Радіоприймач «Мрія». Шнур обрізаний.", "Але щойно я відвертаюся, він ледь чутно шипить. Ніби шукає хвилю."])
		"camera":
			await _closeup(shop.curios.camera, 0.36, ["Фотоапарат. На лічильнику лишився один кадр.", "Хтось приберіг його на потім. Або для мене."])
		"form":
			await _think(["Манекен. Іноді вранці він стоїть трохи ближче до прилавка.", "Я щоранку ставлю його на місце."])
		"gclock":
			await _think(["Маятник не рухається. А цокання чути.", "Іноді здається, що цокає не годинник, а щось у стіні за ним."])
		"notice":
			await _think(["«Товар поверненню не підлягає». Не пам'ятаю, щоб я її вішав.", "Вона висіла тут, коли я вперше відчинив ці двері. І годинник над нею вже тоді показував 3:17."])
		"window":
			await _think(["Напис «СКУПКА» звідси читається задом наперед.", "За склом туман. Іноді в ньому хтось стоїть. Я не виходжу перевіряти."])
		"mirror":
			await _mirror()
		"door":
			await _think(["Туман за склом не рідшає."])
			var c := await dlg.choose(["Зачинити крамницю на ніч", "Ще трохи походжу"])
			dlg.hide_box()
			if c == 0:
				_finish("door")
				return
	busy = false


## Речі пам'ятають: touch it again and the memory opens again, with one more try.
func _offer_replay(what: String) -> bool:
	await _think(["Пальці знову поколює, як тоді. Спогад %s ще не відпустив мене." % what])
	var c := await dlg.choose(["Торкнутися знову (пережити спогад ще раз)", "Покласти на місце"])
	dlg.hide_box()
	return c == 0


## Bring a copy of the object up to the eyes, let the player turn it, then put it back.
func _closeup(node: Node3D, dist: float, lines: Array) -> void:
	var cam := shop.cam
	var dup := node.duplicate() as Node3D
	shop.add_child(dup)
	dup.global_transform = node.global_transform
	node.visible = false
	var target := Transform3D(cam.global_basis, cam.global_transform * Vector3(0, -0.03, -dist))
	var tw := create_tween()
	tw.tween_property(dup, "global_transform", target, 0.5).set_trans(Tween.TRANS_SINE)
	sfx.play("tick", -8.0, 0.8)
	await tw.finished
	var saved := shop.item
	shop.item = dup
	await _think(lines)
	inspect.done_btn.text = "  Покласти на місце  "
	await inspect.start([])
	inspect.done_btn.text = "  Взяти скриньку в руки  "
	shop.item = saved
	var tw2 := create_tween()
	tw2.tween_property(dup, "global_transform", node.global_transform, 0.45).set_trans(Tween.TRANS_SINE)
	await tw2.finished
	sfx.play("thud", -16.0, 2.2)
	node.visible = true
	dup.queue_free()


func _mirror() -> void:
	await _think(["Дзеркало завішене простирадлом.", "Я його не знімаю. Ніколи."])
	var c := await dlg.choose(["Зазирнути під простирадло", "Не чіпати"])
	dlg.hide_box()
	if c != 0:
		return
	sfx.play("paper", -6.0, 0.7)
	await get_tree().create_timer(0.5).timeout
	sfx.play("stinger", -2.0)
	main.hit_flash()
	shop.dim = 0.15
	await _think(["У дзеркалі, за моєю спиною, хтось стояв."])
	var y0 := yaw
	var tw := create_tween()
	tw.tween_method(_set_yaw, y0, y0 + PI, 0.9).set_trans(Tween.TRANS_SINE)
	await tw.finished
	var tw2 := create_tween()
	tw2.tween_property(shop, "dim", 1.0, 0.8)
	await _think(["...Нікого.", "Я опускаю простирадло назад. Не обертаючись."])


func _set_yaw(v: float) -> void:
	yaw = v
	_apply_cam()


# ----------------------------------------------------------------- autopilot helper

## Stand in front of a spot and face it (used by tools/autotest.gd).
func debug_face(id: String) -> Dictionary:
	for s in spots:
		if s.id == id:
			var at := Vector2(s.at.x, s.at.z)
			var to_center := (Vector2(0, -3.0) - at).normalized()
			pos = _resolve(at + to_center * 1.0)
			var d := at - pos
			yaw = atan2(-d.x, -d.y)
			pitch = -0.25
			_apply_cam()
			return s
	return {}
