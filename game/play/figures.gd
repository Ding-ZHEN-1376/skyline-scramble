extends Node3D
## Visuals only. All hit geometry lives in round.gd.
const Avatar=preload("res://avatars/avatar.gd")
const INK=Color("17223e")
const GOLD=Color("ffdf39")
const WHITE=Color("fffceb")
const RED=Color("fa4557")
const UP=Vector3.UP
const FORWARD=Vector3.FORWARD
var pickups:Array[Node3D]=[]
var auras:Array[Node3D]=[]
var actors:Array[Node3D]=[]
var shades:Array[Node3D]=[]
var rims:Array[Node3D]=[]

static func _piece(parent,mesh,pos,col,flat:=false):
	var m=MeshInstance3D.new()
	m.mesh=mesh
	m.position=pos
	var mat=StandardMaterial3D.new()
	mat.albedo_color=col
	mat.roughness=0.76
	if flat: mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	if col.a<1.0:
		mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.material_override=mat
	parent.add_child(m)
	return m

static func _tube(parent,pos,r,h,col,top:=-1.0):
	var c=CylinderMesh.new()
	c.radial_segments=24
	c.height=h
	c.top_radius=top if top>=0 else r
	c.bottom_radius=r
	return _piece(parent,c,pos,col)

static func _orb(parent,pos,size,col):
	var sphere=SphereMesh.new()
	sphere.radial_segments=24
	sphere.rings=12
	var obj=_piece(parent,sphere,pos,col)
	obj.scale=size
	return obj

static func _band(parent,pos,r,w,col):
	var t=TorusMesh.new()
	t.outer_radius=r+w
	t.inner_radius=r-w
	t.rings=40
	t.ring_segments=8
	return _piece(parent,t,pos,col,true)

static func _post(parent):
	var bark=Color("c2723a")
	var honey=Color("f8ad59")
	_tube(parent,UP*0.065,0.57,0.13,INK,0.54)
	_tube(parent,UP*0.17,0.53,0.12,RED,0.43)
	_tube(parent,UP*0.47,0.175,0.62,bark)
	for i in 4:_tube(parent,UP*(0.29+i*0.082),0.205,0.049,INK)
	_tube(parent,UP*1.1,0.345,1.02,honey)
	_tube(parent,UP*1.65,0.36,0.33,bark)
	_tube(parent,UP*1.82,0.322,0.025,honey)
	for y in [0.64,1.4,1.78]:_tube(parent,UP*y,0.37,0.085,RED)
	for side in [-1,1]:
		_tube(parent,Vector3(side*0.52,1.06,0),0.082,0.44,bark).rotation.z=PI/2
		_orb(parent,Vector3(side*0.776,1.06,0),Vector3(0.32,0.32,0.32),RED)
		_orb(parent,Vector3(side*0.132,1.6,0.336),Vector3(0.077,0.143,0.058),INK)
		_orb(parent,Vector3(side*0.13,1.689,0.343),Vector3(0.206,0.042,0.06),INK).rotation.z=side*0.32
	for i in 5:
		var piece=_tube(parent,Vector3(0,1.03,0.336+i*0.015),0.343-i*0.063,0.035,[INK,WHITE,RED,WHITE,RED][i])
		piece.rotation.x=PI/2

static func _box(parent,p,size,c):
	var mesh=BoxMesh.new()
	mesh.size=size
	return _piece(parent,mesh,p,c)

