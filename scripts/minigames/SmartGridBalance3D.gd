extends SubViewportContainer
class_name SmartGridBalance3D

const SUBSTATION = preload("res://assets/models/arcade/storage.glb")
const CITY_HOME = preload("res://assets/models/village/cottage.glb")

## 변화하는 도시 수요에 공급을 맞추는 경량 3D 스마트그리드 아케이드입니다.

signal arcade_event(points: int, success: bool, message: String, count_correct: bool)

const MINIGAME_INPUT = preload("res://scripts/minigames/MiniGameInput.gd")
const PLAYER_PAWN = preload("res://scripts/player/PlayerPawn.gd")
const VISUAL_STYLE = preload("res://scripts/minigames/MiniGameVisualStyle.gd")
const DEMAND_PHASE_SECONDS := 4.2
const SUPPLY_CHANGE_SPEED := 42.0
const BALANCE_TOLERANCE := 6.0
const DANGER_DIFFERENCE := 24.0
const BALANCE_SCORE_MAX := 3000
const BALANCE_SCORE_ZERO_GAP := 60.0
const DEMAND_EVENTS: Array[Dictionary] = [
	{"label": "학교 수업 시작", "delta": 18},
	{"label": "전기 버스 충전", "delta": 24},
	{"label": "가정의 저녁 활동", "delta": 16},
	{"label": "더운 날 냉방 증가", "delta": 20},
	{"label": "공장 교대 종료", "delta": -22},
	{"label": "점심시간 절전", "delta": -16},
	{"label": "LED 절전 실천", "delta": -18},
	{"label": "도서관 전기 사용 증가", "delta": 14},
]

var action_fx := preload("res://scripts/minigames/ArcadeMotionLayer.gd").new()
var viewport: SubViewport
var world: Node3D
var camera: Camera3D
var desk: Node3D
var hero: Node3D
var substation_core: MeshInstance3D
var city_buildings: Array[MeshInstance3D] = []
var city_windows: Array[MeshInstance3D] = []
var power_lines: Array[MeshInstance3D] = []
var power_pulses: Array[MeshInstance3D] = []
var lit_window_count := 0

var rng := RandomNumberGenerator.new()
var running := false
var demand := 60.0
var demand_target := 60.0
var supply := 50.0
var phase_elapsed := 0.0
var score_tick := 0.0
var phase_index := 0
var phase_scored := false
var phase_adjusted := false
var balance_combo := 0
var route_phase := 0.0
var grid_phase := 0.0
var traffic: Array[Node3D] = []
var visual_time := 0.0
var danger_band := 0
var city_recovery_time := 2.0
var current_event := "도시 전력망 가동"
var gap_integral := 0.0
var measurement_time := 0.0
var ever_adjusted := false
var balance_score_finalized := false
var final_balance_score := 0

var normal_building_material: StandardMaterial3D
var balanced_building_material: StandardMaterial3D
var shortage_building_material: StandardMaterial3D
var overload_building_material: StandardMaterial3D
var normal_line_material: StandardMaterial3D
var balanced_line_material: StandardMaterial3D
var danger_line_material: StandardMaterial3D
var normal_window_material: StandardMaterial3D
var shortage_window_material: StandardMaterial3D
var overload_window_material: StandardMaterial3D

var event_label: Label
var demand_label: Label
var average_gap_label: Label
var balance_label: Label
var help_label: Label
var supply_bar: ProgressBar
var demand_bar: ProgressBar
var phase_bar: ProgressBar
var phase_countdown: Label
var danger_tint: ColorRect

func _init() -> void:
	add_child(action_fx)

func _ready() -> void:
	stretch = true
	custom_minimum_size = Vector2(0, 286)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	rng.seed = 431
	_build_viewport()
	_build_world()
	action_fx.attach(self, world, _draw_action_cue)
	_build_overlay()
	set_process(true)

func setup(player_data: Dictionary, game_seed: int) -> void:
	action_fx.clear()
	danger_band = 0
	city_recovery_time = 2.0
	rng.seed = game_seed
	_spawn_hero(player_data)
	demand = float(rng.randi_range(5, 8) * 10)
	demand_target = demand
	supply = 50.0
	phase_index = 0
	balance_combo = 0
	gap_integral = 0.0
	measurement_time = 0.0
	ever_adjusted = false
	balance_score_finalized = false
	final_balance_score = 0
	_start_demand_phase(true)
	_update_hud(supply-demand, absf(supply-demand) <= BALANCE_TOLERANCE)
	running = true

