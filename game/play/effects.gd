extends Node2D
const INK=Color("14213e")
const SUN=Color("ffe349")
const PINK=Color("ff4e71")
const MINT=Color("50fcd9")
const Roster=preload("res://play/roster.gd")
const NAMES=Roster.NAMES
const TINT=Roster.TINT
var cam:Camera3D
var sim
var font=SystemFont.new()
var bursts=[]
var trails={}
func _ready():
	font.font_names=["Arial Black","Segoe UI Black","Microsoft YaHei UI","Arial"]
	font.font_weight=900

func tick(dt):
	for id in trails.keys():
		var points=trails[id]
		for sample in points:sample[1]-=dt
		while not points.is_empty() and points[0][1]<=0:points.pop_front()
		if points.is_empty():trails.erase(id)
	for i in range(bursts.size()-1,-1,-1):
		var fx=bursts[i]
		fx.age+=dt
		if fx.age>=fx.span:bursts.remove_at(i)
	queue_redraw()

func trace(display):
	# Follow the actual wrist or ankle during the active part of an attack.
	for i in sim.fighters:
		var b=sim.bodies[i]
		if b.dummy or not b.active or b.fall or not display.actors[i].visible:continue
		var actor=display.actors[i].get_child(0)
		var anchor=""
		if b.action=="punch" and b.age<=0.195:
			anchor="FistL" if actor._side>0 else "FistR"
		elif b.action=="kick" and b.age<=0.31:
			anchor="ShoeR"
		elif b.action=="dash" and b.age<=0.28:
			anchor="Chest"
		if anchor.is_empty():continue
		var point=actor.joints[anchor].global_position
		if not trails.has(i) or trails[i][-1][0].distance_to(point)>1.15:trails[i]=[]
		trails[i].append([point,0.115])

func push(evt):
	var kind=evt[0]
	var b=sim.bodies[evt[1]]
	if kind=="out" and b.prop:return
	if kind=="swing" or absf(sim.bodies[0].base-b.base)>2.4:return
	var at=evt[2]
	if kind in ["hit","heavy","out","grab","throw","bin","bonk","boost"] and not b.prop:at+=Vector3.UP*0.95
	var span=0.66 if kind=="out" else (0.39 if kind in ["heavy","throw","desk","bin","boost","blast","break","slam","bonk","rail"] else 0.245)
	bursts.append({"kind":kind,"at":at,"span":span,"age":0.0,"index":b.idx})

