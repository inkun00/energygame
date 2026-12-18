extends RefCounted

## Cutaway view of a primed penstock feeding a cross-flow runner. The water
## already in the pipe accelerates as the blade gate opens. Only the short
## free jet travels through air. Lengths/timing are compressed for the game.
const WATER = preload("res://assets/shaders/hydraulic_water.gdshader")
const GRAVITY := 9.81
const COUNT := 52
const CENTER := Vector3(4.8,1.05,1.12)
var pipes: Array[MeshInstance3D] = []
var jets: Array[MeshInstance3D] = []
var pool: MeshInstance3D
var river: MeshInstance3D
var crossflow: MeshInstance3D
var fall: MeshInstance3D
var mist: Array[MeshInstance3D] = []
var wakes: Array[MeshInstance3D] = []
var paths := []
var hits: Array[Vector3] = []
var clock := 0.0
var phase := 0.0
var jet_phase := 0.0
var tail_phase := 0.0
var foam := 0.0
var front := 0.0
var rear := 0.0
var flying := 0.0
var active := -1
var energy := 0.0
var discharge := 0.0
var drop_index := 0
var drops_due := 0.0
var tail_age := 0.0
var rotor_local: Transform3D

func _sheet(world: Node3D, region: int, a: Vector3, b: Vector3, width: float) -> MeshInstance3D:
	var body := MeshInstance3D.new()
	var mesh := QuadMesh.new()
	mesh.size = Vector2(a.distance_to(b),width)
	mesh.subdivide_width = 96 if region == 0 else 36
	mesh.subdivide_depth = 3
	body.mesh = mesh
	body.name = ["WaterSurface","PressureFlow","NozzleJet","Tailrace","RunnerDischarge"][region]
	body.position = a.lerp(b,0.5)
	var tangent := a.direction_to(b)
	var normal := tangent.cross(Vector3.UP).normalized()
	body.basis = Basis(tangent,normal.cross(tangent),normal)
	var material := ShaderMaterial.new()
	material.shader = WATER
	material.set_shader_parameter("region",region)
	body.material_override = material
	body.extra_cull_margin = 0.5
	world.add_child(body)
	return body

func build(world: Node3D, gates: Array, shaft: Node3D) -> void:
	rotor_local = shaft.transform
	pool = _sheet(world,0,Vector3(-11,0,0.985),Vector3(-1.6,0,0.985),1.0)
	river = _sheet(world,3,Vector3(2.20,0.035,1.94),Vector3(12.2,0.035,1.94),0.44)
	for i in 3:
		var angle := 0.31 + 0.17*i
		var hit := rotor_local * Vector3(-0.73*cos(angle),0.73*sin(angle),0.075)
		hits.append(hit)
		var nozzle := Vector3(3.16,hit.y+0.119+0.21*i,0.56)
		var source := Vector3(-0.85,gates[i],0.62)
		var width := 0.238+i*0.058
		var pipe := _sheet(world,1,source,nozzle,width)
		pipes.append(pipe)
		var guide := MiniGameVisualStyle.block(world,pipe.position-Vector3.BACK*0.245,Vector3(source.distance_to(nozzle),width+0.09,0.24),Color("2d576a"))
		guide.basis = pipe.basis
		for u in [0.02,0.32,0.65,0.977]:
			var ring := MiniGameVisualStyle.block(world,source.lerp(nozzle,u),Vector3(0.058,width+0.088,0.14),Color("83a6ad"))
			ring.basis = pipe.basis
		var jet := _sheet(world,2,nozzle,hit,width*1.58)
		jets.append(jet)
		jet.hide()
	var exit := rotor_local*Vector3(0.69,-0.074,0.035)
	crossflow = _sheet(world,2,hits[1],exit,0.29)
	fall = _sheet(world,4,exit,Vector3(5.45,0.20,1.89),0.55)
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 8
	sphere.rings = 4
	var colors := [MiniGameVisualStyle.material(Color("dbfffc"),true),MiniGameVisualStyle.material(Color("83ebff"),true)]
	for i in COUNT:
		var bead := MeshInstance3D.new()
		bead.mesh = sphere
		bead.material_override = colors[i%2]
		world.add_child(bead)
		mist.append(bead)
		paths.append({})
		var ripple := MeshInstance3D.new()
		var arc := TorusMesh.new()
		arc.inner_radius = 0.89
		arc.outer_radius = 1.0
		arc.rings = 14
		arc.ring_segments = 4
		ripple.mesh = arc
		ripple.material_override = colors[1]
		world.add_child(ripple)
		wakes.append(ripple)
	reset()

func reset() -> void:
	clock = 0.0
	phase = 0.0
	jet_phase = 0.0
	tail_phase = 0.0
	front = 0.0
	rear = 0.0
	active = -1
	flying = 0.0
	foam = 0.0
	tail_age = 0.0
	energy = 0.0
	discharge = 0.0
	drop_index = 0
	drops_due = 0.0
	for i in COUNT:
		mist[i].hide()
		wakes[i].hide()
		paths[i] = {}
	for jet in jets: jet.hide()
	crossflow.hide()
	fall.hide()

func _paint(body: MeshInstance3D, amount: float, shift: float, reduced: bool) -> ShaderMaterial:
	var mat := body.material_override as ShaderMaterial
	mat.set_shader_parameter("clock_s",0.0 if reduced else clock)
	mat.set_shader_parameter("phase",0.0 if reduced else shift)
	mat.set_shader_parameter("flux",clampf(amount,0,1))
	mat.set_shader_parameter("activity",0.0 if reduced else 1.0)
	return mat

