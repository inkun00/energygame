extends SubViewportContainer
class_name HeatLeakDash3D

## 여름 냉방 중 열린 창문을 직접 닫는 30초 3D 아케이드.
## 창문이 열려 있는 동안 더운 공기가 들어와 에어컨 사용 속도가 증가합니다.
signal arcade_event(points: int, success: bool, message: String, count_correct: bool)

const MINIGAME_INPUT = preload("res://scripts/minigames/MiniGameInput.gd")
const PLAYER_PAWN = preload("res://scripts/player/PlayerPawn.gd")
const VISUAL_STYLE = preload("res://scripts/minigames/MiniGameVisualStyle.gd")
const MotionLayer = preload("res://scripts/minigames/ArcadeMotionLayer.gd")
var motion := MotionLayer.new()
const WINDOW_MODEL = preload("res://assets/third_party/kenney/standby_house/wallWindow.glb")
const COOLER_MODEL = preload("res://assets/models/arcade/cooler.glb")
const FLOOR_MODEL = preload("res://assets/third_party/kenney/standby_house/floorFull.glb")
const WINDOW_X := [-6.0, -3.6, -1.2, 1.2, 3.6, 6.0]
const RUN_SPEED := 6.3
const CLOSE_REACH := 0.76
const WAVE_INTERVAL := 6.0
const WAVE_PROFILES := [[0.0, 5.0, 12.0, 17.0, 24.0], [0.0, 6.0, 11.0, 18.0, 23.0], [0.0, 7.0, 12.0, 19.0, 25.0]]
const WAVE_COUNT := 5
const OPEN_PER_WAVE := 3
const BASE_COOLING_USE := 0.10
const OPEN_WINDOW_USE := 0.42

var closing := {}
var latch_age := 0.0
var pace := 0.0
var viewport: SubViewport
var world: Node3D
var hero: Node3D
var windows: Array[Dictionary] = []
var temperature_label: Label
var leak_label: Label
var heater_label: Label
var preview_label: Label
var cooling_use_bar: ProgressBar
var action_label: Label
var flash: ColorRect
var ac_power_cells: Array[MeshInstance3D] = []
var cool_air: Array[MeshInstance3D] = []
var power_active_material: StandardMaterial3D
var power_efficient_material: StandardMaterial3D
var power_idle_material: StandardMaterial3D
var hot_air_material: StandardMaterial3D
var cool_air_material: StandardMaterial3D
var usage_before_close := 0.0
var usage_after_close := 0.0
var comparison_remaining := 0.0
var hero_x := 0.0
var elapsed := 0.0
var cooling_used := 0.0
var room_temperature := 24.0
var closed_count := 0
var next_wave := 1
var game_seed := 1
var space_was_down := false
var running := false
var notice := "A/D 이동 · 열린 창문 앞에서 Space로 닫기"
var notice_remaining := 3.0
var flash_remaining := 0.0

func _init() -> void:
	add_child(motion)

func _ready() -> void:
	stretch = true
	custom_minimum_size = Vector2(0, 286)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_world()
	motion.attach(self, world, _draw_window_motion)
	_build_overlay()
	set_process(true)

func setup(player_data: Dictionary, round_seed: int) -> void:
	motion.clear()
	closing = {}
	pace = 0.0
	if not motion.reduced: viewport.get_node("ArcadeHorizon").get_child(0).breeze = 14.0
	game_seed = round_seed
	hero_x = 0.0
	elapsed = 0.0
	cooling_used = 0.0
	room_temperature = 24.0
	closed_count = 0
	next_wave = 1
	space_was_down = false
	notice = MINIGAME_INPUT.hint("heat_leak", "A/D 이동 · 열린 창문 앞에서 Space로 닫기")
	notice_remaining = 3.0
	flash_remaining = 0.0
	usage_before_close = 0.0
	usage_after_close = 0.0
	comparison_remaining = 0.0
	_spawn_hero(player_data)
	for window in windows:
		window["open"] = false
		window["closed"] = true
		window["since"] = 0.0
		window["open_amount"] = 0.0
		(window["hinge"] as Node3D).rotation.y = 0.0
		_update_window_visual(window)
	_spawn_wave(0)
	_update_overlay()
	running = true

