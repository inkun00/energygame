extends Control

## One student's notes live only in this overlay until they explicitly download a copy.
signal closed

const UI = preload("res://scripts/ui/CommercialUI.gd")
const LANDSCAPE = preload("res://assets/kingdom/kingdom_stage_100.webp")
const DEFAULT_HERO = preload("res://assets/characters/eco_roster/captain_eco.webp")
const PAGE := Vector2(1180, 660)
const INK := Color("173b34")
const MUTED := Color("4c685f")
const JADE := Color("087351")
const PAPER := Color("fffbed")
const RULE := Color("d2d7c5")
const NOTICE := "이름과 답이 파일에 담겨요. 창을 닫으면 입력한 글은 지워져요."
const EXAMPLES := {
	"교실 조명": "교실을 마지막으로 나갈 때 불을 끌게요.",
	"컴퓨터": "컴퓨터 수업이 끝나면 전원을 끌게요.",
	"선풍기": "방에서 나갈 때 선풍기를 끌게요."
}

var _book: Control
var _data: Dictionary
var _reflection: TextEdit
var _promise: TextEdit
var _status: Label
var _portrait: Texture2D
var _focus: Array[Control] = []
var _closing := false

func setup(data: Dictionary) -> void:
	name = "FieldJournal"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	_data = data.duplicate()
	var path := str(data.get("avatar", ""))
	_portrait = load(path) as Texture2D if path.begins_with("res://assets/characters/") and ResourceLoader.exists(path) else DEFAULT_HERO
	var veil := ColorRect.new()
	veil.color = Color("071f1ef0")
	add_child(veil)
	veil.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_book = Control.new()
	_book.size = PAGE
	_book.pivot_offset = PAGE / 2
	add_child(_book)
	_book.draw.connect(_draw_book)
	resized.connect(_fit)
	_fit()
	_results()
	_questions()
	for i in _focus.size():
		_focus[i].focus_next = _focus[i].get_path_to(_focus[(i + 1) % _focus.size()])
		_focus[i].focus_previous = _focus[i].get_path_to(_focus[i - 1])
	_reflection.grab_focus()
	var enter := create_tween().set_parallel()
	enter.tween_property(_book, "modulate:a", 1.0, 0.28).from(0.0)
	enter.tween_property(_book, "rotation", 0.0, 0.48).from(-0.045).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _fit() -> void:
	_book.position = (size - PAGE) * 0.5
	_book.scale = Vector2.ONE * minf(size.x / 1220.0, size.y / 700.0)

func _draw_book() -> void:
	_book.draw_style_box(UI.panel(Color("185443"), UI.TEAL_DARK, 27, 2, 16), Rect2(Vector2.ZERO, PAGE))
	for x in [18, 591]:
		for i in range(3, -1, -1):
			var sheet := UI.panel(PAPER if i == 0 else Color("e9dfc5"), Color("b9ac8e"), 13, 1, 0)
			_book.draw_style_box(sheet, Rect2(x, 17 + i * 3, 571, 617))
	for i in 26:
		var tint := Color(0.28, 0.21, 0.09, 0.16 * (1.0 - i / 26.0))
		for side in [-1, 1]:
			_book.draw_rect(Rect2(590 + side * i, 21, 1, 609), tint)
	for y in [76, 113, 295, 332, 514, 551]:
		for x in [570, 610]:
			_book.draw_circle(Vector2(x, y), 10, Color("b5aa87"), true, -1, true)
			_book.draw_circle(Vector2(x, y), 8, UI.INK, true, -1, true)
		for layer in [[4, "643f24", 9], [1, "c88732", 9], [-2, "ffe195", 5], [-3, "fff8db", 2]]:
			_book.draw_line(Vector2(568, y + layer[0]), Vector2(612, y + layer[0]), Color(layer[1]), layer[2], true)
	for y in [240, 330]:
		_book.draw_dashed_line(Vector2(52, y), Vector2(550, y), RULE, 2, 5)
	_book.draw_dashed_line(Vector2(630, 225), Vector2(1128, 225), RULE, 2, 5)

