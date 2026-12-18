extends Control
class_name MiniGameUI

## 에너지 교육 미니게임을 하나의 동시 플레이 모달에서 운영합니다.

signal standalone_replay_requested
signal standalone_menu_requested
signal standalone_records_requested

const ART = preload("res://scripts/ui/ArcadeArt.gd")
const MOTION = preload("res://scripts/minigames/ArcadeMotionLayer.gd")
var calm := CheckButton.new()
var round_art := ART.new()
var guide_art := ART.new()
var guide_heading := BoxContainer.new()
const UI = preload("res://scripts/ui/CommercialUI.gd")
const SOLAR_PANEL_DASH = preload("res://scripts/minigames/SolarPanelDash3D.gd")
const WIND_TURBINE_PILOT = preload("res://scripts/minigames/WindTurbinePilot3D.gd")
const SMART_GRID_BALANCE = preload("res://scripts/minigames/SmartGridBalance3D.gd")
const STANDBY_POWER_HUNT = preload("res://scripts/minigames/StandbyPowerHunt3D.gd")
const HYDRO_GATE_RUN = preload("res://scripts/minigames/HydroGateRun3D.gd")
const ENERGY_SOURCE_SORT = preload("res://scripts/minigames/EnergySourceSort3D.gd")
const BATTERY_SHUTTLE = preload("res://scripts/minigames/BatteryShuttle3D.gd")
const SHARED_SCHOOL_BUS = preload("res://scripts/minigames/SharedSchoolBus3D.gd")
const HEAT_LEAK_DASH = preload("res://scripts/minigames/HeatLeakDash3D.gd")
const LEARNING_FEEDBACK = preload("res://scripts/minigames/MiniGameLearningFeedback.gd")
const MINIGAME_INPUT = preload("res://scripts/minigames/MiniGameInput.gd")
const PRACTICE = preload("res://scripts/minigames/MiniGamePractice.gd")
const GUIDE_PREVIEW = preload("res://scripts/ui/MiniGameGuidePreview.gd")
const DEMONSTRATION = preload("res://scripts/ui/MiniGameDemonstration.gd")

const STANDBY_DEVICES := [
	{"name": "꺼진 TV", "watt": 3, "waste": true},
	{"name": "충전 끝난 어댑터", "watt": 2, "waste": true},
	{"name": "대기 중 게임기", "watt": 5, "waste": true},
	{"name": "사용 중 냉장고", "watt": 45, "waste": false},
	{"name": "작동 중 공기청정기", "watt": 28, "waste": false},
	{"name": "빈 방 셋톱박스", "watt": 6, "waste": true},
	{"name": "켜진 공부방 LED", "watt": 9, "waste": false},
	{"name": "절전 멀티탭", "watt": 0, "waste": false},
	{"name": "잠든 프린터", "watt": 4, "waste": true},
	{"name": "사용 중 노트북", "watt": 35, "waste": false},
	{"name": "예약만 된 전자레인지", "watt": 3, "waste": true},
	{"name": "충전 중 전기자전거", "watt": 80, "waste": false}
]

var dimmer: ColorRect
var card: PanelContainer
var standalone_mode := false
var standalone_actions: HBoxContainer
var standalone_records_button: Button
@onready var round_fx := preload("res://scripts/ui/ArcadeRoundFX.gd").new()
var best_to_beat := -1
var touch_controls: HBoxContainer
var title_label: Label
var mode_label: Label
var objective_label: Label
var timer_label: Label
var timer_bar: ProgressBar
var score_label: Label
var goal_label: Label
var arena: VBoxContainer
var arena_panel: PanelContainer
var feedback_label: Label
var lesson_label: Label
var submission_label: Label

var guide_panel: PanelContainer
var guide_open := false
var round_started_locally := false
var guide_title_label: Label
var guide_badge_label: Label
var guide_objective_label: Label
var guide_controls_container: GridContainer
var guide_preview: Control
var guide_lesson_label: Label
var guide_tip_label: Label
var guide_rewards_label: Label
var guide_start_button: Button
var guide_practice_button: Button
var guide_demo_button: Button
var practice_actions: HBoxContainer
var practice_end_button: Button
var demo_replay_button: Button
var demo_practice_button: Button
var demonstration := DEMONSTRATION.new()
var practice_active := false
var practice_elapsed := 0.0
var practice_completed_at := -1.0
var practice_plan: RefCounted
var practice_arcade: Node
const HYDRO_PRACTICE_SECONDS := 30.0
var finishing_animation := false
var pending_results: Array = []

var active := false
var surface_enabled := true
var submitted := false
var game_data: Dictionary = {}
var game_id := ""
var round_id := -1
var duration := 30.0
var elapsed := 0.0
var simulation_elapsed := 0.0
var round_start_msec := 0
var round_pause_msec := -1
var hydro_submit_msec := -1
var score := 0
var correct := 0
var attempts := 0
var streak := 0
var best_streak := 0
var learning_counts: Dictionary = {}
var learning_snapshot: Dictionary = {}
var rng := RandomNumberGenerator.new()
var mode_tick := 0.0
var score_tick := 0.0

var primary_label: Label
var secondary_label: Label
var meter: ProgressBar
var solar_target := 0.5
var wind_lane := -1
var wind_window := 0.0
var grid_demand := 60
var grid_supply := 50
var solar_arcade: SubViewportContainer
var wind_arcade: SubViewportContainer
var grid_arcade: SubViewportContainer
var standby_arcade: SubViewportContainer
var hydro_arcade: SubViewportContainer
var sort_arcade: SubViewportContainer
var battery_arcade: SubViewportContainer
var commute_arcade: SubViewportContainer
var heat_arcade: SubViewportContainer

func _ready() -> void:
	_build_ui()
	round_fx.arena = arena_panel
	round_fx.timer = timer_bar
	round_fx.feedback = feedback_label
	add_child(round_fx)
	if standalone_mode:
		MiniGameRecords.records_changed.connect(_show_arcade_record)
	resized.connect(_fit_arcade_layout)
	_fit_arcade_layout()
	visible = false
	set_process(true)
	if GameManager:
		GameManager.minigame_started.connect(_on_minigame_started)
		GameManager.minigame_submission_changed.connect(_on_submission_changed)
		GameManager.minigame_finished.connect(_on_minigame_finished)
		GameManager.turn_changed.connect(_on_turn_changed)

func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	dimmer = ColorRect.new()
	dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color("03151fe8")
	dimmer.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dimmer)

	card = PanelContainer.new()
	card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card.offset_left = 18
	card.offset_top = 10
	card.offset_right = -18
	card.offset_bottom = -10
	card.add_theme_stylebox_override("panel", UI.padded_panel(Color("0b2833fc"), Color("42d6b0"), 12.0, 18))
	add_child(card)

	var content := VBoxContainer.new()
	content.name = "ContentBox"
	content.add_theme_constant_override("separation", 6)
	card.add_child(content)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	content.add_child(header)
	round_art.custom_minimum_size = Vector2(38,38)
	header.add_child(round_art)
	title_label = Label.new()
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.add_theme_font_size_override("font_size", 27)
	title_label.add_theme_color_override("font_color", Color("fff0a6"))
	header.add_child(title_label)
	mode_label = Label.new()
	mode_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	mode_label.add_theme_font_size_override("font_size", 16)
	mode_label.add_theme_color_override("font_color", Color("8fffe0"))
	header.add_child(mode_label)

	objective_label = Label.new()
	objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	objective_label.add_theme_font_size_override("font_size", 18)
	objective_label.add_theme_color_override("font_color", Color("d9f7f0"))
	content.add_child(objective_label)

	var status_row := HBoxContainer.new()
	status_row.name = "ClockRow"
	status_row.add_theme_constant_override("separation", 14)
	content.add_child(status_row)
	timer_label = Label.new()
	timer_label.custom_minimum_size = Vector2(92, 34)
	timer_label.add_theme_font_size_override("font_size", 22)
	status_row.add_child(timer_label)
	timer_bar = ProgressBar.new()
	timer_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	timer_bar.custom_minimum_size = Vector2(0, 14)
	timer_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	timer_bar.show_percentage = false
	timer_bar.max_value = 20.0
	timer_bar.add_theme_stylebox_override("background", UI.progress_background())
	timer_bar.add_theme_stylebox_override("fill", UI.progress_fill(UI.TEAL))
	status_row.add_child(timer_bar)
	round_fx.points_slot = Control.new()
	round_fx.points_slot.custom_minimum_size = Vector2(154,32)
	round_fx.points_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_row.add_child(round_fx.points_slot)
	score_label = Label.new()
	score_label.custom_minimum_size = Vector2(145, 34)
	score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	score_label.add_theme_font_size_override("font_size", 24)
	score_label.add_theme_color_override("font_color", Color("ffe06b"))
	status_row.add_child(score_label)
	status_row.add_child(demonstration)
	demonstration.hide()

	arena_panel = PanelContainer.new()
	arena_panel.custom_minimum_size = Vector2(0, 400)
	arena_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var arena_style := StyleBoxFlat.new()
	arena_style.bg_color = Color("071e28")
	arena_style.border_color = Color("235366")
	arena_style.set_border_width_all(2)
	arena_style.set_corner_radius_all(16)
	arena_style.content_margin_left = 8
	arena_style.content_margin_right = 8
	arena_style.content_margin_top = 8
	arena_style.content_margin_bottom = 8
	arena_panel.add_theme_stylebox_override("panel", arena_style)
	content.add_child(arena_panel)
	arena = VBoxContainer.new()
	arena.alignment = BoxContainer.ALIGNMENT_CENTER
	arena.add_theme_constant_override("separation", 12)
	arena_panel.add_child(arena)

	feedback_label = Label.new()
	feedback_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	feedback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	feedback_label.custom_minimum_size = Vector2(0, 22)
	feedback_label.add_theme_font_size_override("font_size", 17)
	feedback_label.add_theme_color_override("font_color", Color("a8d8dd"))
	content.add_child(feedback_label)

	lesson_label = Label.new()
	lesson_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lesson_label.add_theme_font_size_override("font_size", 15)
	lesson_label.add_theme_color_override("font_color", Color("a9c9cf"))
	content.add_child(lesson_label)
	goal_label = Label.new()
	goal_label.name = "GoalProgress"
	goal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	goal_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	goal_label.add_theme_font_size_override("font_size", 17)
	goal_label.add_theme_color_override("font_color", UI.GOLD)
	content.add_child(goal_label)

	submission_label = Label.new()
	submission_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	submission_label.add_theme_font_size_override("font_size", 15)
	submission_label.add_theme_color_override("font_color", Color("72d9c1"))
	content.add_child(submission_label)
	practice_actions = HBoxContainer.new()
	practice_actions.name = "PracticeActions"
	practice_actions.alignment = BoxContainer.ALIGNMENT_CENTER
	practice_actions.visible = false
	content.add_child(practice_actions)
	demo_replay_button = _make_button("다시 보기", UI.TEAL_DARK)
	demo_replay_button.custom_minimum_size = Vector2(120, 46)
	demo_replay_button.pressed.connect(_switch_from_demo.bind(true))
	practice_actions.add_child(demo_replay_button)
	demo_practice_button = _make_button("직접 연습", UI.TEAL_DARK)
	demo_practice_button.custom_minimum_size = Vector2(120, 46)
	demo_practice_button.pressed.connect(_switch_from_demo.bind(false))
	practice_actions.add_child(demo_practice_button)
	practice_end_button = _make_button("안내로", Color("287ca8"))
	# Space is a repeated gate action here, never a GUI button activation.
	# The keyboard exit remains Esc; this button is a pointer alternative.
	practice_end_button.focus_mode = Control.FOCUS_NONE
	practice_end_button.custom_minimum_size = Vector2(320, 44)
	practice_end_button.pressed.connect(_finish_practice)
	practice_actions.add_child(practice_end_button)
	_build_touch_controls(content)
	if standalone_mode:
		standalone_actions = HBoxContainer.new()
		standalone_actions.alignment = BoxContainer.ALIGNMENT_CENTER
		standalone_actions.add_theme_constant_override("separation", 16)
		standalone_actions.visible = false
		content.add_child(standalone_actions)
		var replay_button := _make_button("다시 플레이", Color("2a9b70"))
		UI.apply_primary_button(replay_button)
		replay_button.custom_minimum_size = Vector2(164, 52)
		replay_button.pressed.connect(func(): standalone_replay_requested.emit())
		standalone_actions.add_child(replay_button)
		standalone_records_button = _make_button("명예의 전당", UI.GOLD_DARK)
		UI.apply_secondary_button(standalone_records_button)
		standalone_records_button.custom_minimum_size = Vector2(160, 52)
		standalone_records_button.pressed.connect(func(): standalone_records_requested.emit())
		standalone_actions.add_child(standalone_records_button)
		var menu_button := _make_button("다른 미니게임", Color("287ca8"))
		UI.apply_secondary_button(menu_button)
		menu_button.custom_minimum_size = Vector2(164, 52)
		menu_button.pressed.connect(func(): standalone_menu_requested.emit())
		standalone_actions.add_child(menu_button)
	_build_guide_ui()

