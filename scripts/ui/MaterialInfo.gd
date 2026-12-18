extends Control

const UI = preload("res://scripts/ui/CommercialUI.gd")
const ROLES := {
	"solar_panel": "햇빛이 비치면 이 판이 전기를 만들어요.\n태양광 발전소에서는 이런 판을 여러 장 모아 써요.",
	"wind_blade": "바람이 불면 커다란 날개가 빙글빙글 돌아요.\n날개와 이어진 발전기가 전기를 만들어요.",
	"battery": "낮에 쓰고 남은 전기를 저장해요.\n해가 진 뒤에도 이 전기로 집에 불을 켤 수 있어요.",
	"insulation": "집의 벽이나 지붕에 넣어 열이 오가는 걸 줄여요.\n겨울엔 방 안의 따뜻한 공기가 덜 식어요.",
	"smart_grid": "마을 곳곳에서 전기를 얼마나 쓰는지 살펴요.\n전기가 더 필요한 곳에 알맞게 보내도록 도와요.",
	"hydro_turbine": "높은 곳에서 내려오는 물이 날개를 돌려요.\n날개와 이어진 발전기가 전기를 만들어요.",
	"geothermal_core": "땅속 깊은 곳에서 열을 받아 물에 전해요.\n지열 발전소는 이 열로 전기를 만들어요.",
	"tidal_generator": "밀물 때는 바닷물이 들어오고 썰물 때는 나가요.\n그때 흐르는 물이 날개를 돌려 전기를 만들어요.",
	"reactor_control_core": "원자력 발전소는 원자로에서 나온 열로 물을 끓여요.\n이 부품은 열이 알맞게 나오도록 조절해요.",
	"recycled_composite": "버린 물건에서 쓸 만한 재료를 골라 섞어 만들어요.\n이 재료로 생활센터에 놓을 의자도 만들 수 있어요.",
	"fast_charge_module": "전기 버스의 배터리를 빠르게 충전해요.\n버스가 잠깐 쉬는 동안 다시 달릴 힘을 채워 줘요."
}

var picture: TextureRect
var title: Label
var explanation: Label
var countdown: Label
var close_button: Button
var source: Button

func _ready() -> void:
	name = "MaterialInfo"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 5
	var shade := ColorRect.new()
	shade.color = Color(0.01, 0.04, 0.06, 0.82)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UI.padded_panel(UI.PANEL, UI.TEAL_DARK, 26, 18))
	add_child(card)
	card.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	card.grow_vertical = Control.GROW_DIRECTION_BOTH
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 14)
	card.add_child(stack)
	var header := HBoxContainer.new()
	header.alignment = BoxContainer.ALIGNMENT_CENTER
	header.add_theme_constant_override("separation", 18)
	stack.add_child(header)
	picture = TextureRect.new()
	picture.custom_minimum_size = Vector2(116, 116)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	header.add_child(UI.illustration_mat(picture, 16, 7, true))
	title = Label.new()
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", UI.GOLD)
	header.add_child(title)
	explanation = Label.new()
	explanation.add_theme_font_size_override("font_size", 22)
	explanation.add_theme_color_override("font_color", UI.TEXT)
	explanation.add_theme_constant_override("line_spacing", 8)
	explanation.custom_minimum_size.x = 550
	explanation.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(explanation)
	countdown = Label.new()
	countdown.add_theme_font_size_override("font_size", 18)
	countdown.add_theme_color_override("font_color", UI.TEAL)
	countdown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(countdown)
	close_button = Button.new()
	close_button.text = "닫기"
	close_button.custom_minimum_size = Vector2(200, 46)
	close_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close_button.add_theme_font_size_override("font_size", 20)
	UI.apply_primary_button(close_button)
	close_button.pressed.connect(close_if_open)
	stack.add_child(close_button)
	for direction in ["focus_next", "focus_previous", "focus_neighbor_left", "focus_neighbor_right", "focus_neighbor_top", "focus_neighbor_bottom"]:
		close_button.set(direction, NodePath("."))
	hide()

func show_item(item_id: String, opener: Button, seconds := -1) -> void:
	if not ROLES.has(item_id): return
	var item: Dictionary = GameManager.ITEM_DEFINITIONS[item_id]
	source = opener
	picture.texture = load(item.asset)
	title.text = item.name
	explanation.text = ROLES[item_id]
	set_countdown(seconds)
	show()
	close_button.grab_focus()

func set_countdown(seconds: int) -> void:
	countdown.visible = seconds >= 0
	countdown.text = "부품을 고를 시간  %d초" % seconds

func close_if_open() -> bool:
	if not visible: return false
	hide()
	if is_instance_valid(source) and source.is_visible_in_tree():
		source.grab_focus()
	source = null
	return true
