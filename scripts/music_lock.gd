class_name MusicLock
extends Control
## Stepan's musical lock on the nursery door: seven keys, a four-note code.

signal finished(ok: bool)

const NAMES := ["ДО", "РЕ", "МІ", "ФА", "СОЛЬ", "ЛЯ", "СІ"]
const SEMIS := [3, 5, 7, 8, 10, 12, 14]
const CODE := [5, 0, 2, 1]

var sfx: Sfx
var entered: Array = []
var slots: Array[Label] = []
var keys: Array[Button] = []
var locked := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	box.add_theme_constant_override("separation", 22)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(box)
	var title := Label.new()
	title.text = "МУЗИЧНИЙ ЗАМОК"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color(0.86, 0.27, 0.22))
	box.add_child(title)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	box.add_child(row)
	for i in 4:
		var l := Label.new()
		l.custom_minimum_size = Vector2(110, 64)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", 28)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.06, 0.03, 0.03)
		sb.border_color = Color(0.45, 0.1, 0.08)
		sb.set_border_width_all(2)
		l.add_theme_stylebox_override("normal", sb)
		row.add_child(l)
		slots.append(l)
	var krow := HBoxContainer.new()
	krow.alignment = BoxContainer.ALIGNMENT_CENTER
	krow.add_theme_constant_override("separation", 8)
	box.add_child(krow)
	for i in 7:
		var b := Button.new()
		b.text = NAMES[i]
		b.custom_minimum_size = Vector2(104, 190)
		b.add_theme_font_size_override("font_size", 24)
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_BOTTOM
		var n := StyleBoxFlat.new()
		n.bg_color = Color(0.78, 0.72, 0.62)
		n.border_color = Color(0.2, 0.1, 0.08)
		n.set_border_width_all(3)
		n.content_margin_top = 120
		var h := n.duplicate()
		h.bg_color = Color(0.95, 0.88, 0.76)
		var p := n.duplicate()
		p.bg_color = Color(0.6, 0.16, 0.12)
		b.add_theme_stylebox_override("normal", n)
		b.add_theme_stylebox_override("hover", h)
		b.add_theme_stylebox_override("focus", h)
		b.add_theme_stylebox_override("pressed", p)
		b.add_theme_color_override("font_color", Color(0.12, 0.06, 0.05))
		b.add_theme_color_override("font_hover_color", Color(0.12, 0.06, 0.05))
		b.add_theme_color_override("font_focus_color", Color(0.12, 0.06, 0.05))
		b.add_theme_color_override("font_pressed_color", Color(0.95, 0.9, 0.85))
		b.pressed.connect(func(): _key(i))
		krow.add_child(b)
		keys.append(b)
	var back := Button.new()
	back.text = "  Відійти  "
	back.add_theme_font_size_override("font_size", 24)
	back.custom_minimum_size = Vector2(0, 58)
	DialogueUI._style_button(back)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(func(): finished.emit(false))
	box.add_child(back)


func open() -> bool:
	entered.clear()
	locked = false
	_refresh()
	visible = true
	keys[0].grab_focus.call_deferred()
	var ok: bool = await finished
	visible = false
	return ok


func _refresh(bad := false) -> void:
	for i in 4:
		slots[i].text = NAMES[entered[i]] if i < entered.size() else "·"
		slots[i].add_theme_color_override("font_color", Color(1, 0.3, 0.25) if bad else Color(0.92, 0.86, 0.78))


func _key(i: int) -> void:
	if locked:
		return
	sfx.note(SEMIS[i], -2.0)
	entered.append(i)
	_refresh()
	if entered.size() < 4:
		return
	locked = true
	await get_tree().create_timer(0.5).timeout
	if entered == CODE:
		sfx.play("unlock", 0.0)
		await get_tree().create_timer(0.6).timeout
		finished.emit(true)
	else:
		sfx.play("buzz", -4.0)
		_refresh(true)
		await get_tree().create_timer(0.8).timeout
		entered.clear()
		_refresh()
		locked = false


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		finished.emit(false)