func _fit_arcade_layout() -> void:
	var narrow := size.y > size.x and size.x < 950
	# Side-view arenas need enough horizontal field of view to see the next
	# stop, lane, or reservoir. Reserve tall space for the instructions instead.
	var inset := maxf(10, (size.y - 1020) * 0.5) if narrow else 10.0
	dimmer.color = Color("071d27") if narrow else Color("03151fe8")
	card.offset_top = inset
	card.offset_bottom = -inset
	guide_heading.vertical = narrow
	guide_heading.add_theme_constant_override("separation", 4 if narrow else 12)
	guide_controls_container.columns = 1 if narrow else 2
	guide_start_button.custom_minimum_size.y = 80 if narrow else 48
	guide_practice_button.custom_minimum_size.y = 80 if narrow else 48
	guide_demo_button.custom_minimum_size.y = 80 if narrow else 48
	goal_label.add_theme_font_size_override("font_size", 23 if narrow else 17)
	feedback_label.add_theme_font_size_override("font_size", 22 if narrow else 17)
	guide_objective_label.add_theme_font_size_override("font_size", 24 if narrow else 18)
	guide_rewards_label.add_theme_font_size_override("font_size", 18 if narrow else 15)
	guide_title_label.add_theme_font_size_override("font_size", 32 if narrow else 26)
	var content := card.get_node("ContentBox") as VBoxContainer
	content.add_theme_constant_override("separation", 14 if narrow else 6)
	var current := _current_arcade()
	if narrow and is_instance_valid(current):
		arena_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		if current == commute_arcade:
			commute_arcade._update_camera_and_bus()

func _unhandled_input(event: InputEvent) -> void:
	if not surface_enabled or not is_visible_in_tree():
		return
	if visible and practice_active and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_finish_practice()
		return
	if not visible or not is_guide_open():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_T:
			get_viewport().set_input_as_handled()
			_start_practice(true)
			return
		if event.keycode == KEY_P:
			get_viewport().set_input_as_handled()
			_start_practice()
			return
		if event.keycode == KEY_SPACE or event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
			get_viewport().set_input_as_handled()
			if get_viewport().gui_get_focus_owner() == guide_practice_button:
				_start_practice()
			elif get_viewport().gui_get_focus_owner() == guide_demo_button:
				_start_practice(true)
			else:
				dismiss_guide()

func _build_touch_controls(parent: Control) -> void:
	touch_controls = HBoxContainer.new()
	touch_controls.name = "TouchControls"
	touch_controls.alignment = BoxContainer.ALIGNMENT_CENTER
	touch_controls.add_theme_constant_override("separation", 12)
	touch_controls.visible = false
	parent.add_child(touch_controls)
	for spec in [[KEY_A, "←"], [KEY_D, "→"], [KEY_W, "↑"], [KEY_S, "↓"], [KEY_SPACE, "동작"], [KEY_E, "닫기"]]:
		var holder := Control.new()
		holder.set_meta("input_key", int(spec[0]))
		holder.custom_minimum_size = Vector2(100, 88)
		holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		touch_controls.add_child(holder)
		var background := ColorRect.new()
		background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		background.color = Color("235366")
		background.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(background)
		var label := Label.new()
		label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		label.text = str(spec[1])
		label.add_theme_font_size_override("font_size", 26)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(label)
		var button := TouchScreenButton.new()
		button.name = "Touch_%d" % int(spec[0])
		var shape := RectangleShape2D.new()
		shape.size = holder.custom_minimum_size
		button.shape = shape
		button.position = holder.custom_minimum_size * 0.5
		holder.resized.connect(_fit_touch_button.bind(holder, button))
		button.pressed.connect(MINIGAME_INPUT.set_touch.bind(int(spec[0]), true))
		button.released.connect(MINIGAME_INPUT.set_touch.bind(int(spec[0]), false))
		holder.add_child(button)
		button.pressed.connect(func(): background.color = UI.TEAL_DARK)
		button.released.connect(func(): background.color = Color("235366"))

func _configure_touch_controls() -> void:
	var bindings: Dictionary = MINIGAME_INPUT.ACTION_KEYS.get(game_id, {})
	for holder in touch_controls.get_children():
		var key := int(holder.get_meta("input_key"))
		holder.visible = bindings.has(key)
		holder.get_child(1).text = str(bindings.get(key, ""))

func _fit_touch_button(holder: Control, button: TouchScreenButton) -> void:
	(button.shape as RectangleShape2D).size = holder.size
	button.position = holder.size * 0.5

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		MINIGAME_INPUT.release_all()
	elif what == NOTIFICATION_PAUSED and round_started_locally:
		round_pause_msec = Time.get_ticks_msec()
		MINIGAME_INPUT.release_all()
	elif what == NOTIFICATION_UNPAUSED and round_pause_msec >= 0:
		var paused_for := Time.get_ticks_msec() - round_pause_msec
		round_start_msec += paused_for
		if hydro_submit_msec >= 0:
			hydro_submit_msec += paused_for
		round_pause_msec = -1

func _exit_tree() -> void:
	MINIGAME_INPUT.release_all()
	_disconnect_practice()

func _process(delta: float) -> void:
	if not surface_enabled:
		return
	if finishing_animation:
		if is_instance_valid(commute_arcade):
			commute_arcade.call("advance_finish_animation", delta)
			if bool(commute_arcade.call("has_pending_finish_animation")):
				return
		finishing_animation = false
		if not pending_results.is_empty():
			var results := pending_results.duplicate(true)
			pending_results.clear()
			_on_minigame_finished(results)
		else:
			feedback_label.text = "모든 학생이 학교에 들어갔어요. 점수 제출 완료!"
		return
	if practice_active:
		practice_elapsed += delta
		var practice_seconds: float = PRACTICE.seconds_for(game_id)
		if not is_instance_valid(solar_arcade):
			_advance_arcade_simulation(minf(practice_seconds, practice_elapsed))
		if demonstration.visible:
			goal_label.text = MINIGAME_INPUT.hint(game_id, demonstration.hint)
			timer_label.text = "자동 시연"
			if practice_completed_at < 0.0 and (demonstration.finished or simulation_elapsed >= practice_seconds - 0.001):
				practice_completed_at = practice_elapsed
				_set_arcades_running(false)
				timer_label.text = "시연 마침"
				demo_practice_button.grab_focus()
			elif practice_completed_at >= 0.0:
				timer_label.text = "시연 마침"
			return
		var progress: Dictionary = practice_plan.progress(practice_arcade)
		var practice_steps := 4 if game_id == "hydro_gate" else 2
		goal_label.text = "조작 연습 %d/%d  |  %s" % [mini(practice_steps, int(progress.get("step", 0)) + 1), practice_steps, MINIGAME_INPUT.hint(game_id, str(progress.get("hint", "")))]
		if bool(progress.get("complete", false)):
			if practice_completed_at < 0.0:
				practice_completed_at = practice_elapsed
				_set_arcades_running(false)
				# The touch strip collapses at completion, resizing the viewport.
				# Keep drawing the two-second result without accepting input.
				practice_arcade.viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
			goal_label.add_theme_color_override("font_color", UI.SUCCESS)
			feedback_label.text = "연습 완료! 잠시 후 게임 안내로 돌아가요."
			if practice_elapsed - practice_completed_at >= 2.0:
				_finish_practice()
				return
		timer_label.text = "연습 %02d초" % ceili(maxf(0.0, practice_seconds - practice_elapsed))
		timer_bar.value = maxf(0.0, practice_seconds - practice_elapsed)
		if practice_elapsed >= practice_seconds:
			_finish_practice()
		return
	if not active or submitted or not round_started_locally:
		return
	# Rendering stalls must not turn a 30-second round into a longer competition.
	elapsed = maxf(elapsed + delta, float(Time.get_ticks_msec() - round_start_msec) / 1000.0)
	if not standalone_mode and NetworkManager.is_online and NetworkManager.is_host:
		elapsed = maxf(elapsed, duration - clampf(GameManager.minigame_time_remaining - GameManager.MINIGAME_SUBMISSION_GRACE_SECONDS, 0.0, duration))
	var remaining := maxf(0.0, duration - elapsed)
	round_fx.clock_changed(ceili(remaining))
	timer_label.text = "%02d초" % ceili(remaining)
	timer_bar.value = remaining
	if remaining <= 5.0:
		timer_label.add_theme_color_override("font_color", Color("ff826e"))
	else:
		timer_label.add_theme_color_override("font_color", Color("f5f7da"))
	if not is_instance_valid(solar_arcade):
		_advance_arcade_simulation(minf(duration, elapsed))
	_update_mode(delta)
	if is_instance_valid(grid_arcade) and grid_arcade.has_method("get_balance_score"):
		score = int(grid_arcade.call("get_balance_score"))
		_refresh_score()
	_refresh_goal_progress()
	if elapsed >= duration or (hydro_submit_msec >= 0 and Time.get_ticks_msec() >= hydro_submit_msec):
		# Solar CharacterBody3D must complete its last step inside the physics callback.
		if is_instance_valid(solar_arcade) and simulation_elapsed < duration - 0.00001:
			return
		_submit_score()

