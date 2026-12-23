extends Node3D
## Local -Z faces forward. The controller owns translation, facing and hit tests.
## This rig owns cosmetic joint motion only. Time arguments are seconds.
const Retarget = preload("res://avatars/retarget.gd")
const TrainingBot = preload("res://avatars/training_bot.gd")
var skin: Retarget
const SIDES = ["L", "R"]
var body: Node3D
var joints: Dictionary = {}
var spin: Dictionary = {}
var _index := 0
var _clock := 0.0
var _gait := 0.0
var _grade := 0.0
var _last := ""
var _elapsed := 0.0
var _side := 1.0
var _fall_sign := 1.0
var _particles := {}
var _root_prev := Vector3.ZERO
var _motion := Vector3.ZERO

static func skin_path(id: int) -> String:
	return Retarget.skin_path(id)

# A mesh-free animation skeleton in metres. Only the selected skin is rendered.
func _pivot(label: String, parent: Node3D, offset: Vector3) -> Node3D:
	var joint := Node3D.new()
	joint.name = label
	parent.add_child(joint)
	joint.position = offset
	joints[label] = joint
	spin[label] = Vector3.ZERO
	return joint

func _controls():
	body = Node3D.new()
	add_child(body)
	var hips = _pivot("Hips",body,Vector3(0,0.91,0))
	var torso = _pivot("Chest",hips,Vector3(0,0.099,0))
	var head = _pivot("Head",torso,Vector3(0,0.467,0))
	_pivot("Eyes",head,Vector3(0,0.135,0))
	for side in SIDES:
		var sign_x = 1.0 if side=="L" else -1.0
		var arm = _pivot("Arm"+side,torso,Vector3(sign_x*0.217,0.344,0))
		var fore = _pivot("Fore"+side,arm,Vector3(0,-0.292,0))
		_pivot("Fist"+side,fore,Vector3(0,-0.246,0))
		var leg = _pivot("Leg"+side,hips,Vector3(sign_x*0.101,-0.007,0))
		var shin = _pivot("Shin"+side,leg,Vector3(0,-0.425,-0.013))
		_pivot("Shoe"+side,shin,Vector3(0,-0.381,0.025))
		_pivot("Tail"+side,head,Vector3(sign_x*0.112,0.214,0.1))

func setup(id: int) -> void:
	_index = clampi(id, 0, 9)
	_clock = id * 0.87
	if body:
		body.free()
	if skin:
		skin.free()
		skin = null
	joints.clear()
	spin.clear()
	_particles.clear()
	_root_prev = global_position
	_motion = Vector3.ZERO
	_grade = 0.0
	_gait = 0.0
	_controls()
	if ResourceLoader.exists(skin_path(_index)):
		skin = Retarget.new()
		add_child(skin)
		if skin.setup(_index):
			body.visible = false
		else:
			skin.free()
			skin = null
	if not skin:
		TrainingBot.build(joints, _index)
	_last = ""
	pose("idle",0.0,0.0,0.0)

func visual_ready(require_skin: bool) -> bool:
	if require_skin:
		return skin != null and not skin.materials.is_empty() and not body.visible
	return skin == null and body.visible and not body.find_children("*", "MeshInstance3D", true, false).is_empty()

func _turn(key: String, target: Vector3, w: float, spring: float, dt: float) -> void:
	var joint: Node3D = joints[key]
	# Track rotations in degrees directly to preserve multiple turns in flight.
	var previous: Vector3 = joint.get_meta(&"angles", Vector3.ZERO)
	var angle: Vector3
	if spring > 0.0:
		var velocity: Vector3 = spin[key]
		velocity += (target - previous) * spring * spring * dt
		velocity *= exp(-spring * 1.1 * dt)
		angle = previous + velocity * dt
		spin[key] = velocity
	else:
		angle = previous.lerp(target,w)
		spin[key] = Vector3.ZERO
	joint.set_meta(&"angles",angle)
	joint.rotation_degrees = angle

