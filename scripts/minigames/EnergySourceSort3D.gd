extends SubViewportContainer
class_name EnergySourceSort3D

## 햇빛·바람·흐르는 물은 다시 얻고, 화석연료는 캐서 쓰는 자원임을
## 두 배송장 사이를 실제로 달리며 분류하는 30초짜리 3D 아케이드입니다.

signal arcade_event(points: int, success: bool, message: String, count_correct: bool)

const MINIGAME_INPUT = preload("res://scripts/minigames/MiniGameInput.gd")
const PLAYER_PAWN = preload("res://scripts/player/PlayerPawn.gd")
const VISUAL_STYLE = preload("res://scripts/minigames/MiniGameVisualStyle.gd")
const MotionLayer = preload("res://scripts/minigames/ArcadeMotionLayer.gd")
var motion := MotionLayer.new()
const CARGO_CARD = preload("res://assets/open_source/kenney_adventure/panel_brown.webp")
const GARDEN_TREE = preload("res://assets/models/village/broadleaf.glb")
const HOPPER = preload("res://assets/models/arcade/hopper.glb")
const AMBER_ENAMEL = preload("res://assets/shaders/sorting_bin_amber.gdshader")
const GARDEN_BUSH = preload("res://assets/third_party/kenney/solar_dash/plant_bushLarge.glb")
const COAL_ROCK = preload("res://assets/third_party/kenney/solar_dash/rock_largeA.glb")
const SOURCES := [
	{"name": "햇빛", "kind": 0, "shape": "sun", "reason": "햇빛은 다음 날에도 다시 비춰요."},
	{"name": "바람", "kind": 0, "shape": "wind", "reason": "바람은 자연에서 다시 불어요."},
	{"name": "흐르는 물", "kind": 0, "shape": "water", "reason": "물은 자연에서 순환하며 다시 흘러요."},
	{"name": "석탄", "kind": 1, "shape": "coal", "reason": "석탄은 생기는 데 아주 오래 걸려요. 쓰는 만큼 곧 다시 생기지 않아요."},
	{"name": "석유", "kind": 1, "shape": "oil", "reason": "석유는 생기는 데 아주 오래 걸려요. 쓰는 만큼 곧 다시 생기지 않아요."},
	{"name": "천연가스", "kind": 1, "shape": "gas", "reason": "천연가스는 생기는 데 아주 오래 걸려요. 쓰는 만큼 곧 다시 생기지 않아요."},
]
const RUN_SPEED := 7.0
const DROP_SECONDS := 0.47
const BOUNCE_SECONDS := 0.29
const DELIVERY_X := 4.25
const CORRECT_POINTS := 90
const WRONG_PENALTY := 30

var viewport: SubViewport
var world: Node3D
var hero: Node3D
var icon_anchor: Node3D
var source_shape: Node3D
var flying_source: Node3D
var flight_origin := Vector3.ZERO
var flight_destination := Vector3.ZERO
var flight_age := 0.0
var flight_rejected := false
var carried_name: Label3D
var hand_link: MeshInstance3D
var carry_direction := 1.0
var speed := 0.0
var lift_age := 0.0
var return_age := 0.0
var lift: Node3D
var cradle: Node3D
var trees: Array[Node3D] = []
var left_light: MeshInstance3D
var right_light: MeshInstance3D
var item_label: Label
var hint_label: Label
var round_label: Label
var flash: ColorRect
var rng_seed := 0
var item_step := 0
var current_source: Dictionary = {}
var hero_x := 0.0
var visual_time := 0.0
var cooldown := 0.0
var waiting_for_release := false
var waiting_direction := 0
var returning_to_center := false
var answer_labels: Array[Label] = []
var retrying_item := false
var running := false
var flash_remaining := 0.0
var left_material: StandardMaterial3D
var right_material: StandardMaterial3D
var idle_light_material: StandardMaterial3D

func _init() -> void:
	add_child(motion)

func _ready() -> void:
	stretch = true
	custom_minimum_size = Vector2(0, 286)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_world()
	motion.attach(self, world, _draw_parcel_motion)
	if not motion.reduced: viewport.get_node("ArcadeHorizon").get_child(0).breeze = 9.0
	_build_overlay()
	set_process(true)