func _physics_process(_delta: float) -> void:
	if practice_active and is_instance_valid(solar_arcade):
		_advance_arcade_simulation(minf(PRACTICE.seconds_for(game_id), practice_elapsed))
		return
	if not active or submitted or not round_started_locally or not is_instance_valid(solar_arcade):
		return
	var clock_time := maxf(elapsed, float(Time.get_ticks_msec() - round_start_msec) / 1000.0)
	_advance_arcade_simulation(minf(duration, clock_time))

func _advance_arcade_simulation(target_time: float) -> void:
	# Render FPS must not change weather, water flow, scoring ticks or distance travelled.
	# Solar's move_and_slide is called only from _physics_process, at the physics step.
	var arcades := [solar_arcade, wind_arcade, grid_arcade, standby_arcade,
		hydro_arcade, sort_arcade, battery_arcade, commute_arcade, heat_arcade]
	var step_size := get_physics_process_delta_time() if is_instance_valid(solar_arcade) else 1.0 / 60.0
	step_size = maxf(0.001, step_size)
	while target_time - simulation_elapsed >= step_size - 0.000001:
		if demonstration.visible and (demonstration.finished or practice_completed_at >= 0.0):
			break
		simulation_elapsed += step_size
		for arcade in arcades:
			if is_instance_valid(arcade):
				var tick := &"_physics_process" if arcade == solar_arcade else &"_process"
				if demonstration.visible:
					demonstration.advance(arcade, tick, step_size, simulation_elapsed)
				else:
					arcade.call(tick, step_size)

func _on_minigame_started(data: Dictionary) -> void:
	if not surface_enabled:
		return
	_disconnect_practice()
	MINIGAME_INPUT.release_all()
	finishing_animation = false
	pending_results.clear()
	practice_active = false
	practice_actions.visible = false
	game_data = data.duplicate(true)
	game_id = str(game_data.get("id", "solar_align"))
	timer_bar.get_parent().show()
	round_art.setup(game_id)
	guide_art.setup(game_id)
	var accent := round_art.hue
	card.add_theme_stylebox_override("panel", UI.padded_panel(Color("091a2d"),Color(accent,0.68),12.0,18))
	guide_panel.add_theme_stylebox_override("panel",UI.padded_panel(Color("0d2138"),Color("193554"),10.0,14))
	arena_panel.get_theme_stylebox("panel").bg_color = Color("061427")
	arena_panel.get_theme_stylebox("panel").border_color = Color(ART.PALETTES[game_id][1])
	timer_bar.add_theme_stylebox_override("fill",UI.progress_fill(accent))
	title_label.add_theme_color_override("font_color",Color.WHITE)
	guide_title_label.add_theme_color_override("font_color",Color.WHITE)
	guide_objective_label.add_theme_color_override("font_color",accent.lightened(0.4))
	feedback_label.add_theme_stylebox_override("normal",UI.padded_panel(Color("142d46"),Color("142d46"),4.0,8))
	feedback_label.add_theme_color_override("font_color",Color("daefff"))
	lesson_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	submission_label.show()
	objective_label.hide()
	lesson_label.hide()
	goal_label.show()
	arena.add_theme_constant_override("separation",8)
	round_fx.reset(accent)
	if standalone_mode:
		var history := MiniGameRecords.get_board(game_id)
		best_to_beat = int(history.personal_best) if history.has_personal_best else -1
	_configure_touch_controls()
	round_id = int(game_data.get("round_id", -1))
	duration = float(game_data.get("duration", 30.0))
	elapsed = 0.0
	simulation_elapsed = 0.0
	round_start_msec = 0
	round_pause_msec = -1
	hydro_submit_msec = -1
	score = 0
	correct = 0
	attempts = 0
	streak = 0
	best_streak = 0
	learning_counts.clear()
	learning_snapshot.clear()
	round_started_locally = false
	mode_tick = 0.0
	score_tick = 0.0
	submitted = false
	active = true
	if is_instance_valid(standalone_actions):
		standalone_actions.visible = false
	# 순위 경쟁은 같은 문제 순서와 환경에서 진행합니다. 캐릭터 외형만 플레이어마다 다릅니다.
	rng.seed = int(game_data.get("seed", 1))
	visible = true
	title_label.text = str(game_data.get("title", "에너지 미니게임"))
	mode_label.text = "%d초 · 전원 동시 도전" % int(duration)
	if standalone_mode and best_to_beat >= 0:
		mode_label.text = "내 최고  %d점" % best_to_beat
	objective_label.text = "목표  |  " + str(game_data.get("objective", "제한시간 안에 최고 점수에 도전하세요."))
	lesson_label.text = "에너지 원리  |  " + str(game_data.get("lesson", ""))
	timer_bar.max_value = duration
	timer_bar.value = duration
	timer_label.text = "%02d초" % ceili(duration)
	timer_label.add_theme_color_override("font_color", Color("f5f7da"))
	feedback_label.text = "게임 방법을 확인하고 시작 버튼을 누르세요."
	submission_label.text = "모두 끝나면 점수와 순위를 확인해요."
	_refresh_score()
	_build_mode()
	_refresh_goal_progress()
	_show_guide_popup()

func _on_submission_changed(state: Dictionary) -> void:
	if not surface_enabled or not visible or int((state.get("game", {}) as Dictionary).get("round_id", -2)) != round_id:
		return
	var phase := str((state.get("game", {}) as Dictionary).get("phase", ""))
	if phase == "ready":
		var ready_count := int(state.get("ready_count", 0))
		var player_count := int(state.get("player_count", 4))
		var guide_seconds := ceili(float(state.get("guide_remaining", 0.0)))
		if practice_active:
			if NetworkManager.is_online:
				submission_label.text = "%d초 뒤 모두 함께 시작해요." % guide_seconds
		elif is_guide_open():
			guide_badge_label.text = "게임 방법 · %d명 준비 · %d초 뒤 자동 시작" % [ready_count, guide_seconds]
			if GameManager.guided_tutorial_active:
				guide_badge_label.text = "튜토리얼 · 준비 버튼을 누르면 시작해요"
		else:
			feedback_label.text = "준비 완료! 다른 플레이어를 기다리는 중…"
			submission_label.text = "준비 %d / %d명 · %d초 뒤 자동 시작" % [ready_count, player_count, guide_seconds]
		return
	if phase == "countdown":
		if practice_active:
			_finish_practice()
		var countdown := maxi(1, ceili(float(state.get("countdown_remaining", 0.0))))
		round_fx.show_count(countdown)
		if is_guide_open():
			guide_badge_label.text = "다 함께 %d초 후 시작!" % countdown
		else:
			timer_label.text = "%d초 후" % countdown
			feedback_label.text = "모두 준비 완료! %d초 후 동시에 시작합니다." % countdown
			submission_label.text = "카운트다운이 끝나면 조작할 수 있어요."
		return
	if phase == "playing" and not round_started_locally and active and not submitted:
		_begin_local_round()
	if phase == "playing" and round_started_locally:
		var authoritative_elapsed := duration - clampf(float(state.get("time_remaining", duration + GameManager.MINIGAME_SUBMISSION_GRACE_SECONDS)) - GameManager.MINIGAME_SUBMISSION_GRACE_SECONDS, 0.0, duration)
		elapsed = maxf(elapsed, authoritative_elapsed)
		round_start_msec = mini(round_start_msec, Time.get_ticks_msec() - roundi(elapsed * 1000.0))
	submission_label.text = "점수 제출 %d / %d명%s" % [int(state.get("submitted_count", 0)), int(state.get("player_count", 4)), "  ·  내 점수 제출 완료" if submitted else ""]

func _begin_local_round() -> void:
	if is_instance_valid(guide_preview):
		guide_preview.call("clear")
	if round_started_locally or not active or submitted:
		return
	# A host timeout/reconnect can start the round while a player is practicing.
	# Reset the same seed and discard every practice action before competition.
	if practice_active:
		_finish_practice(false)
	round_started_locally = true
	round_fx.start_round()
	timer_label.text = "%02d초" % ceili(duration)
	submission_label.visible = not standalone_mode
	round_start_msec = Time.get_ticks_msec()
	round_pause_msec = -1
	objective_label.visible = false
	lesson_label.visible = false
	goal_label.visible = true
	guide_open = false
	if is_instance_valid(guide_panel):
		guide_panel.visible = false
	var content_node := card.find_child("ContentBox", false, false)
	if is_instance_valid(content_node):
		content_node.visible = true
	elapsed = 0.0
	simulation_elapsed = 0.0
	_set_arcades_running(true)
	feedback_label.text = "게임 시작! 조건을 보고 알맞게 선택해요."

