extends Control
class_name LearningVillageUI

signal stage_visibility_changed(blocking: bool)
signal practice_adventure_requested

const Challenge = preload("res://scripts/core/VillageChallenge.gd")
const Panorama = preload("res://scripts/ui/ForecastPanorama.gd")
var weather_picker: OptionButton
var request_picker: OptionButton
var reason_buttons: Array[Button] = []
var reason_label: Label
var forecast_hint: Label
var sky: Control

const UI = preload("res://scripts/ui/CommercialUI.gd")
const EnergyVillageView = preload("res://scripts/ui/VillageEnergyView.gd")
const TrialRules = preload("res://scripts/core/VillageEnergyTrial.gd")
const COMPONENT_PURPOSES := {
	"solar_panel": "햇빛을 전기로 바꿔요", "wind_blade": "바람을 받아 터빈을 돌려요",
	"battery": "남는 전기를 저장해요", "insulation": "집 안팎으로 열이 오가는 것을 줄여요",
	"smart_grid": "필요한 곳에 전기를 보내요", "hydro_turbine": "물의 힘으로 돌아 발전기를 움직여요",
	"geothermal_core": "땅속 열을 전달해요", "tidal_generator": "밀물과 썰물의 힘을 받아요",
	"reactor_control_core": "원자로의 반응을 조절해요", "recycled_composite": "버려진 자원을 다시 써요",
	"fast_charge_module": "전기 버스의 배터리를 충전해요"
}
const PROJECT_PURPOSES := [
	"낮에 햇빛으로 발전", "바람으로 발전", "필요한 전기 줄이기", "남는 전기 저장",
	"흐르는 물로 발전", "땅속 열로 발전", "밀물·썰물로 발전", "핵분열의 열로 발전",
	"재사용으로 자원 절약", "함께 타기 · 낮에는 버스 충전"
]

var screen := ""
var component_state: Dictionary = {}
var plan_state: Dictionary = {}
var trial_state: Dictionary = {}
var panel: PanelContainer
var column: VBoxContainer
var heading: Label
var subheading: Label
var timer_label: Label
var content: VBoxContainer
var footer: HBoxContainer
var inventory_label: Label
var option_buttons: Array[Button] = []
var info_buttons: Array[Button] = []
var material_info := preload("res://scripts/ui/MaterialInfo.gd").new()
var plan_buttons: Array[Button] = []
var plan_player_labels: Array[Label] = []
var plan_recipe_labels: Array[Label] = []
var plan_ready_button: Button
var plan_grid: GridContainer
var mode_buttons: Dictionary = {}
var district_views: Array[Dictionary] = []
var facility_images: Array[TextureRect] = []
var trial_phase_bar: ProgressBar
var trial_message: Label
var trial_confirm_button: Button
var trial_retry_button: Button
var redesign_row: HBoxContainer
var retire_option: OptionButton
var support_option: OptionButton
var waiting_chip: PanelContainer
var waiting_label: Label
var shown_choice_token := -1
var shown_phase := ""
var last_blocking := false
var flow_clock := 0.0
var energy_village_view: Control

func _ready() -> void:
	name = "LearningVillageUI"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 30
	var shade := ColorRect.new()
	shade.name = "Shade"
	shade.color = Color(0.01, 0.04, 0.06, 0.9)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	panel = PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 52
	panel.offset_right = -52
	panel.offset_top = 55
	panel.offset_bottom = -30
	panel.add_theme_stylebox_override("panel", UI.padded_panel(UI.PANEL, UI.TEAL_DARK, 20, 18))
	add_child(panel)
	column = VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	panel.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	heading = _label("", 30, UI.GOLD)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(heading)
	timer_label = _label("", 24, UI.GOLD)
	header.add_child(timer_label)
	subheading = _label("", 20)
	subheading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(subheading)
	content = VBoxContainer.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 12)
	column.add_child(content)
	inventory_label = _label("", 17, UI.TEXT_MUTED)
	inventory_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(inventory_label)
	footer = HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.add_theme_constant_override("separation", 16)
	column.add_child(footer)
	waiting_chip = PanelContainer.new()
	waiting_chip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	waiting_chip.offset_left = 350
	waiting_chip.offset_right = -350
	waiting_chip.offset_top = -90
	waiting_chip.offset_bottom = -26
	waiting_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	waiting_chip.add_theme_stylebox_override("panel", UI.padded_panel(UI.INK, UI.TEAL_DARK, 12))
	add_child(waiting_chip)
	waiting_label = _label("", 20)
	waiting_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	waiting_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	waiting_chip.add_child(waiting_label)
	add_child(material_info)
	GameManager.component_choice_changed.connect(_on_component_changed)
	GameManager.team_plan_changed.connect(_on_plan_changed)
	GameManager.energy_trial_changed.connect(_on_trial_changed)
	GameManager.player_inventory_changed.connect(func(_idx: int, _inventory: Dictionary): _refresh_inventory())
	GameManager.game_over.connect(func(_rankings: Array): reset())
	GameManager.village_construction_started.connect(func(_inventories: Array): _show_screen(""))
	restore_state()
	resized.connect(_fit_layout)

