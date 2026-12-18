extends Control
signal goal_selected(project_index: int)

## Choosing a goal recommends a shared project; it never reserves materials.
const UI = preload("res://scripts/ui/CommercialUI.gd")
var material_info := preload("res://scripts/ui/MaterialInfo.gd").new()
var material_buttons: Dictionary = {}
var inventory_labels: Dictionary = {}
var recipe_cards: Array[PanelContainer] = []
var recipe_labels: Array[Label] = []
var recipe_slots: Array[Array] = []
var goal_buttons: Array[Button] = []
var inventory: Dictionary = {}
var selected_goal := -1
var local_index := 0
var board_canvas := Vector2(1280, 720)
var portrait_board := false
var heading_label: Label
var first_roll_made := false
var summary: PanelContainer
var goal_name: Label
var goal_materials: Label
var goal_progress: ProgressBar
var catalog: Control
var catalog_open_button: Button
var catalog_close_button: Button
var summary_details: VBoxContainer
var summary_toggle: Button
var summary_spacer: Control
var summary_expanded := false
var tutorial: PanelContainer
var tutorial_title: Label
var tutorial_body: Label
var tutorial_button: Button
var preparation_dimmer: ColorRect
var tutorial_steps := {"dice": false, "pickup": false, "goal": false, "skill": false}
var tutorial_active := false
var exploration_active := false
var quiz_open := false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_summary()
	_build_catalog()
	_build_tutorial()
	GameManager.adventure_preparation_changed.connect(func(_state: Dictionary): _refresh_tutorial())
	GameManager.turn_changed.connect(func(_idx: int): _refresh_visibility())
	GameManager.dice_rolled.connect(func(idx: int, _value: int): record_step("dice", idx))
	GameManager.tile_item_collected.connect(func(_tile: int, idx: int, _item: String): record_step("pickup", idx))
	GameManager.special_skill_completed.connect(func(idx: int): record_step("skill", idx))
	GameManager.quiz_requested.connect(func(idx: int, _data: Dictionary): set_quiz_player(idx))
	GameManager.quiz_resolved.connect(func(_idx: int, _correct: bool):
		quiz_open = false
		_refresh_visibility())
	GameManager.open_market_state_changed.connect(func(state: Dictionary):
		if state.get("active", false): end_exploration())
	GameManager.village_construction_started.connect(func(_data: Array): end_exploration())
	GameManager.game_over.connect(func(_rankings: Array): end_exploration())
	GameManager.team_plan_changed.connect(func(state: Dictionary):
		selected_goal = int(state.get("choices", {}).get(local_index, selected_goal))
		if bool(state.get("active", false)): end_exploration()
		refresh(inventory))

func _label(text_value: String, font_size: int = 20, color: Color = UI.TEXT) -> Label:
	var label := Label.new()
	label.text = text_value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

