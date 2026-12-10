extends StaticBody2D
## GhostPlatform - tile "G": platform tembus (one-way). Bisa dilewati saat
## berjalan/jumping naik, tapi bisa dipijak dari atas sehingga jalur ke
## atribut di ketinggian tetap bisa dicapai. Data Scan hanya membuatnya terang.

var _revealed := false

func _ready() -> void:
	# one-way: tabrakan hanya dari atas, jadi tidak menyumbat lorong setinggi kepala
	for c in get_children():
		if c is CollisionShape2D:
			c.one_way_collision = true
			c.one_way_collision_margin = 6.0
	set_collision_layer_value(1, true)
	modulate = Color(1, 1, 1, 0.35)

func reveal(seconds: float) -> void:
	if _revealed:
		return
	_revealed = true
	modulate = Color(1, 1, 1, 1)
	await get_tree().create_timer(seconds).timeout
	if is_instance_valid(self) and _revealed:
		modulate = Color(1, 1, 1, 0.8)