func _fit_layout() -> void:
	if screen == "plan":
		for button in plan_buttons: button.custom_minimum_size.y = 96 if size.x < 1160 else 72
	var compact := size.y < 660
	column.add_theme_constant_override("separation", 8 if compact else 12)
	content.add_theme_constant_override("separation", 8 if compact else 12)
	heading.add_theme_font_size_override("font_size", 26 if compact else 30)
	panel.offset_top = 24 if screen == "trial" or (screen == "plan" and not GameManager.guided_tutorial_active) else 55
	panel.offset_bottom = -28 if screen == "trial" else -30
	panel.offset_left = 32 if screen in ["trial", "plan"] else 52
	panel.offset_right = -32 if screen in ["trial", "plan"] else -52
	for view in district_views:
		view["flow"].add_theme_font_size_override("font_size", 15 if compact else 16)
		view["supply_label"].add_theme_font_size_override("font_size", 16 if compact else 17)
	for illustration in facility_images: illustration.custom_minimum_size.y = 32 if compact else 40
	if is_instance_valid(trial_message): trial_message.add_theme_font_size_override("font_size", 17 if compact else 19)
	for button in option_buttons:
		var illustration := button.find_child("ComponentImage", true, false) as TextureRect
		if illustration: illustration.custom_minimum_size.y = 92 if compact else 174

func _process(delta: float) -> void:
	if screen != "trial" or str(trial_state.get("phase", "")) == "complete": return
	flow_clock += delta
	for view in district_views:
		view["flow"].modulate.a = 0.925 + 0.075 * sin(flow_clock * 5.0) if float(view["supply"].value) > 0.0 else 1.0

func _local_index() -> int:
	return NetworkManager.get_local_player_index() if NetworkManager.is_online else 0

func _label(value: String, font_size: int = 20, color: Color = UI.TEXT) -> Label:
	var result := Label.new()
	result.text = value
	result.add_theme_font_size_override("font_size", font_size)
	result.add_theme_color_override("font_color", color)
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return result

func _button(value: String, action: Callable, primary: bool = false) -> Button:
	var result := Button.new()
	result.text = value
	result.custom_minimum_size.y = 48
	result.add_theme_font_size_override("font_size", 20)
	result.focus_mode = Control.FOCUS_ALL
	if primary: UI.apply_primary_button(result)
	else: UI.apply_secondary_button(result)
	result.pressed.connect(action)
	return result

func _image(path: String, minimum: Vector2) -> TextureRect:
	var result := TextureRect.new()
	result.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	result.custom_minimum_size = minimum
	result.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	result.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(path): result.texture = load(path)
	return result

func _bar(color: Color, height: float = 20) -> ProgressBar:
	var result := ProgressBar.new()
	result.custom_minimum_size.y = height
	result.show_percentage = false
	result.add_theme_stylebox_override("background", UI.progress_background())
	result.add_theme_stylebox_override("fill", UI.progress_fill(color))
	return result

