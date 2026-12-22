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
