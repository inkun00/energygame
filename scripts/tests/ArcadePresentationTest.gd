extends SceneTree

# Offline presentation contract. Optional --capture runs through both real
# viewport sizes, --sample limits a review pass to solar and bus.
var capture := false
var sample := false
var failed := 0
var folder := "res://.godot/atlas/"
var prefix := ""

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, note: String) -> void:
	if not ok:
		failed += 1
		push_error("[FAIL] " + prefix + note)

func shot(label: String) -> void:
	await process_frame
	await process_frame
	if capture:
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(folder + prefix + label + ".png") == OK, label)

func _run() -> void:
	capture = "--capture" in OS.get_cmdline_user_args()
	sample = "--sample" in OS.get_cmdline_user_args()
	OS.set_environment("ENERGYGAME_LEADERBOARD_URL", "offline")
	DirAccess.make_dir_recursive_absolute(folder)
	var gm := root.get_node("GameManager")
	gm.set_process(false)
	var records := root.get_node("MiniGameRecords")
	records.profile_path = OS.get_temp_dir().path_join("atlas-%s.cfg" % OS.get_process_id())
	var hub = load("res://scripts/ui/StandaloneMiniGames.gd").new()
	root.add_child(hub)
	var ui = hub.modal
	var phone := "--portrait" in OS.get_cmdline_user_args()
	if phone: Input.emulate_touch_from_mouse = true
	for dims in ([Vector2i(680,1472)] if phone else [Vector2i(1280,720),Vector2i(1024,600)]):
		root.size = dims
		root.content_scale_size = dims
		hub.open_request("hub")
		hub._update_menu_layout()
		prefix = str(dims.x) + "-"
		await process_frame
		await shot("gallery")
		for btn in hub.card_buttons:
			check(btn.find_child("MissionArt", true, false) != null, btn.name + " illustration")
			for field in ["MissionTitle","MissionAction","MissionKeys"]:
				var label: Label = btn.find_child(field,true,false)
				check(label.get_theme_font("font").get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,label.get_theme_font_size("font_size")).x <= label.size.x+1, btn.name+" "+field)
		for id in hub.AVAILABLE_IDS:
			if sample and id not in ["solar_align","eco_commute"]: continue
			prefix = "%d-%s-" % [dims.x,id]
			hub._start_game(id)
			await process_frame
			await shot("guide")
			for control in [ui.guide_start_button,ui.guide_practice_button,ui.calm,ui.guide_title_label]:
				check(Rect2(Vector2.ZERO,Vector2(dims)).encloses(control.get_global_rect()),"guide "+control.name+" fits")
			var layer = ui._current_arcade().get_node("WorldMotion")
			ui.calm.button_pressed = true
			check(layer.reduced and ui.round_fx.reduced_motion, "motion setting")
			var prior: int = layer.marks.size()
			layer.trail(&"wake",Vector3.ZERO,0.1,0.2)
			layer.trail(&"wake",Vector3.RIGHT*0.2,0.1,0.2)
			check(layer.marks.size()==prior and layer.last_trail==Vector3.INF,"no decorative trail")
			ui.calm.button_pressed = false
			ui._start_practice()
			ui.dismiss_guide()
			check(ui.practice_active and not ui.round_started_locally, "practice isolation")
			if id == "solar_align":
				_miss_solar(ui)
				check(ui.score==0 and ui.round_fx.points_left==0,"practice never awards or subtracts")
				await shot("practice-zero")
			elif id == "wind_rhythm":
				ui.wind_arcade._show_status_popup(false,"강풍 브레이크를 놓쳤어요")
				check(not "점" in ui.wind_arcade.score_popup.text,"wind status is not a second scoreboard")
				await shot("practice-brake")
			ui._finish_practice()
			ui.dismiss_guide()
			await shot("count")
			gm._update_minigame(gm.MINIGAME_READY_COUNTDOWN_SECONDS)
			ui.set_process(false)
			ui.set_physics_process(false)
			ui.round_fx.set_process(false)
			ui.round_fx._process(0.8)
			if id != "solar_align": ui._advance_arcade_simulation(0.10)
			if id == "battery_relay":
				check(not ui.battery_arcade.battery_state_label.visible and not ui.battery_arcade.solar_label.visible, "no duplicate station labels")
			if id == "heat_leak": check("34°C" in ui.heat_arcade.temperature_label.text,"outdoor temperature in HUD")
			if id == "grid_balance": check(ui.grid_arcade.demand_bar.value > 0,"demand on entry")
			await shot("play")
			if id in ["battery_relay","energy_sort","heat_leak","standby_hunt"]:
				var view: SubViewport = ui._current_arcade().viewport
				var span := view.get_camera_3d().size * view.size.x / view.size.y
				check(span >= (16.7 if id == "heat_leak" else 13.4), "course fits camera")
			if capture and dims.x == 1280:
				await _exercise_effect(ui,id)
			check(ui.timer_bar.is_visible_in_tree() and ui.score_label.is_visible_in_tree(), "score and time restored")
			check(ui.goal_label.get_global_rect().end.y <= dims.y, "goal clipped")
			if phone:
				check(ui.touch_controls.is_visible_in_tree() and Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.touch_controls.get_global_rect()),"touch controls within screen")
			if id == "solar_align":
				_miss_solar(ui)
				check(not "25점" in ui.feedback_label.text and ui.score==0 and ui.round_fx.points_left==0,"zero floor")
				await shot("zero")
			ui._register_success(30,"첫 번째 성공")
			ui.round_fx._process(0.03)
			ui._register_success(20,"두 번째 성공")
			ui.round_fx._process(0.12)
			check(ui.round_fx.shown_points == 20 and ui.round_fx.shown_streak == 2,"last gain in streak")
			check(not ui.round_fx.points_slot.get_global_rect().intersects(ui.arena_panel.get_global_rect()),"points clear of field")
			await shot("gain")
			ui._register_miss(10,"다시 도전해요")
			ui.round_fx._process(0.1)
			check(ui.round_fx.shown_points == -10 and not ui.round_fx.positive,"penalty replaces gain")
			await shot("miss")
			check(ui.score == 40, "score unchanged by presentation")
			ui.round_fx._process(1.0)
			ui.round_fx._process(1.0)
			check(ui.round_fx.points_left == 0.0, "transients expire")
			for i in range(4):
				gm.submit_minigame_score(i, 40 - 10 * i)
			if capture: await create_timer(0.55).timeout
			await shot("result")
			check(not ui.timer_bar.is_visible_in_tree(), "no empty results clock")
			check(ui.standalone_actions.is_visible_in_tree() and ui.standalone_actions.get_global_rect().end.y <= dims.y, "replay actions")
			hub._replay()
			check(ui.is_guide_open() and not ui.round_fx.visible and ui.score == 0, "clean replay")
			hub._show_menu()
			await process_frame
			print(prefix + "checked")
		if sample: break
	hub.queue_free()
	gm.stop_game()
	await process_frame
	DirAccess.remove_absolute(records.profile_path)
	print("[ArcadePresentation] failures=",failed)
	quit(1 if failed else 0)


