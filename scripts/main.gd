# ========== Main Game ==========
extends Node

enum { MENU, PLAYING, PAUSED, VICTORY, FAILURE }
var state = MENU
var level_idx = 0
var game_time = 0.0

var tl_mgr: Node; var cl_sys: Node; var audio: Node; var fx: Node
var player: CharacterBody3D
var level_node: Node
var cam_pivot: Node3D; var camera: Camera3D
var ui_root: CanvasLayer
var main_menu: Control; var pause_menu: Control; var victory_scr: Control; var failure_scr: Control
var level_data = load("res://scripts/level_data.gd")
var world_env: WorldEnvironment  # For timeline lighting
var _ui_font: Font

# Camera orbit
var cam_yaw = 0.0
var cam_pitch = 0.75
var cam_dist = 14.0
var first_person = false
const MOUSE_SENS = 0.003
const FIRST_PERSON_MOUSE_SENS_MULT = 0.55

# Direct clone vars
var _clone_charging = false
var _clone_charge_time = 0.0
var _clone_charge_pos = Vector3.ZERO
var _clones: Array = []
var _clones_used_this_level = 0
const MAX_CLONES = 3
const CLONE_CHARGE_TIME = 3.0
const CLONE_LIFETIME = 10.0
const LEVEL_COUNT = 4
const DEV_SKIP_ENABLED = true # Temporary developer shortcut. Remove before final release.

# Rewind (Tab) - teleport 3 seconds back
var _rewind_history: Array = []  # [{pos: Vector3, time: float}, ...]
var _rewind_cooldown = 0.0
var _rewind_uses_left = 3
var _freeze_rewind_anchor_active = false
var _freeze_rewind_anchor_pos = Vector3.ZERO
const REWIND_TIME = 3.0
const REWIND_COOLDOWN = 5.0
const MAX_REWIND_USES = 3

# Time Freeze (Shift) - stop time for 3 seconds
var _freeze_active = false
var _freeze_timer = 0.0
var _freeze_cooldown = 0.0
var _freeze_uses_left = 3
const FREEZE_DURATION = 3.0
const FREEZE_COOLDOWN = 8.0
const MAX_FREEZE_USES = 3

# Rewind ground marker
var _rewind_marker: Node3D
var _rewind_marker_mesh: MeshInstance3D

# Freeze duration bar
var _freeze_bar_panel: Panel
var _freeze_bar: ProgressBar
var _rewind_cooldown_panel: Panel
var _rewind_cooldown_bar: ProgressBar
var _freeze_cooldown_panel: Panel
var _freeze_cooldown_bar: ProgressBar
var _run_warning_label: Label
var _run_warning_active = false
var _objective_label: Label
var _ghost_state_label: Label
var _stage_notice_label: Label
var _stage_notice_timer = 0.0
var _current_objective = ""
var _stage_ready_announced = false
const RUN_WARNING_RANGE = 7.0

# Staged maze state
var _active_stage = 0
var _stage_skill_flags = {"clone": false, "rewind": false, "freeze": false}

# Key debounce
var _q_was = false
var _f_was = false
var _tab_was = false
var _esc_was = false
var _v_was = false
var _dev_skip_was = false
const CAM_DIST_MIN = 3.0
const CAM_DIST_MAX = 20.0

func _ready() -> void:
	_setup_world()
	_setup_camera()
	_setup_player()
	_setup_ui()
	_setup_managers()
	_connect_menu()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	show_menu()

# ========== SETUP ==========
func _setup_world() -> void:
	var env_node = WorldEnvironment.new(); env_node.name = "WorldEnvironment"
	var env = Environment.new(); env.background_mode = Environment.BG_COLOR
	env.background_color = Color(1.0, 1.0, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.6, 0.6)
	env.ambient_light_energy = 1.5
	env_node.environment = env; add_child(env_node)
	world_env = env_node
	var sun = DirectionalLight3D.new(); sun.position = Vector3(10, 15, 5)
	sun.light_energy = 0.6; sun.light_indirect_energy = 0.3; sun.shadow_enabled = true; add_child(sun)
	var fill = DirectionalLight3D.new(); fill.position = Vector3(-8, 12, -5)
	fill.light_energy = 0.4; fill.light_indirect_energy = 0.2; fill.shadow_enabled = false; add_child(fill)
	
	# Ground plane with collision
	var ground = StaticBody3D.new(); ground.name = "Ground"
	var gcol = CollisionShape3D.new()
	gcol.shape = BoxShape3D.new(); gcol.shape.size = Vector3(120, 1, 120)
	ground.add_child(gcol)
	var gmesh = MeshInstance3D.new(); gmesh.mesh = BoxMesh.new()
	gmesh.mesh.size = Vector3(120, 1, 120)
	var gmat = StandardMaterial3D.new(); gmat.albedo_color = Color(1.0, 1.0, 1.0)
	gmesh.mesh.material = gmat; ground.add_child(gmesh)
	ground.position = Vector3(0, -0.5, 0); add_child(ground)
	
	level_node = Node.new(); level_node.name = "Level"; add_child(level_node)
	_setup_rewind_marker()

func _setup_rewind_marker() -> void:
	_rewind_marker = Node3D.new(); _rewind_marker.name = "RewindMarker"
	_rewind_marker_mesh = MeshInstance3D.new()
	var cyl = CylinderMesh.new(); cyl.top_radius = 0.3; cyl.bottom_radius = 0.3; cyl.height = 0.02
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(1, 0.84, 0); mat.emission_enabled = true
	mat.emission = Color(1, 0.84, 0); mat.emission_energy_multiplier = 0.8
	cyl.material = mat; _rewind_marker_mesh.mesh = cyl
	_rewind_marker.add_child(_rewind_marker_mesh)
	add_child(_rewind_marker); _rewind_marker.visible = false

func _setup_camera() -> void:
	cam_pivot = Node3D.new(); cam_pivot.name = "CamPivot"; add_child(cam_pivot)
	camera = Camera3D.new(); camera.current = true
	camera.position = Vector3(0, 8, 10)
	camera.quaternion = Quaternion(-0.259, 0, 0, 0.966)
	camera.near = 0.5; camera.far = 80.0
	cam_pivot.add_child(camera)

func _setup_player() -> void:
	player = CharacterBody3D.new(); player.name = "Player"
	player.set_script(load("res://scripts/player.gd"))
	player.add_to_group("player")
	player.add_to_group("pressure_actor")
	player.position = Vector3(0, 1.6, 0); player.process_mode = Node.PROCESS_MODE_DISABLED
	var col = CollisionShape3D.new(); var cap = CapsuleShape3D.new()
	cap.radius = 0.3; cap.height = 1.0; col.shape = cap; col.position.y = 0.8
	player.add_child(col)
	var model = Node3D.new(); model.name = "Model"; player.add_child(model)
	_add_player_model(model)
	add_child(player)

