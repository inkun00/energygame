extends Control
## Static far field in the existing world canvas. No second camera or depth
## writes. The simulation's sun, wind, clouds and day markers stay authoritative.
const PAINT := {
	"SolarPanelDash3D": ["217eda","ffeca6","83bbc1","549e96","39877a"],
	"WindTurbinePilot3D": ["256bc1","cbfcfe","78c5d1","4796af","30708c"],
	"SmartGridBalance3D": ["111c50","675586","484278","293566","13294e"],
	"StandbyPowerHunt3D": ["865477","ffde99","bb7771","694e74","453e61"],
	"HydroGateRun3D": ["2867a9","cbffff","89bbd2","4383a3","265a83"],
	"EnergySourceSort3D": ["278caa","f8fac4","9cccb7","549c89","377567"],
	"BatteryShuttle3D": ["5c74bb","ffcf9e","bd8791","815e84","584d76"],
	"SharedSchoolBus3D": ["2c8cde","fff0ba","81c2c9","5895a2","387383"],
	"HeatLeakDash3D": ["188ed0","ffe8b0","97cde1","4d97bc","336994"]
}
var scene: String
var drift := 0.0
var breeze := 0.0

func _process(delta: float) -> void:
	if breeze == 0.0: return
	var old := int(drift)
	drift = fposmod(drift + breeze * delta, 1302.0)
	if int(drift) != old: queue_redraw()

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED: queue_redraw()

func _draw() -> void:
	if size.x <= 0 or size.y <= 0: return
	draw_set_transform(Vector2.ZERO,0,size / Vector2(1200,480))
	var colors: Array = PAINT[scene]
	var city := scene in ["SmartGridBalance3D","SharedSchoolBus3D","BatteryShuttle3D","StandbyPowerHunt3D","HeatLeakDash3D"]
	var night := scene == "SmartGridBalance3D"
	var top := Color(colors[0])
	var horizon := Color(colors[1])
	draw_polygon(PackedVector2Array([Vector2.ZERO,Vector2(1200,0),Vector2(1200,194),Vector2(0,194)]),PackedColorArray([top,top,horizon,horizon]))
	draw_rect(Rect2(0,193,1200,290),horizon)
	if night:
		for i in 72:
			var p := Vector2((i*569)%1196, (i*i*31+12)%142)
			draw_circle(p,1+i%3*0.36,Color(0.88,0.95,1,0.36+0.13*(i%4)))
		for radius in [68, 48, 33]:
			draw_circle(Vector2(942, 94), radius, Color("d9e6ff12"))
		draw_circle(Vector2(942,94),22,Color("ffeebb"))
		draw_circle(Vector2(950,87),20,Color("3a376b"))
	else:
		# A pale band of high cloud leaves the interactive sun and wind indicators clear.
		for i in 4:
			var start := Vector2(66 + 315 * i, 52 + (i * 37) % 60)
			draw_line(start, start + Vector2(105, 0), Color("fffae535"), 3, true)
			draw_line(start + Vector2(38, 7), start + Vector2(130, 7), Color("fffae53d"), 2, true)
		for i in 6:
			var p := Vector2(fposmod(105+i*217+drift,1302.0)-57,78+(i*53)%55)
			var w := 35.0 if i%2 else 53.0
			var cloud := Color("fffdf5cc")
			draw_line(p + Vector2(-w * 0.72, 2), p + Vector2(w * 0.75, 2), Color("b4e6f477"), 4, true)
			draw_colored_polygon(PackedVector2Array([p+Vector2(-w,0),p+Vector2(-w*0.64,-10),p+Vector2(-w*0.32,-11),p+Vector2.ZERO+Vector2(-6,-22),p+Vector2(13,-22),p+Vector2(w*0.54,-8),p+Vector2(w*0.8,-8),p+Vector2(w,0)]),cloud)
			draw_line(p+Vector2(-w,6),p+Vector2(-w*0.23,6),cloud,2)
	for depth in 3:
		var paint := Color(colors[2+depth])
		var y := 156.0+depth*36.0
		var crest := PackedVector2Array()
		for i in 27:
			var dx := (i-1)*51.0
			var h := 21.0*sin(i*0.82+depth*1.9)+12*cos(i*2.7+depth)
			if scene == "HydroGateRun3D": h *= 1.6
			crest.append(Vector2(dx,y+h))
		# A continuous x-monotone ridge with faceted sunlit slopes.
		for i in range(1,crest.size()):
			var a := crest[i-1]
			var b := crest[i]
			draw_colored_polygon(PackedVector2Array([a,b,Vector2(b.x,481),Vector2(a.x,481)]),paint)
			if a.y < b.y:
				draw_colored_polygon(PackedVector2Array([a,b,b+Vector2(21,54)]),paint.lightened(0.085))
		if depth == 0 and not night:
			# Faceted snowcaps in the distance, behind the city or the forest.
			for i in range(1, crest.size() - 1):
				var peak := crest[i]
				if peak.y + 6 > minf(crest[i-1].y, crest[i+1].y): continue
				var left := peak.lerp(crest[i-1], 0.46)
				var right := peak.lerp(crest[i+1], 0.46)
				draw_colored_polygon(PackedVector2Array([left, peak, right]), Color("fffde99b"))
		if city and depth > 0:
			for i in 38:
				var x := i*33.0
				var roof := y-((i*113+depth*23)%63)+6
				var block := paint.darkened(0.1)
				draw_rect(Rect2(x,roof,30,94),block)
				draw_rect(Rect2(x+21,roof,9,94),paint.darkened(0.2))
				if i % 4 == 1:
					draw_rect(Rect2(x+4, roof-6, 15, 6), block)
				draw_rect(Rect2(x, roof, 30, 2), paint.lightened(0.29))
				for j in 3:
					draw_rect(Rect2(x+5,roof+7+j*11,11,3),Color("ffd381") if night and (i+j)%4==0 else paint.lightened(0.22))
		if depth == 2:
			# A short row of park trees breaks up urban rooflines. In the mountain
			# games use taller conifers with two shaded faces instead.
			var count := 30 if city else 54
			for i in count:
				var x := i * 1200.0 / count
				var h := float(18 + (i * 71) % 44) * (0.57 if city else 1.0)
				var base := Vector2(x, 244 + sin(i * 0.54) * 8)
				var crown := base - Vector2(0, h)
				var green := paint.darkened(0.16) if night else paint.lerp(Color("1b674e"), 0.32)
				if city:
					draw_circle(crown, 14, green)
					draw_rect(Rect2(crown - Vector2(3, 0), Vector2(6, h + 8)), green)
				else:
					var side := Vector2(h * 0.33, 0)
					draw_colored_polygon(PackedVector2Array([crown, base + side, base - side]), green)
					draw_colored_polygon(PackedVector2Array([crown, base + side, base]), green.darkened(0.13))