func _clear_children(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()

func reset() -> void:
	component_state.clear()
	plan_state.clear()
	trial_state.clear()
	_show_screen("")
	waiting_chip.hide()
	hide()

func restore_state() -> void:
	component_state = GameManager.get_component_choice_state()
	plan_state = GameManager.get_team_plan_state()
	trial_state = GameManager.get_energy_trial_state()
	_refresh_stage()

func is_blocking_overlay_visible() -> bool:
	return is_visible_in_tree() and not screen.is_empty()

func _on_component_changed(state: Dictionary) -> void:
	component_state = state.duplicate(true)
	_refresh_stage()

func _on_plan_changed(state: Dictionary) -> void:
	plan_state = state.duplicate(true)
	_refresh_stage()

func _on_trial_changed(state: Dictionary) -> void:
	trial_state = state.duplicate(true)
	_refresh_stage()

func _refresh_stage() -> void:
	var trial_phase := str(trial_state.get("phase", ""))
	if trial_phase in ["day", "night", "complete"]:
		_show_screen("trial")
		_update_trial()
	elif bool(plan_state.get("active", false)):
		_show_screen("plan")
		_update_plan()
	else:
		var choices: Dictionary = component_state.get("choices", {})
		var own: Dictionary = choices.get(_local_index(), {})
		if str(own.get("phase", "")) == "choosing":
			if shown_choice_token != int(own.get("token", -1)):
				shown_choice_token = int(own.get("token", -1))
				_show_screen("")
			_show_screen("component")
			_update_component(own)
		else:
			_show_screen("")
			var waiting_names: Array[String] = []
			for idx in choices:
				if int(idx) != _local_index() and str(choices[idx].get("phase", "")) == "choosing":
					waiting_names.append(_player_name(int(idx)))
			waiting_chip.visible = not waiting_names.is_empty()
			waiting_label.text = "%s · 부품 고르는 중" % ", ".join(waiting_names)
			visible = waiting_chip.visible
	_refresh_inventory()

func _show_screen(value: String) -> void:
	visible = not value.is_empty()
	panel.visible = visible
	$Shade.visible = visible
	waiting_chip.hide()
	if screen != value:
		material_info.close_if_open()
		info_buttons.clear()
		screen = value
		_clear_children(content)
		_clear_children(footer)
		option_buttons.clear()
		plan_buttons.clear()
		reason_buttons.clear()
		plan_recipe_labels.clear()
		plan_player_labels.clear()
		mode_buttons.clear()
		district_views.clear()
		facility_images.clear()
		energy_village_view = null
		shown_phase = ""
		subheading.show()
		match screen:
			"component": _build_component()
			"plan": _build_plan()
			"trial": _build_trial()
		_fit_layout()
	var blocking := not value.is_empty()
	if last_blocking != blocking:
		last_blocking = blocking
		stage_visibility_changed.emit(blocking)

func _build_component() -> void:
	heading.text = "필요한 부품 1개 고르기"
	subheading.text = "만들고 싶은 시설에 쓸 부품을 골라요."
	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 16)
	cards.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(cards)
	var choice: Dictionary = component_state.get("choices", {}).get(_local_index(), {})
	var options: Array = choice.get("options", [])
	for index in range(options.size()):
		var item_id := str(options[index])
		var item: Dictionary = GameManager.ITEM_DEFINITIONS[item_id]
		var card := VBoxContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_constant_override("separation", 8)
		cards.add_child(card)
		var button := _button("", _choose_component.bind(item_id, int(choice.get("token", -1))))
		button.set_meta("item_id", item_id)
		button.size_flags_vertical = Control.SIZE_EXPAND_FILL
		card.add_child(button)
		var info := _button("어디에 쓰나요?", _explain_component.bind(index))
		info.custom_minimum_size.y = 42
		info.add_theme_font_size_override("font_size", 18)
		card.add_child(info)
		info_buttons.append(info)
		var margin := MarginContainer.new()
		margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		for side in ["left", "right", "top", "bottom"]:
			margin.add_theme_constant_override("margin_" + side, 6 if side != "bottom" else 12)
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(margin)
		var stack := VBoxContainer.new()
		stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stack.add_theme_constant_override("separation", 8)
		margin.add_child(stack)
		var illustration := _image(str(item["asset"]), Vector2(120, 92))
		illustration.name = "ComponentImage"
		var mat := UI.illustration_mat(illustration, 10, 8, true)
		mat.size_flags_vertical = Control.SIZE_EXPAND_FILL
		stack.add_child(mat)
		var badge := _label(str(index + 1), 22)
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		badge.add_theme_stylebox_override("normal", UI.panel(UI.PANEL, UI.TEAL_DARK, 18, 1, 0))
		illustration.add_child(badge)
		badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		badge.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		badge.size = Vector2(36, 36)
		badge.position = Vector2(4, 4)
		var usage := _component_use(item_id, int(choice.get("project_idx", -1))).split("\n")
		_add_card_line(stack, item["name"], 25, UI.GOLD)
		_add_card_line(stack, COMPONENT_PURPOSES.get(item_id, "시설을 만드는 재료"), 19, UI.TEXT)
		var line := ColorRect.new()
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.color = Color("ffffff40")
		line.custom_minimum_size = Vector2(180, 1)
		line.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		stack.add_child(line)
		_add_card_line(stack, usage[0], 18, Color("cae9da"))
		_add_card_line(stack, usage[1] if usage.size() > 1 else "", 21, Color("a4f6cf"))
		option_buttons.append(button)
	_link_focus(option_buttons)
	_link_focus(info_buttons)
	for i in option_buttons.size():
		option_buttons[i].focus_neighbor_bottom = option_buttons[i].get_path_to(info_buttons[i])
		info_buttons[i].focus_neighbor_top = info_buttons[i].get_path_to(option_buttons[i])
		option_buttons[i].focus_next = option_buttons[i].get_path_to(info_buttons[i])
		info_buttons[i].focus_previous = info_buttons[i].get_path_to(option_buttons[i])
		var next := option_buttons[(i + 1) % option_buttons.size()]
		info_buttons[i].focus_next = info_buttons[i].get_path_to(next)
		next.focus_previous = next.get_path_to(info_buttons[i])
	if not option_buttons.is_empty(): call_deferred("_focus_if_visible", option_buttons[0])

func _add_card_line(stack: VBoxContainer, value: String, font_size: int, color: Color) -> void:
	var line := _label(value, font_size, color)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stack.add_child(line)

func _explain_component(index: int) -> void:
	if screen != "component" or index < 0 or index >= option_buttons.size(): return
	var choice: Dictionary = component_state["choices"][_local_index()]
	material_info.show_item(option_buttons[index].get_meta("item_id"), info_buttons[index], ceili(choice.remaining))
	GameManager.request_component_reading_time(_local_index(), shown_choice_token)

func _update_component(choice: Dictionary) -> void:
	timer_label.text = "%d초" % ceili(float(choice.get("remaining", 8.0)))
	if material_info.visible: material_info.set_countdown(ceili(choice.remaining))
	var project_idx := int(choice.get("project_idx", -1))
	if project_idx >= 0 and project_idx < GameManager.CONSTRUCTION_PROJECTS.size():
		subheading.text = "내 추천 시설 · %s    모둠이 함께 모은 부품으로 지어요." % GameManager.CONSTRUCTION_PROJECTS[project_idx]["name"]

func _component_use(item_id: String, preferred: int) -> String:
	var inventory := GameManager.get_team_inventory()
	var goals: Array = [preferred]
	goals.append_array((GameManager.team_plan.get("choices", {}) as Dictionary).values())
	for idx in range(GameManager.CONSTRUCTION_PROJECTS.size()):
		if idx not in goals: goals.append(idx)
	for idx: int in goals:
		if idx < 0 or idx >= GameManager.CONSTRUCTION_PROJECTS.size() or idx in GameManager.built_project_ids: continue
		var project: Dictionary = GameManager.CONSTRUCTION_PROJECTS[idx]
		var recipe: Dictionary = project["requirements"]
		var need := int(recipe.get(item_id, 0)) - int(inventory.get(item_id, 0))
		if need > 0:
			return "%s\n이 부품 부족 %d개 → %d개" % [project["name"], need, need - 1]
	return "여분으로 모둠에 보관"

