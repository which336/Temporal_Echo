# ========== Ghost Chase AI ==========
extends CharacterBody3D

enum State { PATROL, CHASE, SEARCH, STUNNED }

const PATROL_SPEED = 1.75
const SEARCH_SPEED = 2.35
const CHASE_SPEED = 3.15
const CAPTURE_RANGE = 1.18
const REPATH_INTERVAL = 0.28
const PATROL_REPATH_INTERVAL = 0.75
const SEARCH_REPATH_INTERVAL = 0.45
const SIGHT_CHECK_INTERVAL = 0.16
const SIGHT_RANGE = 120.0
const CHASE_MEMORY_TIME = 20.0
const SEARCH_DURATION = 6.0
const SEARCH_RADIUS = 8.0
const SEARCH_REACH_RANGE = 0.85
const DECOY_CHASE_TIME = 4.5

var state = State.PATROL
var health = 100
var stun_timer = 0.0
var attack_cooldown = 0.0
var player_ref: Node = null
var main_game: Node = null
var _path: Array = []
var _path_index = 0
var _repath_timer = 0.0
var _sight_timer = 0.0
var _chase_timer = 0.0
var _patrol_target = Vector3.ZERO
var _has_patrol_target = false
var _search_timer = 0.0
var _last_seen_pos = Vector3.ZERO
var _search_target = Vector3.ZERO
var _has_search_target = false
var _decoy_ref: Node3D = null
var _decoy_timer = 0.0

func _ready() -> void:
	_create_model()
	_add_capture_sensor()

func _add_capture_sensor() -> void:
	var sensor := Area3D.new()
	sensor.name = "CaptureSensor"
	sensor.collision_layer = 0
	sensor.collision_mask = 1
	sensor.monitoring = true
	sensor.monitorable = false
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = CAPTURE_RANGE
	shape.shape = sphere
	shape.position.y = 0.8
	sensor.add_child(shape)
	sensor.body_entered.connect(_on_capture_body_entered)
	add_child(sensor)

func _on_capture_body_entered(body: Node) -> void:
	if body and body.is_in_group("player"):
		_capture_player()

func _create_model() -> void:
	var cloth_mat := StandardMaterial3D.new()
	cloth_mat.albedo_color = Color(0.96, 0.95, 0.91)
	cloth_mat.roughness = 0.86
	cloth_mat.metallic = 0.0
	cloth_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var fold_mat := StandardMaterial3D.new()
	fold_mat.albedo_color = Color(0.72, 0.72, 0.70)
	fold_mat.roughness = 0.95
	fold_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var dark_mat := StandardMaterial3D.new()
	dark_mat.albedo_color = Color(0.015, 0.015, 0.014)
	dark_mat.roughness = 0.9

	var head := MeshInstance3D.new()
	head.name = "GhostHead"
	head.mesh = SphereMesh.new()
	head.mesh.radius = 0.52
	head.mesh.height = 1.04
	head.mesh.radial_segments = 48
	head.mesh.rings = 24
	head.mesh.material = cloth_mat
	head.scale = Vector3(1.05, 1.18, 0.92)
	head.position = Vector3(0.0, 1.42, 0.0)
	add_child(head)

	_add_cloth_body(cloth_mat)
	_add_sleeve(-1.0, cloth_mat, dark_mat)
	_add_sleeve(1.0, cloth_mat, dark_mat)
	_add_face(dark_mat)
	_add_front_folds(fold_mat)
	_add_floor_shadow()
	_add_soft_aura()