func _place(node: Control, rect: Rect2, parent: Control = null) -> void:
	(parent if parent else _book).add_child(node)
	node.position = rect.position
	node.size = rect.size

func _label(copy: String, rect: Rect2, pixels: int, color := INK, wrap := false) -> Label:
	var label := Label.new()
	label.text = copy
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", pixels)
	if pixels >= 23:
		label.add_theme_constant_override("outline_size", 3)
		label.add_theme_color_override("font_outline_color", color)
	_place(label, rect)
	return label

func _panel(rect: Rect2, fill: Color, stroke: Color, radius := 10) -> Panel:
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel", UI.panel(fill, stroke, radius, 1, 0))
	_place(panel, rect)
	return panel

func _image(texture: Texture2D, rect: Rect2, parent: Control) -> TextureRect:
	var photo := TextureRect.new()
	photo.texture = texture
	photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	photo.mouse_filter = MOUSE_FILTER_IGNORE
	_place(photo, rect, parent)
	return photo

func _results() -> void:
	var photo := _panel(Rect2(49, 43, 504, 149), UI.INK, UI.GOLD, 14)
	photo.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	_image(LANDSCAPE, Rect2(Vector2.ZERO, photo.size), photo)
	var shade := GradientTexture2D.new()
	shade.gradient = Gradient.new()
	shade.gradient.colors = PackedColorArray([Color("072c2be8"), Color("092926cb"), Color("09292600")])
	shade.gradient.offsets = PackedFloat32Array([0, 0.4, 0.85])
	_image(shade, Rect2(Vector2.ZERO, photo.size), photo).stretch_mode = TextureRect.STRETCH_SCALE
	var hero := _image(_portrait, Rect2(300, 8, 187, 280), photo)
	create_tween().tween_property(hero, "position:y", 8.0, 0.65).from(90.0).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_label("에코 히어로즈    /    마을 탐험", Rect2(73, 57, 306, 32), 17, UI.GOLD)
	_label("나의 에너지 탐구 수첩", Rect2(71, 88, 345, 47), 31, Color.WHITE)
	_label(str(_data.name), Rect2(73, 138, 290, 33), 21, Color("e1fff1"))
	_label(_context(), Rect2(52, 196, 498, 40), 18, MUTED, true)
	_label("내 추천", Rect2(52, 248, 74, 38), 18, JADE)
	_label(str(_data.project), Rect2(128, 248, 288, 38), 24)
	_panel(Rect2(418, 252, 132, 31), Color("dcefe1"), Color("bbd9be"), 15)
	_label(_decision(), Rect2(419, 252, 130, 31), 16, JADE).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label(str(_data.reason), Rect2(52, 285, 498, 42), 18, INK, true)
	_label("전기 공급률", Rect2(52, 341, 186, 39), 24)
	_label(_comparison(), Rect2(227, 342, 322, 36), 17, JADE).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_meter("마을 낮", _data.day, 386, Color("ecab31"))
	_meter("마을 밤", _data.night, 429, Color("5361b0"))
	_meter("내 구역 밤", _data.personal_night, 472, JADE)
	_panel(Rect2(49, 525, 504, 86), Color("ebefdf"), Color("d8deca"))
	_label(str(_data.cause), Rect2(66, 528, 471, 80), 17, INK, true)

func _decision() -> String:
	if _data.get("donated", false): return "지원받았어요"
	return "모둠이 지었어요" if _data.built else "짓지 않았어요"

func _context() -> String:
	var resident := str(_data.resident)
	return str(_data.weather) + ("   ·   " + resident if not resident.is_empty() else "")

func _comparison() -> String:
	if _data.previous_night < 0:
		return "첫 번째 전력 시험"
	return "마을 밤  ·  첫 시험 %d%%  →  이번 %d%%" % [_data.previous_night, _data.night]

func _meter(title: String, value: int, y: int, color: Color) -> void:
	_label(title, Rect2(52, y, 94, 36), 19)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.add_theme_stylebox_override("background", UI.panel(Color("e6e4d4"), Color("d7d6c6"), 8, 1, 0))
	bar.add_theme_stylebox_override("fill", UI.panel(color, color.darkened(0.08), 8, 1, 0))
	_place(bar, Rect2(150, y + 10, 316, 16))
	create_tween().tween_property(bar, "value", value, 0.65).set_delay(y * 0.0007).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_label("%d%%" % value, Rect2(469, y, 81, 36), 23).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

