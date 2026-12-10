extends Control
## EndSession - layar Kalah / Level Selesai / Menang (GDD 2.2 W2-10).
## Mode diambil dari meta "last_end": dead | level | win.

@onready var title: Label = $Title
@onready var stats: Label = $Stats
@onready var retry_btn: Button = $Box/Retry
@onready var menu_btn: Button = $Box/Menu

var _mode := "dead"
var _next := ""

func _ready() -> void:
	get_tree().paused = false
	_mode = String(GameState.get_meta("last_end",
		"win" if bool(GameState.get_meta("last_win", false)) else "dead"))
	_next = RoomManager.next_level(RoomManager.current_level)
	AudioManager.play_music("menu")

	match _mode:
		"level":
			title.text = "LEVEL SELESAI - %s" % RoomManager.level_name(RoomManager.current_level)
			title.add_theme_color_override("font_color", Color(0.6, 1, 0.75))
			retry_btn.text = "LANJUT KE %s" % RoomManager.level_name(_next) if _next != "" else "LANJUT"
		"win":
			title.text = "ANDA MENANG - SCHEMA DIPULIHKAN"
			title.add_theme_color_override("font_color", Color(0.6, 1, 0.75))
			retry_btn.text = "MAIN LAGI"
		_:
			_mode = "dead"
			title.text = "GAME OVER - HP HABIS"
			title.add_theme_color_override("font_color", Color(1, 0.55, 0.55))
			retry_btn.text = "ULANG LEVEL"

	var secs := int(GameState.run_time)
	stats.text = "Waktu: %d:%02d\nData Fragments: %d\nLogic Level: %d (XP %d)\nKnowledge Rank: %s\nAncient Record: %d\nPuzzle selesai: %d/%d" % [
		secs / 60, secs % 60, GameState.fragments, GameState.logic_level, GameState.logic_xp,
		GameState.rank(), GameState.ancient_records.size(),
		GameState.progress_count(), GameState.TOTAL_PUZZLES]
	retry_btn.pressed.connect(_on_retry)
	menu_btn.pressed.connect(_on_menu)

func _on_retry() -> void:
	AudioManager.play_sfx("ui_click")
	# health 0 dari sesi sebelumnya akan langsung mematikan player lagi
	if _mode != "win":
		GameState.set_health(GameState.health_max)
		GameState.set_energy(GameState.energy_max)
	match _mode:
		"level":
			# tiap level diawali pilih karakter, bukan ikut pilihan level sebelumnya
			RoomManager.goto_character_select(_next if _next != "" else "L1")
		"win":
			RoomManager.start_new_run()
		_:
			RoomManager.load_level(RoomManager.current_level if RoomManager.current_level != "" else "L1")

func _on_menu() -> void:
	AudioManager.play_sfx("ui_click")
	if _mode == "level":
		RoomManager.goto_level_select()
	else:
		RoomManager.goto_menu()
