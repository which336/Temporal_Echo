# ========== Level Data ==========
extends RefCounted

const FLOOR = 1
const WALL = 2
const PLATFORM = 3
const PLATE = 4
const DOOR = 5
const BLOCK = 6
const BUTTON = 7
const SPAWN = 8
const EXIT = 9
const ENEMY = 10

static func get_level(idx: int) -> Dictionary:
	match idx:
		0: return _l1()
		1: return _l2()
		2: return _l3()
		3: return _l4()
		_: return _l1()

static func _l1() -> Dictionary:
	var maze_h = 49
	var maze_w = 49
	var maze_tiles = _gen_reference_photo_maze(maze_h, maze_w, 20260503)
	var links = []

	# Build a sealed exit alcove so the final clone plate cannot be bypassed.
	_carve_rect(maze_tiles, 1, 43, 5, 47, WALL)
	_carve_rect(maze_tiles, 1, 46, 4, 47, FLOOR)
	_carve_rect(maze_tiles, 2, 42, 4, 44, FLOOR)
	var final_gate = []
	for gate_row in range(1, 5):
		_place(maze_tiles, gate_row, 45, DOOR)
		final_gate.append(Vector2i(gate_row, 45))
	_place(maze_tiles, 3, 42, PLATE)
	_link_plate(links, Vector2i(3, 42), final_gate)
	_place(maze_tiles, 47, 1, SPAWN)
	_place(maze_tiles, 25, 25, ENEMY)
	_place(maze_tiles, 2, 47, EXIT)
	return {
		"name": "第1关：鬼魂迷宫入口",
		"objective": "用克隆压住终点前的压力板，打开机关门并躲开鬼魂到达出口。",
		"width": maze_w, "height": maze_h,
		"tiles": maze_tiles, "links": links,
		"plate_types": [
			{"pos": [3, 42], "type": "clone"},
		],
	}

static func _l2() -> Dictionary:
	return _route_clone_slice()

static func _l3() -> Dictionary:
	return _l3_segment()

static func _l4() -> Dictionary:
	return _l4_segment()

static func _route_clone_slice() -> Dictionary:
	var h = 39
	var w = 55
	var t = _maze_grid(h, w)
	var links = []

	_carve_room(t, 5, 4, 33, 50)

	# A single causal machine room: west side is the past workbench, east side is the present exit lane.
	_add_v_wall(t, 27, 5, 33, [])
	_add_v_wall(t, 45, 5, 33, [])
	_add_h_wall(t, 15, 6, 24, [10, 18])
	_add_h_wall(t, 23, 6, 24, [12, 20])
	_add_h_wall(t, 18, 30, 44, [35, 40])
	_add_h_wall(t, 26, 30, 48, [36, 43])

	var bridge_gate = _gate_v(t, 19, 27)
	var final_gate = _gate_v(t, 8, 45)

	_place(t, 30, 8, SPAWN)
	_place(t, 9, 41, ENEMY)

	_place(t, 28, 12, BUTTON) # past relay
	_place(t, 10, 15, BUTTON) # past lure bell
	_place(t, 28, 20, PLATE) # past memory plate
	_place(t, 8, 40, PLATE) # present reality plate
	_place(t, 8, 49, EXIT)

	var stages = [
		{
			"name": "因果机房：三节点校准",
			"bounds": [[5, 4, 33, 50]],
			"exit_doors": final_gate,
			"plates": [[28, 20], [8, 40]],
			"required_skills": ["clone"],
			"latch_when_ready": true,
			"hint": "Tab 切到过去，录制克隆依次启动继电器和诱导钟，最后让克隆停在记忆板；回到现在站上现实板锁定终门。",
			"ghost_spawn": [9, 41],
			"patrol_points": [[9, 41], [8, 40], [12, 42]],
		},
	]

	return {
		"name": "第 2 关：因果机房",
		"objective": "破解时间核心：用过去的自己接通现在的桥、改写鬼魂路线，并同步两块压力板。",
		"width": w, "height": h,
		"tiles": t, "links": links,
		"timeline_enabled": true,
		"stages": stages,
		"button_types": [
			{"pos": [28, 12], "timeline": "past", "id": "past_relay"},
			{"pos": [10, 15], "timeline": "past", "id": "past_bell"},
		],
		"plate_types": [
			{"pos": [28, 20], "type": "clone", "timeline": "past", "id": "memory_plate"},
			{"pos": [8, 40], "type": "player", "timeline": "present", "id": "reality_plate"},
		],
		"causal_links": [
			{
				"id": "relay_bridge",
				"trigger": "button",
				"pos": [28, 12],
				"timeline": "past",
				"message": "过去继电器已接通：现在能量桥开启",
				"actions": [
					{"type": "open_doors", "doors": bridge_gate},
				],
			},
			{
				"id": "bell_patrol",
				"trigger": "button",
				"pos": [10, 15],
				"timeline": "past",
				"message": "过去诱导钟已响：现在鬼魂巡逻路线改写",
				"actions": [
					{"type": "set_patrol_points", "stage": 0, "points": [[30, 36], [30, 44], [24, 39]], "move_enemy_to": [30, 44]},
				],
			},
		],
	}

