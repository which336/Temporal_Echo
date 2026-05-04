extends SceneTree

const LEVEL_DATA_PATH = "res://scripts/level_data.gd"
const LEVEL_BUILDER_PATH = "res://scripts/level.gd"
const MAIN_PATH = "res://scripts/main.gd"

var _failed := false

func _init() -> void:
	var level_data = load(LEVEL_DATA_PATH)
	var builder_script = load(LEVEL_BUILDER_PATH)
	var main_script = load(MAIN_PATH)
	if level_data == null or builder_script == null or main_script == null:
		_fail("Core scripts failed to load.")
		quit(1)
		return

	_check_freeze_rewind_anchor(main_script)

	for idx in range(4):
		_check_level(idx, level_data, builder_script)

	if _failed:
		quit(1)
	else:
		print("current_regression_check: ok")
		quit(0)

func _check_freeze_rewind_anchor(main_script: Script) -> void:
	var game := Node.new()
	game.set_script(main_script)
	get_root().add_child(game)
	var test_player := CharacterBody3D.new()
	game.add_child(test_player)
	test_player.position = Vector3(99, 1.6, 99)
	game.set("player", test_player)
	var test_level_node := Node.new()
	game.add_child(test_level_node)
	game.set("level_node", test_level_node)
	game.set("game_time", 10.0)
	var planned_rewind := Vector3(3, 1.6, 4)
	game.set("_rewind_history", [
		{"pos": Vector3(-10, 1.6, -10), "time": 6.0},
		{"pos": planned_rewind, "time": 7.2},
		{"pos": Vector3(8, 1.6, 8), "time": 9.6},
	])
	game.call("_start_freeze")
	_expect(game.get("_freeze_rewind_anchor_pos") == planned_rewind, "freeze should lock the existing rewind target, not the current player position")
	game.queue_free()

