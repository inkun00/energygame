extends SubViewportContainer
class_name HydroGateRun3D

## 저수위가 올라갈수록 낙차·유량·발전량이 증가하지만, 넘치기 전에 수문을 열어야 합니다.
## 수문 높이는 취수 가능 수위를 결정합니다. 세 수로는 같은 낮은 터빈 출구로 이어져
## 유효 낙차는 수면과 터빈 출구의 차이이며, 높은 수문 자체가 낙차를 늘리지는 않습니다.

signal arcade_event(points: int, success: bool, message: String, count_correct: bool)
signal game_over(generated_kwh: float)

const MINIGAME_INPUT = preload("res://scripts/minigames/MiniGameInput.gd")
const PLAYER_PAWN = preload("res://scripts/player/PlayerPawn.gd")
const VISUAL_STYLE = preload("res://scripts/minigames/MiniGameVisualStyle.gd")
const RUNNER_MODEL = preload("res://assets/models/hydro/crossflow_runner.glb")
const SLUICE_MECHANISM = preload("res://assets/models/arcade/sluice.glb")
const GENERATOR_HOUSING = preload("res://assets/models/arcade/storage.glb")
const CITY_HOME = preload("res://assets/models/village/cottage.glb")
const GATE_NAMES: Array[String] = ["하단", "중단", "상단"]
const GATE_LEVELS: Array[float] = [20.0, 48.0, 72.0]
const GATE_Y: Array[float] = [1.40, 2.90, 4.20]
const GATE_CAPACITY: Array[float] = [12.0, 41.0, 78.0]
const SUPPLY_PERIOD := 5.0
# Rain builds before the second peak so there is time to climb and tap.
const RAIN_ENDS := [5.0, 10.0, 15.0, 20.0, 22.5, 25.0, 30.0]
const RAIN_PROFILES := [
	[2.8, 11.0, 28.0, 1.5, 8.5, 30.0, 1.2],
	[3.0, 10.5, 30.0, 1.2, 8.5, 28.5, 1.8],
	[2.5, 12.0, 29.0, 1.8, 8.5, 31.0, 1.0],
]
const DRAIN_PER_FLOW := 0.78
const CHARGE_PER_TAP := 0.34
const CHARGE_DECAY_PER_SECOND := 0.5
const CHARGE_HOLD_SECONDS := 1.0
const HERO_RUN_SPEED := 4.1
# Preserve the jump apex (~2.07 units at 60 Hz) while shortening the trip
# between levers, including the drop back to the middle platform.
const HERO_JUMP_SPEED := 11.4
const HERO_GRAVITY := 30.0
const HERO_MIN_X := -0.10
const HERO_MAX_X := 3.95
const PLATFORM_LEFT: Array[float] = [-0.10, 1.55, -0.10]
const PLATFORM_RIGHT: Array[float] = [3.95, 3.95, 2.55]
const LEVER_X: Array[float] = [0.42, 3.35, 0.42]
const LEVER_REACH := 0.75
const SCORE_SECONDS := 0.25
const SCORE_PER_KWH := 12.0
# City contracts are game goals, independent of the physical kWh counter.
# One light load, time to refill, then two peak/steady cycles.
const CITY_MW := [0.2, 0.0, 11.0, 3.4, 9.0, 3.4]
const SUPPLY_SECONDS := 1.5
const SUPPLY_BONUS := 100

class CitySupply:
	var period := -1
	var streak := 0.0
	var fulfilled := false
	var deliveries := 0

	func advance(clock: float, dt: float, mw: float) -> void:
		# A streak may not straddle contracts. Count only the part of this
		# frame inside the current request, including at the final whistle.
		if clock >= 30.0 or dt <= 0.0:
			return
		var index := clampi(floori((clock + 0.000001) / SUPPLY_PERIOD), 0, CITY_MW.size() - 1)
		if index != period:
			period = index
			fulfilled = false
			streak = 0.0
		var overlap := minf(dt, (index + 1) * SUPPLY_PERIOD - clock)
		var target := float(CITY_MW[index])
		if target > 0 and not fulfilled:
			streak = streak + overlap if mw >= target else 0.0
			if streak + 0.000001 >= SUPPLY_SECONDS:
				deliveries += 1
				fulfilled = true
		if dt - overlap > 0.000001 and index + 1 < CITY_MW.size():
			advance(clock + overlap, dt - overlap, mw)

const TURBINE_EFFICIENCY := 0.88
const RESERVOIR_BOTTOM := 0.30
const RESERVOIR_HEIGHT := 5.40
const TAILWATER_Y := 1.05

var action_fx := preload("res://scripts/minigames/ArcadeMotionLayer.gd").new()
var viewport: SubViewport
var world: Node3D
var camera: Camera3D
var hero: Node3D
var water: MeshInstance3D
var water_mesh: BoxMesh
var rain_streaks: Array[MeshInstance3D] = []
var head_marker: MeshInstance3D
var grips: Array[MeshInstance3D] = []
var spray: Array[MeshInstance3D] = []
var current := preload("res://scripts/minigames/HydroCurrent.gd").new()
var pending_energy: Array[Vector3] = []
var delivered_mw := 0.0
var runoff_time := 0.0
var gate_opening := [0.0,0.0,0.0]
var settling := 0.0
var current_grip := -1
var gate_doors: Array[MeshInstance3D] = []
var gate_plates: Array[ShaderMaterial] = []
var gate_labels: Array[Label3D] = []
var lever_lights: Array[MeshInstance3D] = []
var gate_lever_pivots: Array[Node3D] = []
var active_channels: Array[MeshInstance3D] = []
var turbine: Node3D
var turbine_speed := 0.0
var electric_pulse_phase := 0.0
var generator_light: MeshInstance3D
var city_light: MeshInstance3D
var power_line: MeshInstance3D
var electric_pulses: Array[MeshInstance3D] = []
var city_windows: Array[MeshInstance3D] = []
var city_window_material: StandardMaterial3D
var city_window_dark_material: StandardMaterial3D
var visual_power_fraction := 0.0

var selected_gate := -1
var open_gate := -1
var water_level := 34.0
var rain_seed := 0
var elapsed := 0.0
var hero_x := 3.45
var hero_y := 0.0
var hero_velocity_y := 0.0
var hero_floor_index := 0
var hero_move_axis := 0.0
var charge := 0.0
var tap_age := 10.0
var generated_kwh := 0.0
var managed_closures := 0
var last_open_level := 0.0
var last_open_generation := 0.0
var highest_open_level := 0.0
var city_supply := CitySupply.new()
var awarded_points := 0
var score_elapsed := 0.0
var visual_time := 0.0
var running := false
var cue_gate := 0
var flood_warned := false
var practice_mode := false
var practice_reached_lever := false
var practice_opened_gate := false
var practice_generated_power := false
var practice_closed_gate := false
var overflowed := false
var jump_was_down := false
var space_was_down := false
var close_was_down := false
var notice := ""
var notice_remaining := 2.5

var level_label: Label
var head_label: Label
var output_label: Label
var energy_label: Label
var choice_label: Label
var control_label: Label
var charge_label: Label
var charge_bar: ProgressBar
var warning_label: Label
var forecast_label: Label
var result_label: Label
var flash: ColorRect
var gate_open_material: StandardMaterial3D
var gate_selected_material: StandardMaterial3D
var gate_closed_material: StandardMaterial3D
var charge_normal_style: StyleBoxFlat
var charge_danger_style: StyleBoxFlat

