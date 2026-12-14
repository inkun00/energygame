extends Control
## Small vector illustrations shared by the selector, round headers and podium.
## Drawing is retained between frames. Only the transform changes on focus.
const PALETTES := {
	"solar_align":["ffc440","154572"], "wind_rhythm":["61e7ff","105671"],
	"grid_balance":["c7afff","393377"], "standby_hunt":["ff9674","72364b"],
	"hydro_gate":["56d9ff","154d8a"], "energy_sort":["91ef93","145748"],
	"battery_relay":["49f2c3","105266"], "eco_commute":["ffcd52","764025"],
	"heat_leak":["a1ddff","314e81"]
}
const INK := Color("10253e")
const WHITE := Color("f8fcff")
const GOLD := Color("ffcf44")
const ICE := Color("9cecfc")
var id := ""
var hue := Color.WHITE
var motion: Tween
var poster := false
var active := false

static func reduced() -> bool:
	return preload("res://scripts/minigames/ArcadeMotionLayer.gd").motion_limited()

func setup(game: String, large := false) -> void:
	name = "MissionArt"
	mouse_filter = MOUSE_FILTER_IGNORE
	poster = large
	id = game
	hue = Color(PALETTES[id][0])
	queue_redraw()

func lift(value: bool) -> void:
	if active == value: return
	active = value
	if motion: motion.kill()
	if reduced():
		scale = Vector2.ONE
		rotation = 0
		return
	pivot_offset = size * 0.5
	motion = create_tween().set_parallel()
	motion.tween_property(self,"scale",Vector2.ONE * (1.08 if value else 1.0),0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	motion.tween_property(self,"rotation", -0.06 if value else 0.0,0.22).set_trans(Tween.TRANS_SINE)

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED: queue_redraw()

func box(x: float, y: float, w: float, h: float, r: int, color: Color) -> void:
	var style := StyleBoxFlat.new()
	style.set_corner_radius_all(r)
	style.bg_color = color
	draw_style_box(style,Rect2(x,y,w,h))

func disc(x: float,y: float,r: float,c: Color) -> void:
	draw_circle(Vector2(x,y),r,c,true,-1,true)

func poly(coords: Array, c: Color) -> void:
	var points := PackedVector2Array()
	for i in range(0,coords.size(),2): points.append(Vector2(coords[i],coords[i+1]))
	draw_colored_polygon(points,c)
	draw_line(points[-1],points[0],c,1,true)
	draw_polyline(points,c,1,true)

func line(x: float,y: float,a: float,b: float,c: Color,w := 3.0) -> void:
	draw_line(Vector2(x,y),Vector2(a,b),c,w,true)

func sun(x: float,y: float,r: float) -> void:
	disc(x,y,r*1.35,Color(GOLD,0.18))
	for i in 12:
		var d := Vector2.from_angle(i*TAU/12)
		draw_line(Vector2(x,y)+d*r*1.13,Vector2(x,y)+d*r*1.38,GOLD,3,true)
	disc(x,y,r,GOLD)
	disc(x-1,y-2,r*0.85,Color("fff499"))

func bolt(x: float,y: float,s: float) -> void:
	poly([x+6*s,y-21*s,x-14*s,y+3*s,x-3*s,y+3*s,x-7*s,y+22*s,x+14*s,y-4*s,x+3*s,y-4*s],GOLD)

func turbine(x: float,y: float,s: float,angle: float) -> void:
	poly([x-2*s,y,x+2*s,y,x+5*s,y+55*s,x-5*s,y+55*s],ICE)
	line(x-1,y,x-2,y+54*s,WHITE,2.0*s)
	for i in 3:
		var d := Vector2.from_angle(angle+i*TAU/3)
		var n := d.orthogonal()
		var a := Vector2(x,y)
		draw_colored_polygon(PackedVector2Array([a,a+(d*15+n*5)*s,a+d*43*s,a+(d*12-n*2)*s]),WHITE)
		draw_line(a+d*31*s,a+d*37*s,Color("ff8565"),2.4*s,true)
	disc(x,y,7*s,Color("327598"))
	disc(x,y,5*s,WHITE)

func _draw() -> void:
	if id.is_empty() or size.x < 1 or size.y < 1: return
	draw_set_transform(size*0.5,0,Vector2.ONE*minf(size.x,size.y)/128.0)
	if poster:
		disc(0,0,58,Color(hue,0.09))
		disc(0,0,49,Color(hue,0.15))
		draw_arc(Vector2.ZERO,54,-2.7,-0.7,42,Color(hue,0.64),1.4,true)
		draw_arc(Vector2.ZERO,54,0.45,1.8,42,Color(hue,0.64),1.4,true)
		for p in [Vector2(-49,-32),Vector2(43,-41),Vector2(48,26),Vector2(-40,37)]:
			var a: float = p.x
			var b: float = p.y
			poly([a,b-5,a+1,b-1,a+5,b,a+1,b+1,a,b+5,a-1,b+1,a-5,b,a-1,b-1],WHITE)
		box(-35,38,70,9,5,Color(INK,0.46))
	match id:
		"solar_align":
			sun(19,-23,22)
			box(-6,9,12,30,2,ICE)
			box(-23,35,46,6,3,WHITE)
			poly([-50,23,-32,-19,47,-11,32,32],INK)
			poly([-50,18,-32,-24,47,-16,32,27],WHITE)
			poly([-45,15,-30,-20,42,-13,30,23],Color("1753b4"))
			for i in range(1,5):
				line(-30+i*14.5,-20+i*1.45,-45+i*15,15+i*1.6,ICE,1.6)
			for i in range(1,3):
				line(-30-5*i,-20+12*i,42-4*i,-13+12*i,ICE,1.6)
			poly([-29,-19,-4,-17,-40,13],Color(WHITE,0.24))
		"wind_rhythm":
			turbine(25,1,0.68,-1.4)
			turbine(-12,-15,1.0,-1.23)
			for i in 3: line(-44+i*5,15+i*6,-24+i*5,15+i*6,ICE,2)
		"grid_balance":
			for i in 3:
				var x := -43+i*30
				var y := [-12,-37,-22][i] as int
				box(x,y,26,36-y,3,Color("7974cf"))
				box(x,y,19,36-y,3,Color("30468b"))
				box(x,y,26,4,2,WHITE)
				for j in 4:
					for k in 2: box(x+3+k*8,y+9+j*9,5,5,1,GOLD if (j+k+i)%3 else ICE)
			disc(0,11,24,INK)
			disc(0,11,21,Color("7054ce"))
			bolt(0,11,0.82)
		"standby_hunt":
			draw_arc(Vector2(17,18),23,0,PI,30,INK,11,true)
			draw_arc(Vector2(17,18),23,0,PI,30,Color("ff997b"),5,true)
			for x in [-22,8]: box(x,-44,10,32,5,WHITE)
			box(-14,7,16,21,5,INK)
			box(-37,-23,62,44,19,INK)
			box(-33,-22,54,36,15,Color("ff8459"))
			box(-38,-24,64,10,5,WHITE)
			line(-20,-5,8,-5,Color("ffd39a"),4)
			disc(36,6,17,INK)
			draw_arc(Vector2(36,6),10,-0.89,4.03,28,hue,4,true)
			line(36,-8,36,5,WHITE,4)
		"hydro_gate":
			poly([-44,-25,41,-25,47,29,-48,29],Color("657f9f"))
			box(-47,-32,91,11,3,WHITE)
			for x in [-36,-10,16]:
				box(x,-21,20,39,5,INK)
				poly([x+3,-10,x+17,-10,x+25,32,x-5,32],Color("24baf6"))
				line(x+9,-10,x+4,26,ICE,4)
			for i in 7:
				disc(-40+13*i,32,8+i%2*4,WHITE)
				disc(-40+13*i,38,8+i%2*4,ICE)
		"energy_sort":
			poly([-43,-20,2,-40,44,-21,0,2],Color("ffe196"))
			poly([-43,-20,0,2,0,45,-43,20],Color("f4a048"))
			poly([0,2,44,-21,44,19,0,45],Color("bb653b"))
			poly([-27,-27,-16,-32,27,-12,27,6,16,11,16,-6],WHITE)
			disc(-14,11,23,Color("0a745b"))
			poly([-29,18,-28,7,-21,0,1,-5,-2,13,-9,22,-21,23],Color("9df76d"))
			line(-30,26,-9,6,WHITE,3)
		"battery_relay":
			box(-15,-48,30,14,4,WHITE)
			box(-32,-40,64,84,10,WHITE)
			box(-27,-35,54,74,7,INK)
			for i in 4: box(-22,20-i*16,44,13,3,[Color("19b69e"),Color("52edae"),Color("98fb9e"),Color("31546b")][i])
			disc(11,3,25,Color("154566"))
			bolt(11,3,1.0)
		"eco_commute":
			box(-49,-25,98,54,10,Color("d17726"))
			box(-49,-31,98,53,10,GOLD)
			box(-46,-33,90,6,3,Color("fff7ac"))
			for i in 4:
				box(-44+i*23,-21,19,25,4,INK)
				poly([-41+i*23,-18,-29+i*23,-18,-41+i*23,-5],Color("44799b"))
			line(-48,11,48,11,Color("e77930"),4)
			for x in [-29,28]:
				disc(x,27,13,INK)
				disc(x,27,6,WHITE)
			box(38,13,10,6,3,WHITE)
			box(-18,-38,36,9,4,Color("ff925a"))
		"heat_leak":
			sun(24,-20,21)
			box(-39,-38,70,78,4,WHITE)
			box(-33,-32,58,65,1,Color("4ab5e6"))
			for x in [-30,0]: poly([x,-30,x+19,-30,x,0],Color(WHITE,0.45))
			line(-4,-33,-4,35,WHITE,6)
			line(-34,0,27,0,WHITE,5)
			box(-45,35,82,7,3,ICE)
			disc(24,20,22,Color("176fb4"))
			for i in 6:
				var d := Vector2.from_angle(i*PI/3+PI/6)
				var p := Vector2(24,20)
				draw_line(p,p+d*17,WHITE,3,true)
				for side in [-1,1]: draw_line(p+d*9,p+d*13+d.orthogonal()*side*5,WHITE,2,true)