func _button(copy: String, rect: Rect2, callback: Callable, main := false) -> Button:
	var button := Button.new()
	button.text = copy
	button.add_theme_font_size_override("font_size", 21 if main else 17)
	if main:
		UI.apply_primary_button(button)
	else:
		UI.apply_secondary_button(button)
		button.add_theme_stylebox_override("focus", UI.focus_ring(UI.GOLD_DARK))
	_place(button, rect)
	button.pressed.connect(callback)
	_focus.append(button)
	return button

func _editor(id: String, hint: String, y: int) -> TextEdit:
	var edit := TextEdit.new()
	edit.name = id
	edit.placeholder_text = hint
	edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	edit.add_theme_stylebox_override("normal", UI.padded_panel(Color("fffef9"), Color("bfd1c2"), 13, 10))
	edit.add_theme_stylebox_override("focus", UI.focus_ring(JADE))
	edit.add_theme_font_size_override("font_size", 20)
	edit.add_theme_color_override("font_color", INK)
	edit.add_theme_color_override("font_placeholder_color", Color("687e75"))
	edit.add_theme_color_override("caret_color", JADE)
	edit.add_theme_color_override("selection_color", Color("a7e0c5"))
	_place(edit, Rect2(630, y, 498, 90))
	edit.text_changed.connect(func(): _notice(NOTICE))
	_focus.append(edit)
	return edit

func _questions() -> void:
	_label("다시 한다면?", Rect2(630, 44, 340, 45), 28)
	_label("전기를 더 잘 보내려면 무엇을 바꿀까요?", Rect2(630, 90, 498, 30), 19, MUTED)
	_reflection = _editor("Reflection", "예) 낮에 남는 전기를 저장해서 밤에 쓸래요.", 122)
	_label("나의 절약 약속", Rect2(630, 235, 498, 45), 28)
	_label("언제, 어디서 무엇을 할까요? 예시를 골라 고쳐도 돼요.", Rect2(630, 281, 498, 30), 19, MUTED)
	var x := 630
	for key in EXAMPLES:
		_button(key, Rect2(x, 318, 158, 44), _choose.bind(key))
		x += 170
	_promise = _editor("Promise", "직접 실천할 수 있는 약속을 적어요.", 375)
	_panel(Rect2(630, 477, 498, 64), Color("f7edd0"), Color("e9dbaf"))
	_label("다음 수업", Rect2(645, 480, 95, 58), 19, Color("865015"))
	_label("저장한 파일을 열고 실천한 날이나\n어려웠던 점을 적어 친구와 나눠요.", Rect2(749, 480, 374, 58), 17)
	_button("닫기", Rect2(1042, 43, 86, 42), _close)
	_button("내 수첩 저장", Rect2(938, 554, 190, 56), _save, true)
	_status = _label(NOTICE, Rect2(630, 550, 296, 65), 16, MUTED, true)

func _choose(key: String) -> void:
	_promise.select_all()
	_promise.insert_text_at_caret(EXAMPLES[key])
	_promise.grab_focus()

func _notice(copy: String, error := false) -> void:
	_status.text = copy
	_status.add_theme_color_override("font_color", Color("a13720") if error else MUTED)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_close()
		elif event.keycode == KEY_TAB:
			var index := _focus.find(get_viewport().gui_get_focus_owner())
			_focus[(index + (-1 if event.shift_pressed else 1)) % _focus.size()].grab_focus()
			get_viewport().set_input_as_handled()

func _close() -> void:
	if _closing:
		return
	_closing = true
	closed.emit()
	queue_free()

