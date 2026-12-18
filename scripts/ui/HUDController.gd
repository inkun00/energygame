extends Control
class_name HUDController

## HUDController: 인게임 4인 상태창, 오른쪽 주사위, 건설재료 현황 및 랭킹 모달 제어

signal board_zoom_requested(direction: float)
signal special_skill_tile_targets_changed(tile_indices: Array)

const PLAYER_PANEL_TEXTURE: Texture2D = preload("res://assets/open_source/kenney_adventure/panel_grey_bolts_dark.webp")
const VILLAGE_DRAG_CARD = preload("res://scripts/ui/ConstructionDragCard.gd")
const SPECIAL_SKILL_CINEMATIC = preload("res://scripts/effects/SpecialSkillCinematic.gd")
const ENDING_CINEMATIC = preload("res://scripts/effects/EndingCinematic.gd")
const ADVENTURE_PLANNER = preload("res://scripts/ui/AdventurePlanner.gd")
const LEARNING_VILLAGE_UI = preload("res://scripts/ui/LearningVillageUI.gd")
const Journal = preload("res://scripts/ui/FieldJournal.gd")
const SchoolMission = preload("res://scripts/ui/SchoolPowerMission.gd")
const Challenge = preload("res://scripts/core/VillageChallenge.gd")
var field_actions: Array[Button] = []
var field_activity: Control
const UI = preload("res://scripts/ui/CommercialUI.gd")

@onready var player_panels_container: HBoxContainer = $TopHUD/PlayerPanels
@onready var status_ticker_label: Label = $TopHUD/StatusTicker/Label
@onready var center_dice_panel: PanelContainer = $CenterDicePanel
@onready var center_dice_button: Button = $CenterDiceButton
@onready var dice_value_label: Label = $CenterDicePanel/VBox/DiceValueLabel
@onready var dice_face: DiceFace = $CenterDicePanel/VBox/DiceFace
@onready var special_skill_button: Button = $SpecialSkillButton
@onready var event_banner: PanelContainer = $EventBanner
@onready var event_banner_label: Label = $EventBanner/Label
@onready var turn_prompt_label: Label = $TurnPrompt
@onready var kingdom_progress_bar: ProgressBar = $MissionPanel/Margin/VBox/KingdomProgressBar
@onready var kingdom_status_label: Label = $MissionPanel/Margin/VBox/KingdomStatusLabel
@onready var item_icons: HBoxContainer = $MissionPanel/Margin/VBox/ItemIcons
@onready var game_time_panel: PanelContainer = $GameTimePanel
@onready var game_time_label: Label = $GameTimePanel/VBox/TimeLabel
@onready var construction_guide_panel: Panel = $ConstructionGuidePanel
@onready var help_button: Button = $RightRail/HelpButton
@onready var sound_button: Button = $RightRail/SoundButton
@onready var info_button: Button = $RightRail/InfoButton
@onready var zoom_in_button: Button = $RightRail/ZoomInButton
@onready var zoom_out_button: Button = $RightRail/ZoomOutButton
@onready var victory_modal: Panel = $VictoryModal
@onready var victory_dimmer: ColorRect = $VictoryDimmer
@onready var victory_title: Label = $VictoryModal/Title
@onready var rescue_story_label: Label = $VictoryModal/RescueStoryLabel
@onready var victory_rankings_label: Label = $VictoryModal/RankingsLabel
@onready var lobby_return_button: Button = $VictoryModal/ReturnButton
@onready var build_instruction_label: Label = $VictoryModal/BuildInstructionLabel
@onready var construction_list: GridContainer = $VictoryModal/ConstructionList
@onready var evaluate_button: Button = $VictoryModal/EvaluateButton
@onready var save_village_button: Button = $VictoryModal/SaveVillageButton
@onready var save_status_label: Label = $VictoryModal/SaveStatusLabel
@onready var village_map: Variant = $VictoryModal/KingdomPreviewFrame/VillageMap
@onready var kingdom_health_bar: ProgressBar = $VictoryModal/KingdomHealthBar
@onready var energy_resolution_label: Label = $VictoryModal/EnergyResolutionLabel
@onready var built_projects_row: HBoxContainer = $VictoryModal/BuiltProjectsRow
@onready var rankings_container: VBoxContainer = $VictoryModal/RankingsContainer

var player_panel_nodes: Array[Control] = []
var event_banner_tween: Tween
var dice_tween: Tween
var sound_muted: bool = false
var skill_discovered := false
var skill_intro_pending := false
var portrait_board := false
var special_skill_target_panel: PanelContainer
var special_skill_title_label: Label
var special_skill_description_label: Label
var special_skill_target_hint_label: Label
var active_special_skill_player_idx := -1
var active_special_skill: Dictionary = {}
var adventure_planner: Control
var learning_village_ui: Control
var guide_inventory_count_labels: Dictionary = {}
var guide_recipe_cards: Array[PanelContainer] = []
var lap_reward_dimmer: ColorRect
var lap_reward_panel: PanelContainer
var lap_reward_title_label: Label
var lap_reward_remaining_label: Label
var ending_cinematic: Control
var open_market_dimmer: ColorRect
var open_market_panel: PanelContainer
var open_market_title_label: Label
var open_market_timer_label: Label
var open_market_status_label: Label
var open_market_quota_label: Label
var open_market_item_grid: GridContainer
var open_market_confirm_button: Button
var open_market_offer_selection: Dictionary = {}
var _open_market_last_phase := -1
var open_market_guide_banner: PanelContainer
var open_market_guide_label: Label
var open_market_inspect_box: PanelContainer
var open_market_inspect_label: Label
var open_market_recipe_button: Button
var open_market_recipe_popover: PanelContainer
var open_market_recipe_grid: GridContainer
var _open_market_hovered_item_id: String = ""
var _inventory_snapshot: Dictionary = {}
var _inventory_snapshot_ready := false
var _reward_flight_count := 0
var _pending_material_deliveries: Dictionary = {}

func _local_player_index() -> int:
	if NetworkManager and NetworkManager.is_online:
		return NetworkManager.get_local_player_index()
	return 0

func _ready() -> void:
	_apply_commercial_ui()
	_create_construction_scroll()
	_configure_inventory_item_icons()
	_create_construction_guide()
	if victory_modal:
		victory_modal.visible = false
	if victory_dimmer:
		victory_dimmer.visible = false
	if lobby_return_button:
		lobby_return_button.pressed.connect(_on_return_to_lobby)
		_apply_secondary_button_style(lobby_return_button)
	if evaluate_button:
		evaluate_button.pressed.connect(_on_evaluate_village_pressed)
		UI.apply_primary_button(evaluate_button)
	if save_village_button:
		save_village_button.pressed.connect(_on_save_village_pressed)
		_apply_secondary_button_style(save_village_button)
		_make_field_actions()
	if village_map:
		village_map.project_drop_requested.connect(_on_village_project_dropped)
		village_map.project_drop_rejected.connect(_on_village_project_drop_rejected)
	if center_dice_button:
		center_dice_button.focus_mode = Control.FOCUS_ALL
		center_dice_button.pressed.connect(_on_center_dice_pressed)
	if special_skill_button:
		special_skill_button.pressed.connect(_on_special_skill_pressed)
		_apply_secondary_button_style(special_skill_button)
	_create_special_skill_target_panel()
	_create_lap_reward_panel()
	_create_open_market_panel()
	learning_village_ui = LEARNING_VILLAGE_UI.new()
	add_child(learning_village_ui)
	learning_village_ui.stage_visibility_changed.connect(_on_learning_stage_visibility_changed)
	NetworkManager.game_action_rejected.connect(_on_network_action_rejected)
	if help_button:
		help_button.pressed.connect(_on_help_pressed)
	if sound_button:
		sound_button.pressed.connect(_on_sound_pressed)
		_sync_sound_button()
	if info_button:
		info_button.pressed.connect(_on_info_pressed)
	if zoom_in_button:
		zoom_in_button.pressed.connect(_on_zoom_in_pressed)
	if zoom_out_button:
		zoom_out_button.pressed.connect(_on_zoom_out_pressed)
		
	# GameManager 시그널 연결
	if GameManager:
		GameManager.turn_changed.connect(_on_turn_changed)
		GameManager.player_moved.connect(_on_player_moved)
		GameManager.player_state_changed.connect(_on_player_state_changed)
		GameManager.dice_rolled.connect(_on_dice_rolled)
		GameManager.dice_input_time_changed.connect(_on_dice_input_time_changed)
		GameManager.status_message_posted.connect(_on_status_message_posted)
		GameManager.kingdom_progress_changed.connect(_on_kingdom_progress_changed)
		GameManager.player_inventory_changed.connect(_on_player_inventory_changed)
		GameManager.special_skill_completed.connect(_on_special_skill_completed)
		GameManager.village_construction_started.connect(_on_village_construction_started)
		GameManager.village_construction_changed.connect(_on_village_construction_changed)
		GameManager.game_over.connect(_on_game_over)
		GameManager.game_time_changed.connect(_on_game_time_changed)
		GameManager.lap_reward_requested.connect(_on_lap_reward_requested)
		GameManager.lap_reward_completed.connect(_on_lap_reward_completed)
		GameManager.open_market_state_changed.connect(_on_open_market_state_changed)
		GameManager.minigame_started.connect(func(_definition: Dictionary): _clear_transient_feedback())
		GameManager.quiz_requested.connect(func(_player_idx: int, _quiz: Dictionary): _clear_transient_feedback())


func restore_online_ui() -> void:
	# Recovery replaces state without replaying every event missed in transit.
	# Clear obsolete local layers before the board reopens the current phase.
	_hide_lap_reward_panel()
	if not GameManager.open_market_active:
		_hide_open_market_panel()
	for project_index in village_map.pending_project_cells.keys():
		village_map.cancel_project_placement(int(project_index))
	adventure_planner.set_quiz_player(GameManager.active_quiz_player_idx if GameManager.current_state == GameManager.TurnState.RESOLVING_QUIZ and not GameManager.active_quiz_data.is_empty() else -1)
	if GameManager.open_market_active or GameManager.village_construction_active or not GameManager.is_game_active:
		adventure_planner.end_exploration()
	else:
		adventure_planner._refresh_tutorial()
	learning_village_ui.restore_state()
	_on_learning_stage_visibility_changed(learning_village_ui.is_blocking_overlay_visible())

func _on_learning_stage_visibility_changed(blocking: bool) -> void:
	if not blocking:
		_refresh_primary_action_controls()
		call_deferred("_deliver_pending_materials")
		return
	_clear_transient_feedback()
	_hide_lap_reward_panel()
	_hide_open_market_panel()
	_cancel_special_skill_targeting()
	adventure_planner.close_catalog()
	adventure_planner.tutorial.hide()
	adventure_planner.preparation_dimmer.hide()
	_set_center_dice_visible(false, false)
	if learning_village_ui.screen in ["plan", "trial"]:
		adventure_planner.end_exploration()
		victory_modal.hide()
		victory_dimmer.hide()
		_set_village_construction_controls(false)

func is_blocking_overlay_visible() -> bool:
	return is_instance_valid(field_activity) or (is_instance_valid(learning_village_ui) and learning_village_ui.is_blocking_overlay_visible())

func _create_construction_scroll() -> void:
	if not victory_modal or not construction_list:
		return
	var scroll := ScrollContainer.new()
	scroll.name = "ConstructionScroll"
	scroll.position = Vector2(640, 78)
	scroll.size = Vector2(326, 502)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	victory_modal.add_child(scroll)
	construction_list.reparent(scroll)
	construction_list.position = Vector2.ZERO
	construction_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	construction_list.custom_minimum_size.x = 300

func discard_field_activity() -> void:
	if not is_instance_valid(field_activity): return
	field_activity.hide()
	field_activity.set_process_input(false)
	field_activity.queue_free()
	field_activity = null

func initialize_hud() -> void:
	discard_field_activity()
	skill_discovered = false
	skill_intro_pending = false
	_sync_sound_button()
	_clear_transient_feedback()
	_inventory_snapshot_ready = false
	_inventory_snapshot.clear()
	learning_village_ui.reset()
	adventure_planner.begin_exploration(_local_player_index())
	if is_instance_valid(ending_cinematic):
		ending_cinematic.queue_free()
	ending_cinematic = null
	victory_modal.visible = false
	if victory_dimmer:
		victory_dimmer.visible = false
	_set_village_construction_controls(false)
	event_banner.visible = false
	_hide_lap_reward_panel()
	_hide_open_market_panel()
	_on_game_time_changed(ceili(GameManager.game_time_remaining), GameManager.game_duration_seconds)
	dice_face.value = 1
	dice_value_label.text = "눌러서 굴리기"
	_set_center_dice_visible(false, false)
	_update_kingdom_mission(GameManager.projects_built, GameManager.CONSTRUCTION_PROJECTS.size(), GameManager.kingdom_health)
	var local_idx := _local_player_index()
	if local_idx >= 0 and local_idx < GameManager.players.size():
		_update_inventory(local_idx, GameManager.players[local_idx].get("inventory", {}))
	village_map.reset_map()
	_update_kingdom_visual(GameManager.kingdom_health)
	_refresh_built_project_images()
	# 4인 플레이어 정보 패널 생성
	for child in player_panels_container.get_children():
		child.queue_free()
	player_panel_nodes.clear()
	
	for i in range(GameManager.players.size()):
		var p_data = GameManager.players[i]
		var panel = _create_player_panel(p_data)
		player_panels_container.add_child(panel)
		player_panel_nodes.append(panel)
		
	update_all_player_panels()
	_refresh_special_skill_button()

