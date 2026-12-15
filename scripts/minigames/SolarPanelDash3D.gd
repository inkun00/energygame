extends SubViewportContainer
class_name SolarPanelDash3D

## 저사양 노트북을 위한 경량 3D 자동 달리기 미니게임입니다.
## 패널의 각도를 살펴 햇빛을 받는 경로를 고르고 지형물을 뛰어넘습니다.

signal arcade_event(points: int, success: bool, message: String, count_correct: bool)

const MINIGAME_INPUT = preload("res://scripts/minigames/MiniGameInput.gd")
const PLAYER_PAWN = preload("res://scripts/player/PlayerPawn.gd")
const VISUAL_STYLE = preload("res://scripts/minigames/MiniGameVisualStyle.gd")
const SOLAR_PANEL_MODEL: PackedScene = preload("res://assets/models/arcade/panel.glb")
const SOLAR_FARM_MODEL: PackedScene = preload("res://assets/models/village/solar_array.glb")
const SOLAR_BUILDING_MODEL: PackedScene = preload("res://assets/models/village/cottage.glb")
const TREE_MODEL: PackedScene = preload("res://assets/models/village/broadleaf.glb")
const BUSH_MODEL: PackedScene = preload("res://assets/third_party/kenney/solar_dash/plant_bushLarge.glb")
const TERRAIN_MODEL_SPECS: Array[Dictionary] = [
	{"scene": preload("res://assets/third_party/kenney/solar_dash/rock_largeA.glb"), "name": "큰 바위", "scale": 1.55, "size": Vector3(1.45, 1.00, 1.15), "clearance": 0.68, "penalty": 24},
	{"scene": preload("res://assets/third_party/kenney/solar_dash/rock_largeC.glb"), "name": "뾰족 바위", "scale": 1.50, "size": Vector3(1.35, 1.12, 1.10), "clearance": 0.78, "penalty": 26},
	{"scene": preload("res://assets/third_party/kenney/solar_dash/log_large.glb"), "name": "쓰러진 통나무", "scale": 1.50, "size": Vector3(2.05, 0.70, 0.92), "clearance": 0.52, "penalty": 20},
	{"scene": preload("res://assets/third_party/kenney/solar_dash/stump_old.glb"), "name": "나무 그루터기", "scale": 1.45, "size": Vector3(1.15, 0.92, 1.08), "clearance": 0.64, "penalty": 22},
	{"scene": SOLAR_FARM_MODEL, "name": "태양광 발전 설비", "scale": 1.30, "size": Vector3(2.30, 1.20, 1.35), "clearance": 0.88, "penalty": 32},
]
const LANES: Array[float] = [-2.7, 0.0, 2.7]
const RUN_SPEED := 7.4
const STEER_SPEED := 6.8
const GROUND_Y := 0.02
const PLAYER_Z := 2.1
const GRAVITY := 15.5
const JUMP_FORCE := 6.4
const KNOCKBACK_SPEED := 8.8
const KNOCKBACK_SIDE_SPEED := 3.4
const KNOCKBACK_LIFT := 3.4
const FORWARD_SPRING := 18.0
const FORWARD_DAMPING := 4.2
const SUN_MOVE_INTERVAL := 5.0
const SUN_TRANSITION_SECONDS := 0.85
const PANEL_SURFACE_NORMAL := Vector3(0.0, 0.8660254, -0.5)
const SUN_POSITIONS: Array[Vector3] = [
	Vector3(-6.2, 7.0, -18.0),
	Vector3(0.0, 8.0, -18.0),
	Vector3(6.2, 7.0, -18.0),
	Vector3(0.0, 8.0, -18.0),
]

var action_fx := preload("res://scripts/minigames/ArcadeMotionLayer.gd").new()
var viewport: SubViewport
var world: Node3D
var camera: Camera3D
var hero: Node3D
var hero_body: CharacterBody3D
var sun: MeshInstance3D
var rng := RandomNumberGenerator.new()
var visual_rng := RandomNumberGenerator.new()
var running := false
var jump_velocity := 0.0
var jump_height := 0.0
var spawn_elapsed := 0.0
var distance := 0.0
var sun_move_elapsed := 0.0
var sun_position_index := 0
var sun_move_count := 0
var panel_gates: Array[Dictionary] = []
var terrain_obstacles: Array[Dictionary] = []
var road_stripes: Array[MeshInstance3D] = []
var hit_cooldown := 0.0
var correct_material: StandardMaterial3D
var wrong_material: StandardMaterial3D
var panel_material: StandardMaterial3D
var energy_material: StandardMaterial3D
var front_direction_material: StandardMaterial3D
var overlay_label: Label
var score_rule_label: Label
var sun_timer_label: Label
var panel_gate_index := 0
var shrubs: Array[Node3D] = []
var landing := 0.0
var reflected := Vector3.ZERO
var struck_panel := Vector3.ZERO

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
	set_process(true)

func setup(player_data: Dictionary, game_seed: int) -> void:
	action_fx.clear()
	if not action_fx.reduced: viewport.get_node("ArcadeHorizon").get_child(0).breeze = 8.0
	landing = 0.0
	lane_choice_made = false
	rng.seed = game_seed
	visual_rng.seed = game_seed ^ 0x5A71
	panel_gate_index = 0
	sun_move_elapsed = 0.0
	sun_position_index = 0
	sun_move_count = 0
	sun.position = SUN_POSITIONS[0]
	_spawn_hero(player_data)
	for gate_index in range(4):
		_spawn_panel_gate(-8.0 - float(gate_index) * 8.0)
	for obstacle_index in range(3):
		_spawn_terrain_obstacle(-13.0 - float(obstacle_index) * 12.0)
	_update_panel_guides()
	running = true

