extends SubViewportContainer
class_name SharedSchoolBus3D
const MINIGAME_INPUT = preload("res://scripts/minigames/MiniGameInput.gd")
const VISUAL_STYLE = preload("res://scripts/minigames/MiniGameVisualStyle.gd")
const VERGE_TREES := [preload("res://assets/models/village/broadleaf.glb"),preload("res://assets/models/village/broadleaf_lime.glb")]
const MotionLayer = preload("res://scripts/minigames/ArcadeMotionLayer.gd")
var motion := MotionLayer.new()
var brake_motion_active := false

## 버스의 가속·제동·짧은 후진을 직접 조작합니다. 정류장과 학교에 정확히
## 멈추고 움직이는 학생을 태우며 1인당 운행 에너지를 확인합니다.
signal arcade_event(points: int, success: bool, message: String, count_correct: bool)

const BUS_MODEL = preload("res://assets/models/school_bus/school_bus.glb")
const BUS_SHELTER = preload("res://assets/models/arcade/shelter.glb")
const SCHOOL_BUILDING = preload("res://assets/models/arcade/school.glb")
const STUDENT_A = preload("res://assets/models/school_pupils/eco_school_pupil.glb")
const STUDENT_B = preload("res://assets/models/school_pupils/eco_school_pupil_lilac.glb")
const BUS_CAPACITY := 45
const SEGMENT_LENGTH := 60.0
const STOP_OFFSETS := [12.0, 29.0, 46.0]
const WAITING_OFFSET_X := 2.7
const SCHOOL_OFFSET := 56.0
const SCHOOL_ENTRANCE_OFFSET := 3.5
const SCHOOL_ENTRY_Z := -1.18
const SCHOOL_ENTRY_YAW := deg_to_rad(-125.0)
const PICKUP_REACH := 1.15
const SCHOOL_REACH := 0.95
const STOP_SPEED_LIMIT := 0.35
const MAX_SPEED := 11.0
const REVERSE_SPEED := 6.0
const MAX_REVERSE_DISTANCE := 8.0
const ACCELERATION := 7.0
const REVERSE_ACCELERATION := 4.5
const BRAKE := 15.0
const COAST_DRAG := 1.3
const START_ENERGY := 3.0
const ENERGY_PER_DISTANCE := 0.15
const ROAD_SURFACE_Y := 0.02
const BUS_LANE_Z := 1.1
const DOOR_TRAVEL := 0.32
const PAVEMENT_Y := 0.255
const PUPIL_CLEARANCE := 0.352
# At the pupils' 0.42 scene scale these are the distances their feet cover
# per second at the imported walk and sprint clips' native playback speed.
const WALK_SPEED := 2.72 * 0.42 * 0.82 / 0.8
const SPRINT_SPEED := 2.72 * 0.42 / 0.6
const DROPOFF_SECONDS := 0.65
const EXIT_INTERVAL := 0.070
const BOARD_INTERVAL := 0.152
const MAX_VISIBLE_DROPOFF := 9

var viewport: SubViewport
var world: Node3D
var camera: Camera3D
var bus: Node3D
var chassis: Node3D
var spring_velocity := 0.0
var pitch := 0.0
var leaving := false
var steering_delay := 0.0
var bus_door_left: Node3D
var bus_door_right: Node3D
var door_closed_left_x: float
var door_closed_right_x: float
var door_threshold: Vector3
var wheels: Array[Node3D] = []
var wheel_radius: float
var parking_reference: Label3D
var bus_door_open := 0.0
var segments: Dictionary = {}
var dropped_students: Array[Dictionary] = []
var dropoff_pool: Array[Dictionary] = []
var boarding_students: Array[Dictionary] = []
var passenger_label: Label
var efficiency_label: Label
var route_label: Label
var action_label: Label
var next_stop_label: Label
var service_label: Label
var finish_animation_active := false
var flash: ColorRect
var rng := RandomNumberGenerator.new()
var bus_x := 0.0
var furthest_x := 0.0
var bus_speed := 0.0
var route_distance := 0.0
var passengers := 0
var delivered_total := 0
var trip_index := 0
var elapsed := 0.0
var space_was_down := false
var flash_remaining := 0.0
var running := false
var notice := "D/A 길게 가속 · S 정차 · 정류장에서 Space"
var notice_remaining := 3.0

func _init() -> void:
	add_child(motion)

func _ready() -> void:
	stretch = true
	custom_minimum_size = Vector2(0, 286)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_world()
	motion.attach(self, world, _draw_route_motion)
	_build_overlay()
	set_process(true)

func setup(_player_data: Dictionary, game_seed: int) -> void:
	motion.clear()
	brake_motion_active = false
	pitch = 0.0
	spring_velocity = 0.0
	leaving = false
	steering_delay = 0.0
	if not motion.reduced: viewport.get_node("ArcadeHorizon").get_child(0).breeze = 6.0
	rng.seed = game_seed
	bus_x = 0.0
	furthest_x = 0.0
	bus_speed = 0.0
	bus_door_open = 0.0
	_set_bus_door_position()
	route_distance = 0.0
	passengers = 0
	delivered_total = 0
	trip_index = 0
	elapsed = 0.0
	space_was_down = false
	flash_remaining = 0.0
	notice = MINIGAME_INPUT.hint("eco_commute", "D/A 길게 가속 · S 정차 · 정류장에서 Space")
	notice_remaining = 3.0
	for index in segments.keys():
		(segments[index] as Dictionary)["root"].queue_free()
	segments.clear()
	for record in dropped_students:
		_release_dropoff_student(record)
	dropped_students.clear()
	boarding_students.clear()
	_ensure_segments()
	_animate_students(0.0)
	_update_camera_and_bus()
	_update_visuals()
	running = true
	finish_animation_active = false

func tutorial_demo_step(demo_time: float) -> Dictionary:
	if delivered_total > 0:
		return {"keys": [], "hint": "같은 길을 %d명이 함께 타니 한 사람당 쓰는 에너지가 줄었어요." % delivered_total,
			"done": dropped_students.is_empty()}
	if demo_time < 1.4:
		return {"keys": [], "hint": "정류장에 학생들이 기다려요. 표시 안에 멈춘 뒤 문을 열어 봐요."}
	if not boarding_students.is_empty():
		return {"keys": [], "hint": "학생들이 문으로 걸어와요. 모두 탈 때까지 기다려요."}
	var going_to_school := passengers > 0
	var destination := SCHOOL_OFFSET if going_to_school else float(STOP_OFFSETS[0])
	var gap := destination - bus_x
	var reach := SCHOOL_REACH if going_to_school else PICKUP_REACH
	if absf(gap) <= reach and absf(bus_speed) <= STOP_SPEED_LIMIT:
		if going_to_school:
			return {"keys": [KEY_S], "hint": "학교 표시 안에 멈추면 학생들이 내려요."}
		return {"keys": [KEY_SPACE], "hint": "버스가 멈췄어요. 탑승 키로 기다리는 학생들을 태워요."}
	if gap <= bus_speed * bus_speed / (2.0 * BRAKE) + 0.4 or absf(gap) <= reach:
		return {"keys": [KEY_S], "hint": "%s 표시가 가까워졌어요. 브레이크를 눌러 멈춰요." % ("학교" if going_to_school else "정류장")}
	return {"keys": [KEY_D], "hint": "학생들을 태우고 학교까지 함께 달려요." if going_to_school else "오른쪽으로 출발해 첫 정류장까지 달려요."}

