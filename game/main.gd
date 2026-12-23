extends Node3D
const Round=preload("res://play/round.gd")
const Figures=preload("res://play/figures.gd")
const Effects=preload("res://play/effects.gd")
const UI=preload("res://ui/interface.gd")
const Sound=preload("res://audio/sound.gd")
const Arena=preload("res://arena/rooftop.gd")
const Avatar=preload("res://avatars/avatar.gd")
var ui=UI.new()
var sound=Sound.new()
var camera=Camera3D.new()
var arena=Arena.new()
var preview=Node3D.new()
var mannequin=Avatar.new()
var effects=Effects.new()
var mode="home"
var selected=1
var ai_count=4
var training=false
var sim
var display
var cam_angle=0.0
var cam_height=0.54
var stair_lift=0.0
var zoom=9.2
var target=Vector3.ZERO
var elapsed=0.0
var load_clock=0.0
var countdown=0.0
var finish_clock=0.0
var impact=0.0
var shake=0.0
var delay=0.0
var demo_test=false
var quitting=false
var turn_preview=0.0
var drag_preview=false
var loads={}
var cached=[]
var pack_mounted=false

func _ready():
	var options=OS.get_cmdline_user_args()
	demo_test=options.has("--check") or options.has("--audit") or DisplayServer.get_name()=="headless"
	if OS.has_feature("template"):
		var local_pack=OS.get_executable_path().get_base_dir().path_join("本机角色.pck")
		if FileAccess.file_exists(local_pack):
			pack_mounted=ProjectSettings.load_resource_pack(local_pack,false)
			if pack_mounted:
				_register_model_resources()
			elif not demo_test:
				OS.alert("无法读取本机角色包，本次将使用拳击机器人。","天台乱斗！")
	get_tree().auto_accept_quit=false
	add_child(arena)
	add_child(camera)
	camera.current=true
	camera.near=0.05
	camera.far=260
	add_child(preview)
	preview.add_child(mannequin)
	Figures.shadow(preview)
	var layer=CanvasLayer.new()
	layer.layer=8
	add_child(layer)
	layer.add_child(effects)
	effects.cam=camera
	add_child(sound)
	add_child(ui)
	ui.local_roster=pack_mounted or ResourceLoader.exists(Avatar.skin_path(0))
	ui.command.connect(_command)
	_home()
	if options.has("--audit"):
		_audit.call_deferred()
	if OS.get_cmdline_user_args().has("--smoke"):
		sound.enable(false)
		_begin(4)
		get_tree().create_timer(4.2).timeout.connect(_smoke)

func _register_model_resources():
	# The editor registers imported texture UIDs. The external model pack is
	# mounted after the executable's UID index, so register its resources here.
	for name_in_pack in DirAccess.get_files_at("res://avatars"):
		if not name_in_pack.ends_with(".import"):continue
		var meta=ConfigFile.new()
		var entry="res://avatars/"+name_in_pack
		if meta.load(entry)!=OK:continue
		var uid=ResourceUID.text_to_id(meta.get_value("remap","uid",""))
		if uid!=ResourceUID.INVALID_ID and not ResourceUID.has_id(uid):
			ResourceUID.add_id(uid,entry.trim_suffix(".import"))

