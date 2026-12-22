class_name Portrait
extends Control
## Procedural character portraits, drawn with polygons on a 240x280 design grid
## and pushed through a dithered palette shader.

var face := ""
var _t := 0.0
var _blink := 0.0
var _next_blink := 2.5


func _ready() -> void:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/portrait.gdshader")
	material = m
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true


func set_face(f: String) -> void:
	face = f
	queue_redraw()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	_next_blink -= delta
	if _next_blink <= 0.0:
		_blink = 0.14
		_next_blink = randf_range(2.0, 5.0)
	_blink = maxf(0.0, _blink - delta)
	queue_redraw()


func _ell(c: Vector2, rx: float, ry: float, col: Color, n := 22) -> void:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, col)


func _poly(pts: Array, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array(pts), col)


func _line(pts: Array, col: Color, w := 2.0) -> void:
	draw_polyline(PackedVector2Array(pts), col, w)


func _draw() -> void:
	var k := size.x / 196.0
	draw_set_transform(Vector2(-22, -26) * k, 0.0, Vector2(k, k))
	draw_rect(Rect2(0, 0, 240, 300), Color(0.05, 0.03, 0.03))
	for i in 7:
		_ell(Vector2(120, 120), 150.0 - i * 18.0, 150.0 - i * 18.0, Color(0.09 + i * 0.022, 0.05, 0.045, 0.5))
	var by := sin(_t * 1.6) * 1.5
	match face:
		"widow":
			_widow(by)
		"postman":
			_postman(by)
		"girl":
			_girl(by)
		"stepan":
			_stepan(by)
		"nika":
			_nika(by)
		"denys":
			_denys(by)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(size.x / 240.0, size.y / 280.0))
	draw_rect(Rect2(2, 2, 236, 276), Color(0.55, 0.12, 0.1), false, 3.0)


func _eyes(y: float, gap: float, rx: float, ry: float, skin: Color, dark := Color(0.08, 0.04, 0.04), shine := true) -> void:
	for side in [-1.0, 1.0]:
		var c := Vector2(120 + side * gap, y)
		_ell(c + Vector2(0, 5), rx + 3, ry + 4, skin.darkened(0.3))
		if _blink > 0.0:
			_ell(c, rx, ry, skin.darkened(0.12))
			_line([c + Vector2(-rx, 0), c + Vector2(rx, 1)], dark, 2.0)
		else:
			_ell(c, rx, ry, Color(0.82, 0.78, 0.72))
			_ell(c, ry * 0.95, ry * 0.95, dark)
			if shine:
				_ell(c + Vector2(-1.5, -1.5), 1.4, 1.4, Color(1, 1, 1))
			_line([c + Vector2(-rx - 1, -1), c + Vector2(0, -ry - 1.5), c + Vector2(rx + 1, -1)], dark, 2.0)


func _widow(by: float) -> void:
	var skin := Color(0.78, 0.68, 0.6)
	var scarf := Color(0.16, 0.08, 0.08)
	_poly([Vector2(10, 280), Vector2(32, 222), Vector2(88, 196 + by), Vector2(152, 196 + by), Vector2(208, 222), Vector2(230, 280)], Color(0.11, 0.09, 0.09))
	_poly([Vector2(100, 160 + by), Vector2(140, 160 + by), Vector2(142, 205 + by), Vector2(98, 205 + by)], skin.darkened(0.35))
	_ell(Vector2(120, 118 + by), 64, 80, scarf)
	_poly([Vector2(70, 150 + by), Vector2(120, 215 + by), Vector2(170, 150 + by), Vector2(176, 186 + by), Vector2(120, 232 + by), Vector2(64, 186 + by)], scarf)
	for p in [Vector2(80, 70), Vector2(150, 64), Vector2(170, 120), Vector2(66, 128), Vector2(120, 48), Vector2(96, 214), Vector2(150, 206)]:
		_ell(p + Vector2(0, by), 4, 4, Color(0.42, 0.12, 0.1))
	_ell(Vector2(120, 128 + by), 44, 56, skin)
	_ell(Vector2(104, 160 + by), 14, 10, skin.darkened(0.08))
	_ell(Vector2(136, 160 + by), 14, 10, skin.darkened(0.08))
	_poly([Vector2(68, 104 + by), Vector2(90, 76 + by), Vector2(120, 70 + by), Vector2(150, 76 + by), Vector2(172, 104 + by), Vector2(152, 94 + by), Vector2(120, 88 + by), Vector2(88, 94 + by)], scarf)
	var ink := Color(0.2, 0.1, 0.09)
	_line([Vector2(92, 110 + by), Vector2(112, 113 + by)], ink, 2.5)
	_line([Vector2(128, 113 + by), Vector2(148, 110 + by)], ink, 2.5)
	_eyes(124 + by, 18, 9, 4, skin)
	_line([Vector2(118, 128 + by), Vector2(114, 152 + by), Vector2(122, 155 + by)], skin.darkened(0.4), 2.0)
	_line([Vector2(106, 172 + by), Vector2(120, 170 + by), Vector2(134, 173 + by)], Color(0.35, 0.12, 0.1), 2.5)
	for l in [[Vector2(100, 98), Vector2(140, 98)], [Vector2(104, 104), Vector2(136, 104)], [Vector2(102, 148), Vector2(98, 170)], [Vector2(138, 148), Vector2(142, 170)], [Vector2(96, 132), Vector2(92, 128)], [Vector2(144, 132), Vector2(148, 128)]]:
		_line([l[0] + Vector2(0, by), l[1] + Vector2(0, by)], skin.darkened(0.25), 1.5)
	_ell(Vector2(120, 196 + by), 9, 7, scarf.lightened(0.1))