func _save() -> void:
	for field in [_reflection, _promise]:
		var value: String = field.text.strip_edges()
		if value.is_empty() or value.length() > 120:
			_notice("다음에 바꿀 점을 1~120자로 적어 주세요." if field == _reflection else "절약 약속을 1~120자로 적어 주세요.", true)
			field.grab_focus()
			return
	var filename := "eco-journal-%d.html" % int(Time.get_unix_time_from_system() * 1000)
	var html := _report()
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(html.to_utf8_buffer(), filename, "text/html;charset=utf-8")
		_notice("다운로드를 요청했어요. 브라우저에서 파일을 확인해요.")
		return
	var downloads := OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	if downloads.is_empty() or not _write_file(downloads.path_join(filename), html):
		_notice("저장하지 못했어요. 다운로드 폴더와 남은 용량을 확인해요.", true)
		return
	_notice("다운로드 폴더에 저장했어요.\n" + filename)

func _write_file(path: String, html: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not file:
		return false
	file.store_string(html)
	file.flush()
	return file.get_error() == OK and file.get_length() == html.to_utf8_buffer().size()

func _report() -> String:
	# Keep all text in escaped text nodes. The offline worksheet has no script or remote resources.
	var image := _portrait.get_image()
	if image.is_compressed():
		image.decompress()
	image.resize(160, 240, Image.INTERPOLATE_LANCZOS)
	var hero := Marshalls.raw_to_base64(image.save_png_to_buffer())
	return """<!doctype html>
<html lang="ko"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; img-src data:">
<title>나의 에너지 탐구 수첩</title>
<style>
body{font:16px/1.6 'Malgun Gothic',sans-serif;background:#e6efe8;color:#173b34;margin:0;overflow-wrap:anywhere}
main{max-width:680px;margin:24px auto;padding:3vw;background:#fffdf5;border-radius:18px}
header{background:#15493c;color:white;border-radius:14px;padding:18px 24px;overflow:hidden}
img{float:right;width:88px;margin:0 -8px -30px 8px}small{color:#ffda78;font-weight:bold}
h1{font-size:25px;margin:3px 0}h2{font-size:18px;color:#097052;margin:15px 0 3px}p{margin:3px 0}
aside{background:#f5edce;border-left:5px solid #eaaa39;padding:10px 16px;margin-top:18px}
aside h2{margin-top:0}label{margin-right:16px;white-space:nowrap}input{accent-color:#087351}
div{background:white;min-height:3.2em;border:1px dashed #63897b;padding:5px}
footer{font-size:14px;margin-top:10px;color:#405e59}
@media print{body{font-size:11pt;background:white}main{margin:0;padding:0}header,aside{-webkit-print-color-adjust:exact;print-color-adjust:exact}aside{break-inside:avoid}footer{display:none}}
</style>
<main><header><img alt="" src="data:image/png;base64,%s"><small>에코 히어로즈　 /　 %s</small>
<h1>나의 에너지 탐구 수첩</h1>%s</header>
<h2>내 추천　%s · %s</h2><p>%s</p><p>%s</p>
<h2>전기 공급률</h2><b>마을 낮 %d%%　 마을 밤 %d%%　 내 구역 밤 %d%%</b>
<p>%s</p><p>%s</p><h2>다시 한다면?</h2><p>%s</p><h2>나의 절약 약속</h2><p>%s</p>
<aside><h2>다음 수업에 확인해요</h2>
<label><input type="radio" name="done">실천했어요</label><label><input type="radio" name="done">조금 해 봤어요</label><label><input type="radio" name="done">아직 못 했어요</label>
<p>언제 무엇을 해 봤나요? 어려웠다면 다음에는 어떻게 바꿀까요?</p>
<div role="textbox" aria-label="실천한 일이나 다음 계획" contenteditable="plaintext-only"></div></aside>
<footer>이 칸에 적은 답은 자동으로 저장되지 않아요. 남기려면 인쇄 메뉴에서 종이나 PDF로 출력하세요.</footer></main></html>""" % [
		hero, Time.get_date_string_from_system(), str(_data.name).xml_escape(), str(_data.project).xml_escape(),
		_decision(), _context().xml_escape(), str(_data.reason).xml_escape(), _data.day, _data.night,
		_data.personal_night, _comparison(), str(_data.cause).xml_escape(),
		_reflection.text.strip_edges().xml_escape(), _promise.text.strip_edges().xml_escape()
	]
