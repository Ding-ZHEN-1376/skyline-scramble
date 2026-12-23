extends RefCounted
## The campus uses metre units. This deterministic 60 Hz simulation owns contact,
## throws and ring-outs. Rendering, sound and hit-stop do not affect the rules.
const FWD := Vector3.FORWARD
const Roster = preload("res://play/roster.gd")
const B=preload("res://play/balance.gd")
const Campus=preload("res://play/campus.gd")
static var board: Campus
const UP := Vector3.UP
const LENGTH := {"slam":0.48,"bonk":0.4,"punch":0.32,"kick":0.48,"dash":0.35,"grab":0.30,"throw":0.36,"hit":0.22,"rise":0.48}
const STRIKE := {"slam":0.23,"punch":0.12,"kick":0.22,"grab":0.15,"throw":0.13}
const PROP_POS := [
	Vector3(-4,0,2.3),Vector3(4,0,2.3),Vector3(-6.9,0,-3.7),Vector3(6.9,0,-3.7),
	Vector3(-4.2,0,5.5),Vector3(-5.8,-5,-5),Vector3(4.3,0,5.6),Vector3(5.8,-5,5),
	Vector3(-6,-5,4.8),Vector3(6,-5,-4.8)]
const RADII := [0.32,0.32,0.43,0.43,0.39,0.39,0.44,0.44,0.39,0.44]
const ITEMS := ["篮球","篮球","招财猫","招财猫","重书包","重书包","气压罐","气压罐","重书包","气压罐"]
const SPAWNS := [Vector3(0,0,6.2),Vector3(-4,0,-6.4),Vector3(5.4,-5,-6.1),Vector3(-5.3,-5,6.1),Vector3(8.6,0,0)]
const BOOSTS := ["疾跑","强力","护盾"]
const COLORS := [Color("59ffe1"),Color("ff725c"),Color("78b4ff")]
const DROPS := [Vector3(-5.4,0,0), Vector3(0,0,-6.4), Vector3(6,0,3.5),
	Vector3(0,-5,-6.4), Vector3(-6,-5,0), Vector3(6,-5,0)]

class Body:
	var idx := 0
	var id := 0
	var prop := false
	var dummy := false
	var p := Vector3.ZERO
	var v := Vector3.ZERO
	var face := Vector3.FORWARD
	var look := Vector3.FORWARD
	var move := Vector3.ZERO
	var action := "idle"
	var age := 0.0
	var active := true
	var fall := false
	var carry := -1
	var holder := -1
	var last := -1
	var credit := 0.0
	var hit := false
	var flying_kick := false
	var down := 0.0
	var inv := 0.0
	var stun := 0.0
	var cd := 0.0
	var chain := 0
	var chain_time := 0.0
	var target := -1
	var think := 0.0
	var delay := 0.0
	var side := 0.0
	var weight := 0.0
	var ready_again := 0.0
	var charge := 0.0
	var base := 0.0
	var waypoint := Vector3.ZERO
	var next_path := 0.0
	var pickup := -1
	var buff := -1
	var buff_time := 0.0
	var bin_index := -1
	var wall_cd := 0.0
	var thrown := false
	func walking_plane() -> Vector3:
		return Vector3(p.x,base,p.z)
	func boost(kind:int) -> bool:
		return buff==kind and buff_time>0.0
	func state(act:String):
		action=act
		age=0.0
		hit=false
	func free_to_move()->bool:
		return action in ["idle","run","jump","carry"]
	func height()->float:
		return weight if prop else 0.0
	func ground()->bool:
		return p.y <= base+height()+0.002 and v.y <= 0.01 and not fall
	func flat()->Vector3:
		return Vector3(v.x,0,v.z)
	func horiz(vel:Vector3):
		v.x=vel.x
		v.z=vel.z