func set_running(value: bool) -> void:
	running = value
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if value else SubViewport.UPDATE_DISABLED
	if is_instance_valid(hero) and hero.has_method("_set_avatar_animation_state"):
		hero.call("_set_avatar_animation_state", value)


func setup_tutorial_demo() -> void:
	# Place the first two targets and the obstacle between them in the left lane.
	var lanes := [0, 0, 2, 1]
	for index in range(mini(lanes.size(), panel_gates.size())):
		panel_gates[index].correct_lane = lanes[index]
		_update_panel_gate_for_sun(panel_gates[index])
	if not terrain_obstacles.is_empty():
		(terrain_obstacles[0].node as Node3D).position.x = LANES[0]


func tutorial_demo_step(demo_time: float) -> Dictionary:
	var keys: Array[int] = []
	var hint := "A로 왼쪽 길에 들어가 햇빛을 정면으로 받는 패널을 통과해요."
	if demo_time >= 1.45 and demo_time < 2.65:
		hint = "장애물이 가까워지면 Space로 뛰어넘어요."
	elif demo_time >= 2.65 and demo_time < 3.8:
		hint = "다음 패널은 오른쪽이에요. D로 길을 바꿔요."
	elif demo_time >= 3.8:
		hint = "해가 움직여도 빛이 정면으로 닿는 패널을 따라가요."
	var offset := LANES[_correct_lane_for_current_sun()] - hero_body.position.x
	if demo_time >= 0.45 and absf(offset) > 0.15:
		keys.append(KEY_A if offset < 0.0 else KEY_D)
	for record in terrain_obstacles:
		var obstacle := record.node as Node3D
		if record.resolved or absf(obstacle.position.x - hero_body.position.x) > 0.85:
			continue
		var ahead := hero_body.position.z - obstacle.position.z
		if ahead > 1.2 and ahead < 3.4:
			keys.append(KEY_SPACE)
			break
	if demo_time >= 7.2:
		return {"keys": [], "hint": "햇빛을 정면으로 받은 패널을 통과하면 전기가 만들어져요.", "done": true}
	return {"keys": keys, "hint": hint}

func _build_viewport() -> void:
	viewport = SubViewport.new()
	viewport.name = "SolarDashViewport"
	viewport.size = Vector2i(960, 286)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.handle_input_locally = false
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_2X
	add_child(viewport)
	world = Node3D.new()
	world.name = "SolarDashWorld"
	viewport.add_child(world)

func _build_world() -> void:
	VISUAL_STYLE.add_environment(world)
	VISUAL_STYLE.add_key_light(world, Vector3(-52, -35, 0))

	camera = Camera3D.new()
	camera.position = Vector3(0, 5.2, 8.6)
	camera.fov = 53.0
	camera.current = true
	world.add_child(camera)
	camera.look_at(Vector3(0, 0.25, -7.8), Vector3.UP)

	_build_ground()
	_build_sun()
	_build_horizon()
	_create_materials()

func _build_ground() -> void:
	var road := MeshInstance3D.new()
	var road_box := BoxMesh.new()
	road_box.size = Vector3(9.7, 0.20, 46.0)
	road.mesh = road_box
	road.position = Vector3(0, -0.12, -13.5)
	road.material_override = _material(VISUAL_STYLE.ROAD, false)
	world.add_child(road)
	var road_body := StaticBody3D.new()
	road_body.position = road.position
	var road_collision := CollisionShape3D.new()
	var road_shape := BoxShape3D.new()
	road_shape.size = road_box.size
	road_collision.shape = road_shape
	road_body.add_child(road_collision)
	world.add_child(road_body)

	for side in [-1, 1]:
		var field := MeshInstance3D.new()
		var field_box := BoxMesh.new()
		field_box.size = Vector3(16.0, 0.12, 46.0)
		field.mesh = field_box
		field.position = Vector3(float(side) * 12.8, -0.17, -13.5)
		field.material_override = _material(VISUAL_STYLE.FIELD, false)
		world.add_child(field)

	for side in [-1,1]:
		VISUAL_STYLE.block(world,Vector3(4.78*side,0,-13.5),Vector3(0.1,0.04,46),Color("f1e2a7"))
		for j in 10:
			var marker := VISUAL_STYLE.block(world,Vector3(4.94*side,0.05,5.0-j*4.5),Vector3(0.18,0.15,2.2),Color("c4dad3"))
			road_stripes.append(marker)
	for lane_separator in [-1.35, 1.35]:
		for stripe_index in range(10):
			var stripe := MeshInstance3D.new()
			var stripe_box := BoxMesh.new()
			stripe_box.size = Vector3(0.07, 0.025, 1.8)
			stripe.mesh = stripe_box
			stripe.position = Vector3(lane_separator, 0.015, 5.0 - float(stripe_index) * 4.5)
			stripe.material_override = _material(Color("b8e3ba"), true)
			world.add_child(stripe)
			road_stripes.append(stripe)

