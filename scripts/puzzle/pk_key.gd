extends Area2D
## PKKey - kunci PK yang dipajang di depan gerbang. Tekan E untuk memegangnya;
## kunci tidak hilang, jadi kau bisa menukarnya bila tebakanmu ditolak lubang kunci.
## Hanya satu kunci dipegang pada satu waktu (KeyCarrier).

@export var puzzle_id := "L2_P01"
@export var column := "NIM"

@onready var sprite: Sprite2D = $Sprite2D
@onready var label: Label = $Label

var _t := 0.0
var _near := false

func _ready() -> void:
	add_to_group("pk_key")
	sprite.texture = load("res://assets/sprites/ui/key_pk.png")
	label.add_theme_font_size_override("font_size", 7)
	KeyCarrier.changed.connect(_refresh)
	body_entered.connect(func(b: Node):
		if b.is_in_group("player"):
			_near = true
			b.interacting = self
			_refresh())
	body_exited.connect(func(b: Node):
		if b.is_in_group("player"):
			_near = false
			if b.interacting == self:
				b.interacting = null
			_refresh())
	_refresh()

func _process(delta: float) -> void:
	_t += delta
	sprite.position.y = -9 + sin(_t * 2.4) * 1.5
	# Hanya kunci TERDEKAT yang menampilkan label: kunci-kunci ini berjarak 2 tile,
	# jadi label selebar apa pun akan bertumpuk bila semuanya tampil sekaligus.
	var p := get_tree().get_first_node_in_group("player")
	if p == null:
		return
	var mine := absf(p.global_position.x - global_position.x)
	var best := true
	for k in get_tree().get_nodes_in_group("pk_key"):
		if k != self and k.puzzle_id == puzzle_id:
			if absf(p.global_position.x - k.global_position.x) < mine:
				best = false
				break
	label.visible = _near and best and mine < 20.0

func _held() -> bool:
	return KeyCarrier.has_key() and KeyCarrier.puzzle_id == puzzle_id \
		and KeyCarrier.column == column

func _refresh() -> void:
	var held := _held()
	label.text = ("E: ambil " + column) if not held else ("Dibawa: " + column)
	sprite.modulate = Color(1, 1, 1, 0.35) if held else Color(1, 1, 1, 1)

func interact(_player: Node) -> void:
	if _held():
		EventBus.message.emit("Kau sudah membawa kunci %s." % column)
		return
	KeyCarrier.carry(puzzle_id, column)
	AudioManager.play_sfx("pickup")
	EventBus.message.emit("Kunci %s dipegang. Pasang di lubang kunci gerbang." % column)