func setup(player_data: Dictionary, game_seed: int) -> void:
	motion.clear()
	flying_source.hide()
	cradle.hide()
	rng_seed = game_seed
	item_step = 0
	hero_x = 0.0
	carry_direction = 1.0
	speed = 0.0
	lift_age = 0.0
	return_age = 0.0
	left_light.material_override = idle_light_material
	right_light.material_override = idle_light_material
	visual_time = 0.0
	cooldown = 0.0
	waiting_for_release = false
	waiting_direction = 0
	returning_to_center = false
	retrying_item = false
	flash_remaining = 0.0
	icon_anchor.visible = true
	icon_anchor.scale = Vector3.ONE
	hand_link.show()
	_spawn_hero(player_data)
	_next_item()
	_update_carried_source()
	running = true

func tutorial_demo_step(demo_time: float) -> Dictionary:
	if item_step >= 4:
		return {"keys": [], "hint": "햇빛과 바람처럼 다시 얻는 에너지원과, 쓰면 줄어드는 연료를 나눴어요.", "done": demo_time >= 12.5}
	if returning_to_center:
		return {"keys": [], "hint": "물건을 내려놓았어요. 손을 떼면 캐릭터가 가운데로 돌아와요."}
	if demo_time < 1.8 + 2.8 * item_step:
		return {"keys": [], "hint": str(current_source["reason"])}
	var renewable := int(current_source["kind"]) == 0
	return {"keys": [KEY_A if renewable else KEY_D],
		"hint": "%s → %s 통에 닿을 때까지 이동해요." % [current_source["name"], "왼쪽 ‘다시 얻는 곳’" if renewable else "오른쪽 ‘꺼내 쓰는 곳’"]}

func set_running(value: bool) -> void:
	running = value
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if value else SubViewport.UPDATE_DISABLED
	if is_instance_valid(hero):
		hero.call("_set_avatar_animation_state", false)

static func source_for_step(game_seed: int, step: int) -> Dictionary:
	# 6종을 한 번씩 보여준 뒤 다음 묶음을 섞어 모든 원천을 고르게 만납니다.
	var bag: Array[int] = [0, 1, 2, 3, 4, 5]
	var source_rng := RandomNumberGenerator.new()
	source_rng.seed = game_seed + int(step / SOURCES.size()) * 65537
	for index in range(bag.size() - 1, 0, -1):
		var other := source_rng.randi_range(0, index)
		var saved := bag[index]
		bag[index] = bag[other]
		bag[other] = saved
	return SOURCES[bag[posmod(step, bag.size())]]