static func _l2_segment() -> Dictionary:
	var h = 46
	var w = 60
	var t = _maze_grid(h, w)
	var links = []

	# Four connected puzzle blocks, arranged like a simple hand-drawn room graph.
	_carve_room(t, 7, 5, 18, 18)
	_carve_room(t, 4, 32, 19, 52)
	_carve_room(t, 24, 34, 39, 53)
	_carve_room(t, 25, 8, 39, 24)
	_carve_corridor(t, Vector2i(13, 18), Vector2i(13, 32), 3)
	_carve_corridor(t, Vector2i(19, 43), Vector2i(24, 43), 3)
	_carve_corridor(t, Vector2i(32, 34), Vector2i(32, 24), 3)
	_carve_corridor(t, Vector2i(39, 16), Vector2i(43, 16), 3)

	# Internal walls keep each block light, readable, and loop-friendly.
	_add_h_wall(t, 11, 7, 16, [10, 15])
	_add_v_wall(t, 12, 9, 17, [14])
	_add_h_wall(t, 11, 34, 50, [37, 45])
	_add_v_wall(t, 42, 6, 17, [8, 15])
	_add_h_wall(t, 30, 36, 51, [42, 49])
	_add_v_wall(t, 45, 27, 37, [32])
	_add_h_wall(t, 31, 10, 22, [13, 19])
	_add_v_wall(t, 16, 27, 38, [34])

	var gate_1 = _gate_v(t, 13, 20)
	var gate_2 = _gate_h(t, 21, 43)
	var gate_3 = _gate_v(t, 32, 33)
	var gate_exit = _gate_h(t, 40, 16)

	_place(t, 13, 8, SPAWN)
	_place(t, 16, 16, ENEMY)
	_place(t, 16, 7, PLATE)
	_place(t, 16, 9, BLOCK)

	_place(t, 7, 50, BUTTON)

	_place(t, 32, 39, BLOCK)
	_place(t, 32, 49, PLATE)
	_place(t, 27, 51, PLATFORM)

	_place(t, 28, 11, PLATE)
	_place(t, 36, 21, BUTTON)
	_place(t, 43, 16, EXIT)

	var stages = [
		{
			"name": "区块 1：压力板门",
			"bounds": [[7, 5, 18, 20]],
			"exit_doors": gate_1,
			"plates": [[16, 7]],
			"ghost_spawn": [16, 16],
		},
		{
			"name": "区块 2：红色按钮门",
			"bounds": [[4, 21, 21, 52]],
			"exit_doors": gate_2,
			"lock_doors": gate_1,
			"buttons": [[7, 50]],
			"ghost_spawn": [8, 49],
		},
		{
			"name": "区块 3：推箱压板",
			"bounds": [[22, 33, 39, 53]],
			"exit_doors": gate_3,
			"lock_doors": gate_2,
			"plates": [[32, 49]],
			"ghost_spawn": [36, 50],
		},
		{
			"name": "区块 4：组合机关",
			"bounds": [[25, 8, 43, 32]],
			"exit_doors": gate_exit,
			"lock_doors": gate_3,
			"plates": [[28, 11]],
			"buttons": [[36, 21]],
			"hint": "先按红色按钮，再用本体、克隆或箱子压住黄色压力板。",
			"ghost_spawn": [37, 11],
		},
	]

	return {
		"name": "第二关：区块机关迷宫",
		"objective": "完成当前区块机关，穿过单向门进入下一区块。",
		"width": w, "height": h,
		"tiles": t, "links": links,
		"stages": stages,
		"plate_types": [
			{"pos": [32, 49], "type": "block"},
		],
	}