func _create_player_panel(p_data: Dictionary) -> Control:
	var p_box = PanelContainer.new()
	p_box.custom_minimum_size = Vector2(232, 64)
	p_box.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	p_box.mouse_filter = Control.MOUSE_FILTER_STOP
	p_box.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	p_box.tooltip_text = "%s의 상세 상태 보기" % p_data.get("name", "플레이어")
	
	var panel_color: Color = p_data.get("char_color", Color(0.3, 0.8, 0.5))
	var sb := UI.padded_panel(UI.INK, panel_color.darkened(0.35), 8.0, 12)
	sb.shadow_size = 4
	p_box.add_theme_stylebox_override("panel", sb)
	p_box.set_meta("player_color", panel_color)
	
	var h_box = HBoxContainer.new()
	h_box.add_theme_constant_override("separation", 8)
	p_box.add_child(h_box)

	var turn_marker = Label.new()
	turn_marker.name = "TurnMarker"
	turn_marker.custom_minimum_size = Vector2(18, 0)
	turn_marker.text = "▶"
	turn_marker.visible = false
	turn_marker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	turn_marker.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	turn_marker.add_theme_font_size_override("font_size", 18)
	turn_marker.add_theme_color_override("font_color", Color(1.0, 0.86, 0.22))
	turn_marker.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	turn_marker.add_theme_constant_override("outline_size", 3)
	h_box.add_child(turn_marker)
	
	var avatar = TextureRect.new()
	avatar.name = "Avatar"
	avatar.custom_minimum_size = Vector2(44, 44)
	avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var icon_path = p_data.get("char_icon", "res://assets/images/char_captain_eco.webp")
	avatar.texture = preload("res://scripts/ui/HeroFace.gd").for_portrait(icon_path)
	h_box.add_child(avatar)
	
	var v_info = VBoxContainer.new()
	v_info.name = "PlayerDetails"
	v_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v_info.alignment = BoxContainer.ALIGNMENT_CENTER
	v_info.add_theme_constant_override("separation", 1)
	h_box.add_child(v_info)
	
	var name_lbl = Label.new()
	name_lbl.name = "NameLabel"
	name_lbl.text = p_data.get("name", "")
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.custom_minimum_size = Vector2(0, 0)
	name_lbl.add_theme_font_size_override("font_size", 18)
	name_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	name_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	name_lbl.add_theme_constant_override("outline_size", 0)
	v_info.add_child(name_lbl)
	
	var stat_lbl = Label.new()
	stat_lbl.name = "StatLabel"
	stat_lbl.text = "에너지 %d  ·  SP %d" % [p_data.get("energy", 0), p_data.get("skill_energy", 0)]
	stat_lbl.add_theme_font_size_override("font_size", 20)
	stat_lbl.add_theme_color_override("font_color", UI.TEAL)
	stat_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	stat_lbl.add_theme_constant_override("outline_size", 0)
	v_info.add_child(stat_lbl)

	_set_descendant_mouse_filter_ignore(p_box)
	p_box.gui_input.connect(_on_player_panel_gui_input.bind(int(p_data.get("index", 0))))
	
	return p_box

func _set_descendant_mouse_filter_ignore(parent: Node) -> void:
	for child in parent.get_children():
		if child is Control:
			(child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		_set_descendant_mouse_filter_ignore(child)

func _on_player_panel_gui_input(event: InputEvent, player_index: int) -> void:
	if event is InputEventMouseButton:
		var mouse_event := event as InputEventMouseButton
		if mouse_event.button_index == MOUSE_BUTTON_LEFT and mouse_event.pressed:
			if _is_special_skill_player_targeting():
				_try_activate_special_skill(player_index)
				return
			if player_index >= 0 and player_index < GameManager.players.size():
				var player: Dictionary = GameManager.players[player_index]
				var shield_text := " • 방패 보유" if player.get("shield", false) else ""
				var item_count := _get_inventory_total(player.get("inventory", {}))
				_show_event_banner("%s  •  퀴즈 정답 %d  •  관전 보너스 %d점  •  특수 에너지 %d  •  개인 재료 %d  •  %d번 칸%s" % [player["name"], player.get("quiz_correct", 0), player.get("bonus_quiz_score", 0), player.get("skill_energy", 0), item_count, player["position"], shield_text])

func _create_special_skill_target_panel() -> void:
	if special_skill_target_panel != null:
		return
	special_skill_target_panel = PanelContainer.new()
	special_skill_target_panel.name = "SpecialSkillTargetPanel"
	# 플레이어 카드 아래의 상단 안내 영역에 얕고 넓게 배치해 지도 중앙과
	# 타일 선택 영역을 최대한 가리지 않습니다.
	special_skill_target_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	special_skill_target_panel.offset_left = -365.0
	special_skill_target_panel.offset_top = 104.0
	special_skill_target_panel.offset_right = 365.0
	special_skill_target_panel.offset_bottom = 218.0
	special_skill_target_panel.z_index = 30
	special_skill_target_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color("163a42")
	panel_style.border_color = Color("68e8bf")
	panel_style.set_border_width_all(3)
	panel_style.set_corner_radius_all(14)
	panel_style.shadow_color = Color(0.0, 0.0, 0.0, 0.48)
	panel_style.shadow_size = 7
	panel_style.content_margin_left = 18.0
	panel_style.content_margin_top = 10.0
	panel_style.content_margin_right = 18.0
	panel_style.content_margin_bottom = 10.0
	special_skill_target_panel.add_theme_stylebox_override("panel", panel_style)
	add_child(special_skill_target_panel)

	var content := HBoxContainer.new()
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 16)
	special_skill_target_panel.add_child(content)
	special_skill_title_label = Label.new()
	special_skill_title_label.custom_minimum_size = Vector2(205, 0)
	special_skill_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	special_skill_title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	special_skill_title_label.add_theme_font_size_override("font_size", 20)
	special_skill_title_label.add_theme_color_override("font_color", Color("fff0a4"))
	special_skill_title_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	special_skill_title_label.add_theme_constant_override("outline_size", 3)
	content.add_child(special_skill_title_label)
	var guidance := VBoxContainer.new()
	guidance.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	guidance.alignment = BoxContainer.ALIGNMENT_CENTER
	guidance.add_theme_constant_override("separation", 4)
	content.add_child(guidance)
	special_skill_description_label = Label.new()
	special_skill_description_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	special_skill_description_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	special_skill_description_label.add_theme_font_size_override("font_size", 14)
	special_skill_description_label.add_theme_color_override("font_color", Color("e8fff7"))
	guidance.add_child(special_skill_description_label)
	special_skill_target_hint_label = Label.new()
	special_skill_target_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	special_skill_target_hint_label.add_theme_font_size_override("font_size", 15)
	special_skill_target_hint_label.add_theme_color_override("font_color", Color("7dffe0"))
	guidance.add_child(special_skill_target_hint_label)
	var cancel_button := Button.new()
	cancel_button.text = "취소"
	cancel_button.custom_minimum_size = Vector2(92, 40)
	cancel_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cancel_button.pressed.connect(_cancel_special_skill_targeting)
	_apply_secondary_button_style(cancel_button)
	content.add_child(cancel_button)
	special_skill_target_panel.visible = false

func _create_lap_reward_panel() -> void:
	if lap_reward_panel != null:
		return
	lap_reward_dimmer = ColorRect.new()
	lap_reward_dimmer.name = "LapRewardDimmer"
	lap_reward_dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lap_reward_dimmer.color = Color(0.005, 0.025, 0.04, 0.78)
	lap_reward_dimmer.mouse_filter = Control.MOUSE_FILTER_STOP
	lap_reward_dimmer.z_index = 44
	add_child(lap_reward_dimmer)

	lap_reward_panel = PanelContainer.new()
	lap_reward_panel.name = "LapRewardPanel"
	lap_reward_panel.set_anchors_preset(Control.PRESET_CENTER)
	lap_reward_panel.offset_left = -420.0
	lap_reward_panel.offset_top = -245.0
	lap_reward_panel.offset_right = 420.0
	lap_reward_panel.offset_bottom = 245.0
	lap_reward_panel.z_index = 45
	lap_reward_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	lap_reward_panel.add_theme_stylebox_override("panel", UI.padded_panel(Color("0c2d38f5"), UI.GOLD, 20.0, 22))
	add_child(lap_reward_panel)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 9)
	lap_reward_panel.add_child(content)
	lap_reward_title_label = Label.new()
	lap_reward_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lap_reward_title_label.add_theme_font_size_override("font_size", 29)
	lap_reward_title_label.add_theme_color_override("font_color", UI.GOLD)
	content.add_child(lap_reward_title_label)
	lap_reward_remaining_label = Label.new()
	lap_reward_remaining_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lap_reward_remaining_label.add_theme_font_size_override("font_size", 17)
	lap_reward_remaining_label.add_theme_color_override("font_color", UI.TEXT)
	content.add_child(lap_reward_remaining_label)

	var item_grid := GridContainer.new()
	item_grid.name = "ItemGrid"
	item_grid.columns = 3
	item_grid.add_theme_constant_override("h_separation", 9)
	item_grid.add_theme_constant_override("v_separation", 9)
	content.add_child(item_grid)
	for item_id_variant in GameManager.ITEM_DEFINITIONS:
		var item_id := str(item_id_variant)
		var item_data: Dictionary = GameManager.ITEM_DEFINITIONS[item_id]
		var button := Button.new()
		button.name = "Reward_%s" % item_id
		button.custom_minimum_size = Vector2(252, 78)
		button.text = str(item_data["name"])
		button.icon = load(str(item_data["asset"]))
		button.expand_icon = true
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		UI.apply_secondary_button(button, UI.TEAL)
		button.pressed.connect(_on_lap_reward_item_pressed.bind(item_id))
		item_grid.add_child(button)

	var hint := Label.new()
	hint.text = "같은 부품을 여러 번 선택해도 됩니다. 보상을 고르는 동안 플레이 시간은 멈춥니다."
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", UI.TEXT_MUTED)
	content.add_child(hint)
	_hide_lap_reward_panel()