func _on_minigame_finished(results: Array) -> void:
	if is_instance_valid(guide_preview):
		guide_preview.call("clear")
	if not visible:
		return
	round_fx.reset()
	# A reconnect can deliver results without the intervening playing state.
	# Practice passengers and their entrance animation are never round results.
	if practice_active:
		_finish_practice(false)
	if finishing_animation:
		pending_results = results.duplicate(true)
		return
	# A delayed browser can receive the host's final results before its own
	# score callback. Finish the already-started entrance even in that order.
	if is_instance_valid(commute_arcade) and bool(commute_arcade.call("has_pending_finish_animation")):
		if learning_snapshot.is_empty():
			learning_snapshot = _learning_metrics_snapshot()
		for entry_variant in results:
			var entry: Dictionary = entry_variant
			if int(entry.get("player_idx", -1)) == _local_player_index():
				score = int(entry.get("score", 0))
				_refresh_score()
				break
		active = false
		submitted = true
		round_started_locally = false
		_set_arcades_running(false)
		finishing_animation = bool(commute_arcade.call("begin_finish_animation"))
		if finishing_animation:
			pending_results = results.duplicate(true)
			timer_label.text = "하차 중"
			timer_bar.value = 0
			feedback_label.text = "점수 집계 완료! 학생들이 학교에 들어가는 중이에요."
			return
	if is_instance_valid(guide_panel):
		guide_panel.visible = false
	var content_node := card.find_child("ContentBox", false, false)
	if is_instance_valid(content_node):
		content_node.visible = true
	guide_open = false
	round_started_locally = false
	active = false
	submitted = true
	_set_arcades_running(false)
	if learning_snapshot.is_empty():
		learning_snapshot = _learning_metrics_snapshot()
	var learning_report: Dictionary = LEARNING_FEEDBACK.result_lines(game_id, learning_snapshot)
	for entry_variant in results:
		var entry: Dictionary = entry_variant
		if int(entry.get("player_idx", -1)) == _local_player_index():
			score = int(entry.get("score", 0))
			_refresh_score()
			break
	_build_results(results)
	timer_bar.get_parent().hide()
	mode_label.text = "이번 판 결과"
	submission_label.show()
	objective_label.visible = false
	lesson_label.visible = true
	goal_label.visible = false
	timer_label.text = "종료"
	timer_bar.value = 0
	lesson_label.text = "내 플레이  |  " + str(learning_report.get("evidence", ""))
	feedback_label.text = str(learning_report.get("next_action", ""))
	feedback_label.add_theme_color_override("font_color", Color("83f2b6"))
	if standalone_mode:
		if is_instance_valid(standalone_actions):
			standalone_actions.visible = true
			standalone_actions.get_child(0).grab_focus.call_deferred()
		_show_arcade_record(game_id, MiniGameRecords.get_board(game_id))
		return
	var team: Dictionary = GameManager.active_minigame.get("team_goal_result", {})
	if not team.is_empty():
		var part_name: String = GameManager.ITEM_DEFINITIONS[team["part"]]["name"]
		submission_label.text = ("모둠 목표 달성! 공동 부품 %s +1" % part_name) if team["awarded"] else ("모둠 목표 행동 %d명 / 필요한 %d명 · 다음 기회에 함께 도전해요." % [team["reached"], team["required"]])
	else:
		submission_label.text = "잠시 후 보드 게임이 이어집니다."
	var finished_round := round_id
	get_tree().create_timer(GameManager.MINIGAME_RESULTS_SECONDS - 0.2, false).timeout.connect(func():
		if round_id == finished_round and not active:
			visible = false
	)

func _show_arcade_record(id: String, state: Dictionary) -> void:
	if id != game_id or not is_instance_valid(standalone_actions) or not standalone_actions.visible:
		return
	if not state.get("has_personal_best", false):
		submission_label.text = "직접 조작해 한 판을 끝내면 명예의 전당에 기록돼요."
		return
	submission_label.text = "내 최고 기록  %d점" % int(state.personal_best)
	if score == int(state.personal_best) and score > best_to_beat:
		submission_label.text = ("첫 기록  %d점" if best_to_beat < 0 else "개인 최고 기록 경신!  %d점") % score
	if state.get("scope", "") == "shared" and int(state.personal_rank) > 0:
		submission_label.text += "  ·  전체 %d위 (%d점)" % [int(state.personal_rank), int(state.shared_best)]

func _on_turn_changed(_player_idx: int) -> void:
	if not active and not standalone_mode:
		visible = false

func cancel_minigame() -> void:
	round_fx.reset()
	if is_instance_valid(guide_preview):
		guide_preview.call("clear")
	_disconnect_practice()
	finishing_animation = false
	pending_results.clear()
	practice_active = false
	practice_actions.visible = false
	_set_arcades_running(false)
	if is_instance_valid(guide_panel):
		guide_panel.visible = false
	var content_node := card.find_child("ContentBox", false, false)
	if is_instance_valid(content_node):
		content_node.visible = true
	guide_open = false
	active = false
	submitted = false
	visible = false

func set_surface_enabled(value: bool) -> void:
	surface_enabled = value
	if not value:
		cancel_minigame()

func restore_online_round() -> void:
	if not surface_enabled:
		return
	var restored: Dictionary = GameManager.active_minigame
	if restored.is_empty():
		cancel_minigame()
		return
	visible = true
	if int(restored.get("round_id", -1)) != round_id:
		_on_minigame_started(restored)
	if str(restored.get("phase", "")) == "results":
		_on_minigame_finished(restored.get("results", []))
		return
	var local_idx := _local_player_index()
	if str(restored.get("phase", "")) == "ready" and not is_guide_open() and not practice_active and not GameManager.minigame_ready_players.has(local_idx):
		GameManager.start_minigame_action(local_idx, round_id)
	if GameManager.minigame_scores.has(local_idx):
		submitted = true
		active = false
		_set_arcades_running(false)
	elif submitted and str(restored.get("phase", "")) == "playing":
		# A score sent just before the outage may not have reached the host.
		GameManager.submit_minigame_score(local_idx, score, _submission_stats(), round_id)
	_on_submission_changed(GameManager.get_minigame_state())

func _set_arcades_running(running_state: bool) -> void:
	if not running_state:
		MINIGAME_INPUT.release_all()
	else:
		get_viewport().gui_release_focus()
	if is_instance_valid(touch_controls):
		touch_controls.visible = running_state and not demonstration.visible and MINIGAME_INPUT.uses_touch()
		arena_panel.custom_minimum_size.y = 290 if touch_controls.visible else 324
	var arcades := [
		solar_arcade, wind_arcade, grid_arcade, standby_arcade,
		hydro_arcade, sort_arcade, battery_arcade, commute_arcade, heat_arcade
	]
	for arc in arcades:
		if is_instance_valid(arc):
			# The modal owns the shared simulation clock; children must not run twice.
			arc.set_process(false)
			arc.set_physics_process(false)
			arc.custom_minimum_size.y = 274 if touch_controls.visible else 308
			if arc.has_method("set_running"):
				arc.call("set_running", running_state)
			elif "running" in arc:
				arc.set("running", running_state)

func _build_guide_ui() -> void:
	guide_panel = PanelContainer.new()
	guide_panel.name = "GuidePanel"
	guide_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	guide_panel.add_theme_stylebox_override("panel", UI.padded_panel(Color("102c38fc"), UI.TEAL_DARK, 16.0, 18))
	guide_panel.visible = false
	card.add_child(guide_panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 7)
	guide_panel.add_child(content)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	content.add_child(guide_heading)
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	guide_heading.add_child(header)
	guide_art.custom_minimum_size = Vector2(48,48)
	header.add_child(guide_art)
	guide_title_label = Label.new()
	guide_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	guide_title_label.add_theme_font_size_override("font_size", 26)
	guide_title_label.add_theme_color_override("font_color", UI.GOLD)
	header.add_child(guide_title_label)
	# Let the title and the actions wrap as two groups on a phone. The
	# dynamically changing readiness text must not grow the full dialog.
	var options := HBoxContainer.new()
	options.add_theme_constant_override("separation",10)
	guide_heading.add_child(options)
	guide_badge_label = Label.new()
	guide_badge_label.add_theme_font_size_override("font_size", 16)
	guide_badge_label.add_theme_color_override("font_color", UI.TEXT_MUTED)
	guide_badge_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	options.add_child(guide_badge_label)
	calm.text = "효과 줄이기"
	calm.custom_minimum_size.y = 44
	calm.add_theme_font_size_override("font_size",16)
	calm.set_pressed_no_signal(MOTION.motion_limited())
	calm.toggled.connect(_toggle_motion)
	options.add_child(calm)
	if standalone_mode:
		var back := _make_button("종목 선택", UI.TEAL_DARK)
		back.custom_minimum_size = Vector2(112, 48)
		back.pressed.connect(func(): standalone_menu_requested.emit())
		options.add_child(back)
	guide_objective_label = Label.new()
	guide_objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	guide_objective_label.add_theme_font_size_override("font_size", 18)
	guide_objective_label.add_theme_color_override("font_color", UI.TEXT)
	content.add_child(guide_objective_label)
	guide_preview = GUIDE_PREVIEW.new()
	content.add_child(guide_preview)
	guide_controls_container = GridContainer.new()
	guide_controls_container.columns = 2
	guide_controls_container.add_theme_constant_override("h_separation", 22)
	guide_controls_container.add_theme_constant_override("v_separation", 3)
	content.add_child(guide_controls_container)
	# Retain these fields for callers that inspect guide content, without adding
	# explanation panels that repeat the scene's cause and effect.
	guide_lesson_label = Label.new()
	guide_lesson_label.hide()
	content.add_child(guide_lesson_label)
	guide_tip_label = Label.new()
	guide_tip_label.hide()
	content.add_child(guide_tip_label)
	guide_rewards_label = Label.new()
	guide_rewards_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	guide_rewards_label.add_theme_font_size_override("font_size", 13)
	guide_rewards_label.add_theme_color_override("font_color", UI.TEXT_MUTED)
	content.add_child(guide_rewards_label)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	content.add_child(footer)
	guide_demo_button = Button.new()
	guide_demo_button.text = "자동 시연"
	guide_demo_button.custom_minimum_size = Vector2(0, 48)
	guide_demo_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	guide_demo_button.pressed.connect(_start_practice.bind(true))
	UI.apply_secondary_button(guide_demo_button)
	footer.add_child(guide_demo_button)
	guide_practice_button = Button.new()
	guide_practice_button.text = "직접 연습 (P)"
	guide_practice_button.custom_minimum_size = Vector2(0, 48)
	guide_practice_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	guide_practice_button.add_theme_font_size_override("font_size", 18)
	guide_practice_button.pressed.connect(_start_practice)
	UI.apply_secondary_button(guide_practice_button)
	footer.add_child(guide_practice_button)
	guide_start_button = Button.new()
	guide_start_button.text = "준비 완료  (Space / Enter)"
	guide_start_button.custom_minimum_size = Vector2(0, 48)
	guide_start_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	guide_start_button.add_theme_font_size_override("font_size", 20)
	guide_start_button.pressed.connect(dismiss_guide)
	UI.apply_primary_button(guide_start_button)
	footer.add_child(guide_start_button)