static func _prop(parent,id):
	if id in [4,5,8]:
		# Satchel with rolled straps, notebook pocket and brass clasp.
		for x in [-0.17,0.17]:
			var strap=_band(parent,Vector3(x,0,-0.12),0.218,0.042,INK)
			strap.rotation.z=PI/2
		var loop=_band(parent,Vector3(0,0.297,0),0.113,0.028,INK)
		loop.rotation.x=PI/2
		_box(parent,Vector3.ZERO,Vector3(0.68,0.635,0.32),Color("235584"))
		_box(parent,Vector3(0,0.15,0.04),Vector3(0.73,0.285,0.39),Color("ec634a"))
		_box(parent,Vector3(0,-0.142,0.19),Vector3(0.475,0.21,0.113),Color("70dbc4"))
		_box(parent,Vector3(0,0,0.264),Vector3(0.109,0.125,0.04),GOLD)
		return
	if id in [6,7,9]:
		# Foam pressure canister. The cross and gauge stay readable at distance.
		_tube(parent,Vector3.ZERO,0.237,0.624,RED)
		_orb(parent,UP*0.3,Vector3(0.472,0.207,0.472),RED)
		_tube(parent,-UP*0.307,0.247,0.077,INK)
		_tube(parent,UP*0.41,0.084,0.121,INK)
		_box(parent,Vector3(0.047,0.47,0),Vector3(0.35,0.055,0.098),GOLD)
		_tube(parent,Vector3(-0.188,0.41,0),0.082,0.236,INK,0.045).rotation.z=-PI/2
		for side in [-1.0,1.0]:
			for size in [Vector3(0.26,0.072,0.025),Vector3(0.072,0.26,0.025)]:
				_box(parent,Vector3(0,0,0.228*side),size,WHITE)
		return
	if id<=1:
		_orb(parent,Vector3.ZERO,Vector3.ONE*0.63,Color("f78035") if id==0 else Color("ff6368"))
		for i in 3:
			var seam=_band(parent,Vector3.ZERO,0.314,0.013,INK)
			if i==0:seam.rotation.x=PI/2
			if i==1:seam.rotation.z=PI/2
		for y in [-0.21,0.21]:
			_band(parent,UP*y,0.234,0.015,WHITE)
	else:
		# Foam lucky cat with headband, ears and whiskers.
		var col=GOLD if id==2 else Color("fff2d6")
		_orb(parent,Vector3.ZERO,Vector3(0.92,0.82,0.83),col)
		_band(parent,Vector3(0,-0.263,0),0.321,0.046,RED)
		for s in [-1,1]:
			_tube(parent,Vector3(0.255*s,0.34,0),0.158,0.322,col,0.018).rotation.z=-0.33*s
			_orb(parent,Vector3(0.15*s,0.026,0.388),Vector3(0.07,0.128,0.039),INK)
			_orb(parent,Vector3(0.252*s,-0.05,0.34),Vector3(0.12,0.052,0.038),RED)
		_orb(parent,Vector3(0,-0.023,0.407),Vector3(0.077,0.057,0.038),INK)

static func shadow(parent):
	var m=CylinderMesh.new()
	m.height=0.003
	m.top_radius=0.455
	m.bottom_radius=0.455
	m.radial_segments=32
	return _piece(parent,m,UP*0.012,Color("10153555"),true)

func _stations(sim):
	for item in sim.drops:
		var stand=Node3D.new()
		add_child(stand)
		stand.position=item.p
		var tone=sim.COLORS[item.kind]
		pickups.append(stand)
		var chip=Node3D.new()
		stand.add_child(chip)
		_band(stand,UP*0.029,0.57,0.033,tone)
		_band(stand,UP*0.026,0.47,0.017,INK)
		_box(chip,Vector3.ZERO,Vector3(0.72,0.72,0.14),INK).rotation.z=PI/4
		_box(chip,Vector3.ZERO,Vector3(0.63,0.63,0.155),tone).rotation.z=PI/4
		for side in [-1,1]:
			var label=Label3D.new()
			label.text=["速","力","盾"][item.kind]
			var font=SystemFont.new()
			font.font_names=["Microsoft YaHei UI","Noto Sans CJK SC","PingFang SC"]
			font.font_weight=900
			label.font=font
			label.pixel_size=0.0059
			label.font_size=64
			label.modulate=INK
			label.outline_size=0
			label.position.z=0.082*side
			label.rotation.y=0.0 if side==1 else PI
			chip.add_child(label)

static func same_view(a,b):
	return (a.base< -0.22)==(b.base< -0.22) or absf(a.base-b.base)<1.3