func _choose_component(item_id: String, token: int) -> void:
	if material_info.visible: return
	GameManager.choose_quiz_component(_local_index(), item_id, token)

func _picker(title: String, options: Array) -> OptionButton:
	var picker := OptionButton.new()
	picker.name = title
	for option in options: picker.add_item(option)
	picker.custom_minimum_size = Vector2(152, 38)
	picker.add_theme_font_size_override("font_size", 17)
	picker.get_popup().add_theme_font_size_override("font_size", 18)
	picker.get_popup().add_theme_constant_override("v_separation", 11)
	UI.apply_secondary_button(picker)
	return picker

func _build_plan() -> void:
	heading.text = "우리 마을의 발전소 계획"
	subheading.hide()
	var landscape := MarginContainer.new()
	landscape.name = "Forecast"
	content.add_child(landscape)
	sky = Panorama.new()
	landscape.add_child(sky)
	var controls := VBoxContainer.new()
	var inset := MarginContainer.new()
	inset.add_theme_constant_override("margin_left", 12)
	inset.add_theme_constant_override("margin_top", 8)
	inset.add_theme_constant_override("margin_bottom", 9)
	landscape.add_child(inset)
	inset.add_child(controls)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 9)
	controls.add_child(row)
	row.add_child(_label("예보", 16, UI.GOLD))
	weather_picker = _picker("Weather", Challenge.NAMES)
	row.add_child(weather_picker)
	row.add_child(_label("주민 부탁", 16, UI.GOLD))
	request_picker = _picker("Resident", Challenge.REQUESTS)
	row.add_child(request_picker)
	for picker in [weather_picker, request_picker]:
		picker.add_theme_color_override("font_disabled_color", Color("e1f4ef"))
		picker.disabled = GameManager.guided_tutorial_active or (NetworkManager.is_online and not NetworkManager.is_host)
		picker.tooltip_text = "기본 조건으로 연습해요." if GameManager.guided_tutorial_active else "방장이 심화 조건을 고르면 첫 변경 때 25초가 늘어나요."
		picker.item_selected.connect(_choose_conditions)
	forecast_hint = _label("", 16)
	forecast_hint.add_theme_constant_override("outline_size", 4)
	forecast_hint.add_theme_color_override("font_outline_color", Color("163842"))
	controls.add_child(forecast_hint)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 16)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(body)
	var scroll := ScrollContainer.new()
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(scroll)
	plan_grid = GridContainer.new()
	plan_grid.columns = 2
	plan_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	plan_grid.add_theme_constant_override("h_separation", 10)
	plan_grid.add_theme_constant_override("v_separation", 6)
	scroll.add_child(plan_grid)
	for idx in GameManager.CONSTRUCTION_PROJECTS.size():
		var project: Dictionary = GameManager.CONSTRUCTION_PROJECTS[idx]
		var button := _button("", _recommend_project.bind(idx))
		button.name = "Facility%d" % idx
		button.clip_contents = true
		button.custom_minimum_size = Vector2(205, 78)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.tooltip_text = "%s · %s\n%s" % [project.name, project.terrain_label, PROJECT_PURPOSES[idx]]
		plan_grid.add_child(button)
		var details := HBoxContainer.new()
		details.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(details)
		details.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 6)
		details.add_child(_image(project.image, Vector2(58, 57)))
		var lines := VBoxContainer.new()
		lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lines.alignment = BoxContainer.ALIGNMENT_CENTER
		lines.add_theme_constant_override("separation", 0)
		details.add_child(lines)
		var title := _label(project.name, 17)
		var purpose := _label(PROJECT_PURPOSES[idx], 14, UI.TEXT_MUTED)
		var recipe := _label("", 14)
		for part in [title, purpose, recipe]:
			part.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			lines.add_child(part)
		plan_buttons.append(button)
		recipe.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		recipe.max_lines_visible = 2
		plan_recipe_labels.append(recipe)
	var group := PanelContainer.new()
	group.custom_minimum_size.x = 310
	group.add_theme_stylebox_override("panel", UI.padded_panel(UI.INK, UI.BORDER_MUTED, 10))
	body.add_child(group)
	var stack := VBoxContainer.new()
	group.add_child(stack)
	stack.add_child(_label("친구들의 추천", 19, UI.GOLD))
	for idx in GameManager.players.size():
		var person := HBoxContainer.new()
		person.size_flags_vertical = Control.SIZE_EXPAND_FILL
		person.add_theme_constant_override("separation", 8)
		stack.add_child(person)
		person.add_child(_image(GameManager.players[idx].get("char_icon", ""), Vector2(42, 39)))
		var label := _label("", 15)
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		person.add_child(label)
		plan_player_labels.append(label)
	reason_label = _label("추천 이유", 17, UI.GOLD)
	footer.add_child(reason_label)
	for i in [0, 1, -1]:
		var option := _button("", _choose_reason.bind(i))
		option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		option.size_flags_stretch_ratio = 0.63 if i < 0 else 1.0
		option.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		option.add_theme_font_size_override("font_size", 16)
		footer.add_child(option)
		reason_buttons.append(option)
	plan_ready_button = _button("추천 완료", _confirm_plan, true)
	footer.add_child(plan_ready_button)
	var focusables: Array[Button] = []
	if not weather_picker.disabled: focusables.append_array([weather_picker, request_picker])
	focusables.append_array(plan_buttons)
	focusables.append_array(reason_buttons)
	focusables.append(plan_ready_button)
	_link_focus(focusables)
	var own := int(plan_state.get("choices", {}).get(_local_index(), 0))
	call_deferred("_focus_if_visible", plan_buttons[clampi(own, 0, plan_buttons.size() - 1)])