func _add_cloth_body(cloth_mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 13
	var segments := 48
	var top_y := 1.28
	var bottom_y := 0.18
	for r in range(rings):
		var t := float(r) / float(rings - 1)
		var y := lerpf(top_y, bottom_y, t)
		for s in range(segments):
			var next_s := (s + 1) % segments
			var p00 := _cloth_point(r, s, rings, segments, y, t)
			var p01 := _cloth_point(r, next_s, rings, segments, y, t)
			var next_t := float(min(r + 1, rings - 1)) / float(rings - 1)
			var next_y := lerpf(top_y, bottom_y, next_t)
			var p10 := _cloth_point(min(r + 1, rings - 1), s, rings, segments, next_y, next_t)
			var p11 := _cloth_point(min(r + 1, rings - 1), next_s, rings, segments, next_y, next_t)
			if r < rings - 1:
				_add_mesh_triangle(st, p00, p10, p11)
				_add_mesh_triangle(st, p00, p11, p01)
	st.generate_normals()
	var mesh := st.commit()
	mesh.surface_set_material(0, cloth_mat)
	var drape := MeshInstance3D.new()
	drape.name = "GhostDrapedCloth"
	drape.mesh = mesh
	add_child(drape)

func _cloth_point(ring: int, segment: int, rings: int, segments: int, y: float, t: float) -> Vector3:
	var angle := TAU * float(segment) / float(segments)
	var fold := sin(angle * 7.0) * 0.055 * t
	var swell := sin(angle * 3.0 + t * PI) * 0.025 * t
	var rx := lerpf(0.43, 0.78, t) + fold + swell
	var rz := lerpf(0.34, 0.58, t) + fold * 0.65
	if ring == rings - 1:
		y += sin(angle * 8.0) * 0.09
	return Vector3(cos(angle) * rx, y, sin(angle) * rz)

func _add_mesh_triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.set_uv(Vector2(0, 0))
	st.add_vertex(a)
	st.set_uv(Vector2(0, 1))
	st.add_vertex(b)
	st.set_uv(Vector2(1, 1))
	st.add_vertex(c)

func _add_sleeve(side: float, cloth_mat: Material, dark_mat: Material) -> void:
	var sleeve := MeshInstance3D.new()
	sleeve.name = "GhostSleeve"
	sleeve.mesh = CylinderMesh.new()
	sleeve.mesh.top_radius = 0.24
	sleeve.mesh.bottom_radius = 0.42
	sleeve.mesh.height = 0.78
	sleeve.mesh.radial_segments = 32
	sleeve.mesh.material = cloth_mat
	sleeve.position = Vector3(side * 0.58, 0.98, 0.02)
	sleeve.rotation.z = -side * deg_to_rad(62.0)
	sleeve.rotation.x = deg_to_rad(8.0)
	add_child(sleeve)

	var hole := MeshInstance3D.new()
	hole.name = "SleeveOpening"
	hole.mesh = SphereMesh.new()
	hole.mesh.radius = 0.24
	hole.mesh.height = 0.48
	hole.mesh.radial_segments = 32
	hole.mesh.rings = 12
	hole.mesh.material = dark_mat
	hole.scale = Vector3(1.35, 0.75, 0.2)
	hole.rotation.z = sleeve.rotation.z
	hole.rotation.x = sleeve.rotation.x
	hole.position = Vector3(side * 0.93, 0.72, 0.04)
	add_child(hole)

func _add_face(dark_mat: Material) -> void:
	for x in [-0.20, 0.20]:
		var eye := MeshInstance3D.new()
		eye.name = "GhostEye"
		eye.mesh = SphereMesh.new()
		eye.mesh.radius = 0.13
		eye.mesh.height = 0.30
		eye.mesh.radial_segments = 32
		eye.mesh.rings = 12
		eye.mesh.material = dark_mat
		eye.scale = Vector3(0.78, 1.45, 0.16)
		eye.rotation.z = x * -0.55
		eye.position = Vector3(x, 1.48, 0.49)
		add_child(eye)

	var mouth := MeshInstance3D.new()
	mouth.name = "GhostMouth"
	mouth.mesh = SphereMesh.new()
	mouth.mesh.radius = 0.15
	mouth.mesh.height = 0.44
	mouth.mesh.radial_segments = 32
	mouth.mesh.rings = 12
	mouth.mesh.material = dark_mat
	mouth.scale = Vector3(0.72, 1.6, 0.16)
	mouth.position = Vector3(0.0, 1.12, 0.51)
	add_child(mouth)

func _add_front_folds(fold_mat: Material) -> void:
	for item in [
		{"x": -0.28, "h": 0.78, "y": 0.72, "rot": -7.0},
		{"x": -0.10, "h": 0.92, "y": 0.65, "rot": -3.0},
		{"x": 0.12, "h": 0.86, "y": 0.68, "rot": 4.0},
		{"x": 0.32, "h": 0.66, "y": 0.72, "rot": 8.0}
	]:
		var fold := MeshInstance3D.new()
		fold.name = "GhostFold"
		fold.mesh = BoxMesh.new()
		fold.mesh.size = Vector3(0.035, item["h"], 0.025)
		fold.mesh.material = fold_mat
		fold.position = Vector3(item["x"], item["y"], 0.515)
		fold.rotation.z = deg_to_rad(item["rot"])
		add_child(fold)

func _add_floor_shadow() -> void:
	var shadow_mat := StandardMaterial3D.new()
	shadow_mat.albedo_color = Color(0.0, 0.0, 0.0, 0.24)
	shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shadow_mat.roughness = 1.0
	var shadow := MeshInstance3D.new()
	shadow.name = "GhostShadow"
	shadow.mesh = CylinderMesh.new()
	shadow.mesh.top_radius = 0.46
	shadow.mesh.bottom_radius = 0.46
	shadow.mesh.height = 0.015
	shadow.mesh.radial_segments = 48
	shadow.mesh.material = shadow_mat
	shadow.scale = Vector3(1.45, 1.0, 0.72)
	shadow.position.y = 0.02
	add_child(shadow)

func _add_soft_aura() -> void:
	var aura_mat := StandardMaterial3D.new()
	aura_mat.albedo_color = Color(0.78, 0.93, 1.0, 0.16)
	aura_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	aura_mat.emission_enabled = true
	aura_mat.emission = Color(0.35, 0.75, 1.0)
	aura_mat.emission_energy_multiplier = 0.2
	var aura := MeshInstance3D.new()
	aura.name = "GhostAura"
	aura.mesh = TorusMesh.new()
	aura.mesh.inner_radius = 0.62
	aura.mesh.outer_radius = 0.68
	aura.mesh.material = aura_mat
	aura.rotation.x = PI / 2.0
	aura.position.y = 0.08
	add_child(aura)

func _physics_process(delta: float) -> void:
	_resolve_refs()
	if not is_instance_valid(player_ref): return
	if main_game and main_game.has_method("is_game_playing") and not main_game.call("is_game_playing"):
		velocity = Vector3.ZERO
		return

	if _should_capture_player():
		_capture_player()
		return

	var mult = _get_speed_mult()
	if mult == 0.0:
		velocity = Vector3.ZERO
		return
	delta *= mult
	if attack_cooldown > 0.0:
		attack_cooldown -= delta

	if state == State.STUNNED:
		stun_timer -= delta
		velocity = Vector3.ZERO
		if stun_timer <= 0.0:
			state = State.PATROL
			_pick_patrol_target()
		return

	_sight_timer -= delta
	if _sight_timer <= 0.0:
		_sight_timer = SIGHT_CHECK_INTERVAL
		var visible_decoy := _get_visible_decoy()
		if visible_decoy:
			_start_decoy_chase(visible_decoy)
		elif _can_see_player():
			_start_chase()

	if state == State.CHASE:
		_update_chase(delta)
	elif state == State.SEARCH:
		_update_search(delta)
	else:
		_update_patrol(delta)
	if _should_capture_player():
		_capture_player()

func _resolve_refs() -> void:
	if player_ref == null or not is_instance_valid(player_ref):
		player_ref = get_tree().get_first_node_in_group("player")
	if main_game == null or not is_instance_valid(main_game):
		main_game = get_tree().current_scene

func _get_speed_mult() -> float:
	if main_game and main_game.has_method("is_time_frozen") and main_game.call("is_time_frozen"):
		return 0.0
	return 1.0

func _get_level_builder() -> Node:
	var level_builder = null
	if main_game and main_game.has_method("get_level_builder"):
		level_builder = main_game.call("get_level_builder")
	return level_builder

func _refresh_path_to(target_pos: Vector3) -> void:
	var level_builder = _get_level_builder()
	if level_builder and level_builder.has_method("get_path_world"):
		_path = level_builder.call("get_path_world", global_position, target_pos)
		_path_index = 0
	else:
		_path.clear()

func _follow_path(speed: float) -> bool:
	if _path.is_empty() or _path_index >= _path.size():
		return false
	var target: Vector3 = _path[_path_index]
	var flat_target = Vector3(target.x, global_position.y, target.z)
	var offset = flat_target - global_position
	offset.y = 0.0
	while offset.length() < 0.35 and _path_index < _path.size() - 1:
		_path_index += 1
		target = _path[_path_index]
		flat_target = Vector3(target.x, global_position.y, target.z)
		offset = flat_target - global_position
		offset.y = 0.0
	if offset.length() < 0.1:
		return false
	_move_in_direction(offset.normalized(), speed)
	return true

func _chase_direct(target: Vector3, speed: float) -> void:
	var dir = target - global_position
	dir.y = 0.0
	if dir.length() > 0.1:
		_move_in_direction(dir.normalized(), speed)

func _move_in_direction(dir: Vector3, speed: float) -> void:
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	move_and_slide()
	for i in range(get_slide_collision_count()):
		var collision := get_slide_collision(i)
		var collider := collision.get_collider()
		if collider and collider.is_in_group("player"):
			_capture_player()
			return
		if collider and collider.is_in_group("time_clone"):
			_forget_decoy(collider as Node3D)
			return
	rotation.y = atan2(dir.x, dir.z)

func _should_capture_player() -> bool:
	if not is_instance_valid(player_ref):
		return false
	var ghost_pos := Vector2(global_position.x, global_position.z)
	var player_pos: Vector2 = Vector2(player_ref.global_position.x, player_ref.global_position.z)
	return ghost_pos.distance_to(player_pos) <= CAPTURE_RANGE

func _can_see_player() -> bool:
	if not is_instance_valid(player_ref):
		return false
	var level_builder = _get_level_builder()
	if level_builder and level_builder.has_method("can_enemy_notice_player"):
		if not bool(level_builder.call("can_enemy_notice_player", global_position, player_ref.global_position)):
			return false
	var from: Vector3 = global_position + Vector3.UP * 1.25
	var to: Vector3 = player_ref.global_position + Vector3.UP * 0.8
	if from.distance_to(to) > SIGHT_RANGE:
		return false
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [get_rid()]
	query.collision_mask = 1
	query.collide_with_areas = false
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		return true
	var collider = hit.get("collider")
	return collider == player_ref or (collider and collider.is_in_group("player"))

func _get_visible_decoy() -> Node3D:
	if not is_inside_tree():
		return null
	var level_builder = _get_level_builder()
	for node in get_tree().get_nodes_in_group("time_clone"):
		if not (node is Node3D) or not is_instance_valid(node):
			continue
		if not bool(node.get_meta("decoy_enabled", true)):
			continue
		if level_builder and level_builder.has_method("can_enemy_notice_player"):
			if not bool(level_builder.call("can_enemy_notice_player", global_position, (node as Node3D).global_position)):
				continue
		if _can_see_node(node as Node3D):
			return node as Node3D
	return null

func _can_see_node(target_node: Node3D) -> bool:
	var from: Vector3 = global_position + Vector3.UP * 1.25
	var to: Vector3 = target_node.global_position + Vector3.UP * 0.8
	if from.distance_to(to) > SIGHT_RANGE:
		return false
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [get_rid()]
	query.collision_mask = 1
	query.collide_with_areas = false
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		return true
	var collider = hit.get("collider")
	return collider == target_node or (collider and collider.is_in_group("time_clone"))

func _start_chase() -> void:
	_decoy_ref = null
	_decoy_timer = 0.0
	_last_seen_pos = player_ref.global_position if is_instance_valid(player_ref) else global_position
	state = State.CHASE
	_chase_timer = CHASE_MEMORY_TIME
	_repath_timer = 0.0
	_has_search_target = false
	_path.clear()
	_path_index = 0

func _start_decoy_chase(decoy: Node3D) -> void:
	if not is_instance_valid(decoy):
		return
	_decoy_ref = decoy
	_decoy_timer = DECOY_CHASE_TIME
	_last_seen_pos = decoy.global_position
	state = State.CHASE
	_chase_timer = DECOY_CHASE_TIME
	_repath_timer = 0.0
	_has_search_target = false
	_path.clear()
	_path_index = 0

func _update_chase(delta: float) -> void:
	if is_instance_valid(_decoy_ref):
		_update_decoy_chase(delta)
		return
	_chase_timer -= delta
	if _chase_timer <= 0.0:
		_start_search()
		return
	if _can_see_player():
		_last_seen_pos = player_ref.global_position
	_repath_timer -= delta
	if _repath_timer <= 0.0:
		_repath_timer = REPATH_INTERVAL
		_refresh_path_to(player_ref.global_position)
	if not _follow_path(CHASE_SPEED):
		if _can_see_player():
			_last_seen_pos = player_ref.global_position
			_chase_direct(player_ref.global_position, CHASE_SPEED)
		else:
			velocity = Vector3.ZERO

func _update_decoy_chase(delta: float) -> void:
	_decoy_timer -= delta
	_chase_timer -= delta
	if _decoy_timer <= 0.0 or not bool(_decoy_ref.get_meta("decoy_enabled", true)):
		_forget_decoy(_decoy_ref)
		return
	if global_position.distance_to(_decoy_ref.global_position) <= CAPTURE_RANGE:
		_forget_decoy(_decoy_ref)
		return
	_last_seen_pos = _decoy_ref.global_position
	_repath_timer -= delta
	if _repath_timer <= 0.0:
		_repath_timer = REPATH_INTERVAL
		_refresh_path_to(_decoy_ref.global_position)
	if not _follow_path(CHASE_SPEED):
		_chase_direct(_decoy_ref.global_position, CHASE_SPEED)

func _forget_decoy(decoy: Node3D) -> void:
	if is_instance_valid(decoy):
		decoy.set_meta("decoy_enabled", false)
	_last_seen_pos = decoy.global_position if is_instance_valid(decoy) else global_position
	_decoy_ref = null
	_decoy_timer = 0.0
	_start_search()

func _start_search() -> void:
	state = State.SEARCH
	_search_timer = SEARCH_DURATION
	_repath_timer = 0.0
	_has_search_target = false
	_path.clear()
	_path_index = 0

func _update_search(delta: float) -> void:
	_search_timer -= delta
	if _search_timer <= 0.0:
		state = State.PATROL
		_pick_patrol_target()
		return
	if _can_see_player():
		_start_chase()
		return
	if not _has_search_target or global_position.distance_to(_search_target) <= SEARCH_REACH_RANGE:
		_pick_search_target()
	_repath_timer -= delta
	if _repath_timer <= 0.0:
		_repath_timer = SEARCH_REPATH_INTERVAL
		_refresh_path_to(_search_target)
	if not _follow_path(SEARCH_SPEED):
		_has_search_target = false

func _pick_search_target() -> void:
	var level_builder = _get_level_builder()
	if level_builder and level_builder.has_method("get_search_point_world"):
		_search_target = level_builder.call("get_search_point_world", _last_seen_pos, global_position, SEARCH_RADIUS)
	else:
		var angle := randf() * TAU
		var radius := randf_range(2.0, SEARCH_RADIUS)
		_search_target = _last_seen_pos + Vector3(cos(angle), 0.0, sin(angle)) * radius
	_has_search_target = true
	_repath_timer = 0.0

func _update_patrol(delta: float) -> void:
	if not _has_patrol_target or global_position.distance_to(_patrol_target) < 0.75:
		_pick_patrol_target()
	_repath_timer -= delta
	if _repath_timer <= 0.0:
		_repath_timer = PATROL_REPATH_INTERVAL
		_refresh_path_to(_patrol_target)
	if not _follow_path(PATROL_SPEED):
		_pick_patrol_target()

func _pick_patrol_target() -> void:
	var level_builder = _get_level_builder()
	if level_builder and level_builder.has_method("get_patrol_point_world"):
		_patrol_target = level_builder.call("get_patrol_point_world", global_position)
	else:
		var angle := randf() * TAU
		_patrol_target = global_position + Vector3(cos(angle), 0.0, sin(angle)) * 6.0
	_has_patrol_target = true
	_repath_timer = 0.0
	_path.clear()
	_path_index = 0

func _capture_player() -> void:
	if main_game == null or not is_instance_valid(main_game):
		main_game = get_tree().current_scene
	if main_game and main_game.has_method("is_game_playing") and not main_game.call("is_game_playing"):
		return
	attack_cooldown = 1.0
	velocity = Vector3.ZERO
	if main_game and main_game.has_method("fail_level"):
		main_game.call("fail_level")
	elif is_instance_valid(player_ref) and player_ref.has_method("take_damage"):
		player_ref.take_damage(100)

func reset_chase() -> void:
	state = State.PATROL
	velocity = Vector3.ZERO
	_path.clear()
	_path_index = 0
	_repath_timer = 0.0
	_sight_timer = 0.0
	_chase_timer = 0.0
	_search_timer = 0.0
	_decoy_ref = null
	_decoy_timer = 0.0
	_has_search_target = false
	_has_patrol_target = false
	attack_cooldown = 0.35

func get_state_name() -> String:
	match state:
		State.CHASE:
			if is_instance_valid(_decoy_ref):
				return "追克隆"
			return "追击"
		State.SEARCH:
			return "搜索"
		State.STUNNED:
			return "冻结"
		_:
			return "巡逻"

func take_damage(amount: int) -> void:
	health -= amount
	state = State.STUNNED
	stun_timer = 3.0