func tutorial_demo_step(demo_time: float) -> Dictionary:
	if closed_count >= 3:
		return {"keys": [], "hint": "더운 공기가 들어오는 창을 닫을 때마다 에어컨의 전기 사용량이 줄었어요.", "done": demo_time >= 9.0}
	if demo_time < 1.3:
		return {"keys": [], "hint": "열린 창에서 빨간 바람이 들어와요. 화면의 냉방 전기 사용량을 살펴봐요."}
	var nearest_gap := INF
	for window in windows:
		if bool(window["open"]):
			var gap := float(window["x"]) - hero_x
			if absf(gap) < absf(nearest_gap):
				nearest_gap = gap
	if absf(nearest_gap) > CLOSE_REACH * 0.75:
		return {"keys": [KEY_A if nearest_gap < 0 else KEY_D], "hint": "빨간 바람이 들어오는 가까운 창으로 이동해요."}
	if demo_time < 2.5 + closed_count * 2.2:
		return {"keys": [], "hint": "열린 창 앞에 멈췄어요. 창을 닫으면 냉방 전력은 어떻게 달라질까요?"}
	return {"keys": [KEY_SPACE], "hint": "닫기 키를 눌러 바람을 막고 전기 사용량의 변화를 봐요."}

func set_running(value: bool) -> void:
	running = value
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if value else SubViewport.UPDATE_DISABLED
	if is_instance_valid(hero):
		hero.call("_set_avatar_animation_state", false)

static func wave_positions(round_seed: int, wave: int) -> Array[int]:
	var choices: Array[int] = [0, 1, 2, 3, 4, 5]
	var wave_rng := RandomNumberGenerator.new()
	wave_rng.seed = round_seed + wave * 65537
	for index in range(choices.size() - 1, 0, -1):
		var swap_index := wave_rng.randi_range(0, index)
		var saved := choices[index]
		choices[index] = choices[swap_index]
		choices[swap_index] = saved
	return choices

static func score_for_close(open_seconds: float) -> int:
	return maxi(35, 110 - roundi(maxf(0.0, open_seconds) * 11.0))

static func wave_time(round_seed: int, wave: int) -> float:
	return float(WAVE_PROFILES[posmod(round_seed, WAVE_PROFILES.size())][clampi(wave, 0, WAVE_COUNT - 1)])

func _build_world() -> void:
	viewport = SubViewport.new()
	viewport.name = "HeatLeakViewport"
	viewport.size = Vector2i(960, 286)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.handle_input_locally = false
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_2X
	add_child(viewport)
	world = Node3D.new()
	viewport.add_child(world)
	VISUAL_STYLE.add_environment(world, "indoor")
	VISUAL_STYLE.add_key_light(world, Vector3(-46, -22, 0), "indoor")
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	VISUAL_STYLE.frame_course(viewport, camera, 6.9, 16.8)
	camera.position = Vector3(0.0, 4.35, 13.0)
	camera.current = true
	world.add_child(camera)
	camera.look_at(Vector3(0.0, 1.55, 0.0), Vector3.UP)
	_box(world, Vector3(0.0, -0.20, 0.0), Vector3(16.4, 0.35, 5.3), VISUAL_STYLE.CREAM)
	_box(world, Vector3(0.0, 3.43, -1.42), Vector3(16.0, 0.85, 0.18), VISUAL_STYLE.WALL)
	_box(world, Vector3(0.0, 0.43, -1.42), Vector3(16.0, 0.86, 0.18), VISUAL_STYLE.WALL)
	_build_air_materials()
	_box(world,Vector3(0,0.21,-1.27),Vector3(16.0,0.4,0.16),Color("558d94"))
	for j in 7:
		_box(world,Vector3(-7.2+j*2.4,1.78,-1.45),Vector3(1.34,2.52,0.14),Color("efdcae"))
	for index in range(16):
		var floor_tile := FLOOR_MODEL.instantiate() as Node3D
		floor_tile.position = Vector3(-7.5 + float(index), -0.02, 0.25)
		world.add_child(floor_tile)
		VISUAL_STYLE.prepare_imported(floor_tile)
	for index in range(WINDOW_X.size()):
		_build_window(index)
	# 에어컨은 열린 창문 수에 따라 커지는 냉방 에너지 사용량을 보여 줍니다.
	VISUAL_STYLE.place_prop(world, COOLER_MODEL, Vector3(-7.40, 2.24, -0.92), Vector3(1.30, 0.73, 0.55))
	_label3d(world, "에어컨", Vector3(-7.40, 3.16, -0.65), Color("eaffff"))
	power_active_material = VISUAL_STYLE.material(Color("ffa067"), true)
	power_efficient_material = VISUAL_STYLE.material(Color("72e6d2"), true)
	power_idle_material = VISUAL_STYLE.material(Color("627d80"))
	for cell in range(7):
		var power_cell := _box(world, Vector3(-7.75 + float(cell) * 0.10, 2.64, -0.64), Vector3(0.065, 0.18, 0.03), Color("627d80"))
		power_cell.name = "AirConditionerPower%d" % cell
		ac_power_cells.append(power_cell)
	for index in range(4):
		var puff := _air_wisp(Vector3.ZERO, cool_air_material, Vector2(0.28, 0.10))
		puff.name = "CoolingAir%d" % index
		cool_air.append(puff)
	var sun := _sphere(world, Vector3(7.25, 4.15, -1.0), 0.42, Color("ffd45f"), true)
	sun.name = "SummerSun"