func _add_player_model(model: Node3D) -> void:
	var cm = StandardMaterial3D.new(); cm.albedo_color = Color(0.18, 0.78, 0.66); cm.roughness = 0.42
	var dm = StandardMaterial3D.new(); dm.albedo_color = Color(0.08, 0.12, 0.15); dm.roughness = 0.58
	var em = StandardMaterial3D.new(); em.albedo_color = Color(0, 1, 1)
	em.emission_enabled = true; em.emission = Color(0, 1, 1); em.emission_energy_multiplier = 1.2
	var trim = StandardMaterial3D.new(); trim.albedo_color = Color(1.0, 0.86, 0.18)
	trim.emission_enabled = true; trim.emission = Color(1.0, 0.72, 0.08); trim.emission_energy_multiplier = 0.35
	_mp(model, Vector3(0, 0.75, 0), Vector3(0.45, 0.55, 0.3), cm)
	_mp(model, Vector3(0, 1.2, 0), Vector3(0.3, 0.32, 0.3), cm)
	_mp(model, Vector3(0, 1.25, 0.18), Vector3(0.26, 0.09, 0.055), em)
	_mp(model, Vector3(0, 0.98, 0.17), Vector3(0.36, 0.045, 0.04), trim)
	_mp(model, Vector3(0, 0.55, 0.18), Vector3(0.26, 0.05, 0.045), trim)
	for s in [-0.28, 0.28]:
		_mp(model, Vector3(s, 0.75, 0), Vector3(0.12, 0.4, 0.12), dm)
		_mp(model, Vector3(s, 1.0, 0), Vector3(0.16, 0.12, 0.16), trim)
	for s in [-0.12, 0.12]:
		_mp(model, Vector3(s, 0.35, 0), Vector3(0.14, 0.4, 0.14), dm)
		_mp(model, Vector3(s, 0.13, 0.04), Vector3(0.18, 0.08, 0.22), trim)
	var bp = Node3D.new(); bp.name = "Backpack"
	var bm = StandardMaterial3D.new(); bm.albedo_color = Color(0.2, 0.2, 0.27); bm.metallic = 0.6; bm.roughness = 0.3
	_mp(bp, Vector3(0, 0, -0.22), Vector3(0.3, 0.35, 0.2), bm); bp.position.y = 0.85
	model.add_child(bp)
	var co = MeshInstance3D.new(); co.mesh = SphereMesh.new(); co.mesh.radius = 0.06; co.mesh.height = 0.12
	var com = StandardMaterial3D.new(); com.albedo_color = Color(0, 1, 1)
	com.emission_enabled = true; com.emission = Color(0, 1, 1); com.emission_energy_multiplier = 1.0
	co.mesh.material = com; co.position = Vector3(0, 0.85, -0.33); co.name = "Core"
	model.add_child(co)
	var halo = MeshInstance3D.new(); halo.mesh = TorusMesh.new()
	halo.mesh.inner_radius = 0.32; halo.mesh.outer_radius = 0.34
	halo.mesh.material = em; halo.position.y = 0.75; halo.rotation.x = PI / 2.0
	model.add_child(halo)

func _mp(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> void:
	var m = MeshInstance3D.new(); m.mesh = BoxMesh.new(); m.mesh.size = size
	m.mesh.material = mat if mat is Material else mat.duplicate(); m.position = pos; parent.add_child(m)

func _setup_ui() -> void:
	ui_root = CanvasLayer.new(); ui_root.name = "UI"; add_child(ui_root)
	_build_top_bar()
	_build_bottom_bar()
	_bind_top_cooldown_bars()
	main_menu = _build_menu("MainMenu", "时之回响2", true)
	_add_main_menu_instructions(main_menu)
	_add_menu_btn(main_menu, "开始游戏", 420, _on_start)
	pause_menu = _build_menu("PauseMenu", "已暂停", false)
	_add_menu_btn(pause_menu, "继续游戏", 260, resume_game)
	_add_menu_btn(pause_menu, "重新开始", 310, _on_restart)
	_add_menu_btn(pause_menu, "返回主菜单", 360, _on_quit)
	victory_scr = _build_menu("VictoryScreen", "阶段完成", false)
	_add_menu_btn(victory_scr, "继续", 350, _on_next)

	failure_scr = _build_menu("FailureScreen", "被鬼抓住", false)
	_add_menu_btn(failure_scr, "重新开始本关", 310, _on_restart)
	_add_menu_btn(failure_scr, "返回主菜单", 360, _on_quit)
	_setup_run_warning()
	_setup_stage_notice()

func _get_ui_font() -> Font:
	if _ui_font == null:
		var font := SystemFont.new()
		font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC", "SimHei", "Arial"])
		_ui_font = font
	return _ui_font

func _apply_ui_font(control: Control, font_size: int = -1) -> void:
	control.add_theme_font_override("font", _get_ui_font())
	if font_size > 0:
		control.add_theme_font_size_override("font_size", font_size)

func _build_top_bar() -> void:
	var top = Control.new(); top.name = "TopBar"; top.anchor_right = 1.0; top.offset_bottom = 82.0; ui_root.add_child(top)
	_add_info_panel(top, 10, "玩家", Color(0.45, 1.0, 0.88))
	_add_info_panel(top, 190, "克隆: 0/3", Color(0.0, 1.0, 1.0))
	_objective_label = _add_info_panel(top, 360, "找到出口", Color(1.0, 0.84, 0.0), 420, 12, true, 48)
	_add_info_panel(top, 795, "回溯: 3/3", Color(0.55, 0.85, 1.0), 90)
	_add_info_panel(top, 895, "冻结: 3/3", Color(0.55, 0.85, 1.0), 90)
	_ghost_state_label = _add_info_panel(top, 1005, "鬼魂巡逻", Color(1.0, 0.2, 0.28), 130)
	
	_rewind_cooldown_panel = _add_cooldown_panel(top, 795, 90, Color(1.0, 0.84, 0.0))
	_rewind_cooldown_panel.name = "TopRewindCooldownPanel"
	_rewind_cooldown_bar = _rewind_cooldown_panel.get_child(0) as ProgressBar
	_freeze_cooldown_panel = _add_cooldown_panel(top, 895, 90, Color(0.3, 0.5, 1.0))
	_freeze_cooldown_panel.name = "TopFreezeCooldownPanel"
	_freeze_cooldown_bar = _freeze_cooldown_panel.get_child(0) as ProgressBar

	# Recording progress bar
	var rec_panel = Panel.new(); rec_panel.offset_left = 190; rec_panel.offset_top = 55
	rec_panel.offset_right = 340; rec_panel.offset_bottom = 65; rec_panel.name = "RecBarPanel"
	top.add_child(rec_panel)
	var rec_bar = ProgressBar.new(); rec_bar.name = "RecBar"
	rec_bar.anchor_right = 1.0; rec_bar.value = 0.0
	rec_bar.offset_top = 0; rec_bar.offset_bottom = 10; rec_bar.visible = false
	rec_panel.add_child(rec_bar)
	
	# Freeze duration bar (appears only during freeze, centered)
	_freeze_bar_panel = Panel.new(); _freeze_bar_panel.name = "FreezeBarPanel"
	_freeze_bar_panel.visible = false
	_freeze_bar_panel.anchor_left = 0.25; _freeze_bar_panel.anchor_right = 0.75
	_freeze_bar_panel.offset_top = 75; _freeze_bar_panel.offset_bottom = 95
	_freeze_bar_panel.modulate = Color(0.3, 0.5, 1.0, 0.8)
	top.add_child(_freeze_bar_panel)
	_freeze_bar = ProgressBar.new(); _freeze_bar.name = "FreezeBar"
	_freeze_bar.anchor_right = 1.0; _freeze_bar.anchor_bottom = 1.0
	_freeze_bar.value = 100.0; _freeze_bar.show_percentage = false
	_freeze_bar_panel.add_child(_freeze_bar)

func _setup_run_warning() -> void:
	_run_warning_label = Label.new()
	_run_warning_label.name = "RunWarning"
	_run_warning_label.text = "RUN!!!"
	_run_warning_label.visible = false
	_run_warning_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_run_warning_label.anchor_left = 0.0
	_run_warning_label.anchor_right = 1.0
	_run_warning_label.anchor_top = 0.0
	_run_warning_label.anchor_bottom = 0.0
	_run_warning_label.offset_top = 86.0
	_run_warning_label.offset_bottom = 190.0
	_run_warning_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_run_warning_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_run_warning_label.add_theme_color_override("font_color", Color(1.0, 0.02, 0.02))
	_run_warning_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0))
	_run_warning_label.add_theme_constant_override("outline_size", 14)
	_apply_ui_font(_run_warning_label, 82)
	ui_root.add_child(_run_warning_label)

