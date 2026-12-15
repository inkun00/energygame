extends RefCounted
class_name MiniGameVisualStyle

## Shared low-cost art setup and visual-only contact helpers. Scoring colours,
## textures, collision shapes and weather stay game-owned.
const SKY := Color("88b3ad")
const NIGHT_SKY := Color("244650")
const FIELD := Color("769c83")
const CREAM := Color("ded2b9")
const WALL := Color("d9ddca")
const TEAL := Color("447c79")
const ROAD := Color("3b5d60")
const STONE := Color("92aaa2")
const INK := Color("203c43")
const MATTE_ROUGHNESS := 0.86
const SOFT_SPECULAR := 0.22
const SIGNAL_EMISSION := 0.34
const HERO_TINT := Color("f8f6ed")
const ADAPTED_MATERIAL_META := &"energy_arcade_adapted"
const SUCCESS_FLASH_ALPHA := 0.12
const WARNING_FLASH_ALPHA := 0.14

static var _imported_materials: Dictionary = {}

## Preserve the authored vertical framing on wide screens. When the arena
## narrows, keep both ends of the playable course in view, even after rotation.
static func frame_course(view: SubViewport, camera: Camera3D, height: float, width: float) -> void:
	var fit := func() -> void:
		camera.size = maxf(height, width * view.size.y / maxf(view.size.x, 1.0))
	view.size_changed.connect(fit)
	fit.call()

static func place_prop(parent: Node3D, scene: PackedScene, ground: Vector3, size: Vector3) -> Node3D:
	var prop := scene.instantiate() as Node3D
	prop.position = ground
	prop.scale = size
	parent.add_child(prop)
	prepare_imported(prop)
	return prop

## Grounded penumbra for fixed props, without extra shadow-map passes.
static var shade_material: StandardMaterial3D

static func shade(parent: Node3D, at: Vector3, size: Vector2) -> MeshInstance3D:
	if not shade_material:
		var ramp := Gradient.new()
		ramp.offsets = PackedFloat32Array([0.0, 0.54, 1.0])
		ramp.colors = PackedColorArray([Color("102d4085"), Color("10273954"), Color("12273500")])
		var tex := GradientTexture2D.new()
		tex.gradient = ramp
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5,0.5)
		tex.fill_to = Vector2(0.5,0)
		tex.width = 96
		tex.height = 96
		shade_material = StandardMaterial3D.new()
		shade_material.albedo_texture = tex
		shade_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		shade_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var shadow := MeshInstance3D.new()
	shadow.name = "Penumbra"
	var plane := PlaneMesh.new()
	plane.size = size
	shadow.mesh = plane
	shadow.material_override = shade_material
	shadow.position = at
	parent.add_child(shadow)
	return shadow

static func block(parent: Node3D, at: Vector3, dimensions: Vector3, paint: Color, lit := false) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = dimensions
	instance.mesh = box
	instance.position = at
	instance.material_override = material(paint, lit)
	parent.add_child(instance)
	return instance

static func console(world: Node3D, hero: Node3D) -> Node3D:
	var desk := Node3D.new()
	world.add_child(desk)
	var unit := hero.scale.x
	desk.position = hero.position + Vector3(0.205,0.243,-0.065) * unit
	desk.scale = Vector3.ONE * unit
	desk.rotation.y = -0.70
	block(desk, Vector3(0,-0.138,0),Vector3(0.23,0.25,0.11),Color("224663"))
	var face := block(desk,Vector3.ZERO,Vector3(0.54,0.068,0.21),Color("385e70"))
	face.rotation.x = 0.27
	for i in range(5):
		var x: float = [-0.116,0.069,0.133,0.197,-0.016][i]
		block(desk,Vector3(x,0.043,0.043),Vector3(0.054,0.025,0.058),Color("87e2e2") if i < 4 else Color("ffbc56"),true)
	hero.use_arcade_rig()
	hero.rig.controls = desk
	return desk

static func operate(hero: Node3D, desk: Node3D, axis: float, delta: float, reduced: bool) -> void:
	hero.present_operator(axis, delta, reduced)
	hero.rig.facing = 1.92 + axis * 0.12
	var active := not is_zero_approx(axis)
	hero.rig.reach_weight = move_toward(hero.rig.reach_weight, 1.0 if active else 0.0, delta * 8.0)
	hero.rig.pressure.x = move_toward(hero.rig.pressure.x,1.0 if axis > 0 else 0.0,delta*10.0)
	hero.rig.pressure.y = move_toward(hero.rig.pressure.y,1.0 if axis < 0 else 0.0,delta*10.0)
	hero.rig.lean = hero.rig.reach_weight * 0.20
	for i in range(5):
		var button := desk.get_child(2+i) as Node3D
		var press: bool = active and hero.rig.pressure[0 if axis>0 else 1] > 0.82 and i == (4 if axis>0 else 0)
		button.position.y = move_toward(button.position.y,0.036 if press else 0.043,delta*0.29)

