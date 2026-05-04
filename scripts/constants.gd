# ========== Game Constants ==========
extends RefCounted
class_name GameConstants

enum TileType {
	EMPTY = 0,
	FLOOR = 1,
	WALL = 2,
	PLATFORM = 3,
	PRESSURE_PLATE = 4,
	DOOR = 5,
	PUSHABLE_BLOCK = 6,
	BUTTON = 7,
	SPAWN = 8,
	EXIT = 9,
	ENEMY_PATROL = 10,
}

enum Timeline { PRESENT, PAST }
enum GameState { MENU, PLAYING, PAUSED, VICTORY }

const PLAYER_SPEED = 8.0
const PLAYER_JUMP_VELOCITY = 12.0
const GRAVITY = 24.0
const MAX_CLONES = 3
const MAX_RECORD_TIME = 10.0
const TIMELINE_COOLDOWN = 3.0
const TIME_SLOW_FACTOR = 0.2
const INTERACTION_RANGE = 2.5
const TILE_SIZE = 2.0
const WALL_HEIGHT = 3.0
const PLATFORM_HEIGHT = 1.5
const PLAYER_HEIGHT = 1.6
const PLAYER_RADIUS = 0.3
const BLOCK_SIZE = 1.0

# Colors
const COLOR_PAST_WARM = Color(1.0, 0.7, 0.28)
const COLOR_PAST_GOLD = Color(1.0, 0.84, 0.0)
const COLOR_PRESENT_TEAL = Color(0.306, 0.804, 0.769)
const COLOR_PRESENT_BLUE = Color(0.333, 0.435, 0.71)
const COLOR_CLONE_CYAN = Color(0.0, 1.0, 1.0)
const COLOR_ENEMY_RED = Color(1.0, 0.267, 0.267)
const COLOR_EXIT_GOLD = Color(1.0, 0.84, 0.0)
const COLOR_PLATE_GOLD = Color(1.0, 0.84, 0.0)
const COLOR_BUTTON_RED = Color(1.0, 0.267, 0.267)