func _make_guide_section(title: String, color: Color) -> PanelContainer:
	var section_panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("0a2530d9")
	style.border_color = Color("1f4e5e")
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	section_panel.add_theme_stylebox_override("panel", style)

	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 6)
	section_panel.add_child(inner)

	var title_lbl := Label.new()
	title_lbl.text = title
	title_lbl.add_theme_font_size_override("font_size", 16)
	title_lbl.add_theme_color_override("font_color", color)
	inner.add_child(title_lbl)

	return section_panel

func _populate_guide_content() -> void:
	if not is_instance_valid(guide_panel):
		return
	var title := str(game_data.get("title", "에너지 미니게임"))
	var duration_val := int(game_data.get("duration", 30))
	guide_title_label.text = title
	guide_demo_button.text = "자동 시연" if MINIGAME_INPUT.uses_touch() else "자동 시연 (T)"
	guide_start_button.text = "준비 완료" if MINIGAME_INPUT.uses_touch() or size.y > size.x else "준비 완료  (Space / Enter)"
	guide_practice_button.text = "직접 연습" if MINIGAME_INPUT.uses_touch() else "직접 연습 (P)"
	guide_badge_label.text = "게임 방법 · %d초" % duration_val
	guide_objective_label.text = str(GUIDE_PREVIEW.OBJECTIVES.get(game_id, game_data.get("objective", "제한시간 안에 최고 점수를 달성하세요.")))
	guide_lesson_label.text = str(game_data.get("lesson", ""))
	guide_tip_label.text = str(game_data.get("tip", ""))
	guide_practice_button.visible = true
	guide_rewards_label.text = "%s · 성공 시 순위 보너스 20 / 10 / 5 / 1 · 같은 점수는 공동 순위" % LEARNING_FEEDBACK.goal_requirement(game_id)
	if bool(game_data.get("board_round", false)):
		var part: String = GameManager.MINIGAME_TEAM_PARTS[game_id]
		guide_rewards_label.text = "%s · %d명 달성 시 공동 부품 %s +1 · 개인 순위 20/10/5/1" % [LEARNING_FEEDBACK.goal_requirement(game_id), GameManager.team_goal_required(), GameManager.ITEM_DEFINITIONS[part]["name"]]

	for child in guide_controls_container.get_children():
		guide_controls_container.remove_child(child)
		child.queue_free()

	var controls: Array = game_data.get("controls", [])
	if controls.is_empty():
		var hint := str(game_data.get("input_hint", "키보드로 조작하세요."))
		var row := _create_control_row("기본 조작", hint)
		guide_controls_container.add_child(row)
	else:
		for item in controls:
			if item is Dictionary:
				var key_str := MINIGAME_INPUT.hint(game_id, str(item.get("key", "")))
				var action_str := str(item.get("action", ""))
				var row := _create_control_row(key_str, action_str)
				guide_controls_container.add_child(row)

func _create_control_row(key_text: String, action_text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 8)

	var key_badge := PanelContainer.new()
	var key_style := StyleBoxFlat.new()
	key_style.bg_color = Color("1b3756")
	key_style.border_color = Color(guide_art.hue,0.72)
	key_style.set_border_width_all(1)
	key_style.border_width_bottom = 3
	key_style.set_corner_radius_all(6)
	key_style.content_margin_left = 12
	key_style.content_margin_right = 12
	key_style.content_margin_top = 4
	key_style.content_margin_bottom = 4
	key_badge.add_theme_stylebox_override("panel", key_style)
	row.add_child(key_badge)

	var key_lbl := Label.new()
	key_lbl.text = key_text
	key_lbl.add_theme_font_size_override("font_size", 22 if size.y > size.x else 16)
	key_lbl.add_theme_color_override("font_color", Color("ffffff"))
	key_badge.add_child(key_lbl)

	var arrow_lbl := Label.new()
	arrow_lbl.text = "→"
	arrow_lbl.add_theme_font_size_override("font_size", 14)
	arrow_lbl.add_theme_color_override("font_color", Color("5fb5a6"))
	row.add_child(arrow_lbl)

	var action_lbl := Label.new()
	action_lbl.text = action_text
	action_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	action_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	action_lbl.add_theme_font_size_override("font_size", 21 if size.y > size.x else 16)
	action_lbl.add_theme_color_override("font_color", Color("d5f1ed"))
	row.add_child(action_lbl)

	return row

func _show_guide_popup() -> void:
	guide_open = true
	elapsed = 0.0
	_set_arcades_running(false)
	var content_node := card.find_child("ContentBox", false, false)
	if is_instance_valid(content_node):
		content_node.visible = false
	_populate_guide_content()
	var current := _current_arcade()
	if is_instance_valid(current):
		var local_index := _local_player_index()
		var player_data: Dictionary = GameManager.players[local_index] if local_index >= 0 and local_index < GameManager.players.size() else {}
		guide_preview.call("configure", current.get_script(), game_id, player_data, 20260921)
	_apply_motion_preference()
	if is_instance_valid(guide_panel):
		guide_panel.visible = true
	if is_instance_valid(guide_start_button):
		guide_start_button.grab_focus()
	feedback_label.text = "게임 방법을 확인하고 시작 버튼을 누르세요."

func dismiss_guide() -> void:
	if not guide_open or practice_active:
		return
	guide_preview.call("clear")
	guide_open = false
	if is_instance_valid(guide_panel):
		guide_panel.visible = false
	var content_node := card.find_child("ContentBox", false, false)
	if is_instance_valid(content_node):
		content_node.visible = true
	feedback_label.text = "준비 완료! 모두 함께 시작할 때까지 기다리세요."
	if GameManager:
		GameManager.start_minigame_action(_local_player_index(), round_id)
		if int(GameManager.active_minigame.get("round_id", -1)) == round_id:
			_on_submission_changed(GameManager.get_minigame_state())

func is_guide_open() -> bool:
	return guide_open and is_instance_valid(guide_panel) and guide_panel.visible

func _start_hydro_practice() -> void:
	# Kept for the existing hydro entry point and older practice links/tests.
	_start_practice()

func _start_practice(automatic: bool = false) -> void:
	if not guide_open or practice_active or round_started_locally or not active:
		return
	guide_preview.call("clear")
	practice_arcade = _current_arcade()
	if not is_instance_valid(practice_arcade):
		return
	practice_plan = PRACTICE.new(game_id)
	practice_arcade.connect("arcade_event", _on_practice_event)
	GameManager.set_local_minigame_practice(round_id, true)
	practice_active = true
	round_fx.points_slot.hide()
	mode_label.text = "조작 연습"
	practice_elapsed = 0.0
	practice_completed_at = -1.0
	simulation_elapsed = 0.0
	guide_panel.visible = false
	card.find_child("ContentBox", false, false).visible = true
	objective_label.visible = false
	lesson_label.visible = false
	goal_label.visible = true
	goal_label.text = "조작 연습  |  " + MINIGAME_INPUT.hint(game_id, str(practice_plan.progress(practice_arcade).get("hint", "")))
	goal_label.add_theme_color_override("font_color", UI.GOLD)
	practice_actions.visible = true
	timer_bar.max_value = PRACTICE.seconds_for(game_id)
	timer_bar.value = timer_bar.max_value
	timer_label.add_theme_color_override("font_color", UI.TEXT)
	score_label.text = "점수 없는 연습"
	feedback_label.text = "안내에 따라 조작해 보세요."
	submission_label.text = "한 단계씩 직접 해봐요" if MINIGAME_INPUT.uses_touch() else "Esc로 안내로 돌아가기"
	if game_id == "hydro_gate":
		hydro_arcade.call("set_practice_mode", true)
	demo_replay_button.visible = automatic
	demo_practice_button.visible = automatic
	practice_end_button.text = "안내로" if automatic else ("연습 마치기 · 안내로" if MINIGAME_INPUT.uses_touch() else "연습 마치기 · 안내로 (Esc)")
	practice_end_button.focus_mode = Control.FOCUS_ALL if automatic else Control.FOCUS_NONE
	practice_end_button.custom_minimum_size.x = 120 if automatic else 320
	if automatic:
		if practice_arcade.has_method("setup_tutorial_demo"):
			practice_arcade.call("setup_tutorial_demo")
		demonstration.begin(game_id)
		timer_bar.hide()
		score_label.hide()
		mode_label.text = "튜토리얼"
		timer_label.text = "자동 시연"
		feedback_label.text = ""
		submission_label.text = ""
	_set_arcades_running(true)
	if NetworkManager.is_online:
		_on_submission_changed(GameManager.get_minigame_state())

func _switch_from_demo(automatic: bool) -> void:
	if demonstration.visible:
		_finish_practice(false)
		_start_practice(automatic)

func _finish_hydro_practice(show_guide: bool = true) -> void:
	_finish_practice(show_guide)

