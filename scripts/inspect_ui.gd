class_name InspectUI
extends Control
## Turn the item on the counter and find its details.

signal done

var shop: Shop
var vp: SubViewport
var dlg: DialogueUI
var sfx: Sfx
var spots: Array = []
var counter: Label
var hint: Label
var done_btn: Button
var dragging := false
var busy := false
## World height the item must stay above while turned (the counter top); -INF = held in the air.
var floor_y := -INF
var _rest: Transform3D
var _hull: PackedVector3Array = []


class Marker:
	extends Control
	var found := false
	var t := 0.0
	signal hit

	func _ready() -> void:
		size = Vector2(64, 64)
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _process(delta: float) -> void:
		t += delta
		queue_redraw()

	func _draw() -> void:
		var c := size / 2.0
		if found:
			draw_circle(c, 7, Color(0.55, 0.45, 0.4, 0.8))
			return
		var r := 14.0 + sin(t * 4.0) * 4.0
		draw_arc(c, r, 0, TAU, 24, Color(0.95, 0.3, 0.22), 3.0)
		draw_arc(c, r + 9.0, 0, TAU, 24, Color(0.95, 0.3, 0.22, 0.35), 2.0)
		draw_circle(c, 4, Color(1, 0.9, 0.85))

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			hit.emit()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var title := Label.new()
	title.text = "ОГЛЯД"
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color(0.86, 0.27, 0.22))
	title.position = Vector2(40, 28)
	add_child(title)
	counter = Label.new()
	counter.add_theme_font_size_override("font_size", 24)
	counter.add_theme_color_override("font_color", Color(0.85, 0.78, 0.7))
	counter.position = Vector2(40, 64)
	add_child(counter)
	hint = Label.new()
	hint.text = "Тягніть, щоб обертати. Торкніться червоного кола."
	hint.add_theme_font_size_override("font_size", 22)
	hint.add_theme_color_override("font_color", Color(0.65, 0.58, 0.52))
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.position = Vector2(40, -60)
	hint.offset_top = -60
	add_child(hint)
	done_btn = Button.new()
	done_btn.text = "  Взяти скриньку в руки  "
	done_btn.add_theme_font_size_override("font_size", 27)
	done_btn.custom_minimum_size = Vector2(0, 68)
	DialogueUI._style_button(done_btn)
	done_btn.anchor_left = 1.0
	done_btn.anchor_right = 1.0
	done_btn.anchor_top = 1.0
	done_btn.anchor_bottom = 1.0
	done_btn.offset_left = -460
	done_btn.offset_right = -40
	done_btn.offset_top = -100
	done_btn.offset_bottom = -32
	done_btn.visible = false
	done_btn.pressed.connect(func(): done.emit())
	add_child(done_btn)


## hotspots: [{local: Vector3, normal: Vector3, text: String}]
## rest_on: world height of the surface the item lies on; it is lifted while turned
## so no corner sinks into it, and laid back down when the inspection ends.
func start(hotspots: Array, rest_on := -INF) -> void:
	floor_y = rest_on
	if shop and shop.item:
		_rest = shop.item.global_transform
		_hull = local_hull(shop.item)
	for s in spots:
		s.marker.queue_free()
	spots.clear()
	for h in hotspots:
		var m := Marker.new()
		add_child(m)
		var idx := spots.size()
		m.hit.connect(func(): _reveal(idx))
		spots.append({"local": h.local, "normal": h.normal, "up": h.get("up", Vector3.UP), "text": h.text, "found": false, "marker": m})
	_refresh()
	visible = true
	await done
	visible = false
	if floor_y > -INF and shop and is_instance_valid(shop.item):
		# lay it back down the way it came
		var tw := create_tween()
		tw.tween_property(shop.item, "global_transform", _rest, 0.4).set_trans(Tween.TRANS_SINE)
		await tw.finished
	floor_y = -INF


func _refresh() -> void:
	var n := 0
	for s in spots:
		if s.found:
			n += 1
	counter.text = "Деталі: %d / %d" % [n, spots.size()]
	counter.visible = not spots.is_empty()
	done_btn.visible = n == spots.size()
	if done_btn.visible:
		done_btn.grab_focus.call_deferred()
	hint.visible = not done_btn.visible