func _build_world() -> void:
	viewport = SubViewport.new()
	viewport.name = "EnergySourceSortViewport"
	viewport.size = Vector2i(960, 286)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.handle_input_locally = false
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_2X
	add_child(viewport)
	world = Node3D.new()
	viewport.add_child(world)
	VISUAL_STYLE.add_environment(world)
	VISUAL_STYLE.add_key_light(world, Vector3(-48, -24, 0))
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	VISUAL_STYLE.frame_course(viewport, camera, 5.85, 13.5)
	camera.position = Vector3(0, 5.0, 12.0)
	camera.current = true
	world.add_child(camera)
	camera.look_at(Vector3(0, 1.25, 0), Vector3.UP)
	left_material = _material(Color("70e8ac"), true)
	right_material = _material(Color("e8b779"), true)
	idle_light_material = _material(Color("718590"), false)
	_box("SortingFloor", world, Vector3(0, -0.17, 0), Vector3(29.0, 0.35, 10.0), VISUAL_STYLE.FIELD)
	_build_learning_garden()
	_box("Runway", world, Vector3(0, 0.02, 1.2), Vector3(12.4, 0.07, 2.0), VISUAL_STYLE.CREAM)
	for mark in range(-3, 4):
		_box("RunwayDash%d" % mark, world, Vector3(float(mark) * 1.1, 0.065, 1.2), Vector3(0.4, 0.03, 0.08), Color("f8f6d9"), true)
	_make_bin(-4.65, Color("62a998"), 0)
	_make_bin(4.65, Color("bc9675"), 1)
	_box("CenterPickup", world, Vector3(0, 0.09, 0.0), Vector3(1.6, 0.13, 1.15), Color("edf6a8"), true)
	for edge in [-1,1]:
		_box("CourseTrim", world, Vector3(0,0.054,1.2+edge*0.95), Vector3(12.4,0.028,0.065), Color("bd986c"))
		for i in 3:
			var arrow := _box("LaneArrow",world,Vector3(edge*(2.4+i*0.48),0.070,1.99),Vector3(0.14,0.015,0.14),Color("fffcdb"),true)
			arrow.rotation.y = PI/4.0
		VISUAL_STYLE.shade(world, Vector3(edge*4.8,0.16,-0.53),Vector2(3.15,2.12))
		for j in 4:
			var hedge := GARDEN_BUSH.instantiate() as Node3D
			hedge.position = Vector3(edge*(6.35 + 0.9*j),0.03,2.75+cos(2.4*j)*0.36)
			hedge.scale = Vector3.ONE * (5.0 + j)
			world.add_child(hedge)
			VISUAL_STYLE.prepare_imported(hedge)
			VISUAL_STYLE.shade(world,hedge.position,Vector2(1.9,1.3))
			_sphere("Daisy",world,hedge.position+Vector3(-0.18,0.42,0.22),0.09,Color("fff5b3") if j%2 else Color("ffb176"))
	cradle = Node3D.new()
	world.add_child(cradle)
	_box("ReceivingPan",cradle,Vector3.ZERO,Vector3(0.68,0.065,0.64),Color("386478"))
	_box("SafetyStripe",cradle,Vector3(0,0.025,0.31),Vector3(0.66,0.04,0.03),Color("ffca59"),true)
	cradle.hide()
	icon_anchor = Node3D.new()
	icon_anchor.name = "CarriedEnergySource"
	world.add_child(icon_anchor)
	lift = Node3D.new()
	world.add_child(lift)
	_box("LiftTable", lift, Vector3.ZERO, Vector3(0.71, 0.07, 0.52), Color("448980"))
	_box("Scissor", lift, Vector3(0,-0.21,0), Vector3(0.12,0.38,0.12), Color("b1bac5"))
	source_shape = Node3D.new()
	source_shape.name = "SourceObject"
	source_shape.position = Vector3(0, 0.132, 0.015)
	source_shape.scale = Vector3.ONE * 0.246
	icon_anchor.add_child(source_shape)
	flying_source = Node3D.new()
	flying_source.name = "SourceInFlight"
	world.add_child(flying_source)
	flying_source.hide()
	carried_name = Label3D.new()
	carried_name.name = "CarriedSourceName"
	carried_name.position = Vector3(0, 1.82, 0)
	carried_name.font_size = 42
	carried_name.pixel_size = 0.0056
	carried_name.outline_size = 5
	carried_name.modulate = Color("fff3ce")
	carried_name.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	carried_name.no_depth_test = true
	carried_name.outline_modulate = Color("173744")
	carried_name.outline_render_priority = 9
	carried_name.render_priority = 10
	world.add_child(carried_name)
	hand_link = _tray(icon_anchor)
	_tray(flying_source)

func _tray(root: Node3D) -> MeshInstance3D:
	var base := _box("Tray", root, Vector3(0,-0.07,0), Vector3(0.5,0.08,0.28), Color("9c5329"))
	_box("Rim", root, Vector3(0,-0.025,0), Vector3(0.51,0.034,0.30), Color("ffc260"))
	for side in [-1,1]:
		_box("Grip", root, Vector3(side*0.23,0,0), Vector3(0.08,0.1,0.28), Color("ffc363"))
	var seal := Sprite3D.new()
	seal.name = "KenneyCargoCard"
	seal.texture = CARGO_CARD
	seal.position = Vector3(0,-0.057,0.153)
	seal.scale = Vector3(0.003,0.0011,0.002)
	root.add_child(seal)
	return base

