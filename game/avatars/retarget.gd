extends Node3D
## Skinned visuals follow the hidden control rig. Gameplay and hit volumes stay on
## the original actor so models can have different bind poses and proportions.
const SKIN = preload("res://avatars/skin.gdshader")
const HUMANOID = {
		"Hips":"Bone_Pelvis", "Chest":"Bone_Spine", "Head":"Bone_Head",
		"ArmL":"Bone_UpperArm_R","ForeL":"Bone_LowerArm_R","FistL":"Bone_Hand_R",
		"ArmR":"Bone_UpperArm_L","ForeR":"Bone_LowerArm_L","FistR":"Bone_Hand_L",
		"LegL":"Bone_UpperLeg_R","ShinL":"Bone_LowerLeg_R","ShoeL":"Bone_Foot_R",
		"LegR":"Bone_UpperLeg_L","ShinR":"Bone_LowerLeg_L","ShoeR":"Bone_Foot_L"
}
const PROFILES = {
	0: {"scene":"GPTV2","height":1.0,"belt":0.0,"fitted":true},
	1: {"scene":"ClaudeV3","height":1.0,"belt":0.0,"fitted":true},
	2: {"scene":"Grok","height":1.0,"belt":0.0,"fitted":true},
	3: {"scene":"GeminiV2","height":1.0,"belt":0.0,"fitted":true},
	4: {"scene":"DeepSeek","height":1.5992,"belt":0.07648},
	5: {"scene":"GLM","height":1.0,"belt":0.0,"fitted":true},
	6: {"scene":"Qwen","height":1.0,"belt":0.0,"fitted":true},
	7: {"scene":"Kimi","height":1.0,"belt":0.0,"fitted":true},
	8: {"scene":"MiniMax","height":1.0,"belt":0.0,"fitted":true},
	9: {"scene":"Doubao","height":1.0,"belt":0.0,"fitted":true}
}
const TO = {"ArmL":"ForeL","ArmR":"ForeR","ForeL":"FistL","ForeR":"FistR",
	"LegL":"ShinL","LegR":"ShinR","ShinL":"ShoeL","ShinR":"ShoeR"}
const PARENT = {"Hips":"","Chest":"Hips","Head":"Chest","ArmL":"Chest","ArmR":"Chest",
	"ForeL":"ArmL","ForeR":"ArmR","FistL":"ForeL","FistR":"ForeR","LegL":"Hips",
	"LegR":"Hips","ShinL":"LegL","ShinR":"LegR","ShoeL":"ShinL","ShoeR":"ShinR"}
var rig: Skeleton3D
var face: MeshInstance3D
var blink := -1
var smile := -1
var smile_idle := 0.1
var actor := -1
var bones := []
var strands := []
var fingers := []
var panels := []
var root_offset := Vector3.ZERO
var hips_offset := Vector3.ZERO
var materials := {}
var support_height := 0.0
var bin_bounds := Vector4.ZERO
static var recent: Array[PackedScene] = []

static func skin_path(id: int) -> String:
	if not PROFILES.has(id):
		return ""
	return "res://avatars/%s.glb" % PROFILES[id].scene

static func _load_scene(id: int) -> PackedScene:
	var path := skin_path(id)
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	# Keep two recently viewed characters ready while browsing the lineup.
	# Active actors share immutable meshes and texture data from Godot's cache.
	var packed := ResourceLoader.load(path,"PackedScene") as PackedScene
	if packed:
		recent.erase(packed)
		recent.append(packed)
		if recent.size() > 2:
			recent.pop_front()
	return packed

