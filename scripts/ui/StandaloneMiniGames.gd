extends CanvasLayer
class_name StandaloneMiniGames

## 로비와 웹 바로가기에서 같은 아케이드에 입장합니다.
signal lobby_requested

const ART = preload("res://scripts/ui/ArcadeArt.gd")
const UI = preload("res://scripts/ui/CommercialUI.gd")
const MINI_GAME_MODAL = preload("res://scenes/MiniGameModal.tscn")
const AVAILABLE_IDS: Array[String] = ["solar_align", "wind_rhythm", "grid_balance", "standby_hunt", "hydro_gate", "energy_sort", "battery_relay", "eco_commute", "heat_leak"]
const PREVIEWS := {
	"solar_align": "햇빛에 맞는 패널로 달려요",
	"wind_rhythm": "발전하다 돌풍에서는 멈춰요",
	"grid_balance": "도시 수요에 전기 공급을 맞춰요",
	"standby_hunt": "안 쓰는 기기의 전원을 꺼요",
	"hydro_gate": "물을 모아 수문을 열고 닫아요",
	"energy_sort": "다시 얻는 에너지원을 찾아요",
	"battery_relay": "전기를 저장해 흐릴 때 공급해요",
	"eco_commute": "학생을 태우고 학교에 멈춰요",
	"heat_leak": "창문을 닫아 냉방을 지켜요",
}
const KEY_PREVIEWS := {
	"solar_align": "A/D · Space", "wind_rhythm": "A/D · Space",
	"grid_balance": "W/S 또는 ↑/↓", "standby_hunt": "A/D · W · Space",
	"hydro_gate": "A/D · W · Space · E", "energy_sort": "A/D",
	"battery_relay": "A/D", "eco_commute": "D/A · S · Space", "heat_leak": "A/D · Space"
}

var menu: PanelContainer
var modal: MiniGameUI
@onready var hall := preload("res://scripts/ui/ArcadeHallOfFame.gd").new()
@onready var hall_button := Button.new()
@onready var lobby_button := Button.new()
var hall_from_result := false
@onready var heading_row := BoxContainer.new()
var current_game_id := ""
var player_configs: Array[Dictionary] = []
var cards_grid: GridContainer
var cards_scroll: ScrollContainer
var card_buttons: Array[Button] = []

func _ready() -> void:
	layer = 20
	_build_menu()
	add_child(hall)
	hall.hide()
	hall.back_requested.connect(_close_hall)
	hall.challenge_requested.connect(_start_game)
	get_viewport().size_changed.connect(_update_menu_layout)
	_update_menu_layout()
	modal = MINI_GAME_MODAL.instantiate() as MiniGameUI
	modal.standalone_mode = true
	add_child(modal)
	modal.standalone_replay_requested.connect(_replay)
	modal.standalone_menu_requested.connect(_show_menu)
	modal.standalone_records_requested.connect(_open_hall.bind(true))
	GameManager.minigame_finished.connect(_on_minigame_finished)
	DisplayServer.window_set_title("에코 히어로즈 · 에너지 미니게임")

func open_request(requested_id: String) -> void:
	if requested_id in AVAILABLE_IDS:
		_start_game.call_deferred(requested_id)
	else:
		_show_menu()

