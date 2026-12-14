extends Control
class_name VillageEnergyView
## A view of the host's energy snapshot; animations never advance the simulation.

const MapView = preload("res://scripts/ui/VillageMap.gd")
const TrialRules = preload("res://scripts/core/VillageEnergyTrial.gd")
const DISTRICT_POINTS := [Vector2(0.68, 0.42), Vector2(0.76, 0.39), Vector2(0.69, 0.53), Vector2(0.80, 0.51)]
const PLAYER_COLORS := [Color("62d9bc"), Color("7db8ff"), Color("ffb566"), Color("d2a3f4")]

class EnergyOverlay extends Control:
	var energy_view: Control
	func _draw() -> void:
		if is_instance_valid(energy_view): energy_view.draw_energy(self)

var village_map: Control
var overlay: Control
var district_markers: Array[Control] = []
var snapshot: Dictionary = {}
var local_index := 0
var animation_clock := 0.0
var night_blend := 0.0
var has_snapshot := false
var layout_map_rect := Rect2()
var sky_time := 0.0
var marker_boxes: Array[StyleBoxFlat] = []

func _ready() -> void:
	name = "VillageEnergyView"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	village_map = MapView.new()
	village_map.name = "BuiltVillage"
	village_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	village_map.focus_mode = Control.FOCUS_NONE
	add_child(village_map)
	village_map.set_drop_enabled(false)
	overlay = EnergyOverlay.new()
	overlay.energy_view = self
	overlay.name = "EnergyFlow"
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)
	resized.connect(_layout)
	_layout()

func add_district_marker(marker: Control) -> void:
	marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = Color("102d30")
	box.set_corner_radius_all(14)
	box.border_color = PLAYER_COLORS[district_markers.size() % 4].darkened(0.33)
	box.set_border_width_all(1)
	box.border_width_left = 4
	marker_boxes.append(box)
	district_markers.append(marker)
	add_child(marker)
	_layout()

func update_snapshot(value: Dictionary, own_index: int) -> void:
	snapshot = value.duplicate(true)
	local_index = own_index
	if not has_snapshot:
		night_blend = 0.0 if str(snapshot.get("phase", "day")) == "day" else 1.0
		has_snapshot = true
	var built_ids: Array[int] = []
	for project_id in snapshot.get("built_ids", []): built_ids.append(int(project_id))
	# Use the same normalized construction cells and owner badges as the build stage.
	village_map.sync_projects(GameManager.CONSTRUCTION_PROJECTS, built_ids, GameManager.built_project_placements, GameManager.built_project_owners, GameManager.players, GameManager.kingdom_health, false)
	village_map.set_environment_health(GameManager.kingdom_health, false)
	overlay.queue_redraw()

func _layout() -> void:
	if not is_instance_valid(village_map): return
	var side_width := clampf(size.x * 0.18, 148.0, 194.0)
	var available := Vector2(maxf(120.0, size.x - side_width * 2.0 - 20.0), maxf(120.0, size.y))
	var aspect := float(MapView.MAP_TEXTURE.get_width()) / float(MapView.MAP_TEXTURE.get_height())
	var map_size := Vector2(minf(available.x, available.y * aspect), minf(available.y, available.x / aspect))
	layout_map_rect = Rect2((size - map_size) * 0.5, map_size)
	village_map.position = layout_map_rect.position
	# Keep facilities proportional to the terrain on small laptop windows too.
	# The build map uses logical pixels; the whole village scales as one scene.
	village_map.size = Vector2(760.0, 760.0 / aspect)
	village_map.scale = map_size / village_map.size
	for idx in range(district_markers.size()):
		var marker := district_markers[idx]
		marker.size = Vector2(side_width - 28, 100)
		var is_right := idx % 2 == 1
		marker.position = Vector2((size.x - side_width if is_right else 0.0) + 14, maxf(7.0, (size.y * (0.25 if idx < 2 else 0.75)) - 51.0))
	overlay.queue_redraw()

func _process(delta: float) -> void:
	if not is_visible_in_tree() or snapshot.is_empty(): return
	if str(snapshot.get("phase", "")) != "complete": animation_clock += delta
	sky_time += delta
	var target := 0.0 if str(snapshot.get("phase", "day")) == "day" else 1.0
	night_blend = move_toward(night_blend, target, delta * 1.8)
	var daylight: Color = {"cloud":Color("d0e1f9"), "heat":Color("ffdeb3")}.get(snapshot.get("profile", {}).get("weather", ""), Color.WHITE)
	village_map.modulate = daylight.lerp(Color("586ca5"), night_blend * 0.84)
	overlay.queue_redraw()

