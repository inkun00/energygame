extends SceneTree
## Run with -- --snapshots on a graphical display for both preview sizes.
const Mission = preload("res://scripts/ui/SchoolPowerMission.gd")
var failures := 0
var checks := 0
var closed_count := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		push_error(description)
		failures += 1

func _click(button: Button) -> void:
	var point := button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = point
	root.push_input(motion, true)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame

func _key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame

func _snapshot(title: String) -> void:
	if "--snapshots" in OS.get_cmdline_user_args():
		await create_timer(0.4).timeout
		await RenderingServer.frame_post_draw
		var path := "res://.godot/school-%s-%d.png" % [title, root.size.x]
		_check(root.get_texture().get_image().save_png(path) == OK, path)

func _layout(ui: Control) -> void:
	for item in ui.find_children("*", "Control", true, false):
		if not item.is_visible_in_tree():
			continue
		_check(ui.get_global_rect().grow(0.5).encloses(item.get_global_rect()), "Clipping at %s (%s)" % [item.get_path(), item.get_global_rect()])
		if item is Button:
			_check(item.size.x <= 376, "Button grew too wide: " + item.text)
		if item is Label:
			_check(item.get_minimum_size().y <= item.size.y, "Text clipped: " + item.text)

func _run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	for dimensions in [Vector2i(1024, 600), Vector2i(1280, 720)]:
		root.size = dimensions
		await process_frame
		var under := Button.new()
		root.add_child(under)
		under.grab_focus()
		var ui := Mission.new()
		root.add_child(ui)
		ui.closed.connect(func(): closed_count += 1)
		await process_frame
		await process_frame
		_check(ui.size == Vector2(dimensions), "Logical size is %s vs %s" % [ui.size, dimensions])
		_check(ui.remaining() == 10 and ui.priority == -1 and ui.backup == -1, "Clean initial plan")
		_layout(ui)
		await _snapshot("start")
		await _key(KEY_UP)
		await _key(KEY_RIGHT)
		_check(ui.pins[3].has_focus(), "Arrows move between physical windows")
		await _key(KEY_DOWN)
		_check(ui.pins[1].has_focus(), "Down reaches lower floor")
		await _click(ui.confirm)
		_check(ui.editor.visible and "먼저" in ui.hint.text, "Empty plan rejected")
		await _click(ui.reasons[4])
		_check(ui.priority == -1 and ui.pins[4].has_focus(), "Unpowered choice offers recovery")
		await _key(KEY_ENTER)
		_check(ui.remaining() == 8, "Enter powers fountain")
		await _click(ui.pins[0])
		await _click(ui.pins[1])
		_check(ui.remaining() == 1, "Mouse allocation")
		await _click(ui.pins[3])
		_check(ui.remaining() == 1 and "3칸이 더" in ui.hint.text and ui.powered.size() == 3, "Overdraw refused")
		await _snapshot("limit")
		await _click(ui.pins[4])
		await _click(ui.pins[2])
		_check(ui.remaining() == 0, "Recovered to exact budget")
		await _click(ui.confirm)
		_check(ui.editor.visible and "이유" in ui.hint.text, "Missing reason")
		await _click(ui.reasons[1])
		await _click(ui.confirm)
		_check(ui.editor.visible and "비상 전원" in ui.hint.text, "Missing backup")
		await _click(ui.plans[0])
		await _snapshot("plan")
		await _click(ui.confirm)
		_check(ui.result.visible and "배터리" in ui.summary.text and "공원 분수" in ui.summary.text, "Meal plan shows backup and deferred facilities")
		_layout(ui)
		await _snapshot("review")
		await _click(ui.revise)
		await _click(ui.pins[1])
		_check(ui.priority == -1 and ui.backup == 0, "Turning off priority invalidates reason")
		await _click(ui.pins[3])
		await _click(ui.reasons[0])
		await _click(ui.cases[1])
		_check(ui.priority == -1 and ui.remaining() == 0 and ui.scenario == 1, "Scenario change keeps switches, clears priority")
		await _click(ui.reasons[3])
		await _click(ui.plans[1])
		await _click(ui.confirm)
		_check(ui.result.visible and "발표 영상" in ui.summary.text and "발전기" in ui.summary.text, "Alternative plan accepted")
		await _snapshot("show")
		await _click(ui.restart)
		_check(ui.editor.visible and ui.powered.is_empty() and ui.backup == -1 and ui.priority == -1, "Reset plan")
		await _click(ui.pins[4])
		await _click(ui.reasons[4])
		await _click(ui.plans[1])
		await _click(ui.confirm)
		_check(ui.result.visible and "영상 없이" in ui.review.text, "Nonstandard plan triggers reflection, no arbitrary scoring")
		_check(ui.summary.position.y + ui.summary.size.y <= 338, "Four deferred facilities fit above review")
		await _snapshot("alternative")
		await _click(ui.restart)
		for i in 22:
			await _key(KEY_TAB)
			_check(ui.is_ancestor_of(root.gui_get_focus_owner()), "Tab stays in mission")
		if dimensions.x == 1024:
			await _key(KEY_ESCAPE)
		else:
			await _click(ui.exit)
		await process_frame
		_check(not is_instance_valid(ui) and under.has_focus(), "Close frees mission and restores keyboard focus")
		under.queue_free()
	_check(closed_count == 2, "Closed exactly once per mission")
	# Let the shared button sound finish before tearing down the audio server.
	await create_timer(0.55).timeout
	print("SchoolPowerMissionTest: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))
