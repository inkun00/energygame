extends Control
class_name QuizUIController

## QuizUIController: 모든 퀴즈를 4지선다 버튼 방식으로 표시합니다.

signal quiz_completed(is_correct)
signal review_completed

const PLAYER_QUIZ_SECONDS := 19.5
const SPECTATOR_CLUE_SECONDS := 0.65
const SPECTATOR_COMPARE_SECONDS := 1.365
const SPECTATOR_CHOOSE_SECONDS := 2.015
const SPECTATOR_FAILSAFE_GRACE_SECONDS := 1.5
const PLAYER_RESULT_SECONDS := 12.0
const SPECTATOR_RESULT_SECONDS := 7.0
const OPTION_LINE_CHAR_LIMIT := 46
const OPTION_MARKS := ["①", "②", "③", "④"]
const UI = preload("res://scripts/ui/CommercialUI.gd")

var current_quiz: Dictionary = {}
var target_player_idx: int = 0
var timer_seconds: float = PLAYER_QUIZ_SECONDS
var is_active: bool = false
var spectator_mode: bool = false
var spectator_elapsed: float = 0.0
var spectator_stage: int = -1
var spectator_failsafe_requested := false
var spectator_guess_submitted := false
var spectator_joined := false
var spectator_skipped := false
var invitation: PanelContainer
var invitation_title: Label
var invitation_timer: Label
var join_button: Button
var skip_button: Button
var bag_button: Button
var quiz_bag_button: Button
var quiz_skip_button: Button
var planner: Control
var private_spectator_choice := ""
var spectator_guess_correct := false
var spectator_bonus_score := 0
var quiz_display_token: int = 0
var submitted_choice := ""
var answer_sent := false
var result_visible := false
var result_seconds_remaining := 0.0
var result_duration_seconds := 0.0

@onready var panel: Panel = $Panel
@onready var title_label: Label = $Panel/TitleLabel
@onready var category_badge: Label = $Panel/CategoryBadge
@onready var question_label: Label = $Panel/QuestionLabel
@onready var hint_label: Label = $Panel/HintLabel
@onready var timer_label: Label = $Panel/TimerLabel
@onready var choice_container: VBoxContainer = $Panel/ChoiceContainer
@onready var explanation_label: Label = $Panel/ExplanationLabel
var timer_bar: ProgressBar
var result_scroll: ScrollContainer
var diagram_row: HBoxContainer
var next_button: Button


func _local_player_index() -> int:
	if NetworkManager and NetworkManager.is_online:
		return NetworkManager.get_local_player_index()
	return 0


func _ready() -> void:
	_apply_commercial_ui()
	_build_invitation()
	visible = false
	if GameManager and not GameManager.quiz_resolved.is_connected(_on_game_quiz_resolved):
		GameManager.quiz_resolved.connect(_on_game_quiz_resolved)
	GameManager.quiz_response_window_changed.connect(_sync_quiz_window)
	GameManager.spectator_quiz_bonus_resolved.connect(func(observer: int, target: int, correct: bool, bonus: int):
		if observer == _local_player_index() and target == target_player_idx and visible:
			spectator_guess_submitted = true
			spectator_guess_correct = correct
			spectator_bonus_score = bonus)
	GameManager.open_market_state_changed.connect(func(state: Dictionary):
		if bool(state.get("active", false)):
			cancel_quiz())
	GameManager.village_construction_started.connect(func(_inventories: Array): cancel_quiz())
	GameManager.game_over.connect(func(_rankings: Array): cancel_quiz())
	GameManager.team_plan_changed.connect(func(state: Dictionary):
		if bool(state.get("active", false)): cancel_quiz())
	GameManager.energy_trial_changed.connect(func(state: Dictionary):
		if str(state.get("phase", "")) in ["day", "night", "complete"]: cancel_quiz())
	GameManager.component_choice_changed.connect(func(state: Dictionary):
		var choice: Dictionary = state.get("choices", {}).get(target_player_idx, {})
		if str(choice.get("phase", "")) == "choosing": cancel_quiz())


func bind_planner(board_planner: Control) -> void:
	planner = board_planner
	planner.catalog.visibility_changed.connect(_on_catalog_changed)

func _on_catalog_changed() -> void:
	if not visible or target_player_idx == _local_player_index(): return
	_refresh_quiz_surface()
	if not planner.catalog.visible:
		call_deferred("_focus_quiz")

func _refresh_quiz_surface() -> void:
	# Keep the clock running while the separate HUD layer owns pointer input.
	var browsing: bool = is_instance_valid(planner) and planner.catalog.visible and target_player_idx != _local_player_index()
	var inviting := spectator_mode and not spectator_joined
	invitation.visible = visible and inviting and not browsing
	panel.visible = not inviting and not browsing
	$Dimmer.visible = panel.visible
	mouse_filter = Control.MOUSE_FILTER_STOP if panel.visible else Control.MOUSE_FILTER_IGNORE
	quiz_skip_button.visible = spectator_mode and not spectator_guess_submitted
	quiz_bag_button.visible = spectator_mode and is_instance_valid(planner)
	bag_button.visible = is_instance_valid(planner)
	title_label.offset_left = 200 if spectator_mode else 0
	title_label.offset_right = -title_label.offset_left

