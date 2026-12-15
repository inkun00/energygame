extends SceneTree
## Only the inputs and elapsed ticks drive motion. No scores are submitted.
const Keys = preload("res://scripts/minigames/MiniGameInput.gd")
const DT := 1.0 / 60.0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, note: String) -> void:
	if not ok:
		failures += 1
		push_error("[FAIL] " + note)

func step(game, key: int, count: int) -> void:
	Keys.release_all()
	if key: Keys.set_touch(key, true)
	for i in count:
		game._process(DT)
		game.hero._process(DT)
	Keys.release_all()

func _run() -> void:
	var hub = load("res://scripts/ui/StandaloneMiniGames.gd").new()
	root.add_child(hub)
	root.get_node("GameManager").set_process(false)
	hub.open_request("hub")
	for id in ["solar_align","battery_relay","heat_leak","standby_hunt","hydro_gate","energy_sort","wind_rhythm","grid_balance"]:
		hub._start_game(id)
		await process_frame
		hub.modal._start_practice()
		var game = hub.modal._current_arcade()
		var hero = game.hero
		var animator: AnimationPlayer = hero.board_animator
		check(animator != null, id + " uses a rigged character")
		match id:
			"solar_align":
				var gate: Dictionary = game.panel_gates[0]
				var lane := (int(gate.correct_lane) + 1) % 3
				game.hero_body.position.x = game.LANES[lane]
				gate.node.position.z = game.hero_body.position.z - 0.20
				game._update_course(DT)
				check(gate.resolved and game.action_fx.marks.back().kind == &"glance", "sunlight glances off wrong panel")
				for tick in 16:
					game.action_fx.advance(DT)
					game._update_course(DT)
				check(not gate.node.visible and game.action_fx.marks.is_empty(), "passed panels and rays clear the runner")
			"wind_rhythm","grid_balance":
				var origin: Vector3 = hero.position
				step(game, KEY_W if id == "grid_balance" else KEY_D, 30)
				check(animator.current_animation == &"operate" and hero.position == origin, id + " planted operation")
				step(game, 0, 55)
				check(hero.position == origin and animator.current_animation == &"idle", id + " stationary on release")
			"energy_sort":
				step(game, KEY_D, 6)
				var old_offset: float = game.icon_anchor.position.x - game.hero_x
				step(game, KEY_A, 1)
				check(absf(game.icon_anchor.position.x - game.hero_x - old_offset) < 0.3, "parcel stays close on reversal")
				step(game, KEY_A, 14)
				check(game.hero.rig.wrist_error < 0.045 and game.icon_anchor.position.x < game.hero_x - 0.15, "both hands retain the parcel facing left")
				step(game, KEY_A, 82)
				check(game.icon_anchor.visible and game.icon_anchor.position.x > game.hero_x, "carry on the return-facing side")
			_:
				var key := KEY_A if id in ["standby_hunt","battery_relay"] else KEY_D
				step(game, key, 95)
				var edge: float = hero.position.x
				step(game, key, 5)
				check(is_equal_approx(edge, hero.position.x) and animator.current_animation == &"idle", id + " rests at boundary")
				check(hero.shadow_mesh.visible, id + " feet have ground contact")
				step(game, KEY_D if key == KEY_A else KEY_A, 1)
				check(not is_equal_approx(edge, hero.position.x), id + " moves away immediately")
				if id == "battery_relay":
					check(game.cargo_orb.position.distance_to(hero.position) < 1.22 and hero.rig.wrist_error < 0.045, "charge follows both hands on the current step")
				if id == "hydro_gate":
					step(game, KEY_W, 1)
					var last := 0.0
					for i in 85:
						step(game, 0, 1)
						if game.hero_floor_index >= 0: break
						check(animator.current_animation == &"jump" and animator.current_animation_position >= last-0.0001, "continuous jump over platforms")
						last = animator.current_animation_position
					check(game.hero_floor_index >= 0 and animator.current_animation == &"idle", "land on platform")
		hub.modal._finish_practice()
		check(hub.modal.is_guide_open() and Keys.touch_keys.is_empty(), id+" restores guide")
		hub._show_menu()
		await process_frame
	hub.queue_free()
	await process_frame
	print("ArcadePoseContinuity failures=", failures)
	quit(1 if failures else 0)
