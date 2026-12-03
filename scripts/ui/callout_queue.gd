class_name CalloutQueue
extends RefCounted

## Your callout banners, one at a time. Each starts at least GAP seconds after
## the last one, and any that waited more than STALE seconds is dropped.
## Times are HUD seconds from frame time, for display only.

const SHOW := 1.6
const GAP := 2.0
const STALE := 4.0
const FADE := 0.3

## Waiting banners, oldest first: {words, at}.
var waiting: Array[Dictionary] = []
## The banner showing, or "" for none.
var words := ""
var started := -INF


func push(text: String, now: float) -> void:
	waiting.append({"words": text, "at": now})


## Moves the queue on to now. True when a new banner starts.
func update(now: float) -> bool:
	if not words.is_empty() and now - started >= SHOW:
		words = ""
	while not waiting.is_empty() and now - waiting[0].at > STALE:
		waiting.pop_front()
	if waiting.is_empty() or now - started < GAP:
		return false
	words = waiting.pop_front().words
	started = now
	return true


## The showing banner's opacity, fading out over its last FADE seconds.
func alpha(now: float) -> float:
	if words.is_empty():
		return 0.0
	return clampf((SHOW - (now - started)) / FADE, 0.0, 1.0)