func _setup_stage_notice() -> void:
	_stage_notice_label = Label.new()
	_stage_notice_label.name = "StageNotice"
	_stage_notice_label.visible = false
	_stage_notice_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_notice_label.anchor_left = 0.0
	_stage_notice_label.anchor_right = 1.0
	_stage_notice_label.anchor_top = 0.0
	_stage_notice_label.anchor_bottom = 0.0
	_stage_notice_label.offset_top = 190.0
	_stage_notice_label.offset_bottom = 245.0
	_stage_notice_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stage_notice_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_stage_notice_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.0))
	_stage_notice_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0))
	_stage_notice_label.add_theme_constant_override("outline_size", 8)
	_apply_ui_font(_stage_notice_label, 28)
	ui_root.add_child(_stage_notice_label)

func _show_stage_notice(text: String) -> void:
	if not is_instance_valid(_stage_notice_label): return
	_stage_notice_label.text = text
	_stage_notice_label.visible = true
	_stage_notice_label.modulate = Color(1, 1, 1, 1)
	_stage_notice_timer = 2.2

func _update_stage_notice(delta: float) -> void:
	if not is_instance_valid(_stage_notice_label): return
	if _stage_notice_timer <= 0.0:
		_stage_notice_label.visible = false
		return
	_stage_notice_timer -= delta
	_stage_notice_label.visible = true
	_stage_notice_label.modulate.a = clamp(_stage_notice_timer / 0.6, 0.0, 1.0) if _stage_notice_timer < 0.6 else 1.0

func _set_run_warning_visible(visible: bool) -> void:
	if is_instance_valid(_run_warning_label):
		_run_warning_label.visible = visible
	if visible and not _run_warning_active and is_instance_valid(audio) and audio.has_method("play_ghost_alert"):
		audio.call("play_ghost_alert")
	_run_warning_active = visible

func _update_run_warning(_delta: float) -> void:
	if not is_instance_valid(_run_warning_label):
		return
	if state != PLAYING:
		_set_run_warning_visible(false)
		return
	var lb = get_level_builder()
	var show_warning := false
	if lb and lb.has_method("get_nearest_enemy_distance"):
		show_warning = float(lb.call("get_nearest_enemy_distance", player.position)) <= RUN_WARNING_RANGE
	_set_run_warning_visible(show_warning)
	if show_warning:
		var pulse := 1.0 + sin(game_time * 18.0) * 0.075
		_run_warning_label.pivot_offset = _run_warning_label.size * 0.5
		_run_warning_label.scale = Vector2(pulse, pulse)
		_run_warning_label.rotation = sin(game_time * 24.0) * 0.025
		_run_warning_label.modulate = Color(1.0, 0.05, 0.03, 0.78 + abs(sin(game_time * 12.0)) * 0.22)
	else:
		_run_warning_label.scale = Vector2.ONE
		_run_warning_label.rotation = 0.0
		_run_warning_label.modulate = Color.WHITE

func _add_info_panel(parent: Control, x: float, text: String, color: Color, w: float = 160.0, font_size: int = 13, wrap: bool = false, h: float = 40.0) -> Label:
	var p = Panel.new(); p.offset_left = x; p.offset_top = 10; p.offset_right = x + w; p.offset_bottom = 10 + h
	p.add_theme_stylebox_override("panel", _hud_panel_style(Color(0.05, 0.09, 0.08, 0.82), color))
	parent.add_child(p)
	var l = Label.new(); l.anchor_right = 1.0; l.anchor_bottom = 1.0
	l.offset_left = 8; l.offset_right = -8; l.offset_top = 4; l.offset_bottom = -4; l.text = text
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_color", color)
	_apply_ui_font(l, font_size)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
		l.clip_text = false
	else:
		l.clip_text = true
	p.add_child(l)
	return l

func _hud_panel_style(bg: Color, border: Color) -> StyleBoxFlat:
	var style = StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.shadow_color = Color(0, 0, 0, 0.28)
	style.shadow_size = 5
	return style

func _add_cooldown_panel(parent: Control, x: float, w: float, color: Color) -> Panel:
	var p = Panel.new()
	p.offset_left = x
	p.offset_top = 55
	p.offset_right = x + w
	p.offset_bottom = 66
	p.visible = false
	p.add_theme_stylebox_override("panel", _hud_panel_style(Color(0.05, 0.08, 0.1, 0.82), color))
	parent.add_child(p)
	var bar = ProgressBar.new()
	bar.anchor_right = 1.0
	bar.anchor_bottom = 1.0
	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.value = 0.0
	bar.show_percentage = false
	bar.modulate = color
	p.add_child(bar)
	return p

func _bind_top_cooldown_bars() -> void:
	var top = ui_root.get_node_or_null("TopBar")
	if not top: return
	_rewind_cooldown_panel = top.get_node_or_null("TopRewindCooldownPanel") as Panel
	_freeze_cooldown_panel = top.get_node_or_null("TopFreezeCooldownPanel") as Panel
	if _rewind_cooldown_panel and _rewind_cooldown_panel.get_child_count() > 0:
		_rewind_cooldown_bar = _rewind_cooldown_panel.get_child(0) as ProgressBar
	if _freeze_cooldown_panel and _freeze_cooldown_panel.get_child_count() > 0:
		_freeze_cooldown_bar = _freeze_cooldown_panel.get_child(0) as ProgressBar