func set_running(value: bool) -> void:
	running = value
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if value else SubViewport.UPDATE_DISABLED
	if is_instance_valid(hero) and hero.has_method("_set_avatar_animation_state"):
		hero.call("_set_avatar_animation_state", false)

func setup_tutorial_demo() -> void:
	demand = 76.0
	demand_target = demand
	supply = 48.0
	# The next ordinary demand event is the school's lunchtime energy saving.
	rng.seed = 4


func tutorial_demo_step(demo_time: float) -> Dictionary:
	var keys: Array[int] = []
	var hint := "수요 막대가 공급 막대보다 높아요. 도시가 쓸 전기가 더 필요해요."
	if demo_time >= 0.85 and phase_elapsed >= 0.65:
		if demand - supply > 2.0:
			keys.append(KEY_W)
		elif supply - demand > 2.0:
			keys.append(KEY_S)
		if phase_scored:
			hint = "두 막대를 비슷하게 유지하니 도시의 전력 공급이 안정됐어요."
		elif phase_index == 1:
			hint = "W로 공급을 늘리고 수요와 비슷해지면 키를 놓아요."
		else:
			hint = "S로 공급을 줄여 낮아진 수요에 다시 맞춰요."
	elif phase_index > 1:
		hint = "점심시간 절전으로 수요가 줄었어요. 공급 막대와 비교해요."
	if demo_time >= 8.2:
		return {"keys": [], "hint": "수요가 늘면 공급도 늘리고, 수요가 줄면 공급도 줄여요.", "done": true}
	return {"keys": keys, "hint": hint}


func _build_viewport() -> void:
	viewport = SubViewport.new()
	viewport.name = "SmartGridViewport"
	viewport.size = Vector2i(960, 286)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.handle_input_locally = false
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_2X
	add_child(viewport)
	world = Node3D.new()
	world.name = "SmartGridWorld"
	viewport.add_child(world)

func _build_world() -> void:
	VISUAL_STYLE.add_environment(world, "night")
	VISUAL_STYLE.add_key_light(world, Vector3(-55, -28, 0), "night")

	camera = Camera3D.new()
	camera.position = Vector3(0.0, 6.1, 10.8)
	camera.fov = 49.0
	camera.current = true
	world.add_child(camera)
	camera.look_at(Vector3(0.0, 1.25, -1.6), Vector3.UP)

	_create_materials()
	_build_city()
	_build_substation()
	_build_power_routes()

func _create_materials() -> void:
	normal_building_material = _material(VISUAL_STYLE.TEAL, false)
	balanced_building_material = _material(Color("648c94"), false)
	shortage_building_material = _material(Color("273e59"), false)
	overload_building_material = _material(Color("e05a45"), true)
	normal_line_material = _material(Color("54a9cb"), true)
	balanced_line_material = _material(Color("64f2b4"), true)
	danger_line_material = _material(Color("ff5c4f"), true)
	normal_window_material = _material(Color("f8dc70"), true)
	shortage_window_material = _material(Color("344754"), false)
	overload_window_material = _material(Color("ff7757"), true)