func _focus_quiz() -> void:
	if not is_visible_in_tree(): return
	if invitation.visible:
		join_button.grab_focus()
	elif panel.visible:
		if result_visible:
			next_button.grab_focus()
		elif (is_active or _can_submit_spectator_guess()) and choice_container.get_child_count() > 0:
			choice_container.get_child(0).grab_focus()
		elif quiz_bag_button.visible:
			quiz_bag_button.grab_focus()

func _join_quiz() -> void:
	if not visible or not invitation.visible or not _can_submit_spectator_guess(): return
	spectator_joined = true
	_refresh_quiz_surface()
	_focus_quiz()

func _skip_quiz() -> void:
	if not visible or not _can_submit_spectator_guess(): return
	spectator_skipped = true
	spectator_joined = false
	hide()
	if NetworkManager.is_online:
		NetworkManager.request_spectator_skip(target_player_idx)
	else:
		GameManager.skip_spectator_quiz(_local_player_index(), target_player_idx)
	if is_instance_valid(planner) and planner.catalog_open_button.is_visible_in_tree():
		planner.catalog_open_button.grab_focus()

func _open_bag() -> void:
	if visible and spectator_mode and is_instance_valid(planner):
		planner.open_catalog()

func _invite_action(parent: Control, caption: String, action: Callable, primary := false) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(150, 46)
	button.add_theme_font_size_override("font_size", 18)
	if primary: UI.apply_primary_button(button)
	else: UI.apply_secondary_button(button)
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _build_invitation() -> void:
	invitation = PanelContainer.new()
	invitation.name = "SpectatorInvitation"
	invitation.add_theme_stylebox_override("panel", UI.padded_panel(UI.PANEL, UI.TEAL_DARK, 22, 16))
	add_child(invitation)
	invitation.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	invitation.grow_horizontal = Control.GROW_DIRECTION_BOTH
	invitation.grow_vertical = Control.GROW_DIRECTION_BOTH
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 10)
	invitation.add_child(stack)
	invitation_title = Label.new()
	invitation_title.custom_minimum_size.x = 510
	invitation_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	invitation_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	invitation_title.add_theme_font_size_override("font_size", 24)
	stack.add_child(invitation_title)
	var details := Label.new()
	details.text = "정답이면 동점 비교 점수 +%d점 · 쉬어도 감점은 없어요." % GameManager.SPECTATOR_QUIZ_BONUS_SCORE
	details.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	details.add_theme_color_override("font_color", UI.TEXT_MUTED)
	details.add_theme_font_size_override("font_size", 18)
	stack.add_child(details)
	invitation_timer = Label.new()
	invitation_timer.add_theme_color_override("font_color", UI.TEAL)
	invitation_timer.add_theme_font_size_override("font_size", 18)
	invitation_timer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(invitation_timer)
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 12)
	stack.add_child(actions)
	join_button = _invite_action(actions, "함께 풀기", _join_quiz, true)
	skip_button = _invite_action(actions, "이번엔 쉬기", _skip_quiz)
	bag_button = _invite_action(actions, "가방 · 건설 도감", _open_bag)
	invitation.hide()
	title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	quiz_skip_button = _invite_action(panel, "이번엔 쉬기", _skip_quiz)
	quiz_skip_button.position = Vector2(24, 20)
	quiz_bag_button = _invite_action(panel, "가방 · 건설 도감", _open_bag)
	quiz_bag_button.position = Vector2(728, 20)

func _exploration_has_ended() -> bool:
	return GameManager.open_market_active or GameManager.village_construction_active or bool(GameManager.get_team_plan_state().get("active", false)) or str(GameManager.get_energy_trial_state().get("phase", "")) in ["day", "night", "complete"] or GameManager.current_state == GameManager.TurnState.GAME_OVER


