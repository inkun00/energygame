extends SubViewportContainer
class_name BatteryShuttle3D

const STORAGE_CABINET = preload("res://assets/models/arcade/storage.glb")
const PV_STATION = preload("res://assets/models/village/solar_array.glb")
const CITY_HOME = preload("res://assets/models/village/cottage.glb")

## 햇빛이 많을 때 남는 전기를 배터리에 넣고, 흐릴 때 저장 전기를 도시로
## 옮기는 왕복 동작으로 '충전 후 방전'을 자연스럽게 익히는 30초 아케이드입니다.

signal arcade_event(points: int, success: bool, message: String, count_correct: bool)

const MINIGAME_INPUT = preload("res://scripts/minigames/MiniGameInput.gd")
const PLAYER_PAWN = preload("res://scripts/player/PlayerPawn.gd")
const VISUAL_STYLE = preload("res://scripts/minigames/MiniGameVisualStyle.gd")
const MotionLayer = preload("res://scripts/minigames/ArcadeMotionLayer.gd")
var motion := MotionLayer.new()
const PHASE_SECONDS := 5.0
const PHASE_PROFILES := [[4.0, 6.0, 5.0, 4.0, 6.0, 5.0], [5.0, 5.0, 5.0, 4.0, 7.0, 4.0], [6.0, 4.0, 4.0, 6.0, 4.0, 6.0]]
const BATTERY_CAPACITY := 4
const INITIAL_CHARGE := 0
const STORE_POINTS := 20
const SUPPLY_POINTS := 80
const RUN_SPEED := 6.8
const SOLAR_X := -4.3
const BATTERY_X := 0.0
const CITY_X := 4.3
const STATION_REACH := 0.42

var viewport: SubViewport
var world: Node3D
var hero: Node3D
var pace := 0.0
var pickup_time := 0.0
var cargo_orb: MeshInstance3D
var sun: Node3D
var cloud: Node3D
var battery_cells: Array[MeshInstance3D] = []
var city_windows: Array[MeshInstance3D] = []
var solar_light: MeshInstance3D
var battery_light: MeshInstance3D
var city_light: MeshInstance3D
var transfer_pulses: Array[MeshInstance3D] = []
var solar_label: Label3D
var city_label: Label3D
var battery_state_label: Label3D
var flow_step_labels: Array[Label] = []
var charging_remaining := 0.0
var supply_remaining := 0.0
var phase_label: Label
var phase_timer_label: Label
var charge_label: Label
var cargo_label: Label
var instruction_label: Label
var flash: ColorRect
var charged_material: StandardMaterial3D
var empty_material: StandardMaterial3D
var solar_material: StandardMaterial3D
var stored_material: StandardMaterial3D
var city_on_material: StandardMaterial3D
var city_off_material: StandardMaterial3D
var elapsed := 0.0
var hero_x := 0.0
var battery_units := INITIAL_CHARGE
var cargo := 0 # 0: 없음, 1: 남는 태양광 전기, 2: 배터리에서 꺼낸 전기
var previous_phase := -1
var interaction_cooldown := 0.0
var visual_time := 0.0
var city_flash_remaining := 0.0
var city_energy_remaining := 0.0
var game_seed := 1
var flash_remaining := 0.0
var running := false
var notice := ""
var notice_remaining := 0.0

func _init() -> void:
	add_child(motion)

func _ready() -> void:
	stretch = true
	custom_minimum_size = Vector2(0, 286)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_world()
	motion.attach(self, world, _draw_relay_motion)
	_build_overlay()
	set_process(true)

func setup(player_data: Dictionary, round_seed: int) -> void:
	motion.clear()
	pace = 0.0
	pickup_time = 0.0
	if not motion.reduced: viewport.get_node("ArcadeHorizon").get_child(0).breeze = 13.0
	game_seed = round_seed
	elapsed = 0.0
	hero_x = 0.0
	battery_units = INITIAL_CHARGE
	cargo = 0
	previous_phase = -1
	interaction_cooldown = 0.0
	visual_time = 0.0
	city_flash_remaining = 0.0
	city_energy_remaining = 0.0
	flash_remaining = 0.0
	charging_remaining = 0.0
	supply_remaining = 0.0
	notice = "햇빛이 많아요. 왼쪽에서 남는 전기를 가져오세요!"
	notice_remaining = 2.7
	_spawn_hero(player_data)
	_update_visuals()
	running = true

