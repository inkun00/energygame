extends SceneTree

var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, msg: String) -> void:
	if not ok:
		push_error(msg)
		failures += 1

func _click_at(p: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = p
	root.push_input(motion, true)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = p
		event.pressed = down
		root.push_input(event, true)
		await process_frame

func click(node: Control) -> void:
	await _click_at(node.get_global_rect().get_center())

func key(k: Key, target: Window = root) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.pressed = down
		event.keycode = k
		target.push_input(event, true)
		await process_frame

func choose(picker: OptionButton, index: int) -> void:
	await process_frame
	await process_frame
	await click(picker)
	await create_timer(0.25).timeout
	var popup := picker.get_popup()
	check(popup.visible, "popup opens on click: " + picker.name)
	if not popup.visible: return
	await _click_at(Vector2(popup.position) + Vector2(popup.size.x * 0.5, (index + 0.5) * popup.size.y / picker.item_count))
	await create_timer(0.25).timeout
	await process_frame
	check(picker.selected == index, "chosen " + picker.name)

func capture(title: String) -> void:
	if "--snapshots" not in OS.get_cmdline_user_args(): return
	await create_timer(0.55).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/field-lab/" + title + ".png")

func _run() -> void:
	create_timer(65.0).timeout.connect(func(): push_error("Flow timeout"); quit(1))
	var main: Node = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var gm: Node = root.get_node("GameManager")
	var configs: Array[Dictionary] = []
	for i in 4: configs.append({"name": ["딩동", "푸른하늘", "나무늘보", "햇살"][i], "is_ai":false})
	main._on_start_game_requested(configs)
	gm.set_process(false)
	for i in 4: gm.confirm_adventure_ready(i)
	var hud: Node = main.game_board.hud
	var ui: Node = hud.learning_village_ui
	gm.players[0].inventory.solar_panel = 2
	gm.players[0].inventory.smart_grid = 2
	gm.players[0].inventory.battery = 2
	gm._start_team_planning_phase()
	await process_frame
	await process_frame
	await choose(ui.weather_picker, 1)
	await choose(ui.request_picker, 1)
	check(gm.team_plan.weather == "cloud" and gm.team_plan.request == 1 and gm.team_plan.remaining == 45, "host conditions + extension once")
	await click(ui.plan_buttons[3])
	await process_frame
	await process_frame
	await click(ui.reason_buttons[0])
	check(gm.team_plan.reasons.get(0) == 0, "recommend storing by day")
	for i in range(1,4):
		gm.set_plan_reason(i, gm.team_plan.choices[i], 0)
		gm.confirm_team_plan(i)
	await capture("01-plan")
	await click(ui.plan_ready_button)
	await process_frame
	check(gm.village_construction_active and hud.victory_modal.visible, "construction opens")
	hud._select_construction_project(0,0)
	await process_frame
	await capture("02-build")
	var map: Control = hud.village_map
	await _click_at(map.global_position + map.get_terrain_build_cell_center("solar_field", 0))
	check(gm.built_project_ids.is_empty(), "click protected site")
	await _click_at(map.global_position + map.get_terrain_build_cell_center("solar_field", 2))
	check(0 in gm.built_project_ids, "retry on allowed site")
	gm.build_village_project(3, 0)
	for i in 4: gm.finish_village_construction(i)
	await process_frame
	await click(ui.mode_buttons.store)
	for i in range(1,4): gm.set_energy_trial_mode(i,"store")
	gm._process(13.0)
	await capture("03-cloud")
	gm._process(7.0)
	await click(ui.mode_buttons.supply)
	for i in range(1,4): gm.set_energy_trial_mode(i,"supply")
	gm._process(1.0)
	await capture("04-night")
	gm._process(19.0)
	check(is_equal_approx(gm.energy_trial.night_coverage,0.225) and not gm.energy_trial.success, "cloud shortfall")
	await create_timer(0.3).timeout
	await capture("05-result")
	await click(ui.trial_confirm_button)
	for i in range(1,4): gm.finish_energy_trial(i)
	await process_frame
	for i in 12:
		if not is_instance_valid(hud.ending_cinematic): break
		await _click_at(Vector2(640,360))
	await create_timer(0.45).timeout
	check(hud.victory_modal.visible and hud.field_actions[0].is_visible_in_tree(), "ending actions")
	await capture("06-end")
	var before: Array = gm.players.duplicate(true)
	for idx in 2:
		await click(hud.field_actions[idx])
		await process_frame
		check(is_instance_valid(hud.field_activity) and not hud.victory_modal.visible, "open activity %d" % idx)
		if idx == 0 and is_instance_valid(hud.field_activity):
			var data: Dictionary = hud.field_activity._data
			check(data.name == gm.players[0].name and data.project == "에너지 저장소" and data.reason.contains("낮") and data.night == 23, "actual record")
		await capture("07-activity%d" % idx)
		await key(KEY_ESCAPE)
		await process_frame
		check(hud.victory_modal.visible and not is_instance_valid(hud.field_activity), "return to result")
	check(before == gm.players, "activities never mutate standings")
	gm.built_project_owners[3] = -1
	await click(hud.field_actions[0])
	check(is_instance_valid(hud.field_activity), "journal reopened for forced reset test")
	if is_instance_valid(hud.field_activity):
		check(hud.field_activity._decision() == "지원받았어요", "donation is not team construction")
		hud.field_activity._promise.text = "지워야 할 개인 기록"
	main.switch_to_lobby()
	await process_frame
	check(not is_instance_valid(hud.field_activity) and hud.get_node_or_null("FieldJournal") == null, "forced exit clears drafts")
	main._on_start_game_requested(configs)
	await process_frame
	check(not hud.victory_modal.visible and not is_instance_valid(hud.field_activity), "no record shown to next student")
	main.switch_to_lobby()
	main.queue_free()
	await process_frame
	if failures == 0: print("[PASS] FieldLabFlowTest")
	quit(0 if failures == 0 else 1)