func _build_learning_garden() -> void:
	# Keep the trees and matte treatment consistent with the solar course.
	# All decoration stays behind the playable delivery line.
	_box("GardenBackCurb", world, Vector3(0, 0.07, -2.65), Vector3(14.0, 0.18, 0.20), VISUAL_STYLE.CREAM)
	for index in range(5):
		var tree := GARDEN_TREE.instantiate() as Node3D
		tree.name = "GardenTree%d" % index
		tree.position = Vector3(-6.4 + float(index) * 3.2, 0.01, -3.0)
		tree.scale = Vector3.ONE * (0.60 if index % 2 == 0 else 0.46)
		world.add_child(tree)
		trees.append(tree)
		VISUAL_STYLE.shade(world,tree.position + Vector3(0.26,0.008,0),Vector2(2.7,1.25))
		for j in 5:
			var blade := _box("Meadow", world, tree.position + Vector3(j * 0.29 - 0.6,0.08,0.5), Vector3(0.052,0.15,0.034), Color("9cca65"))
			blade.rotation.z = sin(j * 4.5) * 0.48
		VISUAL_STYLE.prepare_imported(tree)
	for side in [-1.0, 1.0]:
		var shrub := GARDEN_BUSH.instantiate() as Node3D
		shrub.name = "KenneyGardenShrub"
		shrub.position = Vector3(side * 6.5, 0.04, -0.8)
		shrub.scale = Vector3.ONE * 0.7
		world.add_child(shrub)
		VISUAL_STYLE.prepare_imported(shrub)
		_box("StationPlinth", world, Vector3(side * 4.65, 0.06, -0.35), Vector3(2.7, 0.18, 2.2), VISUAL_STYLE.CREAM)
		_box("DeliveryLaneEdge", world, Vector3(side * 2.6, 0.075, 0.24), Vector3(3.5, 0.025, 0.07), Color("b8c9ad"))

func _make_bin(x: float, color: Color, index: int) -> void:
	var hopper := VISUAL_STYLE.place_prop(world, HOPPER, Vector3(x, 0.02, -0.65), Vector3(2.35, 1.60, 1.60))
	if index == 1:
		var shells := hopper.find_children("*", "MeshInstance3D", true, false)
		if hopper is MeshInstance3D:
			shells.append(hopper)
		for shell: MeshInstance3D in shells:
			for surface in range(shell.mesh.get_surface_count()):
				var coat := ShaderMaterial.new()
				coat.shader = AMBER_ENAMEL
				var original := shell.get_active_material(surface) as BaseMaterial3D
				coat.set_shader_parameter("enamel", original.albedo_texture)
				shell.set_surface_override_material(surface, coat)
	_box("CategoryStripe%d" % index, world, Vector3(x, 0.48, 0.16), Vector3(1.15, 0.10, 0.035), color, true)
	var lamp := _sphere("DeliveryLamp%d" % index, world, Vector3(x, 2.15, 0.0), 0.20, Color("718590"))
	if index == 0:
		left_light = lamp
	else:
		right_light = lamp
	var label := Label3D.new()
	label.position = Vector3(x, 1.18, 0.17)
	label.text = "다시 얻어요" if index == 0 else "곧 다시 안 생겨요"
	label.font_size = 44
	label.pixel_size = 0.008
	label.outline_size = 5
	label.modulate = Color("f5f4e2")
	label.outline_modulate = VISUAL_STYLE.INK
	label.no_depth_test = true
	world.add_child(label)

func _spawn_hero(player_data: Dictionary) -> void:
	if is_instance_valid(hero):
		hero.queue_free()
	hero = PLAYER_PAWN.new()
	world.add_child(hero)
	var hero_data := player_data.duplicate(true)
	hero_data["index"] = 0
	hero.call("setup_arcade_player", hero_data, PLAYER_PAWN.ArcadePose.SIDE)
	hero.scale = Vector3.ONE * 2.48
	hero.use_arcade_rig()
	hero.rig.parcel = icon_anchor
	hero.rig.support = lift
	hero.rig.clearance = 0.145
	hero.position = Vector3(0, 0.10, 1.45)
	if hero.shadow_mesh:
		hero.shadow_mesh.visible = true
	VISUAL_STYLE.update_contact_shadow(hero, 0.10, 0.0)
	hero.call("_set_avatar_animation_state", false)
	VISUAL_STYLE.style_hero(hero)