func _build_window(index: int) -> void:
	var x := float(WINDOW_X[index])
	var model := WINDOW_MODEL.instantiate() as Node3D
	model.name = "KenneyWindow%d" % index
	model.position = Vector3(x, 0.75, -1.36)
	model.scale = Vector3.ONE * 1.15
	world.add_child(model)
	VISUAL_STYLE.prepare_imported(model)
	var window_pane := model.find_child("window", true, false) as MeshInstance3D
	var bounds := window_pane.get_aabb()
	model.position.x += x - window_pane.to_global(bounds.get_center()).x
	var closed_bounds: AABB = (world.global_transform.affine_inverse() * window_pane.global_transform) * bounds
	# Place the hinge on the left stile, midway through the sash thickness.
	var hinge := Node3D.new()
	hinge.name = "SashHinge"
	window_pane.get_parent().add_child(hinge)
	hinge.transform = window_pane.transform.translated_local(Vector3(bounds.position.x, 0.0, bounds.get_center().z))
	window_pane.reparent(hinge)
	# Keep repeated window cues inside each window's lane and below the AC label.
	var status := _label3d(world, "열림 · 유입", Vector3(x, 2.72, -0.65), Color("ffb16f"))
	status.font_size = 32
	status.pixel_size = 0.007
	status.outline_size = 6
	var particles: Array[MeshInstance3D] = []
	for particle_index in range(5):
		var particle := _air_wisp(Vector3(x, 1.74 + float(particle_index) * 0.10, -0.30), hot_air_material, Vector2(0.48, 0.15))
		particles.append(particle)
	var reach_marker := _box(world, Vector3(x, 0.08, 1.12), Vector3(CLOSE_REACH * 2.0, 0.035, 0.42), Color("88f0b9"), true)
	reach_marker.visible = false
	var prompt := _label3d(world, MINIGAME_INPUT.hint("heat_leak", "Space 닫기"), Vector3(x, 2.30, 0.25), Color("b8ffd4"))
	prompt.font_size = 42
	prompt.pixel_size = 0.008
	prompt.outline_size = 5
	prompt.visible = false
	# The low push bar opens the hinged sash through two pivoting links.
	var handle := _box(world,Vector3(x,0.88,0.88),Vector3(1.83,0.075,0.078),Color("cc8137"))
	var links := []
	var folds := []
	_box(world,Vector3(x,2.63,-1.02),Vector3(2.08,0.055,0.078),Color("875433"))
	for side in [-1,1]:
		var post := _box(world,Vector3(x+side*0.88,0.82,-0.06),Vector3(0.045,0.048,1.98),Color("847354"))
		links.append(post)
		for j in 4:
			var fold := Node3D.new()
			world.add_child(fold)
			fold.position = Vector3(x+side*(0.63+j*0.087),2.59,-0.97+(0.044 if j%2 else 0.0))
			var fabric := _box(fold,Vector3(0,-0.88,0),Vector3(0.106,1.76,0.048),Color("58afb7") if j%2 else Color("83d1cb"))
			_box(fabric,Vector3(0,-0.78,0),Vector3(0.11,0.072,0.054),Color("f7e8b7"))
			folds.append(fold)
	windows.append({"handle": handle, "links": links, "folds": folds, "x": x, "model": model, "pane": window_pane, "hinge": hinge, "closed_bounds": closed_bounds, "status": status, "particles": particles, "reach_marker": reach_marker, "prompt": prompt, "open": false, "closed": true, "since": 0.0, "open_amount": 0.0})

