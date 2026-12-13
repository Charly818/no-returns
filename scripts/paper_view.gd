class_name PaperView
extends Control
## Full-screen paper: the anonymous letter, or one of Olya's crayon drawings.

signal closed

var kind := ""
var drawing := 0
var lines: Array = []
var _rng := RandomNumberGenerator.new()
var _open_at := 0
var hint: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	hint = Label.new()
	hint.text = "торкніться, щоб закрити"
	hint.add_theme_font_size_override("font_size", 20)
	hint.add_theme_color_override("font_color", Color(0.6, 0.5, 0.45))
	hint.anchor_left = 0.5
	hint.anchor_right = 0.5
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_top = -44
	hint.offset_left = -200
	hint.offset_right = 200
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(hint)


func show_letter(text_lines: Array) -> void:
	kind = "letter"
	lines = text_lines
	await _open()


func show_drawing(id: int) -> void:
	kind = "drawing"
	drawing = id
	await _open()


func _open() -> void:
	visible = true
	_open_at = Time.get_ticks_msec()
	queue_redraw()
	await closed
	visible = false


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and Time.get_ticks_msec() - _open_at > 400:
		closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("interact") or event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_cancel")):
		if Time.get_ticks_msec() - _open_at > 400:
			get_viewport().set_input_as_handled()
			closed.emit()


func _paper_rect() -> Rect2:
	var h := minf(size.y * 0.8, 560.0)
	var w := h * 1.3
	return Rect2((size.x - w) / 2.0, (size.y - h) / 2.0 - 16, w, h)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.78))
	var r := _paper_rect()
	draw_rect(Rect2(r.position + Vector2(10, 12), r.size), Color(0, 0, 0, 0.5))
	draw_rect(r, Color(0.86, 0.81, 0.7))
	_rng.seed = 99 + drawing
	for i in 40:
		var p := r.position + Vector2(_rng.randf() * r.size.x, _rng.randf() * r.size.y)
		draw_circle(p, _rng.randf_range(4, 22), Color(0.55, 0.45, 0.3, 0.06))
	if kind == "letter":
		_letter(r)
	else:
		_kid(r)


func _letter(r: Rect2) -> void:
	var font := ThemeDB.fallback_font
	for i in 9:
		var y := r.position.y + 70 + i * 50
		draw_line(Vector2(r.position.x + 40, y), Vector2(r.end.x - 40, y), Color(0.45, 0.55, 0.65, 0.35), 2)
	var y0 := r.position.y + 62
	for i in lines.size():
		var fs := 34 if i < lines.size() - 1 else 56
		var col := Color(0.12, 0.1, 0.18) if i < lines.size() - 1 else Color(0.45, 0.05, 0.04)
		var y := y0 + i * 50 if i < lines.size() - 1 else r.end.y - 110
		draw_string(font, Vector2(r.position.x + 50, y), str(lines[i]), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 100, fs, col)


## Wobbly crayon stroke through points, in design coordinates 0..100 inside the paper.
func _crayon(r: Rect2, pts: Array, col: Color, w := 5.0) -> void:
	var out := PackedVector2Array()
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		for k in 6:
			var t := k / 6.0
			var p := a.lerp(b, t) + Vector2(_rng.randf_range(-0.5, 0.5), _rng.randf_range(-0.5, 0.5))
			out.append(r.position + Vector2(p.x / 100.0 * r.size.x, p.y / 100.0 * r.size.y))
	var last: Vector2 = pts[pts.size() - 1]
	out.append(r.position + Vector2(last.x / 100.0 * r.size.x, last.y / 100.0 * r.size.y))
	draw_polyline(out, col, w)
	draw_polyline(out, Color(col, 0.4), w * 2.0)


func _circle(r: Rect2, c: Vector2, rad: float, col: Color, w := 5.0) -> void:
	var pts := []
	for i in 15:
		var a := TAU * i / 14.0
		pts.append(c + Vector2(cos(a) * rad, sin(a) * rad * 1.3))
	_crayon(r, pts, col, w)