func _process(delta: float) -> void:
	if invitation.visible:
		invitation_timer.text = timer_label.text
	# Also handle a network state snapshot arriving before its transition event.
	if visible and _exploration_has_ended():
		cancel_quiz()
		return
	if result_visible and visible:
		if GameManager.guided_tutorial_active:
			timer_label.text = "연습 중 · 이유를 읽고 다음을 눌러요"
			return
		# The shared review SceneTreeTimer stops during network recovery pause.
		# Use the same active-play delta so reconnecting never consumes reading
		# time while the result is inaccessible behind the recovery overlay.
		result_seconds_remaining = maxf(0.0, result_seconds_remaining - delta)
		if timer_label:
			timer_label.text = "해설 읽기 · %d초" % maxi(0, ceili(result_seconds_remaining))
		if result_seconds_remaining <= 0.0:
			_dismiss_result()
		return
	if visible and GameManager.quiz_collecting_peers and not result_visible:
		timer_seconds = maxf(0.0, timer_seconds - delta)
		timer_label.text = "함께 답할 시간  %d초" % ceili(timer_seconds)
		timer_bar.max_value = GameManager.quiz_peer_grace_seconds()
		timer_bar.value = timer_seconds
		return
	if spectator_mode and visible:
		spectator_elapsed += delta
		_update_spectator_progress()
		var expected_duration := _get_ai_think_seconds()
		var observing_ai := target_player_idx >= 0 and target_player_idx < GameManager.players.size() and bool(GameManager.players[target_player_idx].get("is_ai", false))
		if observing_ai and not spectator_failsafe_requested and spectator_elapsed >= expected_duration + SPECTATOR_FAILSAFE_GRACE_SECONDS:
			spectator_failsafe_requested = true
			if GameManager and GameManager.has_method("resolve_ai_quiz_if_pending"):
				GameManager.resolve_ai_quiz_if_pending(target_player_idx)
	elif is_active:
		if GameManager.guided_tutorial_active:
			timer_label.text = "연습 중 · 천천히 답을 골라요"
			return
		timer_seconds -= delta
		if timer_bar:
			timer_bar.value = maxf(timer_seconds, 0.0)
		if timer_label:
			timer_label.text = "남은 시간  %d초" % max(0, int(ceil(timer_seconds)))
			timer_label.add_theme_color_override("font_color", UI.DANGER if timer_seconds <= 5.0 else UI.GOLD)
		if timer_seconds <= 0:
			_on_time_out()


func restore_online_quiz() -> void:
	if _exploration_has_ended():
		cancel_quiz()
		return
	if (visible or spectator_skipped) and target_player_idx == GameManager.active_quiz_player_idx and current_quiz == GameManager.active_quiz_data:
		if spectator_skipped:
			if not GameManager.active_spectator_quiz_attempts.has(_local_player_index()):
				NetworkManager.request_spectator_skip(target_player_idx)
			return
		_sync_quiz_window()
		if spectator_mode and not private_spectator_choice.is_empty() and not GameManager.active_spectator_quiz_attempts.has(_local_player_index()):
			NetworkManager.request_spectator_guess(target_player_idx, private_spectator_choice)
	if answer_sent and GameManager.current_state == GameManager.TurnState.RESOLVING_QUIZ and target_player_idx == GameManager.active_quiz_player_idx and current_quiz == GameManager.active_quiz_data:
		# An acknowledgement may be lost during reconnect. Retry the same answer
		# idempotently without reopening a locally dismissed explanation.
		NetworkManager.request_quiz_answer(target_player_idx, submitted_choice)
		return
	# A resolved result is a local reading overlay, not an unanswered server quiz.
	# Reconnection snapshots must not reopen an already-resolved answer.
	if result_visible:
		if GameManager.current_state == GameManager.TurnState.RESOLVING_QUIZ and not GameManager.active_quiz_data.is_empty() and (target_player_idx != GameManager.active_quiz_player_idx or current_quiz != GameManager.active_quiz_data):
			display_quiz(GameManager.active_quiz_player_idx, GameManager.active_quiz_data)
		return
	if GameManager.current_state != GameManager.TurnState.RESOLVING_QUIZ or GameManager.active_quiz_data.is_empty():
		cancel_quiz()
	elif current_quiz != GameManager.active_quiz_data or target_player_idx != GameManager.active_quiz_player_idx or not visible:
		display_quiz(GameManager.active_quiz_player_idx, GameManager.active_quiz_data)
	elif not submitted_choice.is_empty() and not spectator_mode:
		NetworkManager.request_quiz_answer(target_player_idx, submitted_choice)