func set_running(value: bool) -> void:
	running = value
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if value or (finish_animation_active and has_pending_finish_animation()) else SubViewport.UPDATE_DISABLED

func has_pending_finish_animation() -> bool:
	return not boarding_students.is_empty() or not dropped_students.is_empty()

func get_finish_animation_seconds() -> float:
	var remaining := 0.0
	for entry in dropped_students:
		remaining = maxf(remaining, float(entry["delay"]) + DROPOFF_SECONDS - float(entry["age"]))
	for entry in boarding_students:
		remaining = maxf(remaining, maxf(float(entry.delay)-float(entry.age),0.0) + (1.0-float(entry.progress))*float(entry.duration))
	return maxf(0.0, remaining)

func begin_finish_animation() -> bool:
	running = false
	finish_animation_active = has_pending_finish_animation()
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if finish_animation_active else SubViewport.UPDATE_DISABLED
	return finish_animation_active

func advance_finish_animation(delta: float) -> void:
	# Cosmetic only: do not drive, collect passengers, award points or advance
	# elapsed/route/learning state after the competitive clock has stopped.
	if not finish_animation_active:
		return
	motion.advance(delta)
	_animate_boarding_students(delta)
	_animate_dropoff_students(delta)
	_animate_school_doors(delta)
	_animate_bus_door(delta)
	_update_camera_and_bus()
	_update_visuals()
	if not has_pending_finish_animation():
		finish_animation_active = false
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED

static func route_energy(distance: float) -> float:
	# 실제 kWh가 아닌 게임 수치: 운행 고정 비용 + 이동 거리 비용.
	return START_ENERGY + maxf(0.0, distance) * ENERGY_PER_DISTANCE

static func energy_per_person(passenger_count: int, distance: float) -> float:
	return route_energy(distance) / float(passenger_count) if passenger_count > 0 else 0.0

static func score_for_trip(passenger_count: int, distance: float) -> int:
	if passenger_count <= 0:
		return 0
	var per_person := energy_per_person(passenger_count, distance)
	# 45인 만차와 60초 반복 운행에서도 전체 점수 상한에 쉽게 닿지 않도록 조정합니다.
	return passenger_count * 12 + roundi(maxf(0.0, 3.0 - per_person) * 5.0 * float(passenger_count))

func _build_world() -> void:
	viewport = SubViewport.new()
	viewport.name = "SharedSchoolBusViewport"
	viewport.size = Vector2i(960, 286)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.handle_input_locally = false
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_2X
	add_child(viewport)
	world = Node3D.new()
	viewport.add_child(world)
	# View the curb and moving doors while keeping forward on screen-right.
	# Route logic and the model still share their authored local coordinates.
	world.scale.z = -1.0
	VISUAL_STYLE.add_environment(world)
	VISUAL_STYLE.add_key_light(world, Vector3(-50, -20, 0))
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 6.5
	camera.current = true
	viewport.add_child(camera)
	bus = Node3D.new()
	bus.name = "SchoolBus"
	world.add_child(bus)
	var model := BUS_MODEL.instantiate() as Node3D
	bus.add_child(model)
	VISUAL_STYLE.prepare_imported(model)
	chassis = model.find_child("BusBody",true,false)
	VISUAL_STYLE.shade(bus,Vector3(0,0.061,0),Vector2(5.12,1.86))
	bus_door_left = model.find_child("DoorRear", true, false) as Node3D
	bus_door_right = model.find_child("DoorFront", true, false) as Node3D
	door_closed_left_x = bus_door_left.position.x
	door_closed_right_x = bus_door_right.position.x
	var threshold := model.find_child("DoorThreshold", true, false) as Node3D
	door_threshold = bus.to_local(threshold.global_position)
	for wheel_name in ["WheelFrontLeft", "WheelFrontRight", "WheelRearLeft", "WheelRearRight"]:
		wheels.append(model.find_child(wheel_name, true, false) as Node3D)
	wheel_radius = bus.to_local(wheels[0].global_position).y
	parking_reference = _label3d(bus, "▼", Vector3(0, 0.18, -0.95), Color("fff2b0"))
	parking_reference.name = "BusCentreReference"
	parking_reference.font_size = 52
	parking_reference.pixel_size = 0.009
	parking_reference.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_build_dropoff_pool()
	_update_camera_and_bus()

func _build_dropoff_pool() -> void:
	# Nine prewarmed pupils are reused for all 45 exits. The remaining pupils
	# wait inside the bus; no 45-model crowd or repeated material setup occurs.
	for index in range(MAX_VISIBLE_DROPOFF):
		var scene: PackedScene = STUDENT_A if index % 2 == 0 else STUDENT_B
		var student := scene.instantiate() as Node3D
		student.name = "SchoolEntryPupil%d" % index
		student.scale = Vector3.ONE * 0.42
		student.visible = false
		world.add_child(student)
		VISUAL_STYLE.prepare_imported(student)
		var animator := student.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if animator:
			animator.stop()
		dropoff_pool.append({"node": student, "animator": animator, "in_use": false})

func _acquire_dropoff_student(record: Dictionary) -> bool:
	for index in range(dropoff_pool.size()):
		var slot: Dictionary = dropoff_pool[index]
		if bool(slot["in_use"]):
			continue
		slot["in_use"] = true
		record["pool_index"] = index
		record["node"] = slot["node"]
		(slot["node"] as Node3D).visible = true
		record["animator"] = slot["animator"]
		return true
	return false

func _release_dropoff_student(record: Dictionary) -> void:
	var index := int(record.get("pool_index", -1))
	if index >= 0 and index < dropoff_pool.size():
		var slot: Dictionary = dropoff_pool[index]
		(slot["node"] as Node3D).visible = false
		if slot["animator"] != null:
			(slot["animator"] as AnimationPlayer).stop()
		slot["in_use"] = false
	record["node"] = null
	record["pool_index"] = -1

