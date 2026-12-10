extends Area2D
## NPC - pemberi cerita dan materi (tanpa soal). Membuka StoryUI saat E ditekan.
## Data: data/dialog/<dialog_id>.json  ({"nama","judul","story":[],"materi":[]})
## Kuis TIDAK di sini; kuis ada di `exam_shrine` menjelang gerbang bos.

@export var dialog_id := "L1_D01"
@export var sprite_path := "res://assets/sprites/npc/archivist.png"

var data: Dictionary = {}
var _ui: Node = null
var _reopen_block_until := 0
var _seen := false
var _base_y := -14.0

@onready var sprite: Sprite2D = $Sprite2D
@onready var label: Label = $Label

func _ready() -> void:
	add_to_group("npc")
	sprite.texture = load(sprite_path)
	# sprite ditempel di lantai: titik tumpu = kaki, bukan tengah tekstur
	if sprite.texture != null:
		var h := float(sprite.texture.get_height())
		_base_y = -0.5 * h
		# tekstur dengan padding transparan di bawah: pakai piksel opaque terbawah
		var img := sprite.texture.get_image()
		if img != null:
			var used := img.get_used_rect()
			if used.size.y > 0:
				_base_y = 0.5 * h - float(used.end.y)
	sprite.position = Vector2(0, _base_y)
	_seen = GameState.solved_puzzles.has(dialog_id)
	label.text = "Sudah belajar" if _seen else "Tekan E"
	label.visible = false
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	var f := FileAccess.open("res://data/dialog/%s.json" % dialog_id, FileAccess.READ)
	if f == null:
		push_error("NPC: data dialog tidak ada: %s" % dialog_id)
		return
	data = JSON.parse_string(f.get_as_text())

func _process(_delta: float) -> void:
	sprite.position.y = _base_y + sin(Time.get_ticks_msec() / 420.0) * 1.2

func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("player") and _ui == null:
		body.interacting = self
		label.visible = true

func _on_body_exited(body: Node2D) -> void:
	if body.is_in_group("player") and body.interacting == self:
		body.interacting = null
		label.visible = false

func interact(_player: Node) -> void:
	if _ui != null or data.is_empty():
		return
	if Time.get_ticks_msec() < _reopen_block_until:
		return
	label.visible = false
	var ui: Node = load("res://scripts/ui/story_ui.gd").new()
	ui.name = "StoryUI"
	ui.data = data
	ui.quiz = false          # NPC hanya bercerita dan memberi materi
	ui.finished.connect(_on_finished)
	add_child(ui)
	_ui = ui
	ui.start()

func _on_finished(_id: String, _correct: int, _total: int) -> void:
	_ui = null
	_reopen_block_until = Time.get_ticks_msec() + 300
	_seen = true
	label.text = "Sudah belajar"
	label.visible = true