func _build_bottom_bar() -> void:
	var bot = Control.new(); bot.name = "BottomBar"
	bot.anchor_bottom = 1.0; bot.anchor_right = 1.0; bot.offset_top = -100.0; ui_root.add_child(bot)
	var ab = HBoxContainer.new(); ab.name = "AbilityBar"
	ab.anchor_left = 0.5; ab.anchor_right = 0.5; ab.offset_left = -140; ab.offset_right = 140
	ab.alignment = BoxContainer.ALIGNMENT_CENTER; bot.add_child(ab)
	for a in [["Q", "克隆 3/3", 14], ["Tab", "回溯 3/3", 12], ["Shift", "冻结 3/3", 12]]:
		var s = Panel.new(); s.custom_minimum_size = Vector2(80, 50); ab.add_child(s)
		var slot_color = Color(0.0, 1.0, 1.0) if a[0] == "Q" else (Color(1.0, 0.84, 0.0) if a[0] == "Tab" else Color(0.35, 0.62, 1.0))
		s.add_theme_stylebox_override("panel", _hud_panel_style(Color(0.04, 0.05, 0.06, 0.84), slot_color))
		var k = Label.new(); k.text = a[0]; k.anchor_right = 1.0; k.offset_top = 1; k.offset_bottom = 16
		k.add_theme_color_override("font_color", slot_color)
		_apply_ui_font(k, 16); k.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; s.add_child(k)
		var n = Label.new(); n.text = a[1]; n.name = "AbilityName"; n.anchor_right = 1.0; n.offset_top = 17; n.offset_bottom = 31
		n.add_theme_color_override("font_color", Color(1, 1, 1, 0.86))
		_apply_ui_font(n, int(a[2])); n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; s.add_child(n)
	# CD progress bars — direct children of BottomBar (NOT inside Container-managed Panels,
	# because Godot 4 Container layout resets child/grandchild sizes every frame)
	var cd_names = ["CloneCD", "RewindCD", "FreezeCD"]
	var slot_w = 80.0; var slot_gap = 6.0
	var total_w = 3.0 * slot_w + 2.0 * slot_gap
	for i in range(3):
		var pb = ProgressBar.new(); pb.name = cd_names[i]
		pb.anchor_left = 0.5; pb.anchor_right = 0.5
		var x0 = -total_w / 2.0 + i * (slot_w + slot_gap)
		pb.offset_left = x0; pb.offset_right = x0 + slot_w
		pb.offset_top = 56; pb.offset_bottom = 66
		pb.show_percentage = false
		pb.visible = false
		pb.min_value = 0.0
		pb.max_value = 100.0
		match cd_names[i]:
			"RewindCD":
				pb.modulate = Color(1.0, 0.84, 0, 0.55)
			"FreezeCD":
				pb.modulate = Color(0.3, 0.5, 1.0, 0.55)
		bot.add_child(pb)

		if cd_names[i] == "RewindCD":
			_rewind_cooldown_panel = Panel.new()
			_rewind_cooldown_panel.name = "RewindCooldownPanel"
			_rewind_cooldown_panel.anchor_left = 0.5; _rewind_cooldown_panel.anchor_right = 0.5
			_rewind_cooldown_panel.offset_left = x0
			_rewind_cooldown_panel.offset_right = x0 + slot_w
			_rewind_cooldown_panel.offset_top = 68; _rewind_cooldown_panel.offset_bottom = 76
			_rewind_cooldown_panel.visible = false
			_rewind_cooldown_panel.modulate = Color(1.0, 0.84, 0, 0.2)
			bot.add_child(_rewind_cooldown_panel)
			_rewind_cooldown_bar = ProgressBar.new()
			_rewind_cooldown_bar.anchor_right = 1.0; _rewind_cooldown_bar.anchor_bottom = 1.0
			_rewind_cooldown_bar.show_percentage = false
			_rewind_cooldown_bar.min_value = 0.0; _rewind_cooldown_bar.max_value = 100.0
			_rewind_cooldown_bar.value = 0.0
			_rewind_cooldown_bar.modulate = Color(1.0, 0.84, 0, 0.8)
			_rewind_cooldown_panel.add_child(_rewind_cooldown_bar)

		elif cd_names[i] == "FreezeCD":
			_freeze_cooldown_panel = Panel.new()
			_freeze_cooldown_panel.name = "FreezeCooldownPanel"
			_freeze_cooldown_panel.anchor_left = 0.5; _freeze_cooldown_panel.anchor_right = 0.5
			_freeze_cooldown_panel.offset_left = x0
			_freeze_cooldown_panel.offset_right = x0 + slot_w
			_freeze_cooldown_panel.offset_top = 68; _freeze_cooldown_panel.offset_bottom = 76
			_freeze_cooldown_panel.visible = false
			_freeze_cooldown_panel.modulate = Color(0.3, 0.5, 1.0, 0.2)
			bot.add_child(_freeze_cooldown_panel)
			_freeze_cooldown_bar = ProgressBar.new()
			_freeze_cooldown_bar.anchor_right = 1.0; _freeze_cooldown_bar.anchor_bottom = 1.0
			_freeze_cooldown_bar.show_percentage = false
			_freeze_cooldown_bar.min_value = 0.0; _freeze_cooldown_bar.max_value = 100.0
			_freeze_cooldown_bar.value = 0.0
			_freeze_cooldown_bar.modulate = Color(0.3, 0.5, 1.0, 0.8)
			_freeze_cooldown_panel.add_child(_freeze_cooldown_bar)
	var ip = Panel.new(); ip.name = "InteractionPrompt"; ip.visible = false
	ip.anchor_left = 0.5; ip.anchor_right = 0.5; ip.offset_top = -30; ip.offset_bottom = -5
	ip.offset_left = -80; ip.offset_right = 80; bot.add_child(ip)
	ip.add_theme_stylebox_override("panel", _hud_panel_style(Color(0.08, 0.06, 0.02, 0.88), Color(1.0, 0.84, 0.0)))
	var it = Label.new(); it.text = "互动 [F]"; it.anchor_right = 1.0; it.anchor_bottom = 1.0
	it.add_theme_color_override("font_color", Color(1, 0.84, 0)); _apply_ui_font(it, 14)
	it.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; it.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; ip.add_child(it)

func _build_menu(name: String, title: String, visible: bool) -> Control:
	var c = Control.new(); c.name = name; c.visible = visible; c.anchor_right = 1.0; c.anchor_bottom = 1.0
	c.mouse_filter = Control.MOUSE_FILTER_STOP; ui_root.add_child(c)
	var bg = ColorRect.new(); bg.anchor_right = 1.0; bg.anchor_bottom = 1.0
	bg.color = Color(0, 0, 0, 0.85); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; c.add_child(bg)
	var t = Label.new(); t.name = "Title"; t.text = title; t.anchor_left = 0.5; t.anchor_right = 0.5
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_color_override("font_color", Color(1, 0.7, 0.28))
	_apply_ui_font(t, 48); t.offset_top = 150; t.offset_bottom = 210
	t.offset_left = -200; t.offset_right = 200; c.add_child(t)
	return c

func _add_main_menu_instructions(parent: Control) -> void:
	var p = Panel.new()
	p.name = "ControlsPanel"
	p.anchor_left = 0.5
	p.anchor_right = 0.5
	p.offset_left = -300
	p.offset_right = 300
	p.offset_top = 225
	p.offset_bottom = 380
	p.add_theme_stylebox_override("panel", _hud_panel_style(Color(0.035, 0.055, 0.055, 0.82), Color(0.45, 1.0, 0.88)))
	parent.add_child(p)
	var title = Label.new()
	title.text = "操作说明"
	title.anchor_right = 1.0
	title.offset_top = 10
	title.offset_bottom = 34
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", Color(1.0, 0.84, 0.0))
	_apply_ui_font(title, 20)
	p.add_child(title)
	var text = Label.new()
	text.text = "WASD 移动    鼠标 调整视角    V 切换视角\nQ 生成克隆    Tab 回溯3秒    Shift 冻结时间\nF 互动/推箱    Esc 暂停    PageDown 开发跳关\n目标：启动机关，躲开鬼魂，穿过阶段门找到出口"
	text.anchor_right = 1.0
	text.anchor_bottom = 1.0
	text.offset_left = 22
	text.offset_right = -22
	text.offset_top = 45
	text.offset_bottom = -16
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_theme_color_override("font_color", Color(0.9, 1.0, 0.96))
	_apply_ui_font(text, 16)
	p.add_child(text)

func _add_menu_btn(parent: Control, text: String, y: float, cb: Callable) -> void:
	var b = Button.new(); b.text = text; b.anchor_left = 0.5; b.anchor_right = 0.5
	b.offset_top = y; b.offset_bottom = y + 40; b.offset_left = -100; b.offset_right = 100
	b.add_theme_stylebox_override("normal", _hud_panel_style(Color(0.05, 0.08, 0.08, 0.9), Color(0.45, 1.0, 0.88)))
	b.add_theme_stylebox_override("hover", _hud_panel_style(Color(0.08, 0.14, 0.13, 0.95), Color(1.0, 0.84, 0.0)))
	b.add_theme_color_override("font_color", Color(0.9, 1.0, 0.96))
	_apply_ui_font(b, 16)
	b.pressed.connect(cb); parent.add_child(b)

func _setup_managers() -> void:
	tl_mgr = _make_mgr("res://autoload/timeline_manager.gd", "TL")
	cl_sys = _make_mgr("res://autoload/clone_system.gd", "CloneSys")
	audio = _make_mgr("res://autoload/audio_manager.gd", "Audio")
	fx = _make_mgr("res://autoload/effects_manager.gd", "FX")
	tl_mgr.connect("timeline_switched", _on_tl_switch)

func _make_mgr(path: String, name: String) -> Node:
	var n = Node.new(); n.name = name; n.set_script(load(path)); add_child(n); return n

func _connect_menu() -> void:
	pass

# ========== GAME STATE ==========
func show_menu() -> void:
	state = MENU; player.process_mode = Node.PROCESS_MODE_DISABLED; player.visible = false
	main_menu.visible = true; pause_menu.visible = false; victory_scr.visible = false
	if failure_scr: failure_scr.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_instance_valid(_rewind_marker): _rewind_marker.visible = false
	if is_instance_valid(audio) and audio.has_method("play_menu_music"):
		audio.call("play_menu_music")

