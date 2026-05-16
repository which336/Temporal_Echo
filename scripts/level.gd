# ========== Level Builder ==========
extends Node

const TILE_SIZE = 2.0
const WALL_H = 3.0
const WALL_SOIL_TEXTURE_PATH = "res://assets/textures/wall_soil.png"
const WALL_GRASS_TEXTURE_PATH = "res://assets/textures/wall_grass.png"

var walls: Array = []
var doors: Array = []
var plates: Array = []
var buttons: Array = []
var blocks: Array = []
var enemies: Array = []
var portals: Array = []
var doors_by_cell: Dictionary = {}
var plates_by_cell: Dictionary = {}
var buttons_by_cell: Dictionary = {}
var exit_point = Vector3.ZERO
var _tiles: Array = []
var _grid_w = 0
var _grid_h = 0
var _grid_hw = 0.0
var _grid_hh = 0.0
var _stage_data: Array = []
var _active_stage = 0
var _locked_door_cells: Dictionary = {}
var _wall_side_material: StandardMaterial3D
var _wall_cap_material: StandardMaterial3D
var _last_interaction_message = ""
var _plate_check_targets: Array = []
var _portal_cooldown = 0.0
var _timeline_enabled = false
var _current_timeline = "present"
var _causal_links: Array = []
var _causal_state: Dictionary = {}
var _causal_labels: Array = []
var _latched_stage_doors: Dictionary = {}

func build_level(data: Dictionary) -> void:
	_clear()
	var tiles: Array = data.get("tiles", [])
	var h = tiles.size()
	var w = tiles[0].size() if h > 0 else 0
	var hw = (w * TILE_SIZE) / 2.0
	var hh = (h * TILE_SIZE) / 2.0
	_tiles = tiles
	_grid_w = w
	_grid_h = h
	_grid_hw = hw
	_grid_hh = hh
	_stage_data = data.get("stages", [])
	_timeline_enabled = bool(data.get("timeline_enabled", false))
	_current_timeline = "present"
	_causal_links = data.get("causal_links", [])
	_add_level_floor_collision(w, h)

	for row in h:
		for col in w:
			var t = tiles[row][col]
			var cx = col * TILE_SIZE - hw + TILE_SIZE / 2.0
			var cz = row * TILE_SIZE - hh + TILE_SIZE / 2.0

			if t >= 1 and t <= 10:
				_add_floor(Vector3(cx, -0.05, cz))

			match t:
				2: pass
				3: _add_platform(Vector3(cx, 0.75, cz))
				4:
					var plate = _add_plate(Vector3(cx, 0.5, cz))
					plates_by_cell[Vector2i(row, col)] = plate
				5:
					var door = _add_door(Vector3(cx, WALL_H / 2.0, cz))
					door.set_meta("cell", Vector2i(row, col))
					doors_by_cell[Vector2i(row, col)] = door
				6: _add_block(Vector3(cx, 0.5, cz))
				7:
					var button = _add_button(Vector3(cx, 1.5, cz))
					button.set_meta("cell", Vector2i(row, col))
					buttons_by_cell[Vector2i(row, col)] = button
				8: data["spawn"] = Vector3(cx, 1.6, cz)
				9: _add_exit(Vector3(cx, 1.5, cz)); exit_point = Vector3(cx, 0, cz)
				10: _add_enemy(Vector3(cx, 0.7, cz))

	_add_merged_walls(tiles, hw, hh)

	for link in data.get("links", []):
		var door = _resolve_link_node(link, "door", doors, doors_by_cell)
		var plate = _resolve_link_node(link, "plate", plates, plates_by_cell)
		var button = _resolve_link_node(link, "button", buttons, buttons_by_cell)
		if plate and door:
			var linked_doors: Array = plate.get_meta("doors", [])
			linked_doors.append(door)
			plate.set_meta("doors", linked_doors)
			plate.set_meta("door", door)
		if button and door:
			var button_doors: Array = button.get_meta("doors", [])
			button_doors.append(door)
			button.set_meta("doors", button_doors)
			button.set_meta("door", door)
	_apply_plate_configs(data.get("plate_types", []))
	_apply_button_configs(data.get("button_types", []))
	_add_portals(data.get("portals", []))
	
	if has_stages():
		activate_stage(0)

func _clear() -> void:
	for c in get_children(): c.queue_free()
	walls.clear(); doors.clear(); plates.clear(); buttons.clear(); blocks.clear(); portals.clear()
	enemies.clear(); doors_by_cell.clear(); plates_by_cell.clear(); buttons_by_cell.clear()
	_tiles.clear(); _stage_data.clear(); _locked_door_cells.clear()
	_grid_w = 0; _grid_h = 0; _grid_hw = 0.0; _grid_hh = 0.0; _active_stage = 0
	_last_interaction_message = ""
	_plate_check_targets.clear()
	_portal_cooldown = 0.0
	_timeline_enabled = false
	_current_timeline = "present"
	_causal_links.clear()
	_causal_state.clear()
	_causal_labels.clear()
	_latched_stage_doors.clear()

func _process(delta: float) -> void:
	_flush_pending_door_closes()
	_update_portals(delta)
	_update_causal_label_visibility()

func _add_level_floor_collision(w: int, h: int) -> void:
	var floor_body = StaticBody3D.new()
	floor_body.name = "LevelFloorCollision"
	var shape = CollisionShape3D.new()
	var box = BoxShape3D.new()
	box.size = Vector3(w * TILE_SIZE, 0.2, h * TILE_SIZE)
	shape.shape = box
	floor_body.add_child(shape)
	floor_body.position = Vector3(0, -0.1, 0)
	add_child(floor_body)

func _resolve_link_node(link: Dictionary, key: String, list: Array, by_cell: Dictionary) -> Node:
	var pos_key = key + "_pos"
	var idx_key = key + "_idx"
	if link.has(pos_key):
		var p = link[pos_key]
		if p is Vector2i and by_cell.has(p):
			return by_cell[p]
		if p is Vector2 and by_cell.has(Vector2i(int(p.x), int(p.y))):
			return by_cell[Vector2i(int(p.x), int(p.y))]
		if p is Array and p.size() >= 2:
			var cell = Vector2i(int(p[0]), int(p[1]))
			if by_cell.has(cell):
				return by_cell[cell]
	var idx = link.get(idx_key, -1)
	if idx >= 0 and idx < list.size():
		return list[idx]
	return null

func _add_floor(pos: Vector3) -> void:
	var m := MeshInstance3D.new(); m.mesh = BoxMesh.new()
	m.mesh.size = Vector3(TILE_SIZE, 0.1, TILE_SIZE)
	var mat := StandardMaterial3D.new(); mat.albedo_color = Color(1.0, 1.0, 1.0)
	mat.roughness = 0.85
	m.mesh.material = mat; m.position = pos; add_child(m)