func _build_sun() -> void:
	sun = MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.78
	sphere.height = 1.56
	sun.mesh = sphere
	sun.position = SUN_POSITIONS[0]
	var sun_material := _material(Color("ffd957"), true)
	# A clear yellow direction marker, without light-plus-emission white clipping.
	sun_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sun_material.emission_enabled = false
	sun.material_override = sun_material
	world.add_child(sun)

func _build_horizon() -> void:
	for x in [-7.2, 7.2]:
		for z_index in range(5):
			_spawn_static_asset(TREE_MODEL, Vector3(x + visual_rng.randf_range(-1.0, 1.0), 0.0, -3.0 - z_index * 7.0), Vector3.ONE * visual_rng.randf_range(0.76, 0.98), float(z_index * 31))
			if z_index % 2 == 0:
				_spawn_static_asset(BUSH_MODEL, Vector3(x * 0.82, 0.0, -5.0 - z_index * 7.0), Vector3.ONE * 1.2, float(z_index * 47))
	for side in [-1, 1]:
		_spawn_static_asset(SOLAR_FARM_MODEL, Vector3(float(side) * 6.0, 0.0, -8.0), Vector3.ONE * 1.45, float(side * 22))
	_spawn_static_asset(SOLAR_BUILDING_MODEL, Vector3(-6.4, 0.0, -20.0), Vector3.ONE, 18.0)

func _spawn_static_asset(scene: PackedScene, position_value: Vector3, scale_value: Vector3, yaw_degrees: float) -> Node3D:
	var instance := scene.instantiate() as Node3D
	instance.position = position_value
	if scene == BUSH_MODEL: instance.scale *= 3.5
	if scene == TREE_MODEL or scene == BUSH_MODEL:
		instance.position.y = -0.11
		shrubs.append(instance)
		VISUAL_STYLE.shade(instance, Vector3(0,0.012,0), Vector2(2.7,1.6) if scene == TREE_MODEL else Vector2(0.42,0.31))
	instance.scale = scale_value
	instance.rotation_degrees.y = yaw_degrees
	world.add_child(instance)
	VISUAL_STYLE.prepare_imported(instance)
	return instance

func _create_materials() -> void:
	panel_material = _material(Color("23589a"), true)
	panel_material.emission = Color("123f78")
	panel_material.emission_energy_multiplier = 0.45
	correct_material = _material(Color("48e58d"), true)
	correct_material.emission_energy_multiplier = 0.62
	wrong_material = _material(Color("e65f58"), true)
	wrong_material.emission_energy_multiplier = 0.62
	energy_material = _material(Color("ffe66b"), true)
	energy_material.emission_energy_multiplier = 0.55
	# Every panel gets the same neutral marker: it describes the real front
	# normal, not whether this lane is the answer. The camera sees panel backs.
	front_direction_material = _material(Color("73e5ff"), false)
	front_direction_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

func _build_overlay() -> void:
	overlay_label = Label.new()
	overlay_label.position = Vector2(14, 12)
	overlay_label.text = MINIGAME_INPUT.hint("solar_align", "A/D 이동 · SPACE 점프 · 태양을 향한 패널 앞면을 찾아요")
	overlay_label.add_theme_font_size_override("font_size", 16)
	overlay_label.add_theme_color_override("font_color", Color("fff7c2"))
	overlay_label.add_theme_color_override("font_outline_color", Color("12313b"))
	overlay_label.add_theme_constant_override("outline_size", 5)
	add_child(overlay_label)

	score_rule_label = Label.new()
	score_rule_label.position = Vector2(14, 40)
	score_rule_label.text = "다음 패널만 비교 · 파란 화살표 = 앞면 · 노란 선 = 햇빛"
	score_rule_label.add_theme_font_size_override("font_size", 15)
	score_rule_label.add_theme_color_override("font_color", Color("ffe66b"))
	score_rule_label.add_theme_color_override("font_outline_color", Color("12313b"))
	score_rule_label.add_theme_constant_override("outline_size", 5)
	add_child(score_rule_label)

	sun_timer_label = Label.new()
	sun_timer_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	sun_timer_label.offset_left = -240.0
	sun_timer_label.offset_top = 12.0
	sun_timer_label.offset_right = -14.0
	sun_timer_label.offset_bottom = 45.0
	sun_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	sun_timer_label.text = "태양 이동까지 5초"
	sun_timer_label.add_theme_font_size_override("font_size", 16)
	sun_timer_label.add_theme_color_override("font_color", Color("ffe66b"))
	sun_timer_label.add_theme_color_override("font_outline_color", Color("12313b"))
	sun_timer_label.add_theme_constant_override("outline_size", 5)
	add_child(sun_timer_label)

func _spawn_hero(player_data: Dictionary) -> void:
	if is_instance_valid(hero_body):
		hero_body.queue_free()
	hero_body = CharacterBody3D.new()
	hero_body.name = "SolarRunnerBody"
	hero_body.position = Vector3(0, GROUND_Y + 0.04, PLAYER_Z)
	hero_body.floor_snap_length = 0.18
	hero_body.floor_max_angle = deg_to_rad(50.0)
	var collision_shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.28
	capsule.height = 1.05
	collision_shape.shape = capsule
	collision_shape.position.y = 0.54
	hero_body.add_child(collision_shape)
	world.add_child(hero_body)
	hero = PLAYER_PAWN.new()
	hero_body.add_child(hero)
	var hero_data := player_data.duplicate(true)
	hero_data["index"] = 0
	hero.call("setup_arcade_player", hero_data, PLAYER_PAWN.ArcadePose.RUNNER, RUN_SPEED)
	hero.position = Vector3.ZERO
	hero.scale = Vector3.ONE * 2.15
	hero.use_arcade_rig()
	hero.call("_set_avatar_animation_state", true)
	VISUAL_STYLE.style_hero(hero)