func _init() -> void:
	add_child(action_fx)

func _ready() -> void:
	stretch = true
	custom_minimum_size = Vector2(0, 286)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_viewport()
	_build_world()
	action_fx.attach(self, world, _draw_action_cue)
	_build_overlay()
	resized.connect(_fit_camera_to_chain)
	_fit_camera_to_chain()
	set_process(true)

func setup(player_data: Dictionary, game_seed: int) -> void:
	action_fx.clear()
	flood_warned = false
	practice_mode = false
	practice_reached_lever = false
	practice_opened_gate = false
	practice_generated_power = false
	practice_closed_gate = false
	rain_seed = game_seed
	elapsed = 0.0
	selected_gate = -1
	open_gate = -1
	water_level = initial_level_for_seed(rain_seed)
	hero_x = 3.45
	hero_y = platform_height(0)
	hero_velocity_y = 0.0
	hero_floor_index = 0
	hero_move_axis = 0.0
	charge = 0.0
	tap_age = 10.0
	generated_kwh = 0.0
	managed_closures = 0
	last_open_level = 0.0
	last_open_generation = 0.0
	highest_open_level = 0.0
	city_supply = CitySupply.new()
	awarded_points = 0
	score_elapsed = 0.0
	visual_time = 0.0
	turbine.rotation.z = 0.0
	turbine_speed = 0.0
	current.reset()
	pending_energy.clear()
	delivered_mw = 0.0
	runoff_time = 0.0
	gate_opening.fill(0.0)
	electric_pulse_phase = 0.0
	overflowed = false
	jump_was_down = false
	space_was_down = false
	close_was_down = false
	notice = MINIGAME_INPUT.hint("hydro_gate", "왼쪽 하단 레버로 이동 · Space 3번으로 첫 공급을 시작해요")
	notice_remaining = 2.5
	result_label.visible = false
	flash.color = Color.TRANSPARENT
	_spawn_hero(player_data)
	_update_visuals()
	running = true

func set_running(value: bool) -> void:
	running = value
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if value else SubViewport.UPDATE_DISABLED
	if is_instance_valid(hero):
		hero.call("_set_avatar_animation_state", false)

func set_practice_mode(value: bool) -> void:
	practice_mode = value
	if value:
		practice_reached_lever = false
		practice_opened_gate = false
		practice_generated_power = false
		practice_closed_gate = false
		# Same movement, jumping and tap/close mechanics; no overflow or score.
		water_level = 78.0
		notice = MINIGAME_INPUT.hint("hydro_gate", "A/D로 레버에 접근 · W 점프 · Space 3번 열기 · E 닫기")
		notice_remaining = 4.0
	_update_visuals()


func tutorial_demo_step(demo_time: float) -> Dictionary:
	var keys: Array[int] = []
	var hint := "물이 중단 수문보다 높아요. A로 점프할 자리에 서요."
	if demo_time >= 1.25:
		hint = "W로 뛰고 D로 움직여 중단 발판의 레버에 다가가요."
	if demo_time >= 0.55 and demo_time < 0.85:
		keys.append(KEY_A)
	elif demo_time >= 1.35 and demo_time < 1.55:
		keys.append(KEY_W)
	elif demo_time >= 1.55 and hero_x < LEVER_X[1] - 0.12:
		keys.append(KEY_D)
	elif open_gate >= 0:
		hint = "열린 수문에서 떨어지는 물이 터빈을 돌려요. 발전량이 늘고 있어요."
		if water_level <= last_open_level - 20.0:
			keys.append(KEY_E)
			hint = "E로 수문을 닫아 물을 다시 모아요."
	elif selected_gate == 1 and not practice_opened_gate and demo_time >= 2.8:
		# Release between presses so the real lever receives three distinct taps.
		if fmod(demo_time - 2.8, 0.55) < 0.15:
			keys.append(KEY_SPACE)
		hint = "레버 앞에서 Space를 세 번 눌러 수문을 열어요."
	elif practice_closed_gate:
		return {"keys": [], "hint": "E로 수문을 닫았어요. 물이 차오르면 다시 낙차를 이용할 수 있어요.", "done": demo_time >= 7.5}
	return {"keys": keys, "hint": hint}

func get_practice_progress() -> Dictionary:
	var checks := [practice_reached_lever, practice_opened_gate, practice_generated_power, practice_closed_gate]
	var step := 0
	while step < checks.size() and checks[step]:
		step += 1
	var hints := [MINIGAME_INPUT.hint("hydro_gate", "A/D로 레버까지 이동해요"), MINIGAME_INPUT.hint("hydro_gate", "레버 앞에서 Space를 3번 눌러요"), "흐르는 물과 돌아가는 터빈을 확인해요", MINIGAME_INPUT.hint("hydro_gate", "같은 레버에서 E로 수문을 닫아요"), "열기·발전·닫기 연습 완료!"]
	return {"reached_lever": practice_reached_lever, "opened_gate": practice_opened_gate, "generated_power": practice_generated_power, "closed_gate": practice_closed_gate, "complete": step == 4, "step": step, "hint": hints[step]}

func finalize_generation_score() -> void:
	_release_energy(0.0,true)
	_flush_generation_score()

# Credit the identical per-step energy only when the jet arrives. A ranked
# deadline settles energy already admitted, never a future amount.
func _release_energy(dt: float, settle := false) -> void:
	# Each parcel stores arrival, total kWh and fraction delivered. Integrate
	# a unit-area 120 ms pulse, so the meter and counter use the same water.
	var delivered := 0.0
	for i in range(pending_energy.size()-1,-1,-1):
		var parcel := pending_energy[i]
		var fraction := 1.0 if settle else smoothstep(0.0,0.12,elapsed+runoff_time-parcel.x)
		delivered += parcel.y * (fraction - parcel.z)
		if fraction >= 1.0:
			pending_energy.remove_at(i)
		else:
			pending_energy[i].z = fraction
	generated_kwh += delivered
	delivered_mw = delivered * 3.6 / dt if dt > 0 else 0.0
	if practice_mode and delivered > 0.0: practice_generated_power = true

static func head_for_level(level: float) -> float:
	# 화면의 수면과 공통 터빈 출구의 높이 차이를 1 게임 단위 = 10m로 환산합니다.
	var surface_y := RESERVOIR_BOTTOM + clampf(level, 0.0, 100.0) / 100.0 * RESERVOIR_HEIGHT
	return maxf(0.0, (surface_y - TAILWATER_Y) * 10.0)

static func flow_for_gate(level: float, gate_index: int) -> float:
	if gate_index < 0 or gate_index >= GATE_LEVELS.size() or level <= GATE_LEVELS[gate_index]:
		return 0.0
	# 잠긴 취수구의 깊이가 커질수록 유량이 늘어납니다. 수로별 크기는 다릅니다.
	return GATE_CAPACITY[gate_index] * sqrt((level - GATE_LEVELS[gate_index]) / 100.0)

static func power_for_gate(level: float, gate_index: int) -> float:
	# P(MW) = rho(1000 kg/m³) * g * Q(m³/s) * H(m) * eta / 1,000,000.
	return 9.81 * flow_for_gate(level, gate_index) * head_for_level(level) * TURBINE_EFFICIENCY / 1000.0

static func best_gate_for_level(level: float) -> int:
	var best_index := -1
	var best_power := 0.0
	for gate_index in range(GATE_LEVELS.size()):
		var candidate := power_for_gate(level, gate_index)
		if candidate > best_power:
			best_power = candidate
			best_index = gate_index
	return best_index