func setup(id: int) -> bool:
	actor = id
	var profile: Dictionary = PROFILES[id]
	smile_idle = profile.get("smile_idle",0.1)
	var packed := _load_scene(id)
	if not packed:
		return false
	var model: Node3D = packed.instantiate()
	add_child(model)
	var skeletons := model.find_children("*","Skeleton3D")
	if skeletons.is_empty():
		return false
	rig = skeletons[0]
	var correction := Basis(Vector3.UP,deg_to_rad(profile.get("yaw",180.0)))
	var gain: float = 1.90 / profile.height
	model.basis = correction.scaled(Vector3.ONE*gain)
	for part in model.find_children("*","MeshInstance3D"):
		var mesh: MeshInstance3D = part
		mesh.lod_bias = 2.0
		if mesh.get_blend_shape_count()>0:
			face = mesh
			blink = face.find_blend_shape_by_name(profile.get("blink","Close Eye"))
			smile = face.find_blend_shape_by_name(profile.get("smile","Smile"))
			var clearance := face.find_blend_shape_by_name("Iris_Clearance")
			if clearance >= 0:
				face.set_blend_shape_value(clearance,1.0)
		for surface in mesh.mesh.get_surface_count():
			var original := mesh.mesh.surface_get_material(surface) as BaseMaterial3D
			if not original or not original.albedo_texture:
				continue
			var tex := original.albedo_texture
			if not materials.has(tex):
				var mat := ShaderMaterial.new()
				mat.shader = SKIN
				mat.set_shader_parameter("support_height",support_height)
				mat.set_shader_parameter("bin_bounds",bin_bounds)
				mat.set_shader_parameter("albedo_tex",tex)
				mat.set_shader_parameter("is_face",part.name == &"Head" or tex.resource_path.contains("Face"))
				mat.set_shader_parameter("cutout",original.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED)
				materials[tex] = mat
			mesh.set_surface_override_material(surface,materials[tex])
	var names: Dictionary = profile.get("bones",HUMANOID)
	var align := {}
	for key in names:
		var idx := rig.find_bone(names[key])
		if idx < 0:
			push_warning("Missing pose bone "+names[key])
			return false
		var rest := rig.get_bone_global_rest(idx)
		var world := (correction*rest.basis).orthonormalized().get_rotation_quaternion()
		var local := rig.get_bone_rest(idx).basis.orthonormalized().get_rotation_quaternion()
		var adjust := Quaternion.IDENTITY
		if TO.has(key):
			var target := rig.get_bone_global_rest(rig.find_bone(names[TO[key]]))
			var axis := correction*(target.origin-rest.origin)
			adjust = Quaternion(axis.normalized(),Vector3.DOWN)
		elif key.begins_with("Fist"):
			adjust = align[PARENT[key]]
		align[key] = adjust
		bones.append([key,idx,PARENT[key],local*world.inverse(),world,adjust])
		if key=="Hips":
			root_offset = correction*rest.origin*gain
		if key=="LegL" or key=="LegR":
			hips_offset += correction*rest.origin*gain*0.5
	hips_offset = Vector3.UP*(hips_offset.y-profile.get("ground",0.0)*gain-0.903) - (hips_offset-root_offset)
	for idx in rig.get_bone_count():
		var bone := String(rig.get_bone_name(idx))
		var rest := rig.get_bone_global_rest(idx)
		var origin := correction*rest.origin
		var world := (correction*rest.basis).orthonormalized().get_rotation_quaternion()
		var local := rig.get_bone_rest(idx).basis.orthonormalized().get_rotation_quaternion()
		var link := [idx,local*world.inverse(),world]
		if bone.begins_with(profile.get("hair","Hair_")) and bone.ends_with("_1"):
			strands.append(link+["TailL" if origin.x>0 else "TailR"])
		elif bone.begins_with(profile.get("skirt","Skirt_")) and bone.ends_with("_1"):
			var longitudinal := clampf((origin.z-profile.get("belt",0.109))/0.08,-1,1)
			var left_weight := smoothstep(-0.085,0.085,origin.x)
			panels.append(link+[longitudinal,left_weight])
		elif bone.begins_with("Bone_Finger_") and not bone.ends_with("End"):
			var n := int(bone.split("_")[2])
			if n >= 3:
				fingers.append(link+[1 if origin.x<0 else -1])
		elif not bone.ends_with("4") and ("HandIndex" in bone or "HandPinky" in bone or "HandMiddle" in bone or "HandRing" in bone):
			fingers.append(link+[1 if origin.x<0 else -1])
	return true

