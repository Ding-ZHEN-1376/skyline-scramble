extends RefCounted
## The ring uses metre units. This deterministic 60 Hz simulation owns contact,
## throws and ring-outs. Rendering, sound and hit-stop do not affect the rules.
const FWD := Vector3.FORWARD
const Roster = preload("res://play/roster.gd")
const UP := Vector3.UP
const LENGTH := {"punch":0.32,"kick":0.48,"dash":0.35,"grab":0.30,"throw":0.36,"hit":0.22,"rise":0.48}
const STRIKE := {"punch":0.12,"kick":0.22,"grab":0.15,"throw":0.13}
const PROP_POS := [Vector3(-4,0,2.3),Vector3(4,0,2.3),Vector3(-6.9,0,-3.7),Vector3(6.9,0,-3.7)]
const RADII := [0.32,0.32,0.43,0.43]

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
	func state(act:String):
		action=act
		age=0.0
		hit=false
	func free_to_move()->bool:
		return action in ["idle","run","jump","carry"]
	func height()->float:
		return weight if prop else 0.0
	func ground()->bool:
		return p.y <= height()+0.002 and v.y <= 0.01 and not fall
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
var rng := RandomNumberGenerator.new()
var pending := ""
var buffer := 0.0
var steer := Vector3.ZERO
var aim := FWD

func _init(selected:int,count:int,match_seed:int):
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
		var a=i*TAU/fighters
		b.p=Vector3(sin(a)*5.8,0,cos(a)*4.6)
		if training: b.p=Vector3(0,0,2.5 if i==0 else 0.7)
		b.face=FWD if i==0 else (-b.p.normalized() if not training else -FWD)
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
		bodies.append(b)

static func edge(p:Vector3)->float:
	var q=Vector2(absf(p.x)-8.0,absf(p.z)-6.0)
	return q.max(Vector2.ZERO).length()+minf(maxf(q.x,q.y),0.0)-2.0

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
		b.state("throw")
		return true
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

func _drop(b:Body,launch:bool):
	if b.carry<0:return
	var v=bodies[b.carry]
	v.holder=-1
	b.carry=-1
	if b.action=="carry": b.state("idle")
	var speed=16.5 if v.prop else 11.2
	if b.idx!=0: speed*=0.82
	if launch:
		v.p=b.p+b.face*0.78+UP*(1.64 if v.prop else 1.08)
		v.v=b.face*speed+UP*(2.1 if v.prop else 5.2)
		v.charge=0.75
		_credit(b,v,speed)
		event("throw",v,b.face,b.idx)
	else:
		v.p=b.p+b.face*0.88+UP*0.85
		v.v=b.face*2
	if not v.prop:
		v.down=0.85 if launch else 0.28
		v.stun=1.0 if launch else 0.5
	v.state("air")

func _knock(b:Body,v:Body,dir:Vector3,speed:float,lift:float,stun:float):
	if v.inv>0 or v.holder>=0 or v.fall:return
	if v.prop:
		v.v=dir*maxf(speed*1.65,9.0)+UP*maxf(lift,3.4)
		v.charge=0.66
		v.state("air")
		_credit(b,v,speed)
		event("hit",v,dir,b.idx)
		return
	if v.carry>=0: _drop(v,false)
	var mult=1.0 if b.idx==0 or v.idx!=0 else 0.84
	if not training:
		mult*=lerpf(0.68,1.0,clampf(time/22.0,0,1))+clampf((time-38)/65.0,0,0.85)
	v.stun=minf(1,v.stun+stun)
	var tumble=v.stun>=0.999 or v.action in ["down","air"] or lift>3.7
	if tumble:
		v.down=0.95 if not v.dummy else 0.57
		lift=maxf(3.65,lift)
		speed=maxf(6.7,speed)
		v.stun=1.0
	if v.dummy:
		speed*=0.65 if not tumble else 0.8
	v.v=dir*speed*mult+UP*lift
	v.face=-dir
	v.state("air" if tumble else "hit")
	v.inv=0.58 if tumble else 0.15
	v.charge=0
	_credit(b,v,speed*mult)
	event("heavy" if tumble or speed>=6 else "hit",v,dir,b.idx)