static func initial_level_for_seed(seed_value: int) -> float:
	var seeded_rng := RandomNumberGenerator.new()
	seeded_rng.seed = seed_value
	return seeded_rng.randf_range(32.0, 37.0)

static func rain_segment(seconds: float) -> int:
	for index in RAIN_ENDS.size():
		if seconds + 0.000001 < RAIN_ENDS[index]:
			return index
	return RAIN_ENDS.size()-1

static func inflow_for_time(seconds: float, seed_value: int) -> float:
	var profile_index := posmod(seed_value, RAIN_PROFILES.size())
	var segment := rain_segment(seconds)
	return float(RAIN_PROFILES[profile_index][segment])

static func platform_height(index: int) -> float:
	return GATE_Y[index] - 0.17

# An unmounted instance can play the same lever, movement and delayed
# generation simulation without building a camera or sending player input.
func simulate_rival(seed_value: int, rng: RandomNumberGenerator) -> Dictionary:
	const STEP := 1.0 / 30.0
	var reaction := rng.randf_range(0.18, 0.62)
	var tap_interval := rng.randf_range(0.16, 0.32)
	var route := [0, 2, 1, 2, 1] if rng.randf() < 0.6 else [0, 2, 2, 1]
	var stage := 0
	var next_move := reaction
	var next_tap := INF
	var close_at := INF
	var last_floor := 0
	var high_opens := 0
	var opens := 0
	rain_seed = seed_value
	water_level = initial_level_for_seed(rain_seed)
	hero_y = platform_height(0)
	running = true
	for tick in 900:
		var gate := int(route[stage])
		if hero_floor_index >= 0: last_floor = hero_floor_index
		var moving := selected_gate != gate and elapsed >= next_move
		var direction := 1.0 if gate == 1 or (gate == 2 and last_floor == 0) else -1.0
		_advance_hero(STEP, direction if moving else 0.0, moving and hero_floor_index >= 0 and hero_floor_index < gate)
		if open_gate >= 0:
			var done := city_supply.fulfilled
			var change := gate == 0 and (done or elapsed >= 5.0)
			if gate == 2:
				change = elapsed >= (15.0 if stage == 1 else 25.0)
			elif gate == 1 and stage < route.size()-1:
				change = done or water_level < 66.0
			if change:
				close_at = minf(close_at, elapsed + reaction)
				if elapsed >= close_at:
					_close_open_gate(true)
					stage += 1
					close_at = INF
					next_move = elapsed + reaction
		elif selected_gate == gate and water_level > GATE_LEVELS[gate] + 1.0:
			next_tap = minf(next_tap, elapsed + reaction)
			if elapsed >= next_tap:
				_tap_selected_gate()
				next_tap = elapsed + tap_interval
				if open_gate >= 0:
					opens += 1
					if water_level >= 70.0: high_opens += 1
					next_tap = INF
		_advance_simulation(STEP)
		if overflowed: break
	finalize_generation_score()
	return {"correct": 0 if overflowed else high_opens, "attempts": opens + managed_closures,
		"closures": 0 if overflowed else managed_closures, "overflowed": overflowed, "score": awarded_points}

func _build_viewport() -> void:
	viewport = SubViewport.new()
	viewport.name = "HydroHeadTimingViewport"
	viewport.size = Vector2i(960, 286)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.handle_input_locally = false
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_2X
	add_child(viewport)
	world = Node3D.new()
	viewport.add_child(world)

func _build_world() -> void:
	VISUAL_STYLE.add_environment(world)
	VISUAL_STYLE.add_key_light(world, Vector3(-45, -24, 0))
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.current = true
	world.add_child(camera)
	# Guide previews can be constructed before layout and block resize signals.
	# Start with the same framing as the measured viewport.
	camera.position = Vector3(-0.8, 6.0, 17.0)
	camera.look_at(Vector3(-0.8, 2.9, 0.0), Vector3.UP)
	camera.size = 8.2
	gate_open_material = _material(Color("55e9bf"), true)
	gate_selected_material = _material(Color("ffe18d"), true)
	gate_closed_material = _material(Color("a7b3bc"), false)
	_build_dam()

func _fit_camera_to_chain() -> void:
	if not is_instance_valid(camera) or size.x <= 0.0 or size.y <= 0.0:
		return
	# A taller arena must not crop the generator/city off the right edge.
	# Preserve the hydraulic geometry; only fit the entire educational chain.
	camera.size = maxf(8.2, 21.8 / (size.x / size.y))