func _postman(by: float) -> void:
	var skin := Color(0.72, 0.6, 0.52)
	var cap := Color(0.13, 0.14, 0.17)
	_poly([Vector2(0, 280), Vector2(24, 216), Vector2(84, 192 + by), Vector2(156, 192 + by), Vector2(216, 216), Vector2(240, 280)], Color(0.16, 0.17, 0.19))
	_poly([Vector2(60, 280), Vector2(150, 196 + by), Vector2(168, 202 + by), Vector2(84, 280)], Color(0.24, 0.15, 0.09))
	_poly([Vector2(96, 160 + by), Vector2(144, 160 + by), Vector2(148, 200 + by), Vector2(92, 200 + by)], skin.darkened(0.35))
	_poly([Vector2(84, 196 + by), Vector2(120, 214 + by), Vector2(156, 196 + by), Vector2(150, 188 + by), Vector2(120, 202 + by), Vector2(90, 188 + by)], Color(0.22, 0.23, 0.26))
	_ell(Vector2(120, 128 + by), 50, 58, skin)
	_ell(Vector2(70, 132 + by), 8, 14, skin.darkened(0.1))
	_ell(Vector2(170, 132 + by), 8, 14, skin.darkened(0.1))
	_poly([Vector2(64, 100 + by), Vector2(176, 100 + by), Vector2(170, 116 + by), Vector2(70, 116 + by)], Color(0.03, 0.02, 0.02, 0.9))
	_poly([Vector2(66, 96 + by), Vector2(72, 56 + by), Vector2(120, 42 + by), Vector2(168, 56 + by), Vector2(174, 96 + by)], cap)
	_poly([Vector2(60, 96 + by), Vector2(180, 96 + by), Vector2(196, 112 + by), Vector2(44, 112 + by)], Color(0.05, 0.05, 0.06))
	_ell(Vector2(120, 70 + by), 9, 7, Color(0.6, 0.5, 0.25))
	_poly([Vector2(70, 112 + by), Vector2(170, 112 + by), Vector2(166, 134 + by), Vector2(74, 134 + by)], skin.darkened(0.55))
	for side in [-1.0, 1.0]:
		_ell(Vector2(120 + side * 20, 126 + by), 2.2, 2.2, Color(0.95, 0.9, 0.8))
	_line([Vector2(118, 132 + by), Vector2(112, 158 + by), Vector2(124, 160 + by)], skin.darkened(0.4), 2.0)
	_poly([Vector2(96, 168 + by), Vector2(120, 162 + by), Vector2(144, 168 + by), Vector2(150, 180 + by), Vector2(132, 174 + by), Vector2(120, 172 + by), Vector2(108, 174 + by), Vector2(90, 180 + by)], Color(0.2, 0.15, 0.12))
	_line([Vector2(110, 182 + by), Vector2(130, 182 + by)], Color(0.3, 0.12, 0.1), 2.0)
	for i in 6:
		var x := 40.0 + i * 34.0
		_line([Vector2(x, 0), Vector2(x - 14, 280)], Color(0.6, 0.62, 0.66, 0.08), 2.0)