func _audit():
	sound.enable(false)
	var ready_count=0
	var report=["PACK "+str(pack_mounted)]
	var court_ok=arena and arena.has_node("Court") and arena.has_node("Sakura") and arena.has_node("Campus") and arena.has_node("Evening")
	report.append("ARENA "+str(court_ok))
	await _audit_frame("start")
	for i in UI.NAMES.size():
		_preview(i)
		await get_tree().process_frame
		var good=mannequin.visual_ready(pack_mounted)
		var visual="SKIN" if pack_mounted else "BOT"
		report.append("%d %s %s"%[i,UI.NAMES[i],visual if good else "MISSING"])
		if good:ready_count+=1
	_begin(4)
	while mode=="loading":await get_tree().process_frame
	countdown=0.0
	for i in 28:await get_tree().physics_frame
	await _audit_frame("fight")
	report.append("MATCH "+str(display.actors.size()))
	var me=sim.bodies[0]
	me.p=Vector3(0,-5,5)
	me.base=-5.0
	target=Vector3(0,-4,3.53)
	display.update(sim,0)
	_battle_view(0)
	await _audit_frame("school")
	var school_ok=not arena.get_node("Court").visible and display.actors[0].visible and sim.rail_hp.size()==56
	report.append("SCHOOL "+str(school_ok))
	if court_ok and school_ok and ready_count==UI.NAMES.size() and display.actors.size()==sim.bodies.size() and sim.time>0:report.append("AUDIT_PASS")
	var file=FileAccess.open(OS.get_executable_path().get_base_dir().path_join("checks/build-test.log"),FileAccess.WRITE)
	if file:
		file.store_string("\n".join(report))
		file.close()
	print(report)
	_quit()

func _audit_frame(label):
	if DisplayServer.get_name()=="headless":return
	for i in 21:await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var path=OS.get_executable_path().get_base_dir().path_join("shots/windows_"+label+".png")
	get_viewport().get_texture().get_image().save_png(path)

func _smoke():
	print("BUILD_SMOKE ",mode," ",display.actors.size()," actors")
	_quit()

func _notification(what):
	if not is_node_ready():return
	if what==NOTIFICATION_WM_CLOSE_REQUEST:_quit()
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and mode=="battle" and not demo_test:_command("pause",0)

func _quit():
	if quitting:return
	quitting=true
	sound.shutdown()
	await get_tree().create_timer(0.15).timeout
	get_tree().quit()

func _preview(id):
	selected=id
	turn_preview=0.0
	drag_preview=false
	mannequin.setup(id)
	mannequin.rotation.y=PI-0.30
	elapsed=0
	_menu_view(0.0)

func _menu_view(dt):
	elapsed+=dt
	camera.fov=32
	camera.position=Vector3(-0.97,1.33,4.68)
	camera.look_at(Vector3(-0.97,0.92,0))
	mannequin.rotation.y=PI-0.27+sin(elapsed*0.83)*0.14+turn_preview
	mannequin.pose("idle",elapsed,0.0,dt)

func _clear():
	loads.clear()
	cached.clear()
	effects.visible=false
	effects.sim=null
	effects.bursts.clear()
	effects.trails.clear()
	if is_instance_valid(display):
		display.free()
	display=null
	sim=null

func _home():
	_clear()
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	mode="home"
	sound.music("home")
	preview.visible=true
	_preview(selected)
	arena.sync_campus(Vector3.ZERO,camera.position,[],{})
	ui.home(selected,ai_count)

func _begin(n):
	_clear()
	mode="loading"
	training=n==0
	if n>0:ai_count=n
	preview.visible=false
	sim=Round.new(selected,n,801 if demo_test else randi())
	for i in sim.fighters:
		var fighter=sim.bodies[i]
		if fighter.dummy:continue
		var path=Avatar.skin_path(fighter.id)
		if path!="" and ResourceLoader.exists(path) and ResourceLoader.load_threaded_request(path,"PackedScene")==OK:
			loads[i]=path
	display=Figures.new()
	add_child(display)
	effects.sim=sim
	ui.loading(training)
	sound.music("battle")
	load_clock=0
	shake=0
	impact=0
	cam_angle=1.08 if training else 0.0
	cam_height=0.37 if training else 0.56
	stair_lift=0.0
	zoom=6.65 if training else 9.6
	target=Vector3(0,1.04,1.6) if training else Vector3(0,0.94,sim.bodies[0].p.z-1.65)
	_battle_view(0.0)