func _choose_conditions(_idx: int) -> void:
	GameManager.choose_village_conditions(Challenge.SKIES[weather_picker.selected], request_picker.selected)

func _choose_reason(idx: int) -> void:
	GameManager.set_plan_reason(_local_index(), int(plan_state.choices.get(_local_index(), -1)), idx)

func _update_plan() -> void:
	timer_label.text = "%d초" % ceili(float(plan_state.get("remaining", 20.0)))
	var choices: Dictionary = plan_state.get("choices", {})
	var ready: Dictionary = plan_state.get("ready", {})
	var reasons: Dictionary = plan_state.get("reasons", {})
	var weather := str(plan_state.get("weather", "clear"))
	var request := int(plan_state.get("request", 0))
	sky.set_weather(weather)
	weather_picker.select(maxi(0, Challenge.SKIES.find(weather)))
	request_picker.select(request)
	forecast_hint.text = Challenge.HINTS[weather_picker.selected]
	if request > 0: forecast_hint.text += "   ·   " + Challenge.RESIDENTS[request]
	var own := int(choices.get(_local_index(), 0))
	var confirmed := bool(ready.get(_local_index(), false))
	for i in reason_buttons.size():
		var reason_id := i if i < 2 else -1
		var chosen: bool = reasons.get(_local_index(), -2) == reason_id
		var option := reason_buttons[i]
		option.text = ("✓ " if chosen else "") + Challenge.reason(own, reason_id)
		option.disabled = confirmed
		UI.apply_secondary_button(option, UI.GOLD if chosen else UI.TEAL_DARK)
		if chosen:
			var active := UI.button_style(Color("805626"), UI.GOLD, 10, 6)
			option.add_theme_stylebox_override("normal", active)
			option.add_theme_stylebox_override("disabled", active)
	var inventory: Dictionary = GameManager.get_team_inventory()
	for idx in plan_buttons.size():
		var selected := own == idx
		var button := plan_buttons[idx]
		button.disabled = confirmed
		var accent := UI.GOLD if selected else UI.BORDER_MUTED
		var base := Color("365845") if selected else Color("1f443d")
		var style := UI.panel(base, accent, 12, 2 if selected else 1, 2)
		button.add_theme_stylebox_override("normal", style)
		button.add_theme_stylebox_override("disabled", style)
		button.add_theme_stylebox_override("focus", UI.focus_ring(UI.TEAL))
		var project: Dictionary = GameManager.CONSTRUCTION_PROJECTS[idx]
		var missing: Array[String] = []
		for item in project.requirements:
			var count := maxi(0, int(project.requirements[item]) - int(inventory.get(item, 0)))
			if count > 0: missing.append("%s %d" % [GameManager.ITEM_DEFINITIONS[item].name, count])
		var needed := "건설 가능" if missing.is_empty() else "더 필요 · " + " / ".join(missing)
		plan_recipe_labels[idx].text = needed
		plan_recipe_labels[idx].add_theme_color_override("font_color", UI.SUCCESS if missing.is_empty() else Color("ffd199"))
		button.tooltip_text = "%s · %s\n%s" % [project.name, project.terrain_label, needed]
	for idx in plan_player_labels.size():
		var selected := int(choices.get(idx, -1))
		var project := str(GameManager.CONSTRUCTION_PROJECTS[selected].name) if selected >= 0 and selected < GameManager.CONSTRUCTION_PROJECTS.size() else "고르는 중"
		var status := "✓ " if ready.get(idx, false) else ""
		var player := _player_name(idx).left(7) + (" (나)" if idx == _local_index() else "")
		var reason := Challenge.reason(selected, int(reasons.get(idx, -1)))
		plan_player_labels[idx].text = "%s%s · %s\n%s" % [status, player, project, reason]
		plan_player_labels[idx].add_theme_color_override("font_color", UI.TEAL if ready.get(idx,false) else UI.TEXT)
	plan_ready_button.disabled = confirmed or not choices.has(_local_index())
	plan_ready_button.text = "친구 기다리는 중" if confirmed else "추천 완료"

func _recommend_project(index: int) -> void:
	GameManager.select_team_project(_local_index(), index)

func _confirm_plan() -> void:
	GameManager.confirm_team_plan(_local_index())