func _girl(by: float) -> void:
	var skin := Color(0.9, 0.86, 0.82)
	var hair := Color(0.04, 0.03, 0.03)
	_ell(Vector2(120, 140 + by), 62, 92, hair)
	_poly([Vector2(58, 140 + by), Vector2(182, 140 + by), Vector2(192, 280), Vector2(48, 280)], hair)
	_poly([Vector2(56, 280), Vector2(76, 228), Vector2(100, 214 + by), Vector2(140, 214 + by), Vector2(164, 228), Vector2(184, 280)], Color(0.82, 0.8, 0.76))
	_poly([Vector2(96, 214 + by), Vector2(120, 236 + by), Vector2(144, 214 + by), Vector2(138, 210 + by), Vector2(120, 226 + by), Vector2(102, 210 + by)], Color(0.6, 0.58, 0.56))
	_poly([Vector2(106, 176 + by), Vector2(134, 176 + by), Vector2(136, 214 + by), Vector2(104, 214 + by)], skin.darkened(0.25))
	_ell(Vector2(120, 140 + by), 40, 50, skin)
	_poly([Vector2(76, 128 + by), Vector2(78, 92 + by), Vector2(98, 78 + by), Vector2(142, 78 + by), Vector2(162, 92 + by), Vector2(164, 128 + by), Vector2(150, 118 + by), Vector2(120, 122 + by), Vector2(90, 118 + by)], hair)
	_eyes(140 + by, 16, 10, 6, skin, Color(0.02, 0.01, 0.01), false)
	_line([Vector2(120, 146 + by), Vector2(118, 162 + by)], skin.darkened(0.25), 1.5)
	_line([Vector2(112, 174 + by), Vector2(128, 174 + by)], Color(0.55, 0.15, 0.13), 2.5)
	_ell(Vector2(98, 160 + by), 7, 4, Color(0.75, 0.45, 0.42, 0.35))
	_ell(Vector2(142, 160 + by), 7, 4, Color(0.75, 0.45, 0.42, 0.35))


func _stepan(by: float) -> void:
	var skin := Color(0.74, 0.64, 0.56)
	var hair := Color(0.16, 0.13, 0.11)
	_poly([Vector2(8, 280), Vector2(30, 220), Vector2(86, 196 + by), Vector2(154, 196 + by), Vector2(210, 220), Vector2(232, 280)], Color(0.28, 0.26, 0.24))
	_poly([Vector2(70, 280), Vector2(82, 206 + by), Vector2(158, 206 + by), Vector2(170, 280)], Color(0.36, 0.22, 0.14))
	_poly([Vector2(100, 160 + by), Vector2(140, 160 + by), Vector2(142, 204 + by), Vector2(98, 204 + by)], skin.darkened(0.35))
	_ell(Vector2(120, 124 + by), 46, 62, skin)
	_poly([Vector2(74, 120 + by), Vector2(72, 84 + by), Vector2(90, 62 + by), Vector2(120, 56 + by), Vector2(152, 62 + by), Vector2(168, 84 + by), Vector2(166, 120 + by), Vector2(158, 92 + by), Vector2(140, 80 + by), Vector2(100, 80 + by), Vector2(82, 92 + by)], hair)
	_ell(Vector2(98, 160 + by), 12, 18, skin.darkened(0.12))
	_ell(Vector2(142, 160 + by), 12, 18, skin.darkened(0.12))
	_line([Vector2(92, 106 + by), Vector2(112, 108 + by)], hair, 3.0)
	_line([Vector2(128, 108 + by), Vector2(148, 106 + by)], hair, 3.0)
	_eyes(120 + by, 19, 8, 4, skin)
	for side in [-1.0, 1.0]:
		draw_arc(Vector2(120 + side * 19, 120 + by), 14.0, 0, TAU, 18, Color(0.55, 0.5, 0.42), 2.0)
	_line([Vector2(106, 120 + by), Vector2(134, 120 + by)], Color(0.55, 0.5, 0.42), 2.0)
	_line([Vector2(118, 126 + by), Vector2(114, 152 + by), Vector2(124, 154 + by)], skin.darkened(0.4), 2.0)
	_line([Vector2(106, 170 + by), Vector2(134, 170 + by)], Color(0.3, 0.12, 0.1), 2.5)
	var rng := RandomNumberGenerator.new()
	rng.seed = 17
	for i in 60:
		var a := rng.randf_range(0.15, PI - 0.15)
		var r := rng.randf_range(0.75, 0.98)
		var p := Vector2(120 + cos(a) * 42 * r, 124 + sin(a) * 58 * r + by)
		if p.y > 150 + by:
			draw_rect(Rect2(p, Vector2(1.5, 1.5)), hair)