func _build_menu() -> void:
	var background := ColorRect.new()
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.color = Color("050f1f")
	add_child(background)
	menu = PanelContainer.new()
	menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu.offset_left = 24
	menu.offset_top = 16
	menu.offset_right = -24
	menu.offset_bottom = -16
	menu.add_theme_stylebox_override("panel", UI.padded_panel(Color("091a2d"), Color("203b54"), 12.0, 22))
	add_child(menu)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	menu.add_child(content)
	heading_row.add_theme_constant_override("separation", 10)
	content.add_child(heading_row)
	var heading := Label.new()
	heading.text = "에너지 아케이드"
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_theme_font_size_override("font_size", 31)
	heading.add_theme_color_override("font_color", Color("f7fbff"))
	heading_row.add_child(heading)
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 10)
	heading_row.add_child(nav)
	hall_button.text = "명예의 전당"
	hall_button.custom_minimum_size = Vector2(138, 52)
	hall_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hall_button.add_theme_font_size_override("font_size", 20)
	UI.apply_primary_button(hall_button)
	hall_button.pressed.connect(_open_hall.bind(false))
	nav.add_child(hall_button)
	lobby_button.text = "메인 화면"
	lobby_button.custom_minimum_size = Vector2(118, 52)
	lobby_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lobby_button.add_theme_font_size_override("font_size", 20)
	UI.apply_secondary_button(lobby_button)
	lobby_button.pressed.connect(func(): lobby_requested.emit())
	nav.add_child(lobby_button)
	var intro := Label.new()
	intro.text = "9개 종목 중 하나를 골라 AI 친구 3명과 겨뤄 보세요."
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.add_theme_font_size_override("font_size", 18)
	intro.add_theme_color_override("font_color", Color("c9e5e1"))
	content.add_child(intro)
	cards_scroll = ScrollContainer.new()
	cards_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cards_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cards_scroll.follow_focus = true
	content.add_child(cards_scroll)
	cards_grid = GridContainer.new()
	cards_grid.name = "GameCards"
	cards_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards_grid.columns = 3
	cards_grid.add_theme_constant_override("h_separation", 14)
	cards_grid.add_theme_constant_override("v_separation", 12)
	cards_scroll.add_child(cards_grid)
	for game_id in AVAILABLE_IDS:
		var definition: Dictionary = GameManager.MINIGAME_DEFINITIONS[game_id]
		var button := Button.new()
		button.name = "Card_" + game_id
		button.custom_minimum_size = Vector2(0, 226)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.tooltip_text = str(definition["input_hint"])
		button.set_meta("minigame_id", game_id)
		button.focus_mode = Control.FOCUS_ALL
		button.pressed.connect(_start_game.bind(game_id))
		button.focus_entered.connect(_on_card_focused.bind(button))
		var accent := Color(ART.PALETTES[game_id][0])
		var base := Color(ART.PALETTES[game_id][1])
		for state in ["normal","hover","pressed","focus"]:
			var frame := StyleBoxFlat.new()
			frame.bg_color = base.darkened(0.56 if state == "normal" else 0.32)
			frame.draw_center = state != "focus"
			frame.border_color = UI.GOLD if state == "focus" else Color(accent,0.42 if state == "normal" else 1.0)
			frame.set_border_width_all(3 if state == "focus" else 1)
			frame.set_corner_radius_all(19)
			button.add_theme_stylebox_override(state,frame)
		cards_grid.add_child(button)
		card_buttons.append(button)
		var box := Control.new()
		box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(box)
		var picture := TextureRect.new()
		picture.name = "ScenePreview"
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		picture.texture = load("res://assets/images/minigame_previews/%s.png" % game_id)
		picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		picture.offset_left = 8
		picture.offset_right = -8
		picture.offset_top = 8
		picture.offset_bottom = -8
		picture.modulate = Color(accent,0.13)
		box.add_child(picture)
		var art := ART.new()
		art.setup(game_id,true)
		box.add_child(art)
		art.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
		art.offset_left = -151
		art.offset_right = -11
		button.mouse_entered.connect(art.lift.bind(true))
		button.focus_entered.connect(art.lift.bind(true))
		button.mouse_exited.connect(func(): art.lift(button.has_focus()))
		button.focus_exited.connect(func(): art.lift(button.is_hovered()))
		var labels := [
			["EventIndex", "%02d    /    %d초" % [card_buttons.size(), int(definition.get("duration",30))], accent, 15],
			["MissionTitle", definition.title, Color.WHITE, 21],
			["MissionAction", PREVIEWS[game_id], Color("e2f4ff"), 16],
			["MissionKeys", MiniGameInput.hint(game_id, KEY_PREVIEWS[game_id]), accent, 16]
		]
		for j in labels.size():
			var text := Label.new()
			text.name = labels[j][0]
			text.text = labels[j][1]
			text.add_theme_color_override("font_color",labels[j][2])
			text.add_theme_font_size_override("font_size",labels[j][3])
			text.mouse_filter = Control.MOUSE_FILTER_IGNORE
			text.clip_text = true
			text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			text.anchor_right = 1
			text.anchor_top = [0.16,0.38,0.58,0.82][j]
			text.anchor_bottom = text.anchor_top
			text.offset_top = -15
			text.offset_bottom = 15
			text.offset_left = 19
			text.offset_right = -145
			if j == 1:
				text.add_theme_constant_override("outline_size",2)
				text.add_theme_color_override("font_outline_color",Color("ffffff80"))
			box.add_child(text)
	var footer := Label.new()
	footer.text = "미션을 눌러 시작해요" if MiniGameInput.uses_touch() else "↑↓←→ 선택 · Enter 시작"
	footer.add_theme_font_size_override("font_size", 16)
	footer.add_theme_color_override("font_color", Color("94b8be"))
	content.add_child(footer)