func _build_overlay() -> void:
	item_label = _overlay_label(Vector2(330, 7), Vector2(630, 48), "이번 에너지는?", Color("fff1a5"), 28)
	round_label = _overlay_label(Vector2(340, 45), Vector2(620, 72), "배송 1번째", Color("e7f8ff"), 17)
	_overlay_label(Vector2(10, 96), Vector2(345, 127), "← 자연에서 다시 얻어요", Color("b6ffcb"), 20)
	answer_labels.append(_overlay_label(Vector2(18, 124), Vector2(338, 148), "햇빛 · 바람 · 흐르는 물", Color("e7fff1"), 16))
	_overlay_label(Vector2(615, 96), Vector2(950, 127), "곧 다시 생기지 않아요 →", Color("ffe0b2"), 20)
	answer_labels.append(_overlay_label(Vector2(622, 124), Vector2(942, 148), "석탄 · 석유 · 천연가스", Color("fff1dc"), 16))
	hint_label = _overlay_label(Vector2(145, 259), Vector2(815, 285), MINIGAME_INPUT.hint("energy_sort", "A/← 왼쪽  ·  D/→ 오른쪽  ·  중앙에서 다음 물건 받기"), Color("fff1a5"), 16)
	hint_label.anchor_top = 1.0
	hint_label.anchor_bottom = 1.0
	hint_label.offset_top = -34.0
	hint_label.offset_bottom = -8.0
	flash = ColorRect.new()
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.color = Color.TRANSPARENT
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(flash)

func _next_item() -> void:
	current_source = source_for_step(rng_seed, item_step).duplicate(true)
	item_label.text = "운반: %s" % current_source["name"]
	round_label.text = "%d번째 물건" % (item_step + 1)
	for label in answer_labels:
		label.visible = item_step < 2
	hint_label.text = MINIGAME_INPUT.hint("energy_sort", "처음 두 물건은 목록을 참고해요 · A/← 왼쪽  D/→ 오른쪽") if item_step < 2 else MINIGAME_INPUT.hint("energy_sort", "금방 다시 얻을 수 있나요? · A/← 왼쪽  D/→ 오른쪽")
	carried_name.text = str(current_source["name"])
	for child in source_shape.get_children():
		source_shape.remove_child(child)
		child.queue_free()
	_build_source_shape(str(current_source["shape"]))
	_update_carried_source()

func _update_carried_source(delta: float = 0.0) -> void:
	if not hero or not hero.rig: return
	var dropping := smoothstep(3.23, DELIVERY_X, absf(hero_x))
	var pickup := 1.0 - smoothstep(0.03, 0.26, lift_age)
	var holding := not returning_to_center or flight_rejected
	var approach := 1.0 - smoothstep(0.0,1.08,absf(hero_x))
	var raised := 1.0 - smoothstep(0.45,2.1,absf(hero_x))
	if not holding:
		icon_anchor.visible = raised > 0.001
		hand_link.visible = icon_anchor.visible
		icon_anchor.rotation.y = carry_direction * 1.13
		icon_anchor.position = Vector3(carry_direction * 0.40,0.18 + raised * 0.445,1.64)
		icon_anchor.scale = Vector3.ONE * maxf(raised,0.01)
	hero.rig.bend = maxf(pickup, dropping) if holding else maxf(approach,1.0 - smoothstep(0.0, 0.16, return_age))
	hero.rig.grip = 1.0 if holding else smoothstep(0.26,1.0,approach)
	hero.rig.lean = absf(speed) * 0.015
	hero.rig.facing = carry_direction * 1.13
	carried_name.visible = holding
	carried_name.position = Vector3(hero_x, 2.05, 1.55)
	var height := pickup if holding else raised
	lift.visible = height > 0.01 and (not holding or absf(hero_x) < 0.35)
	if lift.visible:
		lift.position = Vector3(carry_direction * 0.40, 0.035 + 0.445 * height, 1.64)
	if delta > 0.0:
		for tree in trees:
			tree.rotation.z = 0.0 if motion.reduced else sin(visual_time * 1.65 + tree.position.x) * 0.035