func _build_trial() -> void:
	heading.text = "우리 마을에 전기 보내기"
	subheading.text = "1 남는 전기 저장  ·  2 배터리 전기 사용"
	trial_phase_bar = _bar(UI.GOLD, 6)
	content.add_child(trial_phase_bar)
	energy_village_view = EnergyVillageView.new()
	energy_village_view.custom_minimum_size.y = 210
	energy_village_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	energy_village_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(energy_village_view)
	for idx in range(GameManager.players.size()):
		var stack := VBoxContainer.new()
		stack.name = "District%d" % (idx + 1)
		stack.add_theme_constant_override("separation", 3)
		energy_village_view.add_district_marker(stack)
		var name_label := _label("%d  %s" % [idx + 1, _player_name(idx)], 18, UI.GOLD if idx == _local_index() else UI.TEXT)
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		stack.add_child(name_label)
		var supply := _bar(EnergyVillageView.PLAYER_COLORS[idx % 4], 5)
		stack.add_child(supply)
		var supply_label := _label("", 17)
		stack.add_child(supply_label)
		var battery := _bar(UI.GOLD, 5)
		stack.add_child(battery)
		var battery_label := _label("", 16, UI.TEXT_MUTED)
		stack.add_child(battery_label)
		var flow := _label("", 16, UI.TEXT_MUTED)
		stack.add_child(flow)
		district_views.append({"name": name_label, "flow": flow, "supply": supply, "supply_label": supply_label, "battery": battery, "battery_label": battery_label})
	trial_message = _label("", 19, UI.TEXT)
	trial_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	trial_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(trial_message)
	redesign_row = HBoxContainer.new()
	redesign_row.alignment = BoxContainer.ALIGNMENT_CENTER
	redesign_row.add_theme_constant_override("separation", 12)
	content.add_child(redesign_row)
	redesign_row.add_child(_label("팀 설계 지원 1회", 18, UI.GOLD))
	retire_option = OptionButton.new()
	support_option = OptionButton.new()
	for picker in [retire_option, support_option]:
		picker.add_theme_font_size_override("font_size", 18)
		UI.apply_input(picker)
		redesign_row.add_child(picker)
	support_option.item_selected.connect(func(_idx: int):
		retire_option.disabled = support_option.selected == 0
		_link_focus(_trial_result_actions()))
	retire_option.item_selected.connect(func(_idx: int): _label_redesign_support())
	redesign_row.hide()
	mode_buttons["store"] = _button("1  내 구역에 전기 저장", _choose_mode.bind("store"))
	mode_buttons["supply"] = _button("2  내 배터리 전기 사용", _choose_mode.bind("supply"))
	footer.add_child(mode_buttons["store"])
	footer.add_child(mode_buttons["supply"])
	trial_retry_button = _button("시설 보완하기", _finish_trial.bind(true))
	footer.add_child(trial_retry_button)
	trial_confirm_button = _button("결과 확인 완료", _finish_trial.bind(false), true)
	footer.add_child(trial_confirm_button)
	trial_retry_button.hide()
	trial_confirm_button.hide()
	_link_focus([mode_buttons["store"], mode_buttons["supply"]])
	call_deferred("_focus_if_visible", mode_buttons["supply"])

func _update_trial() -> void:
	var phase := str(trial_state.get("phase", "day"))
	var complete := phase == "complete"
	var players: Array = trial_state.get("players", [])
	var summary: Dictionary = trial_state.get("summary", trial_state)
	timer_label.text = "완료" if complete else "%s · %d초" % ["낮" if phase == "day" else "밤", ceili(float(trial_state.get("phase_remaining", 20.0)))]
	trial_phase_bar.value = float(trial_state.get("elapsed", 0.0)) / 40.0 * 100.0
	panel.add_theme_stylebox_override("panel", UI.padded_panel(UI.PANEL, UI.TEAL_DARK, 16, 12))
	energy_village_view.update_snapshot(trial_state, _local_index())
	for idx in range(mini(players.size(), district_views.size())):
		district_views[idx]["name"].text = "%d  %s%s" % [idx + 1, _player_name(idx), " (나)" if idx == _local_index() else ""]
		_update_district(district_views[idx], players[idx], complete)
	var own: Dictionary = players[_local_index()] if _local_index() >= 0 and _local_index() < players.size() else {}
	for mode in mode_buttons:
		mode_buttons[mode].visible = not complete
		mode_buttons[mode].disabled = float(own.get("capacity", 0.0)) <= 0.0
		UI.apply_secondary_button(mode_buttons[mode], UI.GOLD if str(own.get("mode", "supply")) == mode else UI.TEAL)
	trial_confirm_button.visible = complete
	var practice := GameManager.guided_tutorial_active
	var personal: Dictionary = trial_state.get("practice_result", {})
	trial_retry_button.visible = complete and (practice or bool(trial_state.get("can_retry", false))) and not bool((personal if practice else summary).get("success", false))
	redesign_row.visible = trial_retry_button.visible and not practice
	if complete:
		heading.text = "낮과 밤의 전력 확인"
		subheading.text = "필요한 전기를 보낸 비율 · 낮 %d%% / 밤 %d%%" % [roundi(float(summary.get("daytime_coverage", 0.0)) * 100.0), roundi(float(summary.get("night_coverage", 0.0)) * 100.0)]
		var feedback := personal if practice and not personal.is_empty() else summary
		var comparison := str(feedback.get("comparison", ""))
		if not comparison.is_empty(): subheading.text = ("내 구역 · " if practice else "") + comparison
		if not practice and summary.has("renewable_plant_ids"):
			subheading.text = renewable_plant_status(summary["renewable_plant_ids"]) + "  ·  " + subheading.text
		trial_message.text = str(feedback.get("cause", ""))
		if not bool(feedback.get("success", false)):
			trial_message.text += " " + str(feedback.get("advice", ""))
		if practice:
			trial_message.text = "내 구역 밤 %d%% · " % roundi(float(feedback.get("night_coverage", 0.0)) * 100.0) + trial_message.text
		var ready: Dictionary = trial_state.get("ready", {})
		trial_confirm_button.disabled = bool(ready.get(_local_index(), false))
		trial_confirm_button.text = "새 모험 시작" if practice else ("친구 기다리는 중" if trial_confirm_button.disabled else "결과 확인 완료")
		trial_retry_button.disabled = trial_confirm_button.disabled
		trial_retry_button.text = "마지막 40초 다시 해 보기" if practice else "설계 적용 · 건설로"
		if redesign_row.visible and shown_phase != phase:
			_fill_redesign_options()
	else:
		heading.text = "우리 마을에 전기 보내기"
		subheading.text = "이번 %s: %s" % ["낮" if phase == "day" else "밤", str(trial_state.get("condition_label", ""))]
		if not practice and trial_state.has("renewable_plant_ids"):
			subheading.text += "  ·  " + renewable_plant_status(trial_state["renewable_plant_ids"])
		var electricity := "만든 전기 %.1f칸 / 필요한 전기 %.1f칸\n" % [float(trial_state.get("generation", 0.0)), float(trial_state.get("demand", 0.0))]
		if float(own.get("capacity", 0.0)) <= 0.0:
			trial_message.text = electricity + "저장소가 없어요. 발전소에서 만든 전기만 보낼 수 있어요."
		elif float(own.get("generation", 0.0)) >= float(own.get("demand", 0.0)):
			trial_message.text = electricity + "집에 보내고 남은 전기를 저장해 두세요."
		elif float(own.get("battery", 0.0)) <= 0.001:
			trial_message.text = electricity + "배터리가 비어 전기를 꺼낼 수 없어요."
		elif phase == "night" and 0 in trial_state.get("built_ids", []):
			trial_message.text = electricity + "밤에는 태양광 발전이 멈춰요. 저장한 전기를 보내세요."
		else:
			trial_message.text = electricity + "만든 전기가 부족해요. 배터리의 전기를 보내세요."
	if shown_phase != phase:
		shown_phase = phase
		if complete:
			var actions := _trial_result_actions()
			_link_focus(actions)
			call_deferred("_focus_if_visible", actions[0])
		else:
			_link_focus([mode_buttons["store"], mode_buttons["supply"]])
			call_deferred("_focus_if_visible", mode_buttons["store"] if phase == "day" else mode_buttons["supply"])