func _door_position() -> Vector3:
	return Vector3(bus_x, ROAD_SURFACE_Y, BUS_LANE_Z) + door_threshold

func _set_bus_door_position() -> void:
	var travel := DOOR_TRAVEL * smoothstep(0.0, 1.0, bus_door_open)
	bus_door_left.position.x = door_closed_left_x - travel
	bus_door_right.position.x = door_closed_right_x + travel

func _is_at_service_point() -> bool:
	for segment in segments.values():
		var route := segment as Dictionary
		if absf(bus_x - float(route["school_x"])) <= SCHOOL_REACH:
			return true
		for stop in (route["stops"] as Array):
			if absf(bus_x - float(stop["x"])) <= PICKUP_REACH:
				return true
	return false

func _animate_bus_door(delta: float) -> void:
	var should_open := not boarding_students.is_empty() or not dropped_students.is_empty() or (not leaving and absf(bus_speed) <= STOP_SPEED_LIMIT and _is_at_service_point())
	bus_door_open = move_toward(bus_door_open, 1.0 if should_open else 0.0, delta * (4.8 if should_open else 5.8))
	_set_bus_door_position()

func _ensure_segments() -> void:
	var current_index := int(floorf(bus_x / SEGMENT_LENGTH))
	for index in range(maxi(0, current_index - 1), current_index + 2):
		if not segments.has(index):
			segments[index] = _build_segment(index)
	for index in segments.keys():
		if int(index) < current_index - 1:
			(segments[index] as Dictionary)["root"].queue_free()
			segments.erase(index)

func _build_segment(index: int) -> Dictionary:
	var start_x := float(index) * SEGMENT_LENGTH
	var group := Node3D.new()
	group.name = "RouteSegment%d" % index
	world.add_child(group)
	# The distant verge is part of the road segment, so it follows the road
	# during reversals and is recycled with its stops. No traffic or RNG.
	var edge := -20.0 if index == 0 else 0.0
	var span := SEGMENT_LENGTH - edge
	var center := start_x + edge + span*0.5
	_box(group, Vector3(center,-0.48,2.0),Vector3(span,0.42,28.0),Color("6baf80"))
	_box(group, Vector3(center,0.10,2.63),Vector3(span,0.30,0.18),Color("b2d1c9"))
	for i in range(-4 if index == 0 else 0,12):
		var x := start_x + 5.0*i + 1.0
		var tree := VISUAL_STYLE.place_prop(group,VERGE_TREES[absi(i)%2],Vector3(x,-0.27,4.4),Vector3.ONE*(0.73+0.09*(i%3)))
		tree.rotation_degrees.y = float(i*53)
		VISUAL_STYLE.shade(tree,Vector3(0.3,0.025,0.0),Vector2(2.8,1.55))
		_box(group,Vector3(x+1.3,-0.23,3.5),Vector3(0.7,0.03,0.11),Color("aacb77"))
		_box(group,Vector3(x+1.8,-0.23,3.9),Vector3(0.42,0.03,0.11),Color("aacb77"))
	_box(group, Vector3(start_x + SEGMENT_LENGTH * 0.5, -0.22, -1.1), Vector3(SEGMENT_LENGTH, 0.34, 6.0), VISUAL_STYLE.FIELD)
	_box(group, Vector3(start_x + SEGMENT_LENGTH * 0.5, -0.03, 1.1), Vector3(SEGMENT_LENGTH, 0.10, 2.45), VISUAL_STYLE.ROAD)
	# The waiting/running pupils share a continuous raised pavement. It also
	# provides visible grounding for pupils outside the small stop platform.
	_box(group, Vector3(start_x + SEGMENT_LENGTH * 0.5, 0.125, -1.0), Vector3(SEGMENT_LENGTH, 0.25, 1.9), VISUAL_STYLE.CREAM)
	if index == 0:
		# 시작 위치 뒤쪽도 같은 길로 채워 첫 화면에서 도로가 끊겨 보이지 않게 합니다.
		_box(group, Vector3(-10.0, -0.22, -1.1), Vector3(20.0, 0.34, 6.0), VISUAL_STYLE.FIELD)
		_box(group, Vector3(-10.0, -0.03, 1.1), Vector3(20.0, 0.10, 2.45), VISUAL_STYLE.ROAD)
		for back_mark in range(17):
			_box(group, Vector3(-19.4 + float(back_mark) * 1.2, 0.03, 1.1), Vector3(0.52, 0.03, 0.08), Color("e9e9d1"), true)
	for mark in range(50):
		_box(group, Vector3(start_x + 0.6 + float(mark) * 1.2, 0.03, 1.1), Vector3(0.52, 0.03, 0.08), Color("e9e9d1"), true)
	var stops: Array[Dictionary] = []
	for stop_index in range(STOP_OFFSETS.size()):
		var stop_x: float = start_x + float(STOP_OFFSETS[stop_index])
		var count: int = rng.randi_range(15, 19) if index > 0 else int([17, 18, 16][stop_index])
		var late_count: int = rng.randi_range(5, mini(11, count - 5)) if index > 0 else int([7, 10, 8][stop_index])
		var stop_root := Node3D.new()
		group.add_child(stop_root)
		var shelter_x := stop_x + WAITING_OFFSET_X + 0.7
		_box(stop_root, Vector3(shelter_x, 0.13, -1.0), Vector3(3.2, 0.25, 1.7), Color("e2e3b0"))
		var shelter := VISUAL_STYLE.place_prop(stop_root,BUS_SHELTER,Vector3(shelter_x+1.7,0.0,3.5),Vector3(2.58,1.92,0.90))
		shelter.rotation.y = PI
		VISUAL_STYLE.shade(stop_root,Vector3(shelter_x+1.7,0.015,3.5),Vector2(3.05,1.72))
		var stop_marker := _box(group, Vector3(stop_x, 0.055, 1.1), Vector3(PICKUP_REACH * 2.0, 0.07, 2.45), Color("e5d98c"), true)
		_build_parking_outline(group, stop_x, PICKUP_REACH)
		var student_nodes: Array[Node3D] = []
		var student_states: Array[Dictionary] = []
		for student_index in range(count):
			var column := student_index % 7
			var row := student_index / 7
			var base_x := stop_x + WAITING_OFFSET_X + (float(column) - 3.0) * 0.48
			var base_z := -0.10 - float(row) * 0.53 - float(column % 2) * 0.12
			var is_late: bool = student_index >= count - late_count
			var late_order: int = student_index - (count - late_count) if is_late else -1
			student_states.append({"node": null, "animator": null, "base_x": base_x, "base_z": base_z, "late": is_late, "late_order": late_order, "approaching": false, "arrived": not is_late, "boarded": false, "phase": rng.randf_range(0.0, TAU), "run_speed": 1.4 + float(late_order % 4) * 0.30 if is_late else 0.0, "variant": (stop_index + student_index) % 2})
		var ready_count: int = count - late_count
		var label := _label3d(group, "정류장", Vector3(shelter_x, 2.72, -1.4), Color("ffc288"))
		stops.append({"x": stop_x, "waiting": ready_count, "students": student_nodes, "states": student_states, "label": label, "marker": stop_marker, "root": stop_root, "active": false, "retired": false})
	var school_x := start_x + SCHOOL_OFFSET
	var entrance_x := school_x + SCHOOL_ENTRANCE_OFFSET
	var school := Node3D.new()
	school.position = Vector3(entrance_x, 0.0, SCHOOL_ENTRY_Z)
	school.rotation.y = SCHOOL_ENTRY_YAW
	group.add_child(school)
	VISUAL_STYLE.place_prop(school, SCHOOL_BUILDING, Vector3(0, 0, -1.08), Vector3(4.48, 3.20, 2.10))
	var school_door_left := _school_door(school, -1.0)
	var school_door_right := _school_door(school, 1.0)
	# A wide marked walkway connects the stopped bus door with all three entry
	# lanes. Pupils fan out on it instead of overlapping on one diagonal line.
	_box(group, Vector3(school_x + 2.3, 0.265, -0.68), Vector3(3.6, 0.025, 1.08), Color("e7ddb7"))
	for stripe in range(5):
		_box(group, Vector3(school_x + 2.3, 0.105, 1.83 - float(stripe) * 0.39), Vector3(2.8, 0.025, 0.18), Color("f2edcf"))
	_label3d(group, "학교 · 노란 구역에 정차", Vector3(entrance_x, 2.95, -0.8), Color("fff2c6"))
	_box(group, Vector3(school_x, 0.055, 1.1), Vector3(SCHOOL_REACH * 2.0, 0.07, 2.45), Color("e5d98c"), true)
	_build_parking_outline(group, school_x, SCHOOL_REACH)
	return {"root": group, "stops": stops, "school_x": school_x, "entrance_x": entrance_x, "school_served": false, "school_missed_notice": false, "school_door_left": school_door_left, "school_door_right": school_door_right, "school_door_open": 0.0}