func _spawn_panel_gate(start_z: float = -30.0) -> void:
	var gate := Node3D.new()
	gate.position.z = start_z
	world.add_child(gate)
	# The same sun position can have a useful panel in any lane. Judge its angle.
	var correct_lane := rng.randi_range(0, LANES.size() - 1)
	panel_gate_index += 1
	var panels: Array[Node3D] = []
	var beams: Array[MeshInstance3D] = []
	var front_markers: Array[Node3D] = []
	for lane_index in range(3):
		var station := Node3D.new()
		station.position.x = LANES[lane_index]
		gate.add_child(station)
		VISUAL_STYLE.shade(station,Vector3(0,0.016,0),Vector2(1.9,0.70))
		var panel := Node3D.new()
		panel.name = "TrackingPanel%d" % lane_index
		panel.scale = Vector3.ONE * 1.65
		panel.rotation_degrees.y = 180.0
		panel.position.y = 0.82
		station.add_child(panel)
		var panel_face := VISUAL_STYLE.place_prop(panel, SOLAR_PANEL_MODEL, Vector3.ZERO, Vector3(1.02, 0.65, 0.07))
		panel_face.rotation.x = deg_to_rad(-120.0)
		# The center of the glass stays on the tracking pivot as the sun moves.
		panel_face.position = -(panel_face.basis * Vector3(0, 0.5, 0))
		var support := MeshInstance3D.new()
		var post := CylinderMesh.new()
		post.top_radius = 0.075
		post.bottom_radius = 0.14
		post.height = panel.position.y
		post.radial_segments = 12
		support.mesh = post
		support.position.y = panel.position.y * 0.5
		support.material_override = front_direction_material
		station.add_child(support)
		panels.append(panel)
		var beam := MeshInstance3D.new()
		var ray := CylinderMesh.new()
		ray.top_radius = 0.028
		ray.bottom_radius = 0.028
		ray.height = 2.0
		ray.radial_segments = 6
		beam.mesh = ray
		beam.material_override = energy_material
		station.add_child(beam)
		beams.append(beam)
		front_markers.append(_build_front_direction_marker(station))
	panel_gates.append({
		"node": gate,
		"correct_lane": correct_lane,
		"resolved": false,
		"meshes": panels,
		"beams": beams,
		"front_markers": front_markers,
		"angle_offset": -55.0 if panel_gate_index % 2 == 0 else 55.0,
	})
	_update_panel_gate_for_sun(panel_gates[panel_gates.size() - 1])

func _build_front_direction_marker(station: Node3D) -> Node3D:
	var marker := Node3D.new()
	marker.name = "PanelFrontDirection"
	station.add_child(marker)
	var shaft := MeshInstance3D.new()
	var shaft_mesh := CylinderMesh.new()
	shaft_mesh.top_radius = 0.045
	shaft_mesh.bottom_radius = 0.045
	shaft_mesh.height = 1.15
	shaft_mesh.radial_segments = 8
	shaft.mesh = shaft_mesh
	shaft.position.y = 0.575
	shaft.material_override = front_direction_material
	marker.add_child(shaft)
	var tip := MeshInstance3D.new()
	var tip_mesh := CylinderMesh.new()
	tip_mesh.top_radius = 0.0
	tip_mesh.bottom_radius = 0.16
	tip_mesh.height = 0.38
	tip_mesh.radial_segments = 8
	tip.mesh = tip_mesh
	tip.position.y = 1.34
	tip.material_override = front_direction_material
	marker.add_child(tip)
	return marker

func _spawn_terrain_obstacle(start_z: float = -32.0, forced_spec_index: int = -1) -> void:
	var spec_index := forced_spec_index if forced_spec_index >= 0 else rng.randi_range(0, TERRAIN_MODEL_SPECS.size() - 1)
	var spec: Dictionary = TERRAIN_MODEL_SPECS[clampi(spec_index, 0, TERRAIN_MODEL_SPECS.size() - 1)]
	var obstacle := AnimatableBody3D.new()
	obstacle.name = "KenneyHazard_%s" % str(spec["name"])
	obstacle.position = Vector3(LANES[rng.randi_range(0, 2)], 0.0, start_z)
	# Each fixed step owns its transform, including two steps per 30 Hz frame.
	obstacle.sync_to_physics = false
	VISUAL_STYLE.shade(obstacle, Vector3(0,0.01,0), Vector2(1.85,1.15))
	obstacle.set_meta("solar_dash_hazard", true)
	world.add_child(obstacle)
	var visual := (spec["scene"] as PackedScene).instantiate() as Node3D
	visual.scale = Vector3.ONE * float(spec["scale"])
	visual.rotation_degrees.y = rng.randf_range(-18.0, 18.0)
	obstacle.add_child(visual)
	VISUAL_STYLE.prepare_imported(visual)
	var collision_shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	var collision_size: Vector3 = spec["size"]
	box_shape.size = collision_size
	collision_shape.shape = box_shape
	collision_shape.position.y = collision_size.y * 0.5
	obstacle.add_child(collision_shape)
	var record := {
		"node": obstacle,
		"resolved": false,
		"name": str(spec["name"]),
		"clearance": float(spec["clearance"]),
		"penalty": int(spec["penalty"]),
	}
	terrain_obstacles.append(record)

