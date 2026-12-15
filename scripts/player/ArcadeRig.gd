extends RefCounted

## A layer over the sampled GLB pose. All targets are in world space. Save only
## the changed local bones so a stopped/paused clip never accumulates offsets.
var skin: Skeleton3D
var model: Node3D
var saved := {}
var arms := []
var legs := []
var torso: int
var head: int
var parcel: Node3D
var support: Node3D
var clearance := 0.0
var grip := 0.0
var bend := 0.0
var reach := Vector3.INF
var reach_weight := 0.0
var reach_arm := -1
var controls: Node3D
var pressure := Vector2.ZERO
var facing := INF
var mood := 0.0
var lean := 0.0
var tilt := 0.0
var half_width := 0.0
var span := 0.0
var last_yaw := 0.0
var bank := 0.0
var wrist_error := 0.0

func _init(body: Node3D) -> void:
	model = body
	skin = model.find_children("*", "Skeleton3D", true, false)[0]
	torso = skin.find_bone("Body")
	head = skin.find_bone("Head")
	last_yaw = model.rotation.y
	for side in ["L", "R"]:
		var shoulder := skin.find_bone("UpperArm" + side)
		if shoulder < 0:
			arms.append([skin.find_bone("Arm" + side)])
			continue
		var elbow := skin.find_bone("Forearm" + side)
		var wrist := skin.find_bone("Hand" + side)
		arms.append([shoulder, elbow, wrist])
		legs.append([skin.find_bone("Thigh" + side), skin.find_bone("Shin" + side), skin.find_bone("Foot" + side)])
		span = _point(shoulder).distance_to(_point(elbow)) + _point(elbow).distance_to(_point(wrist))
	var unit := model.global_basis.x.length()
	half_width = clampf(_point(arms[0][0]).distance_to(_point(arms[1][0])) * 0.5, 0.093 * unit, 0.14 * unit)
	if span < 0.001: span = unit * 0.2

func _point(i: int) -> Vector3:
	return skin.to_global(skin.get_bone_global_pose(i).origin)

func restore() -> void:
	for i in saved:
		skin.set_bone_pose(i, saved[i])
	saved.clear()

func _write_pose(i: int, pose: Transform3D) -> void:
	if not saved.has(i): saved[i] = skin.get_bone_pose(i)
	skin.set_bone_global_pose(i, pose)

func _turn(i: int, rotation: Basis) -> void:
	var pose := skin.get_bone_global_pose(i)
	pose.basis = rotation * pose.basis
	_write_pose(i, pose)

func _aim(i: int, child: int, target: Vector3) -> void:
	var origin := skin.get_bone_global_pose(i).origin
	var old := skin.get_bone_global_pose(child).origin - origin
	var dest := target - origin
	if minf(old.length_squared(), dest.length_squared()) > 0.00000001:
		_turn(i, Basis(Quaternion(old.normalized(), dest.normalized())))

func _solve(chain: Array, target: Vector3, pole: Vector3, weight := 1.0) -> void:
	var end := skin.to_local(_point(chain.back()).lerp(target, weight))
	if chain.size() == 1:
		# Water spirit has two independent flexible flippers.
		var fin := skin.get_bone_global_pose(chain[0])
		fin.origin = end
		_write_pose(chain[0], fin)
		return
	var base := skin.get_bone_global_pose(chain[0]).origin
	var mid := skin.get_bone_global_pose(chain[1]).origin
	var tip := skin.get_bone_global_pose(chain[2]).origin
	var a := base.distance_to(mid)
	var b := mid.distance_to(tip)
	var axis := (end - base).normalized()
	var d := clampf(end.distance_to(base), absf(a - b) + 0.00001, a + b - 0.00001)
	var along := (a * a - b * b + d * d) / (2.0 * d)
	var outward := (skin.global_basis.inverse() * pole).slide(axis).normalized()
	var joint := base + axis * along + outward * sqrt(maxf(0, a * a - along * along))
	_aim(chain[0], chain[1], joint)
	_aim(chain[1], chain[2], end)

func perform(delta: float) -> void:
	var unit := model.global_basis.x.length()
	var axes := model.global_basis.orthonormalized()
	var turn := angle_difference(last_yaw, model.rotation.y)
	last_yaw = model.rotation.y
	bank = lerpf(bank, clampf(turn / maxf(delta, 0.001), -12, 12) * 0.011, 1.0 - exp(-17 * delta))
	var nod := sin(mood * PI)
	mood = move_toward(mood, 0.0, 2.4 * delta)
	var soles := []
	for leg in legs: soles.append(_point(leg[2]))
	if torso >= 0:
		var body := skin.get_bone_global_pose(torso)
		body.origin -= skin.global_basis.inverse() * Vector3.UP * (unit * bend * 0.065)
		_write_pose(torso, body)
		_turn(torso, Basis.from_euler(Vector3(lean + bend * 0.46 - grip * 0.08 - nod * 0.10, bank * 0.45, -bank + tilt)))
		if head >= 0:
			_turn(head, Basis.from_euler(Vector3(-bend * 0.24 - nod * 0.16, bank * 0.65, bank * 0.45)))
		for i in legs.size():
			var leg: Array = legs[i]
			var foot := skin.get_bone_global_pose(leg[2])
			var sole: Vector3 = soles[i]
			if bend > 0.001:
				_solve(leg, sole, axes.z)
				foot.origin = skin.to_local(_point(leg[2]))
				_write_pose(leg[2], foot)
	if is_instance_valid(parcel) and grip > 0.0:
		var center := (_point(arms[0][0]) + _point(arms[1][0])) * 0.5
		var drop := lerpf(0.33, 0.70, bend)
		center += (axes.z * sqrt(0.93 - drop * drop) - Vector3.UP * drop) * span
		if grip < 1.0:
			center = parcel.global_position.lerp(center, smoothstep(0.8,1.0,grip))
		parcel.global_transform = Transform3D(axes, center)
		if is_instance_valid(support) and support.visible:
			support.global_position.y = minf(support.global_position.y, center.y - clearance)
		wrist_error = 0.0
		for i in 2:
			var side := axes.x * (-1.0 if i == 0 else 1.0)
			var handle := center + side * half_width
			_solve(arms[i], handle, side * 0.58 + Vector3.DOWN, grip)
			wrist_error = maxf(wrist_error, handle.distance_to(_point(arms[i].back())))
	elif is_instance_valid(controls):
		wrist_error = 0.0
		for i in 2:
			var key := controls.get_child(6 if i == 0 else 2) as Node3D
			var target := key.to_global(Vector3(0,0.026,0))
			_solve(arms[i],target,Vector3.DOWN+axes.x*(-0.4 if i==0 else 0.4),pressure[i])
			if pressure[i] > 0.98:
				wrist_error = maxf(wrist_error,target.distance_to(_point(arms[i].back())))
	elif reach.is_finite() and reach_weight > 0:
		var i := 0 if (reach - model.global_position).dot(axes.x) < 0.0 else 1
		if reach_arm >= 0: i = reach_arm
		_solve(arms[i], reach, Vector3.DOWN + axes.x * (-0.4 if i == 0 else 0.4), reach_weight)
		wrist_error = reach.distance_to(_point(arms[i].back()))