static func _l3_segment() -> Dictionary:
	var h = 42
	var w = 72
	var t = _maze_grid(h, w)
	var links = []

	# Stage 1: readable room with loops and a button that opens the first one-way gate.
	_carve_room(t, 6, 4, 18, 22)
	_carve_corridor(t, Vector2i(12, 22), Vector2i(12, 28), 3)
	_add_h_wall(t, 10, 6, 21, [9, 16])
	_add_v_wall(t, 14, 8, 17, [13])
	_place(t, 12, 6, SPAWN)
	_place(t, 16, 7, BUTTON)
	_place(t, 16, 18, ENEMY)
	var gate_1 = _gate_v(t, 12, 25)

	# Stage 2: the safe route is the upper corridor; the mechanism sits in a lure branch.
	_carve_room(t, 6, 28, 23, 48)
	_carve_corridor(t, Vector2i(12, 28), Vector2i(12, 50), 3)
	_carve_corridor(t, Vector2i(12, 35), Vector2i(32, 35), 3)
	_carve_room(t, 26, 30, 35, 42)
	_add_h_wall(t, 18, 29, 47, [32, 42])
	_add_v_wall(t, 40, 8, 23, [12, 20])
	_place(t, 32, 35, BUTTON)
	_place(t, 12, 45, PLATE)
	_place(t, 12, 43, BLOCK)
	var branch_lock = _gate_h(t, 25, 35)
	var gate_2 = _gate_v(t, 12, 49)

	# Stage 3: final clone plate opens the exit gate.
	_carve_corridor(t, Vector2i(12, 50), Vector2i(12, 58), 3)
	_carve_corridor(t, Vector2i(12, 58), Vector2i(22, 58), 3)
	_carve_room(t, 22, 52, 36, 68)
	_add_h_wall(t, 29, 54, 60, [57])
	_add_h_wall(t, 32, 62, 67, [65])
	_add_v_wall(t, 61, 22, 36, [])
	var final_gate = _gate_v(t, 31, 61)
	_place(t, 31, 54, PLATE)
	_place(t, 34, 66, EXIT)

	var stages = [
		{
			"name": "阶段 1：视线断路器",
			"bounds": [[5, 3, 19, 25]],
			"exit_doors": gate_1,
			"buttons": [[16, 7]],
			"hint": "先绕墙断开鬼魂视线，再按 F 启动红色按钮；需要用 Shift 冻住鬼魂争取开门窗口。",
			"required_skills": ["freeze"],
			"ghost_spawn": [16, 18],
			"patrol_points": [[16, 18], [16, 12], [13, 18]],
			"guard_after_button": true,
			"guard_patrol_points": [[12, 22], [11, 24], [13, 24]],
		},
		{
			"name": "阶段 2：诱导支路回溯",
			"bounds": [[5, 26, 36, 49]],
			"exit_doors": gate_2,
			"lock_doors": gate_1,
			"buttons": [[32, 35]],
			"plates": [[12, 45]],
			"hint": "先把箱子推上蓝板，再进支路按按钮；退路封死后按 R 回溯撤回主路。",
			"initial_open_doors": branch_lock,
			"button_close_doors": [
				{
					"button": [32, 35],
					"doors": branch_lock,
					"message": "退路已封锁，按 R 回溯撤离",
				}
			],
			"required_skills": ["rewind"],
			"ghost_spawn": [16, 42],
		},
		{
			"name": "阶段 3：终点替身",
			"bounds": [[5, 50, 37, 69]],
			"exit_doors": final_gate,
			"lock_doors": gate_2,
			"plates": [[31, 54]],
			"hint": "录制一段克隆路线停在远端青板，本体趁鬼魂巡逻间隙穿过终门。",
			"required_skills": ["clone"],
			"ghost_spawn": [32, 63],
		},
	]

	return {
		"name": "第 3 关：猎影回廊",
		"objective": "利用视线墙、支路诱导和 R 回溯，把鬼魂留在错误路线，再用克隆打开终门。",
		"width": w, "height": h,
		"tiles": t, "links": links,
		"stages": stages,
		"plate_types": [
			{"pos": [12, 45], "type": "block"},
			{"pos": [31, 54], "type": "clone"},
		],
	}