func _build_dam() -> void:
	_box("Ground", Vector3(0, -0.30, -0.6), Vector3(24, 0.45, 9), VISUAL_STYLE.FIELD)
	_box("ReservoirBack", Vector3(-6.4, 3.0, -1.6), Vector3(10.3, 6.2, 0.45), Color("a0b4ac"))
	_box("ReservoirLeft", Vector3(-11.2, 2.9, 0.2), Vector3(0.5, 6.0, 2.6), Color("8d9e94"))
	_box("DamWall", Vector3(-1.45, 3.0, -0.5), Vector3(0.9, 6.2, 2.2), VISUAL_STYLE.STONE)
	_box("DamTop", Vector3(-1.45, 6.2, -0.2), Vector3(1.8, 0.35, 3.2), Color("d5d4be"))
	water_mesh = BoxMesh.new()
	water_mesh.size = Vector3(9.4, 2.0, 1.7)
	water = MeshInstance3D.new()
	water.name = "RisingReservoirWater"
	water.mesh = water_mesh
	water.material_override = _material(Color("3f9bdfbd"), true)
	world.add_child(water)
	water.hide()
	for j in 9:
		_box("Gauge",Vector3(-10.83,0.8+j*0.54,1.51),Vector3(0.4 if j%2 == 0 else 0.22,0.039,0.054),Color("fff8df"),true)
	for j in 4:
		VISUAL_STYLE.place_prop(world,preload("res://assets/models/village/broadleaf_sage.glb"),Vector3(5.2+j*1.9,-0.09,-3.25),Vector3.ONE*(0.48+0.12*(j%2)))
	VISUAL_STYLE.shade(world,Vector3(4.8,0.13,1.12),Vector2(2.6,1.52))
	for column in [6.45,7.6,8.8]:
		_box("Riverbank", Vector3(column,0.16,-0.13),Vector3(1.3,0.42,1.61),Color("728b81"))
	for rain_index in range(24):
		var rain_x := -10.4 + float(rain_index % 12) * 0.76
		var rain_y := 5.55 + float(rain_index / 12) * 0.42
		rain_streaks.append(_box("RainDrop%d" % rain_index, Vector3(rain_x, rain_y, 1.65), Vector3(0.035, 0.31, 0.035), Color("d1f2ffba"), true))
	_box("OverflowLine", Vector3(-6.2, 5.72, 1.0), Vector3(9.6, 0.09, 0.18), Color("fb7471"), true)
	_box("Tailwater", Vector3(7.2, 0.02, 0.83), Vector3(10.0, 0.18, 2.1), Color("2f9dab"))
	for gate_index in range(3):
		var gate_y := GATE_Y[gate_index]
		var door := _box("GateDoor%d" % gate_index, Vector3(-0.92, gate_y, 0.78), Vector3(0.30, 0.55, 0.65), Color("e9ad70"))
		gate_doors.append(door)
		var gate_label := Label3D.new()
		gate_label.position = Vector3(-3.64, gate_y + 0.12, 1.2)
		gate_label.text = "%s %d%%" % [GATE_NAMES[gate_index], roundi(GATE_LEVELS[gate_index])]
		gate_label.font_size = 50
		gate_label.pixel_size = 0.007
		gate_label.outline_size = 8
		gate_label.outline_modulate = Color("12313b")
		gate_label.render_priority = 10
		gate_label.outline_render_priority = 9
		gate_label.no_depth_test = true
		world.add_child(gate_label)
		gate_labels.append(gate_label)
		gate_plates.append(preload("res://scripts/ui/WorldLabelPlate.gd").attach(gate_label, Vector2(4.58, 0.58)))
		var left_x := PLATFORM_LEFT[gate_index]
		var right_x := PLATFORM_RIGHT[gate_index]
		_box("ServicePlatform%d" % gate_index, Vector3((left_x + right_x) * 0.5, gate_y - 0.25, 1.45), Vector3(right_x - left_x, 0.12, 0.85), Color("dfc48a"))
		_box("PlatformRim%d" % gate_index, Vector3((left_x + right_x) * 0.5, gate_y - 0.19, 1.04), Vector3(right_x - left_x, 0.04, 0.08), Color("fff0bd"), true)
		var valve := VISUAL_STYLE.place_prop(world, SLUICE_MECHANISM, Vector3(LEVER_X[gate_index], gate_y - 0.15, 1.15), Vector3(0.62, 0.81, 0.45))
		var lever := _box("PullBar",Vector3(LEVER_X[gate_index],gate_y+0.55,1.52),Vector3(1.35,0.095,0.083),Color("ffba50"))
		grips.append(lever)
		_box("Stem",Vector3(LEVER_X[gate_index],gate_y+0.43,1.4),Vector3(0.081,0.28,0.24),Color("345771"))
		gate_lever_pivots.append(valve.find_child("Handwheel", true, false) as Node3D)
		lever_lights.append(_sphere("LeverBeacon%d" % gate_index, Vector3(LEVER_X[gate_index], gate_y + 0.73, 1.15), 0.11, Color("ffe173"), true))
		if gate_index < 2:
			var jump_hint := Label3D.new()
			jump_hint.position = Vector3(1.78 if gate_index == 0 else 2.05, gate_y + 0.53, 1.92)
			jump_hint.text = MINIGAME_INPUT.hint("hydro_gate", "W 점프 ↑")
			jump_hint.font_size = 34
			jump_hint.pixel_size = 0.006
			jump_hint.outline_size = 7
			jump_hint.no_depth_test = false
			world.add_child(jump_hint)
	# The runner and shaft share one axle. Its far end enters the generator.
	var axle_mount := Node3D.new()
	axle_mount.position = Vector3(4.8, TAILWATER_Y, 1.12)
	axle_mount.rotation.y = deg_to_rad(-62.0)
	world.add_child(axle_mount)
	turbine = RUNNER_MODEL.instantiate()
	turbine.name = "WaterTurbine"
	axle_mount.add_child(turbine)
	current.build(world,GATE_Y,axle_mount)
	active_channels = current.jets
	spray = current.mist
	VISUAL_STYLE.place_prop(world, GENERATOR_HOUSING, Vector3(6.45, 0.39, 0.24), Vector3(1.24, 1.23, 1.10))
	generator_light = _sphere("GeneratorPower", Vector3(6.45, 1.8, 0.55), 0.28, Color("ffe872"), true)
	# Keep the entire turbine → generator → city chain inside laptop viewports.
	power_line = _box("PowerToCity", Vector3(7.6, 2.0, 0.4), Vector3(2.4, 0.10, 0.12), Color("ffe872"), true)
	for pulse_index in range(4):
		electric_pulses.append(_sphere("ElectricityToCity%d" % pulse_index, Vector3(6.45, 2.0, 0.65), 0.10, Color("fff4a1"), true))
	city_window_material = _material(Color("ffe58b"), true)
	city_window_dark_material = _material(Color("516171"), false)
	for house_x in [7.6, 8.8]:
		VISUAL_STYLE.place_prop(world, CITY_HOME, Vector3(house_x, 0.37, -0.3), Vector3(0.44, 0.60, 0.44))
		for floor_index in range(2):
			var window := _box("CityWindow", Vector3(house_x, 0.82 + floor_index * 0.58, 0.23), Vector3(0.64, 0.24, 0.04), Color("516171"))
			city_windows.append(window)
	city_light = _sphere("CityLight", Vector3(8.2, 1.8, 0.75), 0.33, Color("ffe872"), true)
	var city_label := Label3D.new()
	city_label.position = Vector3(8.2, 3.1, 0.5)
	city_label.text = "도시 전력"
	city_label.font_size = 51
	city_label.pixel_size = 0.007
	city_label.outline_size = 8
	city_label.no_depth_test = true
	world.add_child(city_label)
	for station in [{"name": "터빈", "where": Vector3(4.8, 2.55, 1.0)}, {"name": "발전기", "where": Vector3(6.45, 2.55, 1.0)}]:
		var station_label := Label3D.new()
		station_label.text = str(station["name"])
		station_label.position = station["where"]
		station_label.font_size = 44
		station_label.pixel_size = 0.008
		station_label.outline_size = 8
		station_label.no_depth_test = true
		world.add_child(station_label)
	head_marker = _box("HeadDistance", Vector3(-10.45, 2.4, 1.45), Vector3(0.10, 2.5, 0.10), Color("ffe073"), true)

func _spawn_hero(player_data: Dictionary) -> void:
	if is_instance_valid(hero):
		hero.queue_free()
	hero = PLAYER_PAWN.new()
	world.add_child(hero)
	var hero_data := player_data.duplicate(true)
	hero_data["index"] = 0
	hero.call("setup_arcade_player", hero_data, PLAYER_PAWN.ArcadePose.SIDE)
	hero.position = Vector3(hero_x, hero_y, 1.8)
	hero.scale = Vector3.ONE * 2.1
	hero.use_arcade_rig()
	settling = 0.0
	current_grip = -1
	_show_generation(0.0)
	for i in gate_doors.size():
		gate_doors[i].position.y = GATE_Y[i]
	if not action_fx.reduced: viewport.get_node("ArcadeHorizon").get_child(0).breeze = 11.0
	if hero.shadow_mesh:
		hero.shadow_mesh.visible = true
	hero.call("_set_avatar_animation_state", false)
	VISUAL_STYLE.style_hero(hero)

