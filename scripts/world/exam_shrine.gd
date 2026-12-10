extends Area2D
## Exam Shrine - satu titik kuis di depan gerbang bos. Membuka StoryUI mode kuis saja.
## Data: data/dialog/<exam_id>.json ({"nama","judul","questions":[...]})
##
## Alur: belum lulus -> kuis penuh (reward gerbang). Sudah lulus -> dialog konfirmasi
## "Ulangi latihan soal?" ; mode latihan tidak memberi reward/gerbang ganda.

@export var exam_id := "L1_EXAM"
@export var sprite_path := "res://assets/sprites/ui/terminal.png"

var data: Dictionary = {}
var _ui: Node = null
var _confirm: CanvasLayer = null
var _opening := false
var _reopen_block_until := 0

@onready var sprite: Sprite2D = $Sprite2D
@onready var label: Label = $Label
var _base_y := -12.0

func _ready() -> void:
	add_to_group("exam_shrine")
	sprite.texture = load(sprite_path)
	# dasar sprite menempel di lantai
	if sprite.texture != null:
		_base_y = -0.5 * float(sprite.texture.get_height())
	sprite.position.y = _base_y
	label.visible = false
	label.text = "Tekan E: ujian akhir"
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	var f := FileAccess.open("res://data/dialog/%s.json" % exam_id, FileAccess.READ)
	if f == null:
		push_error("ExamShrine: data ujian tidak ada: %s" % exam_id)
		return
	data = JSON.parse_string(f.get_as_text())
	if GameState.solved_puzzles.has(exam_id):
		label.text = "Lulus — E untuk latihan"

func _process(_delta: float) -> void:
	sprite.position.y = _base_y + sin(Time.get_ticks_msec() / 500.0) * 2.0

func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("player") and not is_instance_valid(_ui):
		body.interacting = self
		label.visible = true

func _on_body_exited(body: Node2D) -> void:
	if body.is_in_group("player") and body.interacting == self:
		body.interacting = null
		label.visible = false

## E di dekat shrine. Debounce: satu kunci per pembukaan, jadi spam E tidak
## menumpuk StoryUI (dulu tiap tekan E membuat instance dialog baru).
func interact(_player: Node) -> void:
	# referensi ke node yang sudah dibebaskan (mis. level di-reload saat dialog
	# terbuka) tidak boleh mengunci shrine selamanya -> cek validitas, bukan != null
	if _opening or is_instance_valid(_ui) or is_instance_valid(_confirm) or data.is_empty():
		return
	if Time.get_ticks_msec() < _reopen_block_until:
		return
	if GameState.solved_puzzles.has(exam_id):
		_open_confirm()
		return
	_start_quiz(false)

func _start_quiz(practice: bool) -> void:
	_opening = true
	label.visible = false
	var ui: Node = load("res://scripts/ui/story_ui.gd").new()
	ui.name = "StoryUI"
	ui.data = data
	ui.quiz = true           # hanya kuis, tanpa halaman cerita/materi
	ui.practice = practice   # latihan: tanpa reward & tanpa membuka gerbang
	ui.finished.connect(_on_finished)
	add_child(ui)
	_ui = ui
	ui.start()

func _on_finished(_id: String, correct: int, total: int) -> void:
	_ui = null
	_opening = false
	_reopen_block_until = Time.get_ticks_msec() + 350
	label.visible = true
	if GameState.solved_puzzles.has(exam_id):
		label.text = "Lulus %d/%d (%d bintang) — gerbang terbuka" % [correct, total, GameState.exam_stars(correct, total)]
	elif total > 0:
		label.text = "Belum lulus %d/%d — tekan E" % [correct, total]
	else:
		label.text = "Tekan E: ujian akhir"

## ---------- konfirmasi latihan ulang (sudah lulus) ----------
## Panel kecil sendiri, bukan Window: aman di export Web (subwindow) dan tetap
## bisa diklik saat tree di-pause.
func _open_confirm() -> void:
	if is_instance_valid(_confirm):
		return
	label.visible = false
	_confirm = CanvasLayer.new()
	_confirm.layer = 21
	_confirm.process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirm.add_child(root)

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)

	var box := VBoxContainer.new()
	box.anchor_left = 0.5
	box.anchor_right = 0.5
	box.anchor_top = 0.5
	box.anchor_bottom = 0.5
	box.offset_left = -170
	box.offset_right = 170
	box.offset_top = -54
	box.offset_bottom = 54
	box.add_theme_constant_override("separation", 8)
	root.add_child(box)

	var t := Label.new()
	t.text = "Sudah lulus. Ulangi latihan soal?"
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 13)
	box.add_child(t)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	var ya := Button.new()
	ya.text = "Ya (E)"
	ya.custom_minimum_size = Vector2(110, 30)
	ya.pressed.connect(func() -> void: _close_confirm(true))
	row.add_child(ya)
	var tidak := Button.new()
	tidak.text = "Tidak (Esc)"
	tidak.custom_minimum_size = Vector2(110, 30)
	tidak.pressed.connect(func() -> void: _close_confirm(false))
	row.add_child(tidak)

	add_child(_confirm)
	get_tree().paused = true
	process_mode = Node.PROCESS_MODE_ALWAYS   # supaya E/Esc tetap masuk saat pause
	ya.grab_focus()

func _close_confirm(lanjut: bool) -> void:
	if _confirm == null:
		return
	_confirm.queue_free()
	_confirm = null
	get_tree().paused = false
	process_mode = Node.PROCESS_MODE_INHERIT
	label.visible = true
	_reopen_block_until = Time.get_ticks_msec() + 250
	if lanjut:
		_start_quiz(true)

func _unhandled_input(event: InputEvent) -> void:
	if _confirm == null:
		return
	if event.is_action_pressed("interact") or event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		_close_confirm(true)
	elif event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close_confirm(false)