func _button(text_value: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text_value
	button.add_theme_font_size_override("font_size", 20)
	UI.apply_secondary_button(button)
	button.pressed.connect(action)
	return button

func _image(path: String, dimensions: Vector2) -> TextureRect:
	var image := TextureRect.new()
	image.texture = load(path)
	image.custom_minimum_size = dimensions
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return image

func _build_summary() -> void:
	summary = PanelContainer.new()
	summary.name = "MaterialDock"
	summary.add_theme_stylebox_override("panel", UI.padded_panel(UI.INK, UI.BORDER_MUTED, 6))
	add_child(summary)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	summary.add_child(row)
	var heading := HBoxContainer.new()
	heading.alignment = BoxContainer.ALIGNMENT_CENTER
	heading.custom_minimum_size.x = 280
	heading.add_theme_constant_override("separation", 12)
	row.add_child(heading)
	heading_label = _label("내 재료", 18, UI.TEAL)
	heading.add_child(heading_label)
	goal_name = _label("재료 0개", 20)
	goal_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	goal_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	heading.add_child(goal_name)
	var materials := VBoxContainer.new()
	summary_details = materials
	materials.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	materials.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(materials)
	goal_materials = _label("부품을 모아 신재생에너지 발전소를 지어요", 20)
	goal_materials.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	goal_materials.custom_minimum_size.y = 50
	materials.add_child(goal_materials)
	goal_progress = ProgressBar.new()
	goal_progress.custom_minimum_size.y = 8
	goal_progress.show_percentage = false
	goal_progress.add_theme_stylebox_override("background", UI.panel(UI.PANEL_SOFT, UI.PANEL_SOFT, 4, 0, 0))
	goal_progress.add_theme_stylebox_override("fill", UI.panel(UI.TEAL, UI.TEAL, 4, 0, 0))
	materials.add_child(goal_progress)
	summary_spacer = Control.new()
	summary_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(summary_spacer)
	summary_toggle = _button("재료 펼치기", toggle_summary)
	summary_toggle.custom_minimum_size = Vector2(138, 36)
	summary_toggle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(summary_toggle)
	catalog_open_button = _button("가방 · 건설 도감", open_catalog)
	catalog_open_button.custom_minimum_size = Vector2(220, 36)
	catalog_open_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(catalog_open_button)
	_apply_summary_layout()

func toggle_summary() -> void:
	summary_expanded = not summary_expanded
	_apply_summary_layout()

func _apply_summary_layout() -> void:
	summary_details.visible = summary_expanded
	summary.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	summary.offset_left = 12
	summary.offset_right = -12
	summary.offset_top = -140 if summary_expanded else -64
	summary.offset_bottom = -12
	summary_toggle.text = "재료 접기" if summary_expanded else "재료 펼치기"
	# Keep the bag button on the right when the detail column is collapsed.
	summary_spacer.visible = not summary_expanded

func set_board_layout(canvas: Vector2, portrait: bool) -> void:
	board_canvas = canvas
	portrait_board = portrait
	summary_toggle.custom_minimum_size.x = 120 if portrait else 138
	catalog_open_button.custom_minimum_size = Vector2(175, 60) if portrait else Vector2(220, 36)
	summary.offset_top = -84 if portrait else (-140 if summary_expanded else -64)
	if portrait:
		summary_expanded = false
		summary_details.hide()
		summary_spacer.show()
	if exploration_active:
		refresh(inventory)
		_refresh_tutorial()

func _build_catalog() -> void:
	catalog = Control.new()
	catalog.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	catalog.z_index = 20
	add_child(catalog)
	var dimmer := ColorRect.new()
	dimmer.color = Color(0.02, 0.06, 0.09, 0.88)
	dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	catalog.add_child(dimmer)
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 100
	panel.offset_right = -100
	panel.offset_top = 75
	panel.offset_bottom = -75
	panel.add_theme_stylebox_override("panel", UI.padded_panel(UI.PANEL, UI.TEAL_DARK, 18))
	catalog.add_child(panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	panel.add_child(content)
	var header := HBoxContainer.new()
	content.add_child(header)
	var title := _label("재료 가방 & 건설 도감", 24, UI.GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	catalog_close_button = _button("닫기  ×", close_catalog)
	header.add_child(catalog_close_button)
	content.add_child(_label("가방에서 재료를 눌러 쓰임을 알아봐요. 없는 재료도 살펴볼 수 있어요.", 20, UI.TEXT_MUTED))
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 22)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(columns)
	var bag_scroll := ScrollContainer.new()
	bag_scroll.custom_minimum_size.x = 280
	bag_scroll.focus_mode = Control.FOCUS_ALL
	bag_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bag_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	columns.add_child(bag_scroll)
	var bag := VBoxContainer.new()
	bag.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bag.add_theme_constant_override("separation", 4)
	bag_scroll.add_child(bag)
	for id in GameManager.ITEM_DEFINITIONS:
		var data: Dictionary = GameManager.ITEM_DEFINITIONS[id]
		var button := Button.new()
		button.custom_minimum_size.y = 36
		button.tooltip_text = "%s의 쓰임 알아보기" % data.name
		UI.apply_secondary_button(button)
		button.pressed.connect(material_info.show_item.bind(id, button))
		bag.add_child(button)
		material_buttons[id] = button
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(row)
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 8
		row.offset_right = -8
		row.add_child(UI.illustration_mat(_image(str(data["asset"]), Vector2(26, 26)), 7, 2))
		var name_label := _label(str(data["name"]), 17)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_label)
		var count := _label("0개", 17, UI.GOLD)
		row.add_child(count)
		row.add_child(_label(" ?", 19, UI.TEAL))
		inventory_labels[id] = count
	var recipe_scroll := ScrollContainer.new()
	recipe_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	recipe_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	recipe_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	columns.add_child(recipe_scroll)
	var grid := GridContainer.new()
	# One readable recipe column is more useful than ten tiny text-heavy tiles.
	# Scrolling preserves all facilities without shrinking words on a laptop.
	grid.columns = 1
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	recipe_scroll.add_child(grid)
	for index in range(GameManager.CONSTRUCTION_PROJECTS.size()):
		var project: Dictionary = GameManager.CONSTRUCTION_PROJECTS[index]
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(0, 160)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", UI.padded_panel(UI.PANEL_RAISED, UI.BORDER_MUTED, 6, 13))
		grid.add_child(card)
		recipe_cards.append(card)
		var row := HBoxContainer.new()
		card.add_child(row)
		row.add_theme_constant_override("separation", 12)
		row.add_child(UI.illustration_mat(_image(str(project["image"]), Vector2(64, 64)), 12, 4))
		var details := VBoxContainer.new()
		details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(details)
		var project_title := _label(str(project["name"]), 22)
		project_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		project_title.custom_minimum_size.y = 28
		details.add_child(project_title)
		var slots := HBoxContainer.new()
		slots.name = "ComponentSlots"
		slots.add_theme_constant_override("separation", 6)
		details.add_child(slots)
		var slot_records: Array = []
		for item_id in project["requirements"]:
			for unit in range(int(project["requirements"][item_id])):
				var slot := PanelContainer.new()
				slot.name = str(item_id) + str(unit)
				slot.custom_minimum_size = Vector2(42, 42)
				slot.tooltip_text = str(GameManager.ITEM_DEFINITIONS[item_id]["name"])
				slots.add_child(slot)
				var icon := _image(str(GameManager.ITEM_DEFINITIONS[item_id]["asset"]), Vector2(34, 34))
				slot.add_child(icon)
				slot_records.append({"panel": slot, "icon": icon, "item": item_id, "unit": unit, "filled": false})
		recipe_slots.append(slot_records)
		var counts := _label("", 16, UI.TEXT_MUTED)
		counts.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		counts.custom_minimum_size.y = 22
		details.add_child(counts)
		recipe_labels.append(counts)
		var status := _label("재료 부족", 20, UI.TEXT_MUTED)
		status.name = "Status"
		details.add_child(status)
		var choose := _button("목표 선택", select_goal.bind(index))
		choose.custom_minimum_size = Vector2(124, 44)
		choose.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		choose.visible = true
		row.add_child(choose)
		goal_buttons.append(choose)
	catalog.add_child(material_info)
	catalog.hide()

func begin_exploration(index: int) -> void:
	local_index = index
	selected_goal = -1
	first_roll_made = false
	summary_expanded = false
	_apply_summary_layout()
	exploration_active = true
	quiz_open = false
	for step in tutorial_steps: tutorial_steps[step] = false
	# A classroom laptop can be shared by different students. Guide completion
	# is local to this adventure; do not save a permanent play/completion record.
	tutorial_active = true
	close_catalog()
	refresh({})
	_refresh_tutorial()

func end_exploration() -> void:
	exploration_active = false
	close_catalog()
	_refresh_visibility()

func set_quiz_player(index: int) -> void:
	quiz_open = index >= 0 and index == local_index
	if quiz_open: close_catalog()
	refresh(inventory)
	_refresh_visibility()

func open_catalog() -> void:
	if not exploration_active or quiz_open: return
	catalog.show()
	_refresh_visibility()
	record_step("goal", local_index)
	if is_instance_valid(catalog_close_button):
		catalog_close_button.grab_focus()
	elif not goal_buttons.is_empty() and goal_buttons[0].visible:
		goal_buttons[maxi(selected_goal, 0)].grab_focus()

func close_catalog() -> void:
	var was_open := catalog.visible
	material_info.close_if_open()
	catalog.hide()
	_refresh_visibility()
	if was_open and catalog_open_button.is_visible_in_tree(): catalog_open_button.grab_focus()

func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and close_top_overlay():
		get_viewport().set_input_as_handled()

func close_top_overlay() -> bool:
	if material_info.close_if_open(): return true
	if catalog.visible:
		close_catalog()
		return true
	return false

func select_goal(index: int) -> void:
	if index < 0 or index >= GameManager.CONSTRUCTION_PROJECTS.size(): return
	selected_goal = index
	GameManager.select_team_project(local_index, index)
	record_step("goal", local_index)
	refresh(inventory)
	close_catalog()
	goal_selected.emit(index)

func missing_materials(index: int) -> Dictionary:
	var missing := {}
	for id in GameManager.CONSTRUCTION_PROJECTS[index]["requirements"]:
		var count := maxi(0, int(GameManager.CONSTRUCTION_PROJECTS[index]["requirements"][id]) - int(inventory.get(id, 0)))
		if count > 0: missing[id] = count
	return missing

func refresh(new_inventory: Dictionary) -> void:
	inventory = new_inventory.duplicate()
	for id in inventory_labels: inventory_labels[id].text = "%d개" % int(inventory.get(id, 0))
	for index in range(recipe_cards.size()):
		var counts: Array[String] = []
		for id in GameManager.CONSTRUCTION_PROJECTS[index]["requirements"]:
			counts.append("%s %d/%d" % [GameManager.ITEM_DEFINITIONS[id]["name"], int(inventory.get(id, 0)), GameManager.CONSTRUCTION_PROJECTS[index]["requirements"][id]])
		recipe_labels[index].text = " · ".join(counts)
		for slot_record in recipe_slots[index]:
			var filled := int(inventory.get(slot_record["item"], 0)) > int(slot_record["unit"])
			var slot: PanelContainer = slot_record["panel"]
			var icon: TextureRect = slot_record["icon"]
			slot.add_theme_stylebox_override("panel", UI.padded_panel(Color("d9efd6") if filled else UI.INK, UI.SUCCESS if filled else UI.BORDER_MUTED, 4, 8))
			icon.modulate = Color.WHITE if filled else Color(0.66, 0.75, 0.76, 0.48)
			slot.tooltip_text = "%s · %s" % [GameManager.ITEM_DEFINITIONS[slot_record["item"]]["name"], "모았어요" if filled else "더 모아요"]
			if filled and not bool(slot_record["filled"]) and catalog.visible:
				icon.pivot_offset = Vector2(17, 17)
				icon.scale = Vector2.ONE * 0.76
				icon.create_tween().tween_property(icon, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			slot_record["filled"] = filled
		var ready := missing_materials(index).is_empty()
		var status := recipe_cards[index].find_child("Status", true, false) as Label
		var missing := missing_materials(index)
		var missing_count := 0
		for amount in missing.values(): missing_count += int(amount)
		status.text = "건설 준비 완료" if ready else "재료 %d개 더 모아요" % missing_count
		status.add_theme_color_override("font_color", UI.SUCCESS if ready else UI.TEXT_MUTED)
		recipe_cards[index].add_theme_stylebox_override("panel", UI.padded_panel(UI.PANEL_RAISED, UI.SUCCESS if ready else UI.BORDER_MUTED, 6, 13))
		goal_buttons[index].text = "현재 목표" if index == selected_goal else "목표 선택"
	# Stable ordering keeps matching labels/cards while making ready recipes easy to find.
	var recipe_grid := recipe_cards[0].get_parent() if not recipe_cards.is_empty() else null
	if recipe_grid:
		var ordered := recipe_cards.duplicate()
		ordered.sort_custom(func(a: PanelContainer, b: PanelContainer):
			var a_idx := recipe_cards.find(a)
			var b_idx := recipe_cards.find(b)
			var a_missing := missing_materials(a_idx)
			var b_missing := missing_materials(b_idx)
			var a_total := 0
			var b_total := 0
			for amount in a_missing.values(): a_total += int(amount)
			for amount in b_missing.values(): b_total += int(amount)
			return a_total < b_total if a_total != b_total else a_idx < b_idx)
		for position in range(ordered.size()): recipe_grid.move_child(ordered[position], position)
	var has_material := false
	for count in inventory.values():
		if int(count) > 0:
			has_material = true
			break
	var first_action := not first_roll_made and not has_material and selected_goal < 0 and GameManager.total_turns == 0 and GameManager.active_quiz_player_idx < 0
	heading_label.text = "팀 목표" if first_action else "내 재료"
	goal_name.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL if first_action else Control.SIZE_FILL
	summary_spacer.visible = not first_action and not summary_expanded
	summary_toggle.visible = not first_action and not portrait_board
	catalog_open_button.visible = not first_action
	if first_action:
		goal_name.text = "부품을 모아 신재생에너지 발전소를 짓고 마을을 구해요"
		return
	if selected_goal < 0:
		var ready_count := 0
		var ready_names: Array[String] = []
		var total_materials := 0
		for id in inventory:
			total_materials += int(inventory[id])
		for index in range(recipe_cards.size()):
			if missing_materials(index).is_empty():
				ready_count += 1
				ready_names.append(str(GameManager.CONSTRUCTION_PROJECTS[index]["name"]))
		if ready_count > 0:
			goal_name.text = "건설 가능 %d종 준비 완료!" % ready_count
			goal_name.add_theme_color_override("font_color", UI.GOLD)
			var preview := ", ".join(ready_names.slice(0, 2))
			if ready_names.size() > 2:
				preview += " 외 %d종" % (ready_names.size() - 2)
			goal_materials.text = "건설할 준비가 된 시설 %d종\n건설 도감에서 확인하세요" % ready_count
			goal_materials.tooltip_text = "준비 완료: " + preview
			goal_materials.add_theme_color_override("font_color", UI.SUCCESS)
			goal_progress.max_value = maxi(GameManager.CONSTRUCTION_PROJECTS.size(), 1)
			goal_progress.value = ready_count
		else:
			goal_name.text = "보유 재료 총 %d개" % total_materials if total_materials > 0 else "재료를 모아보세요"
			goal_name.add_theme_color_override("font_color", UI.TEXT)
			goal_materials.text = "부품을 모아 함께 신재생에너지 발전소를 지어요"
			goal_materials.tooltip_text = ""
			goal_materials.add_theme_color_override("font_color", UI.TEXT_MUTED)
			goal_progress.max_value = 10
			goal_progress.value = mini(total_materials, 10)
		return
	var project: Dictionary = GameManager.CONSTRUCTION_PROJECTS[selected_goal]
	goal_name.text = str(project["name"])
	var missing := missing_materials(selected_goal)
	var parts: Array[String] = []
	var total := 0
	var owned := 0
	for id in project["requirements"]:
		total += int(project["requirements"][id])
		owned += mini(int(inventory.get(id, 0)), int(project["requirements"][id]))
	for id in missing: parts.append("%s %d개" % [GameManager.ITEM_DEFINITIONS[id]["name"], missing[id]])
	goal_materials.text = "준비 완료!\n모험 뒤에 함께 건설해요" if missing.is_empty() else "더 모을 재료\n" + "\n".join(parts)
	goal_materials.tooltip_text = ""
	goal_materials.add_theme_color_override("font_color", UI.SUCCESS if missing.is_empty() else UI.TEXT)
	goal_progress.max_value = maxi(total, 1)
	goal_progress.value = owned

func _build_tutorial() -> void:
	preparation_dimmer = ColorRect.new()
	preparation_dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	preparation_dimmer.color = Color("03151fcc")
	preparation_dimmer.z_index = 14
	preparation_dimmer.hide()
	add_child(preparation_dimmer)
	tutorial = PanelContainer.new()
	tutorial.z_index = 15
	tutorial.position = Vector2(14, board_canvas.y - 314) if portrait_board else Vector2(18, 140)
	tutorial.custom_minimum_size = Vector2(340, 0)
	tutorial.add_theme_stylebox_override("panel", UI.padded_panel(UI.INK, UI.TEAL_DARK, 14))
	add_child(tutorial)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	tutorial.add_child(content)
	tutorial_title = _label("첫 모험 안내", 20, UI.TEAL)
	content.add_child(tutorial_title)
	tutorial_body = _label("", 20)
	tutorial_body.custom_minimum_size.x = 308
	tutorial_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(tutorial_body)
	tutorial_button = _button("안내 그만 보기", dismiss_tutorial)
	content.add_child(tutorial_button)
	tutorial.hide()

func record_step(step: String, index: int) -> void:
	if not exploration_active or index != local_index or not tutorial_steps.has(step): return
	tutorial_steps[step] = true
	if step == "dice" or step == "pickup":
		first_roll_made = true
	refresh(inventory)
	_refresh_tutorial()

func replay_tutorial() -> void:
	if not exploration_active: return
	for step in tutorial_steps: tutorial_steps[step] = false
	if selected_goal >= 0: tutorial_steps["goal"] = true
	tutorial_active = true
	_refresh_tutorial()

func dismiss_tutorial() -> void:
	if GameManager.adventure_waiting_for_start:
		GameManager.confirm_adventure_ready(local_index)
		_refresh_tutorial()
		return
	tutorial_active = false
	_refresh_visibility()

func _refresh_tutorial() -> void:
	if exploration_active and GameManager.adventure_waiting_for_start:
		tutorial.position = (board_canvas - Vector2(600, 320)) * 0.5 if portrait_board else Vector2(340, 170)
		tutorial.custom_minimum_size.x = 600
		tutorial_body.custom_minimum_size = Vector2(568, 160)
		tutorial_body.text = "마을에 전기가 부족해요. 주사위를 굴려 부품을 모으고, 친구들과 신재생에너지 발전소를 지어요.\n낮에도 밤에도 전기를 보내 학교 불을 밝혀요."
		var state := GameManager.get_adventure_preparation_state()
		tutorial_title.text = "모험 시작 전  ·  준비 %d / %d명" % [state["ready_count"], state["player_count"]]
		tutorial_button.disabled = GameManager.adventure_ready_players.has(local_index)
		tutorial_button.text = "친구 준비 기다리는 중" if tutorial_button.disabled else "준비 완료 · 모험 시작"
		_refresh_visibility()
		tutorial_button.focus_next = NodePath(".")
		tutorial_button.focus_previous = NodePath(".")
		if tutorial_button.is_visible_in_tree() and not tutorial_button.disabled:
			tutorial_button.grab_focus()
		return
	tutorial_button.focus_next = NodePath("")
	tutorial_button.focus_previous = NodePath("")
	tutorial.position = Vector2(14, board_canvas.y - 314) if portrait_board else Vector2(18, 140)
	tutorial.custom_minimum_size.x = 340
	tutorial_body.custom_minimum_size = Vector2(308, 0)
	tutorial.size = Vector2(340, 0)
	tutorial_button.disabled = false
	tutorial_button.text = "안내 그만 보기"
	var descriptions := ["주사위를 눌러 첫 부품을 찾으러 가요.", "도착한 칸의 재료를 모아보세요. 재료는 자동으로 가방에 들어와요.", "하단 ‘건설 도감’을 눌러 필요한 재료와 시설 목록을 확인해 보세요.", "퀴즈 정답으로 SP를 모으고, 내 턴에 특수기술 버튼을 눌러보세요."]
	var index := 0
	for step in tutorial_steps:
		if not tutorial_steps[step]: break
		index += 1
	if index == 4:
		if tutorial_active: dismiss_tutorial()
		return
	tutorial_title.text = "내 첫 차례   1 / 4" if index == 0 else "첫 모험 안내  %d / 4" % (index + 1)
	tutorial_body.text = descriptions[index]
	_fit_compact_tutorial.call_deferred()
	_refresh_visibility()

func _fit_compact_tutorial() -> void:
	# Wrapped text invalidates container minimum sizes on the next layout pass.
	# Shrink after that pass so the preparation card does not leave a blank sidebar.
	await get_tree().process_frame
	if is_inside_tree() and not GameManager.adventure_waiting_for_start:
		tutorial.size = Vector2(340, 0)

func _refresh_visibility() -> void:
	if not is_instance_valid(tutorial): return
	summary.visible = exploration_active and not quiz_open
	var preparing := exploration_active and GameManager.adventure_waiting_for_start
	preparation_dimmer.visible = preparing and not catalog.visible
	tutorial.visible = exploration_active and (preparing or (tutorial_active and GameManager.current_turn_idx == local_index)) and not quiz_open and not catalog.visible and not GameManager.guided_tutorial_active
