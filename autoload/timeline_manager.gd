# ========== Timeline Manager (Autoload) ==========
extends Node

signal timeline_switched(new_timeline)

enum Timeline { PRESENT, PAST }

var current = Timeline.PRESENT
var cooldown = 0.0
var is_transitioning = false
var transition_timer = 0.0
const TRANSITION_DURATION = 0.8
const COOLDOWN_DURATION = 3.0

func _process(delta: float) -> void:
	if cooldown > 0:
		cooldown -= delta
	if is_transitioning:
		transition_timer += delta
		if transition_timer >= TRANSITION_DURATION:
			is_transitioning = false

func switch() -> bool:
	if cooldown > 0 or is_transitioning:
		return false
	is_transitioning = true
	transition_timer = 0.0
	cooldown = COOLDOWN_DURATION
	current = Timeline.PAST if current == Timeline.PRESENT else Timeline.PRESENT
	timeline_switched.emit(current)
	return true

func is_past() -> bool:
	return current == Timeline.PAST

func is_present() -> bool:
	return current == Timeline.PRESENT

func get_cooldown_percent() -> float:
	return cooldown / COOLDOWN_DURATION

func is_on_cooldown() -> bool:
	return cooldown > 0

func get_timeline_color() -> Color:
	return Color(1.0, 0.7, 0.28) if current == Timeline.PAST else Color(0.306, 0.804, 0.769)
