# ========== UI Manager ==========
extends CanvasLayer

@onready var timeline_label = get_node_or_null("TopBar/TimelinePanel/TimelineLabel") as Label
@onready var clone_count_label = get_node_or_null("TopBar/ClonePanel/CloneCount") as Label
@onready var record_time_label = get_node_or_null("TopBar/ClonePanel/RecordTime") as Label
@onready var objective_label = get_node_or_null("TopBar/ObjectivePanel/ObjectiveText") as Label
@onready var interaction_prompt = get_node_or_null("BottomBar/InteractionPrompt") as Panel

func update_timeline_label(text: String) -> void:
	if timeline_label: timeline_label.text = text

func update_timeline_cooldown(_p: float) -> void:
	pass

func update_clone_count(count: int) -> void:
	if clone_count_label:
		clone_count_label.text = "克隆: " + str(count) + "/" + str(GameConstants.MAX_CLONES)

func update_record_time(record_time: float, is_recording: bool) -> void:
	if not record_time_label: return
	if is_recording:
		var remaining_time = max(0.0, GameConstants.MAX_RECORD_TIME - record_time)
		record_time_label.text = "录制中: " + str(remaining_time).left(3) + "秒"
	else:
		record_time_label.text = "录制: --"

func update_objective(text: String) -> void:
	if objective_label: objective_label.text = text

func update_health(_h: int) -> void:
	pass

func show_interaction_prompt(visible: bool) -> void:
	if interaction_prompt: interaction_prompt.visible = visible

func show_main_menu() -> void:
	$MainMenu.visible = true
	$PauseMenu.visible = false
	$VictoryScreen.visible = false

func hide_main_menu() -> void:
	$MainMenu.visible = false

func show_pause_menu() -> void:
	$PauseMenu.visible = true

func hide_pause_menu() -> void:
	$PauseMenu.visible = false

func show_victory_screen(stats: Dictionary = {}) -> void:
	$VictoryScreen.visible = true
	var n = $VictoryScreen/StatsLabel
	if n is Label:
		n.text = "用时: " + stats.get("time", "--")
		n.text += "\n使用克隆: " + str(stats.get("clones", 0))
		n.text += "\n生命值: " + str(stats.get("health", 100))

func hide_victory_screen() -> void:
	$VictoryScreen.visible = false