var bodies:Array[Body]=[]
var fighters := 0
var time := 0.0
var kos := 0
var rank := 0
var finished := false
var training := false
var combo := 0
var hits := 0
var power := 0.0
var streak := 0.0
var events:Array=[]
var broken:Dictionary={}
var rail_hp:Array=[]
var drops:Array=[]
var collapse:=0
var notice:=""
var note_time:=0.0
var rng := RandomNumberGenerator.new()
var pending := ""
var buffer := 0.0
var steer := Vector3.ZERO
var aim := FWD

func _init(selected:int,count:int,match_seed:int):
	if board==null:board=Campus.new()
	rail_hp.resize(board.panels.size())
	rail_hp.fill(1.0)
	for i in DROPS.size():
		drops.append({"p":DROPS[i],"kind":i%3,"timer":0.0})
	training=count==0
	rng.seed=match_seed
	var options=range(Roster.NAMES.size())
	options.erase(selected)
	fighters=maxi(count+1,2)
	for i in fighters:
		var b=Body.new()
		b.idx=i
		b.id=selected if i==0 else options.pop_at(rng.randi_range(0,options.size()-1))
		b.dummy=training and i==1
		b.p=SPAWNS[i]
		b.base=b.p.y
		b.waypoint=b.p
		if training: b.p=Vector3(0,0,2.5 if i==0 else 0.7)
		b.face=FWD if i==0 else (-(b.p*Vector3(1,0,1)).normalized() if not training else -FWD)
		b.look=b.face
		b.side=1 if rng.randf()>0.5 else -1
		b.delay=rng.randf_range(0.3,1.1)
		bodies.append(b)
	for i in PROP_POS.size():
		var b=Body.new()
		b.idx=fighters+i
		b.id=i
		b.prop=true
		b.weight=RADII[i]
		b.p=PROP_POS[i]+UP*b.weight
		b.base=PROP_POS[i].y
		bodies.append(b)

static func edge(p:Vector3)->float:
	return maxf(absf(p.x)-16.0,absf(p.z)-12.0)

static func delta_xz(a:Body,b:Body)->Vector3:
	return (b.p-a.p)*Vector3(1,0,1)

func living()->Array[int]:
	var ids:Array[int]=[]
	for i in fighters:
		var b=bodies[i]
		if b.active and not b.dummy: ids.append(b.id)
	return ids

func event(key:String,b:Body,dir:=Vector3.ZERO,source:=-1):
	events.append([key,b.idx,b.p,dir,source])

func request(action:String):
	pending=action
	buffer=0.19

func _aim_near(b:Body,radius:float,objects:bool)->int:
	var best=99.0
	var target=-1
	for v in bodies:
		if v==b or not v.active or v.fall or v.holder>=0 or v.inv>0 or (v.prop and not objects): continue
		var d=delta_xz(b,v)
		if d.length()>radius or absf(v.p.y-b.p.y)>1.75: continue
		var forward=d.normalized().dot(b.look)
		if forward< -0.20 and d.length()>1.4: continue
		if v.action=="bin" or not board.clear(b.p,v.p,b.base,broken):continue
		var score=d.length()-0.5*forward+(0.28 if v.prop else 0.0)
		if score<best:
			best=score
			target=v.idx
	return target

func _begin(b:Body,key:String)->bool:
	if key=="" or not b.free_to_move() or b.fall: return false
	if key=="jump":
		if not b.ground() or b.carry>=0: return false
		b.v.y=7.9
		b.state("jump")
		event("jump",b)
		return true
	if b.carry>=0:
		if b.age<0.22: return false
		b.face=b.look
		b.state("slam" if key=="slam" and not bodies[b.carry].prop else "throw")
		return true
	if key=="slam":return false
	if key=="dash" and (b.cd>0 or not b.ground()): return false
	if key=="grab" and not b.ground(): return false
	var target=_aim_near(b,2.9 if key!="grab" else 2.1,key=="grab")
	b.face=b.move.normalized() if key=="dash" and b.move.length()>0.1 else b.look
	if key=="dash" and b.move.length()>0.1:target=-1
	if target>=0:
		b.face=delta_xz(b,bodies[target]).normalized()
	if b.face.length_squared()<0.1: b.face=FWD
	b.state(key)
	b.flying_kick=key=="kick" and not b.ground()
	if key=="dash":
		b.cd=2.1
		b.horiz(b.face*12.0)
		event("dash",b,b.face)
	elif key=="punch":
		b.chain=(b.chain+1)%3 if b.chain_time>0 else 1
		b.chain_time=0.61
		b.horiz(b.face*3.4)
	else:
		b.horiz(b.face*(7.7 if b.flying_kick else 2.6))
	if key!="grab": event("swing",b,b.face)
	return true

