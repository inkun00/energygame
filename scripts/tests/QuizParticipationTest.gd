extends SceneTree

var gm: Node
var quiz: Control
var planner: Control
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func click(button: Button) -> void:
	await process_frame
	await process_frame
	check(button.is_visible_in_tree(), "Button must be reachable: " + button.text)
	var point := button.get_global_rect().get_center()
	var move := InputEventMouseMotion.new()
	move.position = point
	root.push_input(move, true)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event, true)
		await process_frame

func capture(label: String) -> void:
	if "--snapshots" not in OS.get_cmdline_user_args(): return
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/quiz-" + label + ".png")

func begin_question(target: int) -> void:
	gm.total_turns += 1
	gm.current_turn_idx = target
	gm.current_state = gm.TurnState.RESOLVING_QUIZ
	gm.active_quiz_player_idx = target
	gm.active_quiz_data = {"id": str(gm.total_turns), "question": "태양광 패널은 무엇으로 전기를 만들까요?",
		"options": ["햇빛", "바람", "물", "석탄"], "answer": "햇빛", "time_limit": 25.0,
		"explanation": "태양광 패널은 햇빛을 전기로 바꿔요."}
	gm.active_quiz_time_remaining = 26.0
	gm.turn_changed.emit(target)
	gm.quiz_requested.emit(target, gm.active_quiz_data)

func check_rewards() -> void:
	seed(193)
	var seen := {}
	var previous := {}
	for i in 100:
		var idx := i % 2
		gm._offer_quiz_component(idx)
		var cards: Array = gm.component_choices[idx].options.duplicate()
		check(cards.size() == 3, "Each reward offers three parts")
		for item in cards:
			check(gm.ITEM_DEFINITIONS.has(item) and cards.count(item) == 1, "Each card is valid and distinct")
			seen[item] = true
		cards.sort()
		check(cards != previous.get(idx, []), "No repeated combination for the same player")
		previous[idx] = cards
	check(seen.size() == gm.ITEM_DEFINITIONS.size(), "All parts appear in the seeded sample")