func _add_merged_walls(tiles: Array, hw: float, hh: float) -> void:
	var h = tiles.size()
	var w = tiles[0].size() if h > 0 else 0
	var used = []
	used.resize(h)
	for r in range(h):
		used[r] = []
		used[r].resize(w)
		for c in range(w):
			used[r][c] = false
	for r in range(h):
		for c in range(w):
			if used[r][c] or tiles[r][c] != 2:
				continue
			var c2 = c
			while c2 + 1 < w and not used[r][c2 + 1] and tiles[r][c2 + 1] == 2:
				c2 += 1
			var r2 = r
			var can_extend = true
			while can_extend and r2 + 1 < h:
				for cc in range(c, c2 + 1):
					if used[r2 + 1][cc] or tiles[r2 + 1][cc] != 2:
						can_extend = false
						break
				if can_extend:
					r2 += 1
			for rr in range(r, r2 + 1):
				for cc in range(c, c2 + 1):
					used[rr][cc] = true
			_add_wall_rect(r, c, r2, c2, hw, hh)

func _add_wall(pos: Vector3) -> void:
	var w := StaticBody3D.new()
	var s := CollisionShape3D.new(); s.shape = BoxShape3D.new()
	s.shape.size = Vector3(TILE_SIZE * 0.82, WALL_H, TILE_SIZE * 0.82); w.add_child(s)
	var m := MeshInstance3D.new(); m.mesh = BoxMesh.new()
	m.mesh.size = Vector3(TILE_SIZE * 0.82, WALL_H, TILE_SIZE * 0.82)
	m.mesh.material = _get_wall_side_material(); w.add_child(m)
	w.position = pos; walls.append({"x": pos.x, "z": pos.z}); add_child(w)

func _add_wall_rect(r1: int, c1: int, r2: int, c2: int, hw: float, hh: float) -> void:
	var cell_w = c2 - c1 + 1
	var cell_h = r2 - r1 + 1
	var size = Vector3(cell_w * TILE_SIZE, WALL_H, cell_h * TILE_SIZE)
	var pos = Vector3(
		((c1 + c2 + 1) * TILE_SIZE) / 2.0 - hw,
		WALL_H / 2.0,
		((r1 + r2 + 1) * TILE_SIZE) / 2.0 - hh
	)
	var body := StaticBody3D.new()
	body.name = "WallSlab"
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	var side := MeshInstance3D.new()
	side.mesh = BoxMesh.new()
	side.mesh.size = size
	side.mesh.material = _get_wall_side_material()
	body.add_child(side)
	var cap := MeshInstance3D.new()
	cap.mesh = BoxMesh.new()
	cap.mesh.size = Vector3(max(0.05, size.x - 0.12), 0.08, max(0.05, size.z - 0.12))
	cap.mesh.material = _get_wall_cap_material()
	cap.position.y = WALL_H / 2.0 + 0.045
	body.add_child(cap)
	var line_mat := StandardMaterial3D.new()
	line_mat.albedo_color = Color(0.45, 0.92, 0.42)
	line_mat.roughness = 0.55
	_add_wall_edge_line(body, Vector3(0, WALL_H / 2.0 + 0.095, -size.z / 2.0 + 0.12), Vector3(size.x, 0.035, 0.035), line_mat)
	_add_wall_edge_line(body, Vector3(0, WALL_H / 2.0 + 0.095, size.z / 2.0 - 0.12), Vector3(size.x, 0.035, 0.035), line_mat)
	_add_wall_edge_line(body, Vector3(-size.x / 2.0 + 0.12, WALL_H / 2.0 + 0.095, 0), Vector3(0.035, 0.035, size.z), line_mat)
	_add_wall_edge_line(body, Vector3(size.x / 2.0 - 0.12, WALL_H / 2.0 + 0.095, 0), Vector3(0.035, 0.035, size.z), line_mat)
	_add_grass_detail(body, size, r1 + c1 + r2 + c2)
	body.position = pos
	walls.append({"x": pos.x, "z": pos.z})
	add_child(body)

func _get_wall_side_material() -> StandardMaterial3D:
	if _wall_side_material == null:
		_wall_side_material = StandardMaterial3D.new()
		_wall_side_material.albedo_color = Color(0.42, 0.25, 0.12)
		_wall_side_material.roughness = 0.95
		var texture: Texture2D = load(WALL_SOIL_TEXTURE_PATH) as Texture2D
		if texture:
			_wall_side_material.albedo_texture = texture
	return _wall_side_material

func _get_wall_cap_material() -> StandardMaterial3D:
	if _wall_cap_material == null:
		_wall_cap_material = StandardMaterial3D.new()
		_wall_cap_material.albedo_color = Color(0.18, 0.64, 0.22)
		_wall_cap_material.roughness = 0.8
		var texture: Texture2D = load(WALL_GRASS_TEXTURE_PATH) as Texture2D
		if texture:
			_wall_cap_material.albedo_texture = texture
	return _wall_cap_material

func _add_grass_detail(parent: Node3D, size: Vector3, seed_val: int) -> void:
	var detail_mat := StandardMaterial3D.new()
	detail_mat.albedo_color = Color(0.57, 0.96, 0.45)
	detail_mat.roughness = 0.65
	var count = clampi(int((size.x + size.z) / TILE_SIZE), 1, 5)
	for i in range(count):
		var stripe := MeshInstance3D.new()
		stripe.mesh = BoxMesh.new()
		var long_axis = i % 2 == 0
		stripe.mesh.size = Vector3(0.65 if long_axis else 0.08, 0.035, 0.08 if long_axis else 0.65)
		stripe.mesh.material = detail_mat
		var tx = -size.x * 0.35 + fmod(float(seed_val * 13 + i * 7), max(0.1, size.x * 0.7))
		var tz = -size.z * 0.35 + fmod(float(seed_val * 17 + i * 11), max(0.1, size.z * 0.7))
		stripe.position = Vector3(tx, WALL_H / 2.0 + 0.12, tz)
		parent.add_child(stripe)