func _carry(b:Body,v:Body):
	if v.carry>=0: _drop(v,false)
	b.carry=v.idx
	v.holder=b.idx
	b.state("carry")
	v.state("held")
	v.v=Vector3.ZERO
	v.charge=0
	v.thrown=false
	b.v=Vector3.ZERO
	event("grab",v,b.face,b.idx)

func _credit(b:Body,v:Body,speed:float):
	v.last=b.idx
	v.credit=4
	if training and b.idx==0 and v.dummy:
		combo+=1
		hits+=1
		streak=1.55
		power=speed

func launch_velocity(b:Body,prop:Body) -> Vector3:
	var speed=B.PROP_SPEED if prop.prop else B.THROW_SPEED
	if prop.prop and prop.id in [4,5,8]:speed*=0.78
	if b.idx!=0:speed*=B.AI_THROW
	if b.boost(1):speed*=B.POWER_BOOST
	if prop.boost(2):speed*=B.GUARD_SCALE
	return b.face*speed+UP*(2.1 if prop.prop else B.THROW_LIFT)

func _drop(b:Body,launch:bool):
	if b.carry<0:return
	var v=bodies[b.carry]
	v.holder=-1
	b.carry=-1
	if b.action=="carry":b.state("idle")
	v.base=b.base
	v.thrown=launch
	v.wall_cd=0
	# Start inside the thrower's collision footprint; resolve the short
	# release sweep as well so a nearby wall or rail cannot be bypassed.
	v.p=b.p+UP*(1.64 if v.prop else 1.08)
	var origin=v.p
	v.p+=b.face*(0.95 if b.action=="slam" else 0.78)
	if launch and b.action=="slam":
		v.p.y=b.base+0.06
		v.v=b.face*1.8-UP*4
		v.down=B.SLAM_DOWN
		v.stun=1.0
		v.inv=B.DOWN_INV
		_credit(b,v,4)
		event("slam",v,b.face,b.idx)
	elif launch:
		v.v=launch_velocity(b,v)
		v.charge=0.95
		_credit(b,v,v.flat().length())
		event("throw",v,b.face,b.idx)
	else:
		v.v=b.face*2
	if not v.prop and b.action!="slam":
		v.down=B.THROW_DOWN if launch else 0.28
		v.stun=1.0 if launch else 0.5
	v.state("air")
	_environment(v,origin)

func _strike(b:Body,v:Body,dir:Vector3,force:Vector3):
	_knock(b,v,dir,force.x,force.y,force.z)

func _knock(b:Body,v:Body,dir:Vector3,speed:float,lift:float,stun:float):
	if v.action=="bin" or v.inv>0 or v.holder>=0 or v.fall:return
	if v.prop:
		v.v=dir*maxf(speed*1.65,9.0)+UP*maxf(lift,3.4)
		v.charge=0.66
		v.state("air")
		_credit(b,v,speed)
		event("hit",v,dir,b.idx)
		return
	if v.carry>=0: _drop(v,false)
	var mult=B.knockback(time,training)
	if b.boost(1):
		mult*=B.POWER_BOOST
		stun*=1.25
	if v.boost(2):
		mult*=B.GUARD_SCALE
		stun*=B.GUARD_SCALE
		lift*=0.7
	v.stun=minf(1,v.stun+stun)
	var tumble=v.stun>=0.999 or v.action in ["down","air"] or lift>3.7
	if tumble:
		v.down=B.DOWN_TIME if not v.dummy else 0.57
		lift=maxf(3.65,lift)
		speed=maxf(B.TUMBLE_SPEED,speed)
		v.stun=1.0
	if v.dummy:
		speed*=0.65 if not tumble else 0.8
	v.v=dir*speed*mult+UP*lift
	v.face=-dir
	v.state("air" if tumble else "hit")
	v.inv=B.DOWN_INV if tumble else 0.15
	v.charge=0
	_credit(b,v,speed*mult)
	event("heavy" if tumble or speed>=6 else "hit",v,dir,b.idx)