func _build_overlay() -> void:
	var header_background := ColorRect.new()
	header_background.anchor_right = 1.0
	header_background.offset_bottom = 64.0
	header_background.color = Color("092732ed")
	header_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(header_background)
	level_label = _overlay_label(Vector2(14, 7), Vector2(330, 36), "저수위 34%", Color("fff0b4"), HORIZONTAL_ALIGNMENT_LEFT, 20)
	energy_label = _overlay_label(Vector2(600, 7), Vector2(945, 36), "누적 생산 0.0 kWh", Color("ffe381"), HORIZONTAL_ALIGNMENT_RIGHT, 20)
	head_label = _overlay_label(Vector2(14, 36), Vector2(270, 62), "낙차 39m", Color("aeebfa"), HORIZONTAL_ALIGNMENT_LEFT, 17)
	output_label = _overlay_label(Vector2(690, 36), Vector2(945, 62), "발전 0.0 MW", Color("9af5d0"), HORIZONTAL_ALIGNMENT_RIGHT, 18)
	choice_label = _overlay_label(Vector2.ZERO, Vector2(240, 26), "", Color("fff0b4"), HORIZONTAL_ALIGNMENT_CENTER, 17)
	choice_label.anchor_right = 0.0
	choice_label.size = Vector2(240, 26)
	choice_label.clip_text = true
	warning_label = _overlay_label(Vector2(283, 7), Vector2(680, 35), "넘침까지 남은 시간", Color("ffca7e"), HORIZONTAL_ALIGNMENT_CENTER, 19)
	forecast_label = _overlay_label(Vector2(290, 36), Vector2(680, 62), "", Color("eafaff"), HORIZONTAL_ALIGNMENT_CENTER, 17)
	control_label = _overlay_label(Vector2(20, 213), Vector2(940, 242), MINIGAME_INPUT.hint("hydro_gate", "A/D 이동 · W 점프 · Space 열기 · E 닫기"), Color("fff0b4"), HORIZONTAL_ALIGNMENT_CENTER, 17)
	control_label.anchor_top = 1.0
	control_label.anchor_bottom = 1.0
	control_label.offset_top = -32.0
	control_label.offset_bottom = -5.0
	charge_label = _overlay_label(Vector2.ZERO, Vector2(140, 20), "", Color("fff0b4"), HORIZONTAL_ALIGNMENT_CENTER, 14)
	charge_label.anchor_right = 0.0
	charge_label.size = Vector2(70, 20)
	charge_bar = ProgressBar.new()
	charge_bar.size = Vector2(140, 10)
	charge_bar.max_value = 1.0
	charge_bar.show_percentage = false
	charge_normal_style = _bar_style(Color("52e4be"))
	charge_danger_style = _bar_style(Color("ff7b68"))
	charge_bar.add_theme_stylebox_override("background", _bar_style(Color("183645")))
	charge_bar.add_theme_stylebox_override("fill", charge_normal_style)
	add_child(charge_bar)
	# The default theme initially expands ProgressBar to 24 px. Reapply the
	# compact size after its custom styles are active so the tap count stays clear.
	charge_bar.size = Vector2(140, 10)
	flash = ColorRect.new()
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.color = Color.TRANSPARENT
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(flash)
	result_label = _overlay_label(Vector2(160, 94), Vector2(800, 172), "", Color("ffe276"), HORIZONTAL_ALIGNMENT_CENTER, 34)
	var result_style := _bar_style(Color("102837ef"))
	result_style.set_corner_radius_all(12)
	result_label.add_theme_stylebox_override("normal", result_style)
	result_label.visible = false

func _process(delta: float) -> void:
	visual_time += delta
	if not running or overflowed:
		_animate_world(delta)
		return
	var move_axis := float(int(MINIGAME_INPUT.is_pressed(KEY_D) or MINIGAME_INPUT.is_pressed(KEY_RIGHT)) - int(MINIGAME_INPUT.is_pressed(KEY_A) or MINIGAME_INPUT.is_pressed(KEY_LEFT)))
	var jump_down := MINIGAME_INPUT.is_pressed(KEY_W) or MINIGAME_INPUT.is_pressed(KEY_UP)
	_advance_hero(delta, move_axis, jump_down and not jump_was_down)
	jump_was_down = jump_down
	var space_down := MINIGAME_INPUT.is_pressed(KEY_SPACE)
	if space_down and not space_was_down:
		_tap_selected_gate()
	space_was_down = space_down
	var close_down := MINIGAME_INPUT.is_pressed(KEY_E)
	if close_down and not close_was_down:
		_close_open_gate(true)
	close_was_down = close_down
	_advance_simulation(delta)
	_animate_world(delta)

func _advance_hero(delta: float, move_axis: float, jump_pressed: bool) -> void:
	hero_move_axis = move_axis
	hero_x = clampf(hero_x + move_axis * HERO_RUN_SPEED * delta, HERO_MIN_X, HERO_MAX_X)
	if hero_floor_index >= 0:
		if jump_pressed:
			hero_velocity_y = HERO_JUMP_SPEED
			hero_floor_index = -1
		elif hero_x >= PLATFORM_LEFT[hero_floor_index] and hero_x <= PLATFORM_RIGHT[hero_floor_index]:
			hero_y = platform_height(hero_floor_index)
			hero_velocity_y = 0.0
			_update_station()
			return
		else:
			hero_floor_index = -1
	var previous_y := hero_y
	hero_velocity_y -= HERO_GRAVITY * delta
	hero_y += hero_velocity_y * delta
	if hero_velocity_y <= 0.0:
		for floor_index in range(2, -1, -1):
			var landing_y := platform_height(floor_index)
			if hero_x >= PLATFORM_LEFT[floor_index] and hero_x <= PLATFORM_RIGHT[floor_index] and previous_y >= landing_y and hero_y <= landing_y:
				hero_y = landing_y
				hero_velocity_y = 0.0
				settling = 0.20
				hero_floor_index = floor_index
				break
	if hero_y < platform_height(0) - 1.6:
		hero_x = 3.45
		hero_y = platform_height(0)
		hero_velocity_y = 0.0
		hero_floor_index = 0
		notice = "발판에서 떨어졌어요! 다시 올라가세요."
		notice_remaining = 1.3
	_update_station()

func _update_station() -> void:
	var next_gate := -1
	if hero_floor_index >= 0 and absf(hero_x - LEVER_X[hero_floor_index]) <= LEVER_REACH:
		next_gate = hero_floor_index
	if next_gate != selected_gate:
		selected_gate = next_gate
		charge = 0.0
		tap_age = 10.0
	if practice_mode and selected_gate >= 0:
		practice_reached_lever = true
	_update_visuals()

func _tap_selected_gate() -> void:
	if not running or overflowed:
		return
	if open_gate >= 0:
		if selected_gate != open_gate:
			notice = MINIGAME_INPUT.hint("hydro_gate", "%s 레버로 돌아가 E로 먼저 닫아요." % GATE_NAMES[open_gate])
			notice_remaining = 1.5
		return
	if selected_gate < 0:
		notice = "수문 레버까지 달려가야 열 수 있어요!"
		notice_remaining = 1.2
		return
	if water_level <= GATE_LEVELS[selected_gate] + 1.0:
		charge = 0.0
		notice = "%s 수문에는 아직 물이 닿지 않아요." % GATE_NAMES[selected_gate]
		notice_remaining = 1.2
		return
	current_grip = selected_gate
	charge = minf(1.0, charge + CHARGE_PER_TAP)
	tap_age = 0.0
	if charge >= 1.0:
		_open_selected_gate()
	_update_visuals()

func _open_selected_gate() -> void:
	open_gate = selected_gate
	if hero: hero.rig.mood = 1.0
	if practice_mode:
		practice_opened_gate = true
	last_open_level = water_level
	highest_open_level = water_level
	last_open_generation = generated_kwh
	charge = 0.0
	var power := power_for_gate(water_level, open_gate)
	cue_gate = open_gate
	if power > 0.0:
		action_fx.play_cue(&"release", 1.22)
	notice = "%s 수문 개방! 낙차 %dm · 물이 터빈에 닿으면 약 %.1f MW" % [GATE_NAMES[open_gate], roundi(head_for_level(water_level)), power]
	notice_remaining = 1.6
	# Opening when water is high enough records a useful water-management choice.
	arcade_event.emit(0, true, notice, water_level >= 70.0 and power > 0.0)
	_update_visuals()