func _label(txt:String,p:Vector2,sz:int,col:Color,w:=5):
	var offset=font.get_string_size(txt,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x*0.5
	p+=Vector2(-offset,sz*0.35)
	draw_string_outline(font,p,txt,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,w,INK)
	draw_string(font,p,txt,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,col)

func _star(at:Vector2,r:float,c:Color,points:=5,phase:=0.0):
	var verts=PackedVector2Array()
	for i in points*2:
		verts.append(at+Vector2.UP.rotated(i*PI/points+phase)*r*(0.45 if i%2 else 1.0))
	draw_colored_polygon(verts,c)

func _draw():
	if not sim or not cam:return
	var sz=get_viewport_rect().size
	var player=sim.bodies[0]
	for id in trails:
		var points=trails[id]
		var tint=TINT[sim.bodies[id].id]
		for n in range(1,points.size()):
			var a=cam.unproject_position(points[n-1][0])
			var z=cam.unproject_position(points[n][0])
			var k=points[n][1]/0.115
			if a.distance_squared_to(z)<0.16 or a.distance_squared_to(z)>12000:continue
			draw_line(a,z,Color(tint,0.62*k),17*k,true)
			draw_line(a,z,Color(1,1,1,0.91*k),6*k,true)
	if player.active and player.carry>=0:
		var prop=sim.bodies[player.carry].prop
		var origin=player.p+player.look*0.78+Vector3.UP*(1.64 if prop else 1.08)
		var velocity=sim.launch_velocity(player,sim.bodies[player.carry])
		var prev=player.p
		var base=player.base
		for i in range(1,18):
			var t=i*0.04
			var world=origin+velocity*t-Vector3.UP*11.5*t*t
			base=sim.Campus.floor_at(world,base)
			if world.y<base:break
			if not sim.board.clear(prev,world,base,sim.broken,0.33):break
			if sim.edge(world)>-0.36 and sim.rail_hp[sim.board.panel_id(world,base,sim._edge_dir(world))]>0:break
			prev=world
			var p=cam.unproject_position(world)
			draw_circle(p,5,INK)
			draw_circle(p,3.25,SUN)
	var used=[]
	for i in sim.fighters:
		var b=sim.bodies[i]
		if not b.active or b.fall or b.dummy or absf(player.base-b.base)>2.35:continue
		if i>0 and not sim.board.clear(player.p,b.p,player.base,sim.broken,0.01):continue
		var top=b.p+Vector3.UP*(2.3 if b.action!="down" else 1.14)
		if b.carry>=0:top.y+=0.83
		if b.holder>=0:top.y-=1.53
		var p=cam.unproject_position(top)
		var tint=SUN if i==0 else TINT[b.id]
		if cam.is_position_behind(top) or p.x<37 or p.x>sz.x-37 or p.y>sz.y-50:
			var dir=(p-sz*0.5).normalized()
			if cam.is_position_behind(top):dir*=-1
			var radius=minf((sz.x*0.5-58)/maxf(0.001,absf(dir.x)),(sz.y*0.5-113)/maxf(0.001,absf(dir.y)))
			p=sz*0.5+dir*radius
			draw_circle(p,17,INK)
			draw_colored_polygon([p+dir*13,p-dir*8+dir.orthogonal()*10,p-dir*8-dir.orthogonal()*10],tint)
			continue
		for pos in used:
			if absf(pos.x-p.x)<108 and absf(pos.y-p.y)<34:p.y-=34
		used.append(p)
		if b.action=="down":
			for k in 3:
				var a=k*TAU/3+sim.time*7
				_star(p+Vector2(36*cos(a),9*sin(a)+18),10,SUN)
		if i==0:
			_label("1P",p,25,SUN,8)
			draw_colored_polygon([p+Vector2(-10,16),p+Vector2(10,16),p+Vector2(0,26)],INK)
			draw_colored_polygon([p+Vector2(-6,17),p+Vector2(6,17),p+Vector2(0,23)],SUN)
		else:
			_label(NAMES[b.id],p,18,tint,6)
			if b.stun>0.01:
				draw_rect(Rect2(p+Vector2(-34,14),Vector2(68,7)),INK)
				draw_rect(Rect2(p+Vector2(-32,16),Vector2(64*b.stun,3)),PINK if b.stun>0.5 else SUN)
	for fx in bursts:
		var t=fx.age/fx.span
		var at=cam.unproject_position(fx.at)
		var fade=1.0-t
		if cam.is_position_behind(fx.at):continue
		if fx.kind in ["heavy","hit","throw","grab","out","desk","bin","break","slam","rail","bonk","boost","blast"]:
			var r=(95 if fx.kind in ["heavy","out","blast","desk","break","slam"] else 60)*(1-pow(fade,4))
			for j in 11:
				var dir=Vector2.RIGHT.rotated(j*TAU/11+fx.index)
				var end=at+dir*r*(1.2 if j%2 else 0.88)
				draw_line(end-dir*fade*29,end,Color(INK,fade),8*fade+1,true)
				draw_line(end-dir*fade*29,end,Color(SUN if j%2 else Color.WHITE,fade),5*fade+1,true)
			if t<0.46:
				_star(at,51*fade,PINK,9,0.14)
				_star(at,42*fade,SUN,8)
				_star(at,36*fade,Color.WHITE,4,-0.27)
			var words={"bin":"入桶！","slam":"砰！","rail":"咣！","bonk":"撞击！","desk":"散架！","blast":"嘭！","boost":"强化！","break":"破防！","heavy":"POW!","out":"OUT!","throw":"WHOOSH!"}
			if words.has(fx.kind):
				draw_set_transform(at+Vector2(22,-45-82*t),-0.16,Vector2.ONE*clampf(fade*4,0.1,1))
				_label(words[fx.kind],Vector2.ZERO,38 if fx.kind!="throw" else 25,PINK if fx.kind=="out" else SUN,8)
				draw_set_transform(Vector2.ZERO)
		else:
			draw_set_transform(at,0,Vector2(1,0.4))
			draw_arc(Vector2.ZERO,23+t*55,0,TAU,32,Color(1,1,1,fade),6.0*fade+0.1,true)
			draw_set_transform(Vector2.ZERO)
