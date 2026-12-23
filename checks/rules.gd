extends SceneTree
const Round=preload("res://play/round.gd")
const STEP=1.0/60
var bad:=0
func check(y:bool,why:String):
	if not y:
		print("FAIL ",why)
		bad+=1
func sim(r,n:int):
	for i in n:r.tick(STEP)
func _init():
	var r=Round.new(1,0,38)
	for id in 10:
		for count in range(1,5):
			var roster=Round.new(id,count,1729+id*count)
			var seen=[]
			for avatar in roster.living():
				check(avatar>=0 and avatar<10 and avatar not in seen,"unique AI")
				seen.append(avatar)
			check(roster.bodies[0].id==id and seen.size()==count+1,"selection")
	r.request("punch")
	sim(r,10)
	check(r.hits==1 and r.combo==1,"first punch")
	r.request("punch")
	sim(r,20)
	check(r.hits==2,"chain punches")
	r=Round.new(1,0,42)
	r.request("grab")
	sim(r,26)
	check(r.bodies[0].carry==1 and r.bodies[1].holder==0,"hold dummy")
	r.request("grab")
	sim(r,24)
	check(r.bodies[0].carry<0 and r.bodies[1].p.z< -1,"throw")
	sim(r,161)
	check(r.bodies[1].active,"training dummy respawn")
	r=Round.new(3,0,79)
	r.bodies[0].p=Vector3(-4,0,3.4)
	r.request("grab")
	sim(r,30)
	check(r.bodies[0].carry==2,"pickup")
	r.request("punch")
	sim(r,21)
	check(r.bodies[2].v.z< -5,"ball launch")
	for num in range(1,5):
		var endtime=0.0
		var ok=0
		var wins=0
		var longest=0.0
		for k in 18:
			r=Round.new(k%10,num,271+k)
			check(r.living().size()==num+1,"roster")
			# Use the same observation window as the moving-player test.
			# The school has twice the floors and five-hit rail sections.
			for i in 180*60:
				if i%35==0:r.request("kick")
				r.tick(STEP)
				if r.finished:break
			if r.finished:
				ok+=1
				if r.rank==1:wins+=1
			endtime+=r.time
			longest=maxf(longest,r.time)
		print("AI ",num,": finished ",ok,"/18, mean ",snapped(endtime/18,0.1)," sec, longest ",snapped(longest,0.1)," sec, fixed kicker wins ",wins)
		check(ok==18,"round stuck")
	print("RULES_PASS" if bad==0 else "RULES_FAILED")
	quit(bad)