func _build_city() -> void:
	var ground := MeshInstance3D.new()
	var ground_mesh := BoxMesh.new()
	ground_mesh.size = Vector3(16.0, 0.18, 12.0)
	ground.mesh = ground_mesh
	ground.position = Vector3(0.0, -0.13, -2.0)
	ground.material_override = _material(VISUAL_STYLE.ROAD, false)
	world.add_child(ground)

	for side in [-1,1]:
		var road_x: float = side * 5.93
		VISUAL_STYLE.block(world,Vector3(road_x,-0.019,-2.0),Vector3(1.37,0.05,11.9),Color("203244"))
		for j in 12:
			VISUAL_STYLE.block(world,Vector3(road_x,0.015,3.50-j),Vector3(0.053,0.012,0.54),Color("facf82"),true)
		for i in 4:
			var car := Node3D.new()
			world.add_child(car)
			car.position.x = road_x + (0.32 if i%2 else -0.32)
			car.rotation.y = 0 if i%2 else PI
			VISUAL_STYLE.block(car,Vector3(0,0.14,0),Vector3(0.39,0.19,0.77),[Color("ffb941"),Color("53bbcc"),Color("cc6164"),Color("98abce")][i])
			VISUAL_STYLE.block(car,Vector3(0,0.27,-0.04),Vector3(0.34,0.14,0.40),Color("152e48"))
			for wheel in [-1,1]:
				VISUAL_STYLE.block(car,Vector3(wheel*0.12,0.15,0.39),Vector3(0.09,0.07,0.04),Color("fff3ac"),true)
				VISUAL_STYLE.block(car,Vector3(wheel*0.12,0.15,-0.39),Vector3(0.08,0.06,0.04),Color("ff6640"),true)
				for axle in [-1,1]:
					VISUAL_STYLE.block(car,Vector3(wheel*0.175,0.081,axle*0.24),Vector3(0.072,0.15,0.15),Color("162237"))
			VISUAL_STYLE.shade(car,Vector3(0,0.014,0),Vector2(0.66,1.05))
			traffic.append(car)
	for row in range(3):
		for side in [-1, 1]:
			for column in range(2):
				var building := MeshInstance3D.new()
				var box := BoxMesh.new()
				var height := 1.05 + float((row + column) % 3) * 0.48
				box.size = Vector3(1.25, 0.12, 1.21)
				building.mesh = box
				building.position = Vector3(float(side) * (2.9 + float(column) * 1.55), 0.05, -1.3 - float(row) * 1.7)
				building.material_override = normal_building_material
				world.add_child(building)
				VISUAL_STYLE.place_prop(building, CITY_HOME, Vector3(0, 0.06, 0), Vector3(0.50, height / 2.65, 0.46))
				VISUAL_STYLE.shade(world,building.position-Vector3.UP*0.08,Vector2(1.88,1.92))
				city_buildings.append(building)
				_build_windows(building, height)

func _build_windows(building: MeshInstance3D, height: float) -> void:
	for floor_index in range(2):
		var window := MeshInstance3D.new()
		var window_box := BoxMesh.new()
		window_box.size = Vector3(0.72, 0.16, 0.035)
		window.mesh = window_box
		window.position = building.position + Vector3(0.0, height * (0.25 + float(floor_index) * 0.23), 0.54)
		window.material_override = normal_window_material
		world.add_child(window)
		city_windows.append(window)

func _build_substation() -> void:
	var base := MeshInstance3D.new()
	var base_mesh := CylinderMesh.new()
	base_mesh.top_radius = 1.25
	base_mesh.bottom_radius = 1.45
	base_mesh.height = 0.28
	base_mesh.radial_segments = 24
	base.mesh = base_mesh
	base.position = Vector3(0.0, 0.04, 0.45)
	base.material_override = _material(Color("243f50"), false)
	world.add_child(base)

	VISUAL_STYLE.place_prop(world, SUBSTATION, Vector3(0, 0.18, 0.38), Vector3(1.67, 1.60, 1.15))

	var core_mesh := SphereMesh.new()
	core_mesh.radius = 0.17
	core_mesh.height = 0.34
	substation_core = MeshInstance3D.new()
	substation_core.mesh = core_mesh
	substation_core.position = Vector3(0.0, 1.10, 0.98)
	substation_core.material_override = normal_line_material
	world.add_child(substation_core)

func _build_power_routes() -> void:
	for lane in [-1, 0, 1]:
		var line := MeshInstance3D.new()
		var line_box := BoxMesh.new()
		line_box.size = Vector3(0.075, 0.055, 6.5)
		line.mesh = line_box
		line.position = Vector3(float(lane) * 2.05, 0.12, -2.0)
		line.material_override = normal_line_material
		world.add_child(line)
		power_lines.append(line)
		for pulse_index in range(4):
			var pulse := MeshInstance3D.new()
			var sphere := SphereMesh.new()
			sphere.radius = 0.105
			sphere.height = 0.21
			pulse.mesh = sphere
			pulse.position = Vector3(float(lane) * 2.05, 0.22, 1.1 - float(pulse_index) * 1.55)
			pulse.material_override = balanced_line_material
			pulse.set_meta("route_offset", float(pulse_index) * 1.55 + float(lane + 1) * 0.37)
			world.add_child(pulse)
			power_pulses.append(pulse)