static func _l4_segment() -> Dictionary:
	var h = 50
	var w = 82
	var t = _maze_grid(h, w)
	var links = []

	# Stage 1: introduces blue block-only pressure plates.
	_carve_room(t, 7, 4, 21, 22)
	_carve_corridor(t, Vector2i(14, 22), Vector2i(14, 28), 3)
	_add_h_wall(t, 12, 6, 21, [9])
	_add_v_wall(t, 16, 9, 20, [14])
	_place(t, 14, 6, SPAWN)
	_place(t, 18, 18, ENEMY)
	_place(t, 18, 7, BLOCK)
	_place(t, 9, 19, PLATE)
	var gate_1 = _gate_v(t, 14, 25)

	# Stage 2: introduces cyan clone-only pressure plates. The plate is west of the exit door, which sits in a
	# narrow vertical hall so the stage cannot be bypassed.
	_carve_room(t, 5, 28, 25, 44)
	_carve_corridor(t, Vector2i(14, 28), Vector2i(14, 32), 3)
	_carve_corridor(t, Vector2i(25, 36), Vector2i(31, 36), 3)
	_add_h_wall(t, 13, 30, 43, [34])
	_add_v_wall(t, 37, 8, 24, [20])
	_place(t, 20, 40, PLATE)
	var gate_2 = _gate_h(t, 28, 36)

	# Stage 3: combines a cyan clone plate and a blue block plate.
	_carve_room(t, 31, 25, 44, 47)
	_carve_corridor(t, Vector2i(31, 36), Vector2i(36, 36), 3)
	_carve_corridor(t, Vector2i(36, 47), Vector2i(36, 54), 3)
	_add_h_wall(t, 36, 27, 46, [31])
	_add_v_wall(t, 34, 32, 43, [38])
	_place(t, 41, 31, PLATE)
	_place(t, 33, 43, PLATE)
	_place(t, 43, 27, BLOCK)
	var stage_3_branch_lock = []
	var gate_3 = _gate_v(t, 36, 50)

	# Stage 4: final color-plate chamber. A full-height lock line splits the room, so
	# the exit cannot be reached without the final combined door opening.
	_carve_room(t, 24, 54, 45, 78)
	_carve_corridor(t, Vector2i(36, 54), Vector2i(36, 58), 3)
	_add_h_wall(t, 32, 56, 69, [61])
	_add_v_wall(t, 66, 26, 44, [29, 38])
	_add_v_wall(t, 70, 24, 45, [])
	_place(t, 40, 61, PLATE)
	_place(t, 26, 61, BLOCK)
	_place(t, 28, 66, PLATE)
	_place(t, 35, 76, EXIT)
	var final_gate = _gate_v(t, 35, 70)

	var stages = [
		{
			"name": "阶段 1：重物识别",
			"bounds": [[6, 3, 22, 25]],
			"exit_doors": gate_1,
			"plates": [[9, 19]],
			"hint": "蓝色压力板只能由箱子触发，把箱子推到蓝板上打开通路。",
			"ghost_spawn": [18, 18],
			"patrol_points": [[18, 18], [12, 18], [18, 8], [9, 19]],
		},
		{
			"name": "阶段 2：回响识别",
			"bounds": [[4, 24, 29, 44]],
			"exit_doors": gate_2,
			"lock_doors": gate_1,
			"plates": [[20, 40]],
			"hint": "青色压力板只能由克隆触发，把克隆留在青板上打开通路。",
			"required_skills": ["clone"],
			"ghost_spawn": [8, 41],
			"patrol_points": [[8, 41], [20, 40], [14, 34]],
		},
		{
			"name": "阶段 3：双源压力板",
			"bounds": [[29, 24, 45, 50]],
			"exit_doors": gate_3,
			"lock_doors": gate_2,
			"plates": [[41, 31], [33, 43]],
			"hint": "同时处理青色克隆板和蓝色箱子板：克隆留在远端青板，箱子压住蓝板。",
			"initial_open_doors": stage_3_branch_lock,
			"button_close_doors": [
				{
					"button": [41, 31],
					"doors": stage_3_branch_lock,
					"message": "诱导支路已封锁，按 R 回溯撤回主路",
				}
			],
			"required_skills": ["clone"],
			"ghost_spawn": [40, 43],
			"patrol_points": [[40, 43], [43, 27], [33, 43], [41, 31]],
		},
		{
			"name": "阶段 4：反应炉同步",
			"bounds": [[23, 50, 46, 79]],
			"exit_doors": final_gate,
			"lock_doors": gate_3,
			"plates": [[40, 61], [28, 66]],
			"hint": "最终门要求箱子压蓝板、克隆压青板，并在鬼魂逼近时用 Shift 冻住鬼魂完成穿越。",
			"required_skills": ["clone", "freeze"],
			"ghost_spawn": [28, 58],
			"patrol_points": [[28, 58], [26, 61], [40, 61], [28, 66]],
		},
	]

	return {
		"name": "第 4 关：回响反应炉",
		"objective": "区分箱子板和克隆板，安排实体与回响分工，并用冻结处理最后的追逐压力。",
		"width": w, "height": h,
		"tiles": t, "links": links,
		"stages": stages,
		"plate_types": [
			{"pos": [9, 19], "type": "block"},
			{"pos": [20, 40], "type": "clone"},
			{"pos": [41, 31], "type": "clone"},
			{"pos": [33, 43], "type": "block"},
			{"pos": [40, 61], "type": "block"},
			{"pos": [28, 66], "type": "clone"},
		],
	}

