extends Control
## Draw a few short-lived marks over their actual 3D locations. No additional
## camera, render target, particles, physics bodies or per-effect nodes.
const MARK_LIMIT := 12
static var preference := -1

static func motion_limited() -> bool:
	if preference >= 0: return preference == 1
	return OS.has_feature("web") and bool(JavaScriptBridge.eval("window.matchMedia('(prefers-reduced-motion: reduce)').matches",true))

var world: Node3D
var view: SubViewport
var painter: Callable
var marks: Array[Dictionary] = []
var reduced := false
var last_trail := Vector3.INF
var draw_fit := Vector2.ONE

func attach(game: SubViewportContainer, scene_world: Node3D, draw_mark: Callable) -> void:
	name = "WorldMotion"
	world = scene_world
	view = world.get_viewport()
	painter = draw_mark
	# The arcade already owns this layer before it enters the tree.
	game.move_child(self, -1)
	# A small contrast ramp under the instrument labels, below every hit cue.
	var shade := TextureRect.new()
	shade.name = "ReadoutShade"
	shade.mouse_filter = MOUSE_FILTER_IGNORE
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var ramp := GradientTexture2D.new()
	ramp.width = 4
	ramp.height = 96
	ramp.fill_to = Vector2.DOWN
	ramp.gradient = Gradient.new()
	ramp.gradient.colors = PackedColorArray([Color("03102cc9"),Color("03102c00")])
	shade.texture = ramp
	shade.show_behind_parent = true
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	shade.offset_bottom = 94
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	reduced = motion_limited()

func clear() -> void:
	marks.clear()
	last_trail = Vector3.INF
	queue_redraw()

func mark(kind: StringName, from: Vector3, to: Vector3, seconds: float, amount: float = 1.0) -> void:
	if marks.size() == MARK_LIMIT: marks.pop_front()
	marks.append({"kind": kind, "a": from, "b": to, "age": 0.0, "life": seconds, "amount": amount})
	queue_redraw()

func trail(kind: StringName, point: Vector3, distance: float, life: float, amount: float = 1.0) -> void:
	if reduced: return
	if last_trail.is_finite():
		var travelled := point.distance_to(last_trail)
		if travelled < distance: return
		if travelled < distance * 4.0:
			mark(kind, last_trail, point, life, amount)
	last_trail = point

func advance(delta: float) -> void:
	if marks.is_empty(): return
	for i in range(marks.size() - 1, -1, -1):
		marks[i].age += delta
		if marks[i].age >= marks[i].life: marks.remove_at(i)
	queue_redraw()

func _draw() -> void:
	if marks.is_empty() or not is_instance_valid(view): return
	var camera := view.get_camera_3d()
	if camera == null or view.size.x < 1 or view.size.y < 1: return
	var ui_scale := clampf(minf(size.x / 700.0, size.y / 265.0), 0.65, 1.6)
	draw_fit = size / Vector2(view.size) / ui_scale
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * ui_scale)
	for entry in marks:
		var a := world.to_global(entry.a)
		var b := world.to_global(entry.b)
		if camera.is_position_behind(a) or camera.is_position_behind(b): continue
		var time := clampf(float(entry.age) / float(entry.life), 0.0, 1.0)
		var alpha := 1.0 - smoothstep(0.67, 1.0, time)
		painter.call(self, entry.kind, camera.unproject_position(a) * draw_fit, camera.unproject_position(b) * draw_fit, 0.45 if reduced else time, alpha, entry.amount)

func stroke(points: PackedVector2Array, hue: Color, width: float = 2.5) -> void:
	draw_polyline(points, Color(0.055, 0.11, 0.13, hue.a * 0.72), width + 2.1, true)
	draw_polyline(points, hue, width, true)

func badge(point: Vector2, hue: Color, radius: float) -> void:
	draw_circle(point, radius + 1.8, Color(0.055, 0.11, 0.13, hue.a * 0.75), true, -1, true)
	draw_circle(point, radius, hue, true, -1, true)

## A new judgement replaces a previous one on a single instrument.
func play_cue(kind: StringName, seconds: float) -> void:
	marks.clear()
	mark(kind, Vector3.ZERO, Vector3.ZERO, seconds)

## Additional 3D anchors, in the same scaled canvas coordinates as a and b.
func project(world_point: Vector3) -> Vector2:
	return view.get_camera_3d().unproject_position(world_point) * draw_fit

func arc(center: Vector2, radius: float, start: float, finish: float, hue: Color, width: float) -> void:
	draw_arc(center, radius, start, finish, 20, Color(0.055, 0.11, 0.13, hue.a * 0.72), width + 2.1, true)
	draw_arc(center, radius, start, finish, 20, hue, width, true)

func spark(center: Vector2, radius: float, hue: Color) -> void:
	draw_colored_polygon(PackedVector2Array([
		center + Vector2.UP * radius, center + Vector2.RIGHT * radius * 0.55,
		center + Vector2.DOWN * radius, center + Vector2.LEFT * radius * 0.55
	]), hue)


## Measured in projected units, identical at 30/60 Hz. Each event is drawn
## by its existing contact layer, bounded by MARK_LIMIT and its lifetime.
func plume(anchor: Vector2, t: float, color: Color, shape: StringName) -> void:
	if reduced or t <= 0 or t >= 1: return
	var fade := sin(PI * pow(t,0.72)) * color.a
	var ripple := 8.0 + 36.0 * (1.0 - pow(1.0-t,3))
	draw_circle(anchor, ripple, Color(color,fade*0.11),true,-1,true)
	for i in 3:
		var angle := TAU*i/3.0 + t*0.8
		draw_arc(anchor,ripple,angle,angle+1.48,18,Color(color,fade*0.67),2.2*(1.0-t)+0.4,true)
	for i in 10:
		var phase := clampf(t*1.24-0.058*(i%5),0,1)
		if phase <= 0 or phase >= 1: continue
		var direction := Vector2.from_angle(i*2.4)
		var distance := 11.0+(22.0+6*(i%4))*(1.0-pow(1.0-phase,2))
		var p := anchor + direction*distance
		var radius := (2.0 + i%3) * sin(phase*PI)
		if radius < 0.45: continue
		var paint := Color(color.lightened((i%3)*0.22),fade)
		if shape == &"spray" or shape == &"confetti":
			p.y = anchor.y - (60.0+13*(i%3))*phase+80*phase*phase
		match shape:
			&"spray":
				draw_circle(p,radius,paint,true,-1,true)
				draw_line(p,p+Vector2(-direction.x,0.4-phase)*7,paint,1.7,true)
			&"confetti":
				var axis := Vector2.from_angle(i+phase*7.0)*radius
				draw_line(p-axis,p+axis,paint,2.8,true)
			&"electric":
				var n := direction.orthogonal()
				draw_polyline(PackedVector2Array([p-direction*radius*2,p+n*radius,p-n*radius,p+direction*radius*2]),paint,1.8,true)
			&"breeze":
				draw_arc(anchor,distance,i*2.4+t,i*2.4+t+0.44,10,paint,1.7,true)
			_:
				spark(p,radius*1.45,paint)