func _build_overlay() -> void:
	danger_tint = ColorRect.new()
	danger_tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	danger_tint.color = Color(0.65, 0.04, 0.02, 0.0)
	danger_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(danger_tint)

	help_label = _overlay_label(MINIGAME_INPUT.hint("grid_balance", "W/S 또는 ↑/↓  공급량 조절"), Vector2(14, 8), 16, Color("eafff8"))
	event_label = _overlay_label("", Vector2(14, 36), 21, Color("ffe47d"))

	demand_label = Label.new()
	demand_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	demand_label.offset_left = -390.0
	demand_label.offset_top = 8.0
	demand_label.offset_right = -14.0
	demand_label.offset_bottom = 42.0
	demand_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	demand_label.add_theme_font_size_override("font_size", 20)
	demand_label.add_theme_color_override("font_color", Color("c7f4ff"))
	demand_label.add_theme_color_override("font_outline_color", Color("071c28"))
	demand_label.add_theme_constant_override("outline_size", 5)
	add_child(demand_label)
	average_gap_label = Label.new()
	average_gap_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	average_gap_label.offset_left = -390.0
	average_gap_label.offset_top = 38.0
	average_gap_label.offset_right = -14.0
	average_gap_label.offset_bottom = 62.0
	average_gap_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	average_gap_label.add_theme_font_size_override("font_size", 16)
	average_gap_label.add_theme_color_override("font_color", Color("c7f4ff"))
	average_gap_label.add_theme_color_override("font_outline_color", Color("071c28"))
	average_gap_label.add_theme_constant_override("outline_size", 5)
	add_child(average_gap_label)

	balance_label = Label.new()
	balance_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	balance_label.offset_left = -330.0
	balance_label.offset_top = 62.0
	balance_label.offset_right = 330.0
	balance_label.offset_bottom = 102.0
	balance_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	balance_label.add_theme_font_size_override("font_size", 26)
	balance_label.add_theme_color_override("font_outline_color", Color("071c28"))
	balance_label.add_theme_constant_override("outline_size", 7)
	add_child(balance_label)

	var supply_caption := _overlay_label("공급", Vector2(18, 228), 15, Color("72efb6"))
	supply_caption.custom_minimum_size.x = 70.0
	supply_caption.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	supply_caption.offset_left = 18.0
	supply_caption.offset_right = 88.0
	supply_caption.offset_top = -66.0
	supply_caption.offset_bottom = -42.0
	var demand_caption := _overlay_label("수요", Vector2(18, 254), 15, Color("ffcf78"))
	demand_caption.custom_minimum_size.x = 70.0
	demand_caption.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	demand_caption.offset_left = 18.0
	demand_caption.offset_right = 88.0
	demand_caption.offset_top = -38.0
	demand_caption.offset_bottom = -14.0

	supply_bar = ProgressBar.new()
	supply_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	supply_bar.offset_left = 88.0
	supply_bar.offset_right = -132.0
	supply_bar.offset_top = -62.0
	supply_bar.offset_bottom = -44.0
	supply_bar.max_value = 120.0
	supply_bar.show_percentage = false
	_style_progress_bar(supply_bar, Color("55e6a6"), Color("183743"))
	add_child(supply_bar)
	demand_bar = ProgressBar.new()
	demand_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	demand_bar.offset_left = 88.0
	demand_bar.offset_right = -132.0
	demand_bar.offset_top = -34.0
	demand_bar.offset_bottom = -16.0
	demand_bar.max_value = 120.0
	demand_bar.show_percentage = false
	_style_progress_bar(demand_bar, Color("ffd36e"), Color("183743"))
	add_child(demand_bar)
	phase_bar = ProgressBar.new()
	phase_bar.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	phase_bar.offset_left = -116.0
	phase_bar.offset_right = -20.0
	phase_bar.offset_top = -62.0
	phase_bar.offset_bottom = -16.0
	phase_bar.max_value = DEMAND_PHASE_SECONDS
	phase_bar.show_percentage = false
	_style_progress_bar(phase_bar, Color("72cfff"), Color("183743"))
	add_child(phase_bar)
	phase_countdown = Label.new()
	phase_countdown.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	phase_countdown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	phase_countdown.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	phase_countdown.add_theme_font_size_override("font_size", 14)
	phase_countdown.add_theme_color_override("font_outline_color", Color("12313b"))
	phase_countdown.add_theme_constant_override("outline_size", 4)
	phase_countdown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	phase_bar.add_child(phase_countdown)