func _build_source_shape(shape: String) -> void:
	match shape:
		"sun":
			_sphere("Sun", source_shape, Vector3.ZERO, 0.37, Color("ffd651"), true)
			for ray in range(8):
				var angle := float(ray) * TAU / 8.0
				var beam := _box("SunRay", source_shape, Vector3(cos(angle) * 0.59, sin(angle) * 0.59, 0), Vector3(0.30, 0.11, 0.10), Color("ffef92"), true)
				beam.rotation.z = angle
		"wind":
			_sphere("WindHub", source_shape, Vector3.ZERO, 0.15, Color("d8faff"))
			for blade in range(3):
				var angle := float(blade) * TAU / 3.0
				var vane := _box("WindBlade", source_shape, Vector3(sin(angle) * 0.39, cos(angle) * 0.39, 0), Vector3(0.16, 0.69, 0.10), Color("f3fcff"), true)
				vane.rotation.z = -angle
		"water":
			var drop := _sphere("WaterDrop", source_shape, Vector3(0, -0.08, 0), 0.36, Color("5dbcf1"), true)
			drop.scale = Vector3(0.9, 1.1, 0.9)
			_cylinder("WaterTip", source_shape, Vector3(0, 0.27, 0), 0.26, 0.42, Color("5dbcf1"))
		"coal":
			var rock := COAL_ROCK.instantiate() as Node3D
			rock.name = "KenneyCoalRock"
			source_shape.add_child(rock)
			var bounds := AABB()
			var found := false
			var meshes := rock.find_children("*", "MeshInstance3D", true, false)
			if rock is MeshInstance3D:
				meshes.append(rock)
			var coal_material := _material(Color("303c46"))
			for mesh_node in meshes:
				var mesh := mesh_node as MeshInstance3D
				var local_bounds: AABB = (rock.global_transform.affine_inverse() * mesh.global_transform) * mesh.mesh.get_aabb()
				bounds = bounds.merge(local_bounds) if found else local_bounds
				found = true
				mesh.material_override = coal_material
			var fit := 0.98 / maxf(0.01, maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z)))
			rock.scale = Vector3.ONE * fit
			rock.position = -bounds.get_center() * fit
		"oil":
			_cylinder("OilBarrel", source_shape, Vector3.ZERO, 0.37, 0.83, Color("333a46"))
			_cylinder("BarrelTop", source_shape, Vector3(0, 0.43, 0), 0.39, 0.08, Color("cd9d61"))
		"gas":
			_cylinder("GasTank", source_shape, Vector3.ZERO, 0.33, 0.85, Color("96b7c4"))
			_sphere("GasFlame", source_shape, Vector3(0, 0.57, 0), 0.18, Color("7edaf7"), true)

