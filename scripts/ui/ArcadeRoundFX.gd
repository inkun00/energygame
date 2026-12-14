extends Control

## Round-wide cues live above the guide and never consume an arcade input.
var arena: Control
var points_slot: Control
var timer: ProgressBar
var feedback: Label
var judgement_left := 0.0
var positive := false
var accent := Color("83efc6")
var reduced_motion := false
var countdown := 0
var headline := ""
var headline_left := 0.0
var headline_duration := 1.0
var final_seconds := 0
var last_score := 0
var shown_points := 0
var shown_streak := 0
var points_left := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if OS.has_feature("web"):
		reduced_motion = bool(JavaScriptBridge.eval("window.matchMedia('(prefers-reduced-motion: reduce)').matches", true))
	reset()

func reset(color: Color = Color("83efc6")) -> void:
	accent = color
	judgement_left = 0.0
	shown_points = 0
	shown_streak = 0
	headline = ""
	headline_left = 0.0
	points_left = 0.0
	final_seconds = 0
	countdown = 0
	last_score = 0
	hide()
	set_process(false)

func show_count(value: int) -> void:
	if value == countdown:
		return
	countdown = value
	_head(str(value), 0.95)
	AudioManager.play_arcade_cue("arcade_tick")

func start_round() -> void:
	countdown = 0
	_head("시작!", 0.54)
	AudioManager.play_arcade_cue("arcade_start")

func clock_changed(seconds: int) -> void:
	if seconds < 1 or seconds > 5 or seconds == final_seconds:
		return
	if final_seconds == 0:
		AudioManager.play_arcade_cue("arcade_tick")
	final_seconds = seconds
	show()
	queue_redraw()

func score_changed(value: int, streak: int) -> void:
	if value == last_score:
		return
	var change := value - last_score
	# Display the actual change at the score cap and at zero.
	shown_points = change
	last_score = value
	shown_streak = streak
	_show_points()
	show()
	set_process(true)

func _show_points() -> void:
	points_left = 0.83

func _head(value: String, duration: float) -> void:
	headline = value
	headline_left = duration
	headline_duration = duration
	show()
	set_process(true)
	queue_redraw()

func _process(delta: float) -> void:
	headline_left = maxf(0, headline_left - delta)
	points_left = maxf(0, points_left - delta)
	judgement_left = maxf(0, judgement_left - delta)
	if headline_left + points_left + judgement_left <= 0.0:
		set_process(false)
		visible = final_seconds > 0
	queue_redraw()

func judgement(success: bool) -> void:
	positive = success
	points_left = 0.0
	judgement_left = 0.62
	show()
	set_process(true)
	queue_redraw()

func _draw() -> void:
	if not is_instance_valid(arena):
		return
	var field := arena.get_global_rect()
	field.position -= global_position
	var font := get_theme_default_font()
	var dark := Color("0b2632f2")
	if headline_left > 0.0:
		var t := 1.0 - headline_left / headline_duration
		var center := size * 0.5 if countdown > 0 else Vector2(field.get_center().x, field.position.y - 24)
		if countdown == 0:
			if is_instance_valid(timer) and timer.is_visible_in_tree():
				center = timer.get_global_rect().get_center() - global_position
				draw_rect(Rect2(center - Vector2(49,16),Vector2(98,32)),dark)
				draw_string(font,center+Vector2(-48,7),headline,HORIZONTAL_ALIGNMENT_CENTER,96,21,Color.WHITE)
		else:
			_countdown_dial(center,t,font,dark)
	if is_instance_valid(timer) and timer.is_visible_in_tree() and headline_left <= 0:
		var track := timer.get_global_rect()
		track.position -= global_position
		for i in range(1,10):
			var x := track.position.x + track.size.x * i / 10.0
			draw_line(Vector2(x,track.position.y),Vector2(x,track.end.y),Color("07172d77"),2.0)
		if final_seconds > 0:
			draw_rect(Rect2(track.position, Vector2(track.size.x * timer.value / timer.max_value,track.size.y)),Color("ff9963"))
	if points_left > 0.0 and is_instance_valid(points_slot) and points_slot.is_visible_in_tree():
		var color := Color("86ffce") if shown_points > 0 else Color("ffad8b")
		var r := points_slot.get_global_rect()
		var origin := r.get_center() - global_position
		var t := 1.0-points_left/0.83
		var strength := 0.0 if reduced_motion else pow(1.0-t,3)
		var caption := "%+d점" % shown_points
		if shown_points > 0 and shown_streak >= 2:
			caption += "  · %d연속" % shown_streak
		var fs := 19 if caption.length() < 12 else 16
		var span := minf(r.size.x, font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x+24)
		var fade := 1.0-smoothstep(0.76,1.0,t)
		draw_set_transform(origin+Vector2(0,4*strength),0,Vector2.ONE*(1+0.08*strength))
		draw_rect(Rect2(-span/2,-15,span,30),Color(color,fade*0.14))
		draw_string(font,Vector2(-span/2,7),caption,HORIZONTAL_ALIGNMENT_CENTER,span,fs,Color(color,fade))
		draw_set_transform(Vector2.ZERO)
	if judgement_left > 0 and is_instance_valid(feedback) and feedback.is_visible_in_tree():
		var area := feedback.get_global_rect()
		area.position -= global_position
		var c := Color("70ffbb") if positive else Color("ff946f")
		var q := judgement_left/0.62
		var length := 36.0 if reduced_motion else 20.0+ease(q,0.35)*minf(88,area.size.x*0.09)
		for side in [-1,1]:
			var point := Vector2(area.get_center().x+side*(area.size.x*0.5-5),area.end.y-1)
			draw_line(point,point-Vector2(side*length,0),Color(c,q),3,true)

func _countdown_dial(center: Vector2,t: float,font: Font,dark: Color) -> void:
	var radius := 53.0 + (0.0 if reduced_motion else 10.0 * pow(1.0 - t, 3))
	for i in 24:
		var d := Vector2.from_angle(i*TAU/24.0)
		draw_line(center+d*(radius+9),center+d*(radius+14+(5 if i%3==0 else 0)),Color(accent,0.9 if i%3==0 else 0.46),3.0,true)

	draw_circle(center, radius, dark, true, -1, true)
	draw_arc(center, radius, -PI / 2, TAU - PI / 2, 64, Color(accent, 0.35), 3, true)
	draw_arc(center, radius + 2, -PI / 2, -PI / 2 + TAU * (1.0 if reduced_motion else maxf(0.03, 1.0 - t)), 64, accent, 5, true)
	draw_string(font, center + Vector2(-65, 16), headline, HORIZONTAL_ALIGNMENT_CENTER, 130, 42 if countdown > 0 else 33, Color.WHITE)