func _reveal(i: int) -> void:
	if busy or spots[i].found:
		return
	busy = true
	hint.visible = false  # the dialogue box covers the bottom of the screen
	sfx.play("tick", -4.0, 0.7)
	await _face(spots[i])
	await dlg.say("", spots[i].text)
	dlg.hide_box()
	spots[i].found = true
	spots[i].marker.found = true
	_refresh()
	busy = false


## Turn the item so the detail faces the camera squarely and reads upright
## (otherwise the engraving on the bottom can end up upside down or skewed).
func _face(s: Dictionary) -> void:
	var it := shop.item
	var to_cam := shop.cam.global_position - it.global_position
	var sc := it.global_basis.get_scale()
	var q0 := it.global_basis.get_rotation_quaternion()
	var q1 := facing_basis(s.normal, s.up, to_cam, shop.cam.global_basis.y).get_rotation_quaternion()
	if q0.angle_to(q1) < 0.05:
		return
	var tw := create_tween()
	tw.tween_method(func(t: float) -> void:
		it.global_basis = Basis(q0.slerp(q1, t)) * Basis.from_scale(sc)
		keep_above_floor(), 0.0, 1.0, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tw.finished


## Item rotation that points local `normal` at the camera and local `up` to screen-up.
static func facing_basis(normal: Vector3, up: Vector3, to_cam: Vector3, cam_up: Vector3) -> Basis:
	var n := normal.normalized()
	var u := (up - n * up.dot(n)).normalized()
	var local := Basis(u.cross(n).normalized(), u, n)
	var z := to_cam.normalized()
	var y := (cam_up - z * cam_up.dot(z)).normalized()
	var world := Basis(y.cross(z).normalized(), y, z)
	return world * local.transposed()


func _rot(yaw: float, pitch: float) -> void:
	# turn around the camera's own axes, so dragging feels the same from any viewpoint
	var b := shop.cam.global_basis
	shop.item.global_rotate(b.y.normalized(), yaw)
	shop.item.global_rotate(b.x.normalized(), pitch)
	keep_above_floor()


## Corners of every mesh of the item, in the item's local space.
static func local_hull(item: Node3D) -> PackedVector3Array:
	var pts := PackedVector3Array()
	var inv := item.global_transform.affine_inverse()
	var stack: Array = [item]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if n is MeshInstance3D and (n as MeshInstance3D).mesh:
			var mi := n as MeshInstance3D
			var bb := mi.get_aabb()
			var to_item := inv * mi.global_transform
			for i in 8:
				pts.append(to_item * bb.get_endpoint(i))
	return pts


## Lift the item just enough that its lowest corner stays on top of the surface,
## and let it settle back to its resting height when it is turned upright again.
func keep_above_floor() -> void:
	if floor_y == -INF or shop == null or shop.item == null or _hull.is_empty():
		return
	var it := shop.item
	var low := INF
	for p in _hull:
		low = minf(low, (it.global_basis * p).y)
	var y := maxf(_rest.origin.y, floor_y + 0.004 - low)
	it.global_position = Vector3(it.global_position.x, y, it.global_position.z)


func _process(delta: float) -> void:
	if not visible or shop.item == null:
		return
	if not busy:
		var ax := Input.get_axis("move_left", "move_right")
		var ay := Input.get_axis("move_up", "move_down")
		if ax != 0.0 or ay != 0.0:
			_rot(ax * delta * 2.2, ay * delta * 2.2)
	var cam := shop.cam
	var scale_v := size / Vector2(vp.size)
	var best := -1
	var best_d := 1e9
	for i in spots.size():
		var s: Dictionary = spots[i]
		var wp: Vector3 = shop.item.global_transform * (s.local as Vector3)
		var wn: Vector3 = (shop.item.global_basis * (s.normal as Vector3)).normalized()
		var facing := wn.dot((cam.global_position - wp).normalized())
		var m: Marker = s.marker
		m.visible = facing > 0.4 and not busy and not cam.is_position_behind(wp)
		var sp := cam.unproject_position(wp) * scale_v
		m.position = sp - m.size / 2.0
		if m.visible and not s.found:
			var d := sp.distance_to(size / 2.0)
			if d < best_d:
				best_d = d
				best = i
	if not busy and best >= 0 and Input.is_action_just_pressed("interact"):
		_reveal(best)


func _gui_input(e: InputEvent) -> void:
	if busy:
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		dragging = e.pressed
	elif e is InputEventMouseMotion and dragging:
		_rot(e.relative.x * 0.012, e.relative.y * 0.012)