func _contact(b:Body):
	var key=b.action
	if key=="throw":
		_drop(b,true)
		b.hit=true
		return
	if key=="grab":
		var target=_aim_near(b,1.93,true)
		b.hit=true
		if target<0:return
		var v=bodies[target]
		if v.ground() and v.action!="dash" and (b.idx==0 or v.dummy or v.stun>0.23 or v.prop):
			_carry(b,v)
		return
	var r=1.92 if key=="punch" else (2.26 if key=="kick" else 1.49)
	for v in bodies:
		if v==b or not v.active or v.fall or v.inv>0 or v.holder>=0:continue
		var d=delta_xz(b,v)
		if d.length()>r or absf(v.p.y-b.p.y)>1.66: continue
		if d.normalized().dot(b.face)<0.17 and d.length()>0.63: continue
		var dir=(b.face*0.4+d.normalized()*0.6).normalized()
		match key:
			"punch":
				if b.chain==0:_knock(b,v,dir,7.5,4.2,0.46)
				else:_knock(b,v,dir,3.45,0.8,0.30)
			"kick":
				if b.flying_kick: _knock(b,v,dir,10.8,5.25,0.69)
				else:_knock(b,v,dir,7.25,2.9,0.56)
			"dash":
				_knock(b,v,dir,9.0,4.2,0.60)
				b.horiz(b.face*1.8)
		b.hit=true
	if key!="dash": b.hit=true

func _brain(b:Body,dt:float):
	b.think-=dt
	b.delay-=dt
	b.move=Vector3.ZERO
	if not b.free_to_move():return
	if b.carry>=0:
		var edge_dir=Vector3(signf(b.p.x),0,0) if absf(b.p.x)-2>absf(b.p.z) else Vector3(0,0,signf(b.p.z))
		if edge_dir==Vector3.ZERO:edge_dir=b.face
		b.look=edge_dir
		b.move=edge_dir
		if b.age>0.55 and (edge(b.p)>-4.7 or b.age>1.42):_begin(b,"grab")
		return
	if b.think<=0 or b.target<0 or not bodies[b.target].active:
		var best=999.0
		b.target=-1
		for i in fighters:
			var t=bodies[i]
			if t==b or not t.active or t.fall or t.holder>=0:continue
			var score=delta_xz(b,t).length()+rng.randf_range(-1.6,1.6)
			if t.stun>=0.5:score-=0.7
			if i==0 and fighters>2:score+=0.25
			if score<best:
				b.target=i
				best=score
		b.think=rng.randf_range(0.42,0.9)
		if rng.randf()<0.32:b.side*=-1.0
	if b.target<0:return
	var v=bodies[b.target]
	var offset=delta_xz(b,v)
	var d=offset.length()
	b.look=offset.normalized()
	var left=b.look.cross(UP)*b.side
	if edge(b.p)>-0.83:
		b.move=-(b.p*Vector3(1,0,1)).normalized()
	elif d>1.48:
		b.move=(b.look+left*0.17).normalized()
	else:
		b.move=(left*0.37-b.look*0.14)
	if b.delay>0 or b.age<0.025:return
	if d<=1.88:
		var a=rng.randf()
		if v.stun>=0.24 and a<0.43 and v.ground():_begin(b,"grab")
		elif a<0.67:_begin(b,"punch")
		else:_begin(b,"kick")
		b.delay=rng.randf_range(0.46,0.97)
	elif d>2.8 and d<4.7 and b.cd<=0 and edge(b.p+b.look*4.0)<-1 and rng.randf()<dt*1.15:
		_begin(b,"dash")
		b.delay=0.83