func _contact(b:Body):
	var key=b.action
	if key in ["throw","slam"]:
		_drop(b,true)
		b.hit=true
		return
	if key=="grab":
		var target=_aim_near(b,1.93,true)
		b.hit=true
		if target<0:return
		var v=bodies[target]
		if v.ground() and v.action!="dash" and (b.idx==0 or v.dummy or v.stun>=B.GRAB_STUN or v.prop):
			_carry(b,v)
		return
	var r=1.92 if key=="punch" else (2.26 if key=="kick" else 1.49)
	for v in bodies:
		if v==b or not v.active or v.fall or v.inv>0 or v.holder>=0:continue
		var d=delta_xz(b,v)
		if d.length()>r or absf(v.p.y-b.p.y)>1.66: continue
		if not board.clear(b.p,v.p,b.base,broken):continue
		if d.normalized().dot(b.face)<0.17 and d.length()>0.63: continue
		var dir=(b.face*0.4+d.normalized()*0.6).normalized()
		match key:
			"punch":
				_strike(b,v,dir,B.FINISHER if b.chain==0 else B.PUNCH)
			"kick":
				_strike(b,v,dir,B.AIR_KICK if b.flying_kick else B.KICK)
			"dash":
				_strike(b,v,dir,B.DASH)
				b.horiz(b.face*1.8)
		b.hit=true
	if not b.hit and key!="dash" and edge(b.p)>-r:
		var normal=_edge_dir(b.p)
		var id=board.panel_id(b.p,b.base,normal)
		if b.face.dot(normal)>0.55 and rail_hp[id]>0 and (key!="punch" or b.chain==0):
			_damage_panel(id,1,b)
			b.hit=true
	if key!="dash": b.hit=true

static func _edge_dir(p:Vector3) -> Vector3:
	if absf(p.x)-16>absf(p.z)-12:return Vector3.LEFT if p.x<0 else Vector3.RIGHT
	return Vector3.FORWARD if p.z<0 else Vector3.BACK

