extends Area2D
## QueryPulse - Query Pulse (tombol 4, 15 Energy): menjalankan filter aktif
## terhadap baris data dalam radius; hanya baris yang lolos yang menjadi solid.

const RADIUS := 260.0
const ACTIVE_TIME := 10.0
const DURATION := 0.45

var filter: Dictionary = {}
var _t := 0.0
var activated := 0

@onready var shape: CollisionShape2D = $CollisionShape2D

func setup(f: Dictionary) -> void:
	filter = f

func _ready() -> void:
	AudioManager.play_sfx("skill")
	var c := CircleShape2D.new()
	c.radius = 8.0
	shape.shape = c
	if filter.is_empty():
		EventBus.message.emit("Tidak ada query aktif. Baca Query Gate dulu (tekan E).")
		queue_free()
		return
	for n in get_tree().get_nodes_in_group("query_row"):
		if global_position.distance_to(n.global_position) <= RADIUS and n.has_method("matches"):
			if n.matches(filter):
				n.activate(ACTIVE_TIME)
				activated += 1
	EventBus.message.emit("Query Pulse: %d baris lolos filter." % activated)

func _process(delta: float) -> void:
	_t += delta
	var c := shape.shape as CircleShape2D
	if c != null:
		c.radius = lerpf(8.0, RADIUS, clampf(_t / DURATION, 0.0, 1.0))
	if _t >= DURATION:
		queue_free()