func start_game() -> void:
	state = PLAYING; level_idx = 0; game_time = 0.0
	player.visible = true; player.process_mode = Node.PROCESS_MODE_INHERIT
	player.set("health", 100)
	main_menu.visible = false; pause_menu.visible = false; victory_scr.visible = false
	if failure_scr: failure_scr.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	# Clear all clones
	for c in _clones: if is_instance_valid(c): c.queue_free()
	_clones.clear()
	_clones_used_this_level = 0
	_load_level(0)
	if is_instance_valid(audio) and audio.has_method("play_game_music"):
		audio.call("play_game_music")

func _load_level(idx: int) -> void:
	cl_sys.call("clear")
	for c in level_node.get_children(): c.queue_free()
	var data = level_data.get_level(idx)
	# Create level builder using ClassDB
	var lb = Node.new()
	lb.set_script(load("res://scripts/level.gd"))
	lb.name = "LevelBuilder"; level_node.add_child(lb)
	lb.call("build_level", data)
	player.position = data.get("spawn", Vector3(0, 1.6, 0))
	cam_pivot.position = player.position
	_active_stage = 0
	_stage_ready_announced = false
	_reset_stage_skill_flags()
	if lb.has_method("activate_stage"):
		lb.call("activate_stage", _active_stage)
	if lb.has_method("update_stage_doors"):
		lb.call("update_stage_doors", _active_stage, _stage_skill_flags)
	tl_mgr.set("cooldown", 0.0)
	_rewind_cooldown = 0.0
	_rewind_history.clear()
	_freeze_rewind_anchor_active = false
	_freeze_cooldown = 0.0
	if _freeze_active: _end_freeze()
	_rewind_uses_left = MAX_REWIND_USES
	_freeze_uses_left = MAX_FREEZE_USES
	_current_objective = str(data.get("objective", "找到出口"))
	_update_ui_labels(_current_objective, 0)
	_update_stage_objective()
	_show_stage_notice(_get_stage_notice_text())
	if is_instance_valid(_rewind_marker): _rewind_marker.visible = false

func _update_ui_labels(_objective: String, clones: int) -> void:
	for c in ui_root.get_node("TopBar").get_children():
		if c is Panel and c.get_child_count() > 0:
			var l = c.get_child(0)
			if l is Label:
				if l.text.begins_with("克隆"): l.text = "克隆: " + str(clones) + "/3"
				elif l.text.begins_with("回溯"): l.text = "回溯: " + str(_rewind_uses_left) + "/" + str(MAX_REWIND_USES)
				elif l.text.begins_with("冻结"): l.text = "冻结: " + str(_freeze_uses_left) + "/" + str(MAX_FREEZE_USES)

func get_level_builder() -> Node:
	return level_node.get_child(0) if level_node.get_child_count() > 0 else null

func is_game_playing() -> bool:
	return state == PLAYING

func fail_level() -> void:
	if state != PLAYING: return
	state = FAILURE
	_set_run_warning_visible(false)
	if is_instance_valid(audio) and audio.has_method("play_damage"):
		audio.call("play_damage")
	get_tree().paused = false
	_freeze_active = false
	process_mode = Node.PROCESS_MODE_INHERIT
	cam_pivot.process_mode = Node.PROCESS_MODE_INHERIT
	camera.process_mode = Node.PROCESS_MODE_INHERIT
	level_node.process_mode = Node.PROCESS_MODE_INHERIT
	if is_instance_valid(_freeze_bar_panel): _freeze_bar_panel.visible = false
	if world_env and world_env.environment:
		var env = world_env.environment
		env.ambient_light_color = Color(0.6, 0.6, 0.6)
		env.ambient_light_energy = 1.5
	player.process_mode = Node.PROCESS_MODE_DISABLED
	main_menu.visible = false; pause_menu.visible = false; victory_scr.visible = false
	if failure_scr:
		failure_scr.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_instance_valid(_rewind_marker): _rewind_marker.visible = false

func _reset_stage_skill_flags() -> void:
	_stage_skill_flags = {"clone": false, "rewind": false, "freeze": false}

func _mark_stage_skill(skill: String) -> void:
	if not _stage_skill_flags.has(skill): return
	_stage_skill_flags[skill] = true
	_update_stage_logic()

func _update_stage_logic() -> void:
	var lb = get_level_builder()
	if not lb or not lb.has_method("has_stages") or not lb.call("has_stages"):
		return
	var player_stage = int(lb.call("get_stage_for_position", player.position))
	if player_stage > _active_stage:
		_enter_stage(player_stage)
	var stage_ready := false
	if lb.has_method("is_stage_ready"):
		stage_ready = bool(lb.call("is_stage_ready", _active_stage, _stage_skill_flags))
	if lb.has_method("update_stage_doors"):
		lb.call("update_stage_doors", _active_stage, _stage_skill_flags)
	if stage_ready and not _stage_ready_announced:
		_stage_ready_announced = true
		_show_stage_notice("阶段门已开启")
		if is_instance_valid(audio) and audio.has_method("play_door_open"):
			audio.call("play_door_open")
	elif not stage_ready:
		_stage_ready_announced = false
	_update_stage_objective()

func _enter_stage(stage_idx: int) -> void:
	var lb = get_level_builder()
	if not lb: return
	_active_stage = stage_idx
	_stage_ready_announced = false
	_reset_stage_skill_flags()
	_rewind_history.clear()
	_freeze_rewind_anchor_active = false
	if is_instance_valid(_rewind_marker): _rewind_marker.visible = false
	if lb.has_method("activate_stage"):
		lb.call("activate_stage", _active_stage)
	if lb.has_method("move_enemies_to_stage"):
		lb.call("move_enemies_to_stage", _active_stage)
	if lb.has_method("update_stage_doors"):
		lb.call("update_stage_doors", _active_stage, _stage_skill_flags)
	_update_stage_objective()
	_show_stage_notice(_get_stage_notice_text())

func _get_stage_notice_text() -> String:
	var lb = get_level_builder()
	if lb and lb.has_method("has_stages") and lb.call("has_stages") and lb.has_method("get_stage_name"):
		return "进入 " + str(lb.call("get_stage_name", _active_stage))
	return _current_objective

func _update_stage_objective() -> void:
	var text = _current_objective
	var lb = get_level_builder()
	if lb and lb.has_method("has_stages") and lb.call("has_stages") and lb.has_method("get_stage_name"):
		text = str(lb.call("get_stage_name", _active_stage)) + " / " + _current_objective
		if lb.has_method("get_stage_hint"):
			var stage_hint := str(lb.call("get_stage_hint", _active_stage))
			if not stage_hint.is_empty():
				text = str(lb.call("get_stage_name", _active_stage)) + " / " + stage_hint
		if _stage_ready_announced:
			text += " / 阶段门已开启"
	if is_instance_valid(_objective_label):
		_objective_label.text = text

func _update_ghost_state_label() -> void:
	if not is_instance_valid(_ghost_state_label):
		return
	var text = "鬼魂巡逻"
	var lb = get_level_builder()
	if lb and lb.has_method("get_enemy_state_name"):
		var state_name = str(lb.call("get_enemy_state_name"))
		if not state_name.is_empty():
			text = "鬼魂" + state_name
	_ghost_state_label.text = text

# ========== INPUT ==========
func _input(event: InputEvent) -> void:
	if state == MENU or state == VICTORY or state == FAILURE: return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sens = MOUSE_SENS * (FIRST_PERSON_MOUSE_SENS_MULT if first_person else 1.0)
		cam_yaw -= event.relative.x * sens
		if first_person:
			cam_pitch += event.relative.y * sens
			cam_pitch = clamp(cam_pitch, -1.15, 1.15)
	# No scroll zoom in either mode