func tutorial_demo_step(demo_time: float) -> Dictionary:
	if cargo == 0 and hero_x >= CITY_X - STATION_REACH:
		return {"keys": [], "hint": "구름이 끼어도 저장해 둔 전기로 도시의 불을 켰어요.", "done": demo_time >= 9.0}
	if demo_time < 1.5:
		return {"keys": [], "hint": "해가 떠 있는 동안 태양광 발전소에서 남는 전기를 받아요."}
	if cargo == 1:
		return {"keys": [KEY_D], "hint": "받은 전기를 가운데 배터리까지 운반해 한 칸 저장해요."}
	if cargo == 2:
		return {"keys": [KEY_D], "hint": "구름이 꼈어요. 배터리에서 꺼낸 전기를 오른쪽 도시까지 가져가요."}
	if battery_units > 0:
		return {"keys": [], "hint": "배터리에 한 칸이 찼어요. 가운데에서 구름이 낄 때까지 기다려요."}
	return {"keys": [KEY_A], "hint": "왼쪽 태양광 발전소에 닿으면 남는 전기를 받을 수 있어요."}

func set_running(value: bool) -> void:
	running = value
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if value else SubViewport.UPDATE_DISABLED
	if is_instance_valid(hero):
		hero.call("_set_avatar_animation_state", false)

static func phase_for_time(seconds: float, round_seed: int = 1) -> Dictionary:
	var profile: Array = PHASE_PROFILES[posmod(round_seed, PHASE_PROFILES.size())]
	var cursor := fposmod(maxf(0.0, seconds), 30.0)
	for phase in range(profile.size()):
		var span := float(profile[phase])
		if cursor < span:
			return {"index": phase, "sunny": phase % 2 == 0, "remaining": span - cursor, "demand": 1 + posmod(round_seed + int(phase / 2), 3)}
		cursor -= span
	return {"index": 0, "sunny": true, "remaining": float(profile[0]), "demand": 1}

# Credit only energy still needed before solar generation resumes.
static func needs_delivery(phase: Dictionary, reserve: float) -> bool:
	return not phase.sunny and reserve + 0.00001 < float(phase.remaining) * float(phase.demand) * 0.22

static func is_sunny_at(seconds: float, round_seed: int = 1) -> bool:
	return bool(phase_for_time(seconds, round_seed)["sunny"])

