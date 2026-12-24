extends RefCounted
# Every mouse-mode change and read goes through here. In a background test run (TEST_BACKGROUND=1, set by tools/test.sh
# for windowed runs) Input.mouse_mode is never touched, so the real pointer is not captured, clipped or moved: the game
# and the tests behave as if it were, from `wanted`.

static var background: bool = OS.get_environment("TEST_BACKGROUND") == "1"
static var wanted: Input.MouseMode = Input.MOUSE_MODE_VISIBLE

static func set_mode(m: Input.MouseMode) -> void:
	wanted = m
	if not background:
		Input.mouse_mode = m

static func mode() -> Input.MouseMode:
	return wanted if background else Input.mouse_mode