# Two-link position-based dynamics. A loose limb retains velocity and follows
# the controller's acceleration, constrained by bone lengths and a support plane.
# Using avatar-local coordinates isolates all four chains from network/game logic.
func _offset(key: String) -> Vector3:
	return to_local(joints[key].global_position)

func _link(a: Vector3, end: Vector3, rest: Vector3, floor_y: float, cone: float) -> Vector3:
	var length := rest.length()
	var wanted := (end-a).normalized()
	var reference := rest/length
	if wanted.length_squared() < 0.9:
		wanted = reference
	if reference.dot(wanted) < cos(cone):
		var axis := reference.cross(wanted).normalized()
		wanted = reference.rotated(axis,cone) if axis.length_squared() > 0.8 else reference
	# Exact contact projection on a fixed-length sphere, so a hand or a foot
	# can slide along the surface instead of stretching through it.
	var minimum := clampf((floor_y - a.y)/length, -1, 1)
	if wanted.y < minimum:
		wanted.y = 0
		wanted = wanted.normalized() if wanted.length_squared() > 0.0001 else Vector3.FORWARD
		wanted *= sqrt(maxf(0,1-minimum*minimum))
		wanted.y = minimum
	return a+wanted*length

func _chain(first: String, second: String, end: String, floor_y: float, hand: bool, inertia: Vector3, dt: float) -> void:
	var start := _offset(first)
	var middle := _offset(second)
	var tip := _offset(end)
	var state: Array = _particles.get(first, [middle,tip,middle,tip])
	var mid: Vector3 = state[0]
	var distal: Vector3 = state[1]
	# Verlet step with friction at the ground, plus a soft pull toward the
	# authored motion to keep the elbow/knee within an anatomical range.
	var ground := floor_y + (0.124 if hand else 0.145)
	var friction := 13.5 if distal.y < ground+0.008 else 4.1
	var damping := exp(-friction*dt)
	var p := mid + (mid - Vector3(state[2])).limit_length(0.18)*damping + inertia
	var q := distal + (distal - Vector3(state[3])).limit_length(0.21)*damping + inertia
	p += (middle - p) * minf(1.0, 78.0*dt*dt)
	q += (tip - q) * minf(1.0, 50.0*dt*dt)
	var upper := middle-start
	var lower := tip-middle
	for i in range(3):
		var fix := q - p
		if fix.length_squared() > 0.00001:
			p += fix.normalized() * (fix.length() - lower.length()) * 0.36
		p = _link(start,p,upper,floor_y+0.079,0.79 if hand else 0.61)
		var propagated := Basis(Quaternion(upper.normalized(),(p-start).normalized())) * lower
		q = _link(p,q,propagated,ground,0.57 if hand else 0.44)
	_particles[first] = [p,q,mid,distal]
	_aim(first,upper,p-start)
	_aim(second,_offset(end)-p,q-p)

func _aim(key: String, from: Vector3, to: Vector3) -> void:
	var node: Node3D = joints[key]
	var relative := node.get_parent_node_3d().global_basis.inverse()*global_basis
	var rotation_delta := Quaternion((relative*from).normalized(),(relative*to).normalized())
	node.quaternion = rotation_delta*node.quaternion

# Feet are expressed as (forward, height) relative to the controller. Lift the
# swinging foot clear of a riser while its partner bears the character's weight.
func _step_target(side: float, reach: float) -> Vector2:
	var forward := sin(_gait)*reach*side
	var lift := maxf(0.0,cos(_gait)*side)
	return Vector2(forward,0.14+_grade*forward+0.34*lift)