func _physics_process(delta: float) -> void:
	action_fx.advance(delta)
	if not is_instance_valid(hero_body): return
	if not running:
		if jump_height > 0.02 or landing > 0.0:
			_update_hero_physics(delta)
		return
	hit_cooldown = maxf(0.0, hit_cooldown - delta)
	_update_hero_physics(delta)
	_update_sun(delta)
	_update_course(delta)
	_update_spawning(delta)
	_update_panel_guides()
	distance += RUN_SPEED * delta
	if not action_fx.reduced:
		camera.position.x = lerpf(camera.position.x, hero_body.position.x * 0.18, 1.0-exp(-5.5*delta))
		for shrub in shrubs:
			shrub.position.z += delta * RUN_SPEED
			if shrub.position.z > 7.0: shrub.position.z -= 39.0
			shrub.rotation.z = sin(distance * 0.29 + shrub.position.x) * 0.044
	if is_instance_valid(sun):
		sun.rotation.y += delta * 0.18

var lane_choice_made := false

func _update_hero_physics(delta: float) -> void:
	var direction := 0.0
	if MINIGAME_INPUT.is_pressed(KEY_A) or MINIGAME_INPUT.is_pressed(KEY_LEFT):
		direction -= 1.0
	if MINIGAME_INPUT.is_pressed(KEY_D) or MINIGAME_INPUT.is_pressed(KEY_RIGHT):
		direction += 1.0
	if not running: direction = 0.0
	lane_choice_made = lane_choice_made or not is_zero_approx(direction)
	var airborne := not hero_body.is_on_floor()
	var velocity := hero_body.velocity
	velocity.x = move_toward(velocity.x, direction * STEER_SPEED, STEER_SPEED * 12.0 * delta)
	if not hero_body.is_on_floor():
		velocity.y -= GRAVITY * delta
	if running and (MINIGAME_INPUT.is_pressed(KEY_SPACE) or MINIGAME_INPUT.is_pressed(KEY_W) or MINIGAME_INPUT.is_pressed(KEY_UP)) and hero_body.is_on_floor():
		velocity.y = JUMP_FORCE
	# 충돌로 뒤로 밀린 뒤 감쇠되는 속도와 원래 달리기 위치로 향하는 복원력을 적용합니다.
	velocity.z += (PLAYER_Z - hero_body.position.z) * FORWARD_SPRING * delta
	velocity.z *= exp(-FORWARD_DAMPING * delta)
	hero_body.velocity = velocity
	hero_body.move_and_slide()
	hero_body.position.x = clampf(hero_body.position.x, LANES[0], LANES[2])
	jump_velocity = hero_body.velocity.y
	jump_height = maxf(0.0, hero_body.position.y - GROUND_Y)
	VISUAL_STYLE.update_contact_shadow(hero, GROUND_Y, jump_height)
	if airborne and hero_body.is_on_floor() and velocity.y < -1.5:
		landing = 0.20
		if not action_fx.reduced:
			action_fx.mark(&"dust",hero_body.position,hero_body.position+Vector3.BACK*2.2,0.32,clampf(-velocity.y/6.4,0.3,1))
	landing = maxf(0, landing - delta)
	hero.rig.bend = 0.78 * sin(landing * PI / 0.20)
	if not hero_body.is_on_floor():
		hero.rig.bend += 0.48 * smoothstep(4.3,6.4,velocity.y)
	hero.rig.lean = 0.08 - 0.10 * clampf(velocity.y / JUMP_FORCE,-1,1)
	hero.rig.tilt = velocity.x * 0.008
	if running: _handle_physical_collisions()
	# 좌우 이동과 점프가 스프라이트만 움직이는 느낌이 들지 않도록 살짝 기울입니다.
	hero.rotation.z = lerpf(hero.rotation.z, -direction * 0.12, clampf(delta * 8.0, 0.0, 1.0))

func _handle_physical_collisions() -> void:
	if hit_cooldown > 0.0:
		return
	for collision_index in range(hero_body.get_slide_collision_count()):
		var collision := hero_body.get_slide_collision(collision_index)
		var collider := collision.get_collider() as Node3D
		if is_instance_valid(collider) and bool(collider.get_meta("solar_dash_hazard", false)):
			_resolve_hazard_collision(collider)
			return

