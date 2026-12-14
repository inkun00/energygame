extends Control
## 순위와 독립적인 개인 활동. 전력 한 칸은 이 과제에서만 쓰는 가상 단위다.

signal closed

const UI = preload("res://scripts/ui/CommercialUI.gd")
const DESIGN := Vector2(1200, 664)
const CAPACITY := 10
const ROOMS := ["보건실", "급식실", "교실", "컴퓨터실", "공원 분수"]
const COST := [3, 4, 3, 4, 2]
const PINS := [Vector2(89, 195), Vector2(443, 195), Vector2(89, 79), Vector2(443, 79), Vector2(355, 344)]
const SCENES := ["급식 준비", "저녁 발표회"]
const STORY := [
	"저녁 급식을 준비하는데 전기가 부족해졌어. 어느 곳을 먼저 켤까?",
	"곧 저녁 발표회가 시작돼. 어디를 밝히고 어떤 활동은 미룰까?",
]
const PURPOSE := [
	["다친 친구를 돌보려고", "제때 저녁을 차리려고", "친구들이 숙제를 하도록", "모둠 자료를 저장하려고", "쉬는 친구들이 더위를 식히도록"],
	["아픈 관객을 돌보려고", "공연 뒤 간식을 준비하려고", "무대 뒤에서 옷을 갈아입도록", "발표 영상을 재생하려고", "야외 분수 공연을 이어 가려고"],
]
const BACKUP := ["낮에 충전해 둔 배터리를 쓸래요", "미리 점검한 비상 발전기를 쓸래요"]

var powered: Array[int] = []
var priority := -1
var backup := -1
var scenario := 0
var stage := Control.new()
var school := Campus.new()
var pins: Array[Button] = []
var reasons: Array[Button] = []
var plans: Array[Button] = []
var cases: Array[Button] = []
var meter: Array[Panel] = []
var balance := Label.new()
var story := Label.new()
var hint := Label.new()
var editor := Control.new()
var result := Control.new()
var summary := Label.new()
var review := Label.new()
var revise: Button
var confirm: Button
var previous_focus: Control
var restart: Button
var exit: Button
var shortfall_tween: Tween

func _ready() -> void:
	name = "SchoolPowerMission"
	previous_focus = get_viewport().gui_get_focus_owner()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	z_index = 180
	var shade := ColorRect.new()
	shade.color = Color("0a211e")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(stage)
	stage.size = DESIGN
	resized.connect(_fit)
	_fit()
	_label(stage, "학교 비상 전원", Rect2(22, 9, 245, 54), 35, UI.GOLD)
	for idx in SCENES.size():
		cases.append(_button(stage, SCENES[idx], Rect2(275 + idx * 137, 14, 126, 46), _change_case.bind(idx)))
	restart = _button(stage, "다시 하기", Rect2(906, 14, 124, 46), _reset)
	exit = _button(stage, "닫기  Esc", Rect2(1042, 14, 136, 46), _close)
	_build_school()
	_build_plan()
	_reset()
	stage.modulate.a = 0.0
	create_tween().tween_property(stage, "modulate:a", 1.0, 0.18)

func _fit() -> void:
	stage.scale = Vector2.ONE * minf(size.x / DESIGN.x, size.y / DESIGN.y)
	stage.position = ((size - DESIGN * stage.scale) * 0.5).round()

func _build_school() -> void:
	_place(stage, story, Rect2(24, 66, 724, 42))
	_font(story, 22, UI.TEXT)
	_place(stage, school, Rect2(22, 117, 720, 410))
	school.clip_contents = true
	for idx in ROOMS.size():
		var pin := _button(school, "", Rect2(PINS[idx], Vector2(188, 47)), _switch.bind(idx))
		pin.add_theme_font_size_override("font_size", 19)
		pins.append(pin)
	_panel(stage, Rect2(22, 527, 720, 118), UI.PANEL)
	_place(stage, balance, Rect2(43, 540, 205, 43))
	_font(balance, 23, UI.GOLD)
	for i in CAPACITY:
		meter.append(_panel(stage, Rect2(246 + 48 * i, 548, 41, 28), UI.GOLD))
	_place(stage, hint, Rect2(43, 589, 680, 42))
	_font(hint, 20, UI.TEXT)