func _finish_practice(show_guide: bool = true) -> void:
	if not practice_active:
		return
	_disconnect_practice()
	practice_active = false
	practice_completed_at = -1.0
	round_fx.reset(round_art.hue)
	mode_label.text = "%d초 · 전원 동시 도전" % int(duration)
	practice_actions.visible = false
	_set_arcades_running(false)
	var local_idx := _local_player_index()
	var player_data: Dictionary = GameManager.players[local_idx] if local_idx >= 0 and local_idx < GameManager.players.size() else {}
	if game_id == "hydro_gate":
		hydro_arcade.call("setup", player_data, int(game_data.get("seed", 1)))
	else:
		# A fresh arcade resets every phase, obstacle, held key and animation too.
		# Some setup methods only initialise the first phase on a newly made node.
		_build_mode()
	_set_arcades_running(false)
	simulation_elapsed = 0.0
	elapsed = 0.0
	timer_bar.max_value = duration
	timer_bar.value = duration
	timer_label.text = "%02d초" % ceili(duration)
	_refresh_score()
	_refresh_goal_progress()
	if show_guide:
		_show_guide_popup()

func _current_arcade() -> Node:
	for arcade in [solar_arcade, wind_arcade, grid_arcade, standby_arcade, hydro_arcade, sort_arcade, battery_arcade, commute_arcade, heat_arcade]:
		if is_instance_valid(arcade):
			return arcade
	return null

func _disconnect_practice() -> void:
	if is_instance_valid(demonstration):
		demonstration.hide()
	if is_instance_valid(timer_bar):
		timer_bar.show()
		round_fx.points_slot.show()
		score_label.show()
	if is_instance_valid(practice_arcade) and practice_arcade.is_connected("arcade_event", _on_practice_event):
		practice_arcade.disconnect("arcade_event", _on_practice_event)
	practice_arcade = null
	practice_plan = null
	GameManager.set_local_minigame_practice(round_id, false)

func _on_practice_event(points: int, success: bool, message: String, count_correct: bool) -> void:
	if not practice_active:
		return
	practice_plan.record(points, success, count_correct, practice_arcade)
	round_fx.judgement(success)
	feedback_label.text = message
	feedback_label.add_theme_color_override("font_color", UI.SUCCESS if success else UI.GOLD)

func _toggle_motion(value: bool) -> void:
	MOTION.preference = int(value)
	_apply_motion_preference()

func _apply_motion_preference() -> void:
	var limited := MOTION.motion_limited()
	calm.set_pressed_no_signal(limited)
	round_fx.reduced_motion = limited
	for scene in [_current_arcade(),guide_preview.arcade]:
		if not is_instance_valid(scene): continue
		var layer := scene.get_node_or_null("WorldMotion") as MOTION
		if is_instance_valid(layer):
			layer.reduced = limited
		var flash: Variant = scene.get("flash")
		if flash is ColorRect: flash.modulate.a = 0 if limited else 1

func _build_mode() -> void:
	_clear_arena()
	match game_id:
		"solar_align": _build_solar_align()
		"wind_rhythm": _build_wind_rhythm()
		"grid_balance": _build_grid_balance()
		"standby_hunt": _build_standby_hunt()
		"hydro_gate": _build_hydro_gate()
		"energy_sort": _build_energy_sort()
		"battery_relay": _build_battery_relay()
		"eco_commute": _build_eco_commute()
		"heat_leak": _build_heat_leak()
		_: _build_solar_align()
	_apply_motion_preference()

func _clear_arena() -> void:
	finishing_animation = false
	pending_results.clear()
	if is_instance_valid(solar_arcade) and solar_arcade.has_method("set_running"):
		solar_arcade.call("set_running", false)
	if is_instance_valid(wind_arcade) and wind_arcade.has_method("set_running"):
		wind_arcade.call("set_running", false)
	if is_instance_valid(grid_arcade) and grid_arcade.has_method("set_running"):
		grid_arcade.call("set_running", false)
	if is_instance_valid(standby_arcade) and standby_arcade.has_method("set_running"):
		standby_arcade.call("set_running", false)
	if is_instance_valid(hydro_arcade) and hydro_arcade.has_method("set_running"):
		hydro_arcade.call("set_running", false)
	if is_instance_valid(sort_arcade) and sort_arcade.has_method("set_running"):
		sort_arcade.call("set_running", false)
	if is_instance_valid(battery_arcade) and battery_arcade.has_method("set_running"):
		battery_arcade.call("set_running", false)
	if is_instance_valid(commute_arcade) and commute_arcade.has_method("set_running"):
		commute_arcade.call("set_running", false)
	if is_instance_valid(heat_arcade) and heat_arcade.has_method("set_running"):
		heat_arcade.call("set_running", false)
	solar_arcade = null
	wind_arcade = null
	grid_arcade = null
	standby_arcade = null
	hydro_arcade = null
	sort_arcade = null
	battery_arcade = null
	commute_arcade = null
	heat_arcade = null
	for child in arena.get_children():
		arena.remove_child(child)
		child.queue_free()
	primary_label = null
	secondary_label = null
	meter = null

func _build_solar_align() -> void:
	solar_arcade = SOLAR_PANEL_DASH.new()
	solar_arcade.arcade_event.connect(_on_solar_arcade_event)
	arena.add_child(solar_arcade)
	var local_idx := _local_player_index()
	var player_data: Dictionary = GameManager.players[local_idx] if local_idx >= 0 and local_idx < GameManager.players.size() else {}
	solar_arcade.call("setup", player_data, int(game_data.get("seed", 1)))

func _on_solar_arcade_event(points: int, success: bool, message: String, count_correct: bool) -> void:
	if not _can_play():
		return
	attempts += 1
	if success:
		_register_success(points, message, count_correct)
	else:
		_register_miss(points, message)

func _on_solar_pressed() -> void:
	if not _can_play(): return
	attempts += 1
	var position := _solar_position()
	var error := absf(position - solar_target)
	if error <= 0.07:
		_register_success(120 if error <= 0.025 else 85, "햇빛을 정면으로 받아 발전량이 늘었어요.")
		solar_target = rng.randf_range(0.15, 0.85)
		primary_label.text = "패널 최적 각도: %d°" % int(solar_target * 90.0)
	else:
		_register_miss(18, "각도가 빗나갔어요. 빛을 정면으로 받아 보세요.")

func _solar_position() -> float:
	var wave := fmod(elapsed * 0.72, 2.0)
	return wave if wave <= 1.0 else 2.0 - wave

func _build_wind_rhythm() -> void:
	wind_arcade = WIND_TURBINE_PILOT.new()
	wind_arcade.arcade_event.connect(_on_wind_arcade_event)
	arena.add_child(wind_arcade)
	var local_idx := _local_player_index()
	var player_data: Dictionary = GameManager.players[local_idx] if local_idx >= 0 and local_idx < GameManager.players.size() else {}
	wind_arcade.call("setup", player_data, int(game_data.get("seed", 1)))

func _on_wind_arcade_event(points: int, success: bool, message: String, count_correct: bool) -> void:
	if not _can_play():
		return
	attempts += 1
	if success:
		_register_success(points, message, count_correct)
	else:
		_register_miss(points, message)

func _spawn_wind_cue() -> void:
	wind_lane = rng.randi_range(0, 2)
	wind_window = 0.95
	mode_tick = 0.0
	if primary_label:
		primary_label.text = "돌풍 방향  %s" % ["↙ 서쪽", "↑ 중앙", "↘ 동쪽"][wind_lane]

func _on_wind_lane_pressed(lane: int) -> void:
	if not _can_play(): return
	attempts += 1
	if lane == wind_lane and wind_window > 0.0:
		var speed_bonus := int(wind_window * 45.0)
		_register_success(65 + speed_bonus, "바람 방향을 맞춰 전기를 만들었어요.")
		wind_lane = -1
		mode_tick = -0.35
		primary_label.text = "다음 바람을 기다려요"
	else:
		_register_miss(22, "바람 방향을 놓쳤어요. 풍향 표시를 확인하세요.")

func _build_grid_balance() -> void:
	grid_arcade = SMART_GRID_BALANCE.new()
	grid_arcade.arcade_event.connect(_on_grid_arcade_event)
	arena.add_child(grid_arcade)
	var local_idx := _local_player_index()
	var player_data: Dictionary = GameManager.players[local_idx] if local_idx >= 0 and local_idx < GameManager.players.size() else {}
	grid_arcade.call("setup", player_data, int(game_data.get("seed", 1)))

func _on_grid_arcade_event(points: int, success: bool, message: String, count_correct: bool) -> void:
	if not _can_play():
		return
	attempts += 1
	if success:
		_register_success(points, message, count_correct)
	else:
		_register_miss(points, message)

func _change_grid_supply(change: int) -> void:
	if not _can_play(): return
	grid_supply = clampi(grid_supply + change, 10, 100)
	attempts += 1
	_refresh_grid_labels()

func _refresh_grid_labels() -> void:
	if primary_label:
		primary_label.text = "도시 수요 %d MW  |  현재 공급 %d MW" % [grid_demand, grid_supply]
	if meter:
		meter.value = grid_supply

func _build_standby_hunt() -> void:
	standby_arcade = STANDBY_POWER_HUNT.new()
	standby_arcade.arcade_event.connect(_on_standby_arcade_event)
	arena.add_child(standby_arcade)
	var local_idx := _local_player_index()
	var player_data: Dictionary = GameManager.players[local_idx] if local_idx >= 0 and local_idx < GameManager.players.size() else {}
	standby_arcade.call("setup", player_data, int(game_data.get("seed", 1)))

func _on_standby_arcade_event(points: int, success: bool, message: String, count_correct: bool) -> void:
	if not _can_play():
		return
	attempts += 1
	if success:
		_register_success(points, message, count_correct)
	else:
		_register_miss(points, message)

func _spawn_standby_grid() -> void:
	var old_grid := arena.get_node_or_null("DeviceGrid")
	if old_grid:
		arena.remove_child(old_grid)
		old_grid.queue_free()
	var grid := GridContainer.new()
	grid.name = "DeviceGrid"
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	arena.add_child(grid)
	var choices := STANDBY_DEVICES.duplicate(true)
	choices.shuffle()
	for i in range(9):
		var device: Dictionary = choices[i]
		var button := _make_button("%s\n%d W" % [device["name"], device["watt"]], Color("8f5338") if device["waste"] else Color("315967"))
		button.custom_minimum_size = Vector2(300, 54)
		button.pressed.connect(_on_device_pressed.bind(button, device))
		grid.add_child(button)