func _style_progress_bar(bar: ProgressBar, fill_color: Color, background_color: Color) -> void:
	var background := StyleBoxFlat.new()
	background.bg_color = background_color
	background.set_corner_radius_all(7)
	bar.add_theme_stylebox_override("background", background)
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_color
	fill.set_corner_radius_all(7)
	bar.add_theme_stylebox_override("fill", fill)

func _overlay_label(text_value: String, position_value: Vector2, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text_value
	label.position = position_value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color("071c28"))
	label.add_theme_constant_override("outline_size", 5)
	add_child(label)
	return label

func _spawn_hero(player_data: Dictionary) -> void:
	if is_instance_valid(hero):
		hero.queue_free()
	hero = PLAYER_PAWN.new()
	world.add_child(hero)
	var hero_data := player_data.duplicate(true)
	hero_data["index"] = 0
	hero.call("setup_arcade_player", hero_data, PLAYER_PAWN.ArcadePose.CONTROL)
	hero.position = Vector3(-0.28, 0.0, 2.75)
	hero.scale = Vector3.ONE * 1.99
	hero.call("_set_avatar_animation_state", false)
	VISUAL_STYLE.style_hero(hero)
	if is_instance_valid(desk): desk.queue_free()
	desk = VISUAL_STYLE.console(world,hero)

func _process(delta: float) -> void:
	if not running:
		return
	action_fx.advance(delta)
	visual_time += delta
	phase_elapsed += delta
	var input_direction := 0.0
	if MINIGAME_INPUT.is_pressed(KEY_W) or MINIGAME_INPUT.is_pressed(KEY_UP):
		input_direction += 1.0
	if MINIGAME_INPUT.is_pressed(KEY_S) or MINIGAME_INPUT.is_pressed(KEY_DOWN):
		input_direction -= 1.0
	_apply_supply_input(input_direction, delta)
	# 수요는 목표값으로 순간 이동하지 않고 실제 계기판처럼 연속적으로 움직입니다.
	var demand_blend := 1.0 - exp(-delta * 1.15)
	demand = lerpf(demand, demand_target, demand_blend)
	if is_instance_valid(hero):
		VISUAL_STYLE.operate(hero,desk,input_direction,delta,action_fx.reduced)

	var difference := supply - demand
	var balanced := absf(difference) <= BALANCE_TOLERANCE
	var gap := absf(difference)
	if gap < DANGER_DIFFERENCE * 0.65:
		danger_band = 0
	elif gap >= DANGER_DIFFERENCE:
		var new_band := int(signf(difference))
		if new_band != danger_band:
			danger_band = new_band
			action_fx.play_cue(&"overload" if difference > 0 else &"shortage", 1.1)
	gap_integral += gap * delta
	measurement_time += delta
	# One award per demand change: adjust supply, then hold a small gap for a second.
	# Merely waiting or sweeping past the target is not a recorded goal action.
	if balanced and phase_adjusted and not phase_scored:
		score_tick += delta
		if score_tick >= 1.0:
			phase_scored = true
			city_recovery_time = 0.0
			hero.rig.mood = 1.0
			action_fx.play_cue(&"balanced", 1.4)
			balance_combo += 1
			arcade_event.emit(0, true, "수요와 공급의 작은 차이를 1초 지켰어요!", true)
	else:
		score_tick = 0.0

	_update_city_visuals(delta, difference, balanced)
	_update_hud(difference, balanced)
	while phase_elapsed + 0.000001 >= DEMAND_PHASE_SECONDS:
		var remainder := maxf(0.0, phase_elapsed - DEMAND_PHASE_SECONDS)
		_start_demand_phase(false)
		phase_elapsed = remainder

func _apply_supply_input(direction: float, delta: float) -> void:
	var previous := supply
	supply = clampf(supply + direction * SUPPLY_CHANGE_SPEED * delta, 20.0, 120.0)
	phase_adjusted = phase_adjusted or not is_equal_approx(previous, supply)
	ever_adjusted = ever_adjusted or not is_equal_approx(previous, supply)

static func score_for_average_gap(average_gap: float) -> int:
	return roundi(BALANCE_SCORE_MAX * clampf(1.0 - maxf(0.0, average_gap) / BALANCE_SCORE_ZERO_GAP, 0.0, 1.0))

func get_balance_score() -> int:
	if balance_score_finalized:
		return final_balance_score
	if not ever_adjusted or measurement_time <= 0.0:
		return 0
	return score_for_average_gap(gap_integral / measurement_time)