func _project_point(project_id: int) -> Vector2:
	var visual: Control = village_map.placed_project_nodes.get(project_id)
	if is_instance_valid(visual):
		return village_map.position + (visual.position + MapView.BUILDING_SIZE * 0.5) * village_map.scale
	return layout_map_rect.position + layout_map_rect.size * Vector2(0.5, 0.48)

func _point(normalized: Vector2) -> Vector2:
	return layout_map_rect.position + layout_map_rect.size * normalized

func _flow(canvas: Control, start: Vector2, finish: Vector2, color: Color, amount: float, bend: float = 0.0) -> void:
	if amount <= 0.001: return
	var middle := (start + finish) * 0.5 + Vector2(0, bend * 2.0)
	var points := PackedVector2Array()
	for i in 13: points.append(start.bezier_interpolate(middle, middle, finish, i / 12.0))
	canvas.draw_polyline(points, Color("112436ca"), 5.0, true)
	canvas.draw_polyline(points, Color(color, 0.82), 1.8, true)
	if str(snapshot.get("phase", "")) == "complete": return
	var speed := 0.36 + 0.09 * minf(amount, 3)
	for index in 3:
		var t := fposmod(animation_clock * speed + index / 3.0, 1.0)
		var p := start.bezier_interpolate(middle, middle, finish, t)
		_glow(canvas, p, 9, color, 0.17)
		canvas.draw_circle(p, 2.4, Color.WHITE, true, -1, true)

func _glow(canvas: Control, p: Vector2, radius: float, tint: Color, strength: float) -> void:
	for i in range(5, 0, -1):
		canvas.draw_circle(p, radius * i / 5.0, Color(tint, strength * (1.1 - 0.14 * i)))

func _draw_sky(canvas: Control, weather: String, day: bool) -> void:
	var sky := layout_map_rect.position + Vector2(33, 32)
	var tint := Color("ffbf6a") if weather == "heat" else Color("ffe69a")
	if not day:
		for i in 24:
			var p := _point(Vector2(0.05 + 0.9 * fposmod(i * 0.386, 1.0), 0.03 + 0.24 * fposmod(i * 0.317, 1.0)))
			var intensity := 0.48 + 0.33 * sin(i * 23 + sky_time * 1.6)
			canvas.draw_circle(p, 1.2, Color(1,0.96,0.79,intensity))
			if i % 4 == 0:
				canvas.draw_line(p - Vector2(0,3), p + Vector2(0,3), Color(1,1,1,intensity))
				canvas.draw_line(p - Vector2(3,0), p + Vector2(3,0), Color(1,1,1,intensity))
		_glow(canvas, sky, 37, Color("a3cdff"), 0.12)
		canvas.draw_circle(sky, 15, Color("e8f4ff"), true, -1, true)
		canvas.draw_circle(sky + Vector2(6,-5), 12, Color("334e73"), true, -1, true)
		return
	_glow(canvas, sky, 35, tint, 0.16)
	canvas.draw_circle(sky, 13, tint, true, -1, true)
	for ray in 10:
		var direction := Vector2.from_angle(ray * TAU / 10 + sky_time * 0.23)
		canvas.draw_line(sky + direction * 17, sky + direction * 23, tint, 2.0, true)
	if weather == "cloud":
		var center := sky + Vector2(6 + 5 * sin(sky_time * 0.85), 8)
		for j in 5:
			canvas.draw_circle(center + Vector2(9 * (j-2), 1), 15 - absf(j-2) * 3, Color("d6e3ef"), true, -1, true)
		canvas.draw_line(center + Vector2(-18, 9), center + Vector2(20,9), Color("afc7d9"), 5, true)
	elif weather in ["wind", "calm"]:
		for i in 3:
			var x := 27 + fposmod((sky_time + i) * (32 if weather == "wind" else 8), 45)
			canvas.draw_line(sky + Vector2(x, 9*i-8), sky + Vector2(x+25, 9*i-8), Color("ccfff7"), 2, true)