func _build_world() -> void:
	viewport = SubViewport.new()
	viewport.name = "BatteryShuttleViewport"
	viewport.size = Vector2i(960, 286)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.handle_input_locally = false
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_2X
	add_child(viewport)
	world = Node3D.new()
	viewport.add_child(world)
	VISUAL_STYLE.add_environment(world)
	VISUAL_STYLE.add_key_light(world, Vector3(-45, -22, 0))
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	VISUAL_STYLE.frame_course(viewport, camera, 6.3, 13.5)
	camera.position = Vector3(0, 5.1, 12.8)
	camera.current = true
	world.add_child(camera)
	camera.look_at(Vector3(0, 1.45, 0), Vector3.UP)
	charged_material = _material(Color("75f8bd"), true)
	empty_material = _material(Color("42616b"), false)
	solar_material = _material(Color("ffe477"), true)
	stored_material = _material(Color("8ee8ff"), true)
	city_on_material = _material(Color("ffe988"), true)
	city_off_material = _material(Color("61757b"), false)
	_box("Ground", world, Vector3(0, -0.18, 0), Vector3(12.5, 0.35, 6.0), VISUAL_STYLE.FIELD)
	_box("Runway", world, Vector3(0, 0.02, 1.6), Vector3(10.3, 0.08, 1.45), VISUAL_STYLE.CREAM)
	for mark in range(-3, 4):
		_box("PathMark%d" % mark, world, Vector3(float(mark) * 1.28, 0.08, 1.6), Vector3(0.45, 0.03, 0.06), Color("fff2b8"), true)
	_build_solar_station()
	_build_battery_station()
	_build_city_station()
	cargo_orb = _sphere("CarriedElectricity", world, Vector3(0, 2.5, 1.75), 0.17, Color("ffe477"), true)
	cargo_orb.visible = false
	_box("CellGuard",cargo_orb,Vector3(0,-0.115,0),Vector3(0.43,0.055,0.24),Color("254b60"))
	for side in [-1,1]:
		_box("Contact",cargo_orb,Vector3(side*0.2,-0.015,0),Vector3(0.056,0.205,0.19),Color("f4d183"))
		VISUAL_STYLE.shade(world,Vector3(side*CITY_X,0.015,-0.73),Vector2(3.75,2.35))
		_box("Line",world,Vector3(2.36*side,0.07,2.1),Vector3(4.6,0.018,0.05),Color("42737f"))
	VISUAL_STYLE.shade(world,Vector3(0,0.016,-0.84),Vector2(3.35,2.10))
	for index in range(4):
		var pulse := _sphere("TransportPulse%d" % index, world, Vector3.ZERO, 0.06, Color("ffe477"), true)
		pulse.visible = false
		transfer_pulses.append(pulse)
	for source_x in [SOLAR_X, BATTERY_X]:
		var destination_x: float = BATTERY_X if source_x == SOLAR_X else CITY_X
		_box("EnergyTransferLane", world, Vector3((float(source_x) + destination_x) * 0.5, 0.11, 2.08), Vector3(destination_x - float(source_x) - 0.65, 0.035, 0.06), Color("789a94"))
		for wing in [-1.0, 1.0]:
			var arrow := _box("FlowArrow", world, Vector3(destination_x - 0.44, 0.12, 2.08 + wing * 0.10), Vector3(0.30, 0.035, 0.045), Color("fff0b4"))
			arrow.rotation.y = wing * PI * 0.25

func _build_solar_station() -> void:
	VISUAL_STYLE.place_prop(world, PV_STATION, Vector3(SOLAR_X, 0.06, -0.8), Vector3.ONE * 1.5)
	solar_light = _sphere("SolarPower", world, Vector3(SOLAR_X, 2.35, -0.2), 0.20, Color("ffe477"), true)
	solar_label = _label3d("태양광\n남는 전기", Vector3(SOLAR_X, 2.88, 0.30), Color("fff0b8"))
	sun = Node3D.new()
	sun.position = Vector3(SOLAR_X, 4.05, -1.0)
	world.add_child(sun)
	_sphere("Sun", sun, Vector3.ZERO, 0.36, Color("ffe277"), true)
	for ray in range(8):
		var angle := float(ray) * TAU / 8.0
		var beam := _box("SunRay", sun, Vector3(cos(angle) * 0.57, sin(angle) * 0.57, 0), Vector3(0.24, 0.09, 0.08), Color("fff1aa"), true)
		beam.rotation.z = angle

func _build_battery_station() -> void:
	VISUAL_STYLE.place_prop(world, STORAGE_CABINET, Vector3(0, 0.04, -0.83), Vector3(2.1, 2.27, 1.27))
	for cell_index in range(BATTERY_CAPACITY):
		var cell := _box("ChargeCell%d" % cell_index, world, Vector3(-0.08 + (float(cell_index) - 1.5) * 0.30, 1.19, -0.17), Vector3(0.21, 0.34, 0.045), Color("75f8bd"), true)
		battery_cells.append(cell)
	battery_light = _sphere("BatteryIndicator", world, Vector3(0, 2.56, -0.50), 0.16, Color("8ee8ff"), true)
	_box("StoragePad", world, Vector3(0, 0.06, 1.65), Vector3(1.45, 0.12, 1.20), Color("c7e2bf"), true)
	battery_state_label = _label3d("배터리\n저장 0칸", Vector3(0, 3.15, 0.30), Color("c4ffe1"))
	battery_state_label.font_size = 34
	battery_state_label.pixel_size = 0.007