func _add_wall_edge_line(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> void:
	var line := MeshInstance3D.new()
	line.mesh = BoxMesh.new()
	line.mesh.size = size
	line.mesh.material = mat
	line.position = pos
	parent.add_child(line)

func _add_platform(pos: Vector3) -> void:
	var p := StaticBody3D.new()
	var s := CollisionShape3D.new(); s.shape = BoxShape3D.new()
	s.shape.size = Vector3(TILE_SIZE, 0.3, TILE_SIZE); p.add_child(s)
	var m := MeshInstance3D.new(); m.mesh = BoxMesh.new()
	m.mesh.size = Vector3(TILE_SIZE, 0.3, TILE_SIZE)
	var mat := StandardMaterial3D.new(); mat.albedo_color = Color(0.85, 0.85, 0.85)
	m.mesh.material = mat; p.add_child(m); p.position = pos; add_child(p)

func _add_plate(pos: Vector3) -> Area3D:
	var a = Area3D.new()
	var s = CollisionShape3D.new(); s.shape = BoxShape3D.new()
	s.shape.size = Vector3(TILE_SIZE * 0.6, 0.8, TILE_SIZE * 0.6); a.add_child(s)
	var m := MeshInstance3D.new(); m.mesh = BoxMesh.new()
	m.mesh.size = Vector3(TILE_SIZE * 0.6, 0.15, TILE_SIZE * 0.6)
	var mat := StandardMaterial3D.new(); mat.albedo_color = Color(1, 0.84, 0)
	mat.emission_enabled = true; mat.emission = Color(1, 0.84, 0); mat.emission_energy_multiplier = 0.3
	m.mesh.material = mat; a.add_child(m)
	a.position = pos; a.set_meta("count", 0); a.set_meta("door", null); a.set_meta("doors", []); a.set_meta("pressed", false); a.set_meta("latched", false); a.set_meta("trigger_type", "any"); a.set_meta("timeline", "any"); a.set_meta("causal_id", "")
	# NO body_entered/exited signals - use manual position check only
	add_child(a); plates.append(a)
	return a

func _apply_plate_configs(configs: Array) -> void:
	for config in configs:
		if not (config is Dictionary):
			continue
		var cell := _to_cell(config.get("pos", Vector2i.ZERO))
		var plate = plates_by_cell.get(cell)
		if not plate:
			continue
		var trigger_type := str(config.get("type", "any"))
		plate.set_meta("trigger_type", trigger_type)
		plate.set_meta("timeline", str(config.get("timeline", "any")))
		plate.set_meta("causal_id", str(config.get("id", "")))
		_apply_plate_color(plate, trigger_type)
		_add_causal_label(plate, _label_for_causal_id(str(config.get("id", ""))), str(config.get("timeline", "any")))

func _apply_button_configs(configs: Array) -> void:
	for config in configs:
		if not (config is Dictionary):
			continue
		var cell := _to_cell(config.get("pos", Vector2i.ZERO))
		var button = buttons_by_cell.get(cell)
		if not button:
			continue
		button.set_meta("timeline", str(config.get("timeline", "any")))
		button.set_meta("causal_id", str(config.get("id", "")))
		_apply_button_color(button, str(config.get("timeline", "any")))
		_add_causal_label(button, _label_for_causal_id(str(config.get("id", ""))), str(config.get("timeline", "any")))

func _label_for_causal_id(causal_id: String) -> String:
	match causal_id:
		"past_relay":
			return "过去继电器"
		"past_bell":
			return "过去诱导钟"
		"memory_plate":
			return "过去记忆板"
		"reality_plate":
			return "现在现实板"
		_:
			return ""

func _add_causal_label(parent: Node3D, text: String, timeline: String) -> void:
	if text.is_empty() or not is_instance_valid(parent):
		return
	var old_label := parent.get_node_or_null("CausalLabel")
	if old_label:
		old_label.queue_free()
	var label := Label3D.new()
	label.name = "CausalLabel"
	label.text = text
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = false
	label.fixed_size = false
	label.pixel_size = 0.004
	label.font_size = 36
	label.outline_size = 6
	label.outline_modulate = Color(0.0, 0.0, 0.0, 0.9)
	label.position = Vector3(0.0, 1.05, 0.0)
	label.modulate = Color(1.0, 0.72, 0.24) if timeline == "past" else Color(0.35, 1.0, 0.75)
	label.visible = false
	label.set_meta("timeline", timeline)
	parent.add_child(label)
	_causal_labels.append(label)

func _update_causal_label_visibility() -> void:
	if _causal_labels.is_empty() or not is_inside_tree():
		return
	var player_node = get_tree().get_first_node_in_group("player") as Node3D
	if player_node == null or not is_instance_valid(player_node):
		for raw_label in _causal_labels:
			if is_instance_valid(raw_label):
				(raw_label as Label3D).visible = false
		return
	var player_pos: Vector3 = player_node.global_position
	for raw_label in _causal_labels:
		if not is_instance_valid(raw_label):
			continue
		var label := raw_label as Label3D
		var label_timeline := str(label.get_meta("timeline", "any"))
		var distance: float = label.global_position.distance_to(player_pos)
		var same_timeline: bool = _target_matches_timeline(label_timeline, _current_timeline)
		label.visible = distance <= TILE_SIZE * (5.0 if same_timeline else 2.0)

func _apply_plate_color(plate: Area3D, trigger_type: String) -> void:
	if not is_instance_valid(plate):
		return
	var color := _plate_color_for_type(trigger_type)
	var mesh: MeshInstance3D = null
	if plate.get_child_count() > 1:
		mesh = plate.get_child(1) as MeshInstance3D
	if mesh and mesh.mesh:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 0.35
		mesh.mesh.material = mat

func _plate_color_for_type(trigger_type: String) -> Color:
	match trigger_type:
		"clone":
			return Color(0.0, 0.95, 1.0)
		"block", "box":
			return Color(0.42, 0.52, 1.0)
		"player":
			return Color(0.35, 1.0, 0.35)
		_:
			return Color(1.0, 0.84, 0.0)

func _apply_button_color(button: StaticBody3D, timeline: String) -> void:
	if not is_instance_valid(button):
		return
	var color := Color(1, 0.27, 0.27)
	match timeline:
		"past":
			color = Color(1.0, 0.58, 0.16)
		"present":
			color = Color(0.25, 0.92, 1.0)
	var mesh: MeshInstance3D = null
	if button.get_child_count() > 1:
		mesh = button.get_child(1) as MeshInstance3D
	if mesh and mesh.mesh:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 0.35
		mesh.mesh.material = mat

func _plate_change(plate: Area3D, delta: int) -> void:
	var c: int = plate.get_meta("count") + delta; c = max(0, c); plate.set_meta("count", c)
	var linked_nodes: Array = []
	var door: StaticBody3D = plate.get_meta("door") if plate.has_meta("door") else null
	if door:
		linked_nodes.append(door)
	for linked_door in plate.get_meta("doors", []):
		if linked_door:
			linked_nodes.append(linked_door)
	_set_door_nodes_open(linked_nodes, c > 0)

func _add_door(pos: Vector3) -> StaticBody3D:
	var d = StaticBody3D.new()
	var s = CollisionShape3D.new(); s.name = "Collision"; s.shape = BoxShape3D.new()
	s.shape.size = Vector3(TILE_SIZE * 0.82, WALL_H * 0.9, TILE_SIZE * 0.82); d.add_child(s)
	var m = MeshInstance3D.new(); m.mesh = BoxMesh.new()
	m.mesh.size = Vector3(TILE_SIZE * 0.82, WALL_H * 0.9, TILE_SIZE * 0.82)
	var mat = StandardMaterial3D.new(); mat.albedo_color = Color(0.31, 0.8, 0.77, 0.8)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true; mat.emission = Color(0.31, 0.8, 0.77); mat.emission_energy_multiplier = 0.15
	m.mesh.material = mat; d.add_child(m)
	d.position = pos
	d.set_meta("open", false)
	d.set_meta("pending_close", false)
	d.set_meta("closed_y", pos.y)
	d.set_meta("open_y", WALL_H + 2.0)
	add_child(d); doors.append(d)
	return d

func set_door_open(door: StaticBody3D, open: bool) -> void:
	if not is_instance_valid(door): return
	_set_door_nodes_open([door], open)

func _set_door_nodes_open(door_nodes: Array, open: bool) -> void:
	var target_doors: Array = []
	for door in door_nodes:
		if is_instance_valid(door):
			target_doors.append(door)
	if target_doors.is_empty():
		return
	if not open and _any_door_occupied(target_doors):
		for door in target_doors:
			_defer_door_close(door)
		return
	for door in target_doors:
		_apply_door_open_state(door, open)
		door.set_meta("pending_close", false)

func _apply_door_open_state(door: StaticBody3D, open: bool) -> void:
	if not is_instance_valid(door): return
	door.set_meta("open", open)
	var closed_y: float = door.get_meta("closed_y", WALL_H / 2.0)
	var open_y: float = door.get_meta("open_y", WALL_H + 2.0)
	door.position.y = open_y if open else closed_y
	var col = door.get_node_or_null("Collision") as CollisionShape3D
	if col:
		col.set_deferred("disabled", open)

func _defer_door_close(door: StaticBody3D) -> void:
	if not is_instance_valid(door): return
	door.set_meta("pending_close", true)
	_apply_door_open_state(door, true)

func _flush_pending_door_closes() -> void:
	for door in doors:
		if not is_instance_valid(door):
			continue
		if not bool(door.get_meta("pending_close", false)):
			continue
		if not _is_door_cell_occupied(door):
			_apply_door_open_state(door, false)
			door.set_meta("pending_close", false)

func _any_door_occupied(door_nodes: Array) -> bool:
	for door in door_nodes:
		if is_instance_valid(door) and _is_door_cell_occupied(door):
			return true
	return false

func _is_door_cell_occupied(door: StaticBody3D) -> bool:
	if not is_instance_valid(door) or not door.has_meta("cell"):
		return false
	var door_cell: Vector2i = _to_cell(door.get_meta("cell"))
	var door_pos := door.position
	for pos in _get_door_occupant_positions():
		if world_to_cell(pos) == door_cell:
			return true
		if Vector2(pos.x, pos.z).distance_to(Vector2(door_pos.x, door_pos.z)) < TILE_SIZE * 0.55:
			return true
	return false

func _get_door_occupant_positions() -> Array:
	var positions: Array = []
	for block in blocks:
		if is_instance_valid(block):
			positions.append(block.position)
	if is_inside_tree():
		var tree := get_tree()
		for group_name in ["player", "pressure_actor", "stone"]:
			for node in tree.get_nodes_in_group(group_name):
				if node is Node3D and is_instance_valid(node):
					positions.append((node as Node3D).global_position)
	return positions

func set_doors_at_cells(cells: Array, open: bool) -> void:
	var target_doors: Array = []
	for raw_cell in cells:
		var cell = _to_cell(raw_cell)
		if doors_by_cell.has(cell):
			target_doors.append(doors_by_cell[cell])
	_set_door_nodes_open(target_doors, open)

func _add_block(pos: Vector3) -> void:
	var b = RigidBody3D.new(); b.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC; b.freeze = true
	b.add_to_group("pressure_actor")
	b.add_to_group("pushable")
	var s = CollisionShape3D.new(); s.shape = BoxShape3D.new(); s.shape.size = Vector3(1, 1, 1); b.add_child(s)
	var m = MeshInstance3D.new(); m.mesh = BoxMesh.new()
	m.mesh.size = Vector3(1, 1, 1)
	var mat = StandardMaterial3D.new(); mat.albedo_color = Color(0.53, 0.53, 0.67)
	m.mesh.material = mat; b.add_child(m)
	b.position = pos; add_child(b); blocks.append(b)

func _add_button(pos: Vector3) -> StaticBody3D:
	var b = StaticBody3D.new()
	var s = CollisionShape3D.new(); s.shape = BoxShape3D.new(); s.shape.size = Vector3(0.3, 0.3, 0.3); b.add_child(s)
	var m = MeshInstance3D.new(); m.mesh = BoxMesh.new()
	m.mesh.size = Vector3(0.3, 0.3, 0.3)
	var mat = StandardMaterial3D.new(); mat.albedo_color = Color(1, 0.27, 0.27)
	mat.emission_enabled = true; mat.emission = Color(1, 0.27, 0.27); mat.emission_energy_multiplier = 0.3
	m.mesh.material = mat; b.add_child(m)
	b.position = pos; b.set_meta("pressed", false); b.set_meta("door", null); b.set_meta("doors", []); b.set_meta("timeline", "any"); b.set_meta("causal_id", ""); add_child(b); buttons.append(b)
	return b

func _add_enemy(pos: Vector3) -> void:
	var e = CharacterBody3D.new()
	e.name = "Ghost"
	e.set_script(load("res://scripts/enemy.gd"))
	var s = CollisionShape3D.new()
	var cap = CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.0
	s.shape = cap
	s.position.y = 0.7
	e.add_child(s)
	e.add_to_group("enemy")
	e.position = pos
	add_child(e)
	enemies.append(e)

func _add_exit(pos: Vector3) -> void:
	var r = MeshInstance3D.new(); r.mesh = TorusMesh.new()
	r.mesh.inner_radius = 0.6; r.mesh.outer_radius = 0.68
	var mat = StandardMaterial3D.new(); mat.albedo_color = Color(1, 0.84, 0)
	mat.emission_enabled = true; mat.emission = Color(1, 0.84, 0); mat.emission_energy_multiplier = 0.8
	r.mesh.material = mat; r.position = pos; add_child(r)

func _add_portals(configs: Array) -> void:
	for config in configs:
		if not (config is Dictionary):
			continue
		var from_cell := _to_cell(config.get("from", Vector2i.ZERO))
		var to_cell := _to_cell(config.get("to", Vector2i.ZERO))
		if not _is_walkable_cell(from_cell) or not _is_walkable_cell(to_cell):
			continue
		var portal := Node3D.new()
		portal.name = str(config.get("name", "Portal"))
		var from_world := cell_to_world(from_cell)
		var to_world := cell_to_world(to_cell)
		portal.position = Vector3(from_world.x, 0.08, from_world.z)
		portal.set_meta("from_cell", from_cell)
		portal.set_meta("to_cell", to_cell)
		portal.set_meta("target_pos", Vector3(to_world.x, 1.6, to_world.z))
		var ring := MeshInstance3D.new()
		ring.mesh = TorusMesh.new()
		ring.mesh.inner_radius = 0.48
		ring.mesh.outer_radius = 0.62
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.58, 0.25, 1.0, 0.78)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.emission_enabled = true
		mat.emission = Color(0.58, 0.25, 1.0)
		mat.emission_energy_multiplier = 1.1
		ring.mesh.material = mat
		ring.rotation.x = PI / 2.0
		ring.position.y = 0.02
		portal.add_child(ring)
		var core := MeshInstance3D.new()
		core.mesh = CylinderMesh.new()
		core.mesh.top_radius = 0.42
		core.mesh.bottom_radius = 0.42
		core.mesh.height = 0.05
		core.mesh.material = mat
		core.position.y = 0.03
		portal.add_child(core)
		add_child(portal)
		portals.append(portal)