func _spawn_hero(player_data: Dictionary) -> void:
	if is_instance_valid(hero):
		hero.queue_free()
	hero = PLAYER_PAWN.new()
	world.add_child(hero)
	var hero_data := player_data.duplicate(true)
	hero_data["index"] = 0
	hero.call("setup_arcade_player", hero_data, PLAYER_PAWN.ArcadePose.SIDE)
	hero.position = Vector3(0.0, 0.07, 1.25)
	hero.scale = Vector3.ONE * 2.45
	hero.use_arcade_rig()
	if hero.shadow_mesh:
		hero.shadow_mesh.visible = true
	VISUAL_STYLE.update_contact_shadow(hero, 0.07, 0.0)
	hero.call("_set_avatar_animation_state", false)
	VISUAL_STYLE.style_hero(hero)

func _build_overlay() -> void:
	temperature_label = _overlay_label(Vector2(20, 9), Vector2(300, 42), "실내 24.0°C  ·  밖 34°C", Color("fff0bf"), 20)
	leak_label = _overlay_label(Vector2(330, 9), Vector2(630, 42), "열린 창문 3개", Color("a8eaff"), 22)
	heater_label = _overlay_label(Vector2(655, 9), Vector2(940, 42), "냉방 +1.4/초", Color("ffd2a4"), 20)
	preview_label = _overlay_label(Vector2(170, 43), Vector2(650, 73), "", Color("fff0bf"), 18)
	cooling_use_bar = ProgressBar.new()
	cooling_use_bar.anchor_left = 675.0 / 960.0
	cooling_use_bar.anchor_right = 935.0 / 960.0
	cooling_use_bar.offset_top = 46.0
	cooling_use_bar.offset_bottom = 64.0
	cooling_use_bar.max_value = BASE_COOLING_USE + OPEN_WINDOW_USE * float(WINDOW_X.size())
	cooling_use_bar.show_percentage = false
	var cooling_fill := StyleBoxFlat.new()
	cooling_fill.bg_color = Color("ffa067")
	var cooling_background := StyleBoxFlat.new()
	cooling_background.bg_color = Color("173744")
	cooling_use_bar.add_theme_stylebox_override("fill", cooling_fill)
	cooling_use_bar.add_theme_stylebox_override("background", cooling_background)
	add_child(cooling_use_bar)
	action_label = _overlay_label(Vector2(95, 254), Vector2(865, 283), MINIGAME_INPUT.hint("heat_leak", "A/D 이동 · 열린 창문 앞에서 Space로 닫기"), Color("fff0bf"), 17)
	action_label.anchor_top = 1.0
	action_label.anchor_bottom = 1.0
	action_label.offset_top = -36.0
	action_label.offset_bottom = -7.0
	flash = ColorRect.new()
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.color = Color.TRANSPARENT
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(flash)

