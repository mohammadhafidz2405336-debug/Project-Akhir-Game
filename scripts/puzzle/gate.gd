extends StaticBody2D
## Gate - pintu yang terbuka bila puzzle terkait selesai (atau arena tertutup).

@export var puzzle_id := ""
@export var closes := false

@onready var shape_node: CollisionShape2D = $CollisionShape2D
@onready var sprite: Sprite2D = $Sprite2D

func _ready() -> void:
	var rect := RectangleShape2D.new()
	rect.size = Vector2(16, 48)
	shape_node.shape = rect
	shape_node.position = Vector2(0, -24)
	sprite.region_enabled = true
	sprite.region_rect = Rect2(64, 0, 16, 16)
	sprite.texture = load("res://assets/tilesets/%s.png" % _region())
	sprite.position = Vector2(8, -24)
	sprite.scale = Vector2(1, 3)
	if closes:
		# gate arena: mulai terbuka, ditutup saat player masuk arena,
		# dibuka lagi saat guardian tumbang (level_base)
		_open()
		return
	if puzzle_id == "":
		return
	if GameState.solved_puzzles.has(puzzle_id):
		_open()
	else:
		EventBus.puzzle_solved.connect(_on_puzzle_solved)

func _on_puzzle_solved(id: String, _stars: int) -> void:
	if id == puzzle_id:
		_open()

func _region() -> String:
	match RoomManager.current_level:
		"L2": return "l2"
		"L4": return "l4"
		"L5": return "l5"
	return "l3" if RoomManager.current_level == "L3" else "l1"

func _open() -> void:
	shape_node.set_deferred("disabled", true)
	var t := create_tween()
	t.tween_property(self, "modulate", Color(1, 1, 1, 0.15), 0.3)

func open_gate() -> void:
	_open()

func close_gate() -> void:
	shape_node.set_deferred("disabled", false)
	modulate = Color(1, 1, 1, 1)