func _resolve_hazard_collision(obstacle: Node3D) -> void:
	for obstacle_index in range(terrain_obstacles.size()):
		var record: Dictionary = terrain_obstacles[obstacle_index]
		if record.get("node") != obstacle or bool(record.get("resolved", false)):
			continue
		record["resolved"] = true
		hit_cooldown = 0.5
		var side_direction := signf(hero_body.position.x - obstacle.position.x)
		if is_zero_approx(side_direction):
			side_direction = -1.0 if visual_rng.randf() < 0.5 else 1.0
		hero_body.velocity.z = KNOCKBACK_SPEED
		hero_body.velocity.x = side_direction * KNOCKBACK_SIDE_SPEED
		hero_body.velocity.y = maxf(hero_body.velocity.y, KNOCKBACK_LIFT)
		var penalty := int(record.get("penalty", 22))
		var obstacle_name := str(record.get("name", "장애물"))
		struck_panel = obstacle.position + Vector3.UP * 0.38
		hero.rig.mood = -1.0
		obstacle.collision_layer = 0
		record["impact"] = -side_direction
		record["roll_age"] = 0.0
		action_fx.play_cue(&"impact", 0.52)
		arcade_event.emit(penalty, false, "%s에 부딪혀 뒤로 밀렸어요." % obstacle_name, false)
		return

func _update_course(delta: float) -> void:
	for stripe in road_stripes:
		stripe.position.z += RUN_SPEED * delta
		if stripe.position.z > 7.0:
			stripe.position.z -= 45.0

	for gate_index in range(panel_gates.size() - 1, -1, -1):
		var record: Dictionary = panel_gates[gate_index]
		var gate := record.get("node") as Node3D
		if not is_instance_valid(gate):
			panel_gates.remove_at(gate_index)
			continue
		gate.position.z += RUN_SPEED * delta
		# Retract into the road before the body reaches the row. The scoring
		# normal is unchanged and lane choice is sampled at the original line.
		var gap := hero_body.position.z - gate.position.z
		if gap < 1.55 and not record.resolved:
			for station in gate.get_children():
				station.position.y = -1.6 * (1.0 - smoothstep(0.24,1.55,gap))
		if not bool(record.get("resolved", false)) and gate.position.z >= hero_body.position.z - 0.2:
			record["resolved"] = true
			_resolve_panel_gate(record)
			record["passed_at"] = gate.position.z
		if record.has("passed_at") and gate.visible:
			# Fold each station around its own base after scoring. Scaling the
			# entire gate would sweep the outside lanes through the runner.
			var travel := gate.position.z - float(record["passed_at"])
			var fold := 1.0 - smoothstep(0.0, 0.95, travel)
			if fold < 0.01 or action_fx.reduced:
				gate.hide()
			else:
				for station in gate.get_children():
					station.scale = Vector3.ONE * fold
		if gate.position.z > 8.5:
			gate.queue_free()
			panel_gates.remove_at(gate_index)
		elif not bool(record.get("resolved", false)):
			_update_panel_gate_for_sun(record)

	for obstacle_index in range(terrain_obstacles.size() - 1, -1, -1):
		var record: Dictionary = terrain_obstacles[obstacle_index]
		var obstacle := record.get("node") as AnimatableBody3D
		if not is_instance_valid(obstacle):
			terrain_obstacles.remove_at(obstacle_index)
			continue
		if record.has("impact"):
			var age := float(record.roll_age)
			record.roll_age = age + delta
			# Integrate a fixed lateral impulse independently of subsequent steering.
			var travel := 3.0 * (exp(-4.5*age) - exp(-4.5*(age+delta)))
			obstacle.position.x += float(record.impact) * travel
			obstacle.position.z += RUN_SPEED * delta * smoothstep(0.0,0.28,age)
			var visual := obstacle.get_child(1) as Node3D
			visual.rotation.y -= float(record.impact) * travel * 1.2
			obstacle.position.y = 0.095 * sin(PI * minf(1.0,age / 0.26))
		else:
			obstacle.position.z += RUN_SPEED * delta
		if not bool(record.get("resolved", false)) and obstacle.position.z >= hero_body.position.z - 0.20:
			record["resolved"] = true
			var same_lane := absf(hero_body.position.x - obstacle.position.x) < 0.92
			if same_lane and jump_height >= float(record.get("clearance", 0.6)):
				arcade_event.emit(30, true, "장애물을 뛰어넘었어요!", false)
			elif same_lane:
				record["resolved"] = false
				_resolve_hazard_collision(obstacle)
		if obstacle.position.z > 8.5:
			obstacle.queue_free()
			terrain_obstacles.remove_at(obstacle_index)

func _update_spawning(delta: float) -> void:
	spawn_elapsed += delta
	while spawn_elapsed >= 2.15:
		spawn_elapsed -= 2.15
		_spawn_panel_gate(-30.0 + spawn_elapsed * RUN_SPEED)
		if rng.randf() < 0.74:
			_spawn_terrain_obstacle(-35.0 + spawn_elapsed * RUN_SPEED)