func _build_plan() -> void:
	_panel(stage, Rect2(762, 78, 416, 567), UI.PANEL)
	_place(stage, editor, Rect2(782, 91, 376, 538))
	_label(editor, "어디를 왜 먼저 켤까?", Rect2(0, 0, 370, 42), 25, UI.GOLD)
	_label(editor, "학교에서 켠 곳 중 한 곳을 골라 봐.", Rect2(0, 40, 376, 30), 18, UI.TEXT_MUTED)
	for idx in ROOMS.size():
		reasons.append(_button(editor, "", Rect2(0, 81 + idx * 49, 376, 42), _choose_reason.bind(idx)))
	_label(editor, "전기가 끊기면 어떻게 할까?", Rect2(0, 330, 376, 38), 23, UI.GOLD)
	for idx in BACKUP.size():
		plans.append(_button(editor, BACKUP[idx], Rect2(0, 378 + idx * 51, 376, 44), _choose_backup.bind(idx)))
	confirm = _button(editor, "내 계획 확인하기", Rect2(0, 488, 376, 50), _finish, true)
	_place(stage, result, Rect2(782, 91, 376, 538))
	_label(result, "우리 학교 전력 계획", Rect2(0, 2, 376, 50), 28, UI.GOLD)
	_place(result, summary, Rect2(0, 61, 376, 276))
	_font(summary, 21, UI.TEXT)
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary.add_theme_constant_override("line_spacing", 3)
	summary.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_panel(result, Rect2(0, 338, 376, 130), UI.INK)
	_place(result, review, Rect2(15, 344, 346, 117))
	_font(review, 20, UI.TEAL)
	review.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	revise = _button(result, "계획 고치기", Rect2(0, 488, 376, 50), _edit, true)

func _place(parent: Control, child: Control, bounds: Rect2) -> void:
	parent.add_child(child)
	child.position = bounds.position
	child.size = bounds.size

func _panel(parent: Control, bounds: Rect2, tint: Color) -> Panel:
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel", UI.panel(tint, UI.BORDER_MUTED, 14))
	_place(parent, panel, bounds)
	return panel

func _font(label: Label, points: int, tint: Color) -> void:
	label.add_theme_font_size_override("font_size", points)
	label.add_theme_color_override("font_color", tint)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

func _label(parent: Control, value: String, bounds: Rect2, points: int, tint: Color) -> void:
	var label := Label.new()
	_font(label, points, tint)
	label.text = value
	_place(parent, label, bounds)

func _button(parent: Control, value: String, bounds: Rect2, action: Callable, primary := false) -> Button:
	var button := Button.new()
	button.text = value
	button.add_theme_font_size_override("font_size", 21 if primary else 18)
	if primary:
		UI.apply_primary_button(button)
	else:
		UI.apply_secondary_button(button)
	button.pressed.connect(action)
	_place(parent, button, bounds)
	return button

func _mark(button: Button, value: String, active: bool, pin := false) -> void:
	button.text = value
	var fill := UI.GOLD if pin else UI.TEAL
	var base := Color("122c3d") if pin else UI.PANEL_RAISED
	var edge := Color("a1c6da") if pin else UI.BORDER_MUTED
	button.add_theme_stylebox_override("normal", UI.button_style(fill if active else base, Color("fff0c7") if active else edge, 10, 6, 5))
	button.add_theme_stylebox_override("hover", UI.button_style(fill.lightened(0.2) if active else UI.PANEL_SOFT, UI.TEAL, 10, 6, 5))
	for state in ["font_color", "font_hover_color", "font_focus_color"]:
		button.add_theme_color_override(state, UI.INK if active else UI.TEXT)

func remaining() -> int:
	var left := CAPACITY
	for idx in powered:
		left -= COST[idx]
	return left

func _refresh() -> void:
	story.text = STORY[scenario]
	var left := remaining()
	balance.text = "남은 전기   %d / %d칸" % [left, CAPACITY]
	for i in meter.size():
		meter[i].add_theme_stylebox_override("panel", UI.panel(UI.GOLD if i < left else UI.INK, UI.GOLD_DARK if i < left else UI.BORDER_MUTED, 6, 1, 0))
	for idx in ROOMS.size():
		var on := idx in powered
		_mark(pins[idx], "%s  %s  %d칸" % ["켬" if on else "끔", ROOMS[idx], COST[idx]], on, true)
		_mark(reasons[idx], "%s  ·  %s" % [ROOMS[idx], PURPOSE[scenario][idx]], priority == idx)
	for idx in plans.size():
		_mark(plans[idx], BACKUP[idx], backup == idx)
	for idx in cases.size():
		_mark(cases[idx], SCENES[idx], scenario == idx)
	school.power = powered
	_hint("장소 이름을 누르면 켜져요. 다시 누르면 꺼져요." if powered.is_empty() else "전기를 보내는 곳   " + _room_list(true))
	_wire_focus()