func _nika(by: float) -> void:
	var skin := Color(0.86, 0.82, 0.78)
	var hair := Color(0.9, 0.83, 0.58)
	# long light hair falling past the shoulders, dark with wet at the ends
	_ell(Vector2(120, 136 + by), 66, 88, hair)
	_poly([Vector2(54, 136 + by), Vector2(186, 136 + by), Vector2(200, 280), Vector2(40, 280)], hair)
	_poly([Vector2(40, 280), Vector2(54, 240), Vector2(70, 280)], hair.darkened(0.35))
	_poly([Vector2(170, 280), Vector2(186, 236), Vector2(200, 280)], hair.darkened(0.35))
	_poly([Vector2(62, 280), Vector2(80, 226), Vector2(102, 210 + by), Vector2(138, 210 + by), Vector2(160, 226), Vector2(178, 280)], Color(0.5, 0.56, 0.5))
	for i in 5:
		_line([Vector2(84 + i * 18, 226 + by), Vector2(80 + i * 20, 280)], Color(0.42, 0.47, 0.42), 2.0)
	_poly([Vector2(104, 172 + by), Vector2(136, 172 + by), Vector2(138, 212 + by), Vector2(102, 212 + by)], skin.darkened(0.25))
	_ell(Vector2(120, 136 + by), 42, 52, skin)
	_poly([Vector2(74, 140 + by), Vector2(76, 98 + by), Vector2(96, 80 + by), Vector2(144, 80 + by), Vector2(164, 98 + by), Vector2(166, 140 + by), Vector2(150, 108 + by), Vector2(128, 100 + by), Vector2(110, 112 + by), Vector2(90, 112 + by)], hair)
	_line([Vector2(96, 120 + by), Vector2(112, 118 + by)], hair.darkened(0.4), 2.0)
	_line([Vector2(128, 118 + by), Vector2(144, 120 + by)], hair.darkened(0.4), 2.0)
	_eyes(132 + by, 17, 9, 5, skin)
	_line([Vector2(120, 138 + by), Vector2(117, 156 + by), Vector2(124, 158 + by)], skin.darkened(0.3), 1.5)
	_line([Vector2(110, 170 + by), Vector2(120, 168 + by), Vector2(130, 170 + by)], Color(0.5, 0.25, 0.25), 2.5)
	# drops running down from the hair
	for d in [Vector2(84, 160), Vector2(158, 150), Vector2(92, 196), Vector2(150, 188)]:
		var y := fmod(d.y + _t * 30.0, 120.0) + 140.0
		_ell(Vector2(d.x, y + by), 1.6, 3.0, Color(0.8, 0.9, 0.95, 0.7))


func _denys(by: float) -> void:
	var skin := Color(0.84, 0.74, 0.66)
	var hair := Color(0.86, 0.78, 0.52)
	# long light hair to the shoulders, parted in the middle
	_ell(Vector2(120, 128 + by), 60, 76, hair)
	_poly([Vector2(62, 128 + by), Vector2(178, 128 + by), Vector2(186, 222 + by), Vector2(54, 222 + by)], hair)
	# a striped shirt, too big, collar open
	_poly([Vector2(8, 280), Vector2(30, 220), Vector2(86, 200 + by), Vector2(154, 200 + by), Vector2(210, 220), Vector2(232, 280)], Color(0.62, 0.3, 0.22))
	for i in 4:
		var y := 224.0 + i * 16.0
		_poly([Vector2(20 - i * 3, y + by), Vector2(220 + i * 3, y + by), Vector2(222 + i * 3, y + 7 + by), Vector2(18 - i * 3, y + 7 + by)], Color(0.86, 0.8, 0.62))
	_poly([Vector2(98, 200 + by), Vector2(120, 236 + by), Vector2(142, 200 + by)], skin.darkened(0.2))
	_poly([Vector2(102, 162 + by), Vector2(138, 162 + by), Vector2(140, 204 + by), Vector2(100, 204 + by)], skin.darkened(0.3))
	_ell(Vector2(120, 128 + by), 40, 54, skin)
	_poly([Vector2(78, 150 + by), Vector2(80, 96 + by), Vector2(100, 74 + by), Vector2(120, 80 + by), Vector2(108, 104 + by), Vector2(92, 150 + by)], hair)
	_poly([Vector2(162, 150 + by), Vector2(160, 96 + by), Vector2(140, 74 + by), Vector2(120, 80 + by), Vector2(132, 104 + by), Vector2(148, 150 + by)], hair)
	_eyes(126 + by, 16, 8, 4, skin)
	_line([Vector2(120, 132 + by), Vector2(117, 152 + by), Vector2(124, 154 + by)], skin.darkened(0.35), 2.0)
	_line([Vector2(108, 170 + by), Vector2(132, 169 + by)], Color(0.4, 0.18, 0.15), 2.5)
	# a few days of stubble
	var rng := RandomNumberGenerator.new()
	rng.seed = 85
	for i in 30:
		var p := Vector2(rng.randf_range(96, 144), rng.randf_range(160, 180) + by)
		draw_rect(Rect2(p, Vector2(1.5, 1.5)), hair.darkened(0.3))