func _trial_result_actions() -> Array[Button]:
	var actions: Array[Button] = []
	if redesign_row.visible:
		actions.append(support_option)
		if retire_option.visible and not retire_option.disabled: actions.append(retire_option)
	if trial_retry_button.visible: actions.append(trial_retry_button)
	actions.append(trial_confirm_button)
	return actions

func _fill_redesign_options() -> void:
	var built: Array = trial_state.get("built_ids", [])
	retire_option.clear()
	support_option.clear()
	retire_option.add_item("기존 시설 모두 유지")
	retire_option.set_item_metadata(0, -1)
	support_option.add_item("지원 시설 없이 다시 설계")
	support_option.set_item_metadata(0, -1)
	var baseline := TrialRules.forecast(built, GameManager.trial_weather())
	var needs_plant: bool = trial_state.get("renewable_plant_ids", baseline.renewable_plant_ids).is_empty()
	var best := -1.0 if needs_plant else _supply_score(baseline)
	var recommendation := 0
	for idx in range(GameManager.CONSTRUCTION_PROJECTS.size()):
		var picker := retire_option if idx in built else support_option
		var project_name: String = GameManager.CONSTRUCTION_PROJECTS[idx]["name"]
		picker.add_item(project_name + " 반납" if idx in built else project_name)
		picker.set_item_metadata(picker.item_count - 1, idx)
		if idx not in built and (needs_plant or not bool(baseline.success)):
			if needs_plant and idx not in TrialRules.RENEWABLE_PROJECT_IDS:
				continue
			var candidate := built.duplicate()
			candidate.append(idx)
			var score := _supply_score(TrialRules.forecast(candidate, GameManager.trial_weather()))
			if score > best + TrialRules.EPSILON:
				best = score
				recommendation = picker.item_count - 1
	support_option.select(recommendation)
	retire_option.disabled = recommendation == 0
	retire_option.visible = not built.is_empty()
	_label_redesign_support()

func _label_redesign_support() -> void:
	var remaining_plants: Array = trial_state.get("renewable_plant_ids", TrialRules.renewable_plant_ids(trial_state.get("built_ids", []))).duplicate()
	remaining_plants.erase(retire_option.get_selected_metadata())
	for item in range(1, support_option.item_count):
		var project_id := int(support_option.get_item_metadata(item))
		var project_name: String = GameManager.CONSTRUCTION_PROJECTS[project_id]["name"]
		var needs_parts := remaining_plants.is_empty() and project_id in TrialRules.RENEWABLE_PROJECT_IDS
		support_option.set_item_text(item, project_name + (" 건설 부품 지원" if needs_parts else " 시설 지원"))
		support_option.set_item_tooltip(item, "지원받은 부품으로 지도에 발전소를 직접 지어요." if needs_parts else "선택한 시설이 알맞은 자리에 배치돼요.")