static func _combined_l2_l3_l4() -> Dictionary:
	var segment_2 := _l2_segment()
	var segment_3 := _l3_segment()
	var segment_4 := _l4_segment()
	var gap = 8
	var offset_2 = Vector2i(0, 0)
	var offset_3 = Vector2i(0, int(segment_2.get("width", 0)) + gap)
	var offset_4 = Vector2i(0, offset_3.y + int(segment_3.get("width", 0)) + gap)
	var h = max(max(int(segment_2.get("height", 0)), int(segment_3.get("height", 0))), int(segment_4.get("height", 0))) + 8
	var w = int(segment_2.get("width", 0)) + int(segment_3.get("width", 0)) + int(segment_4.get("width", 0)) + gap * 2
	var t = _maze_grid(h, w)
	var links = []
	var stages = []
	var plate_types = []
	var portals = []

	_copy_segment_tiles(t, segment_2, offset_2, true, false, true)
	_copy_segment_tiles(t, segment_3, offset_3, false, false, false)
	_copy_segment_tiles(t, segment_4, offset_4, false, true, false)

	var l2_exit = _offset_cell(Vector2i(43, 16), offset_2)
	var l3_entry = _offset_cell(Vector2i(12, 6), offset_3)
	var l3_exit = _offset_cell(Vector2i(34, 66), offset_3)
	var l4_entry = _offset_cell(Vector2i(14, 6), offset_4)
	var tunnel_row = h - 3
	_carve_path(t, [l2_exit, Vector2i(tunnel_row, l2_exit.y), Vector2i(tunnel_row, l3_entry.y), l3_entry], 1)
	_carve_path(t, [l3_exit, Vector2i(tunnel_row, l3_exit.y), Vector2i(tunnel_row, l4_entry.y), l4_entry], 1)
	_place(t, l2_exit.x, l2_exit.y, FLOOR)
	_place(t, l3_entry.x, l3_entry.y, FLOOR)
	_place(t, l3_exit.x, l3_exit.y, FLOOR)
	_place(t, l4_entry.x, l4_entry.y, FLOOR)

	stages.append_array(_offset_stages(segment_2.get("stages", []), offset_2))
	stages.append_array(_offset_stages(segment_3.get("stages", []), offset_3))
	stages.append_array(_offset_stages(segment_4.get("stages", []), offset_4))
	if stages.size() > 4:
		var l3_first_stage: Dictionary = stages[4]
		var locks: Array = l3_first_stage.get("lock_doors", [])
		locks.append_array(_offset_cell_array(segment_2.get("stages", [])[3].get("exit_doors", []), offset_2))
		l3_first_stage["lock_doors"] = locks
	if stages.size() > 7:
		var l4_first_stage: Dictionary = stages[7]
		var locks: Array = l4_first_stage.get("lock_doors", [])
		locks.append_array(_offset_cell_array(segment_3.get("stages", [])[2].get("exit_doors", []), offset_3))
		l4_first_stage["lock_doors"] = locks

	links.append_array(_offset_links(segment_2.get("links", []), offset_2))
	links.append_array(_offset_links(segment_3.get("links", []), offset_3))
	links.append_array(_offset_links(segment_4.get("links", []), offset_4))
	plate_types.append_array(_offset_plate_types(segment_2.get("plate_types", []), offset_2))
	plate_types.append_array(_offset_plate_types(segment_3.get("plate_types", []), offset_3))
	plate_types.append_array(_offset_plate_types(segment_4.get("plate_types", []), offset_4))
	portals.append({"name": "PortalToRewindWing", "from": [l2_exit.x, l2_exit.y], "to": [l3_entry.x, l3_entry.y]})
	portals.append({"name": "PortalToColorWing", "from": [l3_exit.x, l3_exit.y], "to": [l4_entry.x, l4_entry.y]})

	return {
		"name": "第 2 关：机关迷宫大关",
		"objective": "连续完成区块机关、回溯撤离、彩色压力板和最终组合门。",
		"width": w, "height": h,
		"tiles": t, "links": links,
		"stages": stages,
		"plate_types": plate_types,
		"portals": portals,
	}

static func _copy_segment_tiles(target: Array, source: Dictionary, offset: Vector2i, keep_spawn: bool, keep_exit: bool, keep_enemy: bool) -> void:
	var tiles: Array = source.get("tiles", [])
	for r in range(tiles.size()):
		for c in range(tiles[r].size()):
			var tile = tiles[r][c]
			if tile == SPAWN and not keep_spawn:
				tile = FLOOR
			elif tile == EXIT and not keep_exit:
				tile = FLOOR
			elif tile == ENEMY and not keep_enemy:
				tile = FLOOR
			target[r + offset.x][c + offset.y] = tile

static func _offset_stages(source_stages: Array, offset: Vector2i) -> Array:
	var result = []
	for raw_stage in source_stages:
		if not (raw_stage is Dictionary):
			continue
		var stage := {}
		for key in raw_stage.keys():
			stage[key] = raw_stage[key]
		for key in ["exit_doors", "lock_doors", "plates", "latch_plates", "buttons", "initial_open_doors", "patrol_points", "guard_patrol_points"]:
			if stage.has(key):
				stage[key] = _offset_cell_array(stage[key], offset)
		if stage.has("ghost_spawn"):
			stage["ghost_spawn"] = _offset_cell_value(stage["ghost_spawn"], offset)
		if stage.has("bounds"):
			stage["bounds"] = _offset_bounds(stage["bounds"], offset)
		if stage.has("button_close_doors"):
			stage["button_close_doors"] = _offset_button_actions(stage["button_close_doors"], offset)
		result.append(stage)
	return result

static func _offset_bounds(bounds: Array, offset: Vector2i) -> Array:
	var result = []
	for bound in bounds:
		if bound is Array and bound.size() >= 4:
			result.append([int(bound[0]) + offset.x, int(bound[1]) + offset.y, int(bound[2]) + offset.x, int(bound[3]) + offset.y])
	return result

