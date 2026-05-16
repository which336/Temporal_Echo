# ========== Input Handler (Autoload) ==========
extends Node

class ActionState:
	var forward: bool = false
	var backward: bool = false
	var left: bool = false
	var right: bool = false
	var jump: bool = false
	var interact: bool = false
	var attack: bool = false

var mouse_delta = Vector2.ZERO
var _last_mouse_pos = Vector2.ZERO
var first_person_mode = false

func get_action_state() -> ActionState:
	var s = ActionState.new()
	s.forward = Input.is_action_pressed("move_forward")
	s.backward = Input.is_action_pressed("move_backward")
	s.left = Input.is_action_pressed("move_left")
	s.right = Input.is_action_pressed("move_right")
	s.jump = Input.is_action_just_pressed("jump")
	s.interact = Input.is_action_just_pressed("interact")
	s.attack = Input.is_action_just_pressed("attack")
	return s

func consume_record_toggle() -> bool:
	if Input.is_action_just_pressed("record_toggle"):
		return true
	return false

func consume_timeline_switch() -> bool:
	if Input.is_action_just_pressed("timeline_switch"):
		return true
	return false

func consume_rewind() -> bool:
	if Input.is_action_just_pressed("rewind"):
		return true
	return false

func consume_pause() -> bool:
	if Input.is_action_just_pressed("pause"):
		return true
	return false