func _update_menu_layout() -> void:
	if not is_instance_valid(cards_grid):
		return
	# canvas_items may keep a 1280-unit logical canvas on a 1024px laptop.
	# Choose the readable card count from the actual window, not that canvas.
	var portrait := get_window().size.y > get_window().size.x
	heading_row.vertical = portrait
	hall_button.custom_minimum_size.y = 60 if portrait else 52
	lobby_button.custom_minimum_size.y = hall_button.custom_minimum_size.y
	cards_grid.columns = 1 if portrait else (2 if get_window().size.x < 1150 else 3)
	for index in range(card_buttons.size()):
		var button := card_buttons[index]
		button.custom_minimum_size.y = 212 if portrait else (168 if cards_grid.columns == 3 else 178)
		var box := button.get_child(0)
		box.get_node("ScenePreview").custom_minimum_size.y = 146 if portrait else 116
		box.get_node("MissionTitle").add_theme_font_size_override("font_size", 24 if portrait else 20)
		box.get_node("MissionAction").add_theme_font_size_override("font_size", 20 if portrait else 16)
		box.get_node("MissionKeys").add_theme_font_size_override("font_size", 19 if portrait else 16)
		button.focus_neighbor_left = card_buttons[maxi(0, index - 1)].get_path()
		button.focus_neighbor_right = card_buttons[mini(card_buttons.size() - 1, index + 1)].get_path()
		button.focus_neighbor_top = hall_button.get_path() if index < cards_grid.columns else card_buttons[index - cards_grid.columns].get_path()
		button.focus_neighbor_bottom = card_buttons[mini(card_buttons.size() - 1, index + cards_grid.columns)].get_path()
		button.focus_next = hall_button.get_path() if index == card_buttons.size() - 1 else card_buttons[index + 1].get_path()
		button.focus_previous = lobby_button.get_path() if index == 0 else card_buttons[index - 1].get_path()
	hall_button.focus_next = lobby_button.get_path()
	hall_button.focus_previous = card_buttons.back().get_path()
	lobby_button.focus_previous = hall_button.get_path()
	lobby_button.focus_next = card_buttons.front().get_path()
	_ensure_menu_focus_visible.call_deferred()

func _ensure_menu_focus_visible() -> void:
	# A resize can reflow the focused card without emitting focus_entered again.
	# Wait for the container's new row heights before correcting its scroll.
	await get_tree().process_frame
	if not is_inside_tree() or not menu.visible:
		return
	var focused := get_viewport().gui_get_focus_owner()
	if focused in card_buttons:
		cards_scroll.ensure_control_visible(focused)

func _on_card_focused(button: Button) -> void:
	if menu.visible:
		cards_scroll.ensure_control_visible.call_deferred(button)

func _focus_menu_card() -> void:
	if not menu.visible or card_buttons.is_empty():
		return
	var selected := maxi(0, AVAILABLE_IDS.find(current_game_id))
	card_buttons[selected].grab_focus()
	cards_scroll.ensure_control_visible(card_buttons[selected])

func _start_game(game_id: String) -> void:
	if game_id not in AVAILABLE_IDS:
		return
	GameManager.stop_game()
	modal.cancel_minigame()
	current_game_id = game_id
	hall.hide()
	menu.visible = false
	get_viewport().gui_release_focus()
	var players: Array[Dictionary] = [
		{"name": "캡틴 에코", "is_ai": false, "char_icon": "res://assets/characters/eco_roster/captain_eco.webp"},
		{"name": "태양 여우 솔", "is_ai": true, "char_icon": "res://assets/characters/eco_roster/solar_fox_sol.webp"},
		{"name": "물방울 포포", "is_ai": true, "char_icon": "res://assets/characters/eco_roster/water_popo.webp"},
		{"name": "바람 토끼 보리", "is_ai": true, "char_icon": "res://assets/characters/eco_roster/wind_rabbit_bori.webp"},
	]
	GameManager.setup_game(players if player_configs.is_empty() else player_configs, 600)
	GameManager._start_minigame(0, game_id, false)

func _on_minigame_finished(_results: Array) -> void:
	# 보드 턴 진행 예약을 취소하되 결과 화면은 재시작할 때까지 유지합니다.
	GameManager.stop_game.call_deferred()

func _replay() -> void:
	if not current_game_id.is_empty():
		_start_game(current_game_id)

func _show_menu() -> void:
	GameManager.stop_game()
	if is_instance_valid(modal):
		modal.cancel_minigame()
	hall.hide()
	menu.visible = true
	_focus_menu_card.call_deferred()

func _open_hall(from_result: bool) -> void:
	hall_from_result = from_result
	var id := current_game_id
	var focused := get_viewport().gui_get_focus_owner()
	if not from_result and focused in card_buttons:
		id = str(focused.get_meta("minigame_id"))
	menu.hide()
	modal.hide()
	hall.open(AVAILABLE_IDS, id, from_result)

func _close_hall() -> void:
	hall.hide()
	if hall_from_result:
		modal.show()
		modal.standalone_records_button.grab_focus()
	else:
		menu.show()
		hall_button.grab_focus()