static func _offset_button_actions(actions: Array, offset: Vector2i) -> Array:
	var result = []
	for raw_action in actions:
		if not (raw_action is Dictionary):
			continue
		var action := {}
		for key in raw_action.keys():
			action[key] = raw_action[key]
		if action.has("button"):
			action["button"] = _offset_cell_value(action["button"], offset)
		if action.has("doors"):
			action["doors"] = _offset_cell_array(action["doors"], offset)
		result.append(action)
	return result

static func _offset_links(links: Array, offset: Vector2i) -> Array:
	var result = []
	for raw_link in links:
		if not (raw_link is Dictionary):
			continue
		var link := {}
		for key in raw_link.keys():
			link[key] = raw_link[key]
		for key in ["plate_pos", "door_pos", "button_pos"]:
			if link.has(key):
				link[key] = _offset_cell_value(link[key], offset)
		result.append(link)
	return result

static func _offset_plate_types(configs: Array, offset: Vector2i) -> Array:
	var result = []
	for raw_config in configs:
		if not (raw_config is Dictionary):
			continue
		var config := {}
		for key in raw_config.keys():
			config[key] = raw_config[key]
		if config.has("pos"):
			config["pos"] = _offset_cell_value(config["pos"], offset)
		result.append(config)
	return result

static func _offset_cell_array(cells: Array, offset: Vector2i) -> Array:
	var result = []
	for raw_cell in cells:
		result.append(_offset_cell_value(raw_cell, offset))
	return result

static func _offset_cell_value(raw_cell, offset: Vector2i):
	var cell = _to_cell(raw_cell)
	return [cell.x + offset.x, cell.y + offset.y]

static func _offset_cell(cell: Vector2i, offset: Vector2i) -> Vector2i:
	return Vector2i(cell.x + offset.x, cell.y + offset.y)

static func _to_cell(raw_cell) -> Vector2i:
	if raw_cell is Vector2i:
		return raw_cell
	if raw_cell is Vector2:
		return Vector2i(int(raw_cell.x), int(raw_cell.y))
	if raw_cell is Array and raw_cell.size() >= 2:
		return Vector2i(int(raw_cell[0]), int(raw_cell[1]))
	return Vector2i.ZERO

static func _gen_reference_photo_maze(h: int, w: int, seed_val: int) -> Array:
	var rng = RandomNumberGenerator.new()
	rng.seed = seed_val
	var t = _maze_grid(h, w)
	var start = Vector2i(h - 2, 1)
	t[start.x][start.y] = FLOOR
	var stack: Array = [start]
	while not stack.is_empty():
		var cur: Vector2i = stack[stack.size() - 1]
		var dirs = _randomized_maze_dirs(rng)
		var carved = false
		for dir in dirs:
			var next = cur + dir * 2
			if next.x > 0 and next.x < h - 1 and next.y > 0 and next.y < w - 1 and t[next.x][next.y] == WALL:
				var mid = cur + dir
				t[mid.x][mid.y] = FLOOR
				t[next.x][next.y] = FLOOR
				stack.append(next)
				carved = true
				break
		if not carved:
			stack.pop_back()
	
	# Add selected loops so the maze has multiple chase routes instead of one perfect path.
	for r in range(2, h - 2):
		for c in range(2, w - 2):
			if t[r][c] != WALL:
				continue
			var vertical_gap = t[r - 1][c] == FLOOR and t[r + 1][c] == FLOOR
			var horizontal_gap = t[r][c - 1] == FLOOR and t[r][c + 1] == FLOOR
			if (vertical_gap or horizontal_gap) and rng.randi_range(0, 100) < 12:
				t[r][c] = FLOOR
	
	# Match the toy-maze reference with a square outer frame and a few long edge runs.
	_carve_rect(t, h - 2, 1, h - 2, 9, FLOOR)
	_carve_rect(t, 1, w - 9, 1, w - 2, FLOOR)
	_carve_rect(t, 1, 1, 4, 1, FLOOR)
	_carve_rect(t, h - 5, w - 2, h - 2, w - 2, FLOOR)
	for r in range(h):
		t[r][0] = WALL
		t[r][w - 1] = WALL
	for c in range(w):
		t[0][c] = WALL
		t[h - 1][c] = WALL
	return t

static func _randomized_maze_dirs(rng: RandomNumberGenerator) -> Array:
	var pool = [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]
	var dirs = []
	while not pool.is_empty():
		var idx = rng.randi_range(0, pool.size() - 1)
		dirs.append(pool[idx])
		pool.remove_at(idx)
	return dirs

# Helper: find a floor cell near position (r, c), searching outward
static func _find_floor_near(t: Array, r: int, c: int) -> Vector2i:
	var h = t.size(); var w = t[0].size()
	for dist in range(0, 10):
		for dr in range(-dist, dist + 1):
			for dc in range(-dist, dist + 1):
				var nr = clampi(r + dr, 1, h - 2)
				var nc = clampi(c + dc, 1, w - 2)
				if t[nr][nc] == FLOOR:
					return Vector2i(nr, nc)
	return Vector2i(r, c)

