extends Node
## Autopilot for headless checks: plays Night One by itself and saves screenshots.
## Run: godot --path . -- test=full shots=/some/dir [choice=0|1] [start=memory]

var main
var shots := ""
var taken := {}
var plan: Array = ["d4", "box", "d1", "d2", "d3", "nursery", "ENTER", "bed", "window", "stand"]
var plan_i := 0
var plan2: Array = ["answer", "MASK", "records", "player", "UP", "tape", "masks", "deck", "mic", "DOWN", "garage", "GARAGE", "nika"]
var plan2_i := 0
var replayed := false
var walked := false
var town_i := 0
## Town walk: [what, arg]. "go": teleport to a place and look at a point; "use": interact with a spot id;
## "walk": hold forward for a while; "ev": force a chance event; "in"/"out": go through a door.
var town_plan: Array = [
	["shot", "town_start"], ["walk", 1.2], ["shot", "town_walked"],
	["use", "shop_sign"], ["use", "shop_card"],
	["go", [Vector2(-1.0, -3.0), PI]], ["use", "bus_ticket"], ["shot", "town_bus_stop"],
	["go", [Vector2(75.0, -6.0), 0.0]], ["shot", "town_square"], ["use", "coin_85"], ["use", "npc_kioskwoman"],
	["ev", "phone"], ["go", [Vector2(49.0, -27.0), PI]], ["use", "payphone"],
	["go", [Vector2(-74.0, -12.0), 0.0]], ["shot", "town_school"],
	["go", [Vector2(-7.0, -66.0), 0.0]], ["shot", "town_factory"], ["use", "factory_gate"],
	["go", [Vector2(-120.0, -68.0), 0.0]], ["shot", "town_garages"], ["use", "garage_open"], ["use", "cassette_bs"],
	["go", [Vector2(122.0, -66.0), 0.0]], ["shot", "town_station"],
	["go", [Vector2(65.0, 11.5), PI]], ["shot", "town_church"], ["use", "npc_priest"],
	["go", [Vector2(-50.0, 31.0), PI / 2.0]], ["shot", "town_khrush"], ["use", "npc_boy"],
	["go", [Vector2(-65.0, 74.0), PI]], ["shot", "town_park"],
	["go", [Vector2(40.0, 96.0), PI]], ["shot", "town_ravine"], ["walk", 3.0], ["shot", "town_bridge"],
	["go", [Vector2(130.0, 8.0), PI]], ["shot", "town_kovali"], ["use", "kovali_garage"],
	["go", [Vector2(-7.25, 4.2), PI]], ["use", "in_poshta"], ["shot", "town_in_poshta"], ["use", "old_letter"], ["use", "telegram"],
	["finds", ""], ["map", ""], ["use", "out_poshta"], ["shot", "town_out_poshta"],
	["go", [Vector2(-20.0, -2.5), -PI / 2.0]], ["ev", "car"], ["wait", 1.2], ["shot", "town_ev_car"],
	["ev", "figure"], ["wait", 0.5], ["shot", "town_ev_figure"], ["ev", "lamps"], ["wait", 0.6], ["shot", "town_ev_lamps"],
	["ev", "rain"], ["wait", 1.0], ["shot", "town_ev_rain"], ["ev", "crows"], ["ev", "dog"], ["wait", 0.8], ["shot", "town_ev_dog"],
	["go", [Vector2(-20.0, -3.5), PI / 2.0]], ["ev", "car"], ["wait", 2.2], ["shot", "town_ev_car2"],
	["go", [Vector2(60.0, -12.0), -2.6]], ["shot", "town_square_wide"],
	["go", [Vector2(-60.0, 50.0), -0.4]], ["shot", "town_courtyard"],
	["go", [Vector2(-115.0, 70.5), PI]], ["shot", "town_cemetery"],
	["go", [Vector2(-100.0, 62.0), 2.4]], ["shot", "town_hanna"],
	["go", [Vector2(30.0, -66.0), -0.3]], ["shot", "town_chimney"],
	["taxi", ""], ["wait", 1.6], ["shot", "town_taxi"],
]
var roam_plan: Array = ["letter", "ledger", "ring", "radio", "camera", "box", "guitar", "mirror", "door"]
var roam_i := 0
var busy := false
var t := 0.0
var choice := 0
var death_test := false
var log_lines: Array = []


func _ready() -> void:
	shots = main.args.get("shots", "")
	choice = int(main.args.get("choice", "0"))
	death_test = main.args.get("test") == "death"
	Engine.time_scale = float(main.args.get("speed", "3"))
	if main.args.get("fresh", "") == "1":
		var cf := ConfigFile.new()
		cf.load(main.SAVE_PATH)
		if cf.has_section("finds"):
			cf.erase_section("finds")
		cf.save(main.SAVE_PATH)