func spawn(b):
	var root=Node3D.new()
	add_child(root)
	actors.append(root)
	var model=Node3D.new() if b.dummy or b.prop else Avatar.new()
	root.add_child(model)
	if b.dummy:_post(model)
	elif b.prop:_prop(model,b.id)
	else:model.setup(b.id)
	shades.append(shadow(self))
	if not b.prop:
		auras.append(_band(self,Vector3.ZERO,0.491,0.021,GOLD))
	var ring
	if b.idx==0:
		ring=_band(self,Vector3.ZERO,0.62,0.047,GOLD)
		_band(ring,Vector3.ZERO,0.675,0.014,INK)
		var arrow=_tube(ring,Vector3(0,0.08,-0.83),0.152,0.315,GOLD,0.0)
		arrow.rotation.x=-PI*0.5
	rims.append(ring)

func update(sim,dt:float,win:=false):
	if pickups.is_empty():_stations(sim)
	var player=sim.bodies[0]
	for n in pickups.size():
		var stand=pickups[n]
		var item=sim.drops[n]
		stand.visible=(item.p.y<0)==(player.base< -0.22) and item.timer<=0
		var chip=stand.get_child(0)
		chip.position.y=1.0+0.125*sin(sim.time*3.0+n)
		var cam=get_viewport().get_camera_3d()
		chip.rotation.y=(cam.rotation.y if cam else 0.0)+0.34*sin(sim.time*1.75+n)
	for b in sim.bodies:
		var i=b.idx
		if i>=actors.size():break
		var root=actors[i]
		var model=root.get_child(0)
		root.visible=b.active and same_view(player,b)
		var g=shades[i]
		g.position=Vector3(b.p.x,b.base+0.023,b.p.z)
		g.rotation.x=-0.464 if sim.Campus.ramp(b.p) else 0.0
		g.visible=root.visible and not b.fall and b.holder<0 and sim.edge(b.p)<=0.0
		g.scale=Vector3.ONE*(0.66 if b.prop else 1.0)*clampf(1-(b.p.y-b.base)*0.17,0.52,1.0)
		if not b.prop:
			auras[i].visible=g.visible and b.buff_time>0
			if auras[i].visible:
				auras[i].position=g.position+UP*(0.21+0.135*sin(sim.time*5))
				auras[i].material_override.albedo_color=sim.COLORS[b.buff]
		if i==0:
			rims[i].position=g.position+UP*0.02
			rims[i].visible=g.visible
			rims[i].basis=g.basis*Basis(UP,atan2(-b.look.x,-b.look.z))
		if not b.active:continue
		root.position=b.p
		if b.prop:
			if b.holder>=0:
				model.rotation=Vector3.ZERO
				root.rotation.y=atan2(-b.face.x,-b.face.z)
			elif b.flat().length()>0.1:
				model.rotate(b.flat().normalized().cross(UP)*-1.0,b.flat().length()*dt/b.weight)
			continue
		var yaw=atan2(-b.face.x,-b.face.z)
		root.rotation.y=lerp_angle(root.rotation.y,yaw,1.0-exp(-30*dt)) if dt>0 else yaw
		if b.dummy:
			root.rotation.y=yaw+PI
			var tgt=0.0
			if b.action=="held":tgt=0.0
			if b.action=="bin":tgt=sin(b.age*24)*0.26
			if b.action in ["hit","bonk"]:tgt=-sin(b.age*15.0)*0.44
			if b.action=="air":tgt=-b.age*3.1
			if b.action=="down":tgt=-1.48
			model.rotation.x=lerp_angle(model.rotation.x,tgt,1-exp(-21*dt))
			model.rotation.z=lerp_angle(model.rotation.z,PI*0.5 if b.action=="held" else 0.0,1-exp(-30*dt))
			model.position.x=0.88 if b.action=="held" else 0.0
			model.position.z=0.0
			model.position.y=absf(sin(model.rotation.x))*0.45 if b.action!="held" else 0.0
		else:
			var action=b.action
			var age=b.age
			if action=="run" and sim.Campus.ramp(b.p):action="climb"
			if b.buff_time>sim.B.BUFF_SECONDS-0.36 and action in ["idle","run"]:
				action="boost"
				age=sim.B.BUFF_SECONDS-b.buff_time
			model.pose("win" if win and i==0 else action,age,b.flat().length(),dt,-INF if b.fall else b.base)
