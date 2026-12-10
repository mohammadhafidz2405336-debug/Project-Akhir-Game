extends Area2D
## OrphanGlitch - pecahan baris FK yatim yang mengejar pemain.
##
## Dulu node ini diam dan menghapus dirinya setelah 15 detik, sehingga Orphan Glitch
## di L3 (x=124) sudah lenyap sebelum pemain tiba dan tidak berfungsi sebagai musuh.
## Sekarang: tidak pernah hilang sendiri, mengejar pemain dalam radius tertentu,
## dan tetap mati sekali pukul (take_hit).

@export var damage := 1
@export var speed := 70.0
@export var aggro_range := 260.0

var _t := 0.0
var _player: Node2D

func _ready() -> void:
	add_to_group("enemy")
	add_to_group("orphan_glitch")
	body_entered.connect(_on_body_entered)
	_player = get_tree().get_first_node_in_group("player")

func _physics_process(delta: float) -> void:
	_t += delta
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player")
		return
	var d := _player.global_position - global_position
	if d.length() > 4.0 and d.length() < aggro_range:
		global_position += d.normalized() * speed * delta
	# melayang halus: tanda objek ini "glitch", tanpa mengubah posisi mendatar
	rotation = sin(_t * 4.0) * 0.06

func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("player") and body.has_method("hurt"):
		body.hurt(damage, global_position)

func take_hit(_amount: int, _dir: int = 1) -> void:
	queue_free()

func hit_damage() -> int:
	return damage