# ========== Time Clone System (Autoload) ==========
extends Node

signal clone_spawned(clone)
signal recording_started()
signal recording_stopped()

const MAX_CLONES = 3
const MAX_RECORD_TIME = 10.0

var is_recording = false
var record_time = 0.0
var recorded_frames: Array[Dictionary] = []
var record_start_position = Vector3.ZERO
var clones: Array[Node] = []

func start_recording(start_pos: Vector3) -> bool:
	if clones.size() >= MAX_CLONES or is_recording:
		return false
	is_recording = true
	record_time = 0.0
	recorded_frames.clear()
	record_start_position = start_pos
	recording_started.emit()
	return true

func record_frame(state: Dictionary) -> void:
	if not is_recording: return
	var s = state.duplicate(true)
	s["time"] = record_time
	recorded_frames.append(s)

func stop_recording(player: Node) -> Node:
	if not is_recording: return null
	is_recording = false
	recording_stopped.emit()
	if recorded_frames.size() < 2:
		recorded_frames.clear()
		return null
	var clone = _spawn_clone(recorded_frames)
	recorded_frames.clear()
	return clone

func _spawn_clone(frames: Array[Dictionary]) -> Node:
	var clone := Node3D.new()
	clone.name = "TimeClone"
	
	if frames.size() > 0:
		var first = frames[0]
		clone.global_position = first.get("position", Vector3.ZERO)
		clone.set_meta("frames", frames)
		clone.set_meta("current_frame", 0)
		clone.set_meta("elapsed", 0.0)
		clone.set_meta("duration", frames[-1].get("time", 0.0))
		
		var model := Node3D.new()
		model.name = "Model"
		clone.add_child(model)
		
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0, 1, 1, 0.5)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.emission_enabled = true
		mat.emission = Color(0, 1, 1)
		mat.emission_energy_multiplier = 0.3
		
		var body := MeshInstance3D.new()
		body.mesh = BoxMesh.new()
		body.mesh.size = Vector3(0.45, 0.55, 0.3)
		body.mesh.material = mat.duplicate()
		body.position.y = 0.75
		model.add_child(body)
		
		var head := MeshInstance3D.new()
		head.mesh = BoxMesh.new()
		head.mesh.size = Vector3(0.3, 0.32, 0.3)
		head.mesh.material = mat.duplicate()
		head.position.y = 1.2
		model.add_child(head)
	
	# Add to scene - use the tree's current scene root, not raw root
	var scene_root = get_tree().current_scene
	if scene_root:
		scene_root.add_child(clone)
	else:
		get_tree().root.add_child(clone)
	
	clones.append(clone)
	while clones.size() > MAX_CLONES:
		var c = clones[0]
		if is_instance_valid(c): c.queue_free()
		clones.pop_front()
	
	clone_spawned.emit(clone)
	return clone

func _process(delta: float) -> void:
	var to_remove: Array[Node] = []
	for clone in clones:
		if not is_instance_valid(clone):
			to_remove.append(clone)
			continue
		
		var frames: Array = clone.get_meta("frames", [])
		if frames.is_empty():
			to_remove.append(clone)
			continue
		
		var elapsed = clone.get_meta("elapsed", 0.0) + delta
		clone.set_meta("elapsed", elapsed)
		
		var duration = clone.get_meta("duration", 0.0)
		var cf = clone.get_meta("current_frame", 0)
		
		if cf >= frames.size():
			# Expired - dissolve
			var m = clone.get_node_or_null("Model")
			if m:
				m.scale = m.scale.lerp(Vector3.ZERO, delta * 3.0)
				if m.scale.length() < 0.01:
					to_remove.append(clone)
			else:
				to_remove.append(clone)
			continue
		
		while cf < frames.size() - 1 and frames[cf + 1].get("time", 0) <= elapsed:
			cf += 1
		clone.set_meta("current_frame", cf)
		
		var frame = frames[cf]
		var next = frames[min(cf + 1, frames.size() - 1)]
		
		var t = 0.0
		var diff = next.get("time", 0) - frame.get("time", 0)
		if diff > 0: t = clamp((elapsed - frame.get("time", 0)) / diff, 0.0, 1.0)
		
		var pos = frame.get("position", Vector3.ZERO)
		var npos = next.get("position", Vector3.ZERO)
		clone.global_position = pos.lerp(npos, t)
		
		var rot = frame.get("rotation", 0.0)
		var nrot = next.get("rotation", 0.0)
		var rd = nrot - rot
		while rd > PI: rd -= TAU
		while rd < -PI: rd += TAU
		clone.rotation.y = rot + rd * t
		
		# Fade
		if elapsed > duration - 1.5:
			var fade = max(0.1, (duration - elapsed) / 1.5)
			var m = clone.get_node_or_null("Model")
			if m: m.scale = Vector3(fade, fade, fade)
	
	for c in to_remove:
		if is_instance_valid(c): c.queue_free()
		clones.erase(c)

func get_clone_positions() -> Array[Vector3]:
	var r: Array[Vector3] = []
	for c in clones:
		if is_instance_valid(c): r.append(c.global_position)
	return r

func get_clone_count() -> int:
	return clones.size()

func can_record() -> bool:
	return not is_recording and clones.size() < MAX_CLONES

func clear() -> void:
	for c in clones:
		if is_instance_valid(c): c.queue_free()
	clones.clear()
	is_recording = false
	recorded_frames.clear()
	record_time = 0.0