func _resolve_panel_gate(record: Dictionary) -> void:
	# 태양 이동 트윈과 게이트 통과가 같은 프레임에 겹쳐도 현재 위치 기준으로 판정합니다.
	_update_panel_gate_for_sun(record)
	var selected_lane := _nearest_lane(hero_body.position.x)
	var correct_lane := int(record.get("correct_lane", 1))
	var panels: Array = record.get("meshes", [])
	var capture := panel_capture_efficiency(panels[selected_lane] as Node3D) if selected_lane < panels.size() else 0.0
	if selected_lane >= 0 and selected_lane < panels.size():
		var surface := panels[selected_lane] as Node3D
		struck_panel = Vector3(surface.global_position.x, 0.08, surface.global_position.z)
		var normal := (surface.global_basis.orthonormalized() * PANEL_SURFACE_NORMAL).normalized()
		reflected = struck_panel + sun.global_position.direction_to(struck_panel).bounce(normal) * 1.8
		hero.rig.mood = 1.0 if capture >= 0.95 else -1.0
		_tint_model(panels[selected_lane] as Node3D, correct_material if selected_lane == correct_lane else wrong_material)
	if capture >= 0.95:
		if not lane_choice_made:
			arcade_event.emit(0, true, MINIGAME_INPUT.hint("solar_align", "A/D로 햇빛을 받는 패널을 골라야 점수를 얻어요."), false)
			return
		# Show the electricity leaving the selected panel before reaching the runner.
		action_fx.play_cue(&"capture", 0.56)
		arcade_event.emit(100, true, "패널이 빛을 정면으로 받아 전기를 만들었어요!", true)
	else:
		action_fx.play_cue(&"glance", 0.24)
		arcade_event.emit(25, false, "빛이 비스듬히 닿는 패널은 발전량이 작아요.", false)
func _update_sun(delta: float) -> void:
	sun_move_elapsed += delta
	while sun_move_elapsed + 0.000001 >= SUN_MOVE_INTERVAL:
		sun_move_elapsed = maxf(0.0, sun_move_elapsed - SUN_MOVE_INTERVAL)
		sun_position_index = (sun_position_index + 1) % SUN_POSITIONS.size()
		sun_move_count += 1
		if action_fx.marks.is_empty():
			action_fx.play_cue(&"sun_shift", SUN_TRANSITION_SECONDS)
	# The sunlight used for panel capture must follow the same fixed simulation
	# clock as the course, rather than a separate render-time SceneTree tween.
	if sun_move_count > 0:
		var previous := (sun_position_index - 1 + SUN_POSITIONS.size()) % SUN_POSITIONS.size()
		var transition := clampf(sun_move_elapsed / SUN_TRANSITION_SECONDS, 0.0, 1.0)
		var eased := 0.5 - 0.5 * cos(PI * transition)
		sun.position = SUN_POSITIONS[previous].lerp(SUN_POSITIONS[sun_position_index], eased)
	var seconds_left := ceili(maxf(0.0, SUN_MOVE_INTERVAL - sun_move_elapsed))
	if is_instance_valid(sun_timer_label):
		var moving := sun_move_count > 0 and sun_move_elapsed < SUN_TRANSITION_SECONDS
		sun_timer_label.text = "태양 이동 중 · 앞면 다시 비교" if moving else ("곧 태양 이동 · 1초" if seconds_left <= 1 else "태양 이동까지 %d초" % seconds_left)
		sun_timer_label.add_theme_color_override("font_color", Color("fff0a0") if moving or seconds_left <= 1 else Color("ffe66b"))

func _update_panel_guides() -> void:
	# All three lanes in ONE upcoming row get identical cues. Distant rows remain
	# readable scenery instead of a forest of arrows; this never reveals a lane.
	var nearest: Node3D
	var nearest_z := -INF
	var runner_z := hero_body.position.z if is_instance_valid(hero_body) else PLAYER_Z
	for record in panel_gates:
		var gate := record.get("node") as Node3D
		if is_instance_valid(gate) and not bool(record.get("resolved", false)) and gate.position.z < runner_z - 1.55 and gate.position.z > nearest_z:
			nearest = gate
			nearest_z = gate.position.z
	for record in panel_gates:
		var focused: bool = record.get("node") == nearest
		for marker in record.get("front_markers", []):
			(marker as Node3D).visible = focused
		for beam in record.get("beams", []):
			(beam as Node3D).visible = focused

func _update_panel_gate_for_sun(record: Dictionary) -> void:
	var gate := record.get("node") as Node3D
	var panels: Array = record.get("meshes", [])
	if not is_instance_valid(gate):
		return
	var correct_lane := int(record.get("correct_lane", 1))
	var beams: Array = record.get("beams", [])
	var front_markers: Array = record.get("front_markers", [])
	for lane_index in range(panels.size()):
		var panel := panels[lane_index] as Node3D
		if not is_instance_valid(panel):
			continue
		var ray_direction := (sun.global_position - panel.global_position).normalized()
		# The art's front face and scoring normal share the same tracking pivot.
		var base := Basis(Vector3.UP, PI)
		var facing := Basis(Quaternion((base * PANEL_SURFACE_NORMAL).normalized(), ray_direction)) * base
		if lane_index != correct_lane:
			var offset := float(record.get("angle_offset", 65.0))
			# Always turn away from the light, including a ray directly overhead.
			var miss_axis := ray_direction.cross(Vector3.RIGHT).normalized()
			facing = Basis(miss_axis, deg_to_rad(offset if lane_index == (correct_lane + 1) % 3 else -offset)) * facing
		panel.basis = facing.scaled(Vector3.ONE * 1.65)
		if lane_index < beams.size():
			var beam := beams[lane_index] as MeshInstance3D
			beam.global_position = panel.global_position + Vector3.UP * 0.65 + ray_direction * 1.2
			beam.quaternion = Quaternion(Vector3.UP, ray_direction)
		if lane_index < front_markers.size():
			var marker := front_markers[lane_index] as Node3D
			var front_normal := (panel.global_basis.orthonormalized() * PANEL_SURFACE_NORMAL).normalized()
			# A small offset separates the blue normal and yellow incoming-light
			# line even when they agree, without changing the panel or scoring.
			marker.global_position = panel.global_position + Vector3.UP * 0.85 + Vector3.RIGHT * 0.3
			marker.quaternion = Quaternion(Vector3.UP, front_normal)