func _brain(b:Body,dt:float):
	b.think-=dt
	b.delay-=dt
	b.next_path-=dt
	b.move=Vector3.ZERO
	if not b.free_to_move():return
	if b.carry>=0:
		var normal=_edge_dir(b.p)
		b.look=normal
		b.move=normal
		if b.age>0.42 and (edge(b.p)>-5.4 or b.age>1.45):
			_begin(b,"slam" if edge(b.p)<-7 and rng.randf()<0.35 else "grab")
		return
	if b.think<=0 or b.target<0 or not bodies[b.target].active:
		var best=999.0
		b.target=-1
		b.pickup=-1
		for i in fighters:
			var t=bodies[i]
			if t==b or not t.active or t.fall or t.holder>=0 or t.action=="bin":continue
			var score=delta_xz(b,t).length()+absf(t.base-b.base)*2.5+rng.randf_range(-1.5,1.5)
			if t.stun>=0.5:score-=0.7
			if score<best:
				best=score
				b.target=i
		if best>4.5 and b.buff_time<=0 and time<B.BREAK_AT:
			var near=7.5
			for n in drops.size():
				var drop=drops[n]
				if drop.timer>0 or absf(drop.p.y-b.base)>0.7:continue
				var d=b.p.distance_to(drop.p)
				if d<near and board.clear(b.p,drop.p,b.base,broken,0.42):
					near=d
					b.pickup=n
		b.think=rng.randf_range(0.6,1.15)
		b.next_path=0
		if rng.randf()<0.32:b.side*=-1.0
	if b.target<0:return
	var v=bodies[b.target]
	var offset=delta_xz(b,v)
	var d=offset.length()
	if b.pickup>=0 and drops[b.pickup].timer<=0 and d>3.0:
		b.move=((drops[b.pickup].p-b.p)*Vector3(1,0,1)).normalized()
		b.look=b.move
		return
	if b.next_path<=0:
		b.waypoint=board.waypoint(b.walking_plane(),v.walking_plane(),broken)
		b.next_path=rng.randf_range(0.22,0.33)
	var route=(b.waypoint-b.p)*Vector3(1,0,1)
	if d>4.8 or absf(v.base-b.base)>1.45 or not board.clear(b.p,v.p,b.base,broken,0.35):
		if route.length()<0.36:b.next_path=0.0
		b.move=route.normalized()
		b.look=b.move
		return
	b.look=offset.normalized()
	var left=b.look.cross(UP)*b.side
	if edge(b.p)>-0.83:
		b.move=-_edge_dir(b.p)
	elif d>1.48:
		b.move=(b.look+left*0.15).normalized()
	else:
		b.move=(left*0.37-b.look*0.14)
	if b.delay>0 or b.age<0.025:return
	if d<=1.88:
		var a=rng.randf()
		if v.stun>=B.GRAB_STUN and a<0.48 and v.ground():_begin(b,"grab")
		elif a<0.62:_begin(b,"punch")
		else:_begin(b,"kick")
		b.delay=rng.randf_range(0.38,0.81)
	elif d>2.8 and d<4.7 and b.cd<=0 and edge(b.p+b.look*4.0)<-1 and rng.randf()<dt*1.15:
		_begin(b,"dash")
		b.delay=0.83

func _damage_panel(id:int,amount:int,b:Body):
	if amount<=0 or rail_hp[id]<=0:return
	rail_hp[id]=maxf(0,roundi(rail_hp[id]*B.RAIL_HP)-amount)/float(B.RAIL_HP)
	var panel=board.panels[id]
	var smash=rail_hp[id]<=0
	events.append(["break" if smash else "rail",b.idx,panel.center+UP*0.88,panel.normal,b.last])
	if b.idx==0 or b.last==0:
		_notify("护栏破裂！再投一次" if smash else "护栏耐久  %d / %d" % [roundi(rail_hp[id]*B.RAIL_HP),B.RAIL_HP])

func _notify(text:String):
	notice=text
	note_time=1.25

func _bonk(b:Body,normal:Vector3,speed:float):
	if b.wall_cd>0:return
	b.wall_cd=0.28
	b.charge=0
	b.horiz(normal*minf(5.4,speed*0.39))
	b.v.y=2.15
	if not b.prop:
		if b.carry>=0:_drop(b,false)
		b.stun=minf(1,b.stun+B.BONK_STUN)
		b.state("bonk")
		b.down=maxf(b.down,B.DOWN_TIME)
		b.inv=maxf(b.inv,0.38)
	event("bonk",b,normal,b.last)

func _outside(b:Body):
	b.fall=true
	_drop(b,false)
	b.state("air")
	event("out",b,b.face,b.last)

func _store_in_bin(b:Body,id:int,center:Vector2) -> bool:
	for i in fighters:
		if bodies[i].bin_index==id:return false
	b.p=Vector3(center.x,b.base,center.y)
	b.v=Vector3.ZERO
	b.state("bin")
	b.bin_index=id
	b.charge=0
	b.thrown=false
	b.stun=1.0
	b.inv=B.BIN_TIME
	event("bin",b,b.face,b.last)
	if b.idx==0 or b.last==0:_notify("正中垃圾桶！")
	return true

func _blast(b:Body):
	if not b.prop or b.id not in [6,7,9] or b.charge<=0 or b.last<0:return
	b.charge=0
	event("blast",b,UP,b.last)
	for i in fighters:
		var other=bodies[i]
		if not other.active or other.fall or absf(other.base-b.base)>1.3:continue
		var dir=delta_xz(b,other)
		if dir.length()>3.35 or not board.clear(b.p,other.p,b.base,broken,0.0):continue
		_knock(bodies[b.last],other,dir.normalized(),10.9,4.4,0.72)