func _build_city_station() -> void:
	_box("CityBase", world, Vector3(CITY_X, 0.32, -0.8), Vector3(2.55, 0.65, 1.9), Color("a4b4aa"))
	for house_index in range(2):
		var house_x := CITY_X + (float(house_index) - 0.5) * 0.95
		VISUAL_STYLE.place_prop(world, CITY_HOME, Vector3(house_x, 0.63, -0.95), Vector3(0.38, 0.55, 0.38))
		for window_index in range(2):
			var pane := _box("Window%d_%d" % [house_index, window_index], world, Vector3(house_x + (float(window_index) - 0.5) * 0.30, 1.48, -0.49), Vector3(0.19, 0.31, 0.05), Color("61757b"))
			city_windows.append(pane)
	city_light = _sphere("CityLight", world, Vector3(CITY_X, 2.45, -0.4), 0.20, Color("61757b"))
	city_label = _label3d("도시", Vector3(CITY_X, 3.03, 0.30), Color("fff0ce"))
	cloud = Node3D.new()
	cloud.position = Vector3(CITY_X, 4.05, -1.0)
	world.add_child(cloud)
	for cloud_piece in range(3):
		_sphere("CloudPiece%d" % cloud_piece, cloud, Vector3((float(cloud_piece) - 1.0) * 0.37, float(cloud_piece % 2) * 0.16, 0), 0.36, Color("e6f0f1"))

func _spawn_hero(player_data: Dictionary) -> void:
	if is_instance_valid(hero):
		hero.queue_free()
	hero = PLAYER_PAWN.new()
	world.add_child(hero)
	var hero_data := player_data.duplicate(true)
	hero_data["index"] = 0
	hero.call("setup_arcade_player", hero_data, PLAYER_PAWN.ArcadePose.SIDE)
	hero.scale = Vector3.ONE * 2.28
	hero.use_arcade_rig()
	hero.rig.parcel = cargo_orb
	hero.position = Vector3(0, 0.13, 1.7)
	if hero.shadow_mesh:
		hero.shadow_mesh.visible = true
	VISUAL_STYLE.update_contact_shadow(hero, 0.13, 0.0)
	hero.call("_set_avatar_animation_state", false)
	VISUAL_STYLE.style_hero(hero)

func _sync_station_labels() -> void:
	for label in [solar_label,battery_state_label,city_label]:
		label.visible = not get_node("ChargeStoreDischargeFlow").visible

func _build_overlay() -> void:
	phase_label = _overlay_label(Vector2(290, 7), Vector2(670, 40), "햇빛 많음 · 남는 전기", Color("ffe386"), 21)
	phase_timer_label = _overlay_label(Vector2(352, 40), Vector2(608, 68), "구름까지 5초", Color("effff7"), 17)
	charge_label = _overlay_label(Vector2(680, 7), Vector2(945, 40), "배터리 1/4칸", Color("a4ffe0"), 20)
	cargo_label = _overlay_label(Vector2(14, 7), Vector2(280, 40), "운반: 없음", Color("fff3bc"), 18)
	var flow_row := HBoxContainer.new()
	flow_row.name = "ChargeStoreDischargeFlow"
	flow_row.anchor_left = 0.08
	flow_row.anchor_right = 0.92
	flow_row.offset_top = 73.0
	flow_row.offset_bottom = 103.0
	flow_row.add_theme_constant_override("separation", 12)
	flow_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(flow_row)
	# Guide previews hide the HUD. During play put all three stations on the
	# same responsive row so perspective labels cannot collide with the HUD.
	flow_row.visibility_changed.connect(_sync_station_labels)
	_sync_station_labels()
	for step in range(3):
		var label := Label.new()
		label.name = "FlowStep%d" % step
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.clip_text = true
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 17)
		label.add_theme_constant_override("outline_size", 5)
		label.add_theme_color_override("font_outline_color", Color("173744"))
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		flow_row.add_child(label)
		flow_step_labels.append(label)
	instruction_label = _overlay_label(Vector2(90, 260), Vector2(870, 285), MINIGAME_INPUT.hint("battery_relay", "A/D로 달리기 · 태양광 → 배터리 → 도시"), Color("fff1ac"), 16)
	instruction_label.anchor_top = 1.0
	instruction_label.anchor_bottom = 1.0
	instruction_label.offset_top = -34.0
	instruction_label.offset_bottom = -7.0
	flash = ColorRect.new()
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.color = Color.TRANSPARENT
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(flash)