func _log(s: String) -> void:
	printerr("[autotest %.1f fps=%d] %s" % [t, Engine.get_frames_per_second(), s])


func snap_once(name: String) -> void:
	if shots == "" or taken.has(name):
		return
	taken[name] = true
	await main.snap(shots + "/" + name + ".png")
	_log("shot " + name)


func _process(delta: float) -> void:
	t += delta / Engine.time_scale
	if busy:
		return
	busy = true
	await _step()
	busy = false


func _step() -> void:
	await get_tree().create_timer(0.12 * Engine.time_scale).timeout
	var dlg: DialogueUI = main.dlg
	if main._await_tap:
		await snap_once("01_title")
		main.tapped.emit()
		return
	if main.walk and main.walk.done:
		await get_tree().create_timer(0.4).timeout
		await snap_once("town_99_card")
		_log("END town; finds=%d events=%s" % [main.town.found.size(), str(main.walk.events_fired)])
		get_tree().quit()
		return
	if main.card.visible and main.card_btn.visible and main.args.get("walk", "") == "1" and not walked:
		walked = true
		await snap_once("99_end")
		main.card_btn2.pressed.emit()
		return
	if main.card.visible and main.card_btn.visible:
		await snap_once("99_end")
		_log("END reached; result=" + str(main.result))
		get_tree().quit()
		return
	if main.paper.visible:
		await snap_once("paper_" + main.paper.kind + str(main.paper.drawing))
		main.paper.closed.emit()
		return
	if main.lock.visible:
		await snap_once("lock")
		for k in [5, 0, 2, 1]:
			main.lock._key(k)
			await get_tree().create_timer(0.1).timeout
		await get_tree().create_timer(2.0).timeout
		return
	if main.inspect.visible and not main.inspect.busy and dlg.mode == DialogueUI.Mode.HIDDEN:
		if main.roam:
			await snap_once("roam_closeup_%d" % main.roam.seen.size())
		await snap_once("inspect")
		for i in main.inspect.spots.size():
			if not main.inspect.spots[i].found:
				if i == 2:
					main.inspect._rot(0.0, -PI * 0.62)
					await get_tree().create_timer(0.3).timeout
					await snap_once("inspect_bottom")
				main.inspect._reveal(i)
				if i == 2:
					await get_tree().create_timer(0.7).timeout
					await snap_once("inspect_bottom_faced")
				return
		main.inspect.done.emit()
		return
	if dlg.mode == DialogueUI.Mode.TYPING or dlg.mode == DialogueUI.Mode.WAITING:
		if main.args.has("dlg_wait"):
			while dlg.mode == DialogueUI.Mode.TYPING:
				await get_tree().process_frame
			await get_tree().create_timer(float(main.args.dlg_wait)).timeout
		if dlg.portrait.visible:
			await snap_once("face_" + dlg.portrait.face)
		dlg.mode = DialogueUI.Mode.HIDDEN
		dlg.advanced.emit()
		return
	if dlg.mode == DialogueUI.Mode.CHOOSING:
		await snap_once("choice_%d" % taken.size())
		var n: int = dlg.choices.get_child_count()
		var pick := mini(choice, n - 1)
		var first: Button = dlg.choices.get_child(0) as Button
		if first and first.text.contains("Ніч друга"):
			pick = 0 if main.args.get("night", "1") == "2" else 1
		elif first and first.text.contains("Торкнутися знову"):
			# replay a shelved memory once if asked to (replay=box|guitar), otherwise put it back
			var want: String = main.args.get("replay", "")
			pick = 1
			if want != "" and not replayed and main.roam and main.roam.current and main.roam.current.id == want:
				replayed = true
				pick = 0
				plan_i = 0
				plan2_i = 0
		_log("choose %d of %d" % [pick, n])
		dlg._pick(pick)
		return
	var walk: TownWalk = main.walk
	if walk and main.args.get("finds_shot", "1") == "1" and walk.finds.visible:
		await get_tree().create_timer(0.3).timeout
		await snap_once("town_finds")
		walk.finds.hide_panel()
		return
	if walk and not walk.busy and not walk.done:
		await _play_town(walk)
		return
	var roam: ShopRoam = main.roam
	if roam and not roam.busy and not roam.done:
		await _play_roam(roam)
		return
	var mem: MemoryBox = main.mem
	if mem and mem.unjam >= 0.0:
		Input.action_press("wind")
		await get_tree().create_timer(0.6).timeout
		await snap_once("mem_unjam")
		return
	if mem and mem.unjam < 0.0 and Input.is_action_pressed("wind"):
		Input.action_release("wind")
	if mem and mem.done and mem.girl.visible:
		await snap_once("mem_vision")
	if mem and not mem.busy and not mem.done:
		await _play_memory(mem)
	var m2: MemoryGuitar = main.mem2
	if m2 and m2.done and m2.nika.visible:
		await snap_once("m2_finale")
	if m2 and not m2.busy and not m2.done:
		await _play_guitar(m2)