func panel_capture_efficiency(panel: Node3D) -> float:
	var normal := (panel.global_basis.orthonormalized() * PANEL_SURFACE_NORMAL).normalized()
	var light_direction := (sun.global_position - panel.global_position).normalized()
	return clampf(normal.dot(light_direction), 0.0, 1.0)

func _correct_lane_for_current_sun(record: Dictionary = {}) -> int:
	if not record.is_empty():
		return int(record.get("correct_lane", 1))
	for gate in panel_gates:
		if not bool(gate.get("resolved", false)):
			return int(gate.get("correct_lane", 1))
	return 1

func _tint_model(model_root: Node3D, material: StandardMaterial3D) -> void:
	if model_root is MeshInstance3D:
		(model_root as MeshInstance3D).material_override = material
	for child in model_root.find_children("*", "MeshInstance3D", true, false):
		(child as MeshInstance3D).material_override = material

func _nearest_lane(x_position: float) -> int:
	var nearest := 0
	var nearest_distance := INF
	for lane_index in range(LANES.size()):
		var lane_distance := absf(x_position - LANES[lane_index])
		if lane_distance < nearest_distance:
			nearest_distance = lane_distance
			nearest = lane_index
	return nearest

func _material(color: Color, glowing: bool) -> StandardMaterial3D:
	return VISUAL_STYLE.material(color, glowing)

func _draw_action_cue(_layer: Control, kind: StringName, _from: Vector2, _to: Vector2, t: float, alpha: float, _amount: float) -> void:
	var tint := Color(1.0, 1.0, 1.0, alpha)
	if kind == &"dust":
		for i in 9:
			var d := (-1.0 if i%2 else 1.0) * (7.0 + t * (11+i*3))
			var p := _from.lerp(_to,t) + Vector2(d,-sin(PI*t)*(4+i%4*2))
			action_fx.draw_circle(p,(1.6 + i%3) * (1.0+t),Color("ecd7ae",alpha*_amount*0.63*(1.0-t)))
		return
	if kind == &"sun_shift":
		var previous := (sun_position_index - 1 + SUN_POSITIONS.size()) % SUN_POSITIONS.size()
		var a := action_fx.project(SUN_POSITIONS[previous])
		var b := action_fx.project(sun.global_position)
		if a.distance_to(b) > 3:
			var direction := a.direction_to(b)
			var length := minf(52.0, a.distance_to(b))
			action_fx.stroke([b - direction * length, b - direction * 3], Color("ffd172") * tint, 3.5)
		return
	var panel := action_fx.project(struck_panel)
	if kind == &"capture":
		var glint := panel.direction_to(action_fx.project(reflected))
		action_fx.stroke([panel + glint*3.0, panel + glint*22.0*(1.0-t)],Color("ffeda8") * tint,1.6)
	if kind == &"impact":
		var radius := (9.0 + 25.0 * t)
		for i in range(5):
			var axis := Vector2.from_angle(-PI + 0.24 + i * 0.64)
			action_fx.stroke([panel + axis * radius, panel + axis * (radius + 9.0)], Color("ffab73") * tint, 3.8)
		return
	var ray := panel.direction_to(action_fx.project(sun.global_position))
	var side := ray.orthogonal()
	var gold := Color("ffd04f") * tint
	# Parallel light rays converge on the judged panel. A glancing ray leaves
	# sideways, while a successful capture carries charge back to the runner.
	for i in range(-1, 2):
		var offset := side * float(i) * 7.0
		var head := maxf(0, 1.0 - t * 3.0)
		var tail := maxf(0, 1.0 - t * 2.1)
		if tail > 0.0:
			action_fx.stroke([panel + offset + ray * (8.0 + 100.0 * tail), panel + offset + ray * (3.0 + 77.0 * head)], gold, 3.0)
	if kind == &"glance":
		var direction := panel.direction_to(action_fx.project(reflected))
		var p := panel + direction * (12.0 + t * 35.0)
		action_fx.stroke([p - direction * 22.0, p], Color("ff986d") * tint, 4.2)
		return
	var radius := (12.0 + 15.0 * ease(t, 0.4))
	for i in range(8):
		var v := Vector2.from_angle(TAU * i / 8.0) * Vector2(1.0,0.42)
		action_fx.stroke([panel + v * radius, panel + v * (radius + (1.0 - t) * 14.0)], gold, 2.8)
	var receiver := action_fx.project(hero_body.global_position + Vector3.UP * 0.32)
	var peak := panel.lerp(receiver, 0.5) + Vector2(41, -16)
	for i in range(3):
		var u := clampf(t * 1.65 - 0.22 - 0.115 * i, 0, 1)
		if u > 0 and u < 1:
			var trail := maxf(0, u - 0.14)
			var a := panel.lerp(peak, trail).lerp(peak.lerp(receiver, trail), trail)
			var b := panel.lerp(peak, u).lerp(peak.lerp(receiver, u), u)
			action_fx.stroke([a, b], Color("9affc7") * tint, 4.2)
			action_fx.spark(b, 8.0, Color("fff6a0") * tint)
