extends SceneTree

const LEVEL_DATA_PATH = "res://scripts/level_data.gd"
const LEVEL_BUILDER_PATH = "res://scripts/level.gd"
const MAIN_PATH = "res://scripts/main.gd"
const AUDIO_MANAGER_PATH = "res://autoload/audio_manager.gd"
const ENEMY_PATH = "res://scripts/enemy.gd"

class TimelineProbe:
	extends Node
	var frozen := false
	var past := false
	func is_game_playing() -> bool:
		return true
	func is_time_frozen() -> bool:
		return frozen
	func is_past_timeline() -> bool:
		return past

var _failed := false

func _init() -> void:
	var level_data = load(LEVEL_DATA_PATH)
	var builder_script = load(LEVEL_BUILDER_PATH)
	var main_script = load(MAIN_PATH)
	var audio_script = load(AUDIO_MANAGER_PATH)
	var enemy_script = load(ENEMY_PATH)
	if level_data == null or builder_script == null or main_script == null or audio_script == null or enemy_script == null:
		_fail("Core scripts failed to load.")
		quit(1)
		return

	_check_ui_text_scaling()
	_check_freeze_rewind_anchor(main_script)
	_check_route_clone_limits(main_script)
	_check_recorded_clone_replay(main_script)
	_check_audio_pause_controls(audio_script)
	_check_timeline_switch_does_not_freeze_enemy(enemy_script)

	for idx in range(4):
		_check_level(idx, level_data, builder_script)

	if _failed:
		quit(1)
	else:
		print("current_regression_check: ok")
		quit(0)

func _check_ui_text_scaling() -> void:
	_expect(str(ProjectSettings.get_setting("display/window/stretch/mode")) == "canvas_items", "window stretch mode should keep HUD text sharp")
	_expect(str(ProjectSettings.get_setting("display/window/stretch/aspect")) == "expand", "window stretch aspect should preserve crisp canvas UI")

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

func _check_audio_pause_controls(audio_script: Script) -> void:
	var audio := Node.new()
	audio.set_script(audio_script)
	get_root().add_child(audio)
	var sfx := AudioStreamPlayer.new()
	audio.add_child(sfx)
	var active_sfx_players: Array[AudioStreamPlayer] = [sfx]
	audio.set("_active_sfx_players", active_sfx_players)
	audio.call("pause_game_audio")
	_expect(bool(audio.get("_sfx_paused")), "pause_game_audio should mark SFX as paused")
	audio.call("resume_game_audio")
	_expect(not bool(audio.get("_sfx_paused")), "resume_game_audio should mark SFX as resumed")
	audio.call("pause_sfx")
	audio.call("stop_sfx")
	_expect(not bool(audio.get("_sfx_paused")), "stop_sfx should clear paused SFX state")
	_expect((audio.get("_active_sfx_players") as Array).is_empty(), "stop_sfx should clear active SFX players")
	audio.queue_free()

func _check_timeline_switch_does_not_freeze_enemy(enemy_script: Script) -> void:
	var probe := TimelineProbe.new()
	get_root().add_child(probe)
	var ghost := CharacterBody3D.new()
	ghost.set_script(enemy_script)
	get_root().add_child(ghost)
	ghost.set("main_game", probe)
	probe.past = true
	probe.frozen = false
	_expect(float(ghost.call("_get_speed_mult")) == 1.0, "timeline switching should not freeze ghosts; only Shift freeze should")
	probe.frozen = true
	_expect(float(ghost.call("_get_speed_mult")) == 0.0, "Shift freeze should still stop ghosts")
	ghost.queue_free()
	probe.queue_free()

