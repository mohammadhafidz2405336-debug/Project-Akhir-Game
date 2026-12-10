extends Area2D
## PuzzleZone - mencatat satu puzzle eksploratif sebagai selesai saat pemain
## melewati zona (L4_JOIN, L5_QUERY). Tanpa UI pilihan ganda: penyelesaian
## nyata adalah melewati geometri yang hanya bisa dilintasi bila konsepnya benar.

@export var puzzle_id := "L4_JOIN"
@export var stars := 3
@export var xp := 120

var _done := false

func _ready() -> void:
	add_to_group("puzzle_zone")
	collision_layer = 0
	collision_mask = 2
	body_entered.connect(func(b: Node) -> void:
		if not _done and b.is_in_group("player"):
			_done = true
			GameState.solve_puzzle(puzzle_id, stars, xp)
			AudioManager.play_sfx("puzzle_correct")
			EventBus.message.emit("Puzzle %s selesai." % puzzle_id))