func _environment(b:Body,old:Vector3):
	if b.fall or b.holder>=0 or b.action=="bin":return
	var radius=b.weight if b.prop else 0.38
	var force=b.thrown or b.charge>0 or b.action in ["hit","air","dash"]
	if edge(b.p)>-radius:
		for side in [Vector3.RIGHT*signf(b.p.x),Vector3.BACK*signf(b.p.z)]:
			var along=b.p.dot(side)-(16 if side.x!=0 else 12)
			if along<=-radius:continue
			var panel=board.panel_id(b.p,b.base,side)
			if rail_hp[panel]<=0:
				if along>0.04:
					_outside(b)
					return
				continue
			b.p-=side*(along+radius)
			var speed=b.v.dot(side)
			if speed>0:b.v-=side*speed
			if force and speed>=B.BONK_SPEED and b.wall_cd<=0:
				_damage_panel(panel,B.rail_damage(speed,b.thrown or b.charge>0),b)
				_blast(b)
				_bonk(b,-side,speed)
	var previous=Campus.plane(old)
	for id in board.nearby(b.p,b.base):
		if broken.has(id):continue
		var block=board.blocks[id]
		var rect:Rect2=block.rect
		var box=rect.grow(radius)
		var pos=Campus.plane(b.p)
		if not box.has_point(pos):continue
		if block.kind=="bin" and b.thrown and not b.prop and _store_in_bin(b,id,rect.get_center()):return
		var normal=Vector3.ZERO
		# Entry face, with a nearest-side fallback for pushed or released bodies.
		var dist=Vector4(pos.x-box.position.x,box.end.x-pos.x,pos.y-box.position.y,box.end.y-pos.y)
		var axis=dist.min_axis_index()
		if previous.x<=box.position.x:axis=0
		elif previous.x>=box.end.x:axis=1
		elif previous.y<=box.position.y:axis=2
		elif previous.y>=box.end.y:axis=3
		normal=[Vector3.LEFT,Vector3.RIGHT,Vector3.FORWARD,Vector3.BACK][axis]
		var speed=-b.v.dot(normal)
		if force and block.kind=="desk" and speed>=B.BONK_SPEED:
			broken[id]=true
			events.append(["desk",b.idx,Vector3(rect.get_center().x,b.base+0.6,rect.get_center().y),-normal,b.last])
			_blast(b)
			_bonk(b,normal,speed)
			continue
		b.p+=normal*(dist[axis]+0.001)
		if speed>0:b.v+=normal*speed
		if force and speed>=B.BONK_SPEED:
			_blast(b)
			_bonk(b,normal,speed)
	b.base=Campus.floor_at(b.p,b.base)

func _collect(b:Body):
	if b.dummy or b.fall or not b.free_to_move():return
	for item in drops:
		if item.timer>0 or b.p.distance_squared_to(item.p)>1.15:continue
		item.timer=B.PICKUP_RESPAWN
		b.buff=item.kind
		b.buff_time=B.BUFF_SECONDS
		b.pickup=-1
		event("boost",b)
		if b.idx==0:_notify(["疾跑 · 移动加速","强力 · 提升击退","护盾 · 减少失衡和击退"][b.buff])
		return