func _apply_camera() -> void:
	if first_person:
		cam_pivot.position = player.position + Vector3(0, 1.35, 0)
		camera.position = Vector3.ZERO
		camera.quaternion = Quaternion.from_euler(Vector3(-cam_pitch, cam_yaw, 0))
		camera.fov = 64.0
	else:
		cam_pivot.position = cam_pivot.position.lerp(player.position + Vector3(0, 1.6, 0), 0.12)
		# Fixed behind + high above player
		var behind = Vector3(0, 0, 10).rotated(Vector3.UP, cam_yaw)
		camera.position = behind + Vector3(0, 12, 0)
		camera.look_at(cam_pivot.position + Vector3.UP * 0.5, Vector3.UP)
		camera.fov = 72.0
	
	camera.near = 0.1

# ========== GAME LOOP ==========
func _process(delta: float) -> void:
	_update_stage_notice(delta)
	var dev_skip_down: bool = Input.is_key_pressed(KEY_PAGEDOWN)
	var can_dev_skip: bool = state == PLAYING or state == PAUSED or state == FAILURE
	if DEV_SKIP_ENABLED and can_dev_skip and dev_skip_down and not _dev_skip_was:
		_dev_skip_level()
		_dev_skip_was = dev_skip_down
		return
	_dev_skip_was = dev_skip_down
	var paused_esc_down: bool = Input.is_key_pressed(KEY_ESCAPE)
	if paused_esc_down and not _esc_was and state == PAUSED:
		resume_game()
		_esc_was = paused_esc_down
		return
	if state != PLAYING:
		_esc_was = paused_esc_down
		_update_run_warning(delta)
		_update_ghost_state_label()
		return
	game_time += delta
	_update_run_warning(delta)
	_update_ghost_state_label()
	_apply_camera()

	# Sync camera state to player
	player.set("cam_yaw", cam_yaw)
	player.set("first_person", first_person)
	player.set("cam_basis", camera.global_transform.basis)
	
	# Hide head in first person
	var model = player.get_node_or_null("Model")
	if model:
		model.visible = not first_person

	# Timeline manager
	var tc: float = tl_mgr.get("cooldown")
	if tc > 0: tl_mgr.set("cooldown", tc - delta)
	
	# Direct input with debounce
	var q_down = Input.is_key_pressed(KEY_Q)
	var f_down = Input.is_key_pressed(KEY_F)
	var tab_down = Input.is_key_pressed(KEY_TAB)
	var esc_down = Input.is_key_pressed(KEY_ESCAPE)
	var v_down = Input.is_key_pressed(KEY_V)
	var slow = Input.is_key_pressed(KEY_SHIFT)
	var gd = delta * (0.2 if slow else 1.0)
	
	_record_rewind_history()
	# Update rewind ground marker in real-time
	_update_rewind_marker()
	
	# Cooldowns
	if _rewind_cooldown > 0: _rewind_cooldown -= delta
	if _freeze_cooldown > 0: _freeze_cooldown -= delta
	
	# Tab - Time Rewind: teleport to 3 seconds ago position
	if tab_down and not _tab_was:
		if _rewind_cooldown <= 0 and _rewind_uses_left > 0:
			_do_rewind()
	_tab_was = tab_down
	
	# Shift - Time Freeze: pause everything except player for 3 seconds
	var was_frozen = _freeze_active
	if slow and not _freeze_active and _freeze_cooldown <= 0 and _freeze_uses_left > 0:
		_start_freeze()
	if _freeze_active:
		_freeze_timer -= delta
		if _freeze_timer <= 0:
			_end_freeze()
	# End freeze when shift released early
	if not slow and _freeze_active and was_frozen:
		if _freeze_timer < FREEZE_DURATION - 0.3:  # Don't end immediately on first frame
			_end_freeze()
	
	# Handle freeze (skip enemies when frozen)
	if _freeze_active:
		_apply_camera()
		# Update freeze duration bar
		if is_instance_valid(_freeze_bar):
			_freeze_bar_panel.visible = true
			_freeze_bar.value = max(0.0, _freeze_timer / FREEZE_DURATION * 100.0)
		return  # Skip enemy/clone updates during freeze
	else:
		# Hide freeze bar when not freezing
		if is_instance_valid(_freeze_bar_panel):
			_freeze_bar_panel.visible = false
	
	# V - toggle view
	if v_down and not _v_was:
		first_person = not first_person
		cam_pitch = 0.0
		if not first_person:
			cam_dist = 14.0; cam_pitch = 0.75
	_v_was = v_down
	
	# ESC - pause
	if esc_down and not _esc_was:
		if state == PLAYING: pause_game()
		elif state == PAUSED: resume_game()
	_esc_was = esc_down
	
	# Q - clone charge
	if q_down and not _q_was:
		if _clone_charging:
			# Cancel charging
			_clone_charging = false
			_clone_charge_time = 0.0
		elif _clones_used_this_level < MAX_CLONES:
			# Start charging
			_clone_charging = true
			_clone_charge_time = 0.0
			_clone_charge_pos = player.position
			if is_instance_valid(audio) and audio.has_method("play_record_start"):
				audio.call("play_record_start")
	_q_was = q_down
	
	if _clone_charging:
		_clone_charge_time += gd
		if _clone_charge_time >= CLONE_CHARGE_TIME:
			_clone_charging = false
			_clone_charge_time = 0.0
			_spawn_clone_at(_clone_charge_pos)
	
	# F - interact
	if f_down and not _f_was:
		var lb = level_node.get_child(0) if level_node.get_child_count() > 0 else null
		if lb and lb.has_method("get_nearest_interactable"):
			var obj = lb.get_nearest_interactable(player.position)
			if obj:
				if is_instance_valid(audio) and audio.has_method("play_interact"):
					audio.call("play_interact")
				if obj.type == "button":
					var button_started := bool(lb.interact_with_button(obj.node))
					var button_message = lb.get_last_interaction_message() if lb.has_method("get_last_interaction_message") else ("按钮已启动" if button_started else "按钮已经启动")
					_show_stage_notice(str(button_message))
					if button_started and is_instance_valid(audio) and audio.has_method("play_door_open"):
						audio.call("play_door_open")
				elif obj.type == "block":
					var d = -camera.global_transform.basis.z; d.y = 0; d = d.normalized()
					if lb.has_method("push_block"):
						var pushed := bool(lb.push_block(obj.node, d))
						_show_stage_notice("箱子已推动" if pushed else "前方被挡住")
	_f_was = f_down
	
	# Attack (left mouse)
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		pass
	
	# Exit check
	var lb2 = level_node.get_child(0) if level_node.get_child_count() > 0 else null
	if lb2 and lb2.has_method("is_near_exit") and lb2.is_near_exit(player.position):
		_victory(); return
	
	if player.get("health") <= 0: fail_level(); return
	
	# Update clones
	_update_clones(delta)
	
	# Pressure plates check (player + clone positions)
	var all_positions = [player.position]
	for clone in _clones:
		if is_instance_valid(clone): all_positions.append(clone.global_position)
	var lb_level = level_node.get_child(0) if level_node.get_child_count() > 0 else null
	if lb_level and lb_level.has_method("set_plate_check_positions"):
		lb_level.call("set_plate_check_positions", all_positions)
	_update_stage_logic()
	
	# Update UI labels
	var top = ui_root.get_node("TopBar")
	var clone_remaining = MAX_CLONES - _clones_used_this_level
	
	# Update ability labels
	for c in top.get_children():
		if c is Panel and c.get_child_count() > 0:
			var l = c.get_child(0)
			if l is Label:
				if l.text.begins_with("克隆"):
					l.text = "克隆: " + str(clone_remaining) + "/" + str(MAX_CLONES)
				elif l.text.begins_with("蓄力"):
					if _clone_charging:
						l.text = "蓄力: " + str(max(0.0, CLONE_CHARGE_TIME - _clone_charge_time)).left(3) + "秒"
					else: l.text = "克隆: 就绪"
	
	# Abilities display in bottom bar + CD bar row
	var bot = ui_root.get_node_or_null("BottomBar")
	var names = ["克隆", "回溯", "冻结"]
	var remaining = [clone_remaining, _rewind_uses_left, _freeze_uses_left]
	var cds = [0.0, max(0.0, _rewind_cooldown), max(0.0, _freeze_cooldown)]
	var cd_max = [0.0, REWIND_COOLDOWN, FREEZE_COOLDOWN]
	var cd_names = ["CloneCD", "RewindCD", "FreezeCD"]
	if bot:
		# Update ability name labels
		var ab = bot.get_child(0) if bot.get_child_count() > 0 else null
		if ab and ab is HBoxContainer:
			var slots = ab.get_children()
			for i in range(min(slots.size(), 3)):
				var nlabel = slots[i].get_node_or_null("AbilityName")
				if nlabel is Label:
					nlabel.text = names[i] + " " + str(remaining[i]) + "/" + str(MAX_CLONES if i == 0 else (MAX_REWIND_USES if i == 1 else MAX_FREEZE_USES))
		# Update CD progress bars (direct children of BottomBar)
		for i in range(3):
			var cdbar = bot.get_node_or_null(cd_names[i]) as ProgressBar
			if cdbar:
				if cds[i] > 0 and cd_max[i] > 0:
					cdbar.visible = true
					cdbar.value = (1.0 - cds[i] / cd_max[i]) * 100.0
				else:
					cdbar.visible = false
					cdbar.value = 0.0

		# Cooldown percentage text and dedicated overlays for rewind/freeze
		if ab and ab is HBoxContainer and ab.get_child_count() >= 3:
			var n1slot = ab.get_child(1).get_node_or_null("AbilityName")
			if n1slot is Label:
				if cds[1] > 0:
					var t1 = snapped(cds[1], 0.1)
					n1slot.text = names[1] + " " + str(remaining[1]) + "/" + str(MAX_REWIND_USES) + " (" + str(t1) + "秒)"
				else:
					n1slot.text = names[1] + " " + str(remaining[1]) + "/" + str(MAX_REWIND_USES)

			var n2slot = ab.get_child(2).get_node_or_null("AbilityName")
			if n2slot is Label:
				if cds[2] > 0:
					var t2 = snapped(cds[2], 0.1)
					n2slot.text = names[2] + " " + str(remaining[2]) + "/" + str(MAX_FREEZE_USES) + " (" + str(t2) + "秒)"
				else:
					n2slot.text = names[2] + " " + str(remaining[2]) + "/" + str(MAX_FREEZE_USES)

		if is_instance_valid(_rewind_cooldown_panel) and is_instance_valid(_rewind_cooldown_bar):
			_rewind_cooldown_panel.visible = _rewind_cooldown > 0
			if _rewind_cooldown > 0:
				_rewind_cooldown_bar.value = clamp(100.0 * (1.0 - (_rewind_cooldown / REWIND_COOLDOWN)), 0.0, 100.0)
			else:
				_rewind_cooldown_bar.value = 0.0

		if is_instance_valid(_freeze_cooldown_panel) and is_instance_valid(_freeze_cooldown_bar):
			_freeze_cooldown_panel.visible = _freeze_cooldown > 0
			if _freeze_cooldown > 0:
				_freeze_cooldown_bar.value = clamp(100.0 * (1.0 - (_freeze_cooldown / FREEZE_COOLDOWN)), 0.0, 100.0)
			else:
				_freeze_cooldown_bar.value = 0.0
	
	var rec_bar = top.get_node_or_null("RecBarPanel/RecBar")
	if rec_bar:
		if _clone_charging:
			rec_bar.visible = true
			rec_bar.value = _clone_charge_time / CLONE_CHARGE_TIME * 100.0
		else:
			rec_bar.visible = false
	for c in top.get_children():
		if c is Panel and c.get_child_count() > 0:
			var lab = c.get_child(0)
			if lab is Label:
				if lab.text.contains("蓄力"):
					if _clone_charging:
						lab.text = "蓄力: " + str(max(0.0, CLONE_CHARGE_TIME - _clone_charge_time)).left(3) + "秒"
					else: lab.text = "克隆: 就绪"
				elif lab.text.begins_with("克隆"):
					lab.text = "克隆: " + str(clone_remaining) + "/" + str(MAX_CLONES)
				elif lab.text.begins_with("回溯"):
					lab.text = "回溯: " + str(_rewind_uses_left) + "/" + str(MAX_REWIND_USES)
				elif lab.text.begins_with("冻结"):
					lab.text = "冻结: " + str(_freeze_uses_left) + "/" + str(MAX_FREEZE_USES)
	
	var ip = ui_root.get_node_or_null("BottomBar/InteractionPrompt")
	if ip and lb2 and lb2.has_method("get_nearest_interactable"):
		var near_obj = lb2.get_nearest_interactable(player.position)
		ip.visible = near_obj != null
		if near_obj != null and ip.get_child_count() > 0:
			var prompt = ip.get_child(0) as Label
			if prompt:
				match str(near_obj.type):
					"button":
						prompt.text = "按钮已启动" if near_obj.node.get_meta("pressed") else "按 F 启动按钮"
					"block":
						prompt.text = "按 F 推箱子"
					_:
						prompt.text = "互动 [F]"