func display_quiz(player_idx: int, quiz_data: Dictionary) -> void:
	# A late quiz event must not cover the market or construction screen again.
	if _exploration_has_ended():
		cancel_quiz()
		return
	quiz_display_token += 1
	result_visible = false
	next_button.visible = false
	choice_container.visible = true
	_set_result_layout(false)
	# 결과 처리 중 원본 데이터가 비워져도 화면 문구가 유지되도록 깊은 복사를 사용합니다.
	current_quiz = quiz_data.duplicate(true)
	if current_quiz.is_empty():
		current_quiz = QuizDatabase.get_random_quiz().duplicate(true)
	target_player_idx = player_idx
	timer_seconds = float(current_quiz.get("time_limit", PLAYER_QUIZ_SECONDS))
	if NetworkManager.is_online and GameManager.active_quiz_time_remaining > 0.0:
		timer_seconds = minf(timer_seconds, maxf(0.0, GameManager.active_quiz_time_remaining - 1.0))
	spectator_elapsed = 0.0
	spectator_joined = false
	spectator_skipped = false
	spectator_stage = -1
	spectator_failsafe_requested = false
	spectator_guess_submitted = false
	private_spectator_choice = ""
	spectator_guess_correct = false
	spectator_bonus_score = 0
	submitted_choice = ""
	answer_sent = false
	var player_is_ai := false
	var player_name := "플레이어 %d" % (player_idx + 1)
	if GameManager and player_idx >= 0 and player_idx < GameManager.players.size():
		player_is_ai = GameManager.players[player_idx].get("is_ai", false)
		player_name = GameManager.players[player_idx].get("name", player_name)
	spectator_mode = player_idx != _local_player_index() or player_is_ai
	is_active = not spectator_mode

	title_label.text = ("%s님의 문제 풀이" % player_name) if spectator_mode else "에코 에너지 퀴즈"
	title_label.add_theme_color_override("font_color", UI.GOLD)
	category_badge.text = "  %s  " % str(current_quiz.get("category", "에너지 상식"))
	question_label.text = _format_question(str(current_quiz.get("question", "")))
	_show_diagram(current_quiz.get("diagram", {}))
	if question_label.text.strip_edges().is_empty():
		question_label.text = "문제를 불러오지 못했습니다. 다시 시도해 주세요."
	hint_label.text = ("함께 풀기 · 비공개로 한 번 선택 · 정답이면 동점 점수 +%d" % GameManager.SPECTATOR_QUIZ_BONUS_SCORE) if _can_submit_spectator_guess() else "정답을 고르면 필요한 부품 1개와 에너지·SP를 받아요."
	explanation_label.text = ("%s님이 문제를 읽고 있습니다..." % player_name) if spectator_mode else ""
	explanation_label.remove_theme_color_override("font_color")
	timer_label.text = "AI 답변까지 약 %d초" % ceili(_get_ai_think_seconds()) if player_is_ai else "답변 남은 시간  %d초" % ceili(timer_seconds)
	timer_label.visible = true
	if timer_bar:
		timer_bar.max_value = _get_ai_think_seconds() if player_is_ai else float(current_quiz.get("time_limit", PLAYER_QUIZ_SECONDS))
		timer_bar.value = timer_bar.max_value
		timer_bar.visible = true

	_build_choice_buttons(spectator_mode and not _can_submit_spectator_guess())
	# 모든 콘텐츠를 구성한 다음 팝업을 노출해 빈 화면이 한 프레임 보이지 않게 합니다.
	visible = true
	invitation_title.text = "%s님의 퀴즈에 함께할까요?" % player_name
	invitation_timer.text = timer_label.text
	_sync_quiz_window()
	_refresh_quiz_surface()
	_focus_quiz()
	panel.modulate = Color(1, 1, 1, 0)
	panel.scale = Vector2(0.96, 0.96)
	panel.pivot_offset = panel.size * 0.5
	var popup_tween := create_tween().set_parallel(true)
	popup_tween.tween_property(panel, "modulate", Color.WHITE, 0.18)
	popup_tween.tween_property(panel, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	call_deferred("_restore_missing_text", quiz_display_token, player_name)
	_update_spectator_progress()

func _sync_quiz_window() -> void:
	if not visible or result_visible or current_quiz.is_empty() or target_player_idx != GameManager.active_quiz_player_idx:
		return
	if spectator_mode and GameManager.active_spectator_quiz_attempts.has(_local_player_index()):
		if not GameManager.active_spectator_quiz_attempts[_local_player_index()]:
			spectator_skipped = true
			hide()
			return
		spectator_joined = true
		spectator_guess_submitted = true
		_refresh_quiz_surface()
		for child in choice_container.get_children(): child.disabled = true
		explanation_label.text = "내 답안을 제출했어요. 함께 확인할 때까지 비공개예요."
	if GameManager.quiz_collecting_peers:
		timer_seconds = GameManager.active_quiz_time_remaining
		if not spectator_mode:
			is_active = false
			for child in choice_container.get_children(): child.disabled = true
		hint_label.text = "모두 답하면 바로 함께 확인해요."
		if spectator_mode and not spectator_guess_submitted:
			explanation_label.text = "아직 내 답을 고를 수 있어요."


func _build_choice_buttons(disabled: bool) -> void:
	for child in choice_container.get_children():
		choice_container.remove_child(child)
		child.queue_free()

	var options: Array = current_quiz.get("options", [])
	if options.size() != 4:
		options = ["사용하지 않는 전등 끄기", "냉장고 문 열어두기", "빈방 난방하기", "물을 계속 틀어두기"]
		current_quiz["answer"] = options[0]

	var choice_accents: Array[Color] = [Color("54e2c0"), Color("67b7ff"), Color("b691ff"), Color("ffb86b")]
	for option_index in range(options.size()):
		var option_value := str(options[option_index])
		var display_text := _format_option_text(option_value, option_index)
		var button := Button.new()
		button.text = display_text
		button.set_meta("answer_value", option_value)
		button.custom_minimum_size = Vector2(0, 50 + display_text.count("\n") * 20)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_font_size_override("font_size", 21)
		button.add_theme_constant_override("outline_size", 0)
		button.disabled = disabled
		UI.apply_secondary_button(button, choice_accents[option_index])
		button.pressed.connect(_on_choice_pressed.bind(option_value))
		choice_container.add_child(button)
	var choices := choice_container.get_children()
	for index in range(choices.size()):
		choices[index].focus_next = choices[(index + 1) % choices.size()].get_path()
		choices[index].focus_previous = choices[posmod(index - 1, choices.size())].get_path()
		choices[index].focus_neighbor_bottom = choices[index].focus_next
		choices[index].focus_neighbor_top = choices[index].focus_previous


## Keep Korean endings with their words. Prefer a sentence boundary between
## the situation and the question, otherwise balance the two measured lines.
func _format_question(prompt: String) -> String:
	var font := question_label.get_theme_font("font")
	var font_size := question_label.get_theme_font_size("font_size")
	var width := question_label.size.x - 4.0
	if width <= 0 or "\n" in prompt or font.get_string_size(prompt, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= width:
		return prompt
	var best := prompt
	var best_cost := INF
	for i in prompt.length():
		if prompt[i] != " ": continue
		var first := prompt.left(i)
		var second := prompt.substr(i + 1)
		var a := font.get_string_size(first, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var b := font.get_string_size(second, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		if maxf(a, b) > width: continue
		var cost := absf(a - b)
		if first.ends_with(".") or first.ends_with("?"):
			cost -= width * 0.4
		if cost < best_cost:
			best_cost = cost
			best = first + "\n" + second
	return best


func _format_option_text(option: String, option_index: int) -> String:
	var words := option.split(" ", false)
	var lines: Array[String] = []
	var current_line := ""
	for word in words:
		var candidate := str(word) if current_line.is_empty() else "%s %s" % [current_line, word]
		if candidate.length() <= OPTION_LINE_CHAR_LIMIT or current_line.is_empty():
			current_line = candidate
		else:
			lines.append(current_line)
			current_line = str(word)
	if not current_line.is_empty():
		lines.append(current_line)
	if lines.is_empty():
		lines.append(option)

	var body := ""
	for line_index in range(lines.size()):
		if line_index > 0:
			body += "\n   "
		body += lines[line_index]
	var mark: String = OPTION_MARKS[option_index] if option_index < OPTION_MARKS.size() else "•"
	return "%s %s" % [mark, body]

func _show_diagram(diagram: Dictionary) -> void:
	for child in diagram_row.get_children():
		diagram_row.remove_child(child)
		child.queue_free()
	diagram_row.visible = not diagram.is_empty()
	question_label.offset_bottom = -172.0 if diagram_row.visible else -112.0
	if diagram.is_empty(): return
	var labels: Array = diagram["labels"]
	var values: Array = diagram.get("values", [])
	for idx in range(labels.size()):
		var box := VBoxContainer.new()
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		diagram_row.add_child(box)
		var title := Label.new()
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.add_theme_font_size_override("font_size", 19)
		title.text = str(labels[idx])
		if not values.is_empty():
			title.text += "  %s%s" % [str(int(values[idx])), str(diagram.get("unit", ""))]
		box.add_child(title)
		if not values.is_empty():
			var bar := ProgressBar.new()
			bar.max_value = maxf(1.0, float(values.max()))
			bar.value = float(values[idx])
			bar.show_percentage = false
			bar.custom_minimum_size.y = 15.0
			bar.add_theme_stylebox_override("background", UI.progress_background())
			bar.add_theme_stylebox_override("fill", UI.progress_fill(UI.TEAL))
			box.add_child(bar)
		elif idx < labels.size() - 1:
			var arrow := Label.new()
			arrow.text = "→"
			diagram_row.add_child(arrow)


func _restore_missing_text(display_token: int, player_name: String) -> void:
	if display_token != quiz_display_token or not visible:
		return
	if title_label.text.strip_edges().is_empty():
		title_label.text = ("%s님의 문제 풀이" % player_name) if spectator_mode else "에코 에너지 퀴즈"
	if category_badge.text.strip_edges().is_empty():
		category_badge.text = "  에너지 상식  "
	if question_label.text.strip_edges().is_empty():
		question_label.text = "문제를 불러오지 못했습니다. 다시 시도해 주세요."


func cancel_quiz() -> void:
	quiz_display_token += 1
	is_active = false
	spectator_mode = false
	spectator_joined = false
	spectator_skipped = false
	invitation.hide()
	spectator_failsafe_requested = false
	spectator_guess_submitted = false
	spectator_guess_correct = false
	spectator_bonus_score = 0
	answer_sent = false
	result_visible = false
	if next_button:
		next_button.visible = false
	current_quiz.clear()
	visible = false


func _update_spectator_progress() -> void:
	if not spectator_mode or GameManager.quiz_collecting_peers or target_player_idx < 0 or target_player_idx >= GameManager.players.size():
		return
	var observing_ai := bool(GameManager.players[target_player_idx].get("is_ai", false))
	var expected_duration := _get_ai_think_seconds() if observing_ai else float(current_quiz.get("time_limit", PLAYER_QUIZ_SECONDS))
	var remaining := maxf(0.0, expected_duration - spectator_elapsed)
	if not observing_ai and GameManager.active_quiz_time_remaining > 0.0:
		remaining = minf(expected_duration, maxf(0.0, GameManager.active_quiz_time_remaining - 1.0))
	if timer_label:
		timer_label.text = ("AI 답변까지 약 %d초" if observing_ai else "답변 남은 시간  %d초") % ceili(remaining)
	if timer_bar:
		timer_bar.max_value = expected_duration
		timer_bar.value = remaining
	if spectator_guess_submitted:
		return
	if not observing_ai:
		explanation_label.text = "%s님이 답을 고르는 동안 나도 답을 찾아봐요.\n관전 정답 +5점은 에너지 동점 비교에 사용해요." % str(GameManager.players[target_player_idx].get("name", "친구"))
		return
	var next_stage := 0
	if spectator_elapsed >= SPECTATOR_CHOOSE_SECONDS:
		next_stage = 3
	elif spectator_elapsed >= SPECTATOR_COMPARE_SECONDS:
		next_stage = 2
	elif spectator_elapsed >= SPECTATOR_CLUE_SECONDS:
		next_stage = 1
	if next_stage == spectator_stage:
		if spectator_stage == 3:
			explanation_label.text = "AI가 답을 고르고 있어요. 나도 한 번 도전해요. (%d초 남음)" % ceili(remaining)
		return
	spectator_stage = next_stage
	var player_name: String = str(GameManager.players[target_player_idx].get("name", "다른 플레이어")) if GameManager and target_player_idx < GameManager.players.size() else "다른 플레이어"
	match spectator_stage:
		0:
			explanation_label.text = "%s님이 답을 고르고 있어요. 나도 한 번 도전해요." % player_name
		1:
			explanation_label.text = "질문과 보기를 읽고 내 답을 골라요."
		2:
			explanation_label.text = "관전 도전은 한 번만 선택할 수 있어요."
		3:
			explanation_label.text = "AI 답변까지 %d초 · 아직 도전하지 않았다면 답을 골라요." % ceili(remaining)

func _get_ai_think_seconds() -> float:
	if current_quiz.has("ai_think_seconds"):
		return float(current_quiz["ai_think_seconds"])
	if GameManager:
		return float(GameManager.AI_QUIZ_THINK_SECONDS)
	return 8.9


func _on_game_quiz_resolved(player_idx: int, is_correct: bool) -> void:
	if player_idx == target_player_idx and spectator_mode and not spectator_joined:
		cancel_quiz()
		return
	if not visible or player_idx != target_player_idx:
		return
	if not spectator_mode:
		# In an online game the host can time out a slow client first. Always
		# show the authoritative result, not a stale local answer timer.
		if is_active or answer_sent or not current_quiz.is_empty():
			submitted_choice = GameManager.last_quiz_choice
			_show_result(is_correct, "시간 초과 · 답변 없음" if submitted_choice.is_empty() else "", false)
		return
	var selected_answer := _get_observed_answer(is_correct)
	_reveal_selected_answer(selected_answer)
	var player_name: String = str(GameManager.players[player_idx].get("name", "다른 플레이어")) if GameManager and player_idx < GameManager.players.size() else "다른 플레이어"
	var result_lines: Array[String] = []
	if spectator_guess_submitted:
		result_lines.append(("내 관전 도전: 정답 · 동점 비교 점수 +%d" % spectator_bonus_score) if spectator_guess_correct else "내 관전 도전: 오답 · 동점 비교 점수 +0")
	result_lines.append("%s님의 선택: %s" % [player_name, selected_answer])
	_show_result(is_correct, "\n".join(result_lines), false)


func _get_observed_answer(is_correct: bool) -> String:
	if not GameManager.last_quiz_choice.is_empty():
		return GameManager.last_quiz_choice
	var correct_answer := str(current_quiz.get("answer", ""))
	if is_correct:
		return correct_answer
	return "답변 없음 (시간 초과)"


func _reveal_selected_answer(selected_answer: String) -> void:
	for child in choice_container.get_children():
		if child is Button:
			child.disabled = true
			var answer_value := str(child.get_meta("answer_value", ""))
			child.set_meta("was_selected", answer_value == selected_answer)
			if answer_value == selected_answer:
				child.add_theme_stylebox_override("disabled", UI.button_style(Color("4b4020"), UI.GOLD, 10, 14.0, 8.0))
				child.add_theme_color_override("font_disabled_color", Color("fff5cf"))
			else:
				child.add_theme_stylebox_override("disabled", UI.button_style(Color("172a32"), Color("304c55"), 10, 14.0, 8.0))
				child.add_theme_color_override("font_disabled_color", Color("71868b"))


func _on_choice_pressed(choice: String) -> void:
	if spectator_mode:
		_on_spectator_choice_pressed(choice)
		return
	if not is_active:
		return
	submitted_choice = choice
	_reveal_selected_answer(choice)
	var correct_answer := str(current_quiz.get("answer", ""))
	_show_result(choice == correct_answer)


func _can_submit_spectator_guess() -> bool:
	var local_idx := _local_player_index()
	return spectator_mode \
		and not spectator_guess_submitted \
		and GameManager != null \
		and local_idx >= 0 \
		and target_player_idx != local_idx \
		and GameManager.players.size() > 0 \
		and local_idx < GameManager.players.size() \
		and not bool(GameManager.players[local_idx].get("is_ai", false)) \
		and GameManager.current_state == GameManager.TurnState.RESOLVING_QUIZ \
		and GameManager.active_quiz_player_idx == target_player_idx


func _on_spectator_choice_pressed(choice: String) -> void:
	if not spectator_joined or not panel.visible or not _can_submit_spectator_guess():
		return
	spectator_guess_submitted = true
	quiz_skip_button.hide()
	private_spectator_choice = choice
	_reveal_selected_answer(choice)
	explanation_label.text = "내 답안을 제출했어요. 함께 확인할 때까지 비공개예요."
	hint_label.text = "모두 답하면 함께 정답을 확인해요."
	if NetworkManager.is_online:
		NetworkManager.request_spectator_guess(target_player_idx, choice)
	else:
		GameManager.submit_spectator_quiz_guess(_local_player_index(), target_player_idx, choice)


func _on_time_out() -> void:
	if not is_active:
		return
	submitted_choice = ""
	_show_result(false, "시간 초과 · 답변 없음")


func _show_result(is_correct: bool, prefix: String = "", should_submit_result: bool = true) -> void:
	if should_submit_result and not _exploration_has_ended() and GameManager.current_state == GameManager.TurnState.RESOLVING_QUIZ and GameManager.active_quiz_player_idx == target_player_idx:
		if answer_sent: return
		answer_sent = true
		is_active = false
		for child in choice_container.get_children(): child.disabled = true
		explanation_label.text = "답안을 제출했어요. 친구들의 답을 기다려요."
		quiz_completed.emit(is_correct)
		if NetworkManager.is_online:
			NetworkManager.request_quiz_answer(target_player_idx, submitted_choice)
		else:
			GameManager.on_network_quiz_resolved(target_player_idx, is_correct, submitted_choice)
		return
	is_active = false
	spectator_mode = false
	result_visible = true
	_refresh_quiz_surface()
	choice_container.visible = false
	_set_result_layout(true)
	for child in choice_container.get_children():
		if child is Button:
			child.disabled = true
	var explanation := str(current_quiz.get("explanation", ""))
	var my_choice := submitted_choice if target_player_idx == _local_player_index() else private_spectator_choice
	var reason := str((current_quiz.get("choice_feedback", {}) as Dictionary).get(my_choice, ""))
	if not reason.is_empty(): explanation = "내 선택 다시 보기 · %s\n%s" % [reason, explanation]
	var prefix_line := (prefix + "\n") if not prefix.is_empty() else ""
	var answer := str(current_quiz.get("answer", ""))
	var local_result := target_player_idx == _local_player_index() and target_player_idx < GameManager.players.size() and not bool(GameManager.players[target_player_idx].get("is_ai", false))
	var selection_line := "내 선택: %s\n" % submitted_choice if local_result and not submitted_choice.is_empty() else ""
	var result_owner := "내" if local_result else "%s님" % str(GameManager.players[target_player_idx].get("name", "친구"))
	if is_correct:
		var reward_energy: int = current_quiz.get("reward_energy", 2)
		title_label.text = "정답!  ·  에너지 +%d  ·  SP +%d" % [reward_energy, reward_energy]
		title_label.add_theme_color_override("font_color", UI.SUCCESS)
		explanation_label.text = "%s\n\n정답: %s\n\n%s%s%s 보상: 부품 1개 · 에너지 +%d · SP +%d" % [explanation, answer, prefix_line, selection_line, result_owner, reward_energy, reward_energy]
	else:
		var shielded := target_player_idx >= 0 and target_player_idx < GameManager.players.size() and bool(GameManager.players[target_player_idx].get("shield", false))
		var penalty := "방패를 사용해 후퇴를 막았어요." if shielded else "게임판에서 1칸 뒤로 이동해요."
		title_label.text = "정답 확인"
		title_label.add_theme_color_override("font_color", UI.GOLD)
		explanation_label.text = "%s\n\n정답: %s\n\n%s%s%s" % [explanation, answer, prefix_line, selection_line, penalty]
	category_badge.text = "왜 그럴까요?  ·  " + str(current_quiz.get("category", "에너지 상식"))
	# Reward/result words remain distinguishable, while the longer explanation
	# stays high contrast instead of a red/green block of small body text.
	explanation_label.add_theme_color_override("font_color", UI.TEXT)
	hint_label.text = "이유를 읽고 다음을 눌러요."
	var correct_answer := str(current_quiz.get("answer", ""))
	for child in choice_container.get_children():
		if child is Button:
			var answer_value := str(child.get_meta("answer_value", ""))
			if answer_value == correct_answer:
				child.add_theme_stylebox_override("disabled", UI.button_style(Color("173b2d"), UI.SUCCESS, 10, 14.0, 8.0))
				child.add_theme_color_override("font_disabled_color", Color("ddffe8"))
			elif bool(child.get_meta("was_selected", false)):
				child.add_theme_stylebox_override("disabled", UI.button_style(Color("47272c"), UI.DANGER, 10, 14.0, 8.0))
				child.add_theme_color_override("font_disabled_color", Color("ffe0e0"))
	if timer_bar:
		timer_bar.visible = false
	if timer_label:
		timer_label.visible = true
	result_duration_seconds = result_reading_seconds(current_quiz, GameManager.learning_grade)
	result_seconds_remaining = result_duration_seconds
	timer_label.text = "해설 읽기 · %d초" % ceili(result_seconds_remaining)
	next_button.text = "다음 · 부품 고르기" if is_correct and local_result else "다음"
	next_button.visible = true
	if panel.visible: next_button.grab_focus()


static func result_reading_seconds(quiz: Dictionary, grade: int = 5) -> float:
	return GameManager.quiz_result_reading_seconds(quiz, grade)


func _dismiss_result() -> void:
	if not result_visible:
		return
	result_visible = false
	next_button.visible = false
	visible = false
	if target_player_idx == _local_player_index():
		GameManager.finish_quiz_review(_local_player_index())
	review_completed.emit()


func close_top_overlay() -> bool:
	if result_visible and visible:
		_dismiss_result()
		return true
	if visible and spectator_mode and not spectator_guess_submitted:
		if spectator_joined:
			spectator_joined = false
			_refresh_quiz_surface()
			_focus_quiz()
		else:
			_skip_quiz()
		return true
	return false


func _set_result_layout(show_result: bool) -> void:
	if not result_scroll:
		return
	question_label.visible = not show_result
	if diagram_row: diagram_row.visible = not show_result and current_quiz.has("diagram")
	hint_label.visible = not show_result
	result_scroll.set_anchors_preset(Control.PRESET_TOP_WIDE)
	result_scroll.offset_left = 50.0
	result_scroll.offset_top = 120.0 if show_result else 528.0
	result_scroll.offset_right = -50.0
	result_scroll.offset_bottom = 564.0 if show_result else 602.0
	result_scroll.scroll_vertical = 0
	explanation_label.custom_minimum_size.y = 60.0
	explanation_label.add_theme_font_size_override("font_size", 24 if show_result else 20)
	timer_label.offset_top = -36.0 if show_result else -48.0
	timer_label.offset_bottom = -8.0 if show_result else -20.0

func _apply_commercial_ui() -> void:
	var dimmer := get_node_or_null("Dimmer") as ColorRect
	if dimmer:
		dimmer.color = Color(0.005, 0.02, 0.03, 0.84)
	if panel:
		panel.add_theme_stylebox_override("panel", UI.padded_panel(UI.PANEL, UI.BORDER_MUTED, 20.0, 18))
	if title_label:
		title_label.add_theme_color_override("font_color", UI.GOLD)
	if category_badge:
		category_badge.add_theme_color_override("font_color", UI.TEAL)
	if question_label:
		question_label.add_theme_color_override("font_color", UI.TEXT)
		question_label.add_theme_font_size_override("font_size", 24)
	if hint_label:
		hint_label.add_theme_color_override("font_color", UI.TEXT_MUTED)
	if timer_label:
		timer_label.add_theme_color_override("font_color", UI.GOLD)
	diagram_row = HBoxContainer.new()
	diagram_row.name = "QuestionDiagram"
	diagram_row.set_anchors_preset(Control.PRESET_TOP_WIDE)
	diagram_row.offset_left = 90.0
	diagram_row.offset_right = -90.0
	diagram_row.offset_top = 159.0
	diagram_row.offset_bottom = 218.0
	diagram_row.add_theme_constant_override("separation", 16)
	diagram_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	diagram_row.visible = false
	panel.add_child(diagram_row)
	timer_bar = ProgressBar.new()
	timer_bar.name = "TimerBar"
	timer_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	timer_bar.offset_left = 48.0
	timer_bar.offset_top = -16.0
	timer_bar.offset_right = -48.0
	timer_bar.offset_bottom = -8.0
	timer_bar.show_percentage = false
	timer_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	timer_bar.add_theme_stylebox_override("background", UI.progress_background())
	timer_bar.add_theme_stylebox_override("fill", UI.progress_fill(UI.GOLD))
	panel.add_child(timer_bar)
	result_scroll = ScrollContainer.new()
	result_scroll.name = "ExplanationScroll"
	result_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	result_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	panel.add_child(result_scroll)
	explanation_label.reparent(result_scroll)
	explanation_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	explanation_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	explanation_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	explanation_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_set_result_layout(false)
	next_button = Button.new()
	next_button.name = "NextButton"
	next_button.text = "다음 · 보드로"
	next_button.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	next_button.offset_left = 270.0
	next_button.offset_top = -86.0
	next_button.offset_right = -270.0
	next_button.offset_bottom = -44.0
	next_button.add_theme_font_size_override("font_size", 19)
	UI.apply_primary_button(next_button)
	next_button.pressed.connect(_dismiss_result)
	next_button.visible = false
	panel.add_child(next_button)