func _check_route_clone_limits(main_script: Script) -> void:
	var game := Node.new()
	game.set_script(main_script)
	get_root().add_child(game)
	var raw_points: Array = []
	for i in range(12):
		raw_points.append(Vector3(float(i + 1), 0.7, 0.0))
	var trimmed: Array = game.call("_trim_route_waypoints", Vector3.ZERO, raw_points)
	_expect(trimmed.size() == 8, "route clone should cap planned waypoints at 8")
	var far_points := [Vector3(50.0, 0.7, 0.0)]
	var far_trimmed: Array = game.call("_trim_route_waypoints", Vector3.ZERO, far_points)
	_expect(far_trimmed.is_empty(), "route clone should reject a route longer than the 14 second action budget")
	game.queue_free()

func _check_recorded_clone_replay(main_script: Script) -> void:
	var game := Node.new()
	game.set_script(main_script)
	get_root().add_child(game)
	var test_player := CharacterBody3D.new()
	game.add_child(test_player)
	test_player.position = Vector3.ZERO
	game.set("player", test_player)
	var test_level_node := Node.new()
	game.add_child(test_level_node)
	game.set("level_node", test_level_node)
	game.set("_clones_used_this_level", 0)
	game.call("_spawn_recorded_clone", [
		{"time": 0.0, "position": Vector3(0.0, 1.6, 0.0), "rotation": 0.0},
		{"time": 1.0, "position": Vector3(4.0, 1.6, 0.0), "rotation": 0.0},
	])
	var clones: Array = game.get("_clones")
	_expect(clones.size() == 1, "recorded clone should spawn from recorded frames")
	if clones.size() == 1:
		var clone: Node3D = clones[0]
		game.call("_update_recorded_clone", clone, 0.5)
		_expect(abs(clone.position.x - 2.0) < 0.05, "recorded clone should replay interpolated player movement")
		_expect(clone.is_in_group("time_clone"), "recorded clone should be visible to ghost decoy logic")
		_expect(bool(clone.get_meta("auto_interact", false)), "recorded clone should auto-interact with buttons")
		var has_lifetime_timer := false
		for child in clone.get_children():
			if child is Timer:
				has_lifetime_timer = true
		_expect(not has_lifetime_timer, "recorded clone should persist at its final position instead of expiring before dual-timeline plates resolve")
		game.call("_update_recorded_clone", clone, 2.0)
		_expect(is_instance_valid(clone), "recorded clone should still exist after replay finishes")
		_expect(not bool(clone.get_meta("recorded_active", false)), "recorded clone should stop moving but keep holding its final position")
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
		_expect(bool(data.get("timeline_enabled", false)), "level 2 must enable timeline switching")
		_expect(builder.has_method("set_current_timeline"), "level 2 builder must expose current timeline setter")
		_expect(builder.has_method("get_causal_status_text"), "level 2 builder must expose causal status")
		_expect(builder.call("has_stages"), "level 2 must use a staged causal machine gate")
		_expect(str(builder.call("get_stage_name", 0)) == "因果机房：三节点校准", "level 2 should expose causal machine stage")
		_expect(str(builder.call("get_causal_status_text")).contains("步骤1/3"), "level 2 objective should explain the first causal step")
		var initial_exit_path: Array = builder.call("get_path_world", spawn, builder.get("exit_point"))
		_expect(initial_exit_path.is_empty(), "level 2 present exit should not be reachable before causal links resolve")
		var button_map: Dictionary = builder.get("buttons_by_cell")
		var plates: Dictionary = builder.get("plates_by_cell")
		var doors: Dictionary = builder.get("doors_by_cell")
		var bridge_door = doors.get(Vector2i(19, 27))
		var final_door = doors.get(Vector2i(8, 45))
		_expect(bridge_door != null, "level 2 causal bridge door missing")
		_expect(final_door != null, "level 2 final gate door missing")
		var relay_button = button_map.get(Vector2i(28, 12))
		var bell_button = button_map.get(Vector2i(10, 15))
		var memory_plate = plates.get(Vector2i(28, 20))
		var reality_plate = plates.get(Vector2i(8, 40))
		_expect(relay_button != null, "level 2 past relay button missing")
		_expect(bell_button != null, "level 2 past lure bell button missing")
		_expect(memory_plate != null, "level 2 past memory plate missing")
		_expect(reality_plate != null, "level 2 present reality plate missing")
		if relay_button != null:
			_expect(relay_button.get_node_or_null("CausalLabel") != null, "level 2 relay should have an in-world label")
			var relay_label := relay_button.get_node_or_null("CausalLabel") as Label3D
			if relay_label != null:
				_expect(not relay_label.fixed_size, "level 2 causal labels should not be fixed-size screen overlays")
				_expect(not relay_label.no_depth_test, "level 2 causal labels should respect depth instead of covering the screen")
				_expect(relay_label.pixel_size <= 0.01, "level 2 causal labels should stay small in world space")
				_expect(not relay_label.visible, "level 2 causal labels should start hidden until the player is nearby")
			var wrong_timeline_prompt = builder.call("get_nearest_interactable", relay_button.position, "present", true)
			_expect(wrong_timeline_prompt != null, "wrong-timeline causal button should still be discoverable for feedback")
		if relay_button != null and bridge_door != null:
			_expect(not bool(builder.call("interact_with_button", relay_button, "present")), "present player should not trigger past relay")
			_expect(not bool(bridge_door.get_meta("open")), "causal bridge should remain closed after wrong-timeline relay attempt")
			_expect(bool(builder.call("interact_with_button", relay_button, "past")), "past clone should trigger relay")
			_expect(bool(bridge_door.get_meta("open")), "past relay should open present causal bridge")
			_expect(str(builder.call("get_causal_status_text")).contains("步骤2/3"), "level 2 objective should advance to lure bell after relay")
			var bridge_path: Array = builder.call("get_path_world", spawn, builder.call("cell_to_world", Vector2i(8, 40)))
			_expect(not bridge_path.is_empty(), "present reality plate should be reachable after causal bridge opens")
		if bell_button != null:
			_expect(bool(builder.call("interact_with_button", bell_button, "past")), "past clone should trigger lure bell")
			var patrol_points: Array = builder.call("get_stage_patrol_points", 0)
			_expect(patrol_points.size() == 3 and patrol_points[0] == [30, 36], "past lure bell should rewrite present ghost patrol points")
			_expect(str(builder.call("get_causal_status_text")).contains("步骤3/3"), "level 2 objective should advance to dual pressure plates after bell")
		if memory_plate != null and reality_plate != null:
			builder.call("set_plate_check_targets", [
				{"pos": builder.call("cell_to_world", Vector2i(28, 20)), "type": "clone", "timeline": "present"},
				{"pos": builder.call("cell_to_world", Vector2i(8, 40)), "type": "player", "timeline": "present"},
			])
			_expect(not bool(builder.call("is_stage_ready", 0, {"clone": true})), "present clone should not satisfy past memory plate")
			builder.call("set_plate_check_targets", [
				{"pos": builder.call("cell_to_world", Vector2i(28, 20)), "type": "clone", "timeline": "past"},
			])
			_expect(not bool(builder.call("is_stage_ready", 0, {"clone": true})), "past memory plate alone should not open final gate")
			_expect(str(builder.call("get_causal_status_text")).contains("现实板"), "level 2 objective should tell player to return to present after memory plate")
			builder.call("set_plate_check_targets", [
				{"pos": builder.call("cell_to_world", Vector2i(28, 20)), "type": "clone", "timeline": "past"},
				{"pos": builder.call("cell_to_world", Vector2i(8, 40)), "type": "player", "timeline": "present"},
			])
			_expect(not bool(builder.call("is_stage_ready", 0, {})), "level 2 final gate should still require clone skill flag")
			_expect(bool(builder.call("is_stage_ready", 0, {"clone": true})), "past memory plate plus present reality plate should solve final gate")
			_expect(str(builder.call("get_causal_status_text")).contains("因果闭合"), "level 2 objective should mark final causal closure")
			var final_closed_path: Array = builder.call("get_path_world", builder.call("cell_to_world", Vector2i(8, 40)), builder.get("exit_point"))
			_expect(final_closed_path.is_empty(), "level 2 exit should remain unreachable before final gate opens")
			builder.call("update_stage_doors", 0, {"clone": true})
			var final_open_path: Array = builder.call("get_path_world", builder.call("cell_to_world", Vector2i(8, 40)), builder.get("exit_point"))
			_expect(not final_open_path.is_empty(), "level 2 exit should be reachable after causal plates open final gate")
			builder.call("set_plate_check_targets", [
				{"pos": builder.call("cell_to_world", Vector2i(28, 20)), "type": "clone", "timeline": "past"},
			])
			_expect(bool(builder.call("is_stage_ready", 0, {})), "level 2 final gate should stay latched after the player leaves the reality plate")
			var final_latched_path: Array = builder.call("get_path_world", builder.call("cell_to_world", Vector2i(8, 40)), builder.get("exit_point"))
			_expect(not final_latched_path.is_empty(), "level 2 exit should remain reachable after final gate latches")
			_expect(str(builder.call("get_causal_status_text")).contains("锁定开启"), "level 2 objective should explain that the final gate is latched")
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
			_expect(not bool(builder.call("can_enemy_notice_player", builder.call("cell_to_world", Vector2i(12, 22)), builder.call("cell_to_world", Vector2i(12, 18)))), "level 3 stage 1 guard should stop chasing after button press")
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
			builder.call("set_plate_check_targets", [{"pos": builder.call("cell_to_world", Vector2i(12, 45)), "type": "block"}])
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
		builder.call("set_plate_check_targets", [{"pos": builder.call("cell_to_world", Vector2i(31, 54)), "type": "clone"}])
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

		var level_4_stage_1_plate = level_4_plates.get(Vector2i(9, 19))
		_expect(level_4_stage_1_plate != null, "level 4 stage 1 block-only plate missing")
		if level_4_stage_1_plate != null:
			builder.call("set_plate_check_targets", [{"pos": builder.call("cell_to_world", Vector2i(9, 19)), "type": "player"}])
			_expect(not bool(builder.call("is_stage_ready", 0, {})), "level 4 stage 1 blue plate should ignore the player")
			builder.call("set_plate_check_targets", [{"pos": builder.call("cell_to_world", Vector2i(9, 19)), "type": "block"}])
			_expect(bool(builder.call("is_stage_ready", 0, {})), "level 4 stage 1 blue plate should accept a block")
			var level_4_stage_1_closed_path: Array = builder.call("get_path_world", builder.call("cell_to_world", Vector2i(14, 6)), builder.call("cell_to_world", Vector2i(14, 28)))
			_expect(level_4_stage_1_closed_path.is_empty(), "level 4 stage 1 exit should not be reachable before block plate opens")
			builder.call("update_stage_doors", 0, {})
			var level_4_stage_1_open_path: Array = builder.call("get_path_world", builder.call("cell_to_world", Vector2i(14, 6)), builder.call("cell_to_world", Vector2i(14, 28)))
			_expect(not level_4_stage_1_open_path.is_empty(), "level 4 stage 1 exit should be reachable after block plate opens")

		builder.call("activate_stage", 1)
		var level_4_stage_2_plate = level_4_plates.get(Vector2i(20, 40))
		_expect(level_4_stage_2_plate != null, "level 4 stage 2 pressure plate missing")
		var level_4_stage_2_closed_path: Array = builder.call("get_path_world", builder.call("cell_to_world", Vector2i(14, 28)), builder.call("cell_to_world", Vector2i(31, 36)))
		_expect(level_4_stage_2_closed_path.is_empty(), "level 4 stage 2 exit should not be reachable before clone gate opens")
		builder.call("set_plate_check_targets", [{"pos": builder.call("cell_to_world", Vector2i(20, 40)), "type": "player"}])
		_expect(not bool(builder.call("is_stage_ready", 1, {"clone": true})), "level 4 stage 2 cyan plate should ignore the player")
		builder.call("set_plate_check_targets", [{"pos": builder.call("cell_to_world", Vector2i(20, 40)), "type": "clone"}])
		_expect(not bool(builder.call("is_stage_ready", 1, {})), "level 4 stage 2 should still require clone")
		_expect(bool(builder.call("is_stage_ready", 1, {"clone": true})), "level 4 stage 2 should open after plate and clone")
		builder.call("update_stage_doors", 1, {"clone": true})
		var level_4_stage_2_open_path: Array = builder.call("get_path_world", builder.call("cell_to_world", Vector2i(14, 28)), builder.call("cell_to_world", Vector2i(31, 36)))
		_expect(not level_4_stage_2_open_path.is_empty(), "level 4 stage 2 exit should be reachable after clone gate opens")
		builder.call("set_plate_check_positions", [])
		_expect(not bool(builder.call("is_stage_ready", 1, {"clone": true})), "level 4 stage 2 gate should close when plate is clear")

		builder.call("activate_stage", 2)
		var level_4_stage_3_clone_plate = level_4_plates.get(Vector2i(41, 31))
		var level_4_stage_3_block_plate = level_4_plates.get(Vector2i(33, 43))
		_expect(level_4_stage_3_clone_plate != null, "level 4 stage 3 clone plate missing")
		_expect(level_4_stage_3_block_plate != null, "level 4 stage 3 block plate missing")
		if level_4_stage_3_clone_plate != null and level_4_stage_3_block_plate != null:
			builder.call("set_plate_check_targets", [{"pos": builder.call("cell_to_world", Vector2i(41, 31)), "type": "clone"}])
			_expect(not bool(builder.call("is_stage_ready", 2, {"clone": true})), "level 4 stage 3 should require both clone and block plates")
			builder.call("set_plate_check_targets", [
				{"pos": builder.call("cell_to_world", Vector2i(41, 31)), "type": "clone"},
				{"pos": builder.call("cell_to_world", Vector2i(33, 43)), "type": "block"},
			])
			_expect(bool(builder.call("is_stage_ready", 2, {"clone": true})), "level 4 stage 3 should open after clone and block plates")
			var level_4_stage_3_closed_path: Array = builder.call("get_path_world", builder.call("cell_to_world", Vector2i(31, 36)), builder.call("cell_to_world", Vector2i(36, 54)))
			_expect(level_4_stage_3_closed_path.is_empty(), "level 4 stage 3 exit should not be reachable before color plates open")
			builder.call("update_stage_doors", 2, {"clone": true})
			var level_4_stage_3_open_path: Array = builder.call("get_path_world", builder.call("cell_to_world", Vector2i(31, 36)), builder.call("cell_to_world", Vector2i(36, 54)))
			_expect(not level_4_stage_3_open_path.is_empty(), "level 4 stage 3 exit should be reachable after color plates open")

		builder.call("activate_stage", 3)
		var level_4_stage_4_block_plate = level_4_plates.get(Vector2i(40, 61))
		var level_4_stage_4_clone_plate = level_4_plates.get(Vector2i(28, 66))
		_expect(level_4_stage_4_block_plate != null, "level 4 final block plate missing")
		_expect(level_4_stage_4_clone_plate != null, "level 4 final clone plate missing")
		if level_4_stage_4_block_plate != null and level_4_stage_4_clone_plate != null:
			builder.call("set_plate_check_targets", [
				{"pos": builder.call("cell_to_world", Vector2i(40, 61)), "type": "block"},
				{"pos": builder.call("cell_to_world", Vector2i(28, 66)), "type": "clone"},
			])
			_expect(not bool(builder.call("is_stage_ready", 3, {"clone": true})), "level 4 final gate should still require freeze")
			_expect(not bool(builder.call("is_stage_ready", 3, {"freeze": true})), "level 4 final gate should still require clone")
			_expect(bool(builder.call("is_stage_ready", 3, {"clone": true, "freeze": true})), "level 4 final gate should open after block plate, clone plate, clone, and freeze")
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
