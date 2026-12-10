extends Area2D
## PKKeyHole - lubang kunci di tengah kristal gerbang. Sambungkan kunci yang dibawa
## dengan E. Bila kolom kunci unik & tanpa NULL, gerbang pecah. Bila tidak, kunci
## ditolak dan kembali ke pemain dengan penjelasan.

@export var puzzle_id := "L2_P01"

@onready var label: Label = $Label
@onready var sprite: Sprite2D = $Sprite2D

var barrier: Node = null
var _armed := false   # pemain sedang menempel lubang kunci

func _ready() -> void:
	add_to_group("pk_hole")
	sprite.texture = load("res://assets/sprites/ui/key_hole.png")
	label.add_theme_font_size_override("font_size", 7)
	KeyCarrier.changed.connect(_update_label)   # prompt langsung ikut berubah saat kunci diambil/dilepas
	_update_label()
	body_entered.connect(func(b: Node):
		if b.is_in_group("player"):
			b.interacting = self
			_armed = true
			_update_label())
	body_exited.connect(func(b: Node):
		if b.is_in_group("player"):
			if b.interacting == self:
				b.interacting = null
			_armed = false)

func _process(_d: float) -> void:
	_update_label()

func _update_label() -> void:
	if barrier == null:
		return
	label.visible = _armed and not barrier.solved
	if KeyCarrier.has_key() and KeyCarrier.puzzle_id == puzzle_id:
		label.text = "E: pasang %s" % KeyCarrier.column
	else:
		label.text = "Lubang kunci"

func interact(_player: Node) -> void:
	if barrier == null or barrier.solved or not _armed:
		return
	if not KeyCarrier.has_key() or KeyCarrier.puzzle_id != puzzle_id:
		# Pakai 1 Puzzle Hint bila ada: sorot kolom yang unik di legenda
		if GameState.use_hint() and barrier.has_method("show_hint"):
			barrier.show_hint()
			return
		EventBus.message.emit("Kau belum membawa kunci untuk gerbang ini.")
		AudioManager.play_sfx("puzzle_wrong")
		return
	if barrier.try_key(KeyCarrier.column):
		KeyCarrier.clear()