func draw_energy(canvas: Control) -> void:
	if snapshot.is_empty() or layout_map_rect.size.x < 1.0: return
	var font := get_theme_default_font()
	var is_day := str(snapshot.get("phase", "day")) == "day"
	var complete := str(snapshot.get("phase", "")) == "complete"
	var hub := _point(Vector2(0.51, 0.47))
	var total_generation := float(snapshot.get("generation", 0.0))
	var energy_color := Color("ffe496")
	var weather := str(snapshot.get("profile", {}).get("weather", "clear"))
	_draw_sky(canvas, weather, is_day)
	for idx in district_markers.size():
		var marker := district_markers[idx]
		canvas.draw_style_box(marker_boxes[idx], Rect2(marker.position - Vector2(13, 6), marker.size + Vector2(25,12)))
	var built: Array = snapshot.get("built_ids", [])
	for project_id in built:
		if not TrialRules.GENERATION.has(int(project_id)): continue
		var profile: Vector2 = TrialRules.generation_for(int(project_id), weather)
		var operates := (profile.x if is_day else profile.y) > 0.0 and total_generation > 0.001
		var source := _project_point(int(project_id))
		if operates and not complete:
			canvas.draw_arc(source, 12, 0, TAU, 24, Color(energy_color, 0.75), 1.5, true)
			_flow(canvas, source, hub, energy_color, profile.x if is_day else profile.y, -8)
		elif int(project_id) == 0 and not is_day:
			canvas.draw_string(font, source + Vector2(-20, 27), "발전 멈춤", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("f0f4fa"))
	var battery := _project_point(3)
	if 3 in built:
		_flow(canvas, hub, battery, Color("7ce0c4"), float(snapshot.get("charging", 0.0)), -12)
		var capacity := float(snapshot.get("capacity", 0.0))
		var stored := float(snapshot.get("battery", 0.0)) / maxf(capacity, 0.001)
		var battery_rect := Rect2(battery + Vector2(-18, 22), Vector2(36, 7))
		canvas.draw_rect(battery_rect, Color("132f37"))
		canvas.draw_rect(Rect2(battery_rect.position + Vector2.ONE, Vector2(34 * clampf(stored, 0, 1), 5)), Color("7ce0c4"))
	var players: Array = snapshot.get("players", [])
	for idx in range(mini(players.size(), 4)):
		var district: Dictionary = players[idx]
		var receiver := _point(DISTRICT_POINTS[idx])
		var color: Color = PLAYER_COLORS[idx]
		var ratio := clampf(float(district.get("coverage" if complete else "light_ratio", 0.0)), 0.0, 1.0)
		if not complete:
			_flow(canvas, hub, receiver, energy_color, float(district.get("direct", 0.0)), 10)
			if 3 in built: _flow(canvas, battery, receiver, Color("7ce0c4"), float(district.get("discharging", 0.0)), 14)
		# Window-shaped lights, not extra power plants. Brightness follows delivered demand.
		if ratio > 0.01:
			_glow(canvas, receiver, 25 + sin(sky_time * 2 + idx), Color("ffdc71"), 0.18 * ratio)
		canvas.draw_circle(receiver, 15, Color(color, 0.15 + ratio * 0.12))
		canvas.draw_circle(receiver, 11, Color("193842"))
		for window in range(4):
			var window_position := receiver + Vector2(-6 + (window % 2) * 7, -6 + (window / 2) * 7)
			canvas.draw_rect(Rect2(window_position, Vector2(5, 5)), Color("3d5865").lerp(Color("fff1b0"), ratio))
		canvas.draw_arc(receiver, 13, 0, TAU, 24, color, 2.0 if idx == local_index else 1.0, true)
		var badge := receiver + Vector2(0, -21 if idx < 2 else 21)
		canvas.draw_circle(badge, 8, Color("102632"), true, -1, true)
		canvas.draw_string(font, badge + Vector2(-4, 5), str(idx + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)
		if idx < district_markers.size():
			var marker := district_markers[idx]
			var side := Vector2(marker.size.x + 12, 20) if idx % 2 == 0 else Vector2(-13, 20)
			var marker_point := marker.position + side
			canvas.draw_polyline(PackedVector2Array([marker_point, Vector2(receiver.x, marker_point.y), receiver]), Color(color, 0.35), 1.0, true)