func _school_door(school: Node3D, side: float) -> MeshInstance3D:
	var door := _box(school, Vector3(side * 0.38, 0.80, 0.015), Vector3(0.73, 1.46, 0.055), Color("cb963d"))
	_box(door, Vector3(0, 0.15, 0.032), Vector3(0.61, 0.95, 0.02), Color("477580"))
	_box(door, Vector3(0, -0.54, 0.033), Vector3(0.61, 0.23, 0.02), Color("77918b"))
	_box(door, Vector3(-side * 0.265, -0.05, 0.064), Vector3(0.025, 0.25, 0.06), Color("fff2c0"))
	return door

func _build_parking_outline(parent: Node3D, target_x: float, reach: float) -> void:
	for side in [-1.0, 1.0]:
		var edge := _box(parent, Vector3(target_x + side * reach, 0.105, 1.1), Vector3(0.065, 0.025, 2.45), Color("fff5bc"), true)
		edge.name = "ParkingToleranceEdge"
	var center := _box(parent, Vector3(target_x, 0.107, 1.1), Vector3(0.055, 0.025, 2.45), Color("466c72"))
	center.name = "ParkingTargetCentre"

func _build_overlay() -> void:
	var readout_back := ColorRect.new()
	readout_back.anchor_right = 1.0
	readout_back.offset_bottom = 78
	readout_back.color = Color("122d39eb")
	readout_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(readout_back)
	var action_back := ColorRect.new()
	action_back.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	action_back.offset_top = -35
	action_back.color = Color("122d39ec")
	action_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(action_back)
	passenger_label = _overlay_label(Vector2(24, 8), Vector2(300, 39), "승객 0 / 45명", Color("fff2b8"), 22)
	efficiency_label = _overlay_label(Vector2(305, 8), Vector2(655, 39), "1인당 에너지 --", Color("d7ffed"), 20)
	route_label = _overlay_label(Vector2(668, 8), Vector2(935, 39), "속도 0 · 에너지 3.0", Color("fff0b7"), 17)
	action_label = _overlay_label(Vector2(85, 255), Vector2(875, 282), MINIGAME_INPUT.hint("eco_commute", "D/A 길게 가속 · S 정차 · 정류장에서 Space"), Color("fff4bd"), 17)
	action_label.anchor_top = 1.0
	action_label.anchor_bottom = 1.0
	action_label.offset_top = -34.0
	action_label.offset_bottom = -7.0
	next_stop_label = _overlay_label(Vector2(24, 44), Vector2(690, 76), "", Color("fff2b8"), 19)
	next_stop_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	service_label = _overlay_label(Vector2(710, 44), Vector2(935, 76), "", Color("a8ffe0"), 18)
	flash = ColorRect.new()
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.color = Color.TRANSPARENT
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(flash)

func _process(delta: float) -> void:
	if not finish_animation_active: motion.advance(delta)
	flash_remaining = maxf(0.0, flash_remaining - delta)
	if flash_remaining <= 0.0:
		flash.color = Color.TRANSPARENT
	_animate_dropoff_students(delta)
	_animate_boarding_students(delta)
	_animate_school_doors(delta)
	if not running:
		return
	elapsed += delta
	notice_remaining = maxf(0.0, notice_remaining - delta)
	var previous_speed := bus_speed
	leaving = (MINIGAME_INPUT.is_pressed(KEY_D) or MINIGAME_INPUT.is_pressed(KEY_RIGHT) or MINIGAME_INPUT.is_pressed(KEY_A) or MINIGAME_INPUT.is_pressed(KEY_LEFT)) and not (MINIGAME_INPUT.is_pressed(KEY_S) or MINIGAME_INPUT.is_pressed(KEY_DOWN))
	_step_vehicle(delta, MINIGAME_INPUT.is_pressed(KEY_D) or MINIGAME_INPUT.is_pressed(KEY_RIGHT), MINIGAME_INPUT.is_pressed(KEY_S) or MINIGAME_INPUT.is_pressed(KEY_DOWN), MINIGAME_INPUT.is_pressed(KEY_A) or MINIGAME_INPUT.is_pressed(KEY_LEFT))
	var acceleration := clampf((bus_speed-previous_speed)/maxf(delta,0.001),-BRAKE,BRAKE)
	var target := 0.0 if motion.reduced else acceleration*0.00175
	spring_velocity += ((target-pitch)*176.0 - 16.0*spring_velocity)*delta
	pitch += spring_velocity*delta
	steering_delay = lerpf(steering_delay,bus_speed*0.044,1.0-exp(-delta*4.3))
	_ensure_segments()
	_animate_students(delta)
	_animate_bus_door(delta)
	_update_camera_and_bus()
	var space_down := MINIGAME_INPUT.is_pressed(KEY_SPACE)
	if space_down and not space_was_down:
		_attempt_pickup()
	space_was_down = space_down
	_check_school_stop()
	_update_visuals()

