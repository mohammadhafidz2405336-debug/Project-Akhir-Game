extends Area2D
## QueryGate - membaca predikat SELECT untuk Query Pulse (L5). Tekan E untuk
## memilih query aktif; tekan 4 di dekat baris data untuk menjalankan query.

@export var filter: Dictionary = {}
@export var query_text := "WHERE kota = 'Bandung'"

@onready var label: Label = $Label

func _ready() -> void:
	add_to_group("query_gate")
	label.text = "QUERY\n" + query_text + "\nTekan E"
	body_entered.connect(func(b: Node) -> void:
		if b.is_in_group("player"):
			b.interacting = self
			label.visible = true)
	body_exited.connect(func(b: Node) -> void:
		if b.is_in_group("player") and b.interacting == self:
			b.interacting = null
			label.visible = false)

func interact(player: Node) -> void:
	player.active_query = filter.duplicate()
	player.query_text = query_text
	AudioManager.play_sfx("puzzle_correct")
	EventBus.message.emit("Query aktif: SELECT * FROM baris %s. Tekan 4 untuk menjalankan Query Pulse." % query_text)