func _on_lap_reward_requested(player_idx: int, rank: int, reward_count: int) -> void:
	if player_idx < 0 or player_idx >= GameManager.players.size():
		return
	if player_idx != _local_player_index():
		return
	lap_reward_title_label.text = "%d등 완주 보상" % rank
	lap_reward_remaining_label.text = "%s님, 원하는 발전소 부품을 고르세요  ·  남은 선택 %d개" % [GameManager.players[player_idx]["name"], reward_count]
	lap_reward_dimmer.visible = true
	lap_reward_panel.visible = true
	lap_reward_panel.scale = Vector2(0.92, 0.92)
	lap_reward_panel.pivot_offset = lap_reward_panel.size * 0.5
	create_tween().tween_property(lap_reward_panel, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _on_lap_reward_item_pressed(item_id: String) -> void:
	if GameManager.pending_lap_reward.is_empty():
		_hide_lap_reward_panel()
		return
	var player_idx := int(GameManager.pending_lap_reward.get("player_idx", -1))
	if NetworkManager.is_online:
		NetworkManager.request_lap_reward(player_idx, item_id)
		return
	if GameManager.claim_lap_reward(player_idx, item_id) and not GameManager.pending_lap_reward.is_empty():
		lap_reward_remaining_label.text = "%s님, 원하는 발전소 부품을 고르세요  ·  남은 선택 %d개" % [GameManager.players[player_idx]["name"], int(GameManager.pending_lap_reward.get("remaining", 0))]

func _on_lap_reward_completed(_player_idx: int, _selected_items: Array) -> void:
	_hide_lap_reward_panel()

func _hide_lap_reward_panel() -> void:
	if lap_reward_dimmer:
		lap_reward_dimmer.visible = false
	if lap_reward_panel:
		lap_reward_panel.visible = false


func _get_player_buildable_projects(inv: Dictionary) -> Array[Dictionary]:
	var buildable: Array[Dictionary] = []
	for project in GameManager.CONSTRUCTION_PROJECTS:
		var can_build := true
		for req_id in project["requirements"]:
			if int(inv.get(req_id, 0)) < int(project["requirements"][req_id]):
				can_build = false
				break
		if can_build:
			buildable.append(project)
	return buildable

func _get_projects_requiring_item(item_id: String) -> Array[Dictionary]:
	var projects: Array[Dictionary] = []
	for project in GameManager.CONSTRUCTION_PROJECTS:
		if project["requirements"].has(item_id):
			projects.append(project)
	return projects

func _get_item_completion_opportunity(item_id: String, inv: Dictionary) -> Dictionary:
	var result := {
		"completes": [] as Array[String],
		"advances": [] as Array[String]
	}
	for project in GameManager.CONSTRUCTION_PROJECTS:
		if not project["requirements"].has(item_id):
			continue
		var needed: int = int(project["requirements"][item_id])
		var current: int = int(inv.get(item_id, 0))
		if current >= needed:
			continue
		var other_missing := 0
		for req_id in project["requirements"]:
			if req_id == item_id:
				continue
			other_missing += maxi(0, int(project["requirements"][req_id]) - int(inv.get(req_id, 0)))
		var my_missing := needed - current
		if other_missing == 0 and my_missing == 1:
			result["completes"].append(str(project["name"]))
		else:
			result["advances"].append("%s (%d/%d)" % [project["name"], current, needed])
	return result



func _create_open_market_panel() -> void:
	if open_market_panel:
		return
	open_market_dimmer = ColorRect.new()
	open_market_dimmer.name = "OpenMarketDimmer"
	open_market_dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	open_market_dimmer.color = Color(0.02, 0.04, 0.08, 0.88)
	open_market_dimmer.visible = false
	add_child(open_market_dimmer)

	open_market_panel = PanelContainer.new()
	open_market_panel.name = "OpenMarketPanel"
	open_market_panel.custom_minimum_size = Vector2(1140, 660)
	open_market_panel.set_anchors_preset(Control.PRESET_CENTER)
	open_market_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	open_market_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	UI.apply_panel_container(open_market_panel, UI.NAVY_PANEL_ALT, UI.BORDER_ACCENT)
	open_market_dimmer.add_child(open_market_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_bottom", 14)
	open_market_panel.add_child(margin)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	margin.add_child(content)

	# 1. 헤더 (타이틀 + 레시피 팝업 버튼 + 타이머)
	var header_row := HBoxContainer.new()
	header_row.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_child(header_row)

	open_market_title_label = Label.new()
	open_market_title_label.name = "OpenMarketTitle"
	open_market_title_label.text = "오픈마켓"
	open_market_title_label.add_theme_font_size_override("font_size", 20)
	open_market_title_label.add_theme_color_override("font_color", UI.GOLD)
	header_row.add_child(open_market_title_label)

	var title_gap := Control.new()
	title_gap.custom_minimum_size = Vector2(16, 0)
	header_row.add_child(title_gap)

	open_market_recipe_button = Button.new()
	open_market_recipe_button.name = "OpenMarketRecipeButton"
	open_market_recipe_button.text = "전체 건설 레시피"
	open_market_recipe_button.custom_minimum_size = Vector2(160, 34)
	open_market_recipe_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	UI.apply_secondary_button(open_market_recipe_button, UI.TEAL)
	open_market_recipe_button.pressed.connect(_toggle_open_market_recipe_popover)
	header_row.add_child(open_market_recipe_button)

	var header_spacer := Control.new()
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_row.add_child(header_spacer)

	open_market_timer_label = Label.new()
	open_market_timer_label.name = "OpenMarketTimer"
	open_market_timer_label.text = "20초"
	open_market_timer_label.add_theme_font_size_override("font_size", 22)
	open_market_timer_label.add_theme_color_override("font_color", UI.GOLD)
	header_row.add_child(open_market_timer_label)

	# 2. 서브헤더 (설명 + 할당 현황)
	var subheader_row := HBoxContainer.new()
	content.add_child(subheader_row)

	open_market_status_label = Label.new()
	open_market_status_label.name = "OpenMarketStatus"
	open_market_status_label.text = "부품을 선택하세요."
	open_market_status_label.add_theme_font_size_override("font_size", 18)
	open_market_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	open_market_status_label.custom_minimum_size.y = 44
	open_market_status_label.add_theme_color_override("font_color", UI.TEXT_MUTED)
	open_market_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	subheader_row.add_child(open_market_status_label)

	open_market_quota_label = Label.new()
	open_market_quota_label.name = "OpenMarketQuota"
	open_market_quota_label.text = ""
	open_market_quota_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	open_market_quota_label.add_theme_font_size_override("font_size", 18)
	open_market_quota_label.add_theme_color_override("font_color", UI.TEXT_BRIGHT)
	subheader_row.add_child(open_market_quota_label)

	# 3. 제작 분석 가이드 배너 (상단)
	open_market_guide_banner = PanelContainer.new()
	open_market_guide_banner.name = "OpenMarketGuideBanner"
	open_market_guide_banner.custom_minimum_size = Vector2(0, 42)
	UI.apply_panel_container(open_market_guide_banner, Color("162438"), UI.BORDER_MUTED)
	content.add_child(open_market_guide_banner)

	var guide_margin := MarginContainer.new()
	guide_margin.add_theme_constant_override("margin_left", 12)
	guide_margin.add_theme_constant_override("margin_right", 12)
	guide_margin.add_theme_constant_override("margin_top", 6)
	guide_margin.add_theme_constant_override("margin_bottom", 6)
	open_market_guide_banner.add_child(guide_margin)

	open_market_guide_label = Label.new()
	open_market_guide_label.name = "OpenMarketGuideLabel"
	open_market_guide_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	open_market_guide_label.add_theme_font_size_override("font_size", 18)
	open_market_guide_label.add_theme_color_override("font_color", UI.TEXT_BRIGHT)
	guide_margin.add_child(open_market_guide_label)

	# 4. 부품 그리드 (4열 2행)
	open_market_item_grid = GridContainer.new()
	open_market_item_grid.name = "OpenMarketItemGrid"
	open_market_item_grid.columns = 4
	open_market_item_grid.add_theme_constant_override("h_separation", 10)
	open_market_item_grid.add_theme_constant_override("v_separation", 8)
	open_market_item_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(open_market_item_grid)

	# 5. 하단 부품 실시간 인스펙터 바
	open_market_inspect_box = PanelContainer.new()
	open_market_inspect_box.name = "OpenMarketInspectBox"
	open_market_inspect_box.custom_minimum_size = Vector2(0, 48)
	UI.apply_panel_container(open_market_inspect_box, Color("142236"), UI.BORDER_ACCENT)
	content.add_child(open_market_inspect_box)

	var inspect_margin := MarginContainer.new()
	inspect_margin.add_theme_constant_override("margin_left", 12)
	inspect_margin.add_theme_constant_override("margin_right", 12)
	inspect_margin.add_theme_constant_override("margin_top", 6)
	inspect_margin.add_theme_constant_override("margin_bottom", 6)
	open_market_inspect_box.add_child(inspect_margin)

	open_market_inspect_label = Label.new()
	open_market_inspect_label.name = "OpenMarketInspectLabel"
	open_market_inspect_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	open_market_inspect_label.add_theme_font_size_override("font_size", 18)
	open_market_inspect_label.add_theme_color_override("font_color", UI.GOLD)
	open_market_inspect_label.text = "부품 위에 마우스를 올리면 사용처와 완공 가능성을 분석해 드립니다."
	inspect_margin.add_child(open_market_inspect_label)

	# 6. 하단 확인 버튼 Row
	var footer_row := HBoxContainer.new()
	footer_row.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_child(footer_row)

	open_market_confirm_button = Button.new()
	open_market_confirm_button.name = "OpenMarketConfirmButton"
	open_market_confirm_button.custom_minimum_size = Vector2(360, 44)
	open_market_confirm_button.text = "선택한 부품 올리기"
	open_market_confirm_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	UI.apply_primary_button(open_market_confirm_button)
	open_market_confirm_button.pressed.connect(_on_open_market_offer_confirmed)
	footer_row.add_child(open_market_confirm_button)

	# 7. 레시피 팝오버 생성
	_create_open_market_recipe_popover()

	_hide_open_market_panel()


func _create_open_market_recipe_popover() -> void:
	if open_market_recipe_popover:
		return
	open_market_recipe_popover = PanelContainer.new()
	open_market_recipe_popover.name = "OpenMarketRecipePopover"
	open_market_recipe_popover.custom_minimum_size = Vector2(980, 580)
	open_market_recipe_popover.set_anchors_preset(Control.PRESET_CENTER)
	open_market_recipe_popover.grow_horizontal = Control.GROW_DIRECTION_BOTH
	open_market_recipe_popover.grow_vertical = Control.GROW_DIRECTION_BOTH
	open_market_recipe_popover.z_index = 10
	open_market_recipe_popover.visible = false
	UI.apply_panel_container(open_market_recipe_popover, Color("0f1b2c"), UI.GOLD)
	open_market_panel.add_child(open_market_recipe_popover)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_bottom", 12)
	open_market_recipe_popover.add_child(margin)

	var v_box := VBoxContainer.new()
	v_box.add_theme_constant_override("separation", 10)
	margin.add_child(v_box)

	var top_bar := HBoxContainer.new()
	v_box.add_child(top_bar)

	var title := Label.new()
	title.text = "10종 에너지 시설 건설 레시피 및 내 부품 충족 현황"
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", UI.GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(title)

	var close_btn := Button.new()
	close_btn.text = "닫기"
	close_btn.custom_minimum_size = Vector2(80, 32)
	close_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	UI.apply_secondary_button(close_btn, UI.DANGER)
	close_btn.pressed.connect(func(): open_market_recipe_popover.visible = false)
	top_bar.add_child(close_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v_box.add_child(scroll)

	open_market_recipe_grid = GridContainer.new()
	open_market_recipe_grid.columns = 2
	open_market_recipe_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	open_market_recipe_grid.add_theme_constant_override("h_separation", 12)
	open_market_recipe_grid.add_theme_constant_override("v_separation", 10)
	scroll.add_child(open_market_recipe_grid)


func _toggle_open_market_recipe_popover() -> void:
	if not open_market_recipe_popover:
		return
	open_market_recipe_popover.visible = not open_market_recipe_popover.visible
	if open_market_recipe_popover.visible:
		_refresh_open_market_recipe_popover()


func _refresh_open_market_recipe_popover() -> void:
	if not open_market_recipe_grid:
		return
	for child in open_market_recipe_grid.get_children():
		open_market_recipe_grid.remove_child(child)
		child.queue_free()

	var local_idx := _local_player_index()
	var inv: Dictionary = GameManager.players[local_idx].get("inventory", {}) if local_idx >= 0 and local_idx < GameManager.players.size() else {}

	for project in GameManager.CONSTRUCTION_PROJECTS:
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(450, 112)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var reqs: Dictionary = project["requirements"]
		var can_build := true
		var missing_count := 0
		var req_texts: Array[String] = []

		for req_id in reqs:
			var need := int(reqs[req_id])
			var have := int(inv.get(req_id, 0))
			var item_name := str(GameManager.ITEM_DEFINITIONS.get(req_id, {}).get("name", req_id))
			if have < need:
				can_build = false
				missing_count += (need - have)
				req_texts.append("%s %d/%d" % [item_name, have, need])
			else:
				req_texts.append("%s %d/%d(충족)" % [item_name, have, need])

		if can_build:
			UI.apply_panel_container(card, Color("143528"), Color("2ecc71"))
		elif missing_count == 1:
			UI.apply_panel_container(card, Color("2e2714"), Color("f1c40f"))
		else:
			UI.apply_panel_container(card, UI.NAVY_CARD, UI.BORDER_MUTED)

		var card_m := MarginContainer.new()
		card_m.add_theme_constant_override("margin_left", 12)
		card_m.add_theme_constant_override("margin_right", 12)
		card_m.add_theme_constant_override("margin_top", 8)
		card_m.add_theme_constant_override("margin_bottom", 8)
		card.add_child(card_m)

		var c_vbox := VBoxContainer.new()
		card_m.add_child(c_vbox)

		var name_row := HBoxContainer.new()
		c_vbox.add_child(name_row)

		var name_lbl := Label.new()
		name_lbl.text = str(project["name"])
		name_lbl.add_theme_font_size_override("font_size", 17)
		name_lbl.add_theme_color_override("font_color", UI.GOLD if can_build else UI.TEXT_BRIGHT)
		name_row.add_child(name_lbl)

		var status_badge := Label.new()
		if can_build:
			status_badge.text = " [내 부품 세트 충족]"
			status_badge.add_theme_color_override("font_color", Color("2ecc71"))
		elif missing_count == 1:
			status_badge.text = " [1개 부족!]"
			status_badge.add_theme_color_override("font_color", Color("f1c40f"))
		else:
			status_badge.text = " [%d개 부족]" % missing_count
			status_badge.add_theme_color_override("font_color", UI.TEXT_MUTED)
		status_badge.add_theme_font_size_override("font_size", 14)
		name_row.add_child(status_badge)

		var spacer := Control.new()
		spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_row.add_child(spacer)

		var stat_lbl := Label.new()
		stat_lbl.name = "RecipeEffect"
		stat_lbl.text = LEARNING_VILLAGE_UI.PROJECT_PURPOSES[GameManager.CONSTRUCTION_PROJECTS.find(project)]
		stat_lbl.add_theme_font_size_override("font_size", 15)
		stat_lbl.add_theme_color_override("font_color", UI.TEXT)
		c_vbox.add_child(stat_lbl)

		var req_lbl := Label.new()
		req_lbl.text = "필요 재료: " + ", ".join(req_texts)
		req_lbl.add_theme_font_size_override("font_size", 14)
		req_lbl.custom_minimum_size.y = 40.0
		req_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		req_lbl.add_theme_color_override("font_color", Color("a8c0d8") if can_build else UI.TEXT_MUTED)
		c_vbox.add_child(req_lbl)

		open_market_recipe_grid.add_child(card)


func _inspect_open_market_item(item_id: String, phase: int, is_hover: bool) -> void:
	if not open_market_inspect_label:
		return
	if not is_hover or item_id.is_empty():
		_open_market_hovered_item_id = ""
		if phase == GameManager.OpenMarketPhase.OFFERING:
			open_market_inspect_label.text = "내놓을 부품 위에 마우스를 올리면 사용처와 건설 완공 영향을 분석해 드립니다."
			open_market_inspect_label.add_theme_color_override("font_color", UI.TEXT_MUTED)
		else:
			open_market_inspect_label.text = "가져올 시장 부품 위에 마우스를 올리면 어떤 시설을 완성할 수 있는지 보여줍니다."
			open_market_inspect_label.add_theme_color_override("font_color", UI.GOLD)
		return

	_open_market_hovered_item_id = item_id
	var item_name := str(GameManager.ITEM_DEFINITIONS.get(item_id, {}).get("name", item_id))
	var local_idx := _local_player_index()
	var inv: Dictionary = GameManager.players[local_idx].get("inventory", {}) if local_idx >= 0 and local_idx < GameManager.players.size() else {}
	var owned := int(inv.get(item_id, 0))

	if phase == GameManager.OpenMarketPhase.OFFERING:
		var selected := int(open_market_offer_selection.get(item_id, 0))
		var remaining_after_sale := owned - selected
		var requiring_projects := _get_projects_requiring_item(item_id)
		var project_names: Array[String] = []
		for p in requiring_projects:
			project_names.append(str(p["name"]))

		var buildable_now := _get_player_buildable_projects(inv)
		var harms_buildable := false
		var harmed_projects: Array[String] = []
		for bp in buildable_now:
			if bp["requirements"].has(item_id):
				var need := int(bp["requirements"][item_id])
				if remaining_after_sale < need:
					harms_buildable = true
					harmed_projects.append(str(bp["name"]))

		var text := ""
		if harms_buildable:
			text = "[내 부품 점검] '%s'을(를) 교환하면 [%s]에 내가 제공할 부품이 줄어요. 이후 건설에는 팀 재료를 합칩니다. (보유 %d / 교환 %d)" % [item_name, ", ".join(harmed_projects), owned, selected]
			open_market_inspect_label.add_theme_color_override("font_color", Color("ff7979"))
		elif requiring_projects.is_empty():
			text = "[안내] '%s': 현재 필요한 시설이 없는 여유 부품입니다. (보유: %d개)" % [item_name, owned]
			open_market_inspect_label.add_theme_color_override("font_color", UI.TEXT_BRIGHT)
		else:
			text = "[분석] '%s': [%s] 등의 건설 재료입니다. (보유: %d개 / 판매예정: %d개 / 사용처: %d곳)" % [item_name, ", ".join(project_names), owned, selected, requiring_projects.size()]
			open_market_inspect_label.add_theme_color_override("font_color", Color("70d6ff"))
		open_market_inspect_label.text = text
	else:
		var opp := _get_item_completion_opportunity(item_id, inv)
		var completes: Array = opp["completes"]
		var advances: Array = opp["advances"]

		var text := ""
		if not completes.is_empty():
			text = "[내 부품 세트] '%s'을(를) 가져오면 [%s] 재료를 내가 모두 제공할 수 있어요. 시설을 놓아야 완공됩니다." % [item_name, ", ".join(completes)]
			open_market_inspect_label.add_theme_color_override("font_color", Color("ffd166"))
		elif not advances.is_empty():
			text = "[필요 부품] '%s' 획득 시 진행 가능한 시설: %s (현재 보유: %d개)" % [item_name, ", ".join(advances), owned]
			open_market_inspect_label.add_theme_color_override("font_color", Color("06d6a0"))
		else:
			var req_projects := _get_projects_requiring_item(item_id)
			if not req_projects.is_empty():
				var names: Array[String] = []
				for p in req_projects:
					names.append(str(p["name"]))
				text = "[시설 재료] '%s': [%s]의 필요 재료입니다. (현재 보유: %d개)" % [item_name, ", ".join(names), owned]
			else:
				text = "[시설 재료] '%s': 발전소 시설 재료입니다. (현재 보유: %d개)" % [item_name, owned]
			open_market_inspect_label.add_theme_color_override("font_color", UI.TEXT_MUTED)
		open_market_inspect_label.text = text


func _on_open_market_state_changed(state: Dictionary) -> void:
	if not bool(state.get("active", false)):
		_hide_open_market_panel()
		return
	_clear_transient_feedback()
	_hide_lap_reward_panel()
	_set_center_dice_visible(false, false)
	if turn_prompt_label:
		turn_prompt_label.visible = false
	if special_skill_button:
		special_skill_button.visible = false
	if victory_modal:
		victory_modal.visible = false
	if victory_dimmer:
		victory_dimmer.visible = false
	open_market_dimmer.visible = true
	open_market_panel.visible = true
	var phase := int(state.get("phase", GameManager.OpenMarketPhase.INACTIVE))
	if phase != _open_market_last_phase:
		_open_market_last_phase = phase
		if phase == GameManager.OpenMarketPhase.OFFERING:
			open_market_offer_selection = GameManager._create_empty_inventory()
	_refresh_open_market_panel(state)


func _refresh_open_market_panel(state: Dictionary) -> void:
	if not open_market_panel or not open_market_item_grid:
		return
	for child in open_market_item_grid.get_children():
		open_market_item_grid.remove_child(child)
		child.queue_free()
	var local_idx := _local_player_index()
	var phase := int(state.get("phase", GameManager.OpenMarketPhase.INACTIVE))
	var remaining_seconds := int(state.get("time_remaining", 0))
	open_market_timer_label.text = "%d초" % maxi(remaining_seconds, 0)
	open_market_timer_label.add_theme_color_override("font_color", UI.DANGER if remaining_seconds <= 5 else UI.GOLD)
	var submitted: Dictionary = state.get("submitted_players", {})
	var local_submitted := submitted.has(local_idx)
	var local_is_ai := local_idx >= 0 and local_idx < GameManager.players.size() and bool(GameManager.players[local_idx].get("is_ai", false))
	var inventory: Dictionary = GameManager.players[local_idx].get("inventory", {}) if local_idx >= 0 and local_idx < GameManager.players.size() else {}

	if phase == GameManager.OpenMarketPhase.OFFERING:
		open_market_title_label.text = "오픈마켓 · 비공개 판매 선택"
		open_market_status_label.text = "부품 교환 수량을 골라요. 이후 건설은 팀 재료를 합치며, 실제 제공한 부품 1개당 에너지 +2를 받아요."
		open_market_quota_label.text = "결정 완료 %d / %d명%s" % [submitted.size(), int(state.get("player_count", GameManager.players.size())), " · 내 선택 확정됨" if local_submitted else ""]

		var buildable_projects := _get_player_buildable_projects(inventory)
		if not buildable_projects.is_empty():
			var b_names: Array[String] = []
			for bp in buildable_projects:
				b_names.append(str(bp["name"]))
			open_market_guide_label.text = "[내 부품 세트] [%s] 재료를 내가 모두 제공할 수 있어요. 교환은 선택이며, 다음 단계에서 친구 재료도 합쳐 건설해요." % ", ".join(b_names)
			open_market_guide_label.add_theme_color_override("font_color", Color("ffd166"))
		else:
			var almost_ready: Array[String] = []
			for project in GameManager.CONSTRUCTION_PROJECTS:
				var missing := 0
				for req_id in project["requirements"]:
					missing += maxi(0, int(project["requirements"][req_id]) - int(inventory.get(req_id, 0)))
				if missing == 1:
					almost_ready.append(str(project["name"]))
			if not almost_ready.is_empty():
				open_market_guide_label.text = "[내 부품 점검] [%s] 재료 세트까지 1개 남았어요. 팀 재료는 이후 합쳐지며, 교환해서 어떤 부품을 제공할지 정할 수 있어요." % ", ".join(almost_ready)
				open_market_guide_label.add_theme_color_override("font_color", Color("70d6ff"))
			else:
				open_market_guide_label.text = "이 가이드는 내 부품을 점검해요. 교환하지 않아도 다음 단계에서 팀 재료를 합쳐 필요한 시설을 지을 수 있어요."
				open_market_guide_label.add_theme_color_override("font_color", UI.TEXT_BRIGHT)

		for item_id_variant in GameManager.ITEM_DEFINITIONS.keys():
			var item_id := str(item_id_variant)
			var owned := int(inventory.get(item_id, 0))
			var selected := clampi(int(open_market_offer_selection.get(item_id, 0)), 0, owned)
			open_market_offer_selection[item_id] = selected

			var is_crucial := false
			for bp in buildable_projects:
				if bp["requirements"].has(item_id):
					is_crucial = true
					break

			var tag := "완성재료" if is_crucial and owned > 0 else ""
			var button := _create_open_market_item_button(
				item_id,
				"%s\n판매 %d / 보유 %d" % [GameManager.ITEM_DEFINITIONS[item_id]["name"], selected, owned],
				tag,
				Color("f39c12") if is_crucial else Color("70d6ff"),
				is_crucial and owned > 0,
				phase
			)
			button.disabled = local_submitted or local_is_ai or owned <= 0
			button.tooltip_text = "누를 때마다 판매 수량이 1개씩 늘고, 최대 수량 다음에는 0개로 돌아갑니다."
			button.pressed.connect(_on_open_market_offer_item_pressed.bind(item_id, owned))
			open_market_item_grid.add_child(button)

		var selected_total := _get_inventory_total(open_market_offer_selection)
		open_market_confirm_button.visible = true
		open_market_confirm_button.disabled = local_submitted or local_is_ai
		open_market_confirm_button.text = "선택한 부품 %d개를 동시에 올리기" % selected_total if not local_submitted else "판매 선택 확정 · 다른 플레이어를 기다리는 중"
	else:
		open_market_title_label.text = "오픈마켓 · 선착순 부품 획득"
		var allowances: Dictionary = state.get("allowances", {})
		var taken_counts: Dictionary = state.get("taken_counts", {})
		var allowance := int(allowances.get(local_idx, 0))
		var taken := int(taken_counts.get(local_idx, 0))
		var quota_remaining := maxi(0, allowance - taken)
		open_market_status_label.text = "시장에 공개된 부품을 누르세요. 먼저 도착한 요청이 가져갑니다!"
		open_market_quota_label.text = "내가 올린 부품 %d개 · 가져갈 수 있는 부품 %d개 남음" % [allowance, quota_remaining]
		var stock: Dictionary = state.get("stock", {})

		var immediate_wins: Array[String] = []
		for item_id_variant in stock.keys():
			var item_id := str(item_id_variant)
			if int(stock.get(item_id, 0)) <= 0:
				continue
			var opp := _get_item_completion_opportunity(item_id, inventory)
			var completes: Array = opp["completes"]
			for c in completes:
				if not immediate_wins.has(str(c)):
					immediate_wins.append(str(c))

		if not immediate_wins.is_empty():
			open_market_guide_label.text = "[내 부품 세트 기회] [%s] 재료를 내가 모두 제공할 수 있는 부품이 있어요. 이후 팀 재료를 합쳐 시설을 놓으면 완공됩니다." % ", ".join(immediate_wins)
			open_market_guide_label.add_theme_color_override("font_color", Color("ffd166"))
		else:
			open_market_guide_label.text = "내가 제공할 부품을 골라요. 다음 건설에서는 팀 재료를 합치고, 실제 제공한 부품 1개당 에너지 +2를 받아요."
			open_market_guide_label.add_theme_color_override("font_color", UI.TEXT_BRIGHT)

		for item_id_variant in GameManager.ITEM_DEFINITIONS.keys():
			var item_id := str(item_id_variant)
			var amount := int(stock.get(item_id, 0))
			var opp := _get_item_completion_opportunity(item_id, inventory)
			var completes: Array = opp["completes"]
			var advances: Array = opp["advances"]

			var tag := ""
			var tag_color := Color("70d6ff")
			var highlight := false

			if not completes.is_empty() and amount > 0:
				tag = "세트 충족"
				tag_color = Color("ffd166")
				highlight = true
			elif not advances.is_empty() and amount > 0:
				tag = "필요"
				tag_color = Color("06d6a0")

			var button := _create_open_market_item_button(
				item_id,
				"%s\n시장 재고 ×%d" % [GameManager.ITEM_DEFINITIONS[item_id]["name"], amount],
				tag,
				tag_color,
				highlight,
				phase
			)
			button.disabled = local_is_ai or quota_remaining <= 0 or amount <= 0
			button.tooltip_text = "클릭하면 이 부품 1개를 선착순으로 가져옵니다."
			button.pressed.connect(_on_open_market_take_item_pressed.bind(item_id))
			open_market_item_grid.add_child(button)

		open_market_confirm_button.visible = false

	_inspect_open_market_item(_open_market_hovered_item_id, phase, not _open_market_hovered_item_id.is_empty())


func _create_open_market_item_button(item_id: String, label_text: String, tag_text: String, tag_color: Color, highlight: bool, phase: int) -> Button:
	var item_data: Dictionary = GameManager.ITEM_DEFINITIONS[item_id]
	var button := Button.new()
	button.custom_minimum_size = Vector2(265, 74)
	button.add_theme_font_size_override("font_size", 18)
	button.add_theme_constant_override("icon_max_width", 38)
	button.text = ("[%s] " % tag_text if not tag_text.is_empty() else "") + label_text
	button.icon = load(str(item_data["asset"]))
	button.expand_icon = true
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	if highlight:
		UI.apply_primary_button(button)
		button.add_theme_color_override("icon_normal_color", Color.WHITE)
	elif not tag_text.is_empty():
		UI.apply_secondary_button(button, tag_color)
	else:
		UI.apply_secondary_button(button, UI.TEAL)

	button.mouse_entered.connect(_inspect_open_market_item.bind(item_id, phase, true))
	button.mouse_exited.connect(_inspect_open_market_item.bind(item_id, phase, false))
	return button


func _on_open_market_offer_item_pressed(item_id: String, owned: int) -> void:
	var selected := int(open_market_offer_selection.get(item_id, 0)) + 1
	open_market_offer_selection[item_id] = 0 if selected > owned else selected
	_inspect_open_market_item(item_id, GameManager.OpenMarketPhase.OFFERING, true)
	_refresh_open_market_panel(GameManager.get_open_market_state())


func _on_open_market_offer_confirmed() -> void:
	var local_idx := _local_player_index()
	if NetworkManager.is_online:
		NetworkManager.request_open_market_offer(local_idx, open_market_offer_selection)
	else:
		GameManager.submit_open_market_offer(local_idx, open_market_offer_selection)


func _on_open_market_take_item_pressed(item_id: String) -> void:
	var local_idx := _local_player_index()
	if NetworkManager.is_online:
		NetworkManager.request_open_market_take(local_idx, item_id)
	else:
		GameManager.take_open_market_item(local_idx, item_id)


func _hide_open_market_panel() -> void:
	if open_market_dimmer:
		open_market_dimmer.visible = false
	if open_market_panel:
		open_market_panel.visible = false
	if open_market_recipe_popover:
		open_market_recipe_popover.visible = false
	_open_market_last_phase = -1
	open_market_offer_selection.clear()

func _on_game_time_changed(remaining_seconds: int, _total_seconds: int) -> void:
	if not game_time_label:
		return
	var minutes := remaining_seconds / 60
	var seconds := remaining_seconds % 60
	game_time_label.text = "%02d:%02d" % [minutes, seconds]
	game_time_label.add_theme_color_override("font_color", Color("ff6b55") if remaining_seconds <= 60 else UI.GOLD)

func _refresh_special_skill_button() -> void:
	if special_skill_button == null:
		return
	if GameManager.players.is_empty():
		special_skill_button.disabled = true
		return
	var local_idx := _local_player_index()
	if local_idx < 0 or local_idx >= GameManager.players.size():
		special_skill_button.disabled = true
		return
	var local_player: Dictionary = GameManager.players[local_idx]
	var skill := GameManager.get_player_special_skill(local_idx)
	var skill_energy := int(local_player.get("skill_energy", 0))
	var cost := int(skill.get("cost", 0))
	if not skill_discovered and skill_energy >= cost and cost > 0:
		skill_discovered = true
		skill_intro_pending = true
	special_skill_button.visible = skill_discovered and not GameManager.guided_tutorial_active and GameManager.is_game_active and not GameManager.village_construction_active
	if GameManager.current_turn_idx == local_idx and GameManager.special_skill_used_this_turn:
		special_skill_button.text = "%s\n이번 턴 사용 완료" % skill["name"]
	else:
		special_skill_button.text = "%s\n퀴즈 힘 %d/%d SP" % [skill["name"], skill_energy, cost]
	var target_label := "자신" if skill.get("target_type") == "self" else ("플레이어" if skill.get("target_type") == "player" else "게임판 타일")
	special_skill_button.tooltip_text = "%s\n대상: %s · 퀴즈 특수 에너지 %d / %d" % [skill["description"], target_label, skill_energy, cost]
	var local_is_human := not bool(local_player.get("is_ai", false))
	special_skill_button.disabled = not local_is_human or not GameManager.can_use_special_skill(local_idx) or GameManager.guided_tutorial_active

func _on_special_skill_pressed() -> void:
	if GameManager.guided_tutorial_active:
		return
	var local_idx := _local_player_index()
	if not GameManager.can_use_special_skill(local_idx):
		_show_event_banner("특수기술은 내 턴에, 퀴즈 정답으로 모은 특수 에너지가 충분할 때 사용할 수 있습니다.")
		_refresh_special_skill_button()
		return
	active_special_skill_player_idx = local_idx
	active_special_skill = GameManager.get_player_special_skill(local_idx)
	if active_special_skill.get("target_type") == "self":
		_try_activate_special_skill(local_idx)
		return
	if special_skill_target_panel:
		special_skill_title_label.text = "%s  ·  필요 SP %d" % [active_special_skill["name"], int(active_special_skill["cost"])]
		special_skill_description_label.text = str(active_special_skill["description"])
		if active_special_skill.get("target_type") == "player":
			special_skill_target_hint_label.text = "상단의 플레이어 카드를 눌러 대상을 지정하세요."
		elif active_special_skill.get("effect") == "move":
			var valid_targets := GameManager.get_valid_special_skill_targets(active_special_skill_player_idx)
			special_skill_target_hint_label.text = "게임판에서 밝게 표시된 타일을 선택하세요."
			special_skill_tile_targets_changed.emit(valid_targets)
		else:
			special_skill_target_hint_label.text = "게임판의 타일을 눌러 대상을 지정하세요."
		special_skill_target_panel.visible = true
	special_skill_button.disabled = true
	_refresh_primary_action_controls()
	# The target picker itself remains visible until confirmation/cancel.

func _is_special_skill_player_targeting() -> bool:
	return active_special_skill_player_idx >= 0 and str(active_special_skill.get("target_type", "")) == "player"

func try_select_special_skill_tile(tile_index: int) -> bool:
	if active_special_skill_player_idx < 0 or str(active_special_skill.get("target_type", "")) != "tile":
		return false
	_try_activate_special_skill(tile_index)
	return true

func _try_activate_special_skill(target_index: int) -> void:
	if active_special_skill_player_idx < 0:
		return
	if NetworkManager.is_online:
		NetworkManager.request_special_skill(active_special_skill_player_idx, target_index)
		_cancel_special_skill_targeting()
		return
	if GameManager.use_special_skill(active_special_skill_player_idx, target_index):
		_cancel_special_skill_targeting()
		_refresh_special_skill_button()

func _cancel_special_skill_targeting() -> void:
	special_skill_tile_targets_changed.emit([])
	active_special_skill_player_idx = -1
	active_special_skill.clear()
	if special_skill_target_panel:
		special_skill_target_panel.visible = false
	_refresh_special_skill_button()
	_refresh_primary_action_controls()


func close_top_overlay() -> bool:
	if learning_village_ui.material_info.close_if_open(): return true
	if village_map and village_map.cancel_selection():
		if build_instruction_label:
			build_instruction_label.text = "시설 선택 → 빛나는 칸 클릭 · 드래그도 가능해요"
		return true
	if open_market_recipe_popover and open_market_recipe_popover.visible:
		open_market_recipe_popover.visible = false
		return true
	if special_skill_target_panel and special_skill_target_panel.visible:
		_cancel_special_skill_targeting()
		return true
	return false


func _refresh_primary_action_controls() -> void:
	var action_ready := false
	var is_local_turn := false
	if GameManager and not GameManager.players.is_empty():
		var local_idx := _local_player_index()
		is_local_turn = local_idx >= 0 and GameManager.current_turn_idx == local_idx and not bool(GameManager.players[local_idx].get("is_ai", false))
		action_ready = is_local_turn and GameManager.current_state == GameManager.TurnState.WAIT_ACTION and active_special_skill_player_idx < 0 and not is_blocking_overlay_visible()
		if GameManager.guided_tutorial_active:
			action_ready = action_ready and GameManager.guided_tutorial_step == "dice"
	# The dice face / target picker are the action surfaces. Do not repeat the
	# same instruction in a large banner across the middle of the board.
	if turn_prompt_label:
		turn_prompt_label.visible = false
	var turn_plate := get_node_or_null("TurnPromptPlate") as Control
	if turn_plate:
		turn_plate.hide()
	# 굴림 중에는 결과 연출이 끝날 때까지 오른쪽 주사위를 유지합니다.
	if GameManager and GameManager.current_state == GameManager.TurnState.ROLLING_DICE:
		_set_center_dice_visible(true, false)
	else:
		_set_center_dice_visible(action_ready, action_ready)
	if skill_intro_pending and action_ready and not special_skill_button.disabled and _board_feedback_allowed():
		skill_intro_pending = false
		var skill := GameManager.get_player_special_skill(_local_player_index())
		_show_event_banner("퀴즈 정답으로 모은 힘을 써 봐요! 주사위 전에 %d SP로 ‘%s’을 쓸 수 있어요." % [int(skill["cost"]), skill["name"]])


func _on_special_skill_completed(player_idx: int) -> void:
	if player_idx != _local_player_index():
		return
	_refresh_special_skill_button()
	_refresh_primary_action_controls()
	if turn_prompt_label:
		turn_prompt_label.text = "특수기술 완료  •  오른쪽 주사위를 클릭하세요"
		turn_prompt_label.add_theme_color_override("font_color", UI.GOLD)
		_animate_turn_prompt()


func play_special_skill_cinematic(player_idx: int, skill: Dictionary, screen_position: Vector2) -> void:
	var cinematic := SPECIAL_SKILL_CINEMATIC.new()
	cinematic.name = "SpecialSkillCinematic"
	add_child(cinematic)
	cinematic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cinematic.z_index = 40
	var character_color := UI.TEAL
	if GameManager and player_idx >= 0 and player_idx < GameManager.players.size():
		character_color = GameManager.players[player_idx].get("char_color", UI.TEAL)
	cinematic.setup(skill, screen_position, character_color)

func show_tile_info(tile_data: Dictionary) -> void:
	_show_event_banner("%02d번  •  %s\n%s" % [tile_data.get("index", 0), tile_data.get("name", "타일"), tile_data.get("desc", "")])

func show_zoom_level(percent: int) -> void:
	_show_event_banner("보드 확대/축소  •  %d%%" % percent)

func _on_kingdom_progress_changed(projects_built: int, total_projects: int, health: int) -> void:
	_update_kingdom_mission(projects_built, total_projects, health)
	_update_kingdom_visual(health)
	_refresh_built_project_images()

func _update_kingdom_mission(projects_built: int, total_projects: int, _health: int) -> void:
	if kingdom_progress_bar:
		kingdom_progress_bar.max_value = max(total_projects, 1)
		kingdom_progress_bar.value = clampi(projects_built, 0, total_projects)
	if kingdom_status_label:
		var shown_player_idx := clampi(_local_player_index(), 0, max(GameManager.players.size() - 1, 0))
		var material_total := _get_inventory_total(GameManager.players[shown_player_idx].get("inventory", {})) if not GameManager.players.is_empty() else 0
		# 이 패널은 현재 플레이어의 개인 재료를 보여주므로, 마을 전체 공동 지수를
		# 개인 능력치처럼 함께 표시하지 않습니다.
		kingdom_status_label.text = "개인 재료 %d개  •  공동 건설 %d / %d" % [material_total, projects_built, total_projects]

func _on_player_inventory_changed(player_idx: int, inventory: Dictionary) -> void:
	var local_idx := _local_player_index()
	if player_idx == local_idx:
		if _inventory_snapshot_ready and not GameManager.village_construction_active:
			for item_id in inventory:
				var gained := int(inventory[item_id]) - int(_inventory_snapshot.get(item_id, 0))
				if gained > 0:
					if is_blocking_overlay_visible():
						if learning_village_ui.screen == "component":
							_pending_material_deliveries[str(item_id)] = int(_pending_material_deliveries.get(str(item_id), 0)) + gained
					else:
						_play_material_delivery(str(item_id), gained)
		_update_inventory(player_idx, inventory)
	if player_idx == local_idx:
		_update_kingdom_mission(GameManager.projects_built, GameManager.CONSTRUCTION_PROJECTS.size(), GameManager.kingdom_health)
		if not GameManager.pending_lap_reward.is_empty() and int(GameManager.pending_lap_reward.get("player_idx", -1)) == local_idx and lap_reward_remaining_label:
			lap_reward_remaining_label.text = "%s님, 원하는 발전소 부품을 고르세요  ·  남은 선택 %d개" % [GameManager.players[local_idx]["name"], int(GameManager.pending_lap_reward.get("remaining", 0))]
	if GameManager.village_construction_active:
		_refresh_construction_choices()

func _configure_inventory_item_icons() -> void:
	if not item_icons:
		return
	item_icons.visible = false
	item_icons.add_theme_constant_override("separation", 2)
	for item_id_variant in GameManager.ITEM_DEFINITIONS:
		var item_id := str(item_id_variant)
		var item_data: Dictionary = GameManager.ITEM_DEFINITIONS[item_id]
		var item_box := item_icons.get_node_or_null(item_id) as VBoxContainer
		if not item_box:
			item_box = VBoxContainer.new()
			item_box.name = item_id
			item_box.alignment = BoxContainer.ALIGNMENT_CENTER
			item_icons.add_child(item_box)
			var icon := TextureRect.new()
			icon.name = "Icon"
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			item_box.add_child(icon)
			var count := Label.new()
			count.name = "Count"
			count.text = "×0"
			count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			count.add_theme_color_override("font_color", Color(1, 0.92, 0.58))
			count.add_theme_font_size_override("font_size", 10)
			item_box.add_child(count)
		item_box.custom_minimum_size = Vector2(24, 0)
		var icon_node := item_box.get_node_or_null("Icon") as TextureRect
		if icon_node:
			icon_node.custom_minimum_size = Vector2(23, 31)
			icon_node.tooltip_text = str(item_data["name"])
			icon_node.texture = load(str(item_data["asset"]))


func _create_construction_guide() -> void:
	construction_guide_panel.hide()
	adventure_planner = ADVENTURE_PLANNER.new()
	adventure_planner.name = "AdventurePlanner"
	adventure_planner.z_index = 3
	add_child(adventure_planner)
	guide_inventory_count_labels = adventure_planner.inventory_labels
	guide_recipe_cards = adventure_planner.recipe_cards

func _refresh_construction_guide(_player_idx: int, inventory: Dictionary) -> void:
	adventure_planner.refresh(inventory)

func _update_inventory(player_idx: int, inventory: Dictionary) -> void:
	_inventory_snapshot = inventory.duplicate()
	_inventory_snapshot_ready = true
	if not item_icons:
		return
	for item_id in GameManager.ITEM_DEFINITIONS:
		var count_label := item_icons.get_node_or_null("%s/Count" % item_id) as Label
		if count_label:
			count_label.text = "×%d" % inventory.get(item_id, 0)
	_refresh_construction_guide(player_idx, inventory)

func _play_material_delivery(item_id: String, gained: int) -> void:
	if not _board_feedback_allowed() or not GameManager.ITEM_DEFINITIONS.has(item_id) or _reward_flight_count >= 4:
		return
	var token := PanelContainer.new()
	token.name = "MaterialDelivery"
	token.set_meta("material_delivery", true)
	token.mouse_filter = Control.MOUSE_FILTER_IGNORE
	token.z_index = 90
	token.custom_minimum_size = Vector2(82, 64)
	token.add_theme_stylebox_override("panel", UI.padded_panel(UI.PANEL_RAISED, UI.GOLD, 6.0, 14))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	token.add_child(row)
	var icon := _create_asset_texture_rect(str(GameManager.ITEM_DEFINITIONS[item_id]["asset"]), Vector2(44, 44))
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	var amount := Label.new()
	amount.text = "+%d" % gained
	amount.add_theme_font_size_override("font_size", 22)
	amount.add_theme_color_override("font_color", UI.GOLD)
	amount.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(amount)
	add_child(token)
	var source := Vector2(size.x * 0.5, 150.0)
	var local_idx := _local_player_index()
	if local_idx >= 0 and local_idx < player_panel_nodes.size():
		source = player_panel_nodes[local_idx].get_global_rect().get_center() - global_position + Vector2(-40, 72)
	token.position = source
	token.pivot_offset = Vector2(41, 32)
	token.scale = Vector2(0.72, 0.72)
	_reward_flight_count += 1
	var tween := token.create_tween()
	tween.tween_property(token, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(0.42)
	tween.tween_method(func(progress: float):
		var target := Vector2(size.x - 168.0, size.y - 68.0)
		token.position = source.lerp(target, progress) + Vector2(0, -sin(progress * PI) * 55.0)
		token.scale = Vector2.ONE.lerp(Vector2(0.48, 0.48), progress)
	, 0.0, 1.0, 0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(token, "modulate:a", 0.0, 0.12)
	tween.tween_callback(func():
		_reward_flight_count = maxi(0, _reward_flight_count - 1)
		token.queue_free()
	)

func _clear_transient_feedback() -> void:
	_pending_material_deliveries.clear()
	if event_banner_tween and event_banner_tween.is_valid():
		event_banner_tween.kill()
	if event_banner:
		event_banner.hide()
	for child in get_children():
		if child.has_meta("material_delivery"):
			remove_child(child)
			child.queue_free()
	_reward_flight_count = 0

func _deliver_pending_materials() -> void:
	var pending := _pending_material_deliveries.duplicate()
	_pending_material_deliveries.clear()
	for item_id in pending:
		_play_material_delivery(str(item_id), int(pending[item_id]))

func _board_feedback_allowed() -> bool:
	return not is_blocking_overlay_visible() and not GameManager.village_construction_active and GameManager.energy_trial.is_empty() and GameManager.active_minigame.is_empty() and GameManager.active_quiz_data.is_empty() and not GameManager.open_market_active

func _get_inventory_total(inventory: Dictionary) -> int:
	var total := 0
	for item_count in inventory.values():
		total += int(item_count)
	return total

func update_all_player_panels() -> void:
	for i in range(GameManager.players.size()):
		if i < player_panel_nodes.size():
			var p_data = GameManager.players[i]
			var panel = player_panel_nodes[i]
			var is_current := i == GameManager.current_turn_idx
			var details := panel.find_child("PlayerDetails", true, false) as Control
			details.visible = is_current or not portrait_board
			if portrait_board:
				panel.custom_minimum_size = Vector2(235, 76) if is_current else Vector2(80, 76)
			else:
				panel.custom_minimum_size = Vector2(310, 82) if is_current else Vector2(232, 64)
			var avatar := panel.find_child("Avatar", true, false) as TextureRect
			if avatar:
				avatar.custom_minimum_size = Vector2(58, 58) if is_current else Vector2(44, 44)
			var stat_lbl = panel.find_child("StatLabel", true, false)
			if stat_lbl:
				var energy_rank := 1
				for other in GameManager.players:
					if int(other.get("energy", 0)) > int(p_data.get("energy", 0)): energy_rank += 1
				stat_lbl.text = "에너지 %d · %d위" % [p_data.get("energy", 0), energy_rank]
				if GameManager.total_turns == 0:
					stat_lbl.text = "내 차례" if is_current and i == _local_player_index() else ("현재 차례" if is_current else "함께 탐험")
				elif is_current and not portrait_board:
					stat_lbl.text += ("\n퀴즈 힘 %d SP · " % p_data.get("skill_energy", 0) if skill_discovered else "\n") + "%d번 칸" % p_data["position"]
				stat_lbl.add_theme_font_size_override("font_size", 20)
				panel.tooltip_text = "%s · 현재 에너지 순위\n종료 시 이동 보상이 합산됩니다.\n%s클릭하면 상세 상태를 볼 수 있어요." % [str(p_data.get("name", "")), "방패 보유 · " if p_data.get("shield", false) else ""]
			var name_label := panel.find_child("NameLabel", true, false) as Label
			if name_label:
				name_label.text = str(p_data.get("name", "")) + (" · 나" if i == _local_player_index() else "")
				name_label.add_theme_font_size_override("font_size", 20 if is_current else 18)
			var turn_marker = panel.find_child("TurnMarker", true, false)
				
			# 현재 턴 플레이어는 밝은 초록 골드 테두리 및 펄스
			var sb = panel.get_theme_stylebox("panel") as StyleBoxFlat
			if sb:
				var player_color: Color = p_data.get("char_color", Color(0.4, 0.5, 0.6))
				if is_current:
					sb.bg_color = UI.PANEL_RAISED
					sb.border_color = UI.GOLD
					sb.set_border_width_all(1)
					sb.border_width_bottom = 4
					panel.modulate = Color.WHITE
				else:
					sb.bg_color = UI.INK
					sb.border_color = player_color.darkened(0.35)
					sb.set_border_width_all(1)
					sb.border_width_left = 3
					panel.modulate = Color.WHITE
			if turn_marker:
				turn_marker.visible = is_current
	_refresh_special_skill_button()

func _on_turn_changed(turn_idx: int) -> void:
	_cancel_special_skill_targeting()
	update_all_player_panels()
	if turn_prompt_label:
		turn_prompt_label.visible = true
	var cur_p = GameManager.players[turn_idx]
	var local_idx := _local_player_index()
	if local_idx >= 0 and local_idx < GameManager.players.size():
		_update_inventory(local_idx, GameManager.players[local_idx].get("inventory", {}))
	_update_kingdom_mission(GameManager.projects_built, GameManager.CONSTRUCTION_PROJECTS.size(), GameManager.kingdom_health)
	var is_my_turn = (turn_idx == local_idx and not cur_p["is_ai"])
	if turn_prompt_label:
		if is_my_turn:
			turn_prompt_label.text = "내 턴 · 주사위 또는 특수기술 선택"
			turn_prompt_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.32))
		else:
			turn_prompt_label.text = "%s의 턴 · 진행을 지켜봐요" % cur_p["name"]
			turn_prompt_label.add_theme_color_override("font_color", Color(0.48, 0.9, 0.86))
		_animate_turn_prompt()
	_refresh_primary_action_controls()

func _on_center_dice_pressed() -> void:
	var local_idx := _local_player_index()
	if not GameManager or GameManager.current_turn_idx != local_idx or GameManager.current_state != GameManager.TurnState.WAIT_ACTION:
		return
	if GameManager.guided_tutorial_active and GameManager.guided_tutorial_step != "dice":
		return
	_set_center_dice_visible(true, false)
	if turn_prompt_label:
		turn_prompt_label.text = "오른쪽 주사위가 회전합니다!"
	if NetworkManager.is_online:
		NetworkManager.request_roll_dice(local_idx)
	else:
		GameManager.execute_roll_dice(local_idx)

func _on_player_moved(_p_idx: int, _from_t: int, _to_t: int) -> void:
	update_all_player_panels()

func _on_player_state_changed(_p_idx: int) -> void:
	update_all_player_panels()
	_refresh_special_skill_button()
	_refresh_primary_action_controls()

func _on_dice_rolled(_p_idx: int, val: int) -> void:
	if not dice_value_label:
		return
	_cancel_special_skill_targeting()
	dice_value_label.add_theme_color_override("font_color", UI.GOLD)
	# 화면 중앙에서 0.7초간 눈금과 회전을 바꾸고 결과를 공개한 뒤,
	# GameManager의 1.1초 굴림 시간이 끝나는 순간 주사위를 숨깁니다.
	_set_center_dice_visible(true, false)
	if dice_tween and dice_tween.is_valid():
		dice_tween.kill()
	dice_face.pivot_offset = dice_face.size * 0.5
	dice_face.rotation = 0.0
	dice_face.scale = Vector2.ONE
	dice_tween = create_tween()
	for frame in range(7):
		var rolling_value := ((val + frame * 3) % 6) + 1
		dice_tween.tween_callback(_set_dice_roll_frame.bind(rolling_value))
		dice_tween.tween_property(dice_face, "rotation", PI * 0.5, 0.10).as_relative().set_trans(Tween.TRANS_QUAD)
	dice_tween.tween_callback(_show_dice_result.bind(val))
	dice_tween.tween_property(dice_face, "scale", Vector2(1.18, 1.18), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	dice_tween.tween_property(dice_face, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	dice_tween.tween_interval(0.14)
	dice_tween.tween_callback(_set_center_dice_visible.bind(false, false))

func _on_dice_input_time_changed(player_idx: int, remaining_seconds: int) -> void:
	if player_idx != _local_player_index() or not dice_value_label or not GameManager or GameManager.current_state != GameManager.TurnState.WAIT_ACTION:
		return
	dice_value_label.text = "연습용 주사위" if GameManager.guided_tutorial_active else "%d초 남음" % maxi(remaining_seconds, 0)
	dice_value_label.add_theme_color_override("font_color", UI.DANGER if remaining_seconds <= 3 else UI.GOLD)

func _set_dice_roll_frame(rolling_value: int) -> void:
	dice_face.value = rolling_value
	dice_value_label.text = "굴리는 중  ·  %d" % rolling_value

func _show_dice_result(value: int) -> void:
	dice_face.rotation = 0.0
	dice_face.value = value
	dice_value_label.text = "결과  ·  %d" % value

func _set_center_dice_visible(should_show: bool, clickable: bool) -> void:
	if GameManager.guided_tutorial_active and GameManager.guided_tutorial_step != "dice":
		clickable = false
	if center_dice_panel:
		center_dice_panel.visible = should_show
	if center_dice_button:
		center_dice_button.visible = should_show
		center_dice_button.disabled = not clickable
		if should_show and clickable and center_dice_button.is_visible_in_tree() and not GameManager.adventure_waiting_for_start:
			var focus_owner := get_viewport().gui_get_focus_owner()
			if focus_owner == null or (adventure_planner and focus_owner == adventure_planner.tutorial_button):
				center_dice_button.grab_focus()
	if should_show and clickable:
		dice_face.rotation = 0.0
		dice_face.scale = Vector2.ONE
		var remaining_seconds := ceili(GameManager.dice_input_time_remaining) if GameManager else 20
		dice_value_label.text = "연습용 주사위" if GameManager.guided_tutorial_active else "%d초 남음" % maxi(remaining_seconds, 0)
		dice_value_label.add_theme_color_override("font_color", UI.DANGER if remaining_seconds <= 3 else UI.GOLD)

func _on_status_message_posted(msg: String) -> void:
	if status_ticker_label:
		status_ticker_label.text = _readable_status(msg)
	var status_panel := get_node_or_null("TopHUD/StatusTicker") as Control
	if status_panel:
		status_panel.hide()
	# Current-turn cards and the dice already communicate routine progress.
	# Meaningful events get one readable banner, not three simultaneous copies.
	if msg.contains("턴입니다") or msg.contains("주사위") or msg.contains("생각 중"):
		return
	if GameManager.adventure_waiting_for_start or GameManager.guided_tutorial_active:
		return
	_show_event_banner(msg)

func _make_field_actions() -> void:
	for idx in 2:
		var button := Button.new()
		button.name = "JournalButton" if idx == 0 else "SchoolButton"
		button.text = "내 탐구 수첩" if idx == 0 else "학교 비상 전원"
		button.add_theme_font_size_override("font_size", 19)
		button.position = Vector2(28 + idx * 237, 616)
		button.size = Vector2(222, 50)
		if idx == 0: UI.apply_primary_button(button)
		else: UI.apply_secondary_button(button)
		button.pressed.connect(_open_field_activity.bind(idx))
		victory_modal.add_child(button)
		button.hide()
		field_actions.append(button)
	save_village_button.text = "마을 그림 저장"
	lobby_return_button.text = "로비로 돌아가기"
	for idx in 2:
		var button: Button = [save_village_button, lobby_return_button][idx]
		button.position = Vector2(502 + idx * 237, 616)
		button.size = Vector2(222, 50)
		button.add_theme_font_size_override("font_size", 19)

func _open_field_activity(idx: int) -> void:
	if is_instance_valid(field_activity) or not victory_modal.visible or GameManager.village_construction_active: return
	var record := _field_record()
	if idx == 0 and record.is_empty(): return
	field_activity = Journal.new() if idx == 0 else SchoolMission.new()
	victory_modal.hide()
	add_child(field_activity)
	field_activity.z_index = 180
	field_activity.closed.connect(_restore_field_actions.bind(idx), CONNECT_ONE_SHOT)
	if idx == 0: field_activity.setup(record)

func _restore_field_actions(idx: int) -> void:
	field_activity = null
	victory_modal.show()
	field_actions[idx].grab_focus.call_deferred()

func _field_record() -> Dictionary:
	var seat := _local_player_index()
	var plan := GameManager.get_team_plan_state()
	var trial := GameManager.get_energy_trial_state()
	if seat < 0 or seat >= GameManager.players.size() or seat >= trial.get("players", []).size(): return {}
	var player: Dictionary = GameManager.players[seat]
	var project := int(plan.get("choices", {}).get(seat, -1))
	var reason := int(plan.get("reasons", {}).get(seat, -1))
	var previous := GameManager.previous_energy_trial
	var request := int(plan.get("request", 0))
	return {
		"name": player.name, "avatar": player.get("char_icon", ""),
		"project": GameManager.CONSTRUCTION_PROJECTS[project].name if project >= 0 else "모둠 계획",
		"built": project in GameManager.built_project_ids,
		"donated": GameManager.built_project_owners.get(project, 0) == -1,
		"reason": Challenge.reason(project, reason) if reason >= 0 else "이 시설을 추천한 이유를 친구에게 말해 보세요.",
		"weather": Challenge.weather_name(GameManager.trial_weather()),
		"resident": Challenge.REQUESTS[request] if request else "",
		"day": roundi(trial.daytime_coverage * 100), "night": roundi(trial.night_coverage * 100),
		"personal_night": roundi(trial.players[seat].night_coverage * 100),
		"previous_night": -1 if previous.is_empty() else roundi(previous.night_coverage * 100),
		"cause": trial.summary.get("cause", "")
	}

func _on_game_over(rankings: Array) -> void:
	_clear_transient_feedback()
	_hide_lap_reward_panel()
	_hide_open_market_panel()
	_set_center_dice_visible(false, false)
	if turn_prompt_label:
		turn_prompt_label.visible = false
	if special_skill_button:
		special_skill_button.visible = false
	_set_village_construction_controls(false)
	if victory_modal:
		victory_modal.visible = false
	if victory_dimmer:
		victory_dimmer.visible = false
	if victory_title:
		victory_title.text = "성공! 에너지 위기에서 마을을 구했어요" if GameManager.kingdom_recovered else "마을을 구하기 위한 다음 계획"
	if rescue_story_label:
		rescue_story_label.visible = false
	if victory_rankings_label:
		victory_rankings_label.visible = false
	_update_kingdom_visual(GameManager.kingdom_health)
	_refresh_built_project_images()
	_refresh_ranking_cards(rankings)
	_play_ending_cinematic(GameManager.kingdom_recovered, rankings)

func _play_ending_cinematic(is_success: bool, rankings: Array) -> void:
	if is_instance_valid(ending_cinematic):
		ending_cinematic.queue_free()
	ending_cinematic = ENDING_CINEMATIC.new()
	ending_cinematic.name = "EndingCinematic"
	var trial: Dictionary = GameManager.get_energy_trial_state()
	ending_cinematic.setup(is_success, GameManager.kingdom_health, GameManager.VILLAGE_RECOVERY_TARGET, rankings, trial.get("summary", trial))
	ending_cinematic.animation_finished.connect(_show_game_over_results.bind(rankings.duplicate(true)), CONNECT_ONE_SHOT)
	add_child(ending_cinematic)

func _show_game_over_results(_rankings: Array) -> void:
	ending_cinematic = null
	if not victory_modal:
		return
	if victory_dimmer:
		victory_dimmer.visible = true
	victory_modal.visible = true
	if not field_actions.is_empty(): field_actions[0].grab_focus()
	victory_modal.modulate = Color(1, 1, 1, 0)
	victory_modal.scale = Vector2(0.92, 0.92)
	victory_modal.pivot_offset = victory_modal.size / 2.0
	var modal_tween = create_tween().set_parallel(true)
	modal_tween.tween_property(victory_modal, "modulate", Color.WHITE, 0.25)
	modal_tween.tween_property(victory_modal, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _on_village_construction_started(_inventories: Array) -> void:
	_clear_transient_feedback()
	_hide_open_market_panel()
	if turn_prompt_label:
		turn_prompt_label.visible = false
	if special_skill_button:
		special_skill_button.visible = false
	_hide_lap_reward_panel()
	if not victory_modal:
		return
	if victory_dimmer:
		victory_dimmer.visible = true
	victory_modal.visible = true
	victory_modal.modulate = Color.WHITE
	victory_modal.scale = Vector2.ONE
	if victory_title:
		victory_title.text = "모은 부품으로 마을 발전소 짓기"
		var request := int(GameManager.team_plan.get("request", 0))
		if request or GameManager.trial_weather() != "clear":
			victory_title.text = "마을 건설    /    %s    ·    %s" % [Challenge.weather_name(GameManager.trial_weather()), Challenge.REQUESTS[request]]
	if rescue_story_label:
		rescue_story_label.visible = false
	if save_status_label:
		save_status_label.text = ""
	_set_village_construction_controls(true)
	_update_kingdom_visual(GameManager.kingdom_health)
	_refresh_built_project_images()
	_refresh_construction_choices()

func _on_village_construction_changed(_inventories: Array, _projects_built: int, _health: int) -> void:
	_update_kingdom_visual(GameManager.kingdom_health)
	_refresh_built_project_images()
	_refresh_construction_choices()

func _set_village_construction_controls(is_construction_phase: bool) -> void:
	if village_map:
		village_map.set_drop_enabled(is_construction_phase)
	if build_instruction_label:
		build_instruction_label.visible = is_construction_phase
	if construction_list:
		construction_list.visible = is_construction_phase
	if evaluate_button:
		evaluate_button.visible = is_construction_phase
		evaluate_button.disabled = GameManager.village_finished_players.has(_local_player_index())
		evaluate_button.text = "친구 건설 기다리는 중" if evaluate_button.disabled else "내 건설 마침 · 전기 보내기"
		evaluate_button.tooltip_text = "모두 건설을 마치면 낮과 밤에 마을로 전기를 보내요."
	var scroll := victory_modal.get_node_or_null("ConstructionScroll")
	if scroll:
		scroll.visible = is_construction_phase
	if victory_rankings_label:
		victory_rankings_label.visible = false
	for button in field_actions: button.visible = not is_construction_phase
	if rankings_container:
		rankings_container.visible = not is_construction_phase
	if save_village_button:
		save_village_button.visible = not is_construction_phase
	if save_status_label:
		save_status_label.visible = not is_construction_phase
	if lobby_return_button:
		lobby_return_button.visible = not is_construction_phase

func _refresh_construction_choices() -> void:
	if not construction_list or not GameManager.village_construction_active:
		return
	for child in construction_list.get_children():
		construction_list.remove_child(child)
		child.queue_free()
	construction_list.add_theme_constant_override("separation", 10)
	var team_plan := GameManager.get_team_plan_state()
	var recommendations: Dictionary = team_plan.get("choices", {})
	var supported_recipes: Array = team_plan.get("support_recipe_ids", [])
	var own_recommendation := int(recommendations.get(_local_player_index(), -1))
	var project_order: Array[int] = []
	for idx in range(GameManager.CONSTRUCTION_PROJECTS.size()): project_order.append(idx)
	project_order.sort_custom(func(a: int, b: int):
		var a_built := a in GameManager.built_project_ids
		var b_built := b in GameManager.built_project_ids
		if a_built != b_built: return not a_built
		if (a in supported_recipes) != (b in supported_recipes): return a in supported_recipes
		if a == own_recommendation or b == own_recommendation: return a == own_recommendation
		var a_recommended := a in recommendations.values()
		var b_recommended := b in recommendations.values()
		if a_recommended != b_recommended: return a_recommended
		return a < b)
	for project_index in project_order:
		if GameManager.guided_tutorial_active and GameManager.guided_tutorial_step == "build" and project_index not in [0, 3]:
			continue
		var project: Dictionary = GameManager.CONSTRUCTION_PROJECTS[project_index]
		var build_button: Button = VILLAGE_DRAG_CARD.new()
		build_button.custom_minimum_size = Vector2(300, 198)
		build_button.text = ""
		build_button.clip_contents = true
		var already_built := project_index in GameManager.built_project_ids
		var builders: Array[int] = []
		if not already_built:
			builders = GameManager.get_project_builder_indices(project_index)
		var builder_idx := builders[0] if not builders.is_empty() else -1
		# 온라인에서는 자기 이름으로 건설 요청하되 실제 부품은 팀 전체에서 제공합니다.
		if NetworkManager.is_online:
			var local_idx := _local_player_index()
			builder_idx = local_idx if local_idx in builders else -1
		if GameManager.village_finished_players.has(_local_player_index()):
			builder_idx = -1
		build_button.tooltip_text = "%s\n%s · %s\n건설자 에너지 +5 · 부품 제공자 1개당 +2" % [project["name"], LEARNING_VILLAGE_UI.PROJECT_PURPOSES[project_index], project.get("terrain_label", "지정 구역")]
		_apply_secondary_button_style(build_button)

		var margin := MarginContainer.new()
		margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		margin.add_theme_constant_override("margin_left", 8)
		margin.add_theme_constant_override("margin_top", 8)
		margin.add_theme_constant_override("margin_right", 8)
		margin.add_theme_constant_override("margin_bottom", 8)
		build_button.add_child(margin)
		var content := HBoxContainer.new()
		content.add_theme_constant_override("separation", 7)
		margin.add_child(content)

		# 각 시설은 투명 PNG를 같은 크기의 전용 프레임 안에 넣어, 원본 이미지의 여백이 달라도
		# 카드 왼쪽에서 흔들리거나 제목 줄과 겹치지 않도록 한다.
		var thumbnail_center := CenterContainer.new()
		thumbnail_center.custom_minimum_size = Vector2(76, 76)
		thumbnail_center.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		content.add_child(thumbnail_center)
		var building_image := _create_asset_texture_rect(str(project.get("image", "")), Vector2(76, 76))
		building_image.tooltip_text = project["name"]
		building_image.modulate = Color(0.55, 0.62, 0.62, 0.72) if builder_idx < 0 and not already_built else Color.WHITE
		thumbnail_center.add_child(building_image)
		build_button.call("configure", project_index, builder_idx, building_image.texture, not already_built and builder_idx >= 0)
		build_button.pressed.connect(_select_construction_project.bind(project_index, builder_idx))

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		info.alignment = BoxContainer.ALIGNMENT_CENTER
		info.add_theme_constant_override("separation", 4)
		content.add_child(info)
		var project_label := Label.new()
		project_label.name = "ProjectName"
		project_label.text = str(project["name"])
		# AUTOWRAP labels otherwise report a 1px minimum height before width is
		# assigned by the nested containers. Reserve a real line for the title.
		project_label.custom_minimum_size = Vector2(0, 27)
		project_label.add_theme_font_size_override("font_size", 20)
		project_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		project_label.add_theme_color_override("font_color", UI.GOLD if builder_idx >= 0 or already_built else UI.TEXT_MUTED)
		info.add_child(project_label)
		var effect_label := Label.new()
		effect_label.name = "ProjectEffect"
		effect_label.text = LEARNING_VILLAGE_UI.PROJECT_PURPOSES[project_index]
		effect_label.custom_minimum_size.y = 42
		effect_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		effect_label.add_theme_font_size_override("font_size", 18)
		effect_label.add_theme_color_override("font_color", UI.TEXT)
		info.add_child(effect_label)

		var requirements_row := HBoxContainer.new()
		requirements_row.add_theme_constant_override("separation", 7)
		requirements_row.alignment = BoxContainer.ALIGNMENT_CENTER
		info.add_child(requirements_row)
		for requirement_item_id in project["requirements"]:
			var item_id := str(requirement_item_id)
			var item: Dictionary = GameManager.ITEM_DEFINITIONS[item_id]
			var requirement_box := VBoxContainer.new()
			requirement_box.custom_minimum_size = Vector2(42, 0)
			requirement_box.tooltip_text = item["name"]
			requirements_row.add_child(requirement_box)
			requirement_box.add_child(_create_asset_texture_rect(str(item["asset"]), Vector2(28, 28)))
			var amount_label := Label.new()
			amount_label.text = "%d / %d" % [int(GameManager.get_team_inventory().get(item_id, 0)), int(project["requirements"][item_id])]
			amount_label.tooltip_text = "%s · 팀 보유 / 필요한 수" % item["name"]
			amount_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			amount_label.add_theme_font_size_override("font_size", 20)
			amount_label.add_theme_color_override("font_color", UI.TEXT)
			requirement_box.add_child(amount_label)

		var completed_owner_idx := int(GameManager.built_project_owners.get(project_index, -1))
		var owner_label := Label.new()
		if already_built and completed_owner_idx >= 0 and completed_owner_idx < GameManager.players.size():
			owner_label.text = "완공 · " + str(GameManager.players[completed_owner_idx]["name"])
		else:
			var recommendation_names: Array[String] = []
			for idx in recommendations:
				if int(recommendations[idx]) == project_index:
					recommendation_names.append(str(GameManager.players[int(idx)].get("name", "친구")))
			var recommendation_text := "내 추천 · " if project_index == own_recommendation else ("%d명 추천 · " % recommendation_names.size() if not recommendation_names.is_empty() else "")
			owner_label.text = recommendation_text + ("배치 가능" if builder_idx >= 0 else ("완공" if already_built else "부품 부족"))
			if not recommendation_names.is_empty():
				build_button.tooltip_text += "\n추천: " + ", ".join(recommendation_names)
		owner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		owner_label.add_theme_font_size_override("font_size", 18)
		owner_label.add_theme_color_override("font_color", UI.SUCCESS if builder_idx >= 0 or already_built else UI.DANGER)
		info.add_child(owner_label)
		_set_descendant_mouse_filter_ignore(margin)
		construction_list.add_child(build_button)
	if build_instruction_label:
		build_instruction_label.text = "시설 선택 → 빛나는 칸 클릭 · 모은 부품 / 필요한 부품"
		for project_id in supported_recipes:
			if project_id not in GameManager.built_project_ids:
				build_instruction_label.text = "지원 부품 도착 · %s 선택 → 빛나는 칸 클릭" % GameManager.CONSTRUCTION_PROJECTS[project_id]["name"]
				break
		if not GameManager.village_finished_players.is_empty():
			var pending_names: PackedStringArray = []
			for idx in range(GameManager.players.size()):
				var player: Dictionary = GameManager.players[idx]
				if not player.get("is_ai", false) and not GameManager.village_finished_players.has(idx):
					pending_names.append(str(player["name"]))
			build_instruction_label.text = "건설 중 · " + ", ".join(pending_names) if not pending_names.is_empty() else "모두 마쳤어요. 전기를 보낼 준비를 해요."
		build_instruction_label.add_theme_font_size_override("font_size", 19)
		build_instruction_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		build_instruction_label.offset_bottom = 626
		build_instruction_label.tooltip_text = "모은 부품으로 재생에너지 발전소를 한 곳 이상 지어요. 모두 건설을 마치면 낮과 밤에 전기를 보내요."
	if evaluate_button:
		evaluate_button.disabled = GameManager.village_finished_players.has(_local_player_index())
		evaluate_button.text = "친구 건설 기다리는 중" if evaluate_button.disabled else "내 건설 마침 · 전기 보내기"
		if GameManager.guided_tutorial_active:
			evaluate_button.visible = false

func _select_construction_project(project_index: int, builder_idx: int) -> void:
	if not GameManager.can_build_village_project(project_index, builder_idx):
		return
	village_map.select_project(project_index, builder_idx)
	build_instruction_label.text = "%s · 빛나는 칸 클릭 / 방향키 + Enter · Esc 취소" % GameManager.CONSTRUCTION_PROJECTS[project_index]["name"]

func _create_asset_texture_rect(asset_path: String, minimum_size: Vector2) -> TextureRect:
	var texture_rect := TextureRect.new()
	texture_rect.custom_minimum_size = minimum_size
	texture_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	texture_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	texture_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not asset_path.is_empty() and ResourceLoader.exists(asset_path):
		texture_rect.texture = load(asset_path)
	return texture_rect

func _update_kingdom_visual(health: int) -> void:
	if kingdom_health_bar:
		kingdom_health_bar.visible = false
	if energy_resolution_label:
		var trial: Dictionary = GameManager.get_energy_trial_state()
		var summary: Dictionary = trial.get("summary", trial)
		var plant_ids := GameManager.get_renewable_plant_ids()
		var plant_status := LEARNING_VILLAGE_UI.renewable_plant_status(plant_ids)
		if GameManager.village_construction_active:
			energy_resolution_label.text = "목표 · 재생에너지 발전소 한 곳 이상 짓기" if plant_ids.is_empty() else plant_status + " · 낮과 밤에 전기를 보내요."
		elif not summary.is_empty():
			energy_resolution_label.text = "%s · 낮 %d%% / 밤 %d%% 공급" % [plant_status, roundi(float(summary.get("daytime_coverage", 0.0)) * 100), roundi(float(summary.get("night_coverage", 0.0)) * 100)]
		else:
			energy_resolution_label.text = plant_status
		energy_resolution_label.add_theme_color_override("font_color", UI.GOLD)
	if village_map:
		village_map.set_environment_health(health)
		# 지도 중앙을 가리는 장시간 툴팁 대신 상단 안내 문구로 정보를 전달합니다.
		village_map.tooltip_text = ""

func _refresh_built_project_images() -> void:
	if not village_map:
		return
	village_map.sync_projects(GameManager.CONSTRUCTION_PROJECTS, GameManager.built_project_ids, GameManager.built_project_placements, GameManager.built_project_owners, GameManager.players, GameManager.kingdom_health)

func _refresh_ranking_cards(rankings: Array) -> void:
	if not rankings_container:
		return
	for child in rankings_container.get_children():
		rankings_container.remove_child(child)
		child.queue_free()
	var rank_colors: Array[Color] = [Color("c9952f"), Color("7c98aa"), Color("a86f49"), Color("315f58")]
	for rank_index in range(rankings.size()):
		var player: Dictionary = rankings[rank_index]
		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(322, 112)
		var rank := int(player.get("rank", rank_index + 1))
		var rank_color: Color = rank_colors[clampi(rank - 1, 0, rank_colors.size() - 1)]
		var panel_style := UI.padded_panel(Color("112c36"), rank_color, 6.0, 12)
		panel_style.shadow_size = 5
		panel.add_theme_stylebox_override("panel", panel_style)
		rankings_container.add_child(panel)
		var content := VBoxContainer.new()
		content.add_theme_constant_override("separation", 3)
		panel.add_child(content)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		content.add_child(row)
		var portrait := _create_asset_texture_rect(str(player.get("char_icon", "")), Vector2(38, 38))
		portrait.tooltip_text = player.get("name", "플레이어")
		row.add_child(portrait)
		var rank_badge := Label.new()
		rank_badge.custom_minimum_size = Vector2(30, 0)
		rank_badge.text = ("공동 %d위" if bool(player.get("shared_rank", false)) else "%d위") % rank
		rank_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rank_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		rank_badge.add_theme_font_size_override("font_size", 17)
		rank_badge.add_theme_color_override("font_color", rank_color.lightened(0.28))
		row.add_child(rank_badge)
		var name_label := Label.new()
		name_label.text = str(player.get("name", "플레이어"))
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name_label.add_theme_font_size_override("font_size", 20)
		name_label.add_theme_color_override("font_color", UI.TEXT)
		row.add_child(name_label)
		var score_row := HBoxContainer.new()
		content.add_child(score_row)
		var energy_label := Label.new()
		energy_label.name = "EnergyTotal"
		energy_label.text = "에너지 %d" % int(player.get("energy", 0))
		energy_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		energy_label.add_theme_font_size_override("font_size", 20)
		energy_label.add_theme_color_override("font_color", UI.GOLD)
		score_row.add_child(energy_label)
		var movement_label := Label.new()
		movement_label.name = "MovementReward"
		movement_label.text = "이동 보상 +%d" % int(player.get("movement_reward_energy", 0))
		movement_label.tooltip_text = "이번 판 총 %d칸 이동. 이동 보상은 20·15·10·5입니다." % int(player.get("total_tiles_moved", 0))
		movement_label.add_theme_font_size_override("font_size", 18)
		movement_label.add_theme_color_override("font_color", UI.TEXT)
		score_row.add_child(movement_label)
		var contribution_label := Label.new()
		contribution_label.name = "SessionContribution"
		contribution_label.text = "이번 모험 · 퀴즈 %d · 부품 %d · 완공 %d" % [int(player.get("quiz_correct", 0)), int(player.get("construction_contribution", 0)), int(player.get("project_completion_bonus", 0))]
		contribution_label.tooltip_text = "맞힌 퀴즈 · 모은 재료 · 완공한 시설. 건설자 +5, 부품 제공자 1개당 +2. 에너지 동점이면 이동·퀴즈·재료 공헌 점수로 비교해요."
		contribution_label.add_theme_font_size_override("font_size", 18)
		contribution_label.add_theme_color_override("font_color", UI.TEXT)
		content.add_child(contribution_label)

func _on_build_project_pressed(project_index: int, player_idx: int) -> void:
	if NetworkManager.is_online:
		NetworkManager.request_build_project(project_index, player_idx, Vector2(-1, -1))
		return
	if GameManager.build_village_project(project_index, player_idx):
		_refresh_construction_choices()

func _on_village_project_dropped(project_index: int, player_idx: int, map_position: Vector2) -> void:
	if NetworkManager.is_online:
		NetworkManager.request_build_project(project_index, player_idx, map_position)
		return
	if not GameManager.build_village_project(project_index, player_idx, map_position):
		village_map.cancel_project_placement(project_index)
		_show_event_banner("이 시설은 지금 배치할 수 없습니다. 팀 재료를 확인하세요.")

func _on_village_project_drop_rejected(message: String) -> void:
	_show_event_banner(message)

func _on_network_action_rejected(action: String, payload: Dictionary) -> void:
	if action != "build_project" or not village_map:
		return
	var project_index := int(payload.get("project_index", -1))
	var was_pending: bool = village_map.pending_project_cells.has(project_index)
	village_map.cancel_project_placement(project_index)
	if was_pending:
		_show_event_banner("친구가 먼저 건설했거나 팀 재료가 바뀌었어요. 시설과 빈 칸을 다시 골라 주세요.")
	_refresh_construction_choices()

func _on_evaluate_village_pressed() -> void:
	if NetworkManager.is_online:
		NetworkManager.request_evaluate_village()
		return
	GameManager.finish_village_construction(_local_player_index())

func _on_save_village_pressed() -> void:
	if not village_map:
		if save_status_label:
			save_status_label.text = "저장할 마을 지도를 찾지 못했습니다."
		return
	if save_village_button:
		save_village_button.disabled = true
	if save_status_label:
		save_status_label.text = "마을 이미지를 저장하고 있어요..."
	var viewport_image := get_viewport().get_texture().get_image()
	var map_rect: Rect2 = village_map.get_global_rect()
	var capture_rect := Rect2i(Vector2i(map_rect.position), Vector2i(map_rect.size))
	capture_rect = capture_rect.intersection(Rect2i(Vector2i.ZERO, viewport_image.get_size()))
	var image := viewport_image.get_region(capture_rect)
	if OS.has_feature("web"):
		var filename := "eco-heroes-village.png"
		JavaScriptBridge.download_buffer(image.save_png_to_buffer(), filename, "image/png")
		if save_status_label:
			save_status_label.text = "마을 이미지 다운로드를 시작했어요."
		if save_village_button:
			save_village_button.disabled = false
		return
	var save_path := "user://energy_fairy_village_%d.png" % int(Time.get_unix_time_from_system())
	var absolute_save_path := ProjectSettings.globalize_path(save_path)
	var result := image.save_png(absolute_save_path)
	if save_status_label:
		save_status_label.text = "저장 완료: %s" % absolute_save_path if result == OK else "이미지 저장에 실패했습니다."
	if save_village_button:
		save_village_button.disabled = false

func _on_return_to_lobby() -> void:
	var main_node := find_parent("Main")
	if main_node and main_node.has_method("switch_to_lobby"):
		main_node.switch_to_lobby()

func _apply_commercial_ui() -> void:
	var top_backdrop := get_node_or_null("TopBackdrop") as ColorRect
	if top_backdrop:
		top_backdrop.hide()
	var top_hud := get_node_or_null("TopHUD") as Control
	if top_hud:
		top_hud.position.y = 10.0
	var status_panel := get_node_or_null("TopHUD/StatusTicker") as PanelContainer
	if status_panel:
		status_panel.add_theme_stylebox_override("panel", UI.padded_panel(Color("0d2834"), Color("285465"), 5.0, 8))
		status_panel.hide()
	var mission_panel := get_node_or_null("MissionPanel") as PanelContainer
	if mission_panel:
		mission_panel.add_theme_stylebox_override("panel", UI.padded_panel(Color(0.035, 0.13, 0.17, 0.96), UI.TEAL_DARK, 10.0, 12))
	if game_time_panel:
		game_time_panel.add_theme_stylebox_override("panel", UI.padded_panel(Color("0d2834f2"), UI.GOLD_DARK, 10.0, 10))
		game_time_panel.position = Vector2(1010, 108)
		game_time_panel.size.x = 196
	var clock_title := get_node_or_null("GameTimePanel/VBox/Title") as Label
	if clock_title:
		clock_title.add_theme_font_size_override("font_size", 18)
	var dice_prompt := get_node_or_null("CenterDicePanel/VBox/PromptLabel") as Label
	if dice_prompt:
		dice_prompt.text = "주사위 굴리기" if MiniGameInput.uses_touch() else "주사위 굴리기 · Enter"
		dice_prompt.add_theme_font_size_override("font_size", 18)
	if dice_value_label:
		dice_value_label.add_theme_font_size_override("font_size", 18)
	if special_skill_button:
		special_skill_button.position = Vector2(1010, 402)
		special_skill_button.size = Vector2(196, 68)
		special_skill_button.add_theme_font_size_override("font_size", 19)
	var turn_plate := get_node_or_null("TurnPromptPlate") as Panel
	if turn_plate:
		turn_plate.add_theme_stylebox_override("panel", UI.panel(Color(0.025, 0.12, 0.16, 0.94), UI.GOLD_DARK, 12, 2, 6))
		turn_plate.hide()
	var dice_panel := get_node_or_null("CenterDicePanel") as PanelContainer
	if dice_panel:
		dice_panel.add_theme_stylebox_override("panel", UI.padded_panel(Color("122f3b"), Color("4d7280"), 8.0, 11))
	if event_banner:
		event_banner.position = Vector2(335, 106)
		event_banner.custom_minimum_size = Vector2(620, 46)
		event_banner.size = Vector2(620, 46)
		event_banner.add_theme_stylebox_override("panel", UI.padded_panel(UI.INK, UI.BORDER_MUTED, 9.0, 14))
	if event_banner_label:
		event_banner_label.add_theme_font_size_override("font_size", 18)
		event_banner_label.add_theme_constant_override("outline_size", 0)
		event_banner_label.add_theme_color_override("font_color", UI.TEXT)
	if turn_prompt_label:
		turn_prompt_label.add_theme_font_size_override("font_size", 21)
		turn_prompt_label.add_theme_constant_override("outline_size", 3)
		turn_prompt_label.hide()
	if victory_modal:
		victory_modal.add_theme_stylebox_override("panel", UI.padded_panel(Color("102d37"), UI.TEAL_DARK, 18.0, 18))
	var preview_frame := get_node_or_null("VictoryModal/KingdomPreviewFrame") as Panel
	if preview_frame:
		preview_frame.add_theme_stylebox_override("panel", UI.panel(Color("071b24"), Color("3f6f79"), 12, 2, 6))
	var construction_pane := get_node_or_null("VictoryModal/ConstructionPane") as Panel
	if construction_pane:
		construction_pane.add_theme_stylebox_override("panel", UI.panel(Color("0a222c"), Color("315e69"), 12, 1, 4))
	if kingdom_progress_bar:
		kingdom_progress_bar.add_theme_stylebox_override("background", UI.progress_background())
		kingdom_progress_bar.add_theme_stylebox_override("fill", UI.progress_fill(UI.TEAL))
	if kingdom_health_bar:
		kingdom_health_bar.add_theme_stylebox_override("background", UI.progress_background())
		kingdom_health_bar.add_theme_stylebox_override("fill", UI.progress_fill(UI.GOLD))
	for utility_button in [help_button, sound_button, info_button, zoom_in_button, zoom_out_button]:
		if utility_button:
			UI.apply_secondary_button(utility_button, Color("72cfe0"))

func apply_board_layout(canvas: Vector2, portrait: bool) -> void:
	portrait_board = portrait
	size = canvas
	var top := get_node("TopHUD") as Control
	top.size.x = canvas.x - 28
	var rail := get_node("RightRail") as Control
	rail.position = Vector2(canvas.x - 92, 116) if portrait else Vector2(1216, 110)
	for button in rail.get_children():
		button.custom_minimum_size = Vector2(80, 78) if portrait else (Vector2(52, 42) if button.name == "OverviewButton" else Vector2(54, 50))
	game_time_panel.position = Vector2(14, 113) if portrait else Vector2(1010, 108)
	game_time_panel.size.x = 180 if portrait else 196
	var dice_position := Vector2(canvas.x - 202, canvas.y - 314) if portrait else Vector2(1018, 184)
	center_dice_panel.position = dice_position
	center_dice_button.position = dice_position
	special_skill_button.position = Vector2(14, canvas.y - 183) if portrait else Vector2(1010, 402)
	event_banner.custom_minimum_size.x = canvas.x - 36 if portrait else 620
	event_banner.size.x = event_banner.custom_minimum_size.x
	event_banner.position = Vector2(18, 203) if portrait else Vector2(335, 106)
	adventure_planner.set_board_layout(canvas, portrait)
	update_all_player_panels()

func _apply_secondary_button_style(button: Button) -> void:
	UI.apply_secondary_button(button, UI.GOLD)

func _make_button_texture_style(texture: Texture2D, tint: Color) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = texture
	style.texture_margin_left = 12.0
	style.texture_margin_top = 8.0
	style.texture_margin_right = 12.0
	style.texture_margin_bottom = 8.0
	style.content_margin_left = 14.0
	style.content_margin_top = 7.0
	style.content_margin_right = 14.0
	style.content_margin_bottom = 7.0
	style.modulate_color = tint
	return style

func _show_event_banner(message: String) -> void:
	if not event_banner or not event_banner_label:
		return
	if not _board_feedback_allowed():
		return
	if event_banner_tween and event_banner_tween.is_valid():
		event_banner_tween.kill()
	event_banner.visible = true
	event_banner_label.text = _readable_status(message)
	# A previous multiline message can leave a PanelContainer at its old height.
	# Recompute after label wrapping has updated instead of keeping that rectangle.
	event_banner.call_deferred("reset_size")
	event_banner.modulate = Color(1, 1, 1, 0)
	event_banner.scale = Vector2(0.9, 0.9)
	event_banner.pivot_offset = event_banner.size / 2.0
	event_banner_tween = create_tween()
	event_banner_tween.set_parallel(true)
	event_banner_tween.tween_property(event_banner, "modulate", Color.WHITE, 0.16)
	event_banner_tween.tween_property(event_banner, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	event_banner_tween.chain().tween_interval(clampf(1.3 + float(message.length()) * 0.035, 2.0, 5.0))
	event_banner_tween.chain().tween_property(event_banner, "modulate", Color(1, 1, 1, 0), 0.24)
	event_banner_tween.chain().tween_callback(func(): event_banner.visible = false)


func _readable_status(message: String) -> String:
	# The web font has no color-emoji fallback. Use readable words rather than
	# exposing missing-glyph boxes from local or network status messages.
	var plain := ""
	for index in range(message.length()):
		var codepoint := message.unicode_at(index)
		if codepoint >= 0x1f000 or codepoint == 0xfe0f or codepoint == 0x200d or (codepoint >= 0x2600 and codepoint <= 0x27bf):
			continue
		plain += message[index]
	return plain.strip_edges()

func _animate_turn_prompt() -> void:
	if not turn_prompt_label:
		return
	turn_prompt_label.scale = Vector2(0.96, 0.96)
	turn_prompt_label.pivot_offset = turn_prompt_label.size / 2.0
	create_tween().tween_property(turn_prompt_label, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _on_help_pressed() -> void:
	adventure_planner.replay_tutorial()
	_show_event_banner("말 이동 중: 자동 추적·확대  •  왼쪽 드래그: 카메라 이동  •  오른쪽 드래그: 회전  •  휠: 확대/축소")

func _on_sound_pressed() -> void:
	var master := AudioServer.get_bus_index("Master")
	AudioServer.set_bus_mute(master, not AudioServer.is_bus_mute(master))
	_sync_sound_button()
	_show_event_banner("효과음을 껐습니다." if sound_muted else "효과음을 켰습니다.")

func _sync_sound_button() -> void:
	sound_muted = AudioServer.is_bus_mute(AudioServer.get_bus_index("Master"))
	sound_button.text = "×" if sound_muted else "♪"
	sound_button.tooltip_text = "소리 켜기" if sound_muted else "소리 끄기"

func _on_info_pressed() -> void:
	_show_event_banner("공동 건설 %d / %d · %d라운드" % [GameManager.projects_built, GameManager.CONSTRUCTION_PROJECTS.size(), GameManager.total_turns / 4 + 1])

func _on_zoom_in_pressed() -> void:
	board_zoom_requested.emit(1.0)

func _on_zoom_out_pressed() -> void:
	board_zoom_requested.emit(-1.0)