func _run() -> void:
	create_timer(60).timeout.connect(func(): quit(1))
	gm = root.get_node("GameManager")
	var configs: Array[Dictionary] = [{"name": "나", "is_ai": false}, {"name": "지우", "is_ai": false},
		{"name": "민준", "is_ai": false}, {"name": "서윤", "is_ai": false}]
	gm.setup_game(configs, 600)
	check_rewards()
	gm.stop_game()
	var main = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main._on_start_game_requested(configs, 600)
	gm.confirm_adventure_ready(0)
	await create_timer(0.2).timeout
	gm.set_process(false)
	quiz = main.game_board.quiz_modal
	planner = main.game_board.hud.adventure_planner
	gm.players[0].inventory.solar_panel = 2
	gm.players[1].inventory.solar_panel = 7
	begin_question(1)
	await create_timer(0.35).timeout
	check(quiz.invitation.visible and not quiz.panel.visible and planner.summary.visible, "Invitation leaves my materials available")
	await capture("invitation")
	await click(planner.summary_toggle)
	check(planner.summary_expanded and planner.summary_details.visible, "Expand the current player's materials before joining")
	await click(planner.summary_toggle)
	await click(quiz.bag_button)
	check(planner.catalog.visible and not quiz.invitation.visible, "Catalog covers invitation")
	check(planner.inventory_labels.solar_panel.text == "2개" and planner.recipe_cards.size() == gm.CONSTRUCTION_PROJECTS.size(), "Own parts and all plans")
	await capture("catalog")
	for id in gm.ITEM_DEFINITIONS:
		var button: Button = planner.material_buttons[id]
		var scroller := button.get_parent().get_parent() as ScrollContainer
		scroller.ensure_control_visible(button)
		await click(button)
		var info: Control = planner.material_info
		check(info.visible and info.title.text == gm.ITEM_DEFINITIONS[id].name, "Bag description for " + id)
		check(info.explanation.text.split("\n").size() == 2 and info.picture.texture != null, "Simple description and matching picture for " + id)
		if id == "solar_panel": await capture("info-bag")
		await click(info.close_button)
		check(planner.catalog.visible and not info.visible, "Return to the same bag")
	gm._process(1.0)
	check(gm.active_quiz_time_remaining < 26.0, "Opening the bag does not pause the quiz")
	await click(planner.catalog_close_button)
	await click(quiz.skip_button)
	check(not quiz.visible and not gm._awaiting_quiz_peers(), "Decline removes observer from response wait")
	quiz.restore_online_quiz()
	check(not quiz.visible and not gm.submit_spectator_quiz_guess(0, 1, "햇빛").accepted, "Decline persists and seals this question")
	await click(planner.catalog_open_button)
	check(planner.catalog.visible, "Bag remains accessible after decline")
	gm.on_network_quiz_resolved(1, false, "물")
	check(not quiz.visible and planner.catalog.visible and gm.players[0].bonus_quiz_score == 0, "No forced review or penalty")
	begin_question(2)
	check(planner.catalog.visible and not quiz.panel.visible, "A new peer quiz never closes my bag")
	await click(planner.catalog_close_button)
	await click(quiz.join_button)
	await create_timer(0.3).timeout
	check(quiz.panel.visible and not quiz.invitation.visible, "I can join the next quiz")
	await capture("joined")
	await click(quiz.quiz_bag_button)
	check(planner.catalog.visible and not quiz.panel.visible, "Browse during participation")
	await click(planner.catalog_close_button)
	check(quiz.panel.visible and not quiz.spectator_guess_submitted, "Return without submitting")
	await click(quiz.choice_container.get_child(0))
	check(quiz.spectator_guess_submitted and not quiz.quiz_skip_button.visible, "A submitted answer cannot be revoked")
	await click(quiz.quiz_bag_button)
	gm.on_network_quiz_resolved(2, true, "햇빛")
	check(planner.catalog.visible and not quiz.panel.visible, "Reveal never takes focus from the bag")
	await click(planner.catalog_close_button)
	check(quiz.result_visible and quiz.panel.visible and gm.players[0].bonus_quiz_score == gm.SPECTATOR_QUIZ_BONUS_SCORE, "Return to one credited result")
	await click(quiz.next_button)
	begin_question(1)
	gm.on_network_quiz_resolved(1, false, "물")
	check(gm.quiz_collecting_peers, "Allow undecided observers the original grace period")
	await click(quiz.skip_button)
	check(not gm.quiz_collecting_peers and not quiz.visible, "Declining during grace releases the pending reveal")
	begin_question(0)
	check(quiz.is_active and quiz.panel.visible and not quiz.invitation.visible and not planner.summary.visible, "Own question remains mandatory")
	check(not gm.skip_spectator_quiz(0, 0), "Owner cannot decline their own question")
	await create_timer(0.3).timeout
	await click(quiz.choice_container.get_child(0))
	check(quiz.result_visible and gm.component_choices.has(0), "A correct answer queues a reward")
	await click(quiz.next_button)
	var reward: Control = main.game_board.hud.learning_village_ui
	check(reward.option_buttons.size() == 3, "Three reward cards are displayed")
	await capture("reward")
	for i in 3:
		await click(reward.info_buttons[i])
		var id: String = reward.option_buttons[i].get_meta("item_id")
		check(reward.material_info.visible and reward.material_info.title.text == gm.ITEM_DEFINITIONS[id].name, "Card explanation matches option")
		if i == 0: await capture("info-reward")
		reward.option_buttons[i].pressed.emit()
		check(gm.component_choices.has(0) and gm.component_choices[0].remaining == 23.0, "Reading time granted once and selection blocked")
		await click(reward.material_info.close_button)
	var item: String = reward.option_buttons[1].get_meta("item_id")
	var before: int = gm.players[0].inventory[item]
	await click(reward.option_buttons[1])
	check(gm.players[0].inventory[item] == before + 1 and not gm.component_choices.has(0), "Only the clicked card is granted")
	gm.stop_game()
	main.queue_free()
	await process_frame
	print("QuizParticipation failures=", failures)
	quit(1 if failures else 0)