func _load(dt):
	load_clock+=dt
	var size=sim.bodies.size()
	var at=display.actors.size()
	if loads.has(at):
		var state=ResourceLoader.load_threaded_get_status(loads[at])
		if state==ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			ui.progress(minf(float(at)/size,load_clock/0.88))
			return
		if state==ResourceLoader.THREAD_LOAD_LOADED:cached.append(ResourceLoader.load_threaded_get(loads[at]))
		loads.erase(at)
	if at<size:
		display.spawn(sim.bodies[at])
		display.update(sim,0)
	var ratio=minf(float(display.actors.size())/size,load_clock/0.88)
	ui.progress(ratio)
	if ratio>=1.0 and load_clock>=0.98:
		mode="battle"
		if not demo_test:Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
		countdown=0.0 if training else 2.1
		ui.battle(training)
		effects.visible=true
		delay=0.13
		sound.play("go" if training else "tick")
		_info()

func _command(key:String,value:int):
	match key:
		"preview":_preview(value)
		"ai":ai_count=value
		"start":_begin(value)
		"home":_home()
		"restart":_begin(0 if training else ai_count)
		"click":sound.play("click")
		"sound":sound.enable(value!=0)
		"quit":_quit()
		"pause":
			if mode!="battle":return
			mode="pause"
			Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
			ui.pause_menu()
			sound.music("pause")
		"resume":
			mode="battle"
			if not demo_test:Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
			delay=0.13
			sound.music("battle")
			_info()

func _input(e):
	if mode=="home" and ui._page in ["home","mode","setup"]:
		if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_RIGHT:
			drag_preview=e.pressed and e.position.x>680
		if e is InputEventMouseMotion and drag_preview:
			turn_preview+=e.relative.x*0.012
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode==KEY_F11 and not demo_test:
			var full=DisplayServer.window_get_mode()==DisplayServer.WINDOW_MODE_FULLSCREEN
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
			return
		if e.keycode==KEY_ESCAPE:
			if mode=="battle":_command("pause",0)
			elif mode!="finish":ui.back()
			return
	if mode!="battle":return
	if e is InputEventMouseMotion:
		cam_angle-=e.screen_relative.x*0.0038
		cam_height=clampf(cam_height+e.screen_relative.y*0.0026,0.24,0.96)
	if countdown>0 or delay>0:return
	if e is InputEventMouseButton and e.pressed:
		match e.button_index:
			MOUSE_BUTTON_RIGHT:sim.request("slam" if sim.bodies[0].carry>=0 else "kick")
			MOUSE_BUTTON_LEFT:sim.request("punch")
			MOUSE_BUTTON_WHEEL_UP:zoom=maxf(5.3,zoom-0.7)
			MOUSE_BUTTON_WHEEL_DOWN:zoom=minf(15,zoom+0.7)
	if e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_SPACE:sim.request("jump")
			KEY_SHIFT:sim.request("dash")
			KEY_E:sim.request("grab")
			KEY_R:
				if training:
					sim=Round.new(selected,0,801)
					effects.sim=sim
					effects.bursts.clear()
					effects.trails.clear()
					target=Vector3(0,1.04,1.6)
					impact=0
					sound.play("click")
					display.update(sim,0)
					_battle_view(0)
					_info()

func _process(dt):
	match mode:
		"home":_menu_view(dt)
		"loading":_load(dt)
		"finish":
			finish_clock+=dt
			effects.tick(dt)
			if sim.rank==1:
				sim.bodies[0].age+=dt
				display.update(sim,dt,true)
			if finish_clock>0.88:
				mode="results"
				effects.visible=false
				ui.results(sim.rank==1,sim.rank,sim.kos,int(sim.time))
				Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
				sound.music("results")
				sound.play("win" if sim.rank==1 else "lose")