func _process(delta: float) -> void:
	motion.advance(delta)
	visual_time += delta
	flash_remaining = maxf(0.0, flash_remaining - delta)
	city_flash_remaining = maxf(0.0, city_flash_remaining - delta)
	charging_remaining = maxf(0.0, charging_remaining - delta)
	supply_remaining = maxf(0.0, supply_remaining - delta)
	if flash_remaining <= 0.0:
		flash.color = Color.TRANSPARENT
	if is_instance_valid(sun):
		sun.rotation.z += delta * 0.4
	if not running:
		return
	elapsed += delta
	var phase_info := phase_for_time(elapsed, game_seed)
	city_energy_remaining = maxf(0.0, city_energy_remaining - float(phase_info["demand"]) * 0.22 * delta)
	interaction_cooldown = maxf(0.0, interaction_cooldown - delta)
	notice_remaining = maxf(0.0, notice_remaining - delta)
	var new_phase := int(phase_info["index"])
	if new_phase != previous_phase:
		if previous_phase >= 0 and not bool(phase_info["sunny"]):
			motion.mark(&"shortage", cloud.position, city_light.position, 1.05)
		previous_phase = new_phase
		notice = "햇빛이 많아요! 남는 전기를 배터리에 저장해요." if bool(phase_info["sunny"]) else "구름이 꼈어요! 도시 필요량 %d · 저장 전기를 보내요." % int(phase_info["demand"])
		notice_remaining = 2.3
	var axis := float(int(MINIGAME_INPUT.is_pressed(KEY_D) or MINIGAME_INPUT.is_pressed(KEY_RIGHT)) - int(MINIGAME_INPUT.is_pressed(KEY_A) or MINIGAME_INPUT.is_pressed(KEY_LEFT)))
	var previous_x := hero_x
	pace = move_toward(pace,axis * RUN_SPEED,delta*66.0)
	hero_x = clampf(hero_x + pace * delta, SOLAR_X, CITY_X)
	if is_equal_approx(hero_x,previous_x): pace = 0.0
	pickup_time = maxf(0.0,pickup_time-delta)
	if cargo != 0:
		motion.trail(&"wake",cargo_orb.position,0.34,0.23,cargo)
	else:
		motion.last_trail = Vector3.INF
	# A slow frame can cross the station without ending inside it.
	if interaction_cooldown <= 0.0 and minf(previous_x, hero_x) <= BATTERY_X + STATION_REACH and maxf(previous_x, hero_x) >= BATTERY_X - STATION_REACH:
		var destination := hero_x
		hero_x = BATTERY_X
		_try_station_action()
		hero_x = destination
	if is_instance_valid(hero):
		hero.present_arcade_step(hero_x - hero.position.x)
		hero.position.x = hero_x
	if interaction_cooldown <= 0.0:
		_try_station_action()
	_update_visuals()