static func _maze_grid(h: int, w: int) -> Array:
	var g = []
	g.resize(h)
	for r in range(h):
		g[r] = []
		g[r].resize(w)
		for c in range(w):
			g[r][c] = WALL
	return g

static func _open_grid(h: int, w: int) -> Array:
	var g = []
	g.resize(h)
	for r in range(h):
		g[r] = []
		g[r].resize(w)
		for c in range(w):
			g[r][c] = WALL if r == 0 or c == 0 or r == h - 1 or c == w - 1 else FLOOR
	return g

static func _add_maze_walls(t: Array, walls: Array) -> void:
	for wall in walls:
		if wall.has("r"):
			_add_h_wall(t, wall.r, wall.c1, wall.c2, wall.get("gaps", []))
		elif wall.has("c"):
			_add_v_wall(t, wall.c, wall.r1, wall.r2, wall.get("gaps", []))

static func _add_h_wall(t: Array, r: int, c1: int, c2: int, gaps: Array) -> void:
	for c in range(max(1, c1), min(t[0].size() - 1, c2 + 1)):
		if not gaps.has(c):
			t[r][c] = WALL

static func _add_v_wall(t: Array, c: int, r1: int, r2: int, gaps: Array) -> void:
	for r in range(max(1, r1), min(t.size() - 1, r2 + 1)):
		if not gaps.has(r):
			t[r][c] = WALL

static func _carve_path(t: Array, points: Array, width: int = 3) -> void:
	for i in range(points.size() - 1):
		_carve_corridor(t, points[i], points[i + 1], width)

static func _carve_corridor(t: Array, a: Vector2i, b: Vector2i, width: int = 3) -> void:
	var half = int(width / 2)
	if a.x == b.x:
		_carve_rect(t, a.x - half, min(a.y, b.y), a.x + half, max(a.y, b.y), FLOOR)
	elif a.y == b.y:
		_carve_rect(t, min(a.x, b.x), a.y - half, max(a.x, b.x), a.y + half, FLOOR)
	else:
		_carve_corridor(t, a, Vector2i(a.x, b.y), width)
		_carve_corridor(t, Vector2i(a.x, b.y), b, width)

static func _carve_room(t: Array, r1: int, c1: int, r2: int, c2: int) -> void:
	_carve_rect(t, r1, c1, r2, c2, FLOOR)

static func _carve_rect(t: Array, r1: int, c1: int, r2: int, c2: int, value: int) -> void:
	var h = t.size()
	var w = t[0].size()
	for r in range(max(1, r1), min(h - 1, r2 + 1)):
		for c in range(max(1, c1), min(w - 1, c2 + 1)):
			t[r][c] = value

static func _place(t: Array, r: int, c: int, value: int) -> void:
	if r > 0 and r < t.size() - 1 and c > 0 and c < t[0].size() - 1:
		t[r][c] = value

static func _gate_v(t: Array, r: int, c: int, half: int = 1) -> Array:
	var doors = []
	for rr in range(r - half, r + half + 1):
		_place(t, rr, c, DOOR)
		doors.append(Vector2i(rr, c))
	return doors

static func _gate_h(t: Array, r: int, c: int, half: int = 1) -> Array:
	var doors = []
	for cc in range(c - half, c + half + 1):
		_place(t, r, cc, DOOR)
		doors.append(Vector2i(r, cc))
	return doors

static func _link_plate(links: Array, plate: Vector2i, doors: Array) -> void:
	for door in doors:
		links.append({"type": "plate_door", "plate_pos": [plate.x, plate.y], "door_pos": [door.x, door.y]})

static func _link_button(links: Array, button: Vector2i, doors: Array) -> void:
	for door in doors:
		links.append({"type": "button_door", "button_pos": [button.x, button.y], "door_pos": [door.x, door.y]})

# ========== NARROW MAZE GENERATOR ==========
# Two-pass dense wall generator with consistent gap resolution.
# Horizontal walls at every odd row, vertical walls at every odd column.
# Each wall line has exactly 1 gap; corners resolve to WALL unless gapped.
# Result: 1-tile corridors, clear gap ≈ 2.36 units (player 0.6 wide → tight).
static func _gen_narrow_maze(h: int, w: int, seed_val: int) -> Array:
	var rng = RandomNumberGenerator.new(); rng.seed = seed_val
	# Pass 1: gap positions
	var h_gaps = {} # row → gap column
	var v_gaps = {} # column → gap row
	for r in range(1, h - 1, 2): h_gaps[r] = rng.randi_range(2, w - 3)
	for c in range(1, w - 1, 2): v_gaps[c] = rng.randi_range(2, h - 3)
	# Pass 2: build grid
	var t = _open_grid(h, w)
	for r in range(1, h - 1):
		for c in range(1, w - 1):
			var hw = (r % 2 == 1)
			var vw = (c % 2 == 1)
			if hw and vw:
				if h_gaps.get(r) != c and v_gaps.get(c) != r: t[r][c] = WALL
			elif hw:
				if h_gaps.get(r) != c: t[r][c] = WALL
			elif vw:
				if v_gaps.get(c) != r: t[r][c] = WALL
	# Extra openings for reachability (10% of wall corners → floor)
	for r in range(2, h - 2, 2):
		for c in range(2, w - 2, 2):
			if t[r][c] == WALL and rng.randi_range(0, 100) < 12:
				t[r][c] = FLOOR
	return t

