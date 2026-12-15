extends SceneTree

const INPUT = preload("res://scripts/minigames/MiniGameInput.gd")
const DEVICES = preload("res://scripts/minigames/StandbyDevices.gd")
const EXPECTED := {"TV": 1, "오디오": 4, "전자레인지": 2, "프린터": 3, "전기밥솥": 3}
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func _run() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	var seen := {}
	for device in DEVICES.for_round(rng):
		if EXPECTED.has(device.name):
			_check(device.standby == EXPECTED[device.name], device.name + " · 2011년 평균 반올림")
			seen[device.name] = true
		_check(device.standby <= 4 and device.standby >= 0, device.name + " · 채점 범위")
	_check(seen.size() == EXPECTED.size(), "조사값 적용 대상")
	var gm = root.get_node("GameManager")
	gm.set_process(false)
	var players: Array[Dictionary] = [{"name": "학생", "is_ai": false}]
	gm.setup_game(players, 600)
	Input.emulate_touch_from_mouse = "--touch" in OS.get_cmdline_user_args()
	var modal = load("res://scenes/MiniGameModal.tscn").instantiate()
	root.add_child(modal)
	var data: Dictionary = gm.MINIGAME_DEFINITIONS.standby_hunt.duplicate(true)
	data.merge({"seed": 31, "round_id": 987, "phase": "ready"}, true)
	gm.active_minigame = data.duplicate(true)
	gm.minigame_waiting_for_start = true
	modal._on_minigame_started(data)
	modal.guide_practice_button.pressed.emit()
	modal.set_process(false)
	var game = modal.standby_arcade
	game.set_process(false)
	await process_frame
	var source := game.get_node_or_null("PowerSource") as Label
	_check(source != null, "게임용 예시와 출처를 구분하는 안내")
	_check("12 W" in game.device_records[0].label.text, "사용 전력의 W 단위")
	if source != null:
		_check("게임 예시" in source.text and "한국전기연구원" not in source.text, "사용 전력은 게임 예시")
		for device in DEVICES.for_round(rng):
			var record := {"name": device.name, "waste": false, "watt": device.active}
			_check("한국전기연구원" not in game._power_note(record), device.name + " · 사용 중 출처")
			if device.standby == 0:
				continue
			record.waste = true
			record.watt = device.standby
			var note: String = game._power_note(record)
			var has_source: bool = EXPECTED.has(device.name) or device.name in ["디지털 피아노", "카메라 충전기"]
			_check("게임 예시" in note and ("한국전기연구원" in note) == has_source, device.name + " · 대기 중 출처")
		for tick in range(80):
			INPUT.simulate_demonstration(game, &"_process", 1.0 / 60.0, [KEY_D])
			if game.hero.position.x >= 3.8:
				break
		for tick in range(30):
			INPUT.simulate_demonstration(game, &"_process", 1.0 / 60.0, [])
		_check("한국전기연구원" in source.text and "2011" in source.text and "1.27 W" in source.text and "1 W" in source.text, "TV 조사값과 게임값")
		_check("대기 중 · 1 W" in game.device_records[1].label.text, "TV 대기전력")
		await _capture("tv")
		INPUT.simulate_demonstration(game, &"_process", 1.0 / 60.0, [KEY_SPACE])
		INPUT.simulate_demonstration(game, &"_process", 1.0 / 60.0, [])
		_check("대기 중 · 1 W" in game.device_records[1].label.text and "1.27 W" in source.text, "손이 닿기 전에는 전력과 출처 유지")
		for tick in range(36):
			INPUT.simulate_demonstration(game, &"_process", 1.0 / 60.0, [])
			if game.device_records[1].resolved:
				break
		_check(game.device_records[1].resolved and game.hero.rig.reach_weight > 0.99, "손을 뻗어 플러그에 닿은 순간 차단")
		_check("0 W" in game.device_records[1].label.text and "1 W" in game.saved_label.text, "전원 차단과 줄어든 전력")
		_check("1.27 W" not in source.text, "차단 후 이전 출처 지우기")
		await _capture("cut")
	modal.cancel_minigame()
	gm.stop_game()
	modal.queue_free()
	await process_frame
	print("[StandbyPowerSource] failures=%d" % failures)
	quit(1 if failures else 0)

func _capture(stage: String) -> void:
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		_check(image.save_png("res://.godot/standby_%d_%s.png" % [image.get_width(), stage]) == OK, "화면 저장")