func _process(delta: float) -> void:
	motion.advance(delta)
	visual_time += delta
	if is_instance_valid(hero):
		VISUAL_STYLE.update_contact_shadow(hero, 0.10, 0.0)
	flash_remaining = maxf(0.0, flash_remaining - delta)
	if flash_remaining <= 0.0:
		flash.color = Color.TRANSPARENT
	if not is_instance_valid(icon_anchor):
		return
	lift_age += delta
	# Let the last handoff settle during the practice banner without
	# accepting another choice or starting a new scoring action.
	if not running and not returning_to_center:
		_update_carried_source(delta)
		return
	var left_down := MINIGAME_INPUT.is_pressed(KEY_A) or MINIGAME_INPUT.is_pressed(KEY_LEFT)
	var right_down := MINIGAME_INPUT.is_pressed(KEY_D) or MINIGAME_INPUT.is_pressed(KEY_RIGHT)
	var axis := float(int(right_down) - int(left_down))
	# Observe releases during the automatic run back, not just after arrival.
	# Switching to the opposite direction is also a new deliberate choice.
	if waiting_for_release and ((not left_down and not right_down) or (axis != 0.0 and int(axis) != waiting_direction)):
		waiting_for_release = false
	if returning_to_center:
		hint_label.text = "중앙으로 돌아가요 · 다음 물건을 살펴요"
		return_age += delta
		var return_axis := -signf(hero_x)
		if return_age > 0.065: carry_direction = return_axis
		var old := hero_x
		var back := minf(RUN_SPEED, minf(return_age * 53.0, sqrt(100.0 * absf(hero_x))))
		hero_x = move_toward(hero_x, 0.0, back * delta)
		hero.position.x = hero_x
		hero.present_arcade_step(0.0 if absf(hero_x) < 0.14 else hero_x - old)
		speed = return_axis * back
		if is_zero_approx(hero_x):
			returning_to_center = false
			flying_source.hide()
			cradle.hide()
			icon_anchor.visible = true
			icon_anchor.scale = Vector3.ONE
			hand_link.show()
			speed = 0.0
			if not flight_rejected: lift_age = 0.0
			item_label.text = "운반: %s" % current_source["name"]
		_update_carried_source(delta)
		_animate_delivery(delta)
		return
	if cooldown > 0.0:
		cooldown -= delta
		_update_carried_source(delta)
		return
	if waiting_for_release:
		_update_carried_source(delta)
		hint_label.text = "키를 떼고 다시 누르거나, 반대 방향을 눌러요"
		return
	hint_label.text = MINIGAME_INPUT.hint("energy_sort", "금방 다시 얻을 수 있나요? · A/← 왼쪽  D/→ 오른쪽")
	var limit := minf(RUN_SPEED, sqrt(126.0 * (DELIVERY_X - hero_x * axis)))
	speed = move_toward(speed, axis * limit, delta * (82.0 if axis * speed <= 0.0 else 66.0))
	var old_x := hero_x
	hero_x = clampf(hero_x + speed * delta, -DELIVERY_X, DELIVERY_X)
	if axis != 0.0:
		carry_direction = signf(axis)
		motion.trail(&"dispatch", Vector3(hero_x, 0.23, 1.72), 0.52, 0.31, carry_direction)
	_update_carried_source(delta)
	if is_instance_valid(hero):
		hero.position.x = hero_x
		hero.present_arcade_step(hero_x - old_x)
	if absf(hero_x) >= DELIVERY_X:
		_deliver(0 if hero_x < 0.0 else 1)

func _deliver(bin_kind: int) -> void:
	var correct := bin_kind == int(current_source["kind"])
	var parcel_kind := &"renew" if bin_kind == 0 else &"finite"
	var bin_x := -4.65 if bin_kind == 0 else 4.65
	flight_destination = Vector3(bin_x, 1.60, -0.54)
	flight_origin = icon_anchor.position
	flight_rejected = not correct
	flight_age = 0.0
	return_age = 0.0
	hero.rig.mood = 1.0 if correct else -1.0
	if correct:
		for old_shape in flying_source.get_children():
			if old_shape.name == "SourceObject":
				flying_source.remove_child(old_shape)
				old_shape.queue_free()
		flying_source.transform = icon_anchor.transform
		source_shape.reparent(flying_source, false)
		source_shape = Node3D.new()
		source_shape.name = "SourceObject"
		source_shape.transform = flying_source.get_node("SourceObject").transform
		icon_anchor.add_child(source_shape)
		flying_source.show()
		cradle.scale = Vector3.ONE
		cradle.position = flight_origin - Vector3.UP * 0.142
		cradle.show()
	else:
		flying_source.hide()
		cradle.hide()
		flight_destination = flight_origin
	motion.mark(parcel_kind if correct else &"return", flight_origin, flight_destination, 2.0 * (DROP_SECONDS if correct else BOUNCE_SECONDS))
	motion.last_trail = Vector3.INF
	var message := "%s → %s · %s" % [current_source["name"], "다시 얻는 곳" if bin_kind == 0 else "꺼내 쓰는 곳", current_source["reason"]]
	# Keep a wrong item for another try; copying its answer earns no new prize.
	var earned := CORRECT_POINTS if correct and not retrying_item else 0
	arcade_event.emit(earned if correct else WRONG_PENALTY, correct, message + (" 다시 골라 보세요." if not correct else ""), correct and not retrying_item)
	left_light.material_override = left_material if bin_kind == 0 and correct else idle_light_material
	right_light.material_override = right_material if bin_kind == 1 and correct else idle_light_material
	flash.color = Color(Color("62ed9b") if correct else Color("f07163"), VISUAL_STYLE.SUCCESS_FLASH_ALPHA if correct else VISUAL_STYLE.WARNING_FLASH_ALPHA)
	flash_remaining = 0.22
	returning_to_center = true
	icon_anchor.visible = not correct
	hand_link.visible = not correct
	carried_name.visible = not correct
	hero.rig.grip = 0.0 if correct else 1.0
	if correct:
		item_step += 1
		retrying_item = false
		_next_item()
	else:
		retrying_item = true
	item_label.text = "배송 완료 · 중앙으로 돌아가요" if correct else "다시 생각하며 중앙으로 돌아가요"
	cooldown = 0.20
	waiting_for_release = true
	waiting_direction = -1 if bin_kind == 0 else 1