func _process(delta: float) -> void:
	motion.advance(delta)
	flash_remaining = maxf(0.0, flash_remaining - delta)
	comparison_remaining = maxf(0.0, comparison_remaining - delta)
	if flash_remaining <= 0.0:
		flash.color = Color.TRANSPARENT
	_animate_heat(delta)
	if not running:
		return
	elapsed += delta
	notice_remaining = maxf(0.0, notice_remaining - delta)
	while next_wave < WAVE_COUNT and elapsed >= wave_time(game_seed, next_wave):
		_spawn_wave(next_wave)
		next_wave += 1
	var active_count := _open_window_count()
	cooling_used += (BASE_COOLING_USE + OPEN_WINDOW_USE * float(active_count)) * delta
	room_temperature = clampf(room_temperature + (-0.15 + 0.22 * float(active_count)) * delta, 22.0, 30.0)
	var axis := float(int(MINIGAME_INPUT.is_pressed(KEY_D) or MINIGAME_INPUT.is_pressed(KEY_RIGHT)) - int(MINIGAME_INPUT.is_pressed(KEY_A) or MINIGAME_INPUT.is_pressed(KEY_LEFT)))
	if not closing.is_empty() and latch_age < 0.32: axis = 0.0
	pace = move_toward(pace,axis*RUN_SPEED,delta*80.0)
	hero_x = clampf(hero_x + pace * delta, -7.0, 7.0)
	if is_equal_approx(hero.position.x,hero_x): pace = 0.0
	hero.rig.lean = absf(pace)*0.016
	if axis != 0.0: motion.trail(&"step", Vector3(hero_x, 0.12, 1.3), 0.58, 0.26)
	if is_instance_valid(hero):
		hero.present_arcade_step(hero_x - hero.position.x)
		hero.position.x = hero_x
	var space_down := MINIGAME_INPUT.is_pressed(KEY_SPACE)
	if space_down and not space_was_down:
		_try_close()
	space_was_down = space_down
	_update_overlay()

func _spawn_wave(wave: int) -> void:
	var newly_opened := 0
	for window_index in _opening_candidates(wave):
		var window: Dictionary = windows[window_index]
		if bool(window["open"]):
			continue
		window["open"] = true
		window["closed"] = false
		window["since"] = elapsed
		_update_window_visual(window)
		var x := float(window["x"])
		motion.mark(&"gust", Vector3(x, 2.05, -1.02), Vector3(x, 1.05, 1.1), 1.12)
		newly_opened += 1
		if newly_opened >= OPEN_PER_WAVE:
			break
	if wave > 0:
		_notice("더운 바람! 창문 %d개가 열렸어요 · 빨간 공기가 들어와요" % newly_opened if newly_opened > 0 else "모든 창문이 열렸어요! 가까운 곳부터 닫으세요.")

func _opening_candidates(wave: int) -> Array[int]:
	var candidates: Array[int] = []
	for window_index in wave_positions(game_seed, wave):
		if not bool(windows[window_index]["open"]):
			candidates.append(window_index)
			if candidates.size() >= OPEN_PER_WAVE:
				break
	return candidates

func _try_close() -> void:
	var closest: Dictionary = {}
	var nearest := CLOSE_REACH
	for window in windows:
		var distance := absf(hero_x - float(window["x"]))
		if distance <= nearest:
			closest = window
			nearest = distance
	if closest.is_empty():
		_notice(MINIGAME_INPUT.hint("heat_leak", "열린 창문 가까이 이동해 Space를 누르세요."))
		return
	if not bool(closest["open"]):
		var handle: Vector3 = closest.handle.position
		hero.rig.mood = -1.0
		motion.mark(&"knock", handle, handle, 0.48)
		arcade_event.emit(15, false, "이미 닫힌 창문이에요. 열린 창문을 찾으세요!", false)
		_notice("이미 닫힌 창문이에요. 열린 창문을 찾으세요!")
		return
	closing = closest
	latch_age = 0.0
	pace = 0.0
	hero.rig.mood = 1.0
	var open_for := maxf(0.0, elapsed - float(closest["since"]))
	var points := score_for_close(open_for)
	usage_before_close = BASE_COOLING_USE + OPEN_WINDOW_USE * float(_open_window_count())
	closest["open"] = false
	closest["closed"] = true
	closed_count += 1
	usage_after_close = BASE_COOLING_USE + OPEN_WINDOW_USE * float(_open_window_count())
	comparison_remaining = 2.4
	_update_window_visual(closest)
	for i in range(motion.marks.size() - 1, -1, -1):
		var mark := motion.marks[i]
		if mark.kind == &"gust" and is_equal_approx(mark.a.x, float(closest["x"])):
			motion.marks.remove_at(i)
	var pane: AABB = closest["closed_bounds"]
	motion.mark(&"seal", Vector3(pane.position.x, pane.end.y, pane.end.z), Vector3(pane.end.x, pane.position.y, pane.end.z), 0.96)
	arcade_event.emit(points, true, "창문을 닫아 더운 공기를 막았어요. 에어컨이 쓰는 전기가 줄어요.", true)
	_notice("창문 닫기 · 전기 사용 %.1f → %.1f/초" % [usage_before_close, usage_after_close])
	flash.color = Color(Color("8af2ae"), VISUAL_STYLE.SUCCESS_FLASH_ALPHA)
	flash_remaining = 0.20
	_update_overlay()

