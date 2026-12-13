class_name DialogueUI
extends Control
## Bottom dialogue box: portrait, speaker name, typewriter text, choices.

signal advanced
signal chosen(index: int)

enum Mode { HIDDEN, TYPING, WAITING, CHOOSING }

var sfx: Sfx
var mode := Mode.HIDDEN
var panel: Control
var portrait: Portrait
var name_lbl: Label
var text_lbl: Label
var arrow: ColorRect
var choices: VBoxContainer
var _arrow_t := 0.0
var _ignore_until := 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel = Control.new()
	panel.anchor_left = 0.0
	panel.anchor_right = 1.0
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = 36
	panel.offset_right = -36
	panel.offset_top = -262
	panel.offset_bottom = -22
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.015, 0.015, 0.9)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(bg)
	for top in [true, false]:
		var ln := ColorRect.new()
		ln.color = Color(0.62, 0.13, 0.1)
		ln.anchor_right = 1.0
		ln.anchor_top = 0.0 if top else 1.0
		ln.anchor_bottom = ln.anchor_top
		ln.offset_top = -1 if top else -2
		ln.offset_bottom = 1 if top else 0
		ln.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(ln)
	portrait = Portrait.new()
	portrait.position = Vector2(14, 14)
	portrait.size = Vector2(180, 212)
	panel.add_child(portrait)
	name_lbl = Label.new()
	name_lbl.add_theme_font_size_override("font_size", 22)
	name_lbl.add_theme_color_override("font_color", Color(0.86, 0.27, 0.22))
	name_lbl.position = Vector2(216, 14)
	panel.add_child(name_lbl)
	text_lbl = Label.new()
	text_lbl.add_theme_font_size_override("font_size", 30)
	text_lbl.add_theme_constant_override("line_spacing", 6)
	text_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_lbl.anchor_right = 1.0
	text_lbl.anchor_bottom = 1.0
	text_lbl.offset_left = 216
	text_lbl.offset_top = 50
	text_lbl.offset_right = -40
	text_lbl.offset_bottom = -16
	panel.add_child(text_lbl)
	arrow = ColorRect.new()
	arrow.color = Color(0.86, 0.27, 0.22)
	arrow.size = Vector2(14, 14)
	arrow.anchor_left = 1.0
	arrow.anchor_right = 1.0
	arrow.anchor_top = 1.0
	arrow.anchor_bottom = 1.0
	arrow.offset_left = -34
	arrow.offset_right = -20
	arrow.offset_top = -34
	arrow.offset_bottom = -20
	panel.add_child(arrow)
	choices = VBoxContainer.new()
	choices.anchor_left = 1.0
	choices.anchor_right = 1.0
	choices.anchor_top = 1.0
	choices.anchor_bottom = 1.0
	choices.offset_left = -640
	choices.offset_right = -60
	choices.offset_bottom = -286
	choices.grow_vertical = Control.GROW_DIRECTION_BEGIN
	choices.add_theme_constant_override("separation", 10)
	add_child(choices)
	visible = false


func _process(delta: float) -> void:
	if mode == Mode.WAITING:
		_arrow_t += delta
		arrow.visible = fmod(_arrow_t, 0.8) < 0.5
	else:
		arrow.visible = false


## Shows one line. who = "" means the shop owner's own thoughts.
func say(who: String, text: String, face := "") -> void:
	visible = true
	panel.visible = true
	portrait.visible = face != ""
	portrait.set_face(face)
	name_lbl.text = who.to_upper()
	name_lbl.visible = who != ""
	var left := 216 if face != "" else 44
	name_lbl.position.x = left
	text_lbl.offset_left = left
	text_lbl.offset_top = 50 if who != "" else 30
	text_lbl.add_theme_color_override("font_color", Color(0.93, 0.87, 0.79) if who != "" else Color(0.72, 0.66, 0.6))
	text_lbl.text = text
	text_lbl.visible_characters = 0
	mode = Mode.TYPING
	_ignore_until = Time.get_ticks_msec() + 120
	var n := text.length()
	var i := 0
	while i < n and mode == Mode.TYPING:
		i += 1
		text_lbl.visible_characters = i
		if sfx and i % 3 == 0 and text[i - 1] != " ":
			sfx.play("blip", -14.0, randf_range(0.9, 1.1))
		var ch := text[i - 1]
		var wait := 0.022
		if ch in ".!?…":
			wait = 0.16
		elif ch == ",":
			wait = 0.08
		await get_tree().create_timer(wait).timeout
	text_lbl.visible_characters = -1
	mode = Mode.WAITING
	_arrow_t = 0.0
	await advanced
	mode = Mode.HIDDEN


func choose(options: Array) -> int:
	visible = true
	mode = Mode.CHOOSING
	for c in choices.get_children():
		c.queue_free()
	var first: Button = null
	for i in options.size():
		var b := Button.new()
		b.text = "  " + str(options[i])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 64)
		b.add_theme_font_size_override("font_size", 27)
		_style_button(b)
		b.pressed.connect(func(): _pick(i))
		choices.add_child(b)
		if first == null:
			first = b
	first.grab_focus.call_deferred()
	var idx: int = await chosen
	for c in choices.get_children():
		c.queue_free()
	mode = Mode.HIDDEN
	return idx


func _pick(i: int) -> void:
	if sfx:
		sfx.play("tick", -6.0, 0.8)
	chosen.emit(i)


func hide_box() -> void:
	visible = false
	mode = Mode.HIDDEN


static func _style_button(b: Button) -> void:
	var n := StyleBoxFlat.new()
	n.bg_color = Color(0.05, 0.02, 0.02, 0.92)
	n.border_color = Color(0.45, 0.1, 0.08)
	n.set_border_width_all(2)
	n.content_margin_left = 18
	n.content_margin_right = 18
	var h := n.duplicate()
	h.bg_color = Color(0.32, 0.06, 0.05, 0.95)
	h.border_color = Color(0.9, 0.3, 0.24)
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("focus", h)
	b.add_theme_stylebox_override("pressed", h)
	b.add_theme_color_override("font_color", Color(0.9, 0.84, 0.76))
	b.add_theme_color_override("font_hover_color", Color(1, 0.95, 0.9))
	b.add_theme_color_override("font_focus_color", Color(1, 0.95, 0.9))


func _input(event: InputEvent) -> void:
	if mode != Mode.TYPING and mode != Mode.WAITING:
		return
	var hit := false
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		hit = true
	elif event.is_action_pressed("interact") or event.is_action_pressed("ui_accept"):
		hit = true
	if not hit:
		return
	get_viewport().set_input_as_handled()
	if Time.get_ticks_msec() < _ignore_until:
		return
	if mode == Mode.TYPING:
		mode = Mode.WAITING
	elif mode == Mode.WAITING:
		mode = Mode.HIDDEN
		advanced.emit()
