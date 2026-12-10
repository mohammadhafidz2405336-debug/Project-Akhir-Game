extends Area2D
## UniqueStrike - terjangan 80 px; melukai musuh dan memicu PKBarrier (GDD 3.3).

const TRAVEL := 80.0
const SPEED := 320.0

var dir := 1
var damage := 4
var _traveled := 0.0
var _hit_ids := {}

@onready var sprite: Sprite2D = $Sprite2D

func setup(direction: int, dmg: int) -> void:
	dir = direction
	damage = dmg

func _ready() -> void:
	sprite.flip_h = dir < 0
	sprite.modulate = Color(1.6, 1.4, 0.7)
	area_entered.connect(_on_area_entered)
	body_entered.connect(_on_body_entered)

func _physics_process(delta: float) -> void:
	var step := SPEED * dir * delta
	position.x += step
	_traveled += absf(step)
	if _traveled >= TRAVEL:
		queue_free()

## Tembok/lantai menghentikan jurus. Dulu strike hanya memantau area sehingga
## efeknya menembus dinding solid (terlihat di L2).
func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("secret_wall") or body.is_in_group("strike_pass"):
		return   # dinding rahasia memang dirancang bisa ditembus
	if body is StaticBody2D or body is TileMapLayer or body is TileMap:
		queue_free()

func _on_area_entered(area: Area2D) -> void:
	var id := area.get_instance_id()
	if _hit_ids.has(id):
		return
	_hit_ids[id] = true
	# kristal PK punya skrip sendiri; Hurtbox musuh tidak punya metode -> ambil parent
	var t: Node = area if area.has_method("on_strike") else area.get_parent()
	if t == null:
		return
	if t.has_method("on_strike"):
		t.on_strike()
	elif t.has_method("take_hit"):
		t.take_hit(damage, dir)