func _wire_focus() -> void:
	# Tab follows the plan. Arrow keys follow the physical layout of the school.
	var buttons: Array[Button] = []
	for button in stage.find_children("*", "Button", true, false):
		if button.is_visible_in_tree():
			button.focus_mode = FOCUS_ALL
			buttons.append(button)
	for i in buttons.size():
		var button := buttons[i]
		button.focus_next = button.get_path_to(buttons[(i + 1) % buttons.size()])
		button.focus_previous = button.get_path_to(buttons[i - 1])
		button.focus_neighbor_bottom = button.focus_next
		button.focus_neighbor_top = button.focus_previous
		button.focus_neighbor_left = button.focus_previous
		button.focus_neighbor_right = button.focus_next
	var side: Button = reasons[0] if editor.visible else revise
	for row in [[2, 3], [0, 1]]:
		var left := pins[row[0]]
		var right := pins[row[1]]
		left.focus_neighbor_left = left.get_path_to(left)
		left.focus_neighbor_right = left.get_path_to(right)
		right.focus_neighbor_left = right.get_path_to(left)
		right.focus_neighbor_right = right.get_path_to(side)
	for i in 2:
		pins[i + 2].focus_neighbor_top = pins[i + 2].get_path_to(cases[i])
		pins[i + 2].focus_neighbor_bottom = pins[i + 2].get_path_to(pins[i])
		pins[i].focus_neighbor_top = pins[i].get_path_to(pins[i + 2])
		pins[i].focus_neighbor_bottom = pins[i].get_path_to(pins[4])
		cases[i].focus_neighbor_bottom = cases[i].get_path_to(pins[i + 2])
	pins[4].focus_neighbor_top = pins[4].get_path_to(pins[1])
	pins[4].focus_neighbor_left = pins[4].get_path_to(pins[0])
	for idx in reasons.size():
		reasons[idx].focus_neighbor_left = reasons[idx].get_path_to(pins[idx])

func _room_list(on: bool) -> String:
	var names := PackedStringArray()
	for idx in ROOMS.size():
		if powered.has(idx) == on:
			names.append(ROOMS[idx])
	return ", ".join(names)

func _hint(message: String, error := false) -> void:
	hint.text = message
	hint.add_theme_color_override("font_color", Color("ffbd98") if error else UI.TEXT)
	if shortfall_tween:
		shortfall_tween.kill()
	hint.position.x = 43
	if error:
		shortfall_tween = create_tween()
		for x in [49, 39, 45, 43]:
			shortfall_tween.tween_property(hint, "position:x", x, 0.055)

func _change_case(idx: int) -> void:
	if scenario == idx:
		return
	scenario = idx
	priority = -1
	_edit()
	_hint("상황이 바뀌었어요. 켜 둔 곳을 살펴보고 이유를 다시 골라 봐요.")

func _switch(idx: int) -> void:
	if idx in powered:
		powered.erase(idx)
		if priority == idx:
			priority = -1
	elif remaining() >= COST[idx]:
		powered.append(idx)
	else:
		_hint("%s에 %d칸이 더 필요해요. 다른 곳을 끄고 다시 켜 봐요." % [ROOMS[idx], COST[idx] - remaining()], true)
		return
	result.hide()
	editor.show()
	_refresh()

func _choose_reason(idx: int) -> void:
	if not idx in powered:
		_hint("학교 그림에서 %s부터 켜 주세요. 전기 %d칸이 필요해요." % [ROOMS[idx], COST[idx]], true)
		pins[idx].grab_focus()
		return
	priority = idx
	_refresh()

func _choose_backup(idx: int) -> void:
	backup = idx
	_refresh()