func apply_pose(joints: Dictionary,action: String,floor_y: float = 0.0) -> void:
	var local_space := get_parent_node_3d().global_basis.inverse()
	# Each instance owns its shader materials, even for two identical fighters.
	# Pass a finite height well below the map on falls, never infinity to the GPU.
	var anchor := get_parent_node_3d().global_position
	var ground := floor_y if is_finite(floor_y) and anchor.y >= floor_y-0.03 else -1000.0
	if support_height != ground:
		support_height = ground
		for mat in materials.values():
			mat.set_shader_parameter("support_height",support_height)
	var bounds := Vector4(anchor.x,anchor.y,anchor.z,0.47) if action=="bin" else Vector4.ZERO
	if bin_bounds != bounds:
		bin_bounds = bounds
		for mat in materials.values():
			mat.set_shader_parameter("bin_bounds",bin_bounds)
	var delta := {"": Quaternion.IDENTITY}
	for binding in bones:
		var driver: Node3D = joints[binding[0]]
		var target := (local_space*driver.global_basis).orthonormalized().get_rotation_quaternion()
		target = target * binding[5]
		delta[binding[0]] = target
		# Convert the deviation from bind pose into the imported bone's parent
		# frame. Unmapped helpers between joints retain their rest transforms.
		var q: Quaternion = binding[3] * delta[binding[2]].inverse() * target * binding[4]
		rig.set_bone_pose_rotation(binding[1],q.normalized())
	position = joints["Hips"].position + delta["Hips"]*hips_offset - root_offset
	if face:
		if blink>=0:
			face.set_blend_shape_value(blink,1.0 - joints["Eyes"].scale.y)
		if smile>=0:
			face.set_blend_shape_value(smile,0.88 if action in ["win","boost"] else smile_idle)
	for link in strands:
		var swing: Quaternion = Quaternion.IDENTITY.slerp(joints[link[3]].quaternion,0.72)
		rig.set_bone_pose_rotation(link[0],(link[1]*swing*link[2]).normalized())
	# Euler decomposition folds hip pitch past 90 degrees. Use the original
	# drive angle so long skirts continue to follow a fully extended high kick.
	var left: float = deg_to_rad(joints["LegL"].get_meta(&"angles",Vector3.ZERO).x)
	var right: float = deg_to_rad(joints["LegR"].get_meta(&"angles",Vector3.ZERO).x)
	for link in panels:
		var angle := lerpf(right,left,link[4])
		var response := maxf(0,-signf(angle)*link[3])
		var pitch := move_toward(angle,0,0.13)*response*0.78
		if actor in [0,1,2,5,6,7]:
			var leading := maxf(left,right)
			var trailing := minf(left,right)
			var bias := 1.0 - absf(float(link[4]) - (1.0 if left>right else 0.0))
			var front := clampf(leading-0.21,0,1.8)*smoothstep(-0.34,0.66,-link[3])
			var back := clampf(trailing+0.18,-1.28,0)*smoothstep(-0.24,0.76,link[3])
			pitch = front*(0.59+bias*0.40) + back*(0.86-bias*0.31)
		var swing := Quaternion(Vector3.RIGHT,pitch)
		rig.set_bone_pose_rotation(link[0],(link[1]*swing*link[2]).normalized())
	var grip := 1.02 if action in ["punch","kick","dash","run","carry","climb","boost"] else 0.27
	for link in fingers:
		var curl := Quaternion(Vector3.BACK,link[3]*grip)
		rig.set_bone_pose_rotation(link[0],(link[1]*curl*link[2]).normalized())