func finalize_balance_score() -> int:
	if not balance_score_finalized:
		final_balance_score = get_balance_score()
		balance_score_finalized = true
	return final_balance_score

# Pick only changes that can actually occur. At a boundary, an event must
# still move the target beyond two overlapping tolerance bands.
static func next_event(source: RandomNumberGenerator, target: float) -> Dictionary:
	var choices: Array[Dictionary] = []
	for event in DEMAND_EVENTS:
		var next := target + float(event["delta"])
		if next >= 30.0 and next <= 110.0:
			choices.append(event)
	return choices[source.randi_range(0, choices.size() - 1)]

func _start_demand_phase(initial: bool) -> void:
	if not initial and phase_adjusted and not phase_scored:
		arcade_event.emit(0, false, "공급이 적으면 올리고, 많으면 내려요. 다음 변화에서 다시 해봐요.", false)
	phase_index += 1
	phase_elapsed = 0.0
	phase_scored = false
	phase_adjusted = false
	score_tick = 0.0
	if initial:
		current_event = "도시 전력망 가동"
		return
	var event := next_event(rng, demand_target)
	var actual_change := int(event["delta"])
	demand_target += actual_change
	current_event = "%s  %s%d MW" % [str(event["label"]), "+" if actual_change >= 0 else "", actual_change]

func _update_city_visuals(delta: float, difference: float, balanced: bool) -> void:
	var state_material := balanced_building_material
	var line_material := balanced_line_material
	if not balanced and difference < 0.0:
		state_material = shortage_building_material
		line_material = normal_line_material
	elif not balanced:
		state_material = overload_building_material
		line_material = danger_line_material
	for building in city_buildings:
		building.material_override = state_material
	# Demand/supply errors affect useful light, not just a whole-city tint.
	# A fixed spatial order makes shortages visibly recover as supply is raised;
	# decorative updates consume no scenario RNG and never affect scoring.
	var served_ratio := 1.0 if balanced or difference >= 0.0 else clampf(1.0 + difference / maxf(demand, 1.0), 0.0, 1.0)
	lit_window_count = roundi(served_ratio * city_windows.size())
	var brightness := 0.35 + served_ratio * 0.65
	normal_window_material.albedo_color = Color("a2a66c").lerp(Color("f8dc70"), served_ratio)
	normal_window_material.emission_energy_multiplier = brightness * 0.75
	city_recovery_time = minf(2.0, city_recovery_time + delta)
	for window_index in range(city_windows.size()):
		var order := (window_index * 7) % maxi(1, city_windows.size())
		var window := city_windows[window_index]
		window.material_override = normal_window_material if order < lit_window_count else shortage_window_material
		# A single visible wave acknowledges the completed one-second hold.
		# The next demand change can interrupt it without leaving a lit outage.
		var arrival := 0.32 + floorf(window_index / 8.0) * 0.19
		var wave := clampf((city_recovery_time - arrival) / 0.52, 0.0, 1.0)
		window.scale.y = 1.0 + 0.85 * sin(PI * wave) if balanced else 1.0
	for line in power_lines:
		line.material_override = line_material
	var flow_speed := lerpf(1.5, 5.5, clampf(supply / 120.0, 0.0, 1.0))
	route_phase = fposmod(route_phase+flow_speed*delta,6.5)
	grid_phase = fposmod(grid_phase+delta*(3.0+supply*0.035),TAU)
	for i in traffic.size():
		var t := fposmod((0.0 if action_fx.reduced else visual_time*1.56)+(i%4)*2.78+floori(i/4.0)*2.0,11.4)
		traffic[i].position.z = -7.75+t if i%2 else 3.65-t
		traffic[i].scale = Vector3.ONE * maxf(0.002, smoothstep(0.0,0.68,minf(t,11.4-t)))
	for pulse in power_pulses:
		var offset := float(pulse.get_meta("route_offset", 0.0))
		pulse.position.z = 1.15 - fmod(route_phase + offset, 6.5)
		pulse.material_override = line_material
		pulse.visible = difference >= -DANGER_DIFFERENCE
	if is_instance_valid(substation_core):
		substation_core.material_override = line_material
		var beat := 1.0 + sin(grid_phase) * 0.08
		substation_core.scale = Vector3.ONE * beat
	var target_alpha := 0.13 if absf(difference) >= DANGER_DIFFERENCE else 0.0
	danger_tint.color.a = lerpf(danger_tint.color.a, target_alpha, clampf(delta * 7.0, 0.0, 1.0))