func _close_open_gate(manual: bool) -> void:
	if open_gate < 0 or (manual and selected_gate != open_gate):
		if manual:
			notice = MINIGAME_INPUT.hint("hydro_gate", "열린 수문의 레버에서 E를 눌러 닫으세요.")
			notice_remaining = 1.2
		return
	var closed_gate := open_gate
	if manual:
		current_grip = closed_gate
		tap_age = 0.0
	cue_gate = closed_gate
	action_fx.play_cue(&"close", 0.95)
	if practice_mode and manual and practice_generated_power:
		practice_closed_gate = true
	# The small channel draws down more slowly. All gates still need
	# measured generation and a real fall in water level before closing.
	var drawdown := 1.5 if closed_gate == 0 else 3.0
	if manual and generated_kwh > last_open_generation + 0.05 and water_level < highest_open_level - drawdown:
		managed_closures += 1
	open_gate = -1
	notice = "%s 수문 닫힘 · 낙차를 다시 키울 수 있어요." % GATE_NAMES[closed_gate] if manual else "취수구가 드러나 수문이 닫혔어요."
	notice_remaining = 1.4
	_update_visuals()

func _advance_simulation(delta: float) -> void:
	if not running or overflowed:
		return
	tap_age += delta
	if tap_age > CHARGE_HOLD_SECONDS and charge > 0.0:
		charge = maxf(0.0, charge - CHARGE_DECAY_PER_SECOND * delta)
	notice_remaining = maxf(0.0, notice_remaining - delta)
	var inflow := 2.8 if practice_mode else inflow_for_time(elapsed + delta * 0.5, rain_seed)
	var flow := flow_for_gate(water_level, open_gate)
	var power := power_for_gate(water_level, open_gate)
	var gained_kwh := power * 1000.0 * delta / 3600.0
	if open_gate >= 0:
		highest_open_level = maxf(highest_open_level, water_level)
	if gained_kwh > 0.0:
		var arrival := elapsed + 1.0 / (6.0 + 6.0*clampf(sqrt(19.62*head_for_level(water_level))/29.0,0.18,1.2))
		pending_energy.append(Vector3(arrival,gained_kwh,0.0))
	water_level += (inflow - flow * DRAIN_PER_FLOW) * delta
	if water_level < 78.0:
		flood_warned = false
	elif water_level >= 86.0 and not flood_warned and open_gate < 0 and not practice_mode:
		flood_warned = true
		action_fx.play_cue(&"high_water", 1.25)
	elapsed += delta
	_release_energy(delta)
	if not practice_mode:
		var before := city_supply.deliveries
		city_supply.advance(elapsed - delta, delta, delivered_mw)
		if city_supply.deliveries > before:
			notice = "도시 공급 성공! 1.5초 동안 필요한 전기를 보냈어요."
			notice_remaining = 1.2
			_flush_generation_score()
	if open_gate >= 0 and water_level <= GATE_LEVELS[open_gate] + 1.0:
		_close_open_gate(false)
	score_elapsed += delta
	if score_elapsed >= SCORE_SECONDS:
		score_elapsed -= SCORE_SECONDS
		_flush_generation_score()
	if practice_mode:
		water_level = minf(water_level, 98.0)
	elif water_level >= 100.0:
		_overflow()
	_update_visuals()

func _overflow() -> void:
	if overflowed:
		return
	_release_energy(0.0,true)
	_flush_generation_score()
	water_level = 100.0
	overflowed = true
	running = false
	open_gate = -1
	charge = 0.0
	if is_instance_valid(result_label):
		result_label.text = "댐 넘침! 게임 오버\n만든 전기 %.1f kWh" % generated_kwh
		result_label.visible = true
		flash.color = Color(0.94, 0.36, 0.26, VISUAL_STYLE.WARNING_FLASH_ALPHA)
	arcade_event.emit(0, false, "댐이 넘쳤어요! 더 일찍 수문을 열어야 합니다.", false)
	game_over.emit(generated_kwh)

func _flush_generation_score() -> void:
	if practice_mode:
		return
	var points := roundi(generated_kwh * SCORE_PER_KWH) + city_supply.deliveries * SUPPLY_BONUS - awarded_points
	if points <= 0:
		return
	awarded_points += points
	arcade_event.emit(points, true, "터빈 발전 · 누적 %.1f kWh" % generated_kwh, false)

func _animate_world(delta: float) -> void:
	action_fx.advance(delta)
	if not running and practice_mode:
		runoff_time += delta
		_release_energy(delta)
		energy_label.text = "생산  %.1f kWh" % generated_kwh
	for i in range(gate_doors.size()):
		var raised := i == open_gate
		gate_doors[i].position.y = move_toward(gate_doors[i].position.y, GATE_Y[i] + (0.66 if raised else 0.0), delta * 2.9)
		var open_fraction := clampf((gate_doors[i].position.y-GATE_Y[i])/0.66,0.0,1.0)
		gate_opening[i] = open_fraction
		var pushing := sin(PI*clampf(tap_age/0.34,0,1)) if i == current_grip else 0.0
		grips[i].position.y = GATE_Y[i]+0.55-0.10*pushing
		var lever_angle := -0.68 if raised else (0.20 + 0.46 * charge if selected_gate == i else 0.20)
		gate_lever_pivots[i].rotation.y = lerp_angle(gate_lever_pivots[i].rotation.y, lever_angle * 3.0, 1.0 - exp(-delta * 14.0))
	var rain_rate := inflow_for_time(elapsed, rain_seed)
	var visible_drops := roundi(24.0 * clampf((rain_rate - 3.0) / 13.0, 0.18, 1.0))
	for drop_index in range(rain_streaks.size()):
		var drop := rain_streaks[drop_index]
		drop.visible = drop_index < visible_drops
		drop.position.y -= delta * (2.4 + rain_rate * 0.27)
		if drop.position.y < RESERVOIR_BOTTOM + water_level / 100.0 * RESERVOIR_HEIGHT:
			drop.position.y = 6.05 + float(drop_index % 5) * 0.17
	if is_instance_valid(hero):
		var dx := hero_x - hero.position.x
		hero.position = Vector3(hero_x, hero_y, 1.8)
		var phase := clampf(0.5 - 0.5 * hero_velocity_y / HERO_JUMP_SPEED, 0.0, 1.0)
		hero.set_arcade_flight_phase(phase if hero_floor_index < 0 else -1.0)
		var contact_floor := hero_floor_index
		if contact_floor < 0:
			for candidate in range(2, -1, -1):
				if hero_x >= PLATFORM_LEFT[candidate] and hero_x <= PLATFORM_RIGHT[candidate] and platform_height(candidate) <= hero_y:
					contact_floor = candidate
					break
		if hero.shadow_mesh:
			hero.shadow_mesh.visible = contact_floor >= 0
		if contact_floor >= 0:
			var surface_y := platform_height(contact_floor)
			VISUAL_STYLE.update_contact_shadow(hero, surface_y, hero_y - surface_y)
		hero.present_arcade_step(dx)
		settling = maxf(0.0,settling-delta)
		hero.rig.bend = 0.65*sin(PI*settling/0.2)+0.40*smoothstep(6.0,8.0,hero_velocity_y)
		var engaging := selected_gate >= 0 and selected_gate == current_grip and tap_age < 0.36
		hero.rig.reach_weight = move_toward(hero.rig.reach_weight,1.0 if engaging else 0.0,delta*9.0)
		if engaging:
			var handle := grips[selected_gate]
			var sign_x := 1.0 if hero_x <= handle.position.x else -1.0
			hero.rig.facing = sign_x * 2.97
			hero.rig.reach = Vector3(hero_x + sign_x*hero.rig.half_width,handle.position.y,handle.position.z)
		elif hero.rig.reach_weight == 0:
			hero.rig.facing = INF
	var outlet := open_gate if open_gate >= 0 else cue_gate
	var head := head_for_level(water_level)
	current.advance(delta,open_gate,gate_opening,flow_for_gate(water_level,outlet),head,power_for_gate(water_level,outlet),action_fx.reduced)
	current.surface(water_mesh.size.y,RESERVOIR_BOTTOM,GATE_Y[outlet],action_fx.reduced)
	if elapsed > 0.0: current.energy = delivered_mw
	_show_generation(current.energy)
	var flow: float = current.discharge
	var target_speed := flow * 0.12 * sqrt(head/42.0)
	var acceleration := 7.0 if flow > 0.0 else 11.0
	var ramp_time := minf(delta, absf(target_speed - turbine_speed) / acceleration)
	var next_speed := move_toward(turbine_speed, target_speed, acceleration * delta)
	var angle := (turbine_speed + next_speed) * 0.5 * ramp_time + next_speed * (delta - ramp_time)
	turbine.rotate_z(-angle)
	turbine_speed = next_speed
	if flow <= 0.0:
		return
	generator_light.scale = Vector3.ONE * (0.85 + 0.18 * sin(visual_time * 10.0))
	electric_pulse_phase = fposmod(electric_pulse_phase + delta * (0.55 + visual_power_fraction * 1.2), 1.0)
	for pulse_index in range(electric_pulses.size()):
		var progress := fposmod(electric_pulse_phase + float(pulse_index) * 0.25, 1.0)
		electric_pulses[pulse_index].position = Vector3(6.45, 2.0, 0.65).lerp(Vector3(8.8, 2.0, 0.65), progress)