func _finish() -> void:
	if powered.is_empty():
		_hint("먼저 학교 그림에서 전기가 필요한 곳을 켜 주세요.", true)
		pins[0].grab_focus()
		return
	if priority not in powered:
		_hint("켜 둔 곳 중 한 곳을 먼저 지키려는 이유를 골라 주세요.", true)
		reasons[powered[0]].grab_focus()
		return
	if backup < 0:
		_hint("전기가 끊겼을 때 쓸 비상 전원을 골라 주세요.", true)
		plans[0].grab_focus()
		return
	summary.text = "먼저 켤 곳   %s\n%s\n전기를 먼저 보내요.\n\n잠시 미룰 곳\n%s\n\n전기가 끊기면\n%s." % [ROOMS[priority], PURPOSE[scenario][priority], _room_list(false), BACKUP[backup]]
	var challenge := 1 if scenario == 0 else 3
	var question := "급식 시간이 늦어지면\n어떻게 할까요?" if scenario == 0 else "영상 없이 어떻게 발표할 수 있을까요?"
	if challenge in powered:
		question = "비상 전원으로 한 곳만 켠다면\n어디를 고를까요? 왜 그런가요?"
	review.text = "친구와 이야기해 봐요\n" + question
	editor.hide()
	result.show()
	_refresh()
	revise.grab_focus()

func _reset() -> void:
	powered.clear()
	priority = -1
	backup = -1
	summary.text = ""
	review.text = ""
	_edit()

func _edit() -> void:
	result.hide()
	editor.show()
	_refresh()
	pins[0].grab_focus()

func _close() -> void:
	if is_queued_for_deletion():
		return
	queue_free()
	if is_instance_valid(previous_focus) and previous_focus.is_visible_in_tree():
		previous_focus.grab_focus()
	closed.emit()

func _input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