func _do_rewind() -> void:
	# Find position from REWIND_TIME seconds ago
	var target_pos = _get_current_rewind_target()
	var raw_target = target_pos
	var lb = get_level_builder()
	if lb and lb.has_method("sanitize_rewind_target"):
		target_pos = lb.call("sanitize_rewind_target", player.position, target_pos)
	if target_pos.distance_to(player.position) < 0.05 and raw_target.distance_to(player.position) > 0.05:
		return
	player.position = target_pos
	player.position.y += 0.1  # Slight pop up to avoid collision issues
	player.velocity = Vector3.ZERO
	_rewind_cooldown = REWIND_COOLDOWN
	_rewind_uses_left -= 1
	_mark_stage_skill("rewind")
	if is_instance_valid(audio) and audio.has_method("play_timeline_switch"):
		audio.call("play_timeline_switch")
	_rewind_history.clear()
	# Flash effect
	fx.call("spawn_clone_effect", target_pos + Vector3.UP * 1.0)

func _get_current_rewind_target() -> Vector3:
	var target_pos = player.position
	for h in _rewind_history:
		if game_time - h.time <= REWIND_TIME + 0.1:
			target_pos = h.pos
			break
	return target_pos

func _record_rewind_history() -> void:
	if _freeze_active and _freeze_rewind_anchor_active:
		_rewind_history = [{"pos": _freeze_rewind_anchor_pos, "time": game_time}]
		return
	_rewind_history.append({"pos": player.position, "time": game_time})
	while _rewind_history.size() > 0 and game_time - _rewind_history[0].time > REWIND_TIME:
		_rewind_history.pop_front()

func _update_rewind_marker() -> void:
	if not is_instance_valid(_rewind_marker): return
	var can_use = _rewind_uses_left > 0 and _rewind_cooldown <= 0
	if not can_use or _rewind_history.is_empty():
		_rewind_marker.visible = false
		return
	var target_pos = _get_current_rewind_target()
	_rewind_marker.global_position = Vector3(target_pos.x, 0.02, target_pos.z)
	_rewind_marker.visible = true

