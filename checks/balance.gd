extends SceneTree
## Run with --headless --path game -s ../checks/balance.gd
## Append -- --paths --matches to include the chase and AI match samples.
const Round = preload("res://play/round.gd")
const B = preload("res://play/balance.gd")
const DT := 1.0 / 60.0
var failures := 0

func expect(ok: bool, label: String) -> void:
	if not ok:
		printerr("CHECK_FAILED ", label)
		failures += 1

func check_attacks() -> void:
	var combo := B.PUNCH.z * 2.0 + B.FINISHER.z
	expect(B.PUNCH.z < B.GRAB_STUN and B.GRAB_STUN <= B.PUNCH.z * 2.0, "grab window after two jabs")
	expect(combo >= 0.5 and combo * B.POWER_BOOST < 1.0, "first string leaves room to counter")
	expect(B.FINISHER.y < 3.7 and B.KICK.y < 3.7, "ground strikes don't force a launch")
	expect(B.KICK.z * 2.0 < 1.0 and B.KICK.z * 3.0 >= 1.0, "three clean kicks to stagger")
	expect(B.PROJECTILE.z > combo and B.PROJECTILE.x > B.AIR_KICK.x, "reward using props")
	expect(B.PROJECTILE.z + B.BONK_STUN >= 1.0, "projectile into scenery staggers")
	expect(B.DOWN_TIME < B.THROW_DOWN and B.THROW_DOWN < B.SLAM_DOWN and B.SLAM_DOWN < B.BIN_TIME, "environment downtime")
	expect(B.RISE_INV > 0.48 and B.DOWN_INV > 0.32, "time to act after standing up")
	expect(B.STUN_RECOVERY > 0.0 and combo / B.STUN_RECOVERY < B.BUFF_SECONDS, "retreat to recover")
	expect(B.SPEED_BOOST > 1.0 and B.POWER_BOOST > 1.0 and B.GUARD_SCALE > 0.0 and B.GUARD_SCALE * B.POWER_BOOST < 1.0, "guard counters power")
	expect(B.PICKUP_RESPAWN > B.BUFF_SECONDS, "no permanent bonus from one spawn")

func check_combo() -> void:
	# Exercise the real three-step combo, rather than checking just its data.
	var sim = Round.new(0, 0, 3120)
	for i in 3:
		sim.request("punch")
		for frame in 20:
			sim.tick(DT)
	var target = sim.bodies[1]
	expect(sim.hits == 3, "training dummy remains in reach for the first combo")
	expect(is_equal_approx(target.stun, 0.60), "one string builds 60% stagger")
	expect(target.action not in ["air", "down", "rise"], "first combo leaves defender standing")
	for frame in 6 * 60:
		sim.tick(DT)
	expect(is_zero_approx(target.stun), "recovery after leaving combat")

func check_rails() -> void:
	expect(B.rail_damage(-B.THROW_SPEED, true) == 0, "separating contact")
	expect(B.rail_damage(B.PUNCH.x) == 0, "jab does not damage railing")
	expect(B.rail_damage(B.DASH.x) == 1, "dash chips railing")
	expect(B.rail_damage(B.THROW_SPEED * 0.2, true) == 0, "glancing throw")
	for speed in [B.THROW_SPEED * B.AI_THROW, B.THROW_SPEED, B.PROP_SPEED * B.POWER_BOOST]:
		var damage := B.rail_damage(speed, true)
		expect(damage * 2 < B.RAIL_HP and damage * 3 >= B.RAIL_HP, "three hard throws required")
	expect(B.rail_damage(B.PROJECTILE.x) < B.rail_damage(B.PROJECTILE.x, true), "throw reward")

func check_overtime() -> void:
	var previous := B.knockback(0)
	expect(previous > 0.0 and previous < 1.0, "opening restraint")
	expect(B.BREAK_AT > B.PRESSURE_AT and B.PRESSURE_AT >= 30.0, "pressure before collapse")
	for seconds in range(1, 181):
		var force := B.knockback(seconds)
		expect(force >= previous and force - previous < 0.04, "gradual pressure")
		expect(B.knockback(seconds, true) == 1.0, "fixed training force")
		previous = force
	expect(B.knockback(B.BREAK_AT) > 1.0, "overtime changes knockback")
	expect(B.knockback(3600) == previous and previous < 2.5, "knockback capped")

func sample_matches() -> void:
	# Use the actual decision loop for slot zero, keeping its player movement
	# and protection. Time here means time until that player's result screen.
	const SAMPLES := 6
	for count in range(1, 5):
		var durations: Array[float] = []
		var finished := 0
		var elapsed := 0.0
		for seed_id in SAMPLES:
			var sim = Round.new(seed_id, count, 3120 + seed_id)
			var player = sim.bodies[0]
			for frame in 180 * 60:
				if player.active and not player.fall and player.holder < 0:
					sim._brain(player, DT)
					sim.steer = player.move
					sim.aim = player.look
				sim.tick(DT)
				if sim.finished:
					finished += 1
					break
			elapsed += sim.time
			durations.append(snappedf(sim.time, 0.1))
		print("AI ", count, " finished ", finished, "/", SAMPLES, " mean ", snappedf(elapsed / SAMPLES, 0.1), " s ", durations)
		expect(finished == SAMPLES, "match must end within three minutes")

func sample_paths() -> void:
	# Cross every rooftop starting point with every lower-level destination
	# and repeat in reverse. Disable pickups and attacks to isolate pursuit.
	var points := [
		Vector3(0, 0, 6.2), Vector3(8.6, 0, 0), Vector3(-4, 0, -6.4),
		Vector3(15, 0, -11), Vector3(-15, 0, 11), Vector3.ZERO,
		Vector3(5.4, -5, -6.1), Vector3(-5.3, -5, 6.1),
		Vector3(5.4, -5, 6.1), Vector3(-5.3, -5, -6.1),
		Vector3(15, -5, 10.8), Vector3(-15, -5, -11), Vector3(0, -5, 0)
	]
	var attempted := 0
	var completed := 0
	var elapsed := 0.0
	var max_time := 0.0
	for start in points:
		for goal in points:
			if start.y == goal.y:
				continue
			attempted += 1
			var sim = Round.new(0, 1, 3120)
			for drop in sim.drops:
				drop.timer = 60.0
			var bot = sim.bodies[1]
			var player = sim.bodies[0]
			bot.p = start
			bot.base = start.y
			bot.waypoint = start
			bot.delay = 60.0
			player.p = goal
			player.base = goal.y
			player.waypoint = goal
			var reached := false
			for frame in 30 * 60:
				sim.tick(DT)
				if bot.p.distance_to(player.p) < 1.9 and Round.board.clear(bot.p, player.p, bot.base, sim.broken):
					reached = true
					elapsed += sim.time
					max_time = maxf(max_time, sim.time)
					completed += 1
					break
			expect(reached, "chase %s -> %s stopped at %s" % [start, goal, bot.p])
	var average := elapsed / maxi(completed, 1)
	print("AI paths ", completed, "/", attempted, " avg ", snappedf(average, 0.1), " max ", snappedf(max_time, 0.1))

func _init() -> void:
	check_attacks()
	check_combo()
	check_rails()
	check_overtime()
	if OS.get_cmdline_user_args().has("--paths"):
		sample_paths()
	if OS.get_cmdline_user_args().has("--matches"):
		sample_matches()
	print("BALANCE_PASS" if failures == 0 else "BALANCE_FAILED")
	quit(failures)
