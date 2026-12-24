extends Node
# tools/test.sh --window loads this through godot/override.cfg: Godot 4.3 pulls a --position outside the
# screen back onto it at start-up, so the window is moved away once it exists (it stays inactive).

const Pointer := preload("res://scripts/pointer.gd")
var _told := false
var _wanted := false

func _process(_delta: float) -> void:
	if not _wanted and Pointer.wanted == Input.MOUSE_MODE_CAPTURED:
		_wanted = true
		print("pointer: the game wants the mouse captured, background=", Pointer.background, ", real mode=", Input.mouse_mode)
	# a background run must leave the real pointer alone: say so loudly if anything set the mode directly
	if not _told and Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		_told = true
		push_error("background run changed Input.mouse_mode: use scripts/pointer.gd")

func _init() -> void:
	_ready()                             # as early as possible: a shots script may already have sized the window

func _ready() -> void:
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_position(Vector2i(-4000, -4000))
		DisplayServer.window_set_size(Vector2i(1280, 720))    # started as one borderless pixel
