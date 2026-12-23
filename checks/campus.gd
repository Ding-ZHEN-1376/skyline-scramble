extends SceneTree
const Round=preload("res://play/round.gd")
const B=preload("res://play/balance.gd")
const STEP=1.0/60.0
var bad=0

func expect(value,why):
	if not value:
		bad+=1
		printerr("CHECK_FAILED ",why)

func advance(r,n):
	for i in n:r.tick(STEP)

func place(b,p):
	b.p=p
	b.base=p.y
	b.v=Vector3.ZERO
	b.state("idle")
	b.fall=false
	b.active=true
	b.stun=0.0
	b.wall_cd=0.0
	b.inv=0.0
	b.thrown=false

func _init():
	var r=Round.new(0,0,7)
	var p=r.bodies[0]
	var v=r.bodies[1]
	expect(r.rail_hp.size()==56,"panel count")
	for s in [-1,1]:
		place(p,Vector3(s*12.5,0,7))
		r.steer=Vector3.FORWARD
		advance(r,66)
		expect(p.base< -1.6 and p.base> -3.3 and p.ground(),"descend "+str(s))
		advance(r,62)
		expect(p.base== -5.0 and p.ground(),"lower landing")
		r.steer=Vector3.BACK
		advance(r,135)
		expect(p.base==0 and p.p.z>5.3 and p.ground(),"return to roof")
	place(p,Vector3(12.5,0,-7))
	r.steer=Vector3.BACK
	advance(r,60)
	expect(p.p.z< -5 and p.base==0,"closed end of stairs")
	r.steer=Vector3.ZERO
	place(p,Vector3(1.64,-5,3.3))
	place(v,Vector3(3.0,-5,3.3))
	p.look=Vector3.RIGHT
	r.aim=Vector3.RIGHT
	r.request("punch")
	advance(r,26)
	expect(r.hits==0 and p.p.x<2.4,"no attack through partition")
	place(p,Vector3(-1,0,0))
	place(v,Vector3(-1,-5,0))
	expect(r._aim_near(p,2.0,true)==-1,"no interaction across floors")
	for level in [0.0,-5.0]:
		for stage in 4:
			place(p,Vector3(0,level,-7))
			place(v,Vector3(0,level,-8.35))
			p.face=Vector3.FORWARD
			p.look=p.face
			r.aim=p.face
			r._carry(p,v)
			r._drop(p,true)
			advance(r,32)
			var id=r.board.panel_id(p.p,level,p.face)
			if stage<3:
				expect(not v.fall and v.active,"last intact rail stops throw")
				expect(is_equal_approx(r.rail_hp[id],maxf(0,(B.RAIL_HP-2*(stage+1))/float(B.RAIL_HP))),"impact wear")
			else:
				expect(v.fall,"throw through broken rail")
				advance(r,90)
				expect(v.active and not v.fall and v.base==0,"training respawn")
	place(p,Vector3(2.7,0,-4.2))
	place(v,Vector3(2.7,0,-5.5))
	p.face=Vector3.FORWARD
	r._carry(p,v)
	r._drop(p,true)
	advance(r,33)
	expect(v.action=="bin" and v.bin_index>=0,"caught in bin")
	advance(r,110)
	expect(v.bin_index==-1 and v.action!="bin","escape bin")
	place(p,Vector3(4.6,-5,4.8))
	place(v,Vector3(4.6,-5,6.1))
	p.face=Vector3.BACK
	r._carry(p,v)
	r._drop(p,true)
	advance(r,18)
	expect(r.broken.size()==1 and v.action=="bonk","throw through desk")
	place(p,Vector3.ZERO)
	place(v,Vector3(1,0,0))
	r._carry(p,v)
	advance(r,17)
	r.request("slam")
	advance(r,18)
	expect(v.action=="down" and v.down>=B.SLAM_DOWN and v.holder==-1,"ground slam")
	for i in 3:
		r.drops[i].timer=0
		place(p,r.drops[i].p)
		r.tick(STEP)
		expect(p.boost(i) and r.drops[i].timer>0,"boost "+str(i))
	place(p,Vector3(0,0,3))
	advance(r,ceili(B.BUFF_SECONDS*60)+2)
	expect(p.buff_time<=0,"boost expiry")
	place(v,Vector3(-1.8,0,-5.2))
	var can=r.bodies[r.fighters+6]
	p.face=Vector3.FORWARD
	place(p,Vector3(0,0,2.5))
	p.face=Vector3.FORWARD
	r._carry(p,can)
	r._drop(p,true)
	advance(r,36)
	expect(v.stun>0 and can.charge==0,"pressure blast nearby")
	expect(r.collapse==0,"no training overtime")
	var duel=Round.new(4,1,90)
	duel.time=B.BREAK_AT+0.1
	duel.tick(STEP)
	expect(duel.rail_hp.count(0.0)==14,"first alternating break")
	# Both stairwells must be traversable by AI starting in a classroom.
	for s in [-1,1]:
		var t=Round.new(2,1,39)
		place(t.bodies[1],Vector3(s*5.6,-5,-6.3))
		place(t.bodies[0],Vector3(0,0,6.4))
		var reached=false
		for n in 1200:
			t.tick(STEP)
			if t.bodies[1].base==0 and t.bodies[1].p.distance_to(t.bodies[0].p)<3:
				reached=true
				break
		expect(reached,"classroom to roof "+str(s)+" "+str(t.bodies[1].p))
	print("CAMPUS_PASS" if bad==0 else "CAMPUS_FAILED "+str(bad))
	quit(bad)