func _step_vehicle(delta: float, accelerate: bool, brake: bool, reverse: bool) -> void:
	if brake and not brake_motion_active and absf(bus_speed) > 2.5:
		var contact := Vector3(bus_x + signf(bus_speed) * 1.12, ROAD_SURFACE_Y + 0.05, BUS_LANE_Z - 0.62)
		motion.mark(&"brake", contact, contact + Vector3(signf(bus_speed) * 0.44, 0, 0), 0.59)
	brake_motion_active = brake
	# Keep the doorway beside students until everybody has cleared it.
	if not boarding_students.is_empty() or not dropped_students.is_empty():
		bus_speed = 0.0
		return
	if (accelerate or reverse) and not brake and bus_door_open > 0 and absf(bus_speed) <= STOP_SPEED_LIMIT:
		bus_speed = 0.0
		return
	if brake:
		bus_speed = move_toward(bus_speed, 0.0, BRAKE * delta)
	elif reverse:
		bus_speed = move_toward(bus_speed, -REVERSE_SPEED, BRAKE * delta if bus_speed > 0.0 else REVERSE_ACCELERATION * delta)
	elif accelerate:
		bus_speed = move_toward(bus_speed, MAX_SPEED, ACCELERATION * delta)
	else:
		bus_speed = move_toward(bus_speed, 0.0, COAST_DRAG * delta)
	var previous_x := bus_x
	bus_x = maxf(maxf(0.0, furthest_x - MAX_REVERSE_DISTANCE), bus_x + bus_speed * delta)
	furthest_x = maxf(furthest_x, bus_x)
	if bus_x <= maxf(0.0, furthest_x - MAX_REVERSE_DISTANCE) and bus_speed < 0.0:
		bus_speed = 0.0
	route_distance += absf(bus_x - previous_x)
	if absf(bus_speed) > 2.5:
		motion.trail(&"roll", Vector3(bus_x - signf(bus_speed) * 1.15, ROAD_SURFACE_Y + 0.05, BUS_LANE_Z - 0.62), 0.68, 0.36)
	else:
		motion.last_trail = Vector3.INF

func _activate_stop(stop: Dictionary) -> void:
	if bool(stop["active"]) or bool(stop["retired"]):
		return
	stop["active"] = true
	var stop_x := float(stop["x"])
	# Keep the seeded arrival simulation separate from the approach lane.
	# Sorted starting slots and ordered arrival times prevent overtaking.
	var runners := []
	for state in stop.states:
		if not state.late: continue
		var origin: float = stop_x + WAITING_OFFSET_X + 3.4 + (int(state.late_order)%6)*0.85
		state.finish_x = state.base_x
		state.eta = maxf(0.0,origin-state.finish_x)/state.run_speed
		runners.append(state)
	runners.sort_custom(func(a,b): return a.eta < b.eta)
	for i in runners.size():
		runners[i].base_x = stop_x + 0.80 + i*0.52
		runners[i].base_z = -1.35
		runners[i].lane_start = runners[i].base_x + 2.10*runners[i].eta
	for state in (stop["states"] as Array):
		var student_scene: PackedScene = STUDENT_A if int(state["variant"]) == 0 else STUDENT_B
		var student := student_scene.instantiate() as Node3D
		student.name = "WaitingStudent"
		var start_x := stop_x + WAITING_OFFSET_X + 3.4 + float(int(state["late_order"]) % 6) * 0.85 if bool(state["late"]) else float(state["base_x"])
		state["approach_x"] = start_x
		state["approach_start_x"] = start_x
		state["approach_z"] = float(state.base_z)
		student.position = Vector3(state.lane_start if state.late else start_x,0.255,state.base_z)
		student.scale = Vector3.ONE * 0.42
		var waiting_yaw := atan2(stop_x + door_threshold.x - float(state["base_x"]), BUS_LANE_Z + door_threshold.z - float(state["base_z"]))
		state["waiting_yaw"] = waiting_yaw
		student.rotation.y = -PI * 0.5 if bool(state["late"]) else waiting_yaw
		(stop["root"] as Node3D).add_child(student)
		VISUAL_STYLE.prepare_imported(student)
		(stop["students"] as Array).append(student)
		var animator := student.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if animator:
			_play_student_animation(animator, "idle", float(state["phase"]), 0.92 + float(state["variant"]) * 0.12)
		state["node"] = student
		state["animator"] = animator

func _retire_stop(stop: Dictionary) -> void:
	for state in (stop["states"] as Array):
		if is_instance_valid(state["node"]):
			(state["node"] as Node3D).queue_free()
		state["node"] = null
		state["animator"] = null
	(stop["students"] as Array).clear()
	stop["active"] = false
	stop["retired"] = true

func _animate_students(delta: float) -> void:
	for segment in segments.values():
		for stop in (segment as Dictionary)["stops"]:
			var stop_x := float(stop["x"])
			if not bool(stop["active"]) and absf(bus_x - stop_x) <= 18.0:
				_activate_stop(stop)
			if not bool(stop["active"]):
				continue
			if bus_x > stop_x + 10.0:
				_retire_stop(stop)
				continue
			var ready_count := 0
			var running_count := 0
			for state in (stop["states"] as Array):
				if bool(state["boarded"]):
					continue
				var student := state["node"] as Node3D
				var animator := state["animator"] as AnimationPlayer
				if bool(state["late"]) and not bool(state["arrived"]):
					running_count += 1
					if bus_x >= stop_x - 9.0:
						state["approaching"] = true
					if bool(state["approaching"]):
						# The original x-speed and arrival threshold remain authoritative;
						# lane weaving and gait offsets affect only the visible model.
						state.approach_x = move_toward(float(state.approach_x),float(state.finish_x),float(state.run_speed)*delta)
						var previous := student.position
						var remaining := absf(float(state.approach_x)-float(state.finish_x))
						var span := maxf(0.01,absf(float(state.approach_start_x)-float(state.finish_x)))
						var arrival := 1.0 - remaining / span
						student.position.x = lerpf(state.lane_start,state.base_x,arrival)
						_face_student(student,student.position-previous)
						_play_gait(state,absf(student.position.x-previous.x)/maxf(0.0001,delta))
						if remaining < 0.05:
							state["arrived"] = true
							running_count -= 1
					elif animator:
						_play_student_animation(animator, "idle", float(state["phase"]), 0.92)
				if bool(state["arrived"]):
					ready_count += 1
					student.position.x = float(state["base_x"])
					student.position.z = float(state["base_z"])
					if animator:
						_play_student_animation(animator, "idle", float(state["phase"]), 0.92 + float(state["variant"]) * 0.12)
					student.rotation.y = lerp_angle(student.rotation.y, float(state["waiting_yaw"]), 1.0 - exp(-8.0 * delta))
			stop["waiting"] = ready_count
			(stop["label"] as Label3D).text = MINIGAME_INPUT.hint("eco_commute", "정류장 · Space") if absf(bus_x - stop_x) <= PICKUP_REACH and absf(bus_speed) <= STOP_SPEED_LIMIT else "정류장"
			(stop["label"] as Label3D).modulate = Color("ffc288") if running_count > 0 else Color("fff3c4")