func _show_generation(power: float) -> void:
	visual_power_fraction = clampf(power / 16.0,0.0,1.0)
	var generating := power >= 0.05
	generator_light.visible = generating
	city_light.visible = generating
	power_line.visible = generating
	city_light.scale = Vector3.ONE * lerpf(0.55,1.0,visual_power_fraction)
	city_window_material.emission_energy_multiplier = lerpf(0.15,0.85,visual_power_fraction)
	for window in city_windows:
		window.material_override = city_window_material if generating else city_window_dark_material
	for pulse in electric_pulses:
		pulse.visible = generating
		pulse.scale = Vector3.ONE * lerpf(0.5,1.0,visual_power_fraction)
	output_label.text = "발전  %.1f MW" % power

func _update_visuals() -> void:
	if not is_instance_valid(water):
		return
	var water_height := maxf(0.05, water_level / 100.0 * RESERVOIR_HEIGHT)
	water_mesh.size.y = water_height
	water.position = Vector3(-6.3, RESERVOIR_BOTTOM + water_height * 0.5, 0.1)
	head_marker.position.y = (RESERVOIR_BOTTOM + water_height + TAILWATER_Y) * 0.5
	(head_marker.mesh as BoxMesh).size.y = maxf(0.1, RESERVOIR_BOTTOM + water_height - TAILWATER_Y)
	current.surface(water_height,RESERVOIR_BOTTOM,GATE_Y[cue_gate],action_fx.reduced)
	for gate_index in range(3):
		var submerged := water_level > GATE_LEVELS[gate_index] + 1.0
		var opened := open_gate == gate_index
		gate_doors[gate_index].material_override = gate_open_material if opened else (gate_selected_material if gate_index == selected_gate else gate_closed_material)
		gate_plates[gate_index].set_shader_parameter("edge", Color("82ffd5") if opened else Color("548198"))
		gate_labels[gate_index].text = "%s · %s · %s" % [GATE_NAMES[gate_index], ["작은 수로", "중간 수로", "큰 수로"][gate_index], "열림 ≈" if opened else ("물 닿음" if submerged else "마름")]
		gate_labels[gate_index].modulate = Color("85ffcf") if opened else (Color("ffe696") if gate_index == selected_gate else Color("d6e6e9"))
		lever_lights[gate_index].material_override = gate_open_material if opened else (gate_selected_material if gate_index == selected_gate else gate_closed_material)
	var overflow_eta := 0.0 if overflowed else projected_overflow_seconds(water_level, elapsed, rain_seed, open_gate)
	var danger := water_level >= 86.0 and overflow_eta >= 0.0
	var status := "방류 중" if open_gate >= 0 else "↑ 물 모으기"
	if water_level >= 86.0:
		status = "넘침 위험!" if danger else "높은 수위"
	level_label.text = "물 높이 100% · 범람" if overflowed else "물 높이 %d%%  %s" % [roundi(water_level), status]
	level_label.add_theme_color_override("font_color", Color("ff8675") if danger else Color("fff0b4"))
	energy_label.text = "생산  %.1f kWh" % generated_kwh
	head_label.text = "낙차  %dm" % roundi(head_for_level(water_level))
	if selected_gate >= 0:
		choice_label.text = "%s · %s" % [GATE_NAMES[selected_gate], MINIGAME_INPUT.hint("hydro_gate", "E 닫기") if open_gate == selected_gate else MINIGAME_INPUT.hint("hydro_gate", "Space ×3 열기")]
	else:
		choice_label.text = "수문 레버까지 이동하세요 · 현재 층 %d" % (hero_floor_index + 1) if hero_floor_index >= 0 else "점프해서 위층 발판에 착지하세요"
	if selected_gate >= 0 and open_gate >= 0 and selected_gate != open_gate:
		choice_label.text = "%s 레버에서 먼저 닫기" % GATE_NAMES[open_gate]
	elif selected_gate >= 0 and open_gate < 0 and water_level <= GATE_LEVELS[selected_gate]+1.0:
		choice_label.text = "%s · 수위 %d%% 초과 시 열림" % [GATE_NAMES[selected_gate], int(GATE_LEVELS[selected_gate])+1]
	if overflowed:
		warning_label.text = "댐이 넘쳐 발전을 멈췄어요"
		forecast_label.text = "도시 공급 %d회" % city_supply.deliveries
		control_label.text = "다음에는 폭우가 오기 전에 상단 수문을 열어요."
		choice_label.hide()
		charge_bar.hide()
		charge_label.hide()
		return
	warning_label.text = "넘침까지 약 %.1f초%s" % [overflow_eta, " · 방류 중" if open_gate >= 0 else ""] if overflow_eta >= 0.0 else ("방류 중 · 범람 위험 낮음" if open_gate >= 0 else "종료 전 범람 위험 낮음")
	warning_label.add_theme_color_override("font_color", Color("ff756e") if danger else Color("ffcf7d"))
	if not practice_mode:
		var index := clampi(floori((elapsed + 0.000001) / SUPPLY_PERIOD), 0, CITY_MW.size()-1)
		var change := float(RAIN_ENDS[rain_segment(elapsed)])
		var next_inflow := inflow_for_time(change, rain_seed)
		var target := float(CITY_MW[index])
		var done := city_supply.period == index and city_supply.fulfilled
		var progress := city_supply.streak if city_supply.period == index else 0.0
		var remaining := maxf(0.0, change - elapsed)
		var weather := "%.1f초 뒤 %s" % [remaining, _rain_name(next_inflow)] if index < CITY_MW.size()-1 else "종료 %.1f초" % remaining
		var request := "물 모으기"
		if done:
			request = "공급 성공 +%d" % SUPPLY_BONUS
		elif target > 0.0:
			request = "목표 %.1f MW · %.1f/%.1f초" % [target, floorf(progress * 10.0) / 10.0, SUPPLY_SECONDS]
		forecast_label.text = weather + " · " + request
		forecast_label.add_theme_color_override("font_color", Color("90ffcf") if done else Color("fff0b4"))
		if notice_remaining <= 0.0:
			notice = _supply_hint(index, done)
	else:
		warning_label.text = "조작 연습 · 넘침 없음"
		forecast_label.text = "점수 없는 조작 연습"
	control_label.text = MINIGAME_INPUT.hint("hydro_gate", "A/D 이동 · W 점프 · 레버 앞 Space ×3 · E 닫기") if practice_mode else notice
	choice_label.visible = selected_gate >= 0
	charge_bar.visible = selected_gate >= 0 and open_gate < 0
	charge_label.visible = charge_bar.visible
	if selected_gate >= 0:
		var control_point := camera.unproject_position(Vector3(LEVER_X[selected_gate], GATE_Y[selected_gate] + 1.12, 1.2))
		control_point.x = clampf(control_point.x, 20.0, maxf(20.0, size.x - 280.0))
		control_point.y = clampf(control_point.y, 96.0, maxf(96.0, size.y - 95.0))
		# Place the local callout beside, not above, the lever: the hero stands
		# directly under the beacon and otherwise hides the tap count with its head.
		choice_label.position = control_point + Vector2(30, 1)
		charge_bar.position = control_point + Vector2(30, 29)
		charge_label.position = control_point + Vector2(178, 23)
	charge_label.text = "%d / 3번" % mini(3, roundi(charge / CHARGE_PER_TAP))
	charge_bar.value = charge
	charge_bar.add_theme_stylebox_override("fill", charge_danger_style if water_level >= 86.0 else charge_normal_style)