func _draw_window_motion(ink: MotionLayer, kind: StringName, a: Vector2, b: Vector2, t: float, alpha: float, _amount: float) -> void:
	if kind == &"step":
		ink.stroke([a.lerp(b, t * 0.65), b], Color(Color("ecf7d8"), alpha * 0.52), 1.8)
	elif kind == &"gust":
		var hot := Color(Color("ff9a67"), alpha)
		for lane in range(-1, 2):
			var path := PackedVector2Array()
			for i in range(9):
				var u := maxf(0, t - 0.34) + float(i) / 8 * minf(0.34, t + 0.08)
				path.append(a.lerp(b, u) + Vector2(lane * 8 + sin(u * TAU + lane * 0.55) * 5, 0))
			ink.stroke(path, hot, 2.1)
			var tip := path[-1]
			var back := (path[-2] - tip).normalized()
			ink.stroke([tip + back.rotated(-0.62)*4, tip, tip + back.rotated(0.62)*4], hot, 1.7)
	elif kind == &"seal":
		ink.plume(a.lerp(b,0.5),clampf((t-0.32)*1.47,0,1),Color("b9faff"),&"breeze")
		var cool := Color(Color("96efff"), alpha)
		var shut := clampf(t * 2.4, 0.0, 1.0)
		for side in [0, 1]:
			var edge_x := a.x if side == 0 else b.x
			var pane_x := lerpf(edge_x, (a.x+b.x)*0.5, shut)
			ink.stroke([Vector2(edge_x, a.y), Vector2(pane_x, a.y), Vector2(pane_x, b.y), Vector2(edge_x, b.y)], cool, 2.1)
		if t > 0.35:
			var center := a.lerp(b, 0.5)
			var radius := 5.0 + smoothstep(0.35, 0.61, t) * 4
			for ray in range(6):
				var dir := Vector2.UP.rotated(ray * TAU / 6)
				ink.stroke([center, center + dir * radius], cool, 1.8)
				for side in [-1.0,1.0]:
					ink.draw_line(center + dir * radius * 0.62, center + dir * radius * 0.62 + dir.rotated(side * 0.83) * 3, cool, 1.5, true)
	else:
		for side in [-1.0, 1.0]:
			var start := a + Vector2(side * (4 + t * 6), -3)
			ink.stroke([start, start + Vector2(side*3, -3)], Color(Color("ffd49d"), alpha), 2)

func _open_window_count() -> int:
	var count := 0
	for window in windows:
		if bool(window["open"]):
			count += 1
	return count

func _update_window_visual(window: Dictionary) -> void:
	var is_open := bool(window["open"]) or float(window.open_amount)>0.001
	(window["status"] as Node3D).visible = true
	(window["status"] as Label3D).text = "열림 · 유입" if is_open else "닫힘"
	(window["status"] as Label3D).modulate = Color("ffb16f") if is_open else Color("b6e8db")
	for particle in (window["particles"] as Array):
		(particle as Node3D).visible = is_open