func _attempt_pickup() -> void:
	if not running:
		return
	var closest: Dictionary = {}
	var closest_gap := PICKUP_REACH
	for segment in segments.values():
		for stop in (segment as Dictionary)["stops"]:
			var gap := absf(bus_x - float(stop["x"]))
			if gap <= closest_gap:
				closest = stop
				closest_gap = gap
	if closest.is_empty():
		_notice(MINIGAME_INPUT.hint("eco_commute", "정류장 표시 안에 정확히 멈춰 Space를 누르세요."))
		return
	if absf(bus_speed) > STOP_SPEED_LIMIT:
		_notice(MINIGAME_INPUT.hint("eco_commute", "학생을 태우려면 먼저 S로 버스를 멈추세요!"))
		return
	if passengers >= BUS_CAPACITY:
		_notice("버스가 가득 찼어요! 앞으로 가면 학교에 도착해요.")
		return
	var boarding := 0
	var line: Array = closest.states.duplicate()
	var door := _door_position()
	line.sort_custom(func(a,b): return a.node.position.distance_squared_to(door)<b.node.position.distance_squared_to(door))
	var next_entry := 0.575
	for entry in boarding_students:
		next_entry = maxf(next_entry,entry.delay + entry.duration - entry.age + BOARD_INTERVAL)
	for state in line:
		if bool(state["arrived"]) and not bool(state["boarded"]) and passengers + boarding < BUS_CAPACITY:
			state["boarded"] = true
			var student := state["node"] as Node3D
			var distance := student.position.distance_to(door)
			var arrival := next_entry + boarding * BOARD_INTERVAL
			var duration := minf(arrival,clampf(distance / 2.75 + 0.18,0.42,1.58))
			boarding_students.append({"node":student,"animator":state.animator,"phase":state.phase,"age":0.0,"delay":arrival-duration,"duration":duration,"progress":0.0,"start":student.position,"target":door})
			boarding += 1
	if boarding <= 0:
		_notice("학생이 아직 정류장으로 뛰어오고 있어요. 잠시 기다리세요!")
		return
	# Reserve capacity at input. Only pupils who crossed the threshold appear as seated.
	passengers += boarding
	motion.mark(&"board", boarding_students[-1]["start"], _door_position(), 0.93, mini(boarding, 5))
	closest["waiting"] = maxi(0, int(closest["waiting"]) - boarding)
	var late_remaining := 0
	for state in (closest["states"] as Array):
		if not bool(state["arrived"]) and not bool(state["boarded"]):
			late_remaining += 1
	if late_remaining > 0 and passengers < BUS_CAPACITY:
		_notice(MINIGAME_INPUT.hint("eco_commute", "%d명 승차 중 · %d명 뛰어오는 중! 기다려 Space 또는 출발") % [boarding, late_remaining])
	else:
		_notice("학생 %d명 승차 중! 함께 탈수록 1인당 에너지가 줄어요." % boarding)
	arcade_event.emit(0, true, "학생 %d명 승차 중 · 문이 닫히면 출발해요" % boarding, false)
	flash.color = Color(Color("8de9b2"), VISUAL_STYLE.SUCCESS_FLASH_ALPHA)
	flash_remaining = 0.20
	_update_visuals()

func _check_school_stop() -> void:
	for segment in segments.values():
		var record := segment as Dictionary
		var school_x := float(record["school_x"])
		if not bool(record["school_served"]) and absf(bus_x - school_x) <= SCHOOL_REACH and absf(bus_speed) <= STOP_SPEED_LIMIT:
			record["school_served"] = true
			_unload_at_school(school_x)
		elif not bool(record["school_served"]) and not bool(record["school_missed_notice"]) and bus_x > school_x + SCHOOL_REACH:
			record["school_missed_notice"] = true
			_notice(MINIGAME_INPUT.hint("eco_commute", "학교를 지나쳤어요! S로 멈추고 A로 조금 후진하세요."))

var last_trip_per_person := 0.0
var last_trip_solo_energy := 0.0

func _unload_at_school(school_x: float) -> void:
	if passengers > 0:
		var per_person := energy_per_person(passengers, route_distance)
		last_trip_per_person = per_person
		last_trip_solo_energy = energy_per_person(1, route_distance)
		var earned := score_for_trip(passengers, route_distance)
		_spawn_dropoff_students(school_x, passengers)
		motion.mark(&"arrive", _door_position(), Vector3(school_x + SCHOOL_ENTRANCE_OFFSET, PAVEMENT_Y, SCHOOL_ENTRY_Z), 1.35, mini(passengers, 5))
		delivered_total += passengers
		arcade_event.emit(earned, true, "학생 %d명 도착 · 같은 길을 혼자 타면 %.1f, 함께 타면 1인당 %.1f" % [passengers, last_trip_solo_energy, per_person], passengers >= 2)
		_notice("학교 도착! 함께 탄 %d명의 1인당 에너지 %.1f" % [passengers, per_person])
		flash.color = Color(Color("ffe77e"), VISUAL_STYLE.SUCCESS_FLASH_ALPHA)
		flash_remaining = 0.25
	else:
		_notice("빈 버스로 학교에 왔어요. 다음 정류장에서 학생을 태워 보세요!")
	passengers = 0
	route_distance = 0.0
	trip_index += 1