## The school shares a logical coordinate system with the five interactive signs.
class Campus extends Control:
	var power: Array[int] = []
	var brightness := PackedFloat32Array([0, 0, 0, 0, 0])
	var elapsed := 0.0
	var frame_time := 0.0

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		frame_time += delta
		if frame_time < 1.0 / 30.0:
			return
		for i in brightness.size():
			brightness[i] = move_toward(brightness[i], 1.0 if i in power else 0.0, frame_time * 3.5)
		elapsed += frame_time
		frame_time = 0
		queue_redraw()

	func _box(x: float, y: float, w: float, h: float, color: Color) -> void:
		draw_rect(Rect2(x, y, w, h), color)

	func _oval(center: Vector2, radius: Vector2, tint: Color) -> void:
		draw_set_transform(center, 0.0, radius)
		draw_circle(Vector2.ZERO, 1.0, tint)
		draw_set_transform(Vector2.ZERO)

	func _sky() -> void:
		draw_polygon([Vector2.ZERO, Vector2(720, 0), Vector2(720, 195), Vector2(0, 195)],
			[Color("303670"), Color("36558e"), Color("f3adb7"), Color("ffa368")])
		var sunset := Vector2(65, 99)
		for i in range(5, 0, -1):
			draw_circle(sunset, 25 + 12 * i, Color(1.0, 0.76, 0.45, 0.065))
		draw_circle(sunset, 26, Color("ffe3a1"))
		for i in 25:
			var pos := Vector2(i * 193 % 710 + 4, 8 + i * 37 % 62)
			var sparkle := 0.5 + 0.4 * sin(elapsed * 1.3 + i * 7)
			draw_circle(pos, 1.0 + sparkle, Color(1.0, 0.92, 0.83, sparkle))
		for i in 7:
			var x := fposmod(i * 127 + elapsed * 4, 930.0) - 98.0
			var y := 19 + i * 79 % 85
			var tint := Color(1.0, 0.73, 0.75, 0.42)
			draw_line(Vector2(x - 38, y), Vector2(x + 68, y), tint, 3)
			draw_line(Vector2(x - 5, y - 6), Vector2(x + 39, y - 6), tint, 4)
		for i in 28:
			var x := i * 28
			var y := 136 + (i * 43) % 50
			_box(x, y, 26, 120, Color("4c4775"))
			for j in 3:
				_box(x + 4 + j * 7, y + 7, 4, 7, Color("d4a293"))
		for i in 18:
			draw_circle(Vector2(i * 49, 230 + i * 11 % 36), 61, Color("244c60"))
		_box(0, 258, 720, 152, Color("205652"))
		_box(0, 323, 720, 70, Color("29665d"))
		draw_colored_polygon([Vector2(328, 290), Vector2(392, 290), Vector2(484, 410), Vector2(236, 410)], Color("797c86"))
		for i in 22:
			_oval(Vector2(i * 137 % 720, 343 + i * 19 % 69), Vector2(9, 2), Color("388377"))

	func _wing(x: int, lower: int) -> void:
		_box(x, 97, 264, 212, Color("333958"))
		_box(x + 4, 99, 256, 200, Color("b48282"))
		_box(x + 12, 99, 240, 197, Color("cd9b8a"))
		for row in 12:
			_box(x + 5, 109 + 15 * row, 254, 1, Color("b97f74"))
		draw_colored_polygon([Vector2(x - 12, 103), Vector2(x + 14, 66), Vector2(x + 250, 66), Vector2(x + 277, 103)], Color("344769"))
		for y in [71, 78, 85, 92, 99]:
			_box(x + 12 - (y - 70) * 0.65, y, 239 + (y - 70) * 1.3, 2, Color("526388"))
		for y in [102, 211, 297]:
			_box(x - 7, y, 278, 10, Color("58475a"))
			_box(x - 9, y, 282, 5, Color("f6c59f"))
		for idx in [lower + 2, lower]:
			var y := 133 if idx > 1 else 248
			var glow := brightness[idx]
			for j in 4:
				var light := clampf(glow * 1.6 - j * 0.19, 0, 1)
				var wx := x + 19 + j * 57
				_box(wx - 4, y - 5, 54, 49, Color("805860"))
				_box(wx - 2, y - 3, 50, 47, Color("ffe0b6"))
				_box(wx, y, 46, 42, Color("233659"))
				_box(wx + 3, y + 2, 40, 38, Color("40577a").lerp(Color("ffd065"), light))
				draw_colored_polygon([Vector2(wx + 3, y + 2), Vector2(wx + 43, y + 2), Vector2(wx + 3, y + 35)], Color("6380a1").lerp(Color("fff4b5"), light))
				if light > 0:
					_activity(idx, j, wx + 3, y + 40, light)
				_box(wx + 21, y, 4, 42, Color("313655"))
				_box(wx, y + 11, 46, 3, Color("313655"))
				_box(wx - 5, y + 44, 56, 5, Color("f6c59f"))
				if light > 0:
					for k in 4:
						draw_circle(Vector2(wx + 23, y + 21), 26 + k * 6, Color(1.0, 0.73, 0.24, 0.08 * light))
			if glow > 0 and idx < 2:
				var beam := Color(1.0, 0.75, 0.3, 0.35 * glow)
				var fade := Color(beam, 0)
				draw_polygon([Vector2(x + 19, 307), Vector2(x + 236, 307), Vector2(x + 258, 355), Vector2(x, 355)],
					[beam, beam, fade, fade])

	# Small silhouettes become visible behind the glass as the lights come on.
	func _activity(room: int, pane: int, x: float, y: float, light: float) -> void:
		var ink := Color("634556", light)
		var bob := sin(elapsed * 2 + pane * 4) * 1.2
		if room == 0 and pane in [1, 2]:
			var green := Color("147e65", light)
			_box(x + 6, y - 21, 5, 13, green)
			_box(x + 2, y - 17, 13, 5, green)
			_box(x + 23, y - 8, 17, 6, ink)
			_box(x + 36, y - 14, 4, 14, ink)
			return
		if room == 1 and pane % 2 == 0:
			_box(x + 1, y - 9, 15, 9, ink)
			_box(x, y - 11, 17, 2, ink)
			for i in 3:
				var t := fposmod(elapsed * 0.7 + i * 0.33, 1)
				draw_circle(Vector2(x + 9 + sin(t * 7) * 2, y - 12 - 13 * t), 2 + t * 2, Color(1, 1, 1, light * (1 - t)))
		else:
			draw_circle(Vector2(x + 9, y - 3), 7, ink)
			_box(x + 2, y - 4, 14, 4, ink)
			draw_circle(Vector2(x + 9, y - 14 + bob), 5, ink)
			if room == 1:
				_box(x + 3, y - 22 + bob, 12, 5, Color(1, 1, 1, light))
		if room == 3:
			_box(x + 24, y - 19, 15, 12, ink)
			_box(x + 26, y - 17, 11, 8, Color("71dcdf", light))
			_box(x + 30, y - 7, 3, 7, ink)
		else:
			_box(x + 23, y - 6, 16, 6, ink)
			_box(x + 25, y - 9, 13, 3, Color("a25a53", light))

	func _tower() -> void:
		_box(359, 10, 3, 52, Color("edd1a9"))
		var flap := 3.0 * sin(elapsed * 4)
		draw_colored_polygon([Vector2(362, 11), Vector2(376, 13 + flap), Vector2(397, 18 - flap), Vector2(377, 25 + flap), Vector2(362, 28)], Color("ff706b"))
		_box(297, 92, 126, 217, Color("855d65"))
		_box(302, 93, 116, 210, Color("efc39e"))
		_box(312, 102, 96, 198, Color("c38b80"))
		draw_colored_polygon([Vector2(283, 105), Vector2(360, 42), Vector2(437, 105)], Color("304365"))
		draw_colored_polygon([Vector2(298, 101), Vector2(360, 53), Vector2(422, 101)], Color("a96563"))
		for i in [-1, 1]:
			draw_line(Vector2(360, 42), Vector2(360 + 78 * i, 105), Color("ffb87e"), 6.0, true)
		var center := Vector2(360, 124)
		draw_circle(center, 44, Color("563e54"))
		draw_circle(center, 39, Color("ffb772"))
		draw_circle(center, 34, Color("ffedc2"))
		for i in 12:
			draw_circle(center + Vector2.from_angle(i * TAU / 12.0) * 28, 2.4, Color("503f57"))
		draw_line(center, center + Vector2(-5, 17), Color("443856"), 5.0, true)
		draw_line(center, center + Vector2(0, -24), Color("443856"), 3.0, true)
		draw_circle(center, 4, Color("bd6954"))
		_box(317, 180, 86, 31, Color("374557"))
		draw_string(get_theme_default_font(), Vector2(317, 202), "우리 학교", HORIZONTAL_ALIGNMENT_CENTER, 86, 17, Color("fff0c2"))
		_box(320, 230, 80, 72, Color("39354c"))
		for i in [326, 363]:
			_box(i, 235, 31, 64, Color("57718b"))
			_box(i, 235, 31, 13, Color("85a1b4"))
			_box(i + 13, 257, 5, 15, Color("ffe299"))
		for i in 3:
			_box(311 - i * 7, 299 + i * 6, 98 + i * 14, 6, Color("b89c96"))
			_box(311 - i * 7, 299 + i * 6, 98 + i * 14, 2, Color("ffe4c1"))

	func _tree(x: int, y: int) -> void:
		_oval(Vector2(x, y), Vector2(36, 6), Color("164748"))
		_box(x - 5, y - 76, 10, 76, Color("5b4853"))
		for i in 3:
			var top := Vector2(x, y - 145 + i * 26)
			var radius := 28 + 5 * i
			draw_colored_polygon([top, top + Vector2(-radius, 60), top + Vector2(radius, 60)], Color("123b48"))
			draw_colored_polygon([top, top + Vector2(-radius, 54), top + Vector2(5, 53)], Color("287168"))

	func _fountain() -> void:
		var on := brightness[4]
		var center := Vector2(276, 370)
		_oval(center + Vector2(0, 10), Vector2(74, 18), Color("434965"))
		_oval(center, Vector2(74, 18), Color("b9c2d3"))
		_oval(center, Vector2(65, 13), Color("385c80").lerp(Color("70e8ee"), on))
		_box(267, 337, 18, 33, Color("97a0ba"))
		_oval(center - Vector2(0, 32), Vector2(32, 8), Color("c3d5e4"))
		if on > 0.0:
			for j in 5:
				var velocity := (j - 2) * 25.0
				var height := (55 - absf(velocity) * 0.55) * on
				for i in 18:
					var t := fposmod(i / 18.0 + elapsed * 0.93, 1.0)
					var offset := Vector2(velocity * t, -32 - 4 * height * t * (1 - t) + 32 * t * t)
					draw_circle(center + offset, 2.3, Color(0.65, 0.97, 1.0, on * (1.0 - 0.42 * t)))

	func _draw() -> void:
		_sky()
		_wing(51, 0)
		_wing(405, 1)
		_tower()
		for x in [12, 54, 663, 709]:
			_tree(x, 325 + x % 34)
		_fountain()
		for i in 27:
			var point := Vector2(i * 141 % 720, 306 + i * 67 % 108) + Vector2(sin(i + elapsed), cos(i + elapsed * 0.7)) * 9
			var pulse := 0.55 + 0.38 * sin(elapsed * 2 + i)
			draw_circle(point, 6.0, Color(1, 0.86, 0.41, 0.17 * pulse))
			draw_circle(point, 2.1, Color(1, 0.92, 0.5, pulse))
