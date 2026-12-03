class_name MatchSettings
extends RefCounted

## The rules of a match, in one place.

## CTF reinforcements return together every eight seconds.
const CTF_RESPAWN_WAVE_TICKS := 8 * 60
var respawn_wave_ticks := 0

## The three modes. Hold and Haul are told apart by the match itself: Hold
## has hold points, Haul has the neutral pod.
enum Mode { CTF, HOLD, HAUL }
const MODE_KEYS: Array[String] = ["ctf", "hold", "haul"]
const MODE_TITLES: Array[String] = ["Capture the flag", "Capture and hold", "Haul"]

## Captures, or hauls, that win the match straight away.
var capture_limit := 5
## Match length in seconds. The team with most captures wins when it runs out.
var time_limit := 1200.0
## Seconds a dropped flag lies before it goes home by itself.
var flag_return_time := 30.0
## How close a soldier's body has to be to touch a flag or a stand, in metres.
var flag_home_touch_range := 2.2
var flag_touch_range := 1.6
var stand_touch_range := 2.2
## A carried flag adds no weight, as in plain Tribes CTF.
var classic_flag := false
## CTF and Haul: time out with the scores level plays on until the next
## score, or a draw after Match.OVERTIME_SECONDS. Hold never has it.
var overtime := false
## Haul: seconds after a haul before the pod comes back to its site. A
## dropped pod goes back after flag_return_time, like a flag.
var pod_respawn_time := 10.0