func _on_device_pressed(button: Button, device: Dictionary) -> void:
	if not _can_play() or button.disabled: return
	attempts += 1
	button.disabled = true
	if bool(device.get("waste", false)):
		button.text = "차단 완료 · " + str(device["name"])
		_register_success(90, "%s의 대기전력을 차단했습니다." % device["name"])
	else:
		button.text = "사용 중 · " + str(device["name"])
		_register_miss(35, "사용 중인 기기는 대기전력이 아닙니다.")

func _build_hydro_gate() -> void:
	hydro_arcade = HYDRO_GATE_RUN.new()
	hydro_arcade.arcade_event.connect(_on_hydro_arcade_event)
	hydro_arcade.game_over.connect(_on_hydro_game_over)
	arena.add_child(hydro_arcade)
	var local_idx := _local_player_index()
	var player_data: Dictionary = GameManager.players[local_idx] if local_idx >= 0 and local_idx < GameManager.players.size() else {}
	# 네 명이 같은 강우 예보와 시작 수위에서 겨루도록 공통 라운드 시드를 전달합니다.
	hydro_arcade.call("setup", player_data, int(game_data.get("seed", 1)))

func _on_hydro_arcade_event(points: int, success: bool, message: String, count_correct: bool) -> void:
	if not _can_play():
		return
	if points <= 0 and not count_correct:
		feedback_label.text = message
		_show_learning_cue(success, points, count_correct)
		return
	attempts += 1
	if success:
		_register_success(points, message, count_correct)
	else:
		_register_miss(points, message)

func _on_hydro_game_over(generated_kwh: float) -> void:
	if not _can_play():
		return
	feedback_label.text = "댐이 넘쳤어요! %.1f kWh 생산 후 도전 종료" % generated_kwh
	feedback_label.add_theme_color_override("font_color", Color("ff937e"))
	hydro_submit_msec = Time.get_ticks_msec() + 1300

func _build_energy_sort() -> void:
	sort_arcade = ENERGY_SOURCE_SORT.new()
	sort_arcade.arcade_event.connect(_on_sort_arcade_event)
	arena.add_child(sort_arcade)
	var local_idx := _local_player_index()
	var player_data: Dictionary = GameManager.players[local_idx] if local_idx >= 0 and local_idx < GameManager.players.size() else {}
	sort_arcade.call("setup", player_data, int(game_data.get("seed", 1)))

func _on_sort_arcade_event(points: int, success: bool, message: String, count_correct: bool) -> void:
	if not _can_play():
		return
	if is_instance_valid(sort_arcade) and bool(sort_arcade.get("retrying_item")):
		learning_counts["sort_retries"] = int(learning_counts.get("sort_retries", 0)) + 1
	attempts += 1
	if success:
		_register_success(points, message, count_correct)
	else:
		_register_miss(points, message)

func _build_battery_relay() -> void:
	battery_arcade = BATTERY_SHUTTLE.new()
	battery_arcade.arcade_event.connect(_on_battery_arcade_event)
	arena.add_child(battery_arcade)
	var local_idx := _local_player_index()
	var player_data: Dictionary = GameManager.players[local_idx] if local_idx >= 0 and local_idx < GameManager.players.size() else {}
	battery_arcade.call("setup", player_data, int(game_data.get("seed", 1)))

func _on_battery_arcade_event(points: int, success: bool, message: String, count_correct: bool) -> void:
	if not _can_play():
		return
	attempts += 1
	if success:
		_register_success(points, message, count_correct)
	else:
		_register_miss(points, message)

func _build_eco_commute() -> void:
	commute_arcade = SHARED_SCHOOL_BUS.new()
	commute_arcade.arcade_event.connect(_on_commute_arcade_event)
	arena.add_child(commute_arcade)
	var local_idx := _local_player_index()
	var player_data: Dictionary = GameManager.players[local_idx] if local_idx >= 0 and local_idx < GameManager.players.size() else {}
	commute_arcade.call("setup", player_data, int(game_data.get("seed", 1)))

func _on_commute_arcade_event(points: int, success: bool, message: String, count_correct: bool) -> void:
	if not _can_play():
		return
	if points <= 0:
		feedback_label.text = message
		_show_learning_cue(success, points, count_correct)
		return
	attempts += 1
	if success:
		_register_success(points, message, count_correct)
	else:
		_register_miss(points, message)

func _build_heat_leak() -> void:
	heat_arcade = HEAT_LEAK_DASH.new()
	heat_arcade.arcade_event.connect(_on_heat_arcade_event)
	arena.add_child(heat_arcade)
	var local_idx := _local_player_index()
	var player_data: Dictionary = GameManager.players[local_idx] if local_idx >= 0 and local_idx < GameManager.players.size() else {}
	heat_arcade.call("setup", player_data, int(game_data.get("seed", 1)))

func _on_heat_arcade_event(points: int, success: bool, message: String, count_correct: bool) -> void:
	if not _can_play():
		return
	if success:
		attempts += 1
		_register_success(points, message, count_correct)
	else:
		attempts += 1
		_register_miss(points, message)

func _update_mode(delta: float) -> void:
	match game_id:
		"solar_align":
			pass
		"wind_rhythm":
			pass
		"grid_balance":
			pass
		"battery_relay":
			pass

func _register_success(points: int, message: String, count_correct: bool = true) -> void:
	round_fx.judgement(true)
	var shown := mini(GameManager.MINIGAME_SCORE_LIMIT - score,points)
	score = mini(GameManager.MINIGAME_SCORE_LIMIT, score + points)
	if count_correct:
		correct += 1
		streak += 1
		best_streak = maxi(best_streak, streak)
	feedback_label.text = "%s%s%s" % [message, "  ·  +%d점" % shown if shown > 0 else "", "  ·  목표 행동 ×%d" % streak if count_correct and streak >= 2 else ""]
	feedback_label.add_theme_color_override("font_color", Color("83f2b6"))
	_track_learning_event(true, points, count_correct, shown)
	_refresh_score()

func _register_miss(penalty: int, message: String) -> void:
	round_fx.judgement(false)
	var shown := mini(score,penalty)
	score = maxi(0, score - penalty)
	streak = 0
	feedback_label.text = message + ("  ·  -%d점" % shown if shown > 0 else "")
	feedback_label.add_theme_color_override("font_color", Color("ffb28e"))
	_track_learning_event(false, penalty, false, shown)
	_refresh_score()

func _track_learning_event(success: bool, points: int, count_correct: bool, displayed: int = -1) -> void:
	if game_id == "solar_align" and not success and points == 25:
		learning_counts["solar_wrong"] = int(learning_counts.get("solar_wrong", 0)) + 1
	elif game_id == "wind_rhythm":
		if success and points == 75:
			learning_counts["storm_braked"] = int(learning_counts.get("storm_braked", 0)) + 1
		elif not success and points == 35:
			learning_counts["storm_broken"] = int(learning_counts.get("storm_broken", 0)) + 1
		elif success and count_correct:
			learning_counts["wind_aligned"] = int(learning_counts.get("wind_aligned", 0)) + 1
	elif game_id == "standby_hunt" and not success and points == 48:
		learning_counts["active_unplugged"] = int(learning_counts.get("active_unplugged", 0)) + 1
	elif game_id == "battery_relay" and success:
		if points == 20:
			learning_counts["battery_stored"] = int(learning_counts.get("battery_stored", 0)) + 1
		elif points == 80:
			learning_counts["battery_supplied"] = int(learning_counts.get("battery_supplied", 0)) + 1
	elif game_id == "heat_leak" and not success:
		learning_counts["closed_window_misses"] = int(learning_counts.get("closed_window_misses", 0)) + 1
	_show_learning_cue(success, points, count_correct, displayed)

func _show_learning_cue(success: bool, points: int, count_correct: bool, displayed: int = -1) -> void:
	var cue: String = LEARNING_FEEDBACK.live_line(game_id, success, points, count_correct, _learning_metrics_snapshot())
	if not cue.is_empty():
		lesson_label.text = "방금 선택  |  " + cue
		if round_started_locally and not submitted and game_id != "energy_sort":
			points = points if displayed < 0 else displayed
			feedback_label.text = cue + ("  +%d점" % points if success and points > 0 else "  -%d점" % points if not success and points > 0 else "")
	_refresh_goal_progress()

func _refresh_goal_progress() -> void:
	if not is_instance_valid(goal_label):
		return
	var stats := _submission_stats()
	var goal_correct := int(stats.get("correct", 0))
	var concept_attempts := int(stats.get("concept_attempts", 0))
	var accuracy := 0 if concept_attempts <= 0 else roundi(100.0 * float(goal_correct) / float(concept_attempts))
	var progress := ""
	match game_id:
		"solar_align": progress = "햇빛 받는 패널 %d/3 · 올바른 선택 %d%% / 목표 60%%" % [mini(3, goal_correct), accuracy]
		"wind_rhythm": progress = "풍향 맞춤 %d/1 · 돌풍 정지 %d/1" % [mini(1, int(learning_counts.get("wind_aligned", 0))), mini(1, int(learning_counts.get("storm_braked", 0)))]
		"grid_balance": progress = "균형 유지 %d/2 · 평균 차이 %.1f MW" % [mini(2, goal_correct), float(_learning_metrics_snapshot().get("average_gap", 0.0))]
		"standby_hunt": progress = "대기전력 차단 %d/2 · 올바른 선택 %d%% / 목표 60%%" % [mini(2, goal_correct), accuracy]
		"hydro_gate": progress = "높은 수위에서 발전 %d/1 · 닫아 물 모으기 %d/1" % [mini(1, goal_correct), mini(1, int(stats.get("hydro_managed_closures", 0)))]
		"energy_sort": progress = "첫 선택 성공 %d/3 · 올바른 분류 %d%% / 목표 60%%" % [mini(3, goal_correct), accuracy]
		"battery_relay": progress = "저장한 전기를 부족할 때 공급 %d/1" % mini(1, goal_correct)
		"eco_commute": progress = "2명 이상 함께 학교 하차 %d/1" % mini(1, goal_correct)
		"heat_leak": progress = "열린 창문 닫기 %d/2 · 올바른 선택 %d%% / 목표 60%%" % [mini(2, goal_correct), accuracy]
	var achieved := GameManager.has_minigame_goal_actions(game_id, score, stats)
	goal_label.text = ("보너스 목표 달성 ✓  |  " if achieved else "보너스 목표  |  ") + progress
	goal_label.add_theme_color_override("font_color", UI.SUCCESS if achieved else UI.GOLD)