func _update_hud(difference: float, balanced: bool) -> void:
	supply_bar.value = supply
	demand_bar.value = demand
	phase_bar.value = DEMAND_PHASE_SECONDS - phase_elapsed
	phase_countdown.text = "다음 변화\n%.1f초" % maxf(0.0, DEMAND_PHASE_SECONDS - phase_elapsed)
	event_label.text = "도시 변화  |  " + current_event
	var gap := absf(difference)
	var average_gap := gap_integral / maxf(measurement_time, 0.001)
	demand_label.text = "현재 수요 %d · 공급 %d MW" % [roundi(demand), roundi(supply)]
	average_gap_label.text = "지금까지 평균 차이 %.1f MW" % average_gap if measurement_time > 0.0 else "평균 차이 · 시작 후 측정해요"
	if balanced:
		balance_label.text = "도시 불빛 안정 · 균형 유지 · 차이 %.1f MW" % gap
		balance_label.add_theme_color_override("font_color", Color("65f2b3"))
	elif difference < 0.0:
		balance_label.text = MINIGAME_INPUT.hint("grid_balance", "불빛 약해짐 · 공급 부족 %.1f MW · W/↑") % gap
		balance_label.add_theme_color_override("font_color", Color("8ed8ff"))
	else:
		balance_label.text = MINIGAME_INPUT.hint("grid_balance", "공급 과잉 %.1f MW · S/↓로 낮춰요") % gap
		balance_label.add_theme_color_override("font_color", Color("ff796d"))

func _material(color: Color, glowing: bool) -> StandardMaterial3D:
	return VISUAL_STYLE.material(color, glowing)

func _draw_action_cue(_layer: Control, kind: StringName, _from: Vector2, _to: Vector2, t: float, alpha: float, _amount: float) -> void:
	var tint := Color(1.0, 1.0, 1.0, alpha)
	var core := action_fx.project(substation_core.global_position)
	if kind == &"balanced": action_fx.plume(core,t,Color("7dffbd"),&"electric")
	var healthy := kind == &"balanced"
	var ink := Color("81f4cf") * tint if healthy else (Color("ffb87c") * tint if kind == &"overload" else Color("91cbff") * tint)
	for side_index in range(2):
		var side := -1.0 if side_index == 0 else 1.0
		# Power travels along the two feeders before the three neighbourhoods
		# receive it. In shortage the trace breaks before the homes.
		var junction := action_fx.project(Vector3(side * 2.35, 0.17, -0.35))
		var backbone := action_fx.project(Vector3(side * 2.35, 0.17, -5.25))
		var advance := smoothstep(0.0, 0.76, t)
		if not healthy:
			advance = minf(advance, 0.35 if kind == &"shortage" else 0.7)
		var bend := core.lerp(junction, 0.45) + Vector2(0, 13)
		var trunk := [core, bend, junction, backbone]
		var segments := advance * 3.0
		for i in range(3):
			var f := clampf(segments - i, 0, 1)
			if f > 0.0:
				var a: Vector2 = trunk[i]
				var b: Vector2 = trunk[i + 1]
				action_fx.stroke([a, a.lerp(b, f)], ink, 2.8)
		for block in range(3):
			var local_time := clampf((t - 0.23 - block * 0.105) * 2.8, 0, 1)
			if local_time <= 0: continue
			var feed := junction.lerp(backbone, block / 2.0)
			if healthy:
				var bldg := city_buildings[block * 4 + side_index * 2]
				var window := action_fx.project(bldg.position + Vector3(0, 0, 0.55))
				var tip := feed.lerp(window, local_time)
				action_fx.stroke([feed, tip], ink, 2.8)
				if local_time >= 0.96:
					action_fx.spark(window, 9.0, Color("fff2ab") * tint)
			elif block == 0:
				var at := core.lerp(junction, advance)
				var slip := (1.0 - smoothstep(0.12, 0.56, t)) * 6
				if kind == &"shortage":
					action_fx.stroke([at + Vector2(side * (6 + slip), -6), at + Vector2(side * (1 + slip), 6)], ink, 3.6)
				else:
					action_fx.stroke([at + Vector2(-9, -9), at, at + Vector2(-2, -6), at + Vector2(9, 6)], ink, 4.0)