func _animate_heat(delta: float) -> void:
	# Cold air keeps circulating after a close; the orange influx disappears.
	# Existing small meshes are reused, with no particles/shaders or allocations.
	for index in range(cool_air.size()):
		var phase := fposmod(elapsed * 0.9 + float(index) * 0.25, 1.0)
		cool_air[index].position = Vector3(-7.45 + phase * 0.55, 2.31 - phase * 0.55, -0.55 + phase * 1.4)
	if not closing.is_empty():
		latch_age += delta
		var side := 1.0 if hero_x <= float(closing.x) else -1.0
		hero.rig.facing = 2.84 * side
		hero.rig.reach_weight = smoothstep(0.0,0.13,latch_age) * (1.0-smoothstep(0.31,0.45,latch_age))
		hero.rig.bend = 0.22 * hero.rig.reach_weight
		if latch_age >= 0.45:
			closing = {}
			hero.rig.facing = INF
	for window in windows:
		var target := 1.0 if bool(window["open"]) else 0.0
		var closing_here: bool = window == closing and not window.open
		if closing_here:
			window.open_amount = minf(window.open_amount,1.0-smoothstep(0.13,0.34,latch_age))
		else:
			window["open_amount"] = move_toward(float(window["open_amount"]), target, delta * 2.7)
		var amount := smoothstep(0.0, 1.0, float(window["open_amount"]))
		(window["hinge"] as Node3D).rotation.y = deg_to_rad(-68.0) * amount
		var handle: Node3D = window.handle
		handle.position.y = 0.875 + amount * 0.075
		handle.position.z = 0.865 + amount * 0.093
		for link: Node3D in window.links:
			link.position.z = (handle.position.z - 1.04) * 0.5
			link.position.y = handle.position.y
			link.scale.z = (handle.position.z+1.04)/1.98
		if closing_here:
			var side := 1.0 if hero_x <= float(window.x) else -1.0
			hero.rig.reach = Vector3(hero_x + side*hero.rig.half_width,handle.position.y,handle.position.z)
		for fold: Node3D in window.folds:
			var billow := amount * (0.19 + 0.105*sin(elapsed*6.1 + fold.position.x*2.0))
			fold.rotation.x = 0.0 if motion.reduced else -billow
			fold.rotation.z = 0.0 if motion.reduced else billow * 0.15
		if not bool(window["open"]):
			if amount <= 0.001:
				if window.particles[0].visible:
					_update_window_visual(window)
					_update_overlay()
				continue
			window.status.text = "닫는 중"
		var particles: Array = window["particles"]
		for index in range(particles.size()):
			var particle := particles[index] as Node3D
			var phase := fposmod(elapsed * 1.8 + float(index) * 0.34, 1.0)
			particle.position.x = float(window["x"]) + sin(float(index) * 1.7) * 0.32
			particle.position.y = 1.43 + float(index) * 0.10 + sin(phase * PI) * 0.13
			particle.position.z = -1.15 + phase * 2.3
			particle.scale = Vector3(0.8 + sin(phase * PI) * 0.35, 0.7 + phase * 0.5, 1.0)*maxf(0.001,amount)

func _build_air_materials() -> void:
	# A tiny shared engine gradient replaces solid blocks with soft air streaks.
	# No image files, particle simulation or full-screen shader is needed.
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	gradient.colors = PackedColorArray([Color(1, 1, 1, 0.66), Color(1, 1, 1, 0.22), Color(1, 1, 1, 0)])
	var texture := GradientTexture2D.new()
	texture.width = 32
	texture.height = 32
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.gradient = gradient
	hot_air_material = VISUAL_STYLE.material(Color("ff754f"))
	cool_air_material = VISUAL_STYLE.material(Color("9eeaff"))
	for material in [hot_air_material, cool_air_material]:
		material.albedo_texture = texture
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR

func _air_wisp(where: Vector3, material: StandardMaterial3D, dimensions: Vector2) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = dimensions
	var instance := MeshInstance3D.new()
	instance.name = "AirWisp"
	instance.mesh = quad
	instance.material_override = material
	instance.position = where
	world.add_child(instance)
	return instance

