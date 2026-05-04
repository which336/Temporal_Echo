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
	}

static func _l2() -> Dictionary:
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
	}

static func _l3() -> Dictionary:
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
	_add_h_wall(t, 29, 54, 67, [57, 64])
	_add_v_wall(t, 61, 23, 35, [27, 33])
	var final_gate = []
	final_gate.append_array(_gate_v(t, 27, 61, 0))
	final_gate.append_array(_gate_v(t, 33, 61, 0))
	_place(t, 31, 54, PLATE)
	_place(t, 34, 66, EXIT)

	var stages = [
		{
			"name": "阶段 1：断视野按钮",
			"bounds": [[5, 3, 19, 25]],
			"exit_doors": gate_1,
			"buttons": [[16, 7]],
			"hint": "绕墙断开鬼魂视线，按 F 启动红色按钮，并在本阶段按 Shift 冻结一次。",
			"required_skills": ["freeze"],
			"ghost_spawn": [16, 18],
		},
		{
			"name": "阶段 2：诱导支路回溯",
			"bounds": [[5, 26, 36, 49]],
			"exit_doors": gate_2,
			"lock_doors": gate_1,
			"buttons": [[32, 35]],
			"plates": [[12, 45]],
			"hint": "按下支路按钮后，按 Tab 回溯撤回主路，并压住黄色压力板。",
			"rewind_fallback": [12, 35],
			"initial_open_doors": branch_lock,
			"button_close_doors": [
				{
					"button": [32, 35],
					"doors": branch_lock,
					"message": "退路已封锁，按 Tab 回溯撤离",
				}
			],
			"required_skills": ["rewind"],
			"ghost_spawn": [16, 42],
		},
		{
			"name": "阶段 3：克隆终点门",
			"bounds": [[5, 50, 37, 69]],
			"exit_doors": final_gate,
			"lock_doors": gate_2,
			"plates": [[31, 54]],
			"hint": "用 Q 生成克隆压住黄色压力板，再穿过出口前机关门。",
			"required_skills": ["clone"],
			"ghost_spawn": [32, 63],
		},
	]

	return {
		"name": "第三关：回溯断视野",
		"objective": "按下诱导支路机关后用回溯撤回安全路线，最后用克隆压板打开出口。",
		"width": w, "height": h,
		"tiles": t, "links": links,
		"stages": stages,
	}

static func _l4() -> Dictionary:
	var h = 50
	var w = 82
	var t = _maze_grid(h, w)
	var links = []

	# Stage 1: a short freeze gate. The player must trigger a button while the ghost
	# pressure is close enough that using freeze is the intended safe timing window.
	_carve_room(t, 7, 4, 21, 22)
	_carve_corridor(t, Vector2i(14, 22), Vector2i(14, 28), 3)
	_add_h_wall(t, 12, 6, 21, [9, 18])
	_add_v_wall(t, 16, 9, 20, [14])
	_place(t, 14, 6, SPAWN)
	_place(t, 18, 18, ENEMY)
	_place(t, 9, 19, BUTTON)
	var gate_1 = _gate_v(t, 14, 25)

	# Stage 2: clone recall. The plate is visible early, but the gate still requires
	# the clone skill flag so the player cannot solve it by pushing a block only.
	_carve_room(t, 5, 28, 25, 44)
	_carve_corridor(t, Vector2i(14, 28), Vector2i(14, 32), 3)
	_carve_corridor(t, Vector2i(25, 36), Vector2i(31, 36), 3)
	_add_h_wall(t, 13, 30, 43, [34, 40])
	_add_v_wall(t, 37, 8, 24, [18, 23])
	_place(t, 20, 40, PLATE)
	_place(t, 20, 36, BLOCK)
	var gate_2 = _gate_h(t, 28, 36)

	# Stage 3: a lure branch that closes behind the button. The pressure plate keeps
	# the exit decision readable, while the rewind flag confirms the intended lesson.
	_carve_room(t, 31, 25, 44, 47)
	_carve_corridor(t, Vector2i(31, 36), Vector2i(36, 36), 3)
	_carve_corridor(t, Vector2i(36, 47), Vector2i(36, 54), 3)
	_add_h_wall(t, 36, 27, 46, [31, 43])
	_add_v_wall(t, 34, 32, 43, [38])
	_place(t, 41, 31, BUTTON)
	_place(t, 33, 43, PLATE)
	_place(t, 33, 41, BLOCK)
	var stage_3_branch_lock = _gate_h(t, 30, 31)
	var gate_3 = _gate_v(t, 36, 50)

	# Stage 4: final combined chamber. It checks that the player can deliberately
	# combine a held plate, a button, clone, and freeze before the exit opens.
	_carve_room(t, 24, 54, 45, 78)
	_carve_corridor(t, Vector2i(36, 54), Vector2i(36, 58), 3)
	_add_h_wall(t, 32, 56, 77, [61, 72])
	_add_v_wall(t, 66, 26, 44, [29, 38])
	_place(t, 40, 58, PLATE)
	_place(t, 28, 74, BUTTON)
	_place(t, 35, 76, EXIT)
	var final_gate = _gate_v(t, 35, 70)

	var stages = [
		{
			"name": "阶段 1：冻结开关",
			"bounds": [[6, 3, 22, 25]],
			"exit_doors": gate_1,
			"buttons": [[9, 19]],
			"hint": "按 F 启动红色按钮，并在本阶段按 Shift 冻结一次。",
			"required_skills": ["freeze"],
			"ghost_spawn": [18, 18],
		},
		{
			"name": "阶段 2：克隆压板",
			"bounds": [[4, 24, 29, 44]],
			"exit_doors": gate_2,
			"lock_doors": gate_1,
			"plates": [[20, 40]],
			"hint": "用 Q 生成克隆压住黄色压力板。",
			"required_skills": ["clone"],
			"ghost_spawn": [8, 41],
		},
		{
			"name": "阶段 3：回溯诱导支路",
			"bounds": [[29, 24, 45, 50]],
			"exit_doors": gate_3,
			"lock_doors": gate_2,
			"buttons": [[41, 31]],
			"plates": [[33, 43]],
			"hint": "按下支路按钮后，按 Tab 回溯撤回主路，并压住黄色压力板。",
			"rewind_fallback": [36, 43],
			"initial_open_doors": stage_3_branch_lock,
			"button_close_doors": [
				{
					"button": [41, 31],
					"doors": stage_3_branch_lock,
					"message": "诱导支路已封锁，按 Tab 回溯撤回主路",
				}
			],
			"required_skills": ["rewind"],
			"ghost_spawn": [40, 43],
		},
		{
			"name": "阶段 4：回响反应炉",
			"bounds": [[23, 50, 46, 79]],
			"exit_doors": final_gate,
			"lock_doors": gate_3,
			"buttons": [[28, 74]],
			"plates": [[40, 58]],
			"hint": "启动红色按钮，让克隆压住黄板，并在本阶段按 Shift 冻结一次。",
			"required_skills": ["clone", "freeze"],
			"ghost_spawn": [28, 58],
		},
	]

	return {
		"name": "第 4 关：回响反应炉",
		"objective": "组合冻结、克隆压板和回溯撤离，打开反应炉出口。",
		"width": w, "height": h,
		"tiles": t, "links": links,
		"stages": stages,
	}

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