func _body_tick(b:Body,dt:float):
	b.age+=dt
	b.cd=maxf(0,b.cd-dt)
	b.inv=maxf(0,b.inv-dt)
	b.chain_time-=dt
	b.credit-=dt
	b.charge=maxf(0,b.charge-dt)
	if b.holder>=0:return
	if not b.prop and not b.fall:
		if b.action=="down" and b.age>=b.down:
			b.state("rise")
			b.inv=0.64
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
			if b.credit<2.8:b.stun=maxf(0,b.stun-0.18*dt)
			var speed=6.65 if b.idx==0 else 4.55
			if b.carry>=0:speed*=0.64
			var desired=b.move*speed
			b.horiz(b.flat().move_toward(desired,(44 if b.ground() else 16)*dt))
			if b.carry>=0: b.face=b.look
			elif b.move.length()>0.07:b.face=b.move.normalized()
			elif b.idx>0 and not b.dummy:b.face=b.look
			var next="jump" if not b.ground() else ("run" if b.flat().length()>0.16 else "idle")
			if b.carry<0 and b.action!=next:b.state(next)
		elif b.action in ["punch","grab","kick","throw"] and not b.flying_kick:
			b.horiz(b.flat().move_toward(Vector3.ZERO,10.0*dt))
		elif b.action in ["air","hit","down","rise"]:
			b.horiz(b.flat().move_toward(Vector3.ZERO,(13.8 if b.ground() else 1.7)*dt))
		if not b.hit and (b.action=="dash" or b.age>=STRIKE.get(b.action,999999.0)):
			_contact(b)
	if b.prop and b.ground():b.horiz(b.flat().move_toward(Vector3.ZERO,6.5*dt))
	var old=b.p
	b.v.y-=23.0*dt
	b.p+=b.v*dt
	if b.p.y<=b.height() and not b.fall:
		if edge(b.p)>0.1:
			b.fall=true
			_drop(b,false)
			b.state("air")
			event("out",b,b.face,b.last)
		else:
			if b.prop and b.v.y< -2.3:
				b.v.y*=-0.43
				b.horiz(b.flat()*0.71)
			else:
				if old.y>b.height() and b.v.y< -4:event("land",b)
				if b.action=="air" and not b.prop:b.state("down")
				if b.prop:b.state("idle")
				b.v.y=0
			b.p.y=b.height()
	if b.p.y< -2.2:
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
				if delta_xz(b,v).length()<1.0 and absf(b.p.y+b.height()-v.p.y-0.86)<1.37:
					_knock(bodies[b.last],v,b.flat().normalized(),8.9,4.35,0.7)
					b.charge=0
					b.v*=-0.2
					b.v.y=2.0
					break
		if b.prop or b.action in ["air","down"]:continue
		for j in range(b.idx+1,fighters):
			var v=bodies[j]
			if not v.active or v.holder>=0 or v.fall or v.action in ["air","down"] or absf(b.p.y-v.p.y)>1.3:continue
			var d=delta_xz(b,v)
			if d.length()>=0.88:continue
			var push=(d.normalized() if d.length()>0.0001 else Vector3.RIGHT)*(0.88-d.length())*0.5
			b.p-=push
			v.p+=push

func _respawn(b:Body):
	b.active=true
	b.fall=false
	b.v=Vector3.ZERO
	b.p=PROP_POS[b.id]+UP*b.height() if b.prop else Vector3(0,0,2.5 if b.idx==0 else 0.7)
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
		b.p=h.p+UP*(2.04+b.height()*0.54)+h.face*0.13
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
	if b.action in ["down","air"]:return "失衡中…"
	if b.carry>=0:return "转动鼠标瞄准   E  投掷"
	if edge(b.p)>-1.4:return "小心边缘！"
	var pick=_aim_near(b,1.93,true)
	if pick>=0 and bodies[pick].ground():
		return "E  捡起道具" if bodies[pick].prop else "E  抓举"
	if time>38 and not training:return "加时 · 击飞增强"
	return ""