func _start_freeze() -> void:
	_freeze_active = true
	_freeze_timer = FREEZE_DURATION
	_freeze_rewind_anchor_active = true
	_freeze_rewind_anchor_pos = _get_current_rewind_target()
	_rewind_history = [{"pos": _freeze_rewind_anchor_pos, "time": game_time}]
	_mark_stage_skill("freeze")
	if is_instance_valid(audio) and audio.has_method("play_time_slow"):
		audio.call("play_time_slow")
	# Blue tint effect
	if world_env and world_env.environment:
		var ice = world_env.environment
		ice.ambient_light_color = Color(0.3, 0.35, 0.6)
		ice.ambient_light_energy = 2.0

func _end_freeze() -> void:
	_freeze_active = false
	if is_instance_valid(_freeze_bar_panel): _freeze_bar_panel.visible = false
	_freeze_cooldown = FREEZE_COOLDOWN
	_freeze_uses_left -= 1
	if world_env and world_env.environment:
		var env = world_env.environment
		env.ambient_light_color = Color(0.6, 0.6, 0.6)
		env.ambient_light_energy = 1.5

# === PUBLIC: Checked by enemies ===
func is_time_slowed() -> bool:
	return Input.is_key_pressed(KEY_SHIFT) and state == PLAYING

func is_time_frozen() -> bool:
	return _freeze_active and state == PLAYING

func is_past_timeline() -> bool:
	return false  # Timeline system replaced by rewind/freeze

func _on_tl_switch(_nt: int) -> void:
	var top = ui_root.get_node("TopBar")
	for c in top.get_children():
		if c is Panel and c.get_child_count() > 0:
			var l = c.get_child(0)
			if l is Label and (l.text == "玩家" or l.text == "过去"):
				l.text = "过去" if _nt == 1 else "玩家"

func _spawn_clone_at(pos: Vector3) -> void:
	var scene = get_tree().current_scene
	if not scene: return
	var clone = StaticBody3D.new()
	clone.name = "TimeClone"
	clone.add_to_group("pressure_actor")
	
	var col = CollisionShape3D.new()
	col.shape = BoxShape3D.new()
	col.shape.size = Vector3(0.45, 0.8, 0.3)
	clone.add_child(col)
	
	var model = Node3D.new()
	clone.add_child(model)
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0, 1, 1, 0.6)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission = Color(0, 1, 1); mat.emission_enabled = true; mat.emission_energy_multiplier = 0.5
	_add_clone_part(model, Vector3(0, 0.4, 0), Vector3(0.45, 0.55, 0.3), mat)
	_add_clone_part(model, Vector3(0, 0.85, 0), Vector3(0.3, 0.32, 0.3), mat)
	
	# Shrink-in animation
	model.scale = Vector3.ZERO
	
	# Add to scene FIRST, then set position
	scene.add_child(clone)
	clone.position = pos
	clone.position.y = 0.5
	
	var tw = get_tree().create_tween()
	tw.tween_property(model, "scale", Vector3.ONE, 0.3)
	
	_clones.append(clone)
	_clones_used_this_level += 1
	_mark_stage_skill("clone")
	if is_instance_valid(audio) and audio.has_method("play_clone_spawn"):
		audio.call("play_clone_spawn")
	while _clones.size() > MAX_CLONES:
		var c = _clones[0]; if is_instance_valid(c): c.queue_free(); _clones.pop_front()
	
	# Auto-destroy after 10s
	var timer = Timer.new()
	timer.wait_time = 10.0
	timer.one_shot = true
	timer.timeout.connect(func():
		if is_instance_valid(clone):
			var tw2 = get_tree().create_tween()
			tw2.tween_property(model, "scale", Vector3.ZERO, 0.5)
			tw2.finished.connect(func():
				if is_instance_valid(clone): clone.queue_free()
				_clones.erase(clone)
			)
		_clones.erase(clone)
	)
	clone.add_child(timer)
	timer.start()

func _update_clones(_delta: float) -> void:
	var dead = []
	for c in _clones:
		if not is_instance_valid(c): dead.append(c)
	for c in dead: _clones.erase(c)

func _add_clone_part(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> void:
	var m = MeshInstance3D.new(); m.mesh = BoxMesh.new(); m.mesh.size = size
	m.mesh.material = mat.duplicate(); m.position = pos; parent.add_child(m)

# ========== ACTIONS ==========
func _on_start() -> void: start_game()
func pause_game() -> void:
	state = PAUSED; player.process_mode = Node.PROCESS_MODE_DISABLED
	_set_run_warning_visible(false)
	pause_menu.visible = true; Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_instance_valid(audio) and audio.has_method("pause_music"):
		audio.call("pause_music")

func resume_game() -> void:
	state = PLAYING; player.process_mode = Node.PROCESS_MODE_INHERIT
	pause_menu.visible = false; Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if is_instance_valid(audio) and audio.has_method("resume_music"):
		audio.call("resume_music")
func _on_restart() -> void:
	state = PLAYING; game_time = 0.0
	player.visible = true
	player.set("health", 100); player.process_mode = Node.PROCESS_MODE_INHERIT
	main_menu.visible = false; pause_menu.visible = false; victory_scr.visible = false
	if failure_scr: failure_scr.visible = false
	for c in _clones: if is_instance_valid(c): c.queue_free()
	_clones.clear()
	_clones_used_this_level = 0
	_load_level(level_idx); Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if is_instance_valid(audio) and audio.has_method("resume_music"):
		audio.call("resume_music")
func _on_quit() -> void: quit_to_menu()
func _on_next() -> void: next_level()

func _victory() -> void:
	state = VICTORY; Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_set_run_warning_visible(false)
	player.set("health", min(player.get("health"), 100))
	level_idx += 1; victory_scr.visible = true
	if failure_scr: failure_scr.visible = false
	audio.call("play_victory")

func next_level() -> void:
	if level_idx < LEVEL_COUNT:
		state = PLAYING; game_time = 0.0; victory_scr.visible = false
		main_menu.visible = false; pause_menu.visible = false
		if failure_scr: failure_scr.visible = false
		_load_level(level_idx); Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		if is_instance_valid(audio) and audio.has_method("resume_music"):
			audio.call("resume_music")

func _dev_skip_level() -> void:
	if not DEV_SKIP_ENABLED:
		return
	level_idx = (level_idx + 1) % LEVEL_COUNT
	state = PLAYING
	game_time = 0.0
	player.visible = true
	player.set("health", 100)
	player.process_mode = Node.PROCESS_MODE_INHERIT
	main_menu.visible = false; pause_menu.visible = false; victory_scr.visible = false
	if failure_scr: failure_scr.visible = false
	for c in _clones: if is_instance_valid(c): c.queue_free()
	_clones.clear()
	_clones_used_this_level = 0
	_load_level(level_idx)
	_show_stage_notice("开发跳关：第 " + str(level_idx + 1) + " 关")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if is_instance_valid(audio) and audio.has_method("resume_music"):
		audio.call("resume_music")

func restart_level() -> void:
	state = PLAYING; game_time = 0.0; player.set("health", 100)
	player.visible = true
	player.process_mode = Node.PROCESS_MODE_INHERIT
	main_menu.visible = false; pause_menu.visible = false; victory_scr.visible = false
	if failure_scr: failure_scr.visible = false
	for c in _clones: if is_instance_valid(c): c.queue_free()
	_clones.clear()
	_clones_used_this_level = 0
	_load_level(level_idx); Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if is_instance_valid(audio) and audio.has_method("resume_music"):
		audio.call("resume_music")

func quit_to_menu() -> void:
	state = MENU; cl_sys.call("clear")
	_set_run_warning_visible(false)
	for c in level_node.get_children(): c.queue_free()
	player.process_mode = Node.PROCESS_MODE_DISABLED; player.visible = false
	main_menu.visible = true; pause_menu.visible = false; victory_scr.visible = false
	if failure_scr: failure_scr.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_instance_valid(_rewind_marker): _rewind_marker.visible = false
	if is_instance_valid(audio) and audio.has_method("play_menu_music"):
		audio.call("play_menu_music")
