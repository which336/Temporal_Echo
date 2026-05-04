# ========== Player Controller ==========
extends CharacterBody3D
class_name Player

const SPEED = 4.75
const ACCELERATION = 14.0
const FRICTION = 18.0
const JUMP_VELOCITY = 7.5
const GRAVITY = 24.0

var health = 100
var cam_yaw = 0.0
var first_person = false
var cam_basis = Basis()

func _physics_process(delta: float) -> void:
	if not is_instance_valid(self) or not is_inside_tree(): return
	
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	
	# Get input direction
	var input2d = Input.get_vector("move_left", "move_right", "move_backward", "move_forward")
	# Godot uses -Z as forward, so Y input maps to Z axis
	var move = Vector3(input2d.x, 0, input2d.y)
	
	if move.length() > 0.1:
		move = move.normalized()
		# Transform to camera-relative world space
		var cam_forward = -cam_basis.z; cam_forward.y = 0; cam_forward = cam_forward.normalized()
		var cam_right = cam_basis.x; cam_right.y = 0; cam_right = cam_right.normalized()
		var world_move = cam_forward * move.z + cam_right * move.x
		var target_velocity = world_move * SPEED
		velocity.x = move_toward(velocity.x, target_velocity.x, ACCELERATION * delta)
		velocity.z = move_toward(velocity.z, target_velocity.z, ACCELERATION * delta)
		# Face movement direction
		var face_angle = atan2(world_move.x, world_move.z)
		rotation.y = lerp_angle(rotation.y, face_angle, 0.3)
	else:
		velocity.x = move_toward(velocity.x, 0.0, FRICTION * delta)
		velocity.z = move_toward(velocity.z, 0.0, FRICTION * delta)
		# Face camera direction when idle
		if first_person:
			rotation.y = lerp_angle(rotation.y, cam_yaw, 0.3)
	
	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = JUMP_VELOCITY
	
	move_and_slide()

func take_damage(amount: int) -> void:
	health = max(0, health - amount)

func get_state() -> Dictionary:
	return {"position": position, "rotation": rotation.y, "time": 0.0}