func _physics_process(dt):
	if mode!="battle":return
	delay-=dt
	effects.tick(dt)
	if countdown>0:
		var prev=ceili(countdown/0.7)
		countdown=maxf(0,countdown-dt)
		if ceili(countdown/0.7)!=prev:sound.play("go" if countdown<=0 else "tick")
		display.update(sim,dt)
	elif impact>0:
		impact-=dt
	else:
		var move=Vector3(int(Input.is_physical_key_pressed(KEY_D))-int(Input.is_physical_key_pressed(KEY_A)),0,int(Input.is_physical_key_pressed(KEY_S))-int(Input.is_physical_key_pressed(KEY_W))).normalized()
		sim.steer=move.rotated(Vector3.UP,cam_angle)
		sim.aim=Vector3.FORWARD.rotated(Vector3.UP,cam_angle)
		if delay<=0 and sim.buffer<=0 and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and sim.bodies[0].carry<0 and sim.bodies[0].free_to_move():
			sim.request("punch")
		sim.tick(dt)
		for event in sim.events:
			var kind=event[0]
			if kind=="out" and sim.bodies[event[1]].prop:continue
			effects.push(event)
			var cues={"boost":"go","break":"out","desk":"heavy","bin":"grab","slam":"heavy","blast":"heavy","bonk":"heavy","rail":"hit"}
			if kind=="out" or absf(sim.bodies[0].base-sim.bodies[event[1]].base)<2.6:
				sound.play(cues.get(kind,kind))
			if (event[1]==0 or event[4]==0) and kind in ["hit","heavy","throw","out","slam","bonk","bin","blast","break","desk"]:
				impact=0.03 if kind=="hit" else 0.052
				shake=0.057 if kind=="hit" else 0.145
		display.update(sim,dt)
		effects.trace(display)
	_battle_view(dt)
	_info()
	if sim.finished:
		mode="finish"
		finish_clock=0

func _battle_view(dt):
	camera.fov=53
	var look=Vector3.FORWARD.rotated(Vector3.UP,cam_angle)
	var me=sim.bodies[0]
	var dest=me.p*Vector3(1,0,1)+Vector3.UP*(me.base+0.94+clampf((me.p.y-me.base)*0.33,0,0.9))+look*1.47
	if training:
		var dummy=sim.bodies[1]
		var lead=(dummy.p-me.p)*Vector3(1,0,1)
		if absf(dummy.base-me.base)<1.0 and dummy.active and dummy.holder<0 and lead.length()<5.0:
			dest=me.p*Vector3(1,0,1)+lead*0.5+Vector3.UP*(me.base+1.04+clampf((me.p.y-me.base)*0.35,0,0.75))
		elif me.carry>=0:
			dest+=Vector3.UP*0.46
	if not me.fall:target=target.lerp(dest,1-exp(-dt*12))
	shake=move_toward(shake,0,dt*0.91)
	var jitter=Vector3(sin(sim.time*143),cos(sim.time*211),0)*shake
	var at_stairs=absf(absf(me.p.x)-12.5)<1.9 and absf(me.p.z)<6.5
	stair_lift=move_toward(stair_lift,1.0 if at_stairs else 0.0,dt*5)
	var pitch=lerpf(cam_height,maxf(cam_height,0.56),stair_lift)
	camera.position=target-look*zoom*cos(pitch)+Vector3.UP*zoom*sin(pitch)+jitter
	camera.look_at(target+jitter*0.23)
	arena.sync_campus(me.walking_plane(),camera.position,sim.rail_hp,sim.broken)

func _info():
	var player=sim.bodies[0]
	var label=""
	if countdown>0:label=str(ceili(countdown/0.7))
	elif not training and sim.time<0.48:label="开打！"
	ui.hud({"round":sim,"alive":sim.living(),"player":selected,"seconds":int(sim.time),"kos":sim.kos,"stun":player.stun,"dash":1-player.cd/2.1,"hint":sim.hint() if countdown<=0 else "","combo":sim.combo,"hits":sim.hits,"power":sim.power,"banner":label})
