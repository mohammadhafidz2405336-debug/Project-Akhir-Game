extends Area2D
## ExitMarker - pintu keluar level. target_room disimpan agar Minggu 3 mudah
## menyambungkan ke Hub (GDD 2.2 catatan) tanpa menulis ulang scene.

@export var target_room := "level_select"

@onready var label: Label = $Label
@onready var sprite: Sprite2D = $Sprite2D

func _ready() -> void:
	add_to_group("exit_marker")
	label.text = "KELUAR"
	body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node2D) -> void:
	if not body.is_in_group("player"):
		return
	if not GameState.is_boss_down(RoomManager.current_level):
		EventBus.message.emit("Pintu keluar terkunci: kalahkan bos level ini dulu.")
		label.text = "TERKUNCI"
		return
	label.text = "KELUAR"
	AudioManager.play_sfx("victory")
	GameState.complete_level(RoomManager.current_level)
	SaveManager.save_game()
	# level terakhir -> layar menang; level lain -> layar "level selesai" + lanjut
	if RoomManager.next_level(RoomManager.current_level) == "":
		RoomManager.goto_end_session(true, "win")
	else:
		RoomManager.goto_end_session(true, "level")