func _update_portals(delta: float) -> void:
	if _portal_cooldown > 0.0:
		_portal_cooldown -= delta
		return
	if portals.is_empty() or not is_inside_tree():
		return
	for node in get_tree().get_nodes_in_group("player"):
		if not (node is Node3D) or not is_instance_valid(node):
			continue
		if teleport_player_if_on_portal(node as Node3D):
			return

func teleport_player_if_on_portal(player_node: Node3D) -> bool:
	if player_node == null or not is_instance_valid(player_node) or portals.is_empty():
		return false
	for portal in portals:
		if not is_instance_valid(portal):
			continue
		var portal_node := portal as Node3D
		if portal_node == null:
			continue
		var portal_pos: Vector3 = portal_node.position
		var portal_flat := Vector2(portal_pos.x, portal_pos.z)
		var player_flat := Vector2(player_node.position.x, player_node.position.z)
		if player_flat.distance_to(portal_flat) <= TILE_SIZE * 0.45:
			player_node.position = portal_node.get_meta("target_pos") as Vector3
			if player_node is CharacterBody3D:
				(player_node as CharacterBody3D).velocity = Vector3.ZERO
			_portal_cooldown = 0.75
			return true
	return false

func interact_with_button(btn: StaticBody3D, actor_timeline: String = "present") -> bool:
	if not _target_matches_timeline(str(btn.get_meta("timeline", "any")), actor_timeline):
		_last_interaction_message = "这个机关属于另一条时间线"
		return false
	if btn.get_meta("pressed"):
		_last_interaction_message = "按钮已经启动"
		return false
	btn.set_meta("pressed", true)
	_last_interaction_message = "按钮已启动"
	var d: StaticBody3D = btn.get_meta("door") if btn.has_meta("door") else null
	if d: set_door_open(d, true)
	for linked_door in btn.get_meta("doors", []):
		if linked_door:
			set_door_open(linked_door, true)
	_apply_button_close_actions(btn)
	_apply_guard_after_button(btn)
	if btn.has_meta("cell"):
		_apply_causal_links("button", btn.get_meta("cell"), actor_timeline)
	return true