func _supply_hint(index: int, done: bool) -> String:
	if open_gate >= 0 and selected_gate != open_gate:
		return MINIGAME_INPUT.hint("hydro_gate", "%s 레버에서 E로 먼저 닫아야 수문을 바꿀 수 있어요." % GATE_NAMES[open_gate])
	if index == 0 and not done:
		return "하단에서 먼저 발전해 도시의 불을 켜요."
	if open_gate == 2 and index in [1,2,4]:
		return "비가 잦아들 때까지 열어 둬요. 물이 빠지면 닫고 중단으로!"
	if index in [0,1] or (index == 3 and (done or water_level < 66.0)):
		return MINIGAME_INPUT.hint("hydro_gate", "E로 닫아 물을 모아요. 폭우 전에 상단으로 점프!") if open_gate >= 0 else "상단으로 올라가 물이 닿으면 열어요. 폭우가 다가와요!"
	if index in [2,4]:
		return "폭우에는 상단에서 많은 물을 흘려보내요."
	if open_gate == 2:
		return MINIGAME_INPUT.hint("hydro_gate", "지금 E로 상단을 닫고 오른쪽 중단 레버로 내려가요.")
	return "마지막까지 남은 물로 발전해요." if done else "소강 때는 중단에서 오래 발전할 수 있어요."

static func _rain_name(rate: float) -> String:
	return "폭우" if rate >= 25.0 else ("비" if rate >= 8.0 else "소강")

static func dry_overflow_seconds(level: float, current_time: float, seed_value: int) -> float:
	if level >= 100.0: return 0.0
	var remaining := 100.0 - level
	var cursor := current_time
	var seconds := 0.0
	while cursor < 30.0 and remaining > 0.0:
		var segment_end := float(RAIN_ENDS[rain_segment(cursor)])
		var span := segment_end - cursor
		var rate := inflow_for_time(cursor, seed_value)
		if remaining <= rate * span:
			return seconds + remaining / rate
		remaining -= rate * span
		seconds += span
		cursor = segment_end
	return -1.0

static func projected_overflow_seconds(level: float, current_time: float, seed_value: int, opened_gate: int) -> float:
	if opened_gate < 0:
		return dry_overflow_seconds(level, current_time, seed_value)
	var predicted_level := level
	var predicted_gate := opened_gate
	var cursor := current_time
	while cursor < 30.0:
		var step := minf(0.10, float(RAIN_ENDS[rain_segment(cursor)]) - cursor)
		var rain := inflow_for_time(cursor + step * 0.5, seed_value)
		var flow := flow_for_gate(predicted_level, predicted_gate)
		predicted_level += (rain - flow * DRAIN_PER_FLOW) * step
		cursor += step
		if predicted_level >= 100.0:
			return cursor - current_time
		if predicted_gate >= 0 and predicted_level <= GATE_LEVELS[predicted_gate] + 1.0:
			predicted_gate = -1
	return -1.0

func _box(node_name: String, where: Vector3, dimensions: Vector3, color: Color, glowing: bool = false, parent: Node3D = null) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = where
	instance.material_override = _material(color, glowing)
	(parent if parent != null else world).add_child(instance)
	return instance

func _sphere(node_name: String, where: Vector3, radius: float, color: Color, glowing: bool = false, parent: Node3D = null) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 12
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = where
	instance.material_override = _material(color, glowing)
	(parent if parent != null else world).add_child(instance)
	return instance

func _material(color: Color, glowing: bool) -> StandardMaterial3D:
	return VISUAL_STYLE.material(color, glowing)

func _overlay_label(from: Vector2, to: Vector2, content: String, color: Color, alignment: HorizontalAlignment, font_size: int) -> Label:
	var label := Label.new()
	label.anchor_left = from.x / 960.0
	label.anchor_right = to.x / 960.0
	label.offset_top = from.y
	label.offset_bottom = to.y
	label.text = content
	label.horizontal_alignment = alignment
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color("173744"))
	label.add_theme_constant_override("outline_size", 5)
	add_child(label)
	return label

func _bar_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(7)
	return style

func _draw_action_cue(_layer: Control, kind: StringName, _from: Vector2, _to: Vector2, t: float, alpha: float, _amount: float) -> void:
	var tint := Color(1.0, 1.0, 1.0, alpha)
	var gate := action_fx.project(Vector3(-0.65, GATE_Y[cue_gate], 0.86))
	if kind == &"release": return
	var foam := Color("e1fff3") * tint
	if kind != &"release":
		var y := RESERVOIR_BOTTOM + RESERVOIR_HEIGHT * clampf(water_level / 100.0, 0, 1)
		var bank := action_fx.project(Vector3(-1.8, y, 1.1))
		var far_bank := action_fx.project(Vector3(-10.4, y, 1.1))
		var end := bank.lerp(far_bank, smoothstep(0, 0.9, t))
		var front := bank.lerp(end, 0.45)
		var points := PackedVector2Array()
		for i in range(22):
			var f := i / 21.0
			var rise := sin(f * PI) * sin(f * TAU * 2.0 - t * 3.5) * 6.0
			points.append(front.lerp(end, f) + Vector2(0, rise))
		action_fx.stroke(points, Color("ffca7b") * tint if kind == &"high_water" else foam, 3.8)
		if kind == &"close":
			for i in [-1.0, 1.0]:
				var jaw := gate + Vector2(i * lerpf(20.0, 3.0, smoothstep(0.0, 0.5, t)), 0)
				action_fx.stroke([jaw + Vector2.UP * 7, jaw + Vector2.DOWN * 7], foam, 4.5)
		return
