extends CanvasLayer
## PauseMenu - satu-satunya pemilik tombol "pause" (Esc/P).

@onready var resume_btn: Button = $Panel/Box/Resume
@onready var menu_btn: Button = $Panel/Box/Menu

func _ready() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	resume_btn.pressed.connect(toggle)
	menu_btn.pressed.connect(_goto_menu)

## Ditangani di sini, bukan di level_base: node level berhenti memproses input
## saat tree paused, sehingga Esc/P tidak bisa menutup menu yang baru dibuka.
func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("pause"):
		return
	if not visible and get_tree().paused:
		return   # pause sedang dipegang dialog/ujian
	toggle()
	get_viewport().set_input_as_handled()

func toggle() -> void:
	visible = not visible
	get_tree().paused = visible
	AudioManager.play_sfx("ui_click")

func _goto_menu() -> void:
	get_tree().paused = false
	RoomManager.goto_menu()