func can_enemy_notice_player(enemy_pos: Vector3, _player_pos: Vector3) -> bool:
	if not has_stages():
		return true
	var stage_idx := get_stage_for_position(enemy_pos)
	if stage_idx < 0 or stage_idx >= _stage_data.size():
		return true
	var stage: Dictionary = _stage_data[stage_idx]
	if not bool(stage.get("guard_after_button", false)):
		return true
	for raw_cell in stage.get("buttons", []):
		var button = buttons_by_cell.get(_to_cell(raw_cell))
		if button and bool(button.get_meta("pressed", false)):
			return false
	return true

func get_last_interaction_message() -> String:
	return _last_interaction_message

func _apply_button_close_actions(btn: StaticBody3D) -> void:
	if not has_stages() or _active_stage < 0 or _active_stage >= _stage_data.size():
		return
	if not btn.has_meta("cell"):
		return
	var button_cell: Vector2i = btn.get_meta("cell")
	var stage: Dictionary = _stage_data[_active_stage]
	for action in stage.get("button_close_doors", []):
		if not (action is Dictionary):
			continue
		if _to_cell(action.get("button", Vector2i.ZERO)) != button_cell:
			continue
		var close_cells: Array = []
		for raw_cell in action.get("doors", []):
			var cell = _to_cell(raw_cell)
			_locked_door_cells[_cell_key(cell)] = true
			close_cells.append(cell)
		set_doors_at_cells(close_cells, false)
		_last_interaction_message = str(action.get("message", _last_interaction_message))

func _apply_guard_after_button(btn: StaticBody3D) -> void:
	if not has_stages() or _active_stage < 0 or _active_stage >= _stage_data.size():
		return
	if not btn.has_meta("cell"):
		return
	var stage: Dictionary = _stage_data[_active_stage]
	if not bool(stage.get("guard_after_button", false)):
		return
	var button_cell: Vector2i = btn.get_meta("cell")
	var matches_stage_button := false
	for raw_cell in stage.get("buttons", []):
		if _to_cell(raw_cell) == button_cell:
			matches_stage_button = true
			break
	if not matches_stage_button:
		return
	var guard_points: Array = stage.get("guard_patrol_points", [])
	if guard_points.is_empty():
		return
	var guard_cell := _to_cell(guard_points[0])
	if not _is_walkable_cell(guard_cell):
		return
	var guard_pos := cell_to_world(guard_cell)
	for enemy in enemies:
		if is_instance_valid(enemy):
			enemy.global_position = guard_pos
			enemy.velocity = Vector3.ZERO
			if enemy.has_method("reset_chase"):
				enemy.reset_chase()

func push_block(block: RigidBody3D, dir: Vector3) -> bool:
	if not is_instance_valid(block) or block.get_meta("moving", false):
		return false
	var axis_dir := Vector3.ZERO
	if abs(dir.x) >= abs(dir.z):
		axis_dir.x = sign(dir.x)
	else:
		axis_dir.z = sign(dir.z)
	if axis_dir == Vector3.ZERO:
		return false
	var target_cell := world_to_cell(block.position + axis_dir * TILE_SIZE)
	if not _can_block_move_to(target_cell, block):
		return false
	var target_world := cell_to_world(target_cell)
	var target_pos := Vector3(target_world.x, 0.5, target_world.z)
	block.set_meta("moving", true)
	block.freeze = true
	block.linear_velocity = Vector3.ZERO
	block.angular_velocity = Vector3.ZERO
	var tween := create_tween()
	tween.tween_property(block, "position", target_pos, 0.16)
	tween.finished.connect(func():
		if is_instance_valid(block):
			block.position = target_pos
			block.freeze = true
			block.linear_velocity = Vector3.ZERO
			block.angular_velocity = Vector3.ZERO
			block.set_meta("moving", false)
	)
	return true

func _can_block_move_to(cell: Vector2i, moving_block: RigidBody3D) -> bool:
	if cell.x < 0 or cell.x >= _grid_h or cell.y < 0 or cell.y >= _grid_w:
		return false
	var tile = _tiles[cell.x][cell.y]
	if tile == 2:
		return false
	if tile == 5:
		var door = doors_by_cell.get(cell)
		if door == null or not door.get_meta("open"):
			return false
	for block in blocks:
		if block == moving_block or not is_instance_valid(block):
			continue
		if world_to_cell(block.position) == cell:
			return false
	return tile >= 1 and tile <= 10

func is_near_exit(pos: Vector3) -> bool:
	return pos.distance_to(exit_point) < 1.5

func has_stages() -> bool:
	return not _stage_data.is_empty()

func activate_stage(stage_idx: int) -> void:
	if not has_stages(): return
	_active_stage = clampi(stage_idx, 0, _stage_data.size() - 1)
	for i in range(_stage_data.size()):
		var stage = _stage_data[i]
		if i != _active_stage:
			set_doors_at_cells(stage.get("exit_doors", []), false)
	for i in range(_active_stage + 1):
		var stage = _stage_data[i]
		var lock_cells: Array = []
		for raw_cell in stage.get("lock_doors", []):
			var cell = _to_cell(raw_cell)
			_locked_door_cells[_cell_key(cell)] = true
			lock_cells.append(cell)
		set_doors_at_cells(lock_cells, false)
	var active_stage: Dictionary = _stage_data[_active_stage]
	var open_cells: Array = []
	for raw_cell in active_stage.get("initial_open_doors", []):
		var cell = _to_cell(raw_cell)
		if not _locked_door_cells.has(_cell_key(cell)):
			open_cells.append(cell)
	set_doors_at_cells(open_cells, true)

func update_stage_doors(stage_idx: int, used_skills: Dictionary) -> void:
	if not has_stages(): return
	if stage_idx < 0 or stage_idx >= _stage_data.size(): return
	var stage = _stage_data[stage_idx]
	var ready = is_stage_ready(stage_idx, used_skills)
	if ready and bool(stage.get("latch_when_ready", false)):
		_latched_stage_doors[stage_idx] = true
		ready = true
	var update_cells: Array = []
	for raw_cell in stage.get("exit_doors", []):
		var cell = _to_cell(raw_cell)
		if not _locked_door_cells.has(_cell_key(cell)):
			update_cells.append(cell)
	set_doors_at_cells(update_cells, ready)

