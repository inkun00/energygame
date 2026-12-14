extends SceneTree

const JOURNAL = preload("res://scripts/ui/FieldJournal.gd")
const DATA := {
	"name": "햇살 탐험가", "project": "에너지 저장소", "reason": "낮에 남는 전기를 모아 밤에 쓰려고 추천했어요.",
	"weather": "흐린 낮", "resident": "주민과 함께 연못 보호", "built": true,
	"day": 100, "night": 75, "personal_night": 0, "previous_night": 12,
	"cause": "한 구역의 배터리는 비었는데 다른 구역에는 전기가 남았어요.",
	"avatar": "res://assets/characters/eco_roster/solar_fox_sol.webp"
}
var errors := 0

class TestJournal extends JOURNAL:
	var attempted_path := ""
	var simulate_error := false

	func _write_file(path: String, html: String) -> bool:
		# Keep even synthetic student records out of the user's Downloads folder.
		attempted_path = path
		return super._write_file("res://.godot" if simulate_error else "res://.godot/journal-test.html", html)

func _initialize() -> void:
	call_deferred("_run")

func _check(valid: bool, why: String) -> void:
	if valid:
		return
	errors += 1
	push_error(why)

func _snapshot() -> void:
	if "--snapshots" not in OS.get_cmdline_user_args() or DisplayServer.get_name() == "headless":
		return
	await create_timer(1.2).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/journal-%s.png" % root.size.x)

func _click(journal: Control, title: String) -> void:
	for button in journal.find_children("*", "Button", true, false):
		if button.text != title:
			continue
		var center: Vector2 = button.get_global_rect().get_center()
		var motion := InputEventMouseMotion.new()
		motion.position = center
		root.push_input(motion, true)
		for pressed in [true, false]:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = pressed
			click.position = center
			root.push_input(click, true)
		return
	_check(false, "Button missing: " + title)

func _key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = pressed
		root.push_input(event, true)

func _run() -> void:
	create_timer(15.0).timeout.connect(func(): push_error("Journal test timed out"); quit(1))
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	for dims in [Vector2i(1280, 720), Vector2i(1024, 600)]:
		root.size = dims
		await process_frame
		var journal := TestJournal.new()
		root.add_child(journal)
		var data := DATA.duplicate()
		if dims.x == 1024:
			data.previous_night = -1
			data.built = false
		journal.setup(data)
		var closed := [0]
		journal.closed.connect(func(): closed[0] += 1)
		await process_frame
		journal._book.rotation = 0
		_check(journal._promise.text == "" and journal._reflection.text == "", "New journal inherits no private text")
		_click(journal, "교실 조명")
		_check(journal._promise.text == JOURNAL.EXAMPLES["교실 조명"], "Click inserts a pledge")
		_click(journal, "컴퓨터")
		_check(journal._promise.text == JOURNAL.EXAMPLES["컴퓨터"], "Change of mind replaces the previous example")
		journal._promise.text = "  "
		_click(journal, "내 수첩 저장")
		_check(journal._reflection.has_focus() and journal._status.text.contains("바꿀 점"), "First blank answer returns to first field")
		journal._reflection.insert_text_at_caret("다음엔 낮에 전기를 저장하고 밤에 꺼내 쓸래요.")
		_click(journal, "내 수첩 저장")
		_check(journal._promise.has_focus() and journal._status.text.contains("절약 약속"), "Whitespace cannot pass")
		journal._promise.text = "가".repeat(121)
		_click(journal, "내 수첩 저장")
		_check(journal.attempted_path.is_empty() and journal._status.text.contains("120"), "Long answers are never silently truncated")
		_key(KEY_TAB)
		_check(root.gui_get_focus_owner() is Button, "Tab works inside a multi-line input")
		_click(journal, "선풍기")
		journal._promise.insert_text_at_caret(" 가족과 함께요.")
		await _snapshot()
		for child in journal._book.get_children():
			_check(journal.get_global_rect().encloses(child.get_global_rect()), "No controls outside viewport")
		_check(journal._comparison().contains("12%") == (data.previous_night >= 0), "Only a retry displays the initial coverage")
		_check(journal._decision().begins_with("모둠") == data.built, "Adopted recommendation is accurate")
		journal._reflection.insert_text_at_caret("<b> &")
		var html := journal._report()
		_check(html.contains("&lt;b&gt; &amp;") and html.contains("가족과 함께요.") and html.contains("마을 밤 75%") and html.contains("내 구역 밤 0%"), "Escaped personal responses and exact measurements")
		_check(html.contains("실천했어요") and html.contains("contenteditable"), "Check-in activity is included")
		journal._reflection.text = "다음엔 낮에 전기를 저장하고 밤에 꺼내 쓸래요."
		await process_frame
		journal.simulate_error = true
		_click(journal, "내 수첩 저장")
		_check(journal._status.text.contains("못했어요"), "Directory write fails safely")
		journal.simulate_error = false
		_click(journal, "내 수첩 저장")
		_check(journal.attempted_path.ends_with(".html") and not journal.attempted_path.contains(data.name), "Neutral filename")
		_check(journal._status.text.contains("저장했어요") and FileAccess.get_file_as_string("res://.godot/journal-test.html") == journal._report(), "A retry exports both answers")
		if dims.x == 1280:
			_click(journal, "닫기")
		else:
			_key(KEY_ESCAPE)
		await process_frame
		_check(closed[0] == 1 and not is_instance_valid(journal), "Mouse and keyboard close only once")
	if not errors:
		print("FieldJournalTest passed")
	quit(int(errors > 0))
