extends SceneTree
## Test both the procedural character and every installed rig, without a match.
## For a local contact sheet, use a rendering driver and append -- --motion-preview.
const Avatar = preload("res://avatars/avatar.gd")
const STEP := 1.0/60.0
var failures := 0
var scene := Node3D.new()

func _init():
	call_deferred("_run")

func _check(ok: bool, label: String):
	if not ok:
		failures += 1
		if failures <= 12:
			printerr("CHECK_FAILED ",label)

func _new_actor(id: int) -> Avatar:
	var actor := Avatar.new()
	scene.add_child(actor)
	if id >= 0:
		actor.setup(id)
	else:
		actor._controls()
		Avatar.TrainingBot.build(actor.joints,0)
		actor.pose("idle",0,0,0)
	return actor

func _play(actor: Avatar, action: String, ticks: int, speed := 0.0):
	for frame in ticks:
		actor.pose(action,(frame+1)*STEP,speed,STEP,-5.0)
	for node in actor.joints.values():
		_check(node.global_transform.is_finite(),action+" finite joint "+str(node.name))

func _actions(actor: Avatar):
	actor.position = Vector3(1,-5,2)
	var anchor := actor.position
	_play(actor,"carry",15)
	_check(actor._offset("FistL").y>1.66,"overhead carry")
	_play(actor,"slam",14)
	for side in Avatar.SIDES:
		var hand := actor._offset("Fist"+side)
		_check(hand.y<0.72 and hand.y>0.14 and hand.z < -0.68,"slam contact "+str(hand))
	_play(actor,"idle",16)
	_play(actor,"bonk",5)
	_check(actor._offset("Head").z>0.2 and actor.joints.Eyes.scale.y<0.1,"bonk recoil")
	_play(actor,"idle",18)
	var high := -INF
	var low := INF
	for frame in 90:
		actor.pose("bin",frame*STEP,0,STEP,-5.0)
		var height := actor._offset("Hips").y
		_check(height>0.80 and height<1.07,"bin waist")
		if frame>10:
			var delta := actor._offset("FistL").y-actor._offset("FistR").y
			high = maxf(high,delta)
			low = minf(low,delta)
			for side in Avatar.SIDES:
				_check(actor._offset("Fist"+side).y>1.0,"bin hands clear rim")
	_check(high>0.12 and low< -0.12,"alternating bin gesture")
	if actor.skin:
		for material in actor.skin.materials.values():
			var bounds: Vector4 = material.get_shader_parameter("bin_bounds")
			_check(bounds.is_equal_approx(Vector4(anchor.x,anchor.y,anchor.z,0.47)),"bin tuck")
	_play(actor,"idle",15)
	_play(actor,"boost",10)
	_check(actor._offset("FistL").y>actor._offset("Head").y+0.16,"boost fist pump")
	_play(actor,"idle",16)
	_check(actor.position==anchor,"pose must not move controller")
	if actor.skin:
		for binding in actor.skin.bones:
			_check(actor.skin.rig.get_bone_pose_rotation(binding[1]).is_normalized(),"bone "+binding[0])
		for material in actor.skin.materials.values():
			_check(material.get_shader_parameter("support_height")==-5.0,"lower floor")
			_check(material.get_shader_parameter("bin_bounds")==Vector4.ZERO,"release bin tuck")
	_play(actor,"down",40)
	for side in Avatar.SIDES:
		_check(actor._offset("Fist"+side).y>=0.123,"ground contact")
	actor.pose("air",0,0,STEP,-INF)
	if actor.skin:
		for material in actor.skin.materials.values():
			_check(material.get_shader_parameter("support_height")< -100.0,"fall clearance")

func _stairs(actor: Avatar, slope: float, rate: float):
	var speed := 5.0
	actor.position = Vector3.ZERO
	actor.pose("idle",0,0,0)
	var highest := 0.0
	for frame in int(rate):
		actor.position += Vector3(0,slope,-1)*speed/rate
		actor.pose("climb",frame/rate,speed,1.0/rate,actor.position.y)
		if frame/rate<0.12:
			continue
		var lowest := INF
		for side in Avatar.SIDES:
			var foot := actor._offset("Shoe"+side)
			var clearance := foot.y+foot.z*slope
			highest = maxf(highest,clearance)
			lowest = minf(lowest,clearance)
		_check(lowest>=0.095 and lowest<0.205,"stair contact "+str(lowest))
	_check(highest>0.375,"clear a full riser")

func _preview(local: bool):
	root.content_scale_size = Vector2i(1600,800)
	var cam := Camera3D.new()
	scene.add_child(cam)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 5.55
	cam.position = Vector3(0,2.53,8)
	var lamp := DirectionalLight3D.new()
	scene.add_child(lamp)
	lamp.rotation_degrees = Vector3(-42,30,0)
	for row in 2:
		for i in 5:
			var actor := _new_actor(i+row*5 if local else -1)
			actor.rotation.y = PI-0.84 if i in [0,1,3] else PI-0.15
			actor.position = Vector3((i-2)*2.2,2.68 if row==0 else 0,0)
			var action: String = ["slam","bonk","bin","climb","boost"][i]
			var ticks: int = [14,5,35,21,10][i]
			if i==0:
				_play(actor,"carry",20)
			for frame in ticks:
				if i==3:
					actor.position += Vector3(0.003,0.0015,0)
				actor.pose(action,(frame+1)*STEP,5 if i==3 else 0,STEP,actor.position.y)
	for i in 5:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_check(image.save_png(ProjectSettings.globalize_path("res://../checks/motion-preview.png"))==OK,"preview capture")

func _run():
	root.add_child(scene)
	var local := ResourceLoader.exists(Avatar.skin_path(0))
	var count := 10 if local else 0
	for id in range(-1,count):
		var actor := _new_actor(id)
		_check(actor.visual_ready(id>=0),"visual "+str(id))
		_actions(actor)
		_stairs(actor,0.5,60)
		_stairs(actor,-0.5,30)
		actor.free()
	if local:
		var first := _new_actor(0)
		var second := _new_actor(0)
		second.position.y = -5
		second.pose("idle",0,0,0,-5)
		for mat in first.skin.materials.values():
			_check(mat.get_shader_parameter("support_height")==0.0,"independent actor materials")
		first.free()
		second.free()
	if "--motion-preview" in OS.get_cmdline_user_args() and DisplayServer.get_name()!="headless":
		await _preview(local)
	print("MOTION_PASS" if failures==0 else "MOTION_FAILED", " bots 1, rigs ",count,", failures ",failures)
	quit(0 if failures==0 else 1)
