extends Control

## Miniature landscape. Movement reflects the shared forecast, never drives the simulation.
var weather := "clear"
var clock := 0.0
var rotor := 0.0
var _accumulator := 0.0
var _change: Tween

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true

func set_weather(value: String) -> void:
	if value == weather: return
	weather = value
	if _change and _change.is_valid(): _change.kill()
	modulate = Color(0.72, 0.84, 0.9)
	_change = create_tween()
	_change.tween_property(self, "modulate", Color.WHITE, 0.32).set_trans(Tween.TRANS_SINE)
	queue_redraw()

func _process(delta: float) -> void:
	if not is_visible_in_tree(): return
	_accumulator += delta
	if _accumulator < 0.04: return
	var wind := 0.22 if weather == "calm" else (2.4 if weather == "wind" else 1.1)
	rotor = fposmod(rotor + wind * _accumulator, TAU)
	clock += _accumulator
	_accumulator = 0.0
	queue_redraw()

func _turbine(base: Vector2, h: float) -> void:
	var hub := base - Vector2(0, h)
	draw_line(base, hub, Color("48858b"), h * 0.095, true)
	draw_line(base - Vector2(1, 0), hub, Color("edf9ef"), h * 0.06, true)
	for i in 3:
		var v := Vector2.from_angle(rotor + i * TAU / 3 + h)
		var n := v.orthogonal()
		var tip := hub + v * h * 0.63
		draw_colored_polygon(PackedVector2Array([hub, hub + (v * 0.18 + n * 0.075) * h, tip, hub + (v * 0.28 - n * 0.025) * h]), Color("fffdf0"))
		draw_line(hub + v * h * 0.55, tip, Color("f18a62"), 1.8, true)
	draw_circle(hub, h * 0.073, Color("327787"))
	draw_circle(hub, h * 0.044, Color("fff7c0"))

func _draw() -> void:
	var h := size.y
	var w := size.x
	if h <= 1 or w <= 1: return
	var hot := weather == "heat"
	var overcast := weather == "cloud"
	var top := Color("607e9e") if overcast else (Color("ff9567") if hot else Color("359ed4"))
	var horizon := Color("c1d6db") if overcast else (Color("ffe9ad") if hot else Color("c9f7e8"))
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w,0), Vector2(w,h), Vector2(0,h)]), PackedColorArray([top,top,horizon,horizon]))
	var sun := Vector2(w * 0.70, h * 0.39)
	for i in range(5, 0, -1):
		draw_circle(sun, (0.17 + 0.055 * i + 0.01 * sin(clock * 2)) * h, Color(1,0.92,0.6,0.10))
	draw_circle(sun, h * 0.177, Color("fff3aa"))
	for i in (13 if overcast else 6):
		var x := fposmod(i * w * 0.38 + clock * (24 if weather == "wind" else 6) + 45, w + 190) - 95
		var p := Vector2(x, h * (0.17 + 0.1 * (i % 4)))
		var r := h * (0.17 if overcast else 0.083) * (1 + (i % 3) * 0.27)
		var tint := Color("b5c8d6") if overcast else Color(1,1,1,0.72)
		for j in 5:
			draw_circle(p + Vector2(r * (j - 2) * 0.83, 0), r * (1.0 - absf(j - 2) * 0.23), tint)
		draw_rect(Rect2(p.x - r * 2.55, p.y, r * 5.1, r * 0.6), tint)
	for layer in 3:
		var points := PackedVector2Array([Vector2(-1, h + 2)])
		for i in 101:
			var x := w * i / 100
			var y := h * (0.57 + layer * 0.145 + 0.06 * sin(x * 0.020 + layer) + 0.055 * cos(x * 0.036 + layer * 2))
			points.append(Vector2(x, y))
		points.append(Vector2(w + 1, h + 2))
		draw_colored_polygon(points, [Color("68aaa3"),Color("429b80"),Color("205f57")][layer])
	for i in 36:
		var x := fposmod(123.7 * i, w)
		var y := h * (0.94 + 0.06 * sin(i))
		var r := h * (0.09 + 0.1 * absf(cos(i * 3.8)))
		draw_colored_polygon(PackedVector2Array([Vector2(x - 0.4*r,y), Vector2(x,y-r), Vector2(x + 0.4*r,y)]), Color("134e4a"))
	for i in 3: _turbine(Vector2(w * (0.79 + i * 0.079), h * (0.84 + 0.05 * cos(i * 3.2))), h * [0.51,0.42,0.33][i])
	for i in 4:
		var p := Vector2(w * 0.57 + i * 13, h * (0.31 + 0.08 * cos(i)) + 2 * sin(clock + i))
		var lift := -2 + sin(clock * 4 + i) * 2
		draw_polyline(PackedVector2Array([p+Vector2(-4,lift),p,p+Vector2(4,lift)]), Color("285567"), 1.4, true)
	# Fade behind the live controls while preserving the landscape on the right.
	var ink := Color("092f37", 0.96)
	var fade := Color(ink, 0.0)
	draw_rect(Rect2(0,0,w * 0.35,h), ink)
	draw_polygon(PackedVector2Array([Vector2(w*0.35,0), Vector2(w*0.61,0), Vector2(w*0.61,h), Vector2(w*0.35,h)]), PackedColorArray([ink,fade,fade,ink]))
