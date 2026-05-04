# ========== Effects Manager (Autoload) ==========
extends Node

func spawn_particles(position: Vector3, color: Color, count = 20) -> void:
	var particles = GPUParticles3D.new()
	var material = ParticleProcessMaterial.new()
	material.direction = Vector3.UP
	material.spread = 180.0
	material.flatness = 1.0
	material.initial_velocity_min = 1.0
	material.initial_velocity_max = 3.0
	material.color = color
	material.scale_min = 0.05
	material.scale_max = 0.15
	material.lifetime_randomness = 0.3
	
	particles.one_shot = true
	particles.explosiveness = 0.8
	particles.amount = count
	particles.lifetime = 1.0
	particles.process_material = material
	add_child(particles)
	particles.global_position = position
	particles.emitting = true
	
	await get_tree().create_timer(1.5).timeout
	if is_instance_valid(particles):
		particles.queue_free()

func spawn_clone_effect(position: Vector3) -> void:
	spawn_particles(position, Color(0.0, 1.0, 1.0), 30)

func spawn_timeline_switch_effect(position: Vector3, timeline_color: Color) -> void:
	spawn_particles(position, timeline_color, 20)

func spawn_stun_effect(position: Vector3) -> void:
	spawn_particles(position, Color.YELLOW, 15)

func spawn_interaction_effect(position: Vector3) -> void:
	spawn_particles(position, Color(1.0, 0.84, 0.0), 10)
