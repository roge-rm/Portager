class_name SpeedFx
extends RefCounted

## What speed does to the view: the field of view widens above 30 m/s and
## streaks show at the screen edges above 45 m/s. Camera and screen only,
## the sim never reads any of it.

const WIDEN_FROM := 30.0
const WIDEN_FULL := 70.0
## Most degrees added to the field of view.
const WIDEN_MAX := 10.0
const STREAKS_FROM := 45.0
const STREAKS_FULL := 70.0


## Degrees to add to the field of view at a horizontal speed in m/s.
static func widening(speed: float, enabled := true) -> float:
	if not enabled:
		return 0.0
	return smoothstep(WIDEN_FROM, WIDEN_FULL, speed) * WIDEN_MAX


## How strong the streaks are, 0 to 1, at a horizontal speed in m/s.
static func streaks(speed: float, enabled := true) -> float:
	if not enabled:
		return 0.0
	return clampf((speed - STREAKS_FROM) / (STREAKS_FULL - STREAKS_FROM), 0.0, 1.0)


## Moves a value towards a target, slowing as it arrives, so it never jumps.
static func ease_to(value: float, target: float, delta: float, rate := 3.0) -> float:
	return lerpf(value, target, 1.0 - exp(-rate * delta))


## True when the soldier is on foot and alive, where speed effects show.
static func applies(soldier: Soldier) -> bool:
	return soldier != null and not soldier.dead and soldier.vehicle_id == 0