func is_stage_ready(stage_idx: int, used_skills: Dictionary) -> bool:
	if not has_stages(): return true
	if stage_idx < 0 or stage_idx >= _stage_data.size(): return false
	if _is_stage_latched(stage_idx):
		return true
	var stage = _stage_data[stage_idx]
	for raw_cell in stage.get("plates", []):
		var plate = plates_by_cell.get(_to_cell(raw_cell))
		if not plate or not plate.get_meta("pressed"):
			return false
	for raw_cell in stage.get("latch_plates", []):
		var plate = plates_by_cell.get(_to_cell(raw_cell))
		if not plate or not plate.get_meta("pressed"):
			return false
	for raw_cell in stage.get("buttons", []):
		var button = buttons_by_cell.get(_to_cell(raw_cell))
		if not button or not button.get_meta("pressed"):
			return false
	for skill in stage.get("required_skills", []):
		match str(skill):
			"any_time":
				if not used_skills.get("clone", false) and not used_skills.get("rewind", false) and not used_skills.get("freeze", false):
					return false
			_:
				if not used_skills.get(str(skill), false):
					return false
	return true

func _is_stage_latched(stage_idx: int) -> bool:
	return bool(_latched_stage_doors.get(stage_idx, false))

func get_stage_for_position(pos: Vector3) -> int:
	if not has_stages(): return 0
	var cell = world_to_cell(pos)
	for i in range(_stage_data.size()):
		var stage = _stage_data[i]
		if _stage_contains_cell(stage, cell):
			return i
	return _active_stage

func get_stage_name(stage_idx: int) -> String:
	if not has_stages() or stage_idx < 0 or stage_idx >= _stage_data.size(): return ""
	return str(_stage_data[stage_idx].get("name", "阶段 " + str(stage_idx + 1)))

func get_stage_hint(stage_idx: int) -> String:
	if not has_stages() or stage_idx < 0 or stage_idx >= _stage_data.size(): return ""
	return str(_stage_data[stage_idx].get("hint", ""))

func get_stage_ghost_spawn(stage_idx: int) -> Vector3:
	if not has_stages() or stage_idx < 0 or stage_idx >= _stage_data.size():
		return Vector3.ZERO
	var stage = _stage_data[stage_idx]
	if not stage.has("ghost_spawn"):
		return Vector3.ZERO
	return cell_to_world(_to_cell(stage["ghost_spawn"]))

func move_enemies_to_stage(stage_idx: int) -> void:
	var target = get_stage_ghost_spawn(stage_idx)
	if target == Vector3.ZERO: return
	for enemy in enemies:
		if is_instance_valid(enemy):
			enemy.global_position = target
			enemy.velocity = Vector3.ZERO
			if enemy.has_method("reset_chase"):
				enemy.reset_chase()

func get_nearest_enemy_distance(pos: Vector3) -> float:
	var best := INF
	var player_flat := Vector2(pos.x, pos.z)
	for enemy in enemies:
		if is_instance_valid(enemy):
			var enemy_flat := Vector2(enemy.global_position.x, enemy.global_position.z)
			best = min(best, player_flat.distance_to(enemy_flat))
	return best

func get_enemy_state_name() -> String:
	for enemy in enemies:
		if is_instance_valid(enemy) and enemy.has_method("get_state_name"):
			return str(enemy.call("get_state_name"))
	return ""

func sanitize_rewind_target(current_pos: Vector3, target_pos: Vector3) -> Vector3:
	if not has_stages(): return target_pos
	var target_stage = get_stage_for_position(target_pos)
	if target_stage != _active_stage:
		return current_pos
	var target_cell = world_to_cell(target_pos)
	if not _is_walkable_cell(target_cell):
		return current_pos
	return target_pos

func get_route_waypoint(raw_pos: Vector3, stage_idx: int) -> Dictionary:
	var raw_cell := world_to_cell(raw_pos)
	var cell := raw_cell if _is_walkable_cell(raw_cell) else _nearest_walkable_cell(raw_cell)
	if cell.x < 0:
		return {"ok": false, "pos": Vector3.ZERO}
	if has_stages():
		var target_stage := clampi(stage_idx, 0, _stage_data.size() - 1)
		if target_stage != _active_stage:
			target_stage = _active_stage
		if target_stage < 0 or target_stage >= _stage_data.size():
			return {"ok": false, "pos": Vector3.ZERO}
		if not _stage_contains_cell(_stage_data[target_stage], cell):
			return {"ok": false, "pos": Vector3.ZERO}
	return {"ok": true, "pos": cell_to_world(cell)}

func world_to_cell(pos: Vector3) -> Vector2i:
	var row = int(floor((pos.z + _grid_hh) / TILE_SIZE))
	var col = int(floor((pos.x + _grid_hw) / TILE_SIZE))
	return Vector2i(clampi(row, 0, max(0, _grid_h - 1)), clampi(col, 0, max(0, _grid_w - 1)))

func cell_to_world(cell: Vector2i) -> Vector3:
	var x = cell.y * TILE_SIZE - _grid_hw + TILE_SIZE / 2.0
	var z = cell.x * TILE_SIZE - _grid_hh + TILE_SIZE / 2.0
	return Vector3(x, 0.7, z)

func get_path_world(from_pos: Vector3, to_pos: Vector3) -> Array:
	if _tiles.is_empty(): return []
	var start = _nearest_walkable_cell(world_to_cell(from_pos))
	var goal = _nearest_walkable_cell(world_to_cell(to_pos))
	if start.x < 0 or goal.x < 0: return []
	if start == goal: return [cell_to_world(goal)]
	var q: Array = [start]
	var visited: Dictionary = {}
	var came_from: Dictionary = {}
	visited[_cell_key(start)] = true
	var found = false
	while not q.is_empty():
		var cur: Vector2i = q.pop_front()
		if cur == goal:
			found = true
			break
		for dir in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
			var next = cur + dir
			var key = _cell_key(next)
			if not visited.has(key) and _is_walkable_cell(next):
				visited[key] = true
				came_from[key] = cur
				q.append(next)
	if not found: return []
	var cells: Array = []
	var cur_cell = goal
	while cur_cell != start:
		cells.push_front(cur_cell)
		cur_cell = came_from[_cell_key(cur_cell)]
	var world_path: Array = []
	for cell in cells:
		world_path.append(cell_to_world(cell))
	return world_path

