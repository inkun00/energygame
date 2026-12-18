extends Control

## Lightweight title-screen atmosphere rendered directly by Godot.

var _time := 0.0
var _glow := GradientTexture2D.new()

func _ready() -> void:
	_glow.fill = GradientTexture2D.FILL_RADIAL
	_glow.fill_from = Vector2(0.5, 0.5)
	_glow.fill_to = Vector2(1.0, 0.5)
	_glow.gradient = Gradient.new()
	_glow.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	_glow.width = 128
	_glow.height = 128
	set_process(not preload("res://scripts/minigames/ArcadeMotionLayer.gd").motion_limited())

func _process(delta: float) -> void:
	_time += delta
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("063e3659"))
	if size.x < 760: return
	draw_texture_rect(_glow, Rect2(44, 34, 642, 589), false, Color("bdec7699"))
	draw_texture_rect(_glow, Rect2(253, 452, 224, 38), false, Color("0c1e0abd"))
	for i in 22:
		var phase := _time * 0.9 + i * 1.7
		var point := Vector2(18 + i * 193 % 693, 187 + i * 117 % 285)
		point += Vector2(sin(phase) * 14, cos(phase * 1.2) * 9)
		var pulse := 0.69 + sin(phase * 1.4) * 0.28
		var radius := 1.3 + 0.45 * (i % 4)
		draw_texture_rect(_glow, Rect2(point - Vector2.ONE * 15, Vector2.ONE * 30), false, Color(0.95, 1, 0.31, 0.36 * pulse))
		draw_circle(point, radius, Color(1, 1, 0.59, pulse), true, -1, true)