func _stick(r: Rect2, x: float, base: float, h: float, col: Color, dress := false) -> void:
	_circle(r, Vector2(x, base - h), h * 0.18, col)
	_crayon(r, [Vector2(x, base - h * 0.78), Vector2(x, base - h * 0.3)], col)
	if dress:
		_crayon(r, [Vector2(x, base - h * 0.75), Vector2(x - h * 0.2, base - h * 0.3), Vector2(x + h * 0.2, base - h * 0.3), Vector2(x, base - h * 0.75)], col)
	_crayon(r, [Vector2(x - h * 0.15, base), Vector2(x, base - h * 0.3), Vector2(x + h * 0.15, base)], col)
	_crayon(r, [Vector2(x - h * 0.22, base - h * 0.45), Vector2(x, base - h * 0.65), Vector2(x + h * 0.22, base - h * 0.45)], col)


func _kid(r: Rect2) -> void:
	var red := Color(0.7, 0.1, 0.08)
	var blk := Color(0.1, 0.08, 0.1)
	var blu := Color(0.2, 0.25, 0.5)
	var yel := Color(0.85, 0.65, 0.1)
	var grey := Color(0.45, 0.45, 0.48)
	match drawing:
		1:
			_circle(r, Vector2(85, 16), 6, yel)
			for i in 8:
				var a := TAU * i / 8.0
				_crayon(r, [Vector2(85, 16) + Vector2(cos(a), sin(a) * 1.3) * 9, Vector2(85, 16) + Vector2(cos(a), sin(a) * 1.3) * 13], yel, 4)
			_stick(r, 30, 85, 46, blk)
			_stick(r, 52, 85, 40, red, true)
			_stick(r, 70, 85, 24, blu, true)
			_crayon(r, [Vector2(5, 86), Vector2(95, 86)], Color(0.3, 0.5, 0.2))
		2:
			_crayon(r, [Vector2(30, 60), Vector2(70, 60), Vector2(70, 82), Vector2(30, 82), Vector2(30, 60)], Color(0.45, 0.2, 0.1), 6)
			_crayon(r, [Vector2(30, 60), Vector2(38, 44), Vector2(78, 44), Vector2(70, 60)], Color(0.45, 0.2, 0.1), 6)
			for n in [Vector2(40, 34), Vector2(54, 22), Vector2(70, 30), Vector2(82, 14)]:
				_circle(r, n, 3, blk)
				_crayon(r, [n + Vector2(3, 0), n + Vector2(3, -12), n + Vector2(8, -9)], blk, 4)
			_crayon(r, [Vector2(75, 72), Vector2(86, 72)], yel, 5)
		3:
			for i in 7:
				var y := 20.0 + i * 11.0
				_crayon(r, [Vector2(4, y), Vector2(30, y - 3), Vector2(60, y + 2), Vector2(96, y - 2)], grey, 4)
			_crayon(r, [Vector2(28, 88), Vector2(28, 48), Vector2(50, 28), Vector2(72, 48), Vector2(72, 88), Vector2(28, 88)], blk, 6)
			_crayon(r, [Vector2(44, 56), Vector2(56, 56), Vector2(56, 70), Vector2(44, 70), Vector2(44, 56)], yel, 5)
			_circle(r, Vector2(50, 61), 2.2, blk, 4)
		4:
			_crayon(r, [Vector2(12, 86), Vector2(12, 70), Vector2(40, 70), Vector2(40, 86)], blu, 6)
			_crayon(r, [Vector2(12, 70), Vector2(12, 62), Vector2(18, 62)], blu, 6)
			_stick(r, 64, 90, 78, blk, true)
			_crayon(r, [Vector2(72, 30), Vector2(84, 30)], blk, 6)
			_circle(r, Vector2(88, 24), 4, blk)
			_circle(r, Vector2(88, 36), 4, blk)
			_circle(r, Vector2(61, 14), 1.4, red, 5)
			_circle(r, Vector2(67, 14), 1.4, red, 5)
	var font := ThemeDB.fallback_font
	var labels := {1: ["1", "ЛЯ"], 2: ["2", "ДО"], 3: ["3", "МІ"], 4: ["4", "РЕ"]}
	if labels.has(drawing):
		var lb: Array = labels[drawing]
		draw_string(font, r.position + Vector2(24, 58), lb[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 52, red)
		draw_string(font, r.end - Vector2(150, 30), lb[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 52, red)
		var nx := r.end.x - 190
		var ny := r.end.y - 52
		draw_circle(Vector2(nx, ny), 11, blk)
		draw_line(Vector2(nx + 10, ny), Vector2(nx + 10, ny - 44), blk, 4)
