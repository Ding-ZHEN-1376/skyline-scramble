extends RefCounted
## Combat tuning. Distances are metres, speeds m/s, timers seconds.
## Strike triples are (horizontal impulse, lift, fraction of the stagger bar).
## A clean three-punch string builds 60% stagger without forcing a launch.
const PUNCH := Vector3(2.50, 0.65, 0.17)
const FINISHER := Vector3(4.70, 2.20, 0.26)
const KICK := Vector3(5.35, 2.35, 0.35)
const AIR_KICK := Vector3(7.75, 4.10, 0.55)
const DASH := Vector3(6.45, 3.15, 0.43)
const PROJECTILE := Vector3(9.25, 4.35, 0.78)

const GRAB_STUN := 0.32
const STUN_RECOVERY := 0.16
const TUMBLE_SPEED := 5.8
const DOWN_TIME := 0.72
const DOWN_INV := 0.78
const RISE_INV := 0.90

const THROW_SPEED := 11.2
const THROW_LIFT := 5.2
const PROP_SPEED := 16.5
const AI_THROW := 0.92
const THROW_DOWN := 1.02
const SLAM_DOWN := 1.25
const BIN_TIME := 1.75
const BONK_SPEED := 4.5
const BONK_STUN := 0.36
const RAIL_HP := 5

const BUFF_SECONDS := 10.0
const PICKUP_RESPAWN := 18.0
const SPEED_BOOST := 1.33
const POWER_BOOST := 1.32
const GUARD_SCALE := 0.56

const PRESSURE_AT := 45.0
const BREAK_AT := 80.0

static func knockback(time: float, training: bool = false) -> float:
	if training:
		return 1.0
	# Leave time to explore, then steadily increase launch distance. Training
	# stays repeatable even if the player keeps the session open for hours.
	var warmup := clampf(time / PRESSURE_AT, 0.0, 1.0)
	var overtime := clampf((time - PRESSURE_AT) / 70.0, 0.0, 1.0)
	return lerpf(0.85, 1.0, warmup) + 1.15 * overtime

## Called once on impact, using approach speed normal to the railing.
## A fresh section takes three hard throws or five regular impacts to break.
static func rail_damage(speed: float, thrown: bool = false) -> int:
	if speed < BONK_SPEED:
		return 0
	if thrown and speed >= 8.0:
		return 2
	return 1