func _animate_delivery(delta: float) -> void:
	if not flying_source.visible: return
	flight_age += delta
	var t := clampf(flight_age / DROP_SECONDS, 0, 1)
	var progress := smoothstep(0.0, 0.80, t)
	flying_source.position = flight_origin.lerp(flight_destination, progress)
	flying_source.position.y += sin(progress * PI) * 0.75
	var sink := smoothstep(0.74,1.0,t)
	flying_source.position.y -= 0.67 * sink
	flying_source.scale = Vector3.ONE * (1.0 - 0.98 * sink)
	cradle.scale = flying_source.scale
	cradle.position = flying_source.position - Vector3.UP * 0.142
	if t >= 1.0:
		flying_source.hide()
		cradle.hide()

func _draw_parcel_motion(ink: MotionLayer, kind: StringName, a: Vector2, b: Vector2, t: float, alpha: float, amount: float) -> void:
	if kind == &"dispatch":
		var tail := a.lerp(b, t * 0.5)
		ink.stroke([tail - Vector2.RIGHT * amount * 5, tail], Color(Color("ffe1a2"), alpha * 0.72), 2)
		return
	var hue := Color("87efc3") if kind == &"renew" else Color("ffce8b")
	if kind == &"return": hue = Color("ff9979")
	hue.a = alpha
	if t < 0.5 and not ink.reduced:
		var tip := ink.project(icon_anchor.global_position if kind == &"return" else flying_source.global_position)
		var start := tip + (a - tip).normalized() * 15
		ink.stroke([start, tip.lerp(start, 0.40)], Color(hue, alpha * 0.72), 2)
		return
	var settle := clampf((t - 0.5) / 0.38, 0.0, 1.0)
	if kind != &"return": ink.plume(b,settle,hue,&"confetti")
	if kind == &"renew":
		for start in [0.0, PI]:
			var arc := PackedVector2Array()
			for i in range(11):
				arc.append(b + Vector2.from_angle(start + settle * 0.65 + float(i) * 0.21) * 13)
			ink.stroke(arc, hue)
			var end := arc[-1]
			var back := (arc[-2] - end).normalized()
			ink.stroke([end + back.rotated(0.55) * 5, end, end + back.rotated(-0.55) * 5], hue, 2)
	elif kind == &"finite":
		for i in range(3):
			var strip := b + Vector2(0, 7 - i * 4 - (1 - settle) * i * 3)
			ink.stroke([strip - Vector2(9-i, 0), strip + Vector2(9-i, 0)], hue, 2.4)
	else:
		var side := -signf(b.x)
		var center := b + Vector2.UP * 11
		ink.stroke([center + Vector2(side * 7, -5), center, center + Vector2(side * 7, 5)], hue)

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

func _cylinder(node_name: String, parent: Node3D, where: Vector3, radius: float, height: float, color: Color) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius * 0.7
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = where
	instance.material_override = _material(color, false)
	parent.add_child(instance)
	return instance

func _material(color: Color, glowing: bool = false) -> StandardMaterial3D:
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