static func add_environment(world: Node3D, profile: String = "day") -> WorldEnvironment:
	var node := WorldEnvironment.new()
	node.name = "ArcadeEnvironment"
	var environment := Environment.new()
	environment.background_mode = Environment.BG_CANVAS
	environment.background_canvas_max_layer = -1
	var layer := CanvasLayer.new()
	layer.name = "ArcadeHorizon"
	layer.layer = -10
	world.get_viewport().add_child(layer)
	var horizon := preload("res://scripts/minigames/ArcadeHorizon.gd").new()
	horizon.scene = world.get_viewport().get_parent().get_script().get_global_name()
	horizon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(horizon)
	horizon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	environment.background_color = NIGHT_SKY if profile == "night" else SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("e5eee2")
	environment.ambient_light_energy = 0.62 if profile == "night" else 0.56
	# Linear tone mapping is shared by native and the Compatibility web renderer.
	# Restrained light energy keeps cream/white asset surfaces from clipping.
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	environment.glow_enabled = false
	environment.ssao_enabled = false
	environment.ssil_enabled = false
	environment.sdfgi_enabled = false
	environment.fog_enabled = false
	node.environment = environment
	world.add_child(node)
	return node

static func add_key_light(world: Node3D, rotation_value: Vector3, profile: String = "day") -> DirectionalLight3D:
	var light := DirectionalLight3D.new()
	light.name = "ArcadeKeyLight"
	light.rotation_degrees = rotation_value
	light.light_color = Color("fff0da")
	light.light_energy = 0.72 if profile == "indoor" else (0.68 if profile == "night" else 0.82)
	# Existing pawn contact shadows provide grounding without a shadow-map pass.
	light.shadow_enabled = false
	world.add_child(light)
	return light

static func surface_color(color: Color) -> Color:
	# Only pale, near-neutral surfaces change. Red hazards, green successes,
	# water blue, sun yellow and source-category colours retain their hue.
	if color.s < 0.18 and color.v > 0.82:
		var softened := color.lerp(CREAM, 0.18)
		softened.a = color.a
		return softened
	return color

static func material(color: Color, glowing: bool = false) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_color = surface_color(color)
	result.roughness = MATTE_ROUGHNESS
	result.metallic_specular = SOFT_SPECULAR
	if color.a < 1.0:
		result.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if glowing:
		result.emission_enabled = true
		result.emission = Color(color.r, color.g, color.b)
		result.emission_energy_multiplier = SIGNAL_EMISSION
	return result

static func prepare_imported(model: Node3D) -> void:
	# Duplicate/cache surface overrides, never alter shared imported resources.
	var meshes: Array[Node] = []
	if model is MeshInstance3D:
		meshes.append(model)
	meshes.append_array(model.find_children("*", "MeshInstance3D", true, false))
	for mesh_node in meshes:
		var mesh := mesh_node as MeshInstance3D
		if mesh.mesh == null:
			continue
		for index in range(mesh.mesh.get_surface_count()):
			var source := mesh.get_active_material(index)
			if not source is StandardMaterial3D:
				continue
			if source.get_meta(ADAPTED_MATERIAL_META, false):
				continue
			# Only shared imported resources belong in the shared cache. A tinted
			# per-device duplicate has no resource path and dies with that device;
			# caching its instance ID retained a new material on every house lap.
			var key := source.resource_path
			var cacheable := not key.is_empty() and key.begins_with("res://")
			var adapted: StandardMaterial3D = _imported_materials.get(key) if cacheable else null
			if adapted == null:
				adapted = source.duplicate() as StandardMaterial3D
				adapted.albedo_color = surface_color(adapted.albedo_color)
				adapted.roughness = maxf(adapted.roughness, MATTE_ROUGHNESS)
				adapted.metallic_specular = minf(adapted.metallic_specular, SOFT_SPECULAR)
				if adapted.emission_enabled:
					adapted.emission_energy_multiplier = minf(adapted.emission_energy_multiplier, SIGNAL_EMISSION)
				adapted.set_meta(ADAPTED_MATERIAL_META, true)
				if cacheable:
					_imported_materials[key] = adapted
			mesh.set_surface_override_material(index, adapted)

static func style_hero(hero: Node3D) -> void:
	var avatar: Variant = hero.get("avatar_sprite")
	if avatar is Sprite3D:
		avatar.modulate = HERO_TINT

static func update_contact_shadow(hero: Node3D, surface_world_y: float, lift_world: float) -> void:
	if not is_instance_valid(hero) or not hero.has_method("_update_ground_shadow"):
		return
	# Pawn's established method takes a height in its parent's coordinate space.
	# Mini-games magnify the pawn and sometimes parent it to a physics body, so
	# feeding raw world height sent the local shadow underground (or into the air).
	var vertical_scale := maxf(absf(hero.global_basis.get_scale().y), 0.001)
	hero.call("set_arcade_lift", maxf(0.0, lift_world))
	var local_surface := hero.position.y + (surface_world_y - hero.global_position.y) / vertical_scale
	hero.call("_update_ground_shadow", local_surface, maxf(0.0, lift_world) / vertical_scale)
	var shadow: Variant = hero.get("shadow_mesh")
	if shadow is Node3D:
		# A running hero may bank sideways. Its contact mark belongs vertically
		# below it on the horizontal floor, not tilted by that decorative lean.
		shadow.global_position = Vector3(hero.global_position.x, surface_world_y + 0.014 * vertical_scale, hero.global_position.z)
		shadow.global_rotation = Vector3(0.0, hero.global_rotation.y, 0.0)