func _draw_route_motion(ink: MotionLayer, kind: StringName, a: Vector2, b: Vector2, t: float, alpha: float, amount: float) -> void:
	if kind == &"roll":
		ink.stroke([a.lerp(b, t * 0.64), b], Color(Color("dff8f0"), alpha * 0.72), 2)
		return
	if kind == &"brake":
		var forward := (b - a).normalized()
		var normal := forward.orthogonal()
		for i in range(2):
			var point := a.lerp(b, t) + forward * i * (3.5 + 5 * (1-t))
			ink.stroke([point - normal * 3 - forward * 2, point, point + normal * 3 - forward * 2], Color(Color("ffd171"), alpha), 2.2)
		return
	var hue := Color(Color("ffda79") if kind == &"arrive" else Color("84f2c2"), alpha)
	var direction := (b - a).normalized()
	var across := direction.orthogonal()
	# Pairs of steps appear in walking order along the students' actual path.
	var count := clampi(roundi(amount) + 2, 3, 7)
	for i in range(count):
		var u := (float(i) + 0.5) / count
		var strength := smoothstep(u - 0.13, u + 0.09, t * 1.4)
		if strength < 0.03: continue
		var foot := a.lerp(b, u) + across * (2.4 if i % 2 else -2.4)
		var tint := Color(hue, hue.a * strength)
		ink.stroke([foot - direction * 1.5, foot + direction * 1.3], tint, 2.8)
		ink.draw_circle(foot + direction * 3.9, 1.2, tint, true, -1, true)
	if kind == &"arrive" and t > 0.34:
		ink.plume(b,(t-0.34)/0.66,Color("ffe273"),&"confetti")
		var peak := b + Vector2.UP * 6
		for i in range(5):
			var ray := Vector2.UP.rotated((i - 2) * 0.48)
			ink.stroke([peak + ray * (5 + t * 5), peak + ray * (10 + t * 7)], hue, 2.3)

func _spawn_dropoff_students(school_x: float, count: int) -> void:
	# A staggered single-file threshold fans into three paths to school.
	for student_index in range(count):
		var lane := student_index % 3 - 1
		var start := _door_position() + Vector3(float(lane) * 0.08, 0.0, 0.0)
		var delay := 0.215 + student_index * EXIT_INTERVAL
		dropped_students.append({"node": null, "age": 0.0, "delay": delay, "start": start, "lane": lane, "school_x": school_x, "entrance_x": school_x + SCHOOL_ENTRANCE_OFFSET, "phase": fposmod(float(student_index) * 2.39996, TAU)})

static func dropoff_path_position(record: Dictionary, progress: float) -> Vector3:
	var lane := float(record.get("lane", 0))
	var start: Vector3 = record["start"]
	var entrance := Vector3(float(record["entrance_x"]), PAVEMENT_Y, SCHOOL_ENTRY_Z)
	var facade := Basis(Vector3.UP, SCHOOL_ENTRY_YAW)
	var first_step := Vector3(start.x + lane * 0.43, PAVEMENT_Y, start.z - 1.16)
	var entry_lane := entrance + facade.x * lane * 1.05 + facade.z * 0.78
	var finish := entrance + facade.x * lane * 0.48 - facade.z * 0.20
	var t := clampf(progress, 0.0, 1.0)
	return start.bezier_interpolate(first_step, entry_lane, finish, t)

func _play_student_animation(animator: AnimationPlayer, animation: String, phase: float, pace: float) -> void:
	if not is_instance_valid(animator) or not animator.has_animation(animation):
		return
	animator.speed_scale = pace
	if animator.current_animation == animation and animator.is_playing():
		return
	# These three cyclic clips are shipped as one-shots in both source GLBs.
	var clip := animator.get_animation(animation)
	clip.loop_mode = Animation.LOOP_LINEAR
	animator.play(animation, 0.12)
	animator.seek(fposmod(phase / TAU, 1.0) * clip.length, true)

func _face_student(student: Node3D, direction: Vector3) -> void:
	if direction.length_squared() > 0.00000001:
		# Both pupil rigs face local +Z.
		student.rotation.y = atan2(direction.x, direction.z)

static func boarding_path_position(start: Vector3, target: Vector3, progress: float) -> Vector3:
	# Aim for the threshold along a shallow curve with nonzero final speed.
	var pos := start.lerp(target,progress)
	pos.z -= 0.28 * sin(PI*progress)
	pos.y = lerpf(start.y,target.y,smoothstep(0.75,1.0,progress))
	return pos

func _animate_boarding_students(delta: float) -> void:
	# Process the head of the queue first. Blocked pupils wait, preserving
	# progress instead of snapping to a clock position when space opens.
	var ahead: Array[Vector3] = []
	var remaining: Array[Dictionary] = []
	for record in boarding_students:
		if not is_instance_valid(record.node): continue
		var student: Node3D = record.node
		record.age += delta
		var prev := student.position
		var distance := maxf(0.01,prev.distance_to(record.target))
		var speed := lerpf(2.65,3.9,smoothstep(0.45,3.6,distance))
		var desired := clampf((record.age-record.delay)/record.duration,0.0,1.0)
		var step := minf(1.0,delta*speed/maxf(0.36,record.start.distance_to(record.target)))
		var next := minf(desired,float(record.progress)+step)
		var point := boarding_path_position(record.start,record.target,next)
		for other in ahead:
			if point.distance_to(other) >= PUPIL_CLEARANCE: continue
			var lo: float = record.progress
			var hi := next
			for j in 6:
				var mid := (lo+hi)*0.5
				if boarding_path_position(record.start,record.target,mid).distance_to(other) >= PUPIL_CLEARANCE:
					lo = mid
				else: hi = mid
			next = lo
			point = boarding_path_position(record.start,record.target,next)
		record.progress = next
		student.position = point
		var actual := point-prev
		if actual.length() > 0.0001:
			_face_student(student,actual)
			_play_gait(record,actual.length()/maxf(delta,0.0001))
		else:
			_play_student_animation(record.animator,"idle",record.phase,0.92)
		if next >= 1.0:
			student.hide()
			if record.animator: record.animator.stop()
		else:
			ahead.append(point)
			remaining.append(record)
	boarding_students = remaining

func _animate_dropoff_students(delta: float) -> void:
	for index in range(dropped_students.size() - 1, -1, -1):
		var record: Dictionary = dropped_students[index]
		record["age"] = float(record["age"]) + delta
		if float(record["age"]) < float(record["delay"]):
			continue
		var progress := clampf((float(record["age"]) - float(record["delay"])) / DROPOFF_SECONDS, 0.0, 1.0)
		if progress >= 1.0:
			_release_dropoff_student(record)
			dropped_students.remove_at(index)
			continue
		if not is_instance_valid(record["node"]):
			if not _acquire_dropoff_student(record):
				continue
		var student := record["node"] as Node3D
		student.position = dropoff_path_position(record, progress)
		var next_progress := minf(1.0, progress + 0.005)
		var step := dropoff_path_position(record, next_progress) - student.position
		_face_student(student, step)
		_play_gait(record, step.length() / ((next_progress - progress) * DROPOFF_SECONDS))