# Find farthest reachable floor cell from a given position (BFS)
static func _find_farthest(t: Array, sr: int, sc: int) -> Vector2i:
	var h = t.size(); var w = t[0].size()
	var q = []; q.append([sr, sc])
	var v = {}; var key = str(sr) + "," + str(sc)
	v[key] = true
	var best = Vector2i(sr, sc)
	while not q.is_empty():
		var cur = q.pop_front()
		for d in [[-1, 0], [1, 0], [0, -1], [0, 1]]:
			var nr = cur[0] + d[0]; var nc = cur[1] + d[1]
			if nr > 0 and nr < h - 1 and nc > 0 and nc < w - 1:
				var k = str(nr) + "," + str(nc)
				if not v.has(k) and t[nr][nc] in [FLOOR, PLATE, BLOCK, BUTTON, ENEMY]:
					v[k] = true
					q.append([nr, nc])
					if nr > h / 2: best = Vector2i(nr, nc)
	return best

# Find floor cell near the specified border
static func _find_border_floor(t: Array, edge: String) -> Vector2i:
	var h = t.size(); var w = t[0].size()
	var rr = range(1, h - 1); var cc = range(1, w - 1)
	if edge == "bottom": rr = range(h - 3, h / 2, -1)
	elif edge == "top": rr = range(3, h / 2)
	elif edge == "right": cc = range(w - 3, w / 2, -1)
	elif edge == "left": cc = range(3, w / 2)
	for r in rr:
		for c in cc:
			if t[r][c] == FLOOR:
				return Vector2i(r, c)
	return Vector2i(h / 2, w / 2)

# Place a small room (clearing) centered at (r, c)
static func _place_room(t: Array, r: int, c: int, rh: int = 2, rw: int = 2) -> void:
	_carve_rect(t, r - rh, c - rw, r + rh, c + rw, FLOOR)

# Place a puzzle segment: plate+door, button+door, or block+plate
static func _place_puzzle(t: Array, links: Array, r: int, c: int,  ptype: String) -> void:
	match ptype:
		"plate_gate":
			_place(t, r, c, PLATE)
			_link_plate(links, Vector2i(r, c), _gate_v(t, r, c + 2))
		"button_gate":
			_place(t, r, c, BUTTON)
			_link_button(links, Vector2i(r, c), _gate_h(t, r - 2, c))
		"block_push":
			_place(t, r, c, BLOCK)
			_place(t, r, c + 2, PLATE)
			_link_plate(links, Vector2i(r, c + 2), _gate_h(t, r + 2, c))

# BFS connectivity check: ensure spawn can reach exit.
# If disconnected, iteratively carve the closest wall to reconnect (max 20 iterations).
static func _ensure_connected(t: Array, sr: int, sc: int, er: int, ec: int) -> void:
	var h = t.size(); var w = t[0].size()
	for _iter in range(20):
		# BFS from start
		var v = {}
		var q = [[sr, sc]]
		v[str(sr) + "," + str(sc)] = true
		while not q.is_empty():
			var cur = q.pop_front()
			for d in [[-1, 0], [1, 0], [0, -1], [0, 1]]:
				var nr = cur[0] + d[0]; var nc = cur[1] + d[1]
				if nr > 0 and nr < h - 1 and nc > 0 and nc < w - 1:
					var k = str(nr) + "," + str(nc)
					if not v.has(k) and t[nr][nc] != WALL:
						v[k] = true; q.append([nr, nc])
		# Exit reachable → done
		if v.has(str(er) + "," + str(ec)):
			return
		# Find wall cell: adjacent to visited, closest to exit
		var best_dist = 99999; var best = null
		for r in range(1, h - 1):
			for c in range(1, w - 1):
				if t[r][c] == WALL and not v.has(str(r) + "," + str(c)):
					var has_adj = false
					for d in [[-1, 0], [1, 0], [0, -1], [0, 1]]:
						if v.has(str(r + d[0]) + "," + str(c + d[1])):
							has_adj = true; break
					if has_adj:
						var dist = abs(r - er) + abs(c - ec)
						if dist < best_dist:
							best_dist = dist; best = Vector2i(r, c)
		if best == null: break
		t[best.x][best.y] = FLOOR