static func renewable_plant_status(plant_ids: Array) -> String:
	if plant_ids.is_empty():
		return "모둠이 지은 재생에너지 발전소 0곳"
	var plant_name: String = GameManager.CONSTRUCTION_PROJECTS[plant_ids[0]]["name"]
	if plant_ids.size() == 1:
		return plant_name + " 완공"
	return "%s 등 발전소 %d곳 완공" % [plant_name, plant_ids.size()]

func _supply_score(forecast: Dictionary) -> float:
	return minf(float(forecast.coverage) / TrialRules.REQUIRED_COVERAGE, 1.0) + minf(float(forecast.night_coverage) / TrialRules.REQUIRED_NIGHT_COVERAGE, 1.0)

func _focus_if_visible(button: Variant) -> void:
	if is_instance_valid(button) and button.is_inside_tree() and button.is_visible_in_tree() and not button.disabled:
		button.grab_focus()

func _update_district(view: Dictionary, district: Dictionary, complete: bool) -> void:
	var demand := float(district.get("demand", 0.0))
	var supplied := float(district.get("delivered", 0.0))
	var ratio := float(district.get("light_ratio", clampf(supplied / maxf(demand, 0.001), 0.0, 1.0)))
	if complete: ratio = float(district.get("coverage", ratio))
	if complete: view["flow"].modulate.a = 1.0
	view["supply"].value = ratio * 100.0
	view["supply_label"].text = ("전체 공급 %d%%" if complete else "전기 공급 %d%%") % roundi(ratio * 100.0)
	view["flow"].text = "시험 완료" if complete else "남는 전기 저장 중" if float(district.get("charging", 0.0)) > 0.01 else ("배터리 전기 사용 중" if float(district.get("discharging", 0.0)) > 0.01 else ("발전소에서 공급 중" if supplied > 0.01 else "전기가 부족해요"))
	view["flow"].add_theme_color_override("font_color", UI.SUCCESS if ratio >= 0.99 else UI.GOLD)
	var capacity := float(district.get("capacity", 0.0))
	var stored := float(district.get("battery", 0.0))
	view["battery"].value = stored / maxf(capacity, 0.001) * 100.0
	view["battery_label"].text = "저장소 없음" if capacity <= 0.0 else "배터리 %d%%" % roundi(stored / capacity * 100.0)

func _choose_mode(mode: String) -> void:
	GameManager.set_energy_trial_mode(_local_index(), mode)

func _finish_trial(retry: bool) -> void:
	if GameManager.guided_tutorial_active:
		if retry: GameManager.retry_practice_energy_trial()
		else: practice_adventure_requested.emit()
		return
	var remove_project := -1
	var support_project := -1
	if retry and redesign_row.visible and support_option.selected > 0:
		remove_project = int(retire_option.get_selected_metadata())
		support_project = int(support_option.get_selected_metadata())
	GameManager.finish_energy_trial(_local_index(), retry, remove_project, support_project)

func _refresh_inventory() -> void:
	if not is_instance_valid(inventory_label): return
	inventory_label.visible = screen in ["component", "plan"]
	if not inventory_label.visible: return
	var inventory: Dictionary = GameManager.get_team_inventory()
	var parts: Array[String] = []
	for item_id in GameManager.ITEM_DEFINITIONS:
		var count := int(inventory.get(item_id, 0))
		if count > 0: parts.append("%s %d" % [GameManager.ITEM_DEFINITIONS[item_id]["name"], count])
	inventory_label.text = "함께 모은 재료  ·  " + ("아직 없어요" if parts.is_empty() else " / ".join(parts))

func _player_name(idx: int) -> String:
	if idx < 0 or idx >= GameManager.players.size(): return "친구"
	var player: Dictionary = GameManager.players[idx]
	var player_name := str(player.get("name", "친구"))
	return player_name + " (AI)" if bool(player.get("is_ai", false)) and not player_name.ends_with("(AI)") else player_name

func _link_focus(buttons: Array[Button]) -> void:
	if buttons.is_empty(): return
	for idx in range(buttons.size()):
		var previous := buttons[(idx + buttons.size() - 1) % buttons.size()]
		var next := buttons[(idx + 1) % buttons.size()]
		buttons[idx].focus_neighbor_left = buttons[idx].get_path_to(previous)
		buttons[idx].focus_neighbor_right = buttons[idx].get_path_to(next)
		buttons[idx].focus_neighbor_top = buttons[idx].get_path_to(previous)
		buttons[idx].focus_neighbor_bottom = buttons[idx].get_path_to(next)
		buttons[idx].focus_previous = buttons[idx].get_path_to(previous)
		buttons[idx].focus_next = buttons[idx].get_path_to(next)

func _unhandled_key_input(event: InputEvent) -> void:
	if not is_blocking_overlay_visible() or not event is InputEventKey or not event.pressed or event.echo: return
	var key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	if screen == "component" and key >= KEY_1 and key <= KEY_3:
		var idx := key - KEY_1
		if idx < option_buttons.size(): option_buttons[idx].pressed.emit()
		get_viewport().set_input_as_handled()
	elif screen == "trial" and str(trial_state.get("phase", "")) != "complete" and key in [KEY_1, KEY_2]:
		var mode := "store" if key == KEY_1 else "supply"
		if not mode_buttons[mode].disabled: _choose_mode(mode)
		get_viewport().set_input_as_handled()
