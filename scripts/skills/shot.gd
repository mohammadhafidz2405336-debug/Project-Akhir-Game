extends Area2D
## Shot - peluru tembakan karakter (K). Terbang lurus, melukai musuh, lalu hilang
## setelah menempuh jarak maksimum. Kristal dinding PK tidak rusak oleh peluru.

const RANGE := 320.0

var dir := 1
var damage := 2
var speed := 340.0
var _traveled := 0.0
var _hit_ids := {}

@onready var sprite: Sprite2D = $Sprite2D

func setup(direction: int, dmg: int, spd: float) -> void:
	dir = direction
	damage = dmg
	speed = spd

func _ready() -> void:
	sprite.flip_h = dir < 0
	area_entered.connect(_on_area_entered)
	body_entered.connect(_on_body_entered)

func _physics_process(delta: float) -> void:
	var step := speed * dir * delta
	position.x += step
	_traveled += absf(step)
	if _traveled >= RANGE:
		queue_free()

func _on_body_entered(body: Node2D) -> void:
	# dinding/lantai menghentikan peluru
	if body is StaticBody2D or body is TileMapLayer or body is TileMap:
		queue_free()

func _on_area_entered(area: Area2D) -> void:
	var id := area.get_instance_id()
	if _hit_ids.has(id):
		return
	_hit_ids[id] = true
	# Kristal dinding PK tahan peluru: dinding hanya terbuka dengan memukul
	# kristal (J) atau memasang kunci yang dibawa.
	if area.is_in_group("pk_crystal") or area.has_method("on_strike"):
		queue_free()
		return
	var t: Node = area if area.has_method("take_hit") else area.get_parent()
	if t != null and t.has_method("take_hit"):
		t.take_hit(damage, dir)
		queue_free()