func _try_station_action() -> void:
	var phase := phase_for_time(elapsed, game_seed)
	var needed := needs_delivery(phase, city_energy_remaining)
	if absf(hero_x - BATTERY_X) <= STATION_REACH and cargo == 2 and not needed:
		# Returning an existing unit is not another storage or delivery action.
		cargo = 0
		battery_units += 1
		interaction_cooldown = 0.23
		notice = "남은 전기를 배터리에 돌려놓았어요."
		notice_remaining = 1.2
	elif hero_x <= SOLAR_X + STATION_REACH and cargo == 0 and phase.sunny and battery_units < BATTERY_CAPACITY:
		cargo = 1
		pickup_time = 0.26
		motion.mark(&"collect", solar_light.position, hero.position, 0.26, 1)
		notice = "발전소의 남는 전기를 받았어요. 가운데 배터리로!"
		notice_remaining = 1.5
		interaction_cooldown = 0.23
	elif absf(hero_x - BATTERY_X) <= STATION_REACH and cargo == 1:
		cargo = 0
		battery_units += 1
		motion.mark(&"packet", cargo_orb.position, battery_cells[battery_units - 1].position, 0.34, 1)
		charging_remaining = 0.9
		notice = "배터리에 전기 1칸 저장 · 흐릴 때 꺼내요"
		notice_remaining = 1.5
		arcade_event.emit(STORE_POINTS, true, "남는 전기 1칸을 배터리에 저장. 흐릴 때 도시로 보내요.", false)
		_flash(Color("67f7b145"))
		interaction_cooldown = 0.23
	elif absf(hero_x - BATTERY_X) <= STATION_REACH and cargo == 0 and needed and battery_units > 0:
		cargo = 2
		pickup_time = 0.26
		motion.mark(&"collect", battery_cells[battery_units - 1].position, hero.position, 0.26, 2)
		battery_units -= 1
		notice = "배터리의 저장 전기를 꺼냈어요. 오른쪽 도시로!"
		notice_remaining = 1.5
		interaction_cooldown = 0.23
	elif hero_x >= CITY_X - STATION_REACH and cargo == 2:
		if not needed:
			notice = "다음 햇빛까지 충분해요. 전기를 가운데 배터리로 돌려놓아요." if not phase.sunny else "햇빛이 충분해요. 전기를 가운데 배터리로 돌려놓아요."
			notice_remaining = 1.5
			return
		cargo = 0
		city_energy_remaining = minf(3.0, city_energy_remaining + 1.0)
		city_flash_remaining = 0.45
		supply_remaining = 0.9
		motion.mark(&"packet", cargo_orb.position, city_windows[0].position, 0.33, 2)
		cargo_orb.hide()
		hero.rig.mood = 1.0
		motion.mark(&"windows", city_windows[0].position, city_windows[-1].position, 1.07)
		notice = "저장 전기를 도시로 공급 · 불빛이 유지돼요"
		notice_remaining = 1.5
		arcade_event.emit(SUPPLY_POINTS, true, "저장 전기로 도시의 불을 켰어요", true)
		_flash(Color("ffe77b45"))
		interaction_cooldown = 0.23

func _draw_relay_motion(ink: MotionLayer, kind: StringName, a: Vector2, b: Vector2, t: float, alpha: float, value: float) -> void:
	var hue := Color(Color("ffdc55") if value < 1.5 else Color("70ddff"), alpha)
	if kind == &"collect": b = ink.project(cargo_orb.global_position)
	if kind == &"wake":
		ink.stroke([a.lerp(b, t), b], Color(hue, alpha * 0.65), 3.6 - 2.0 * t)
	elif kind == &"shortage":
		for i in range(3):
			var tip := a.lerp(b, 0.20 + 0.4 * t) + Vector2((i - 1) * 9, abs(i-1) * -3)
			ink.stroke([tip - Vector2(3, 6), tip + Vector2(0, 2), tip + Vector2(3, -5)], Color(Color("ffc077"), alpha), 2)
	elif kind == &"windows":
		ink.plume(a.lerp(b,0.5),t,Color("ffe66b"),&"spark")
		for i in range(4):
			var wave := clampf((t - i * 0.12 - 0.29) / 0.41, 0.0, 1.0)
			if wave <= 0 or wave >= 1: continue
			var pos := a.lerp(b, float(i) / 3.0)
			var radius := Vector2.ONE * (4 + 10 * wave)
			ink.stroke([pos - Vector2(0, radius.y), pos + Vector2(radius.x, 0), pos + Vector2(0, radius.y), pos - Vector2(radius.x, 0), pos - Vector2(0, radius.y)], Color(Color("fff295"), sin(PI * wave) * alpha), 2)
	else:
		var progress := smoothstep(0, 0.82, t)
		var curve := PackedVector2Array()
		for i in range(6):
			var s := maxf(0, progress - (5-i) * 0.065)
			curve.append(a.lerp(b, s) + Vector2(24 if kind == &"packet" else -22,-6) * sin(s * PI))
		if progress >= 1.0: return
		ink.stroke(curve, hue, 2.7)
		var head := curve[-1]
		ink.badge(head, hue.darkened(0.56), 6)
		ink.stroke([head + Vector2(1,-4), head + Vector2(-2,0), head + Vector2(2,0), head + Vector2(-1,4)], hue, 1.6)

func _flash(color: Color) -> void:
	color.a = minf(color.a, VISUAL_STYLE.SUCCESS_FLASH_ALPHA)
	flash.color = color
	flash_remaining = 0.20

func _update_visuals() -> void:
	if not is_instance_valid(cargo_orb):
		return
	var phase_info := phase_for_time(elapsed, game_seed)
	var sunny := bool(phase_info["sunny"])
	var flow := get_flow_stage()
	var needed := needs_delivery(phase_info, city_energy_remaining)
	var active_step := 0 if flow == "collect" else (1 if flow in ["charge", "stored"] else (2 if flow in ["discharge", "supply", "hold"] else -1))
	var step_texts := ["① 햇빛 · 전기 받기", "② 충전 → 저장 %d칸" % battery_units, "③ 구름 · 도시 공급" if sunny else "③ 도시 저장 %.1f칸 · %.1f초" % [city_energy_remaining,get_city_supply_seconds()]]
	for index in range(flow_step_labels.size()):
		flow_step_labels[index].text = ("▶ " if index == active_step else "") + str(step_texts[index])
		flow_step_labels[index].add_theme_color_override("font_color", Color("fff0a8") if index == active_step else Color("bed9d7"))
	battery_state_label.text = "배터리\n충전 → 저장" if flow == "charge" else ("배터리\n저장 전기 꺼내기" if flow == "discharge" else "배터리\n저장 %d칸" % battery_units)
	city_label.text = "도시\n태양광 직접 공급" if sunny else "도시 저장 %.1f칸\n약 %.1f초 유지" % [city_energy_remaining, get_city_supply_seconds()]
	city_label.font_size = 34
	city_label.pixel_size = 0.007
	sun.visible = sunny
	cloud.visible = not sunny
	solar_light.visible = sunny and battery_units < BATTERY_CAPACITY
	for cell_index in range(battery_cells.size()):
		var filling := cell_index == battery_units-1 and charging_remaining > 0.0
		battery_cells[cell_index].scale.y = lerpf(0.15,1.0,smoothstep(0.0,0.48,0.9-charging_remaining)) if filling else 1.0
		battery_cells[cell_index].position.y = 1.02 + 0.17 * battery_cells[cell_index].scale.y
		battery_cells[cell_index].material_override = charged_material if cell_index < battery_units else empty_material
	battery_light.material_override = charged_material if battery_units > 0 else empty_material
	var city_lit := city_energy_remaining > 0.0 or sunny
	for pane in city_windows:
		pane.material_override = city_on_material if city_lit else city_off_material
	city_light.material_override = city_on_material if city_lit else city_off_material
	hero.rig.grip = 1.0 if cargo else 0.0
	hero.rig.lean = absf(pace)*0.012
	hero.rig.bend = 0.48*sin(PI*pickup_time/0.26)
	cargo_orb.visible = cargo != 0 and (pickup_time < 0.07 or motion.reduced)
	cloud.position.x = CITY_X if motion.reduced else CITY_X + sin(visual_time*0.74)*0.52
	if cargo != 0:
		cargo_orb.material_override = solar_material if cargo == 1 else stored_material
	for index in range(transfer_pulses.size()):
		var pulse := transfer_pulses[index]
		var show_charging := cargo == 1 or charging_remaining > 0.0
		var show_supply := (cargo == 2 and needed) or supply_remaining > 0.0
		pulse.visible = show_charging or show_supply
		if pulse.visible:
			var progress := fposmod(visual_time * 1.2 + float(index) / 4.0, 1.0)
			pulse.position = Vector3(lerpf(SOLAR_X if show_charging else BATTERY_X, BATTERY_X if show_charging else CITY_X, progress), 0.16, 2.08)
			pulse.material_override = solar_material if show_charging else stored_material
	phase_label.text = "햇빛 · 태양광 발전 충분" if sunny else "구름 · 태양광 발전 부족"
	phase_label.add_theme_color_override("font_color", Color("ffe386") if sunny else Color("b8ecff"))
	phase_timer_label.text = "%s까지 %.1f초" % ["구름" if sunny else "햇빛", float(phase_info["remaining"])]
	charge_label.text = "배터리  %d / %d칸" % [battery_units, BATTERY_CAPACITY]
	var destination := "저장 전기 → 도시" if needed else "저장 전기 → 배터리"
	cargo_label.text = "운반: %s" % ("남는 전기 → 배터리" if cargo == 1 else (destination if cargo == 2 else "없음"))
	if cargo == 2 and not needed:
		instruction_label.text = "가운데 배터리로 돌아가 전기를 돌려놓아요."
	elif not sunny and not needed and cargo == 0:
		instruction_label.text = "다음 햇빛까지 충분해요. 왼쪽에서 다음 충전을 준비해요."
	elif notice_remaining > 0.0:
		instruction_label.text = notice
	elif cargo == 1:
		instruction_label.text = MINIGAME_INPUT.hint("battery_relay", "A/D 이동 · 가운데 배터리에 남는 전기를 넣으세요")
	elif cargo == 2:
		instruction_label.text = MINIGAME_INPUT.hint("battery_relay", "A/D 이동 · 오른쪽 도시로 저장 전기를 보내세요")
	elif sunny:
		instruction_label.text = "배터리가 가득 찼어요. 구름이 올 때까지 기다리세요" if battery_units >= BATTERY_CAPACITY else MINIGAME_INPUT.hint("battery_relay", "A/D 이동 · 왼쪽 태양광에서 남는 전기를 가져오세요")
	else:
		instruction_label.text = "배터리가 비었어요. 다음 햇빛 때 전기를 저장하세요" if battery_units <= 0 else MINIGAME_INPUT.hint("battery_relay", "A/D 이동 · 가운데 배터리에서 전기를 꺼내세요")

func get_city_supply_seconds() -> float:
	var current_demand := float(phase_for_time(elapsed, game_seed)["demand"]) * 0.22
	return city_energy_remaining / maxf(0.001, current_demand)

func get_flow_stage() -> String:
	if cargo == 1:
		return "charge"
	if cargo == 2:
		return "discharge" if needs_delivery(phase_for_time(elapsed, game_seed), city_energy_remaining) else "hold"
	if charging_remaining > 0.0 or (is_sunny_at(elapsed, game_seed) and battery_units >= BATTERY_CAPACITY):
		return "stored"
	if not is_sunny_at(elapsed, game_seed):
		if supply_remaining > 0.0 or city_energy_remaining > 0.0:
			return "supply"
		return "discharge" if battery_units > 0 else "waiting"
	return "collect"

func _box(node_name: String, parent: Node3D, where: Vector3, dimensions: Vector3, color: Color, glowing: bool = false) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = where
	instance.material_override = _material(color, glowing)
	parent.add_child(instance)
	return instance

func _sphere(node_name: String, parent: Node3D, where: Vector3, radius: float, color: Color, glowing: bool = false) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 12
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = where
	instance.material_override = _material(color, glowing)
	parent.add_child(instance)
	return instance

func _label3d(content: String, where: Vector3, color: Color) -> Label3D:
	var label := Label3D.new()
	label.position = where
	label.text = content
	label.modulate = color
	label.font_size = 42
	label.pixel_size = 0.009
	label.outline_size = 8
	label.no_depth_test = true
	world.add_child(label)
	return label

func _material(color: Color, glowing: bool) -> StandardMaterial3D:
	return VISUAL_STYLE.material(color, glowing)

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