func get_search_point_world(center_pos: Vector3, from_pos: Vector3, radius: float = 7.0) -> Vector3:
	if _tiles.is_empty():
		return center_pos
	var center_cell: Vector2i = world_to_cell(center_pos)
	var from_cell: Vector2i = world_to_cell(from_pos)
	var stage_idx: int = get_stage_for_position(center_pos) if has_stages() else -1
	var stage: Dictionary = {}
	if has_stages() and stage_idx >= 0 and stage_idx < _stage_data.size():
		stage = _stage_data[stage_idx]
	var cell_radius: int = max(2, int(ceil(radius / TILE_SIZE)))
	for _attempt in range(40):
		var candidate := Vector2i(
			center_cell.x + randi_range(-cell_radius, cell_radius),
			center_cell.y + randi_range(-cell_radius, cell_radius)
		)
		if _is_walkable_cell(candidate) and _stage_contains_cell(stage, candidate) and _cell_patrol_distance(from_cell, candidate) >= 2:
			return cell_to_world(candidate)
	var fallback := _nearest_walkable_cell(center_cell)
	if fallback.x >= 0 and _stage_contains_cell(stage, fallback):
		return cell_to_world(fallback)
	return get_patrol_point_world(from_pos)

func get_patrol_point_world(from_pos: Vector3) -> Vector3:
	if _tiles.is_empty():
		return from_pos
	var from_cell: Vector2i = world_to_cell(from_pos)
	var stage_idx: int = get_stage_for_position(from_pos) if has_stages() else -1
	var min_col: int = 0
	var max_col: int = int(_grid_w) - 1
	var stage: Dictionary = {}
	var last_row: int = max(0, int(_grid_h) - 1)
	var last_col: int = max(0, int(_grid_w) - 1)
	if has_stages() and stage_idx >= 0 and stage_idx < _stage_data.size():
		stage = _stage_data[stage_idx]
		min_col = int(stage.get("min_col", 0))
		max_col = int(stage.get("max_col", _grid_w - 1))
	var fixed_patrol_point := _get_stage_fixed_patrol_point(stage, from_cell)
	if fixed_patrol_point.x >= 0:
		return cell_to_world(fixed_patrol_point)
	min_col = clampi(min_col, 0, last_col)
	max_col = clampi(max_col, min_col, last_col)
	for _attempt in range(48):
		var candidate: Vector2i = _random_stage_cell(stage, last_row, min_col, max_col)
		if _is_walkable_cell(candidate) and _cell_patrol_distance(from_cell, candidate) >= 6:
			return cell_to_world(candidate)
	for row in range(last_row + 1):
		for col in range(min_col, max_col + 1):
			var candidate := Vector2i(row, col)
			if _is_walkable_cell(candidate) and _stage_contains_cell(stage, candidate) and _cell_patrol_distance(from_cell, candidate) >= 4:
				return cell_to_world(candidate)
	var fallback := _nearest_walkable_cell(from_cell)
	return cell_to_world(fallback) if fallback.x >= 0 else from_pos

func _get_stage_fixed_patrol_point(stage: Dictionary, from_cell: Vector2i) -> Vector2i:
	if stage.is_empty():
		return Vector2i(-1, -1)
	var points: Array = []
	if bool(stage.get("guard_after_button", false)):
		for raw_cell in stage.get("buttons", []):
			var button = buttons_by_cell.get(_to_cell(raw_cell))
			if button and bool(button.get_meta("pressed", false)):
				points = stage.get("guard_patrol_points", [])
				break
	if points.is_empty():
		points = stage.get("patrol_points", [])
	if points.is_empty():
		return Vector2i(-1, -1)
	var best := Vector2i(-1, -1)
	var best_dist := -1
	for raw_point in points:
		var point := _to_cell(raw_point)
		if not _is_walkable_cell(point) or not _stage_contains_cell(stage, point):
			continue
		var dist := _cell_patrol_distance(from_cell, point)
		if dist > best_dist:
			best_dist = dist
			best = point
	return best

func _stage_contains_cell(stage: Dictionary, cell: Vector2i) -> bool:
	var bounds: Array = stage.get("bounds", [])
	if not bounds.is_empty():
		for raw_rect in bounds:
			if _cell_in_rect(cell, raw_rect):
				return true
		return false
	return cell.y >= int(stage.get("min_col", 0)) and cell.y <= int(stage.get("max_col", _grid_w - 1))

func _cell_in_rect(cell: Vector2i, raw_rect: Variant) -> bool:
	if not (raw_rect is Array) or raw_rect.size() < 4:
		return false
	var r1: int = min(int(raw_rect[0]), int(raw_rect[2]))
	var c1: int = min(int(raw_rect[1]), int(raw_rect[3]))
	var r2: int = max(int(raw_rect[0]), int(raw_rect[2]))
	var c2: int = max(int(raw_rect[1]), int(raw_rect[3]))
	return cell.x >= r1 and cell.x <= r2 and cell.y >= c1 and cell.y <= c2

func _random_stage_cell(stage: Dictionary, last_row: int, min_col: int, max_col: int) -> Vector2i:
	var bounds: Array = stage.get("bounds", [])
	if not bounds.is_empty():
		var raw_rect = bounds[randi_range(0, bounds.size() - 1)]
		if raw_rect is Array and raw_rect.size() >= 4:
			var r1: int = clampi(min(int(raw_rect[0]), int(raw_rect[2])), 0, last_row)
			var c1: int = clampi(min(int(raw_rect[1]), int(raw_rect[3])), min_col, max_col)
			var r2: int = clampi(max(int(raw_rect[0]), int(raw_rect[2])), r1, last_row)
			var c2: int = clampi(max(int(raw_rect[1]), int(raw_rect[3])), c1, max_col)
			return Vector2i(randi_range(r1, r2), randi_range(c1, c2))
	return Vector2i(randi_range(0, last_row), randi_range(min_col, max_col))

func _nearest_walkable_cell(cell: Vector2i) -> Vector2i:
	if _is_walkable_cell(cell): return cell
	for radius in range(1, 8):
		for dr in range(-radius, radius + 1):
			for dc in range(-radius, radius + 1):
				if abs(dr) != radius and abs(dc) != radius:
					continue
				var candidate = Vector2i(cell.x + dr, cell.y + dc)
				if _is_walkable_cell(candidate):
					return candidate
	return Vector2i(-1, -1)

func _cell_patrol_distance(a: Vector2i, b: Vector2i) -> int:
	return abs(a.x - b.x) + abs(a.y - b.y)