func _play_roam(roam: ShopRoam) -> void:
	if not taken.has("roam_start"):
		await get_tree().create_timer(0.3).timeout
		await snap_once("roam_start")
		# a short real walk: out from behind the counter
		Input.action_press("move_up")
		await get_tree().create_timer(0.4 * Engine.time_scale).timeout
		Input.action_release("move_up")
		await snap_once("roam_walk")
		_log("roam walk: pos=%s" % roam.pos)
	if roam_i >= roam_plan.size():
		return
	var id: String = roam_plan[roam_i]
	roam_i += 1
	var s: Dictionary = roam.debug_face(id)
	if s.is_empty():
		return
	await get_tree().create_timer(0.3).timeout
	roam._pick_target()
	_log("roam at %s, target=%s" % [id, roam.current.id if roam.current else "none"])
	await snap_once("roam_" + id)
	roam._interact(s)


func _play_memory(mem: MemoryBox) -> void:
	if not taken.has("mem_start"):
		await snap_once("mem_start")
	if mem.has_box and not death_test:
		mem.tension = mem.capacity
	if death_test and mem.monster_active and mem.deaths == 0:
		_log("death test: silence + monster next to player")
		mem.tension = 0.0
		mem.monster.global_position = mem.player.global_position + Vector3(-2.2, 0, 0)
		await get_tree().create_timer(0.4).timeout
		await snap_once("mem_chase")
		var waited := 0.0
		while mem.deaths == 0 and waited < 8.0:
			await get_tree().create_timer(0.2).timeout
			waited += 0.2
		_log("deaths=%d after %.1fs" % [mem.deaths, waited])
		await get_tree().create_timer(0.3).timeout
		await snap_once("mem_death")
		get_tree().quit()
		death_test = false
		return
	if plan_i >= plan.size():
		return
	var id: String = plan[plan_i]
	if id == "ENTER":
		mem.player.global_position = Vector3(5.0, 0, 2.6)
		plan_i += 1
		await get_tree().create_timer(0.5).timeout
		await snap_once("mem_nursery")
		return
	var it = null
	for x in mem.interactables:
		if x.id == id:
			it = x
	mem.player.global_position = it.pos + Vector3(0.3, 0, 0.3)
	mem.cam.global_position = mem.player.global_position + Vector3(0, 7.2, 4.9)
	await get_tree().create_timer(0.4).timeout
	await snap_once("mem_at_" + id)
	if mem.current == null or mem.current.id != id:
		_log("WARN: not at " + id + " (current=" + str(mem.current.id if mem.current else "none") + ")")
	Input.action_press("interact")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("interact")
	plan_i += 1


func _m2_goto(m2: MemoryGuitar, p: Vector3) -> void:
	m2.player.global_position = p
	m2.player.velocity = Vector3.ZERO
	m2._snap_cam()
	await get_tree().create_timer(0.4).timeout


func _play_guitar(m2: MemoryGuitar) -> void:
	if not taken.has("m2_start"):
		await snap_once("m2_start")
	# keep the Mask out of the way while the autopilot runs errands (it is tested on its own)
	if m2.hum_active and m2.hum_state == "away" and plan2_i > 1:
		m2.hum_timer = 99.0
	if plan2_i >= plan2.size():
		return
	var id: String = plan2[plan2_i]
	plan2_i += 1
	match id:
		"MASK":
			m2.hum_timer = 0.0
			await get_tree().create_timer(0.2).timeout
			m2.hum.global_position = m2.player.global_position + Vector3(0.0, 0, -2.4)
			m2.hmodel.global_position = m2.hum.global_position
			m2.hum_state = "crawl"
			await get_tree().create_timer(0.5).timeout
			await snap_once("m2_mask")
			Input.action_press("wind")
			await get_tree().create_timer(1.2).timeout
			await snap_once("m2_playing")
			Input.action_release("wind")
			_log("mask after guitar: state=%s deaths=%d" % [m2.hum_state, m2.deaths])
			return
		"UP":
			await _m2_goto(m2, Vector3(MemoryGuitar.UP + 5.5, 0, 3.4))
			await snap_once("m2_upstairs")
			return
		"DOWN":
			await _m2_goto(m2, Vector3(5.5, 0, 3.4))
			return
		"GARAGE":
			await _m2_goto(m2, Vector3(8.6, 0, 4.0))
			await get_tree().create_timer(0.3).timeout
			await snap_once("m2_garage")
			return
	var it = null
	for x in m2.interactables:
		if x.id == id:
			it = x
	await _m2_goto(m2, it.pos + Vector3(0.2, 0, 0.2))
	await snap_once("m2_at_" + id)
	if m2.current == null or m2.current.id != id:
		_log("WARN: not at " + id + " (current=" + str(m2.current.id if m2.current else "none") + ")")
	Input.action_press("interact")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("interact")