func _body_tick(b:Body,dt:float):
	b.age+=dt
	b.buff_time=maxf(0,b.buff_time-dt)
	b.wall_cd=maxf(0,b.wall_cd-dt)
	if b.action=="bin":
		if b.age<B.BIN_TIME:return
		b.bin_index=-1
		b.v=UP*5.4
		b.p+=Vector3(-signf(b.p.x),0,0)*1.16
		b.state("rise")
		b.inv=B.RISE_INV
		b.stun=0
		return
	if b.action=="bonk" and b.age>=0.4 and b.stun>=0.99:
		b.state("down")
	b.cd=maxf(0,b.cd-dt)
	b.inv=maxf(0,b.inv-dt)
	b.chain_time-=dt
	b.credit-=dt
	b.charge=maxf(0,b.charge-dt)
	if b.holder>=0:return
	if not b.prop and not b.fall:
		if b.action=="down" and b.age>=b.down:
			b.state("rise")
			b.inv=B.RISE_INV
			b.stun=0
		if b.age>=LENGTH.get(b.action,999999.0):
			b.state("idle" if b.ground() else "jump")
		if b.action=="carry" and b.age>2.65 and not bodies[b.carry].prop:
			_drop(b,false)
			b.state("hit")
		if b.idx==0:
			b.move=steer
			b.look=aim
			if buffer>0 and _begin(b,pending):
				buffer=0
				pending=""
		elif not b.dummy:
			_brain(b,dt)
		if b.free_to_move():
			if b.credit<2.8:b.stun=maxf(0,b.stun-B.STUN_RECOVERY*dt)
			var speed=6.65 if b.idx==0 else 4.55
			if b.boost(0):speed*=B.SPEED_BOOST
			if b.carry>=0:speed*=0.64
			var desired=b.move*speed
			b.horiz(b.flat().move_toward(desired,(44 if b.ground() else 16)*dt))
			if b.carry>=0: b.face=b.look
			elif b.move.length()>0.07:b.face=b.move.normalized()
			elif b.idx>0 and not b.dummy:b.face=b.look
			var next="jump" if not b.ground() else ("run" if b.flat().length()>0.16 else "idle")
			if b.carry<0 and b.action!=next:b.state(next)
		elif b.action in ["punch","grab","kick","throw","slam"] and not b.flying_kick:
			b.horiz(b.flat().move_toward(Vector3.ZERO,10.0*dt))
		elif b.action in ["air","hit","down","rise"]:
			b.horiz(b.flat().move_toward(Vector3.ZERO,(13.8 if b.ground() else 1.7)*dt))
		if not b.hit and (b.action=="dash" or b.age>=STRIKE.get(b.action,999999.0)):
			_contact(b)
	if b.prop and b.ground():b.horiz(b.flat().move_toward(Vector3.ZERO,6.5*dt))
	var old=b.p
	var grounded=b.ground()
	b.v.y-=23.0*dt
	b.p+=b.v*dt
	_environment(b,old)
	if b.action=="bin":return
	if grounded and not b.fall:b.p.y=b.base+b.height()
	if b.p.y<=b.base+b.height() and not b.fall:
		if b.prop and b.v.y< -2.3:
			_blast(b)
			b.v.y*=-0.43
			b.horiz(b.flat()*0.71)
		else:
			if old.y>b.base+b.height() and b.v.y< -4:event("land",b)
			if b.action=="air" and not b.prop:b.state("down")
			if b.prop:b.state("idle")
			b.v.y=0
		b.thrown=false
		b.p.y=b.base+b.height()
	if not b.prop and b.ground():_collect(b)
	if b.fall and b.p.y< b.base-2.2:
		b.active=false
		b.ready_again=0.8 if training else 3.0
		if not training and not b.prop:
			if b.last==0 and b.credit>0:kos+=1
			if b.idx==0:rank=living().size()+1

func _collide():
	for b in bodies:
		if not b.active or b.holder>=0 or b.fall:continue
		if b.charge>0 and b.flat().length()>4:
			for i in fighters:
				var v=bodies[i]
				if not v.active or v==b or v.idx==b.last or v.fall or v.holder>=0 or v.inv>0:continue
				if b.last>=0 and delta_xz(b,v).length()<1.0 and absf(b.p.y+b.height()-v.p.y-0.86)<1.37:
					if not board.clear(b.p,v.p,b.base,broken,0.02):continue
					if b.prop and b.id in [6,7,9]:_blast(b)
					else:_strike(bodies[b.last],v,b.flat().normalized(),B.PROJECTILE*(1.24 if b.prop and b.id in [4,5,8] else 1.0))
					b.charge=0
					b.v*=-0.2
					b.v.y=2.0
					break
		if b.prop or b.action in ["air","down","bin"]:continue
		for j in range(b.idx+1,fighters):
			var v=bodies[j]
			if not v.active or v.holder>=0 or v.fall or v.action in ["air","down","bin"] or absf(b.p.y-v.p.y)>1.3:continue
			var d=delta_xz(b,v)
			if d.length()>=0.88:continue
			var push=(d.normalized() if d.length()>0.0001 else Vector3.RIGHT)*(0.88-d.length())*0.5
			var p=b.p
			var q=v.p
			b.p-=push
			v.p+=push
			_environment(b,p)
			_environment(v,q)

