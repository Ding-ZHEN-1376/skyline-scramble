extends SceneTree
var game
var failures=0
var render=true
var dest=ProjectSettings.globalize_path("res://../shots/")
func _init():
	call_deferred("run")
func frames(n):
	for i in n:await process_frame
func expect(ok,msg):
	if not ok:
		failures+=1
		printerr("CHECK_FAILED ",msg)
func picture(file):
	if game.ui._page not in ["loading","battle"]:
		await frames(15)
	await frames(3)
	if render:
		await RenderingServer.frame_post_draw
		var out=root.get_texture().get_image()
		expect(out.save_png(dest+file+".png")==OK,"snapshot "+file)
	print(file," ",game.mode," ",game.ui._page," ",game.selected)
func click(x,y):
	for state in [true,false]:
		var e=InputEventMouseButton.new()
		e.position=Vector2(x,y)
		e.global_position=e.position
		e.pressed=state
		e.button_index=MOUSE_BUTTON_LEFT
		root.push_input(e,true)
		await frames(2)
func press(k):
	for state in [true,false]:
		var e=InputEventKey.new()
		e.keycode=k
		e.physical_keycode=k
		e.pressed=state
		root.push_input(e,true)
		await frames(1)
func until(page,n):
	for i in n:
		if game.mode==page:return
		await process_frame
	expect(false,"could not reach "+page)
func run():
	render=DisplayServer.get_name()!="headless"
	game=load("res://main.tscn").instantiate()
	root.add_child(game)
	game.sound.enable(false)
	await frames(10)
	await picture("01_home")
	await click(1390,65)
	expect(game.ui._page=="credits","credits")
	await picture("01_credits")
	await press(KEY_ESCAPE)
	await click(230,578)
	await picture("02_help")
	await press(KEY_ESCAPE)
	await click(233,454)
	await picture("03_modes")
	await click(240,693)
	expect(game.ui._page=="mode","online locked")
	await click(234,346)
	var local_models=ResourceLoader.exists(game.mannequin.skin_path(0))
	for i in 10:
		await click(183+246*floori(i/5.0),296+65*(i%5))
		expect(game.selected==i,"character "+str(i))
		expect(game.mannequin.visual_ready(local_models),"preview rig "+str(i))
		if local_models:
			expect(game.mannequin.body.find_children("*","MeshInstance3D",true,false).is_empty(),"mesh-free controls")
		await frames(8)
		await picture("04_select"+str(i))
	await click(234,295)
	for n in 4:
		await click(232+n*78,637)
		expect(game.ai_count==n+1,"bots "+str(n+1))
	await click(210,741)
	await frames(19)
	await picture("05_load")
	await until("battle",450)
	for i in game.sim.fighters:
		expect(game.display.actors[i].get_child(0).visual_ready(local_models),"in-game rig "+str(i))
	await frames(26)
	await picture("06_open")
	await frames(124)
	await picture("07_fight")
	await press(KEY_ESCAPE)
	expect(game.mode=="pause","pause")
	var t=game.sim.time
	await picture("08_pause")
	expect(game.sim.time==t,"time frozen")
	await press(KEY_ESCAPE)
	expect(game.mode=="battle","resume")
	for i in range(1,5):
		game.sim.bodies[i].p=Vector3(16.2,0,i)
		game.sim.bodies[i].base=0.0
		game.sim.rail_hp[game.sim.board.panel_id(game.sim.bodies[i].p,0,Vector3.RIGHT)]=0.0
		game.sim.bodies[i].last=0
		game.sim.bodies[i].credit=3
	await until("results",110)
	expect(game.sim.rank==1 and game.sim.kos==4,"win")
	await picture("09_win")
	await click(500,645)
	await until("battle",450)
	game.countdown=0
	game.sim.bodies[0].p=Vector3(16.2,0,0)
	game.sim.rail_hp[game.sim.board.panel_id(game.sim.bodies[0].p,0,Vector3.RIGHT)]=0.0
	await until("results",110)
	expect(game.sim.rank==5,"loss")
	await picture("10_loss")
	await click(965,645)
	await click(221,451)
	await click(211,511)
	await click(211,361)
	await click(211,731)
	await until("battle",450)
	await frames(20)
	expect(game.training and game.sim.bodies[1].dummy,"dummy")
	await picture("11_training")
	await click(620,411)
	await frames(7)
	expect(game.sim.hits==1,"real punch event")
	await picture("12_hit")
	await press(KEY_R)
	await press(KEY_E)
	await frames(28)
	expect(game.sim.bodies[1].holder==0,"grab")
	await picture("13_grab")
	await press(KEY_E)
	await frames(17)
	expect(game.sim.bodies[1].holder<0,"throw")
	await picture("14_throw")
	await press(KEY_R)
	await press(KEY_SPACE)
	await frames(7)
	var kick=InputEventMouseButton.new()
	kick.button_index=MOUSE_BUTTON_RIGHT
	kick.pressed=true
	root.push_input(kick,true)
	await frames(15)
	expect(game.sim.hits>0,"aerial kick")
	await picture("15_kick")
	await press(KEY_R)
	await press(KEY_SHIFT)
	await frames(15)
	expect(game.sim.bodies[0].cd>0,"dash")
	await press(KEY_R)
	await press(KEY_E)
	await frames(28)
	await click_slam()
	await frames(18)
	expect(game.sim.bodies[1].action=="down","slam from carry")
	await picture("16_slam")
	await press(KEY_R)
	var me=game.sim.bodies[0]
	me.p=Vector3(12.5,0,6.5)
	game.cam_angle=0
	game.cam_height=0.59
	game.zoom=8.1
	await frames(42)
	await picture("17_stairs")
	me.p=Vector3(12.5,-2.5,0)
	me.base=-2.5
	await frames(29)
	await picture("18_landing")
	me.p=Vector3(0,-5,5.2)
	me.base=-5.0
	await frames(34)
	await picture("19_corridor")
	me.p=Vector3(-5.9,-5,6.15)
	game.cam_angle=-0.38
	await frames(35)
	await picture("20_classroom")
	me.p=Vector3(6,-5,0)
	await frames(31)
	expect(me.boost(2),"collect shield")
	await picture("21_shield")
	await press(KEY_R)
	game.cam_angle=0
	game.zoom=7.3
	game.sim.bodies[0].p=Vector3(2.7,0,-4.2)
	game.sim.bodies[1].p=Vector3(2.7,0,-5.8)
	await press(KEY_E)
	await frames(28)
	await press(KEY_E)
	await frames(37)
	expect(game.sim.bodies[1].action=="bin","throw into bin")
	await picture("22_bin")
	await press(KEY_R)
	await press(KEY_ESCAPE)
	await click(801,692)
	expect(game.mode=="home","return")
	print("INTEGRATION_PASS" if failures==0 else "INTEGRATION_FAILURES "+str(failures))
	game.sound.shutdown()
	await frames(12)
	quit(failures)

func click_slam():
	for state in [true,false]:
		var e=InputEventMouseButton.new()
		e.position=Vector2(620,411)
		e.pressed=state
		e.button_index=MOUSE_BUTTON_RIGHT
		root.push_input(e,true)
		await frames(2)