func surface(height: float, bottom: float, intake: float, reduced: bool) -> void:
	pool.scale.y = height
	pool.position.y = bottom+height*0.5
	var mat := _paint(pool,foam,phase,reduced)
	mat.set_shader_parameter("depth",height)
	mat.set_shader_parameter("intake_y",1.0-(intake-bottom)/maxf(height,0.05))

func advance(dt: float, gate: int, openings: Array, flow: float, head: float, power: float, reduced: bool) -> void:
	clock += dt
	if active != gate and gate >= 0:
		active = gate
		front = 0.0
		rear = 0.0
		flying = 0.0
		tail_age = 0.0
	var speed := sqrt(2.0 * GRAVITY * head)
	var drive := clampf(speed / 29.0,0.18,1.2)
	var aperture := float(openings[active]) if active>=0 else 0.0
	var live := gate >= 0 and flow > 0
	phase += dt * (1.0+drive*2.5) * aperture
	jet_phase += dt * (2.0+drive*3.5)
	for i in pipes.size():
		var mat := _paint(pipes[i],flow/44.0,phase,reduced)
		mat.set_shader_parameter("opening",openings[i] if flow > 0 else 0.0)
		if i != active: jets[i].hide()
	if live:
		front = minf(1.0,front+dt*(6.0+6.0*drive))
		rear = 0.0
		flying = maxf(flow*aperture,flying*(1.0-3.0*dt))
	else:
		flying = minf(flying,flow * (0.24+aperture))
		if aperture < 0.24: rear = minf(1.0,rear+dt*12.0)
	if active >= 0:
		var jet := jets[active]
		jet.visible = front > rear and flying>0.001
		if jet.visible:
			var mat := _paint(jet,flying/44.0,jet_phase,reduced)
			mat.set_shader_parameter("reach",front)
			mat.set_shader_parameter("drain",rear)
	# Impact occurs on the upper upstream rim, not at the hub.
	var impact := front >= 1.0 and rear < 1.0 and flying > 0.001
	discharge = flying if impact else 0.0
	energy = power * discharge / maxf(flow,0.01)
	var strength := clampf(discharge/43.0,0,1)
	if impact:
		tail_age += dt
	else:
		tail_age = 0.0
	crossflow.visible = impact
	fall.visible = impact or foam > 0.15
	if impact:
		var inner := _paint(crossflow,strength,jet_phase,reduced)
		inner.set_shader_parameter("reach",minf(tail_age*17.0,1.0))
	foam = lerpf(foam,strength,1.0-exp(-dt*(12.0 if impact else 5.4)))
	if fall.visible:
		var lip := _paint(fall,foam,jet_phase,reduced)
		lip.set_shader_parameter("reach",clampf((tail_age-0.045)*9.0,0.0,1.0) if impact else 1.0)
		lip.set_shader_parameter("drain",0.0 if impact else 1.0-foam)
	tail_phase += dt*(0.16 + foam*1.24)
	_paint(river,foam,tail_phase,reduced)
	if impact and not reduced:
		drops_due += dt*(38+strength*75)
		while drops_due >= 1:
			drops_due -= 1
			_emit(hits[active],strength,drive)
	for i in COUNT:
		if not paths[i].is_empty(): _move(i,dt,reduced)

func _emit(at: Vector3, force: float, drive: float) -> void:
	var i := drop_index%COUNT
	drop_index += 1
	var random := fposmod(drop_index*0.61803399,1.0)
	var fine := fposmod(drop_index*0.41421356,1.0)
	var downstream := i%3 == 0 and tail_age >= 0.15
	var origin := Vector3(5.45,0.25,1.92) if downstream else at + Vector3(0,0,0.19)
	var velocity := Vector3(lerpf(-1.74,1.5,random),0.52+fine*2.36,0.88+random*1.24)*drive
	if downstream: velocity = Vector3(0.65+random,1.28*fine+0.48,0.2+fine*0.5)
	var duration := (velocity.y+sqrt(velocity.y*velocity.y+2.0*GRAVITY*(origin.y-0.22)))/GRAVITY
	paths[i] = {"start":origin,"v":velocity,"time":0.0,"end":duration,"size":(0.018+0.029*fine)*(0.72+force*0.64)}
	wakes[i].hide()

func _move(i: int,dt: float,reduced: bool) -> void:
	var path: Dictionary = paths[i]
	path.time += dt
	var age: float = minf(path.time,path.end)
	var submerged: float = path.time - path.end
	var at: Vector3 = path.start + path.v*age + Vector3.DOWN*0.5*GRAVITY*age*age
	var bead := mist[i]
	bead.visible = not reduced and submerged < 0.0
	if bead.visible:
		bead.position = at
		var tangent: Vector3 = path.v+Vector3.DOWN*GRAVITY*age
		bead.rotation.z = atan2(tangent.y,tangent.x)
		bead.scale = Vector3(1.15+tangent.length()*0.34,1.05,1.0)*float(path.size)
	var wake := wakes[i]
	wake.visible = not reduced and submerged >= 0 and submerged < 0.27
	if wake.visible:
		wake.position = at+Vector3.RIGHT*submerged*0.54
		var r := 0.022+submerged*0.78
		wake.scale = Vector3(r,maxf(0.003,0.17*(1.0-submerged/0.27)),r)
	if submerged >= 0.27: paths[i] = {}