func _respawn(b:Body):
	b.active=true
	b.fall=false
	b.v=Vector3.ZERO
	b.p=PROP_POS[b.id]+UP*b.height() if b.prop else Vector3(0,0,2.5 if b.idx==0 else 0.7)
	b.base=PROP_POS[b.id].y if b.prop else 0.0
	b.thrown=false
	b.face=FWD if b.idx==0 else -FWD
	b.stun=0
	b.last=-1
	b.charge=0
	b.inv=0.0
	b.state("idle")
	event("return",b)

func tick(dt:float):
	events.clear()
	if finished:return
	time+=dt
	note_time-=dt
	for item in drops:
		if item.timer>0:item.timer-=dt
	if not training and time>=B.BREAK_AT:
		# Alternating sections open first; the last supports go after 18 s.
		var stage=mini(4,1+floori((time-B.BREAK_AT)/6))
		if stage>collapse:
			for i in rail_hp.size():
				if i%4==collapse:rail_hp[i]=0.0
			collapse=stage
			_notify("加时 · 护栏逐段脱落！")
	streak-=dt
	if streak<=0:combo=0
	for b in bodies:
		if not b.active:
			if training or b.prop:
				b.ready_again-=dt
				if b.ready_again<=0:_respawn(b)
			continue
		_body_tick(b,dt)
	_collide()
	for b in bodies:
		if b.holder<0:continue
		var h=bodies[b.holder]
		b.base=h.base
		var slam=smoothstep(0.075,0.23,h.age) if h.action=="slam" else 0.0
		b.p=h.p+UP*lerpf(2.04+b.height()*0.54,0.32,slam)+h.face*lerpf(0.13,0.95,slam)
		b.face=h.face
		b.v=Vector3.ZERO
	buffer-=dt
	if not training:
		if rank>0 or living().size()<=1:
			if rank==0:rank=1
			finished=true

func hint()->String:
	var b=bodies[0]
	if b.holder>=0:return "被举起了！"
	if b.fall or not b.active:return "出界！"
	if b.action=="bin":return "被装进垃圾桶了！"
	if b.action in ["down","air","bonk"]:return "失衡中…"
	if b.carry>=0:
		var held=bodies[b.carry]
		if held.prop:return ITEMS[held.id]+"   ·   E 投掷"+("   落地震开周围" if held.id in [6,7,9] else "")
		return "E  投掷     /     右键  摔地"
	if note_time>0:return notice
	if edge(b.p)>-1.8:
		var id=board.panel_id(b.p,b.base,_edge_dir(b.p))
		return "护栏耐久  %d / %d   ·   踢击可拆除" % [roundi(rail_hp[id]*B.RAIL_HP),B.RAIL_HP] if rail_hp[id]>0 else "护栏缺口！小心出界"
	if Campus.ramp(b.p):return "沿楼梯通往天台或教学楼"
	var pick=_aim_near(b,1.93,true)
	if pick>=0 and bodies[pick].ground():
		return "E  拾取"+ITEMS[bodies[pick].id] if bodies[pick].prop else "E  抓举"
	if not training and time>=B.BREAK_AT-5.0 and time<B.BREAK_AT:return "注意 · 护栏即将逐段脱落"
	if not training and time>B.PRESSURE_AT:return "加时 · 击飞增强"
	return ""