func _notice(message: String) -> void:
	notice = message
	notice_remaining = 1.9

func _update_overlay() -> void:
	temperature_label.text = "실내 %.1f°C  ·  밖 34°C" % room_temperature
	var open_area := 0.0
	for window in windows:
		open_area += smoothstep(0,1,window.open_amount)
	leak_label.text = "열린 창문 %d개" % ceili(open_area)
	var power := BASE_COOLING_USE + OPEN_WINDOW_USE * open_area
	heater_label.text = "전기 사용 %.1f/초" % power
	cooling_use_bar.value = power
	var to_wave := wave_time(game_seed, next_wave) - elapsed if next_wave < WAVE_COUNT else -1.0
	var upcoming_windows: Array[int] = []
	if to_wave >= 0.0 and to_wave <= 2.5 and next_wave < WAVE_COUNT:
		upcoming_windows = _opening_candidates(next_wave)
	if to_wave >= 0.0 and to_wave <= 2.5:
		preview_label.text = "%.1f초 뒤 더운 바람! 창문을 살펴요" % to_wave
	elif comparison_remaining > 0.0:
		preview_label.text = "닫기 전 %.1f → 닫은 뒤 %.1f/초 · 냉방은 계속!" % [usage_before_close, usage_after_close]
	else:
		preview_label.text = "창문을 닫으면 더운 공기 ↓ · 냉방 전기 ↓" if _open_window_count() > 0 else "더운 공기 차단! 적은 전기로 시원하게 유지해요"
	var active_cells := clampi(1 + ceili(open_area), 1, ac_power_cells.size())
	for index in range(ac_power_cells.size()):
		ac_power_cells[index].material_override = (power_active_material if open_area > 0.001 else power_efficient_material) if index < active_cells else power_idle_material
	var has_reachable_window := false
	for window in windows:
		var reachable := bool(window["open"]) and absf(hero_x - float(window["x"])) <= CLOSE_REACH
		has_reachable_window = has_reachable_window or reachable
		(window["reach_marker"] as Node3D).visible = reachable
		(window["prompt"] as Node3D).visible = reachable
		var upcoming := int(windows.find(window)) in upcoming_windows
		if upcoming and not bool(window["open"]):
			(window["status"] as Label3D).visible = true
			(window["status"] as Label3D).text = "바람 예고"
			(window["status"] as Label3D).modulate = Color("ffe178")
		else:
			(window["status"] as Label3D).visible = true
			(window["status"] as Label3D).text = "열림 · 유입" if bool(window["open"]) else "닫힘"
			(window["status"] as Label3D).modulate = Color("ffb16f") if bool(window["open"]) else Color("b6e8db")
	action_label.text = notice if notice_remaining > 0.0 else MINIGAME_INPUT.hint("heat_leak", "A/D 이동 · 열린 창문 앞 Space · 닫으면 냉방 효율 상승")
	action_label.visible = not has_reachable_window

func _box(parent: Node3D, where: Vector3, size_value: Vector3, color: Color, glowing: bool = false) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size_value
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = where
	node.material_override = VISUAL_STYLE.material(color, glowing)
	parent.add_child(node)
	return node

func _sphere(parent: Node3D, where: Vector3, radius: float, color: Color, glowing: bool = false) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 16
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = where
	node.material_override = VISUAL_STYLE.material(color, glowing)
	parent.add_child(node)
	return node

func _label3d(parent: Node3D, content: String, where: Vector3, color: Color) -> Label3D:
	var label := Label3D.new()
	label.text = content
	label.position = where
	label.modulate = color
	label.font_size = 42
	label.pixel_size = 0.009
	label.outline_size = 8
	label.no_depth_test = true
	parent.add_child(label)
	return label

func _overlay_label(from: Vector2, to: Vector2, content: String, color: Color, font_size: int) -> Label:
	var label := Label.new()
	label.anchor_left = from.x / 960.0
	label.anchor_right = to.x / 960.0
	label.offset_top = from.y
	label.offset_bottom = to.y
	label.text = content
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color("173744"))
	label.add_theme_constant_override("outline_size", 5)
	add_child(label)
	return label