func _learning_metrics_snapshot() -> Dictionary:
	var metrics := learning_counts.duplicate()
	metrics["correct"] = correct
	metrics["attempts"] = attempts
	if game_id == "energy_sort":
		metrics["first_sort_attempts"] = attempts - int(learning_counts.get("sort_retries", 0))
	if is_instance_valid(grid_arcade):
		metrics["grid_gap"] = absf(float(grid_arcade.get("demand")) - float(grid_arcade.get("supply")))
		metrics["measurement_time"] = float(grid_arcade.get("measurement_time"))
		if float(metrics["measurement_time"]) > 0.0:
			metrics["average_gap"] = float(grid_arcade.get("gap_integral")) / float(metrics["measurement_time"])
	if is_instance_valid(standby_arcade):
		metrics["saved_watts"] = int(standby_arcade.get("saved_watts"))
	if is_instance_valid(hydro_arcade):
		metrics["generated_kwh"] = float(hydro_arcade.get("generated_kwh"))
		metrics["overflowed"] = bool(hydro_arcade.get("overflowed"))
		metrics["hydro_supplies"] = hydro_arcade.get("city_supply").deliveries
		metrics["hydro_closures"] = int(hydro_arcade.get("managed_closures"))
	if is_instance_valid(commute_arcade):
		metrics["delivered_total"] = int(commute_arcade.get("delivered_total"))
		metrics["passengers"] = int(commute_arcade.get("passengers"))
		metrics["trip_per_person"] = float(commute_arcade.get("last_trip_per_person"))
		metrics["trip_solo_energy"] = float(commute_arcade.get("last_trip_solo_energy"))
	if is_instance_valid(battery_arcade):
		metrics["battery_units"] = int(battery_arcade.get("battery_units"))
	if is_instance_valid(heat_arcade):
		metrics["cooling_used"] = float(heat_arcade.get("cooling_used"))
	return metrics

func _refresh_score() -> void:
	if score_label:
		score_label.text = "점수   %d" % score
	if active and round_started_locally and not submitted and not practice_active:
		round_fx.score_changed(score, streak)
		if standalone_mode and best_to_beat >= 0:
			if score > best_to_beat:
				mode_label.text = "내 최고보다 +%d점" % (score - best_to_beat)
			else:
				mode_label.text = "새 기록까지 %d점" % (best_to_beat - score + 1)

func _submit_score() -> void:
	if submitted:
		return
	if is_instance_valid(hydro_arcade) and hydro_arcade.has_method("finalize_generation_score"):
		hydro_arcade.call("finalize_generation_score")
	if is_instance_valid(grid_arcade) and grid_arcade.has_method("finalize_balance_score"):
		score = int(grid_arcade.call("finalize_balance_score"))
		_refresh_score()
	learning_snapshot = _learning_metrics_snapshot()
	submitted = true
	active = false
	round_fx.reset()
	_set_arcades_running(false)
	timer_label.text = "종료"
	timer_bar.value = 0
	feedback_label.text = "도전 종료! 점수를 제출했습니다."
	feedback_label.add_theme_color_override("font_color", Color("ffe083"))
	submission_label.text = "다른 플레이어의 도전이 끝나기를 기다리는 중…"
	if is_instance_valid(commute_arcade):
		finishing_animation = bool(commute_arcade.call("begin_finish_animation"))
		if finishing_animation:
			timer_label.text = "하차 중"
			feedback_label.text = "점수 집계 완료! 학생들이 학교에 들어가는 중이에요."
	GameManager.submit_minigame_score(_local_player_index(), score, _submission_stats(), round_id)

func _submission_stats() -> Dictionary:
	var goal_correct := correct
	var reported_attempts := attempts
	if is_instance_valid(grid_arcade):
		# Phase events are normally emitted after a hold or a demand change.
		# An unfinished last adjustment is still a real attempt, even at the buzzer.
		if bool(grid_arcade.get("phase_adjusted")) and not bool(grid_arcade.get("phase_scored")):
			reported_attempts += 1
		if bool(grid_arcade.get("ever_adjusted")):
			reported_attempts = maxi(1, reported_attempts)
	var concept_attempts := reported_attempts
	if game_id == "solar_align":
		concept_attempts = correct + int(learning_counts.get("solar_wrong", 0))
	elif game_id == "standby_hunt":
		concept_attempts = correct + int(learning_counts.get("active_unplugged", 0))
	elif game_id == "energy_sort":
		concept_attempts = attempts - int(learning_counts.get("sort_retries", 0))
	elif game_id == "wind_rhythm":
		goal_correct = mini(int(learning_counts.get("wind_aligned", 0)), int(learning_counts.get("storm_braked", 0)))
	if is_instance_valid(hydro_arcade) and bool(hydro_arcade.get("overflowed")):
		goal_correct = 0
	var stats := {"correct": goal_correct, "attempts": reported_attempts, "concept_attempts": concept_attempts, "best_streak": best_streak}
	if is_instance_valid(hydro_arcade):
		stats["hydro_managed_closures"] = int(hydro_arcade.get("managed_closures"))
	return stats

func _build_results(results: Array) -> void:
	_clear_arena()
	var podium := HBoxContainer.new()
	podium.name = "Podium"
	podium.alignment = BoxContainer.ALIGNMENT_CENTER
	podium.add_theme_constant_override("separation",18)
	arena.add_child(podium)
	var medallion := ART.new()
	medallion.setup(game_id,true)
	medallion.custom_minimum_size = Vector2(92,92)
	podium.add_child(medallion)
	var overview := VBoxContainer.new()
	overview.alignment = BoxContainer.ALIGNMENT_CENTER
	podium.add_child(overview)
	var heading := _result_column("나의 기록",0,round_art.hue)
	overview.add_child(heading)
	var personal := _result_column("%d점" % score,0,Color.WHITE)
	personal.add_theme_font_size_override("font_size",34)
	overview.add_child(personal)
	if not round_fx.reduced_motion:
		medallion.call_deferred("lift",true)
	for result_variant in results:
		var result: Dictionary = result_variant
		var row := PanelContainer.new()
		var mine := int(result.get("player_idx", -1)) == _local_player_index()
		var style := StyleBoxFlat.new()
		style.bg_color = Color("112944").lerp(round_art.hue,0.21) if mine else Color("112944")
		if mine:
			style.border_width_left = 4
			style.border_color = round_art.hue
			var place := int(result.get("rank",0))
			heading.text = "내 순위   %d위" % place if place > 0 else "연습 기록"
			personal.text = "%d점" % int(result.get("score",0))
		style.set_corner_radius_all(10)
		style.content_margin_left = 18
		style.content_margin_right = 18
		style.content_margin_top = 11
		style.content_margin_bottom = 11
		row.add_theme_stylebox_override("panel", style)
		arena.add_child(row)
		if not round_fx.reduced_motion:
			row.modulate.a = 0.48
			var reveal := row.create_tween()
			reveal.tween_interval(0.055 * (arena.get_child_count() - 2))
			reveal.tween_property(row, "modulate:a", 1.0, 0.23)
		var columns := HBoxContainer.new()
		columns.add_theme_constant_override("separation", 12)
		row.add_child(columns)
		var rank_color := Color("fff0a6") if int(result["rank"]) == 1 else Color("d7edf0")
		var rank_label := _result_column("%d위" % int(result["rank"]) if int(result["rank"]) > 0 else "연습", 66, rank_color)
		columns.add_child(rank_label)
		var name_label := _result_column(str(result["name"]), 0, rank_color)
		if mine and standalone_mode:
			name_label.text += "  ·  나"
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.clip_text = true
		var player := int(result.get("player_idx",-1))
		if player >= 0 and player < GameManager.players.size():
			var icon := str(GameManager.players[player].get("char_icon",""))
			if icon.begins_with("res://assets/") and ResourceLoader.exists(icon,"Texture2D"):
				var avatar := TextureRect.new()
				avatar.mouse_filter = Control.MOUSE_FILTER_IGNORE
				avatar.texture = load(icon)
				avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				avatar.position = Vector2(0,-6)
				avatar.size = Vector2(38,38)
				var inset := StyleBoxEmpty.new()
				inset.content_margin_left = 48
				name_label.add_theme_stylebox_override("normal",inset)
				name_label.add_child(avatar)
		columns.add_child(name_label)
		var score_column := _result_column("%d점" % int(result["score"]), 140, rank_color)
		score_column.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		columns.add_child(score_column)
		if not standalone_mode:
			var reward_label := _result_column("에너지 +%d" % int(result["reward"]) if bool(result.get("goal_checked", false)) else "목표 미달 · +0", 180, rank_color)
			reward_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			columns.add_child(reward_label)

func _result_column(value: String, min_width: float, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.custom_minimum_size.x = min_width
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", color)
	return label

func _arena_label(text_value: String, font_size: int, color: Color = Color("d9eef2")) -> Label:
	var label := Label.new()
	label.text = text_value
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	arena.add_child(label)
	return label

func _make_button(text_value: String, color: Color) -> Button:
	var button := Button.new()
	button.text = text_value
	button.custom_minimum_size = Vector2(220, 58)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", 18)
	var normal := StyleBoxFlat.new()
	normal.bg_color = color.darkened(0.25)
	normal.border_color = color
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(12)
	normal.content_margin_left = 14
	normal.content_margin_right = 14
	var hover := normal.duplicate()
	hover.bg_color = color.darkened(0.08)
	var pressed := normal.duplicate()
	pressed.bg_color = color.darkened(0.40)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	return button

func _can_play() -> bool:
	return active and round_started_locally and not practice_active and not submitted and not is_guide_open()

func _local_player_index() -> int:
	if NetworkManager and NetworkManager.is_online:
		return NetworkManager.get_local_player_index()
	return 0
