class_name TouchControls
extends Control
## On-screen stick and buttons for phones. Multi-touch: move with the left thumb, act with the right.

const R := 100.0

var stick_idx := -1
var stick_origin := Vector2.ZERO
var stick_vec := Vector2.ZERO
var buttons: Array = []
## Right-thumb drag turns the view (shop walk). Read and reset look_delta each frame.
var look_enabled := false
var look_idx := -1
var look_delta := Vector2.ZERO
var show_wind := true
var town_mode := false
## Screen edges to keep clear (notch, rounded corners, home indicator), in canvas units.
var insets := {"left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0}
var font_size := 26


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(update_safe_area)
	update_safe_area.call_deferred()
	buttons = [
		{"action": "interact", "label": "ДІЯ", "r": 74.0, "off": Vector2(-140, -150), "idx": -1},
		{"action": "wind", "label": "ЗАВЕСТИ", "r": 66.0, "off": Vector2(-320, -100), "idx": -1, "fs": 21},
		{"action": "taxi", "label": "ТАКСІ", "r": 54.0, "off": Vector2(-90, 100), "idx": -1, "fs": 20, "top": true, "town": true},
		{"action": "finds", "label": "ЗНАХІДКИ", "r": 64.0, "off": Vector2(-240, 100), "idx": -1, "fs": 16, "top": true, "town": true},
		{"action": "map", "label": "МАПА", "r": 54.0, "off": Vector2(-390, 100), "idx": -1, "fs": 20, "top": true, "town": true},
	]


## Read the OS safe area (phones only; on desktop it is the work area minus the taskbar).
func update_safe_area() -> void:
	if not (OS.has_feature("android") or OS.has_feature("ios")):
		return
	var win := Vector2(DisplayServer.window_get_size())
	var safe := Rect2(DisplayServer.get_display_safe_area())
	if win.x <= 0.0 or win.y <= 0.0 or safe.size.x <= 0.0:
		return
	set_insets(safe.position.x, safe.position.y, win.x - safe.end.x, win.y - safe.end.y, size / win)


## Insets in window pixels; k converts pixels to canvas units.
func set_insets(l: float, t: float, r: float, b: float, k := Vector2.ONE) -> void:
	insets = {"left": maxf(0.0, l * k.x), "top": maxf(0.0, t * k.y), "right": maxf(0.0, r * k.x), "bottom": maxf(0.0, b * k.y)}
	queue_redraw()


func _center(b: Dictionary) -> Vector2:
	if b.get("top", false):
		return Vector2(size.x - insets.right, insets.top) + b.off
	return Vector2(size.x - insets.right, size.y - insets.bottom) + b.off


func _stick_home() -> Vector2:
	return Vector2(190 + insets.left, size.y - 170 - insets.bottom)


func _notification(what: int) -> void:
	# a call, the notification shade or app switch must not leave a button held down
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		release_all()


func _shown(b: Dictionary) -> bool:
	if b.get("town", false):
		return town_mode
	return show_wind or b.action != "wind"


## The town walk adds a taxi button and the list of finds.
func set_town_buttons(on: bool) -> void:
	town_mode = on
	queue_redraw()


## The hold button means "wind the box" in one memory and "walk quietly" in another.
func set_wind_label(text: String) -> void:
	for b in buttons:
		if b.action == "wind":
			b.label = text
	queue_redraw()


func release_all() -> void:
	look_idx = -1
	look_delta = Vector2.ZERO
	stick_idx = -1
	stick_vec = Vector2.ZERO
	for b in buttons:
		if b.idx != -1:
			b.idx = -1
			Input.action_release(b.action)
	queue_redraw()


func _input(e: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			for b in buttons:
				if _shown(b) and b.idx == -1 and e.position.distance_to(_center(b)) < b.r * 1.25:
					b.idx = e.index
					Input.action_press(b.action)
					queue_redraw()
					return
			if stick_idx == -1 and e.position.x < size.x * 0.45:
				stick_idx = e.index
				stick_origin = e.position
				stick_vec = Vector2.ZERO
				queue_redraw()
			elif look_enabled and look_idx == -1:
				look_idx = e.index
		else:
			if e.index == look_idx:
				look_idx = -1
			if e.index == stick_idx:
				stick_idx = -1
				stick_vec = Vector2.ZERO
			for b in buttons:
				if b.idx == e.index:
					b.idx = -1
					Input.action_release(b.action)
			queue_redraw()
	elif e is InputEventScreenDrag and e.index == look_idx:
		look_delta += e.relative
	elif e is InputEventScreenDrag and e.index == stick_idx:
		var d: Vector2 = e.position - stick_origin
		if d.length() > R:
			d = d.normalized() * R
		stick_vec = d / R
		queue_redraw()


func _draw() -> void:
	var o := stick_origin if stick_idx != -1 else _stick_home()
	draw_circle(o, R, Color(0.1, 0.02, 0.02, 0.35))
	draw_arc(o, R, 0, TAU, 40, Color(0.8, 0.25, 0.2, 0.6), 3.0)
	draw_circle(o + stick_vec * R, 38, Color(0.85, 0.3, 0.24, 0.7))
	var font := ThemeDB.fallback_font
	for b in buttons:
		if not _shown(b):
			continue
		var c := _center(b)
		var on: bool = b.idx != -1
		draw_circle(c, b.r, Color(0.55, 0.1, 0.08, 0.75) if on else Color(0.1, 0.02, 0.02, 0.45))
		draw_arc(c, b.r, 0, TAU, 40, Color(0.85, 0.3, 0.24, 0.85), 3.0)
		var fs: int = b.get("fs", font_size)
		var w := font.get_string_size(b.label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(font, c + Vector2(-w / 2.0, 8), b.label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.95, 0.88, 0.82))