func _play_gait(record: Dictionary, speed: float) -> void:
	var sprint := speed > WALK_SPEED * 1.25
	var pace := clampf(speed / (SPRINT_SPEED if sprint else WALK_SPEED), 0.4, 2.8)
	_play_student_animation(record["animator"], "sprint" if sprint else "walk", float(record["phase"]), pace)

func _animate_school_doors(delta: float) -> void:
	for segment in segments.values():
		var route := segment as Dictionary
		var school_x := float(route["school_x"])
		var entering := false
		for student in dropped_students:
			if is_equal_approx(float(student["school_x"]), school_x):
				entering = true
				break
		var open_amount := move_toward(float(route["school_door_open"]), 1.0 if entering else 0.0, delta * 2.5)
		route["school_door_open"] = open_amount
		(route["school_door_left"] as Node3D).position.x = -0.38 - 0.48 * open_amount
		(route["school_door_right"] as Node3D).position.x = 0.38 + 0.48 * open_amount

func _notice(message: String) -> void:
	notice = message
	notice_remaining = 1.9

func _update_visuals() -> void:
	var seated := maxi(0,passengers - boarding_students.size())
	for exiting in dropped_students:
		if exiting.age < exiting.delay: seated += 1
	passenger_label.text = "승객  %d / %d명" % [seated, BUS_CAPACITY]
	efficiency_label.text = "1인당 에너지  %.1f" % energy_per_person(seated, route_distance) if seated > 0 else "1인당 에너지  --"
	if not dropped_students.is_empty():
		efficiency_label.text = "도착 · 1인당 %.1f" % last_trip_per_person
	var direction := "후진" if bus_speed < -STOP_SPEED_LIMIT else "전진" if bus_speed > STOP_SPEED_LIMIT else "정차"
	route_label.text = "%s %.1f · 에너지 %.1f" % [direction, absf(bus_speed), route_energy(route_distance)]
	action_label.text = "학생 %d명이 학교로 들어가는 중 · 안전하게 기다려요" % dropped_students.size() if not dropped_students.is_empty() else ("학생 %d명 승차 중 · 문 앞을 비우면 출발해요" % boarding_students.size() if not boarding_students.is_empty() else (notice if notice_remaining > 0.0 else MINIGAME_INPUT.hint("eco_commute", "차량 ▼를 노란 선 안으로 · D 전진 / A 후진 · S 정차")))
	var next := get_next_service_point()
	parking_reference.visible = not next.is_empty() and absf(float(next["x"]) - bus_x) <= 10.0
	parking_reference.modulate = Color("a8ffe0") if not next.is_empty() and absf(float(next["x"]) - bus_x) <= float(next["reach"]) else Color("fff2b0")
	if not dropped_students.is_empty():
		next_stop_label.text = "학교 입장 마무리 · 남은 %d명" % dropped_students.size()
		service_label.text = "잠시 기다려요"
	elif not boarding_students.is_empty():
		next_stop_label.text = "승차 마무리 · 남은 %d명" % boarding_students.size()
		service_label.text = "문 앞 비우는 중"
	elif not next.is_empty():
		var distance := float(next["x"]) - bus_x
		var where := "후진 %.1f칸" % absf(distance) if distance < -float(next["reach"]) else "앞으로 %.1f칸" % maxf(0.0, distance)
		next_stop_label.text = "학교 · " + where if bool(next["school"]) else "다음 정류장 · %s · 대기 %d명 / 뛰는 중 %d명" % [where, int(next["waiting"]), int(next["late"])]
		var aligned := absf(distance) <= float(next["reach"])
		service_label.text = (MINIGAME_INPUT.hint("eco_commute", "중앙 맞음 · S 정차") if absf(bus_speed) > STOP_SPEED_LIMIT else ("학교 자동 하차" if bool(next["school"]) else MINIGAME_INPUT.hint("eco_commute", "정차 완료 · Space"))) if aligned else "▼를 정차선 안에"
	else:
		next_stop_label.text = "앞으로 달려 다음 구간으로 가요"
		service_label.text = MINIGAME_INPUT.hint("eco_commute", "D 전진")

func get_next_service_point() -> Dictionary:
	var nearest: Dictionary = {}
	var nearest_gap := INF
	for segment in segments.values():
		var route: Dictionary = segment
		var school_x := float(route["school_x"])
		if not bool(route["school_served"]) and school_x >= bus_x - MAX_REVERSE_DISTANCE:
			var gap := absf(school_x - bus_x)
			if gap < nearest_gap:
				nearest_gap = gap
				nearest = {"x": school_x, "reach": SCHOOL_REACH, "school": true}
		if passengers >= BUS_CAPACITY:
			continue
		for stop in route["stops"]:
			if bool(stop["retired"]) or float(stop["x"]) < bus_x - PICKUP_REACH:
				continue
			var waiting := 0
			var late := 0
			for state in stop["states"]:
				if not bool(state["boarded"]):
					if bool(state["arrived"]): waiting += 1
					else: late += 1
			var gap := absf(float(stop["x"]) - bus_x)
			if waiting + late > 0 and gap < nearest_gap:
				nearest_gap = gap
				nearest = {"x": float(stop["x"]), "reach": PICKUP_REACH, "school": false, "waiting": waiting, "late": late}
	return nearest

func _update_camera_and_bus() -> void:
	bus.position = Vector3(bus_x, ROAD_SURFACE_Y, BUS_LANE_Z)
	chassis.rotation.z = pitch
	chassis.position.y = 0 if motion.reduced else 0.012 * sin(bus_x*3.5) * clampf(absf(bus_speed)/5.0,0.0,1.0)
	# Signed displacement also keeps the tires in phase on reverse and restart.
	var wheel_angle := fposmod(-bus_x / wheel_radius, TAU)
	for wheel in wheels:
		wheel.rotation.z = wheel_angle
	var aspect := maxf(0.1, viewport.size.aspect())
	camera.size = maxf(6.5, 13.0 / aspect)
	var view_width := camera.size * aspect
	var look_ahead := clampf(view_width * 0.5 - 2.9, 0.0, 5.0) + (0.0 if motion.reduced else steering_delay)
	camera.position = Vector3(bus_x + look_ahead + 1.3, 6.7, 12.5)
	camera.look_at(Vector3(bus_x + look_ahead, 1.30, 0), Vector3.UP)

func _box(parent: Node3D, where: Vector3, dimensions: Vector3, color: Color, glowing: bool = false) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = where
	instance.material_override = VISUAL_STYLE.material(color, glowing)
	parent.add_child(instance)
	return instance

func _label3d(parent: Node3D, content: String, where: Vector3, color: Color) -> Label3D:
	var label := Label3D.new()
	label.position = where
	label.text = content
	label.modulate = color
	label.font_size = 42
	label.pixel_size = 0.008
	label.outline_size = 8
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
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