func _step_angles(target: Vector2, height: float) -> Vector2:
	# The two pivot offsets in _controls include a small forward knee bias.
	var thigh := Vector2(0.425,0.013).length()
	var calf := Vector2(0.381,0.025).length()
	var below := height-0.007-target.y
	var distance := clampf(Vector2(target.x,below).length(),0.34,thigh+calf-0.001)
	var pitch := atan2(target.x,below)
	var flex := acos(clampf((thigh*thigh+distance*distance-calf*calf)/(2.0*thigh*distance),-1,1))
	var knee := acos(clampf((distance*distance-thigh*thigh-calf*calf)/(2.0*thigh*calf),-1,1))
	var bias := atan2(0.013,0.425)
	return Vector2(rad_to_deg(pitch+flex-bias),rad_to_deg(-knee+bias+atan2(0.025,0.381)))

# floor_y is the world-space surface directly beneath the actor, or -INF off-map.
func pose(action: String, t: float, speed: float, dt: float, floor_y: float = 0.0) -> void:
	if not body:
		return
	dt = clampf(dt, 0.0, 0.045)
	var enter := _last != action or t < _elapsed - 0.001
	if enter:
		if action == "punch":
			_side = -_side
		if action == "air" or action == "down" and _last != "air":
			_fall_sign = 1.0 if sin(_clock * 7.2) > 0.0 else -1.0
	var w := 1.0 - exp(-dt * 20.0)
	if _last == "" or dt == 0.0:
		w = 1.0
	elif action in ["punch","dash","kick","throw","hit","grab","held","slam","bonk","boost","bin"]:
		w = 1.0 - exp(-dt * 39.0)
	var loose := action in ["air","down","held"]
	var running := action in ["run","carry","climb","boost"] and speed > 0.05
	var climbing := action == "climb" and running
	var displacement := global_position-_root_prev
	var reach := clampf(speed*0.075,0.20,0.34)
	_clock += dt
	if climbing:
		var horizontal := Vector2(displacement.x,displacement.z).length()
		if horizontal > 0.001:
			_grade = clampf(displacement.y/horizontal,-0.5,0.5)
		_gait += speed/reach*dt
		w = maxf(w,smoothstep(0.0,0.10,t))
	elif running:
		_gait += (7.9 + speed * 1.33) * dt
	var breath := sin(_clock*3.8)
	var stride := clampf(speed * 0.145,0.28,1.0) if running else 0.0
	var step_cycle := sin(_gait)
	var h := 0.898 + 0.009*breath
	var z := 0.0
	var hip := Vector3.ZERO
	var chest := Vector3(-4.0+breath*1.5,6.0+sin(_clock*1.6)*2.5,1.0)
	var head := Vector3(2.0,-chest.y * 0.6,cos(_clock*1.6)*2.4)
	var force := 0.0
	var snap := 0.0
	if running:
		h = 0.855 + (0.005 - 0.052*cos(_gait*2.0))*stride
		hip = Vector3(0,-step_cycle*12*stride,-step_cycle*3*stride)
		chest = Vector3(-9.0-15.0*stride,step_cycle*28.0*stride,0)
		head = Vector3(-chest.x*0.81,-chest.y*0.58,0)
	if climbing:
		hip = Vector3.ZERO
		chest.x = -11.0-18.0*_grade
		chest.y *= 0.72
		head.x = -chest.x*0.62
		h = 0.875
		# Lower the pelvis until both leg targets are reachable without stretching.
		for sign_x in [-1.0,1.0]:
			var step := _step_target(sign_x,reach)
			h = minf(h,step.y+sqrt(0.798*0.798-step.x*step.x))
	match action:
		"punch":
			force = smoothstep(0.01,0.11,t) * (1.0 - smoothstep(0.145,0.31,t))
			snap = sin(clampf(t/0.32,0,1)*PI)
			h -= 0.052*snap
			z = -0.21 * force
			hip.y = _side * (24.0 * force - 8.0)
			chest = Vector3(-6-15*force, _side*(31.0*force-9), -_side*5*force)
			head.y = -(chest.y + hip.y)*0.8
		"kick":
			force = smoothstep(0,0.16,t) * (1.0-smoothstep(0.26,0.475,t))
			snap = smoothstep(0.12,0.213,t) * (1.0-smoothstep(0.255,0.4,t))
			h += 0.048*snap - 0.046*(force-snap)
			z = -0.18 * snap
			hip = Vector3(0,-23*force,5*force)
			chest = Vector3(7*force+23*snap,40*force,9*force)
			head.x = -20*force
		"jump":
			hip.x = -4
			chest.x = -11
			head.x = 12
		"dash":
			h = 0.69
			hip.x = -19
			chest = Vector3(-31,30,0)
			head = Vector3(38,-15,0)
		"grab":
			h -= 0.148
			chest = Vector3(-34,0,0)
			head.x = 23
		"carry":
			chest *= 0.3
			head.x = 11.0
		"throw":
			force = smoothstep(0.0,0.18,t)
			chest = Vector3(13-57*force, -18+32*force, 3)
			h -= 0.087*force
			head.x = 30*force
		"slam":
			# A short windup, a two-handed drive at 0.23 s, then stand up.
			force = smoothstep(0.075,0.22,t)*(1.0-smoothstep(0.265,0.48,t))
			snap = sin(clampf(t/0.15,0,1)*PI)
			h -= 0.262*force
			z = 0.032*snap-0.13*force
			chest = Vector3(12*snap-71*force,0,0)
			head = Vector3(7+26*force,0,0)
		"bonk":
			# Recoil through the shoulders, then catch balance on one foot.
			force = (1.0-smoothstep(0.06,0.31,t))
			snap = sin(clampf((t-0.095)/0.305,0,1)*PI)
			h -= 0.064*force+0.118*snap
			z = 0.105*force
			chest = Vector3(31*force-26*snap,15*force,13*force-9*snap)
			head = Vector3(15*force-10*snap,-17*force,10*snap)
		"bin":
			# Root is at floor level inside the bin. Keep the waist within the rim.
			force = sin(t*15.0)
			snap = sin(t*8.0)
			h = 0.905+0.054*absf(force)+0.13*exp(-t*7.0)*cos(t*20.0)
			hip = Vector3(0,7*snap,0)
			chest = Vector3(-7+9*snap,9*force,12*snap)
			head = Vector3(17+8*force,28*snap,-19*snap)
		"boost":
			force = smoothstep(0.015,0.14,t)*(1.0-smoothstep(0.195,0.36,t))
			chest = chest.lerp(Vector3(8,-13,9),force)
			head = Vector3(12*force,11*force,-7*force)
			if not running:
				h += 0.066*force
		"hit":
			chest = Vector3(28,-15,7)
			head.x = 15
			h = 0.814
		"air":
			h = 0.89
			hip = Vector3(55 + 86*sin(t*5.2),0,_fall_sign*42*sin(t*7.3))
			chest = Vector3(-19,-9,_fall_sign*21)
			head = Vector3(22,0,_fall_sign*13)
		"held":
			h = 0.0
			hip = Vector3(0,-7,90*_fall_sign)
			chest = Vector3(-5,6,12*_fall_sign)
			head = Vector3(8,0,14*_fall_sign)
		"down","rise":
			force = 1.0 if action == "down" else 1.0-smoothstep(0.0,0.38,t)
			snap = 0.0 if action == "down" else sin(clampf(t/0.45,0.0,1.0)*PI)
			h = lerpf(0.90,0.218,force) - snap*0.20
			if action == "down":
				h += absf(sin(t*16))*exp(-8*t)*0.14
			hip = Vector3(90*force,6*_fall_sign*force,1)
			chest = Vector3(-4*force-51*snap,0,0)
			head = Vector3(-11*force,24*force*_fall_sign,0)
		"win":
			h = 0.9 + maxf(0.0,sin(t*8.0))*0.22
			chest = Vector3(3,8,8*sin(t*8))
			head = Vector3(7,0,-7)
	var hips: Node3D = joints["Hips"]
	hips.position = hips.position.lerp(Vector3(0,h,z), 1.0 if action == "held" else w)
	_turn("Hips",hip,w,0,dt)
	_turn("Chest",chest,w,0,dt)
	_turn("Head",head,w,23 if loose else 0,dt)
	if joints.has("Eyes"):
		var blink := clampf(absf(fmod(_clock+0.3,3.65)-3.45)*10.0,0.075,1.0)
		if action in ["down","hit"] or (action=="bonk" and t<0.19) or (action=="bin" and t<0.14):
			blink = 0.075
		joints["Eyes"].scale.y = blink
	for k in SIDES:
		var s := 1.0 if k == "L" else -1.0
		var cycle := s * step_cycle
		var arm := Vector3(7+3*breath,9*s,(15+breath*2)*s)
		var fore := Vector3(25+4*breath,0,-6*s)
		var leg := Vector3(6+4*s,0,s*5)
		var shin := Vector3(-11-5*s,0,0)
		var shoe := Vector3(5+s,-8*s,-5*s)
		if running:
			arm = Vector3(-11-61*cycle*stride,0,s*13)
			fore = Vector3(45+23*stride,0,-9*s)
			leg = Vector3(12+53*cycle*stride,0,s*5)
			shin.x = -15-(1.0+s*cos(_gait))*34.0*stride
			shoe.x = clampf(-(leg.x+shin.x),-25,47)
		if climbing:
			var angles := _step_angles(_step_target(s,reach),h)
			leg = Vector3(angles.x,0,0)
			shin.x = angles.y
			shoe = Vector3(-leg.x-shin.x+_grade*8.0,-5*s,0)
			arm.x = -9-44*cycle
			fore.x = 74+8*cycle
		match action:
			"punch":
				if s == _side:
					arm = Vector3(20+86*force,-s*38*force,18*s)
					fore = Vector3(99-95*force,0,-13*s)
				else:
					arm = Vector3(22-19*force,0,12*s)
					fore = Vector3(114,0,-17*s)
				leg.x += 23*s*_side
				shin.x -= 16*snap
			"kick":
				arm = Vector3(19+27*force*s,0,s*(19+45*force))
				fore.x = 55
				if s < 0:
					leg = Vector3(10 + 104*force,20*force,0)
					shin.x = -13-92*force+101*snap
					shoe.x = -24*force
				else:
					leg.x += 12*(force-snap)-13*snap
					shin.x -= 16*(force-snap)
			"jump":
				arm = Vector3(20+51*s,0,61*s)
				fore.x = 62
				leg.x = 34-44*s
				shin.x = -67
			"dash":
				arm = Vector3(62+77*s,0,s*9)
				fore.x = 16
				leg.x = 28-52*s
				shin.x = -53
			"grab","throw":
				arm = Vector3(111 if action=="grab" else 186-76*force,0,s*12)
				fore = Vector3(9,0,-15*s)
				leg.x = 34+17*s
				shin.x = -54
			"carry":
				arm = Vector3(157,0,s*10)
				fore = Vector3(21,0,-14*s)
			"slam":
				var release := smoothstep(0.25,0.47,t)
				arm = Vector3(158+12*snap-43*force-146*release,0,s*10)
				fore = Vector3(21-9*force,0,-9*s)
				leg.x = 8+39*force+5*s
				shin.x = -13-82*force
			"bonk":
				arm = Vector3(-49*force+46*snap,0,s*(15+69*force+18*snap))
				fore = Vector3(26+45*snap,0,s*11*force)
				leg.x = 14+16*force+(24+13*s)*snap
				shin.x = -35-38*snap
			"bin":
				arm = Vector3(27+18*s*force,0,s*(117+27*s*force))
				fore = Vector3(11+16*(1+s*snap),0,s*(31+13*s*snap))
				leg = Vector3(9,0,2*s)
				shin.x = -19
			"boost":
				if s>0:
					arm = arm.lerp(Vector3(161,0,17),force)
					fore = fore.lerp(Vector3(7,0,-6),force)
				else:
					arm = arm.lerp(Vector3(-31,0,-18),force)
					fore = fore.lerp(Vector3(82,0,13),force)
			"hit":
				arm = Vector3(-42,0,54*s)
				leg.x += 14
				shin.x -= 39
			"down","rise":
				arm = Vector3(1+23*snap,0,(15+54*force+15*s)*s)
				fore = Vector3(7+46*snap,0,s*21)
				leg = Vector3(5+9*force+54*snap,0,s*(5+16*force))
				shin.x = -8-13*force-87*snap
			"held","air":
				var twitch := sin(t*11+s*2)
				var hanging := 1.0 if action == "held" else 0.0
				arm = Vector3(22+28*twitch,0,s*78-_fall_sign*65*hanging)
				fore = Vector3(52-37*twitch,0,s*21)
				leg = Vector3(25-25*twitch,0,s*22-_fall_sign*34*hanging)
				shin.x = -42+25*twitch
			"win":
				arm = Vector3(28,0,s*(139+15*sin(t*8)))
				fore = Vector3(9,0,s*10)
				if s > 0:
					shin.x = -51
		var spring := 19.0 if loose and action != "down" else 0.0
		_turn("Arm"+k,arm,w,spring,dt)
		_turn("Fore"+k,fore,w,spring,dt)
		_turn("Leg"+k,leg,w,spring,dt)
		_turn("Shin"+k,shin,w,spring,dt)
		_turn("Shoe"+k,shoe,w,0,dt)
		var trailing := 4.0 + stride*24.0 + (-chest.x)*0.36
		if action == "bonk":
			trailing += 23*snap-12*force
		if action == "bin":
			trailing += 10*s*force
		if action == "down" or action == "rise":
			trailing = -39.0*force
		_turn("Tail"+k,Vector3(-trailing+3*sin(_clock*5.2),0,s*(3+stride*11)+5*step_cycle),w,24 if action=="down" else 15,dt)
	var differential := global_basis.inverse()*(_motion-displacement)
	_motion = displacement
	_root_prev = global_position
	if loose:
		var local_floor := clampf(floor_y-global_position.y,-10.0,0.0) if is_finite(floor_y) and action!="held" else -10.0
		if action != "held":
			var skull: Node3D = joints["Head"]
			var skull_pos := to_local(skull.to_global(Vector3(0,0.184,0.016)))
			var contact := local_floor+0.194-skull_pos.y
			contact = maxf(contact,local_floor+0.118-_offset("ArmL").y)
			contact = maxf(contact,local_floor+0.118-_offset("ArmR").y)
			hips.position.y += maxf(contact,0.0)
		var inertia := differential.limit_length(0.032) + Vector3.DOWN*9.81*dt*dt
		for k in SIDES:
			_chain("Arm"+k,"Fore"+k,"Fist"+k,local_floor,true,inertia,dt)
			_chain("Leg"+k,"Shin"+k,"Shoe"+k,local_floor,false,inertia,dt)
	else:
		_particles.clear()
		# Let the standing foot settle on the floor while attacking.
		if action in ["idle","punch","kick","grab","dash","throw","hit","slam","bonk"]:
			var low := minf(_offset("ShoeL").y, _offset("ShoeR").y)
			hips.position.y += clampf(0.095 - low,-0.13,0.13)
			for k in SIDES:
				var foot: Node3D = joints["Shoe"+k]
				if _offset("Shoe"+k).y < 0.15:
					foot.global_basis = global_basis * Basis(Vector3.UP,deg_to_rad(-8 if k=="L" else 8))
	if skin:
		skin.apply_pose(joints,action,floor_y)
	_last = action
	_elapsed = t