var tour_plan: Array = [
	["wait", 3.0], ["walk", 2.5], ["turn", 1.2], ["walk", 3.0],
	["go", [Vector2(48.0, -6.0), -0.7]], ["walk", 4.0], ["use", "clock_tower"], ["use", "coin_85"],
	["go", [Vector2(-29.0, 20.0), PI]], ["walk", 4.0], ["turn", -1.0], ["walk", 2.0],
	["go", [Vector2(-60.0, 50.0), -0.4]], ["walk", 2.0], ["ev", "crows"], ["wait", 2.0],
	["go", [Vector2(5.0, -60.0), 0.0]], ["walk", 3.0], ["use", "factory_gate"],
	["go", [Vector2(-123.0, -68.0), 0.2]], ["use", "garage_graffiti"],
	["go", [Vector2(40.0, 92.0), PI]], ["walk", 5.0], ["use", "npc_fisher"],
	["go", [Vector2(-7.25, 4.2), PI]], ["use", "in_poshta"], ["wait", 1.0], ["turn", 0.8], ["use", "old_letter"],
	["use", "out_poshta"], ["go", [Vector2(-25.0, -3.5), -PI / 2.0]], ["ev", "car"], ["wait", 4.0],
	["ev", "rain"], ["walk", 3.0], ["map", ""], ["taxi", ""], ["wait", 6.0],
]


func _play_town(w: TownWalk) -> void:
	if main.args.get("tour", "") == "1" and town_plan != tour_plan:
		town_plan = tour_plan
	if town_i >= town_plan.size():
		return
	var st: Array = town_plan[town_i]
	town_i += 1
	match st[0]:
		"shot":
			await get_tree().create_timer(0.4).timeout
			await snap_once(st[1])
		"wait":
			await get_tree().create_timer(float(st[1]) * Engine.time_scale).timeout
		"turn":
			var t0 := 0.0
			var dur := absf(float(st[1])) * 1.2
			while t0 < dur:
				var dt := get_process_delta_time()
				t0 += dt / Engine.time_scale
				w.yaw += float(st[1]) / dur * dt / Engine.time_scale
				w._apply_cam()
				await get_tree().process_frame
		"walk":
			var p0 := w.pos
			Input.action_press("move_up")
			await get_tree().create_timer(float(st[1]) * Engine.time_scale).timeout
			Input.action_release("move_up")
			_log("town walk %.1fs: %s -> %s (%.1f m)" % [st[1], p0, w.pos, p0.distance_to(w.pos)])
		"go":
			var g: Array = st[1]
			w.pos = g[0]
			w.yaw = g[1]
			w.pitch = -0.02
			w._apply_cam()
			await get_tree().create_timer(0.3).timeout
		"ev":
			w.random_event(st[1])
		"finds":
			w._open_finds()
		"map":
			w.open_map()
			await get_tree().create_timer(0.4 + float(main.args.get("dlg_wait", "0")) * Engine.time_scale).timeout
			await snap_once("town_map")
			w.map.visible = false
			w.map.closed.emit()
		"taxi":
			w.call_taxi()
			await get_tree().create_timer(0.2).timeout
		"use":
			var s = null
			for x in w.town.spots:
				if x.id == st[1]:
					s = x
			if s == null:
				_log("town: no spot " + st[1])
				return
			if s.room != w.town.inside:
				_log("town: spot %s is in room '%s', we are in '%s'" % [st[1], s.room, w.town.inside])
				return
			var at: Vector3 = s.at
			# stand a little off the spot, facing it, on free ground
			var best := Vector2(at.x, at.z)
			for k in 16:
				var a := TAU * k / 16.0
				var q := Vector2(at.x, at.z) + Vector2(cos(a), sin(a)) * 1.3
				if w._free(q):
					best = q
					break
			w.pos = best
			var d := Vector2(at.x, at.z) - best
			w.yaw = atan2(-d.x, -d.y)
			w._apply_cam()
			await get_tree().create_timer(0.2).timeout
			w._pick_target()
			_log("town use %s: target=%s" % [st[1], w.current.id if w.current else "none"])
			await snap_once("town_use_" + st[1])
			if w.current and w.current.id == st[1]:
				w.interact(w.current)
