extends StaticBody2D
## Bridge - jembatan Relation Bridge hasil link FK->PK yang valid (GDD 3.3).

@export var lifetime := 20.0

var _from := Vector2.ZERO
var _to := Vector2.ZERO
var anchors: Array = []   # anchor PK & FK pembentuk jembatan ini

@onready var timer: Timer = $Timer
@onready var line: Line2D = $Line2D
@onready var shape_node: CollisionShape2D = $CollisionShape2D
@onready var glow: Sprite2D = $Sprite2D

## from/to = posisi anchor (sumber relasi); deck_y = permukaan lantai level.
## Jembatan selalu dipasang mendatar di ketinggian dek, bukan di ketinggian anchor,
## supaya bisa diinjak tanpa melompat 64 px dan tidak jadi langit-langit.
## Dek 10 px tebal: titik tengah ditaruh (surface + 5) agar PERMUKAAN ATAS dek
## tepat setinggi lantai. Kalau dek lebih tinggi dari lantai, player yang berjalan
## turun dari tepi lantai sudah berada di bawah permukaan one-way -> jatuh menembus.
const THICKNESS := 10.0

func setup(from: Vector2, to: Vector2, surface_y: float = NAN) -> void:
	var y: float = (from.y if is_nan(surface_y) else surface_y) + THICKNESS * 0.5
	_from = Vector2(from.x, y)
	_to = Vector2(to.x, y)

## Ingat anchor asalnya supaya bisa dikembalikan ke status selectable.
func link(pk: Node, fk: Node) -> void:
	anchors = [pk, fk]

## Kembalikan PK & FK ke status bisa dipilih lagi saat jembatan hilang.
func release_anchors() -> void:
	for a in anchors:
		if is_instance_valid(a) and a.has_method("release"):
			a.release()
	anchors = []

func _ready() -> void:
	add_to_group("bridge")
	if _to == Vector2.ZERO:
		_to = _from + Vector2(96, 0)
	var mid := (_from + _to) * 0.5
	var length := _from.distance_to(_to)
	global_position = mid
	# dek selalu mendatar: rotasi 180 membuat one-way collision berbalik jadi langit-langit
	rotation = 0.0
	var rect := RectangleShape2D.new()
	rect.size = Vector2(maxf(16.0, length), THICKNESS)
	shape_node.shape = rect
	shape_node.one_way_collision = true   # bisa dilewati dari bawah, tidak mengurung player
	# garis digambar tepat di permukaan atas dek
	line.points = PackedVector2Array([Vector2(-length * 0.5, -THICKNESS * 0.5), Vector2(length * 0.5, -THICKNESS * 0.5)])
	glow.position = Vector2(0, -18)
	line.width = 4.0
	timer.wait_time = lifetime
	timer.timeout.connect(dissolve)
	timer.start()
	modulate = Color(1, 1, 1, 0)
	var t := create_tween()
	t.tween_property(self, "modulate", Color(1, 1, 1, 1), 0.18)

func dissolve() -> void:
	release_anchors()
	var t := create_tween()
	t.set_parallel(true)
	t.tween_property(self, "modulate", Color(1, 0.4, 1, 0), 0.35)
	t.tween_property(line, "width", 0.0, 0.35)
	await t.finished
	queue_free()