func _miss_solar(ui: Node) -> void:
	var game = ui.solar_arcade
	var gate: Dictionary = game.panel_gates[0]
	gate.node.position.z = game.hero_body.position.z - 0.2
	game._update_panel_gate_for_sun(gate)
	game.hero_body.position.x = game.LANES[(int(gate.correct_lane)+1)%3]
	game._resolve_panel_gate(gate)
	for child in game.get_children():
		if child is Label: check(not child.text.contains("25점"),"no point popup over sun")

# Isolate the painter timeline, using the same game-owned world anchors.
# These are presentation samples. The rule tests separately check event causes.
func _exercise_effect(ui: Node,id: String) -> void:
	var game = ui._current_arcade()
	var ink = game.get_node("WorldMotion")
	ink.clear()
	match id:
		"solar_align":
			game.struck_panel = game.hero_body.position + Vector3(0,0.8,-1.7)
			ink.play_cue(&"capture",0.94)
		"wind_rhythm": ink.play_cue(&"generate",1.15)
		"grid_balance": ink.play_cue(&"balanced",1.4)
		"hydro_gate": ink.play_cue(&"release",1.22)
		"battery_relay": ink.mark(&"windows",game.city_windows[0].position,game.city_windows[-1].position,1.07)
		"energy_sort": ink.mark(&"renew",Vector3.ZERO,Vector3(-4.65,1.57,-0.54),0.94)
		"heat_leak":
			var pane: AABB = game.windows[2].closed_bounds
			ink.mark(&"seal",Vector3(pane.position.x,pane.end.y,pane.end.z),Vector3(pane.end.x,pane.position.y,pane.end.z),0.96)
		"standby_hunt":
			var plug: Vector3 = game.world.to_local(game.device_records[0].plug.global_position)
			ink.mark(&"cut",plug-Vector3.RIGHT*0.58,plug+Vector3.RIGHT*0.62,0.9)
		"eco_commute": ink.mark(&"board",game._door_position()+Vector3.RIGHT*2,game._door_position(),0.93,4)
	check(ink.marks.size()==1,"cue creation")
	for t in [0.18,0.35,0.18]:
		ink.advance(t)
		await shot("fx-%03d" % roundi(ink.marks[0].age*100))
	ink.advance(1.5)
	check(ink.marks.is_empty(),"cue expiry")
