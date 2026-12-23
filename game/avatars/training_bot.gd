extends RefCounted
## Original geometry for checkouts with no local character files.
## Reuse the same pose joints so a different visual never changes hit tests.
const Roster = preload("res://play/roster.gd")
const INK = Color("14213b")
const WHITE = Color("fff8e7")
const JOINT = Color("334567")

static func _part(parent: Node3D, shape: Mesh, at: Vector3, color: Color, lit := true) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.43
	if not lit:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	node.mesh = shape
	node.material_override = mat
	node.position = at
	parent.add_child(node)
	return node

static func _oval(parent: Node3D, at: Vector3, size: Vector3, color: Color, lit := true) -> MeshInstance3D:
	var shape := SphereMesh.new()
	shape.radial_segments = 24
	shape.rings = 12
	var node := _part(parent, shape, at, color, lit)
	node.scale = size
	return node

static func _sleeve(parent: Node3D, y: float, height: float, radius: float, color: Color, taper := 1.0) -> void:
	var shape := CylinderMesh.new()
	shape.radial_segments = 20
	shape.height = height
	shape.top_radius = radius * taper
	shape.bottom_radius = radius
	_part(parent, shape, Vector3.UP * y, color)

static func build(joints: Dictionary, id: int) -> void:
	var accent: Color = Roster.TINT[id].darkened(0.07)
	var head: Node3D = joints.Head
	_oval(head, Vector3(0,0.145,0), Vector3(0.51,0.414,0.422), accent)
	_oval(head, Vector3(0,0.136,-0.108), Vector3(0.476,0.318,0.274), INK, false)
	_oval(head, Vector3(0,0.092,-0.242), Vector3(0.047,0.012,0.013), WHITE, false)
	_sleeve(head,0.39,0.12,0.016,INK)
	_oval(head, Vector3.UP*0.46, Vector3.ONE*0.092, accent)
	_sleeve(joints.Hips,0.021,0.165,0.151,INK)
	_sleeve(joints.Hips,0.032,0.038,0.155,accent)
	_sleeve(joints.Chest,0.21,0.49,0.117,JOINT)
	_oval(joints.Chest, Vector3.UP*0.25, Vector3(0.42,0.393,0.342), WHITE)
	_oval(joints.Chest, Vector3(0,0.25,-0.151), Vector3(0.207,0.207,0.062), INK, false)
	var badge := Label3D.new()
	badge.text = "%02d" % (id+1)
	badge.font_size = 64
	badge.pixel_size = 0.0016
	badge.modulate = accent
	badge.outline_size = 0
	badge.rotation.y = PI
	badge.position = Vector3(0,0.25,-0.184)
	joints.Chest.add_child(badge)
	for side in ["L","R"]:
		var s := 1.0 if side == "L" else -1.0
		_oval(joints.Eyes, Vector3(s*0.083,0.015,-0.237), Vector3(0.043,0.092,0.023), accent, false)
		_oval(head, Vector3(s*0.238,0.138,0), Vector3(0.079,0.192,0.19), INK)
		_oval(head, Vector3(s*0.264,0.138,0), Vector3(0.057,0.125,0.123), WHITE)
		_oval(joints["Arm"+side], Vector3.ZERO, Vector3.ONE*0.199, accent)
		for key in ["Arm","Fore","Leg","Shin"]:
			var length: float = {"Arm":0.292,"Fore":0.246,"Leg":0.425,"Shin":0.381}[key]
			var radius := 0.059 if key in ["Arm","Fore"] else 0.075
			var part: Node3D = joints[key+side]
			_sleeve(part,-length/2,length,radius,JOINT)
			_oval(part,Vector3.ZERO,Vector3.ONE*radius*2.34,INK)
			_sleeve(part,-length*0.52,length*0.62,radius*1.17,WHITE,0.88)
		_sleeve(joints["Fore"+side],-0.143,0.061,0.092,INK)
		_oval(joints["Fist"+side],Vector3(0,-0.028,0),Vector3(0.247,0.29,0.255),accent)
		_oval(joints["Fist"+side],Vector3(-s*0.064,-0.011,-0.084),Vector3(0.133,0.157,0.113),accent)
		_oval(joints["Shoe"+side],Vector3(0,0.005,-0.05),Vector3(0.208,0.189,0.345),accent)
		_oval(joints["Shoe"+side],Vector3(0,-0.06,-0.05),Vector3(0.218,0.093,0.354),INK)