func _check_level(idx: int, level_data: Object, builder_script: Script) -> void:
	var data: Dictionary = level_data.get_level(idx)
	var builder := Node.new()
	builder.set_script(builder_script)
	get_root().add_child(builder)
	builder.call("build_level", data)

	_expect(data.has("tiles"), "level %d missing tiles" % idx)
	_expect(int(data.get("width", 0)) > 0, "level %d missing width" % idx)
	_expect(int(data.get("height", 0)) > 0, "level %d missing height" % idx)
	_expect(builder.has_method("world_to_cell"), "level builder missing world_to_cell")
	_expect(builder.has_method("cell_to_world"), "level builder missing cell_to_world")
	_expect(builder.has_method("get_path_world"), "level builder missing get_path_world")
	_expect(builder.has_method("get_search_point_world"), "level builder missing get_search_point_world")
	_expect(builder.has_method("get_enemy_state_name"), "level builder missing get_enemy_state_name")

	var spawn: Vector3 = data.get("spawn", Vector3.ZERO)
	var spawn_cell: Vector2i = builder.call("world_to_cell", spawn)
	var spawn_world: Vector3 = builder.call("cell_to_world", spawn_cell)
	_expect(spawn_world != Vector3.ZERO, "level %d spawn cell conversion failed" % idx)

	if idx == 0:
		var exit_world: Vector3 = builder.get("exit_point")
		var closed_path: Array = builder.call("get_path_world", spawn, exit_world)
		_expect(closed_path.is_empty(), "level 1 exit reachable while final gate is closed")
		builder.call("set_doors_at_cells", [Vector2i(1, 45), Vector2i(2, 45), Vector2i(3, 45), Vector2i(4, 45)], true)
		var open_path: Array = builder.call("get_path_world", spawn, exit_world)
		_expect(not open_path.is_empty(), "level 1 exit unreachable after final gate opens")

	if idx == 1:
		_expect(builder.call("has_stages"), "level 2 must use staged block gates")
		_expect(str(builder.call("get_stage_name", 0)) != "", "level 2 stage name missing")
		_expect(not bool(builder.call("is_stage_ready", 0, {})), "level 2 stage 1 should start locked")
		builder.call("set_plate_check_positions", [builder.call("cell_to_world", Vector2i(16, 7))])
		_expect(bool(builder.call("is_stage_ready", 0, {})), "level 2 stage 1 player plate should open gate")
		builder.call("set_plate_check_positions", [])
		_expect(not bool(builder.call("is_stage_ready", 0, {})), "level 2 stage 1 gate should close when plate is clear")
		builder.call("activate_stage", 1)
		var button_map: Dictionary = builder.get("buttons_by_cell")
		var stage_2_button = button_map.get(Vector2i(7, 50))
		_expect(stage_2_button != null, "level 2 stage 2 button missing")
		if stage_2_button != null:
			_expect(bool(builder.call("interact_with_button", stage_2_button)), "level 2 stage 2 button should respond to E")
			_expect(bool(builder.call("is_stage_ready", 1, {})), "level 2 stage 2 button should open gate without hidden freeze requirement")
		builder.call("activate_stage", 2)
		var block_list: Array = builder.get("blocks")
		var level_2_stage_3_block = null
		for block in block_list:
			if builder.call("world_to_cell", block.position) == Vector2i(32, 39):
				level_2_stage_3_block = block
				break
		_expect(level_2_stage_3_block != null, "level 2 stage 3 block missing")
		if level_2_stage_3_block != null:
			var level_2_door_map: Dictionary = builder.get("doors_by_cell")
			var level_2_stage_1_door = level_2_door_map.get(Vector2i(13, 20))
			_expect(level_2_stage_1_door != null, "level 2 stage 1 door missing")
			if level_2_stage_1_door != null:
				level_2_stage_3_block.position = builder.call("cell_to_world", Vector2i(13, 20))
				builder.call("set_door_open", level_2_stage_1_door, true)
				builder.call("set_door_open", level_2_stage_1_door, false)
				_expect(bool(level_2_stage_1_door.get_meta("open")), "occupied door should stay open while close is pending")
				_expect(bool(level_2_stage_1_door.get_meta("pending_close")), "occupied door should mark pending close")
				level_2_stage_3_block.position = builder.call("cell_to_world", Vector2i(32, 39))
				builder.call("_flush_pending_door_closes")
				_expect(not bool(level_2_stage_1_door.get_meta("open")), "pending door should close after occupant leaves")
			_expect(bool(builder.call("push_block", level_2_stage_3_block, Vector3.RIGHT)), "level 2 stage 3 block should move one grid cell")
			level_2_stage_3_block.position = builder.call("cell_to_world", Vector2i(32, 49))
			builder.call("set_plate_check_positions", [])
			_expect(bool(builder.call("is_stage_ready", 2, {})), "level 2 stage 3 block should hold pressure plate")
			level_2_stage_3_block.position = builder.call("cell_to_world", Vector2i(32, 48))
			builder.call("set_plate_check_positions", [])
			_expect(not bool(builder.call("is_stage_ready", 2, {})), "level 2 stage 3 pressure plate should close after block leaves")
		builder.call("activate_stage", 3)
		var level_2_stage_4_button = button_map.get(Vector2i(36, 21))
		_expect(level_2_stage_4_button != null, "level 2 stage 4 button missing")
		if level_2_stage_4_button != null:
			_expect(bool(builder.call("interact_with_button", level_2_stage_4_button)), "level 2 stage 4 button should respond to interact")
			builder.call("set_plate_check_positions", [builder.call("cell_to_world", Vector2i(28, 11))])
			_expect(bool(builder.call("is_stage_ready", 3, {})), "level 2 stage 4 should open after button and body pressure plate without hidden skill requirement")
			builder.call("set_plate_check_positions", [])
			_expect(not bool(builder.call("is_stage_ready", 3, {})), "level 2 stage 4 should close when pressure plate is clear")
	if idx == 2:
		_expect(builder.call("has_stages"), "level 3 must use staged rewind tutorial gates")
		_expect(str(builder.call("get_stage_name", 2)) != "", "level 3 third stage name missing")
		_expect(str(builder.call("get_stage_hint", 0)) != "", "level 3 stage 1 should expose a HUD hint")
		_expect(str(builder.call("get_stage_hint", 1)) != "", "level 3 rewind stage should expose a HUD hint")
		var level_3_buttons: Dictionary = builder.get("buttons_by_cell")
		var level_3_stage_1_button = level_3_buttons.get(Vector2i(16, 7))
		_expect(level_3_stage_1_button != null, "level 3 stage 1 button missing")
		if level_3_stage_1_button != null:
			_expect(bool(builder.call("interact_with_button", level_3_stage_1_button)), "level 3 stage 1 button should respond to interact")
			_expect(not bool(builder.call("is_stage_ready", 0, {})), "level 3 stage 1 should still require freeze")
			_expect(bool(builder.call("is_stage_ready", 0, {"freeze": true})), "level 3 stage 1 should open after button and freeze")
		builder.call("activate_stage", 1)
		var level_3_doors: Dictionary = builder.get("doors_by_cell")
		var level_3_branch_lock = level_3_doors.get(Vector2i(25, 35))
		_expect(level_3_branch_lock != null, "level 3 stage 2 branch lock door missing")
		if level_3_branch_lock != null:
			_expect(bool(level_3_branch_lock.get_meta("open")), "level 3 stage 2 branch lock should start open")
		var level_3_stage_2_button = level_3_buttons.get(Vector2i(32, 35))
		_expect(level_3_stage_2_button != null, "level 3 stage 2 button missing")
		var level_3_plates: Dictionary = builder.get("plates_by_cell")
		var level_3_stage_2_plate = level_3_plates.get(Vector2i(12, 45))
		_expect(level_3_stage_2_plate != null, "level 3 stage 2 pressure plate missing")
		_expect(not bool(builder.call("is_stage_ready", 1, {"rewind": true})), "level 3 stage 2 should not open before button and plate")
		if level_3_stage_2_button != null and level_3_stage_2_plate != null:
			_expect(bool(builder.call("interact_with_button", level_3_stage_2_button)), "level 3 stage 2 button should respond to E")
			if level_3_branch_lock != null:
				_expect(not bool(level_3_branch_lock.get_meta("open")), "level 3 stage 2 branch lock should close after button")
			var level_3_rewind_current: Vector3 = builder.call("cell_to_world", Vector2i(32, 35))
			var sanitized_rewind: Vector3 = builder.call("sanitize_rewind_target", builder.call("cell_to_world", Vector2i(32, 35)), builder.call("cell_to_world", Vector2i(25, 35)))
			_expect(sanitized_rewind == level_3_rewind_current, "level 3 stage 2 blocked rewind target should stay at current position")
			_expect(not bool(builder.call("is_stage_ready", 1, {"rewind": true})), "level 3 stage 2 should still require pressure plate")
			builder.call("set_plate_check_positions", [builder.call("cell_to_world", Vector2i(12, 45))])
			_expect(not bool(builder.call("is_stage_ready", 1, {})), "level 3 stage 2 should still require rewind after button and plate")
			_expect(bool(builder.call("is_stage_ready", 1, {"rewind": true})), "level 3 stage 2 should open after button, plate, and rewind")
			builder.call("set_plate_check_positions", [])
			_expect(not bool(builder.call("is_stage_ready", 1, {"rewind": true})), "level 3 stage 2 gate should close when pressure plate is clear")
		builder.call("activate_stage", 2)
		var level_3_stage_3_plate = level_3_plates.get(Vector2i(31, 54))
		_expect(level_3_stage_3_plate != null, "level 3 final module pressure plate missing")
		var stage_3_entry_path: Array = builder.call("get_path_world", builder.call("cell_to_world", Vector2i(12, 50)), builder.call("cell_to_world", Vector2i(31, 54)))
		_expect(not stage_3_entry_path.is_empty(), "level 3 final module plate should be reachable before final gate opens")
		var stage_3_locked_exit_path: Array = builder.call("get_path_world", builder.call("cell_to_world", Vector2i(12, 50)), builder.get("exit_point"))
		_expect(stage_3_locked_exit_path.is_empty(), "level 3 final exit should not be reachable before clone gate opens")
		builder.call("set_plate_check_positions", [builder.call("cell_to_world", Vector2i(31, 54))])
		_expect(not bool(builder.call("is_stage_ready", 2, {})), "level 3 final gate should still require clone skill")
		_expect(bool(builder.call("is_stage_ready", 2, {"clone": true})), "level 3 final gate should open after clone holds plate")
		builder.call("update_stage_doors", 2, {"clone": true})
		var stage_3_open_exit_path: Array = builder.call("get_path_world", builder.call("cell_to_world", Vector2i(12, 50)), builder.get("exit_point"))
		_expect(not stage_3_open_exit_path.is_empty(), "level 3 final exit should be reachable after clone gate opens")
	if idx == 3:
		_expect(builder.call("has_stages"), "level 4 must use staged combined ability gates")
		_expect(str(builder.call("get_stage_name", 3)) != "", "level 4 fourth stage name missing")
		_expect(str(builder.call("get_stage_hint", 0)) != "", "level 4 freeze stage should expose a HUD hint")
		_expect(str(builder.call("get_stage_hint", 3)) != "", "level 4 final stage should expose a HUD hint")
		var level_4_buttons: Dictionary = builder.get("buttons_by_cell")
		var level_4_plates: Dictionary = builder.get("plates_by_cell")
		var level_4_doors: Dictionary = builder.get("doors_by_cell")

		var level_4_stage_1_button = level_4_buttons.get(Vector2i(9, 19))
		_expect(level_4_stage_1_button != null, "level 4 stage 1 button missing")
		if level_4_stage_1_button != null:
			_expect(bool(builder.call("interact_with_button", level_4_stage_1_button)), "level 4 stage 1 button should respond to interact")
			_expect(not bool(builder.call("is_stage_ready", 0, {})), "level 4 stage 1 should still require freeze")
			_expect(bool(builder.call("is_stage_ready", 0, {"freeze": true})), "level 4 stage 1 should open after button and freeze")
			var level_4_stage_1_closed_path: Array = builder.call("get_path_world", builder.call("cell_to_world", Vector2i(14, 6)), builder.call("cell_to_world", Vector2i(14, 28)))
			_expect(level_4_stage_1_closed_path.is_empty(), "level 4 stage 1 exit should not be reachable before freeze gate opens")
			builder.call("update_stage_doors", 0, {"freeze": true})
			var level_4_stage_1_open_path: Array = builder.call("get_path_world", builder.call("cell_to_world", Vector2i(14, 6)), builder.call("cell_to_world", Vector2i(14, 28)))
			_expect(not level_4_stage_1_open_path.is_empty(), "level 4 stage 1 exit should be reachable after freeze gate opens")

		builder.call("activate_stage", 1)
		var level_4_stage_2_plate = level_4_plates.get(Vector2i(20, 40))
		_expect(level_4_stage_2_plate != null, "level 4 stage 2 pressure plate missing")
		var level_4_stage_2_closed_path: Array = builder.call("get_path_world", builder.call("cell_to_world", Vector2i(14, 28)), builder.call("cell_to_world", Vector2i(31, 36)))
		_expect(level_4_stage_2_closed_path.is_empty(), "level 4 stage 2 exit should not be reachable before clone gate opens")
		builder.call("set_plate_check_positions", [builder.call("cell_to_world", Vector2i(20, 40))])
		_expect(not bool(builder.call("is_stage_ready", 1, {})), "level 4 stage 2 should still require clone")
		_expect(bool(builder.call("is_stage_ready", 1, {"clone": true})), "level 4 stage 2 should open after plate and clone")
		builder.call("update_stage_doors", 1, {"clone": true})
		var level_4_stage_2_open_path: Array = builder.call("get_path_world", builder.call("cell_to_world", Vector2i(14, 28)), builder.call("cell_to_world", Vector2i(31, 36)))
		_expect(not level_4_stage_2_open_path.is_empty(), "level 4 stage 2 exit should be reachable after clone gate opens")
		builder.call("set_plate_check_positions", [])
		_expect(not bool(builder.call("is_stage_ready", 1, {"clone": true})), "level 4 stage 2 gate should close when plate is clear")

		builder.call("activate_stage", 2)
		var level_4_branch_lock = level_4_doors.get(Vector2i(30, 31))
		_expect(level_4_branch_lock != null, "level 4 stage 3 branch lock door missing")
		if level_4_branch_lock != null:
			_expect(bool(level_4_branch_lock.get_meta("open")), "level 4 stage 3 branch lock should start open")
		var level_4_stage_3_button = level_4_buttons.get(Vector2i(41, 31))
		var level_4_stage_3_plate = level_4_plates.get(Vector2i(33, 43))
		_expect(level_4_stage_3_button != null, "level 4 stage 3 button missing")
		_expect(level_4_stage_3_plate != null, "level 4 stage 3 pressure plate missing")
		if level_4_stage_3_button != null:
			_expect(bool(builder.call("interact_with_button", level_4_stage_3_button)), "level 4 stage 3 button should respond to interact")
			if level_4_branch_lock != null:
				_expect(not bool(level_4_branch_lock.get_meta("open")), "level 4 stage 3 branch lock should close after button")
			var level_4_rewind_current: Vector3 = builder.call("cell_to_world", Vector2i(41, 31))
			var level_4_sanitized_rewind: Vector3 = builder.call("sanitize_rewind_target", builder.call("cell_to_world", Vector2i(41, 31)), builder.call("cell_to_world", Vector2i(30, 31)))
			_expect(level_4_sanitized_rewind == level_4_rewind_current, "level 4 stage 3 blocked rewind target should stay at current position")
			builder.call("set_plate_check_positions", [builder.call("cell_to_world", Vector2i(33, 43))])
			_expect(not bool(builder.call("is_stage_ready", 2, {})), "level 4 stage 3 should still require rewind")
			_expect(bool(builder.call("is_stage_ready", 2, {"rewind": true})), "level 4 stage 3 should open after button, plate, and rewind")
			var level_4_stage_3_closed_path: Array = builder.call("get_path_world", builder.call("cell_to_world", Vector2i(31, 36)), builder.call("cell_to_world", Vector2i(36, 54)))
			_expect(level_4_stage_3_closed_path.is_empty(), "level 4 stage 3 exit should not be reachable before rewind gate opens")
			builder.call("update_stage_doors", 2, {"rewind": true})
			var level_4_stage_3_open_path: Array = builder.call("get_path_world", builder.call("cell_to_world", Vector2i(31, 36)), builder.call("cell_to_world", Vector2i(36, 54)))
			_expect(not level_4_stage_3_open_path.is_empty(), "level 4 stage 3 exit should be reachable after rewind gate opens")

		builder.call("activate_stage", 3)
		var level_4_stage_4_button = level_4_buttons.get(Vector2i(28, 64))
		var level_4_stage_4_plate = level_4_plates.get(Vector2i(40, 58))
		_expect(level_4_stage_4_button != null, "level 4 final button missing")
		_expect(level_4_stage_4_plate != null, "level 4 final pressure plate missing")
		if level_4_stage_4_button != null:
			_expect(bool(builder.call("interact_with_button", level_4_stage_4_button)), "level 4 final button should respond to interact")
			builder.call("set_plate_check_positions", [builder.call("cell_to_world", Vector2i(40, 58))])
			_expect(not bool(builder.call("is_stage_ready", 3, {"clone": true})), "level 4 final gate should still require freeze")
			_expect(not bool(builder.call("is_stage_ready", 3, {"freeze": true})), "level 4 final gate should still require clone")
			_expect(bool(builder.call("is_stage_ready", 3, {"clone": true, "freeze": true})), "level 4 final gate should open after button, plate, clone, and freeze")
			var final_closed_path: Array = builder.call("get_path_world", builder.call("cell_to_world", Vector2i(36, 54)), builder.get("exit_point"))
			_expect(final_closed_path.is_empty(), "level 4 exit should not be reachable before final gate opens")
			builder.call("update_stage_doors", 3, {"clone": true, "freeze": true})
			var final_path: Array = builder.call("get_path_world", builder.call("cell_to_world", Vector2i(36, 54)), builder.get("exit_point"))
			_expect(not final_path.is_empty(), "level 4 exit should be reachable after final gate opens")

	var enemy_state := str(builder.call("get_enemy_state_name"))
	_expect(enemy_state == "" or enemy_state in ["巡逻", "追击", "搜索", "冻结"], "level %d enemy state invalid: %s" % [idx, enemy_state])

	print("checked level %d: %s nodes=%d" % [idx + 1, str(data.get("name", "")), builder.get_child_count()])
	builder.queue_free()

func _expect(condition: bool, message: String) -> void:
	if not condition:
		_fail(message)

func _fail(message: String) -> void:
	_failed = true
	push_error(message)