func _is_walkable_cell(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.x >= _grid_h or cell.y < 0 or cell.y >= _grid_w:
		return false
	var tile = _tiles[cell.x][cell.y]
	if tile == 2:
		return false
	if tile == 5:
		var door = doors_by_cell.get(cell)
		return door != null and door.get_meta("open")
	if tile == 6:
		return false
	return tile >= 1 and tile <= 10

func _to_cell(raw_cell: Variant) -> Vector2i:
	if raw_cell is Vector2i:
		return raw_cell
	if raw_cell is Vector2:
		return Vector2i(int(raw_cell.x), int(raw_cell.y))
	if raw_cell is Array and raw_cell.size() >= 2:
		return Vector2i(int(raw_cell[0]), int(raw_cell[1]))
	return Vector2i.ZERO

func _cell_key(cell: Vector2i) -> String:
	return str(cell.x) + "," + str(cell.y)

func set_plate_check_positions(positions: Array) -> void:
	var targets: Array = []
	for position in positions:
		targets.append({"pos": position, "type": "player"})
	set_plate_check_targets(targets)

func set_plate_check_targets(targets: Array) -> void:
	_plate_check_targets = targets.duplicate()
	for block in blocks:
		if is_instance_valid(block):
			_plate_check_targets.append({"pos": block.position, "type": "block"})
	if is_inside_tree():
		var tree := get_tree()
		for group_name in ["stone"]:
			for node in tree.get_nodes_in_group(group_name):
				if node is Node3D and is_instance_valid(node):
					_plate_check_targets.append({"pos": (node as Node3D).global_position, "type": "stone"})
	for plate in plates:
		var was = plate.get_meta("pressed")
		var now = false
		for target in _plate_check_targets:
			if not (target is Dictionary):
				continue
			var p: Vector3 = target.get("pos", Vector3.ZERO)
			if not _target_matches_plate(str(plate.get_meta("trigger_type", "any")), str(target.get("type", "any"))):
				continue
			if not _target_matches_timeline(str(plate.get_meta("timeline", "any")), str(target.get("timeline", "present"))):
				continue
			if Vector2(p.x, p.z).distance_to(Vector2(plate.position.x, plate.position.z)) < TILE_SIZE * 0.4:
				now = true; break
		if now != was:
			plate.set_meta("pressed", now)
			if now:
				_apply_causal_links("plate", world_to_cell(plate.position), str(plate.get_meta("timeline", "any")))
			var linked_nodes: Array = []
			var door = plate.get_meta("door") if plate.has_meta("door") else null
			if door:
				linked_nodes.append(door)
			for linked_door in plate.get_meta("doors", []):
				if linked_door:
					linked_nodes.append(linked_door)
			_set_door_nodes_open(linked_nodes, now)

func _target_matches_plate(trigger_type: String, target_type: String) -> bool:
	match trigger_type:
		"clone":
			return target_type == "clone"
		"block", "box":
			return target_type == "block" or target_type == "box" or target_type == "stone"
		"player":
			return target_type == "player"
		_:
			return true

func _target_matches_timeline(interactive_timeline: String, actor_timeline: String) -> bool:
	if not _timeline_enabled:
		return true
	return interactive_timeline == "any" or actor_timeline == "any" or interactive_timeline == actor_timeline

func is_timeline_enabled() -> bool:
	return _timeline_enabled

func set_current_timeline(timeline: String) -> void:
	_current_timeline = "past" if timeline == "past" else "present"

func get_current_timeline() -> String:
	return _current_timeline

func get_stage_patrol_points(stage_idx: int = 0) -> Array:
	if stage_idx < 0 or stage_idx >= _stage_data.size():
		return []
	return _stage_data[stage_idx].get("patrol_points", [])

func get_causal_status_text() -> String:
	if _causal_links.is_empty():
		return ""
	if _has_causal_link_id("relay_bridge") and _has_causal_link_id("bell_patrol"):
		if _is_stage_latched(0):
			return "因果闭合：最终门已锁定开启，直接前往出口"
		var relay_done := _is_causal_link_done("relay_bridge")
		var bell_done := _is_causal_link_done("bell_patrol")
		var memory_pressed := _is_plate_pressed_by_id("memory_plate")
		var reality_pressed := _is_plate_pressed_by_id("reality_plate")
		if not relay_done:
			return "步骤1/3：Tab到过去，按Q录一段动作去启动“过去继电器”"
		if not bell_done:
			return "步骤2/3：在过去启动“过去诱导钟”，改写现在鬼魂路线"
		if not memory_pressed and not reality_pressed:
			return "步骤3/3：让过去克隆停在记忆板，再Tab回现在踩现实板"
		if memory_pressed and not reality_pressed:
			return "步骤3/3：记忆板已保持，Tab回现在站到现实板"
		if reality_pressed and not memory_pressed:
			return "步骤3/3：现实板已踩住，还缺过去克隆停在记忆板"
		return "因果闭合：最终门已解锁，前往出口"
	var done := 0
	var total := 0
	for i in range(_causal_links.size()):
		var link = _causal_links[i]
		if not (link is Dictionary):
			continue
		total += 1
		if bool(_causal_state.get(_causal_link_key(i, link), false)):
			done += 1
	return "因果节点 " + str(done) + "/" + str(total) if total > 0 else ""

func _has_causal_link_id(link_id: String) -> bool:
	for raw_link in _causal_links:
		if raw_link is Dictionary and str(raw_link.get("id", "")) == link_id:
			return true
	return false

func _is_causal_link_done(link_id: String) -> bool:
	for i in range(_causal_links.size()):
		var raw_link = _causal_links[i]
		if not (raw_link is Dictionary):
			continue
		var link: Dictionary = raw_link
		if str(link.get("id", "")) == link_id:
			return bool(_causal_state.get(_causal_link_key(i, link), false))
	return false

func _is_plate_pressed_by_id(plate_id: String) -> bool:
	for plate in plates:
		if is_instance_valid(plate) and str(plate.get_meta("causal_id", "")) == plate_id:
			return bool(plate.get_meta("pressed", false))
	return false

func _apply_causal_links(trigger_type: String, trigger_cell: Vector2i, trigger_timeline: String) -> void:
	for i in range(_causal_links.size()):
		var raw_link = _causal_links[i]
		if not (raw_link is Dictionary):
			continue
		var link: Dictionary = raw_link
		if str(link.get("trigger", "")) != trigger_type:
			continue
		if _to_cell(link.get("pos", Vector2i.ZERO)) != trigger_cell:
			continue
		if str(link.get("timeline", "any")) != "any" and str(link.get("timeline", "any")) != trigger_timeline:
			continue
		var key := _causal_link_key(i, link)
		if bool(link.get("once", true)) and bool(_causal_state.get(key, false)):
			continue
		_causal_state[key] = true
		for action in link.get("actions", []):
			if action is Dictionary:
				_apply_causal_action(action)
		_last_interaction_message = str(link.get("message", _last_interaction_message))

func _causal_link_key(index: int, link: Dictionary) -> String:
	return str(link.get("id", "link_" + str(index)))

func _apply_causal_action(action: Dictionary) -> void:
	match str(action.get("type", "")):
		"open_doors":
			set_doors_at_cells(action.get("doors", []), true)
		"close_doors":
			set_doors_at_cells(action.get("doors", []), false)
		"set_patrol_points":
			var stage_idx := int(action.get("stage", _active_stage))
			if stage_idx >= 0 and stage_idx < _stage_data.size():
				var stage: Dictionary = _stage_data[stage_idx]
				stage["patrol_points"] = action.get("points", [])
				_stage_data[stage_idx] = stage
				if action.has("move_enemy_to"):
					var target := cell_to_world(_to_cell(action["move_enemy_to"]))
					for enemy in enemies:
						if is_instance_valid(enemy):
							if enemy.is_inside_tree():
								enemy.global_position = target
							else:
								enemy.position = target
							enemy.velocity = Vector3.ZERO
							if enemy.has_method("reset_chase"):
								enemy.reset_chase()

func get_nearest_interactable(player_pos: Vector3, actor_timeline: String = "present", include_wrong_timeline: bool = false) -> Variant:
	var best = null; var md = 2.5
	for btn in buttons:
		if not include_wrong_timeline and not _target_matches_timeline(str(btn.get_meta("timeline", "any")), actor_timeline):
			continue
		var d = player_pos.distance_to(btn.position); if d < md: md = d; best = {"type": "button", "node": btn}
	for blk in blocks:
		var d = player_pos.distance_to(blk.position); if d < md: md = d; best = {"type": "block", "node": blk}
	return best
