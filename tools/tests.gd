extends SceneTree
## Headless checks for controls and the inspect view.
## Run: godot --headless --path . --script res://tools/tests.gd
## Exits with code 1 if anything fails.

var fails := 0
var passed := 0


func check(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		fails += 1
		printerr("FAIL: ", what)


func near(a: Vector3, b: Vector3, eps := 0.001) -> bool:
	return a.distance_to(b) < eps


func key(k: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.pressed = true
	return e


func _init() -> void:
	_setup_input()
	test_input_map()
	test_facing_basis()
	test_times_word()
	await test_first_person()
	await test_touch()
	await test_nursery_window()
	await test_item_stays_on_counter()
	await test_guitar_memory()
	test_progress_save()
	await test_town()
	print("tests: %d passed, %d failed" % [passed, fails])
	quit(1 if fails > 0 else 0)


func _setup_input() -> void:
	var m = load("res://scripts/main.gd").new()
	m._setup_input()
	m.free()


# ------------------------------------------------------------------ input map

func test_input_map() -> void:
	# wind = only R (the hint says "hold R"); other keys must not wind the box
	check(InputMap.event_is_action(key(KEY_R), "wind"), "R winds")
	for k in [KEY_T, KEY_Q, KEY_SHIFT, KEY_E, KEY_SPACE, KEY_A, KEY_W, KEY_1, KEY_ENTER]:
		check(not InputMap.event_is_action(key(k), "wind"), "%s must not wind" % OS.get_keycode_string(k))
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_X
	pad.pressed = true
	check(InputMap.event_is_action(pad, "wind"), "pad X winds")
	# first person: A/D strafe, arrows turn, W/S and up/down walk
	check(InputMap.event_is_action(key(KEY_A), "strafe_left"), "A strafes left")
	check(InputMap.event_is_action(key(KEY_D), "strafe_right"), "D strafes right")
	check(not InputMap.event_is_action(key(KEY_LEFT), "strafe_left"), "left arrow does not strafe")
	check(InputMap.event_is_action(key(KEY_LEFT), "turn_left"), "left arrow turns")
	check(InputMap.event_is_action(key(KEY_RIGHT), "turn_right"), "right arrow turns")
	check(not InputMap.event_is_action(key(KEY_A), "turn_left"), "A does not turn")
	check(InputMap.event_is_action(key(KEY_W), "move_up"), "W walks")
	check(InputMap.event_is_action(key(KEY_UP), "move_up"), "up arrow walks")
	check(InputMap.event_is_action(key(KEY_E), "interact"), "E interacts")
	for a in ["look_up", "look_down", "turn_left", "turn_right"]:
		check(InputMap.has_action(a), "action %s exists" % a)
	# top-down memory movement keeps both WASD and arrows
	check(InputMap.event_is_action(key(KEY_A), "move_left"), "A moves left in memory")
	check(InputMap.event_is_action(key(KEY_LEFT), "move_left"), "left arrow moves left in memory")


# ------------------------------------------------------------------ inspect

func test_facing_basis() -> void:
	var cases := [
		# the engraving on the bottom: normal -Y, text up +Z
		[Vector3(0, -1, 0), Vector3(0, 0, 1), Vector3(0, 0.4, 1), Vector3.UP],
		[Vector3(0, -1, 0), Vector3(0, 0, 1), Vector3(0.3, 0.9, 0.5), Vector3(0.1, 1, -0.2)],
		[Vector3(0, 0, 1), Vector3.UP, Vector3(0, 0.2, 1), Vector3.UP],
		[Vector3(1, 0, 0), Vector3.UP, Vector3(-0.4, 0.5, 1), Vector3(0, 1, 0.1)],
	]
	for c in cases:
		var n: Vector3 = c[0]
		var u: Vector3 = c[1]
		var to_cam: Vector3 = (c[2] as Vector3).normalized()
		var cam_up: Vector3 = c[3]
		var b := InspectUI.facing_basis(n, u, to_cam, cam_up)
		check(near(b * n, to_cam), "detail faces the camera %s" % [c])
		var screen_up := (cam_up - to_cam * cam_up.dot(to_cam)).normalized()
		check(near(b * u, screen_up), "detail reads upright %s" % [c])
		check(absf(b.determinant() - 1.0) < 0.001, "no mirroring %s" % [c])
		check(b.is_conformal(), "pure rotation %s" % [c])
	# the label really faces down: the engraving must sit below the bottom plate
	var box: Node3D = Shop.make_music_box(false)
	var lbl: Label3D = null
	for ch in box.get_children():
		if ch is Label3D and ch.text == "ПРОБАЧ":
			lbl = ch
	check(lbl != null, "engraving exists")
	if lbl:
		check(near(lbl.transform.basis.z, Vector3(0, -1, 0)), "engraving faces down")
		check(near(lbl.transform.basis.y, Vector3(0, 0, 1)), "engraving up is +Z (matches spot 'up')")
		check(lbl.position.y < -0.0785, "engraving clear of the bottom plate (no z-fighting)")
	box.free()


# ------------------------------------------------------------------ first person

func release_all_actions() -> void:
	for a in ["move_up", "move_down", "strafe_left", "strafe_right", "turn_left", "turn_right", "look_up", "look_down"]:
		Input.action_release(a)


func test_first_person() -> void:
	var shop := Shop.new()
	root.add_child(shop)
	await process_frame
	var roam := ShopRoam.new()
	roam.shop = shop
	roam.touch = TouchControls.new()
	var d := 0.25

	# forward: yaw 0 looks along -Z
	roam.pos = Vector2(0, 1.2)
	roam.yaw = 0.0
	Input.action_press("move_up")
	roam.step(d)
	release_all_actions()
	check(roam.pos.y < 1.2 - 0.3 and absf(roam.pos.x) < 0.001, "W walks forward (%s)" % roam.pos)
	check(near(shop.cam.global_position, Vector3(roam.pos.x, shop.cam.global_position.y, roam.pos.y)), "camera follows the player")

	# strafe right: moves +X, does not turn
	roam.pos = Vector2(0, 1.2)
	roam.yaw = 0.0
	Input.action_press("strafe_right")
	roam.step(d)
	release_all_actions()
	check(roam.pos.x > 0.3 and absf(roam.yaw) < 0.0001, "D strafes right without turning (%s, yaw %f)" % [roam.pos, roam.yaw])

	# strafe follows the view: facing +X (yaw -PI/2), strafe right goes +Z
	roam.pos = Vector2(0, 1.2)
	roam.yaw = -PI / 2
	Input.action_press("strafe_right")
	roam.step(0.1)
	release_all_actions()
	check(roam.pos.y > 1.2 + 0.1 and absf(roam.pos.x) < 0.001, "strafe is relative to the view (%s)" % roam.pos)

	# turning with arrows: right arrow turns right (yaw decreases), no movement
	roam.pos = Vector2(0, 1.2)
	roam.yaw = 0.0
	Input.action_press("turn_right")
	roam.step(d)
	release_all_actions()
	check(roam.yaw < -0.3 and roam.pos == Vector2(0, 1.2), "right arrow turns right in place")

	# diagonal is not faster than straight
	roam.pos = Vector2(0, 1.2)
	roam.yaw = 0.0
	Input.action_press("move_up")
	Input.action_press("strafe_right")
	roam.step(0.1)
	release_all_actions()
	check(roam.pos.distance_to(Vector2(0, 1.2)) <= ShopRoam.SPEED * 0.1 + 0.001, "diagonal speed capped")

	# mouse look: right = turn right, down = look down, pitch clamped, yaw wrapped
	roam.yaw = 0.0
	roam.pitch = 0.0
	roam.look(Vector2(0.2, 0.1))
	check(roam.yaw < 0.0 and roam.pitch < 0.0, "mouse right/down turns right/down")
	roam.look(Vector2(0, 50))
	check(is_equal_approx(roam.pitch, ShopRoam.PITCH_MIN), "pitch clamped down")
	roam.look(Vector2(0, -50))
	check(is_equal_approx(roam.pitch, ShopRoam.PITCH_MAX), "pitch clamped up")
	for i in 40:
		roam.look(Vector2(1.0, 0))
	check(absf(roam.yaw) <= PI + 0.0001, "yaw stays wrapped")

	# touch stick: same mapping as keys
	roam.use_touch = true
	roam.touch.stick_vec = Vector2(1, 0)
	check(roam.move_input() == Vector2(1, 0), "touch stick right = strafe right")
	roam.touch.stick_vec = Vector2(0, -1)
	check(roam.move_input() == Vector2(0, 1), "touch stick up = forward")
	roam.touch.stick_vec = Vector2.ZERO
	roam.use_touch = false

	# walls: can't walk into the counter or out of the room
	var p := roam._resolve(Vector2(0.0, 0.0))
	check(p.y >= 0.46 + ShopRoam.RADIUS - 0.001 or p.y <= -0.36 - ShopRoam.RADIUS + 0.001, "pushed out of the counter (%s)" % p)
	p = roam._resolve(Vector2(10, 10))
	check(p.x <= 3.5 and p.y <= 1.85, "kept inside the shop (%s)" % p)

	roam.touch.free()
	roam.free()
	shop.queue_free()
	await process_frame


# ------------------------------------------------------------------ touch

func touch_ev(idx: int, at: Vector2, pressed: bool) -> InputEventScreenTouch:
	var e := InputEventScreenTouch.new()
	e.index = idx
	e.position = at
	e.pressed = pressed
	return e


func test_touch() -> void:
	var t := TouchControls.new()
	root.add_child(t)
	await process_frame
	# phone shapes in canvas units (720 high, stretch "expand"): 16:9, 20:9, 19.5:9
	for sz in [Vector2(1280, 720), Vector2(1600, 720), Vector2(1560, 720)]:
		t.size = sz
		for ins in [[0, 0, 0, 0], [60, 0, 60, 30]]:
			t.set_insets(ins[0], ins[1], ins[2], ins[3])
			var safe := Rect2(ins[0], ins[1], sz.x - ins[0] - ins[2], sz.y - ins[1] - ins[3])
			for b in t.buttons:
				var c: Vector2 = t._center(b)
				var r: float = b.r
				check(safe.encloses(Rect2(c - Vector2(r, r), Vector2(r, r) * 2)), "%s inside safe area %s %s" % [b.label, sz, ins])
			var a: Dictionary = t.buttons[0]
			var w: Dictionary = t.buttons[1]
			check(t._center(a).distance_to(t._center(w)) > (a.r + w.r) * 1.25, "button hit zones don't overlap %s" % [sz])
			var h := t._stick_home()
			check(safe.encloses(Rect2(h - Vector2(t.R, t.R), Vector2(t.R, t.R) * 2)), "stick inside safe area %s %s" % [sz, ins])
			var font := ThemeDB.fallback_font
			for b in t.buttons:
				var lw := font.get_string_size(b.label, HORIZONTAL_ALIGNMENT_LEFT, -1, b.get("fs", t.font_size)).x
				check(lw < b.r * 2 - 30, "label %s fits its button" % b.label)
	t.size = Vector2(1600, 720)
	t.set_insets(0, 0, 0, 0)
	t.show_wind = true

	# press ДІЯ -> interact held; release -> let go
	var act: Dictionary = t.buttons[0]
	t._input(touch_ev(1, t._center(act), true))
	check(Input.is_action_pressed("interact"), "tap ДІЯ presses interact")
	t._input(touch_ev(1, t._center(act), false))
	check(not Input.is_action_pressed("interact"), "lifting finger releases interact")

	# hold ЗАВЕСТИ, then the app loses focus -> nothing stays held
	var wd: Dictionary = t.buttons[1]
	t._input(touch_ev(2, t._center(wd), true))
	check(Input.is_action_pressed("wind"), "ЗАВЕСТИ presses wind")
	t._input(touch_ev(3, Vector2(200, 500), true))
	var drag := InputEventScreenDrag.new()
	drag.index = 3
	drag.position = Vector2(400, 500)
	t._input(drag)
	check(t.stick_vec.x > 0.99, "stick follows the left thumb (%s)" % t.stick_vec)
	check(Input.is_action_pressed("wind"), "wind still held while moving (multi-touch)")
	t._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(not Input.is_action_pressed("wind") and t.stick_vec == Vector2.ZERO, "focus loss releases everything")

	# hidden wind button can't be pressed (shop walk)
	t.show_wind = false
	t._input(touch_ev(4, t._center(wd), true))
	check(not Input.is_action_pressed("wind"), "hidden ЗАВЕСТИ does nothing")
	t.release_all()
	t.queue_free()
	await process_frame


func test_nursery_window() -> void:
	var mb := MemoryBox.new()
	var hud := Control.new()
	root.add_child(hud)
	var sfx := Sfx.new()
	root.add_child(sfx)
	mb.hud_root = hud
	mb.sfx = sfx
	mb.touch = TouchControls.new()
	root.add_child(mb)
	mb.set_process(false)
	mb.set_physics_process(false)
	await physics_frame
	await physics_frame
	var q := PhysicsPointQueryParameters3D.new()
	q.position = Vector3(7.5, 1.0, 0.0)
	q.collision_mask = mb.player.collision_mask
	var hits := mb.get_world_3d().direct_space_state.intersect_point(q)
	check(hits.size() > 0, "nursery window blocks the player")
	# walk the player north into the window: must stop on the room side
	mb.player.global_position = Vector3(7.5, 0, 1.0)
	for i in 60:
		mb.player.velocity = Vector3(0, 0, -3.0)
		mb.player.move_and_slide()
		await physics_frame
	check(mb.player.global_position.z > 0.0, "player can't walk out of the nursery window (z=%.2f)" % mb.player.global_position.z)
	mb.queue_free()
	await process_frame
	hud.queue_free()
	sfx.queue_free()


func test_item_stays_on_counter() -> void:
	var shop := Shop.new()
	root.add_child(shop)
	await process_frame
	var it := Shop.make_music_box(true)
	shop.add_child(it)
	it.position = Vector3(0, 1.14, -0.12)
	shop.item = it
	var ui := InspectUI.new()
	ui.shop = shop
	ui.floor_y = Shop.COUNTER_TOP
	ui._rest = it.global_transform
	ui._hull = InspectUI.local_hull(it)
	var lowest := INF
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 300:
		ui._rot(rng.randf_range(-0.4, 0.4), rng.randf_range(-0.4, 0.4))
		for p in ui._hull:
			lowest = minf(lowest, (it.global_transform * p).y)
	check(lowest >= Shop.COUNTER_TOP - 0.001, "turned item never sinks into the counter (lowest %.3f)" % lowest)
	# upright again: it settles back onto the counter instead of floating
	it.global_basis = Basis.IDENTITY
	ui.keep_above_floor()
	check(absf(it.global_position.y - 1.14) < 0.001, "upright item rests on the counter (y=%.3f)" % it.global_position.y)
	ui.free()
	shop.queue_free()
	await process_frame


func test_times_word() -> void:
	var M = load("res://scripts/main.gd")
	var want := {1: "раз", 2: "рази", 4: "рази", 5: "разів", 11: "разів", 12: "разів", 21: "раз", 22: "рази"}
	for n in want:
		check(M.times_word(n) == want[n], "%d %s" % [n, want[n]])


func test_guitar_memory() -> void:
	# the stairs are a door with two ends: the way up leads to the hall's stair foot, then teleports
	var wp: Array = MemoryGuitar.next_waypoint("living", "denys", Vector3(1, 0, 1), Vector3(MemoryGuitar.UP + 9, 0, 4))
	check(Vector2(wp[0].x, wp[0].z).distance_to(Vector2(4, 2.5)) < 0.01, "living -> upstairs goes through the hall door first")
	var at_stairs: Array = MemoryGuitar.next_waypoint("hall", "denys", Vector3(5.5, 0, 0.9), Vector3(MemoryGuitar.UP + 9, 0, 4))
	check(at_stairs[1] != Vector3.INF and absf(at_stairs[1].x - (MemoryGuitar.UP + 5.5)) < 0.01, "at the stair foot the Mask goes upstairs")
	check(MemoryGuitar.room_of(Vector3(MemoryGuitar.UP + 2, 0, 2)) == "nika", "upstairs rooms are found")
	var mg := MemoryGuitar.new()
	var hud := Control.new()
	root.add_child(hud)
	var sfx := Sfx.new()
	root.add_child(sfx)
	mg.hud_root = hud
	mg.sfx = sfx
	mg.touch = TouchControls.new()
	root.add_child(mg)
	mg.set_process(false)
	mg.set_physics_process(false)
	await physics_frame
	# every room is reachable on foot from the hall, the garage only once its door opens
	for r in MemoryGuitar.ROOMS:
		var w: Array = MemoryGuitar.next_waypoint("hall", r, Vector3(5.5, 0, 6), Vector3.ZERO)
		check(w.size() == 2, "route from hall to " + r)
	# the guitar drives the Mask away
	mg.hum_active = true
	mg.busy = false
	mg.player.global_position = Vector3(5.5, 0, 6.5)
	mg._spawn_mask()
	mg.hum.global_position = Vector3(5.5, 0, 3.5)
	mg._hum_room = "hall"
	mg.playing = true
	mg._update_hum(0.1)
	check(mg.hum_state == "flee", "playing the guitar near the Mask makes it flee (%s)" % mg.hum_state)
	# without music it crawls in and gets you
	mg._spawn_mask()
	mg.playing = false
	mg.hum.global_position = Vector3(5.5, 0, 5.5)
	mg._hum_room = "hall"
	check(mg.danger_level() > 0.8, "HUD danger is high when it is close")
	# the garage stays shut until all three things are found
	check(not mg.garage_open and mg.garage_col.disabled == false, "garage starts locked")
	mg.queue_free()
	await process_frame
	hud.queue_free()
	sfx.queue_free()


func test_progress_save() -> void:
	var M = load("res://scripts/main.gd")
	var before: Dictionary = M.load_progress()
	M.save_progress({"night1": true, "unjammed": true})
	var p: Dictionary = M.load_progress()
	check(p.get("night1") == true and p.get("unjammed") == true, "progress saves and loads")
	M.save_progress({"night1": before.get("night1", false), "unjammed": before.get("unjammed", false)})


## Cells reachable on foot from a start point, on a 0.5 m grid.
func _reach(t: Town, start: Vector2, x0: float, z0: float, x1: float, z1: float) -> Dictionary:
	var step := 0.5
	var seen := {}
	var q: Array[Vector2i] = []
	var s0 := Vector2i(roundi((start.x - x0) / step), roundi((start.y - z0) / step))
	seen[s0] = true
	q.append(s0)
	var head := 0
	var nx := int((x1 - x0) / step)
	var nz := int((z1 - z0) / step)
	while head < q.size():
		var c: Vector2i = q[head]
		head += 1
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if n.x < 0 or n.y < 0 or n.x > nx or n.y > nz or seen.has(n):
				continue
			var p := Vector2(x0 + n.x * step, z0 + n.y * step)
			if t.in_regions(p, TownWalk.RADIUS) and not t.is_blocked(p, TownWalk.RADIUS):
				seen[n] = true
				q.append(n)
	return seen


func _reachable_near(seen: Dictionary, at: Vector3, x0: float, z0: float, r: float) -> bool:
	var step := 0.5
	var cx := roundi((at.x - x0) / step)
	var cz := roundi((at.z - z0) / step)
	var k := int(ceil(r / step))
	for dx in range(-k, k + 1):
		for dz in range(-k, k + 1):
			if Vector2(dx, dz).length() * step <= r and seen.has(Vector2i(cx + dx, cz + dz)):
				return true
	return false


func test_town() -> void:
	var t := Town.new()
	root.add_child(t)
	await process_frame
	check(t.arts.size() == TownText.ARTIFACTS.size(), "town: all %d finds are placed (%d)" % [TownText.ARTIFACTS.size(), t.arts.size()])
	for id in TownText.LOOKS:
		check(t.spots.any(func(s): return s.id == id), "town: look spot placed: " + id)
	check(t.interiors.size() == 9, "town: nine houses to walk into")
	for s in t.spots:
		if s.kind == "door":
			check(t.interiors.has(s.to), "town: door %s leads to a room" % s.id)
	var w := TownWalk.new()
	w.town = t
	# you cannot walk through the shop front
	var p := w.move_to(Town.START, Town.START + Vector2(0, 3.0))
	check(p.y < 7.0 - TownWalk.RADIUS + 0.01, "town: shop wall blocks the way (%s)" % p)
	# slide along a wall instead of sticking
	var q := w.move_to(Vector2(5.0, 6.5), Vector2(6.0, 7.5))
	check(q.x > 5.5, "town: sliding along the wall (%s)" % q)
	# every outdoor thing can be reached from the shop door
	var seen := _reach(t, Town.START, -148.0, -111.0, 148.0, 147.0)
	check(seen.size() > 50000, "town: big walkable area (%d cells)" % seen.size())
	var unreachable := []
	for s in t.spots:
		if s.room == "" and s.kind != "npc" and not _reachable_near(seen, s.at, -148.0, -111.0, TownWalk.REACH - 0.15):
			unreachable.append(s.id)
	check(unreachable.is_empty(), "town: every outdoor spot is in reach: " + str(unreachable))
	for id in t.interiors:
		var it: Dictionary = t.interiors[id]
		check(_reachable_near(seen, Vector3(it.exit.x, 0, it.exit.y), -148.0, -111.0, 0.6), "town: you come out of %s onto open ground" % id)
		t.set_inside(id)
		var g: Array = it.regions[0]
		var ins := _reach(t, it.spawn, g[0], g[1], g[2], g[3])
		var bad := []
		for s in t.spots:
			if s.room == id and not _reachable_near(ins, s.at, g[0], g[1], TownWalk.REACH - 0.15):
				bad.append(s.id)
		check(bad.is_empty(), "town: everything in %s is in reach: %s" % [id, str(bad)])
		t.set_inside("")
	# taxis stop on the road
	var lane: Array = w._nearest_lane(Vector2(-60.0, 30.0))
	var lp: Vector2 = lane[0]
	check(absf(lp.x - (-30.0)) <= Town.ROAD or absf(lp.y - 0.0) <= Town.ROAD or absf(lp.x - (-100.0)) <= Town.ROAD or absf(lp.y - 70.0) <= Town.ROAD, "town: taxi stops on a road (%s)" % lp)
	# finds are saved and come back
	var had: Dictionary = load("res://scripts/main.gd").load_finds()
	load("res://scripts/main.gd").save_find("coin_85")
	check(load("res://scripts/main.gd").load_finds().has("coin_85"), "town: a find is saved")
	if not had.has("coin_85"):
		var c2 := ConfigFile.new()
		c2.load("user://progress.cfg")
		c2.erase_section_key("finds", "coin_85")
		c2.save("user://progress.cfg")
	w.free()
	t.queue_free()
