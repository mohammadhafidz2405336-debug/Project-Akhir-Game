extends Area2D
## Gelombang kejut dari hantam-tanah golem: merambat di lantai, lalu hilang.
## Dibuat langsung dari kode (tanpa .tscn) supaya tidak ada aset tambahan.

var dir := 1
var damage := 2
var _t := 0.0
const HIDUP := 0.7
const LAJU := 210.0

func _ready() -> void:
	name = "Shockwave"
	collision_layer = 16
	collision_mask = 2
	monitoring = true
	var cs := CollisionShape2D.new()
	var r := RectangleShape2D.new()
	r.size = Vector2(18, 16)
	cs.shape = r
	cs.position = Vector2(0, -8)
	add_child(cs)
	var vis := ColorRect.new()
	vis.color = Color(1.0, 0.72, 0.3, 0.85)
	vis.size = Vector2(18, 12)
	vis.position = Vector2(-9, -14)
	vis.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vis)
	z_index = 1

func _physics_process(delta: float) -> void:
	_t += delta
	position.x += dir * LAJU * delta
	modulate.a = clampf(1.0 - _t / HIDUP, 0.0, 1.0)
	for a in get_overlapping_areas():
		var t: Node = a if a.has_method("hurt") else a.get_parent()
		if t != null and t.has_method("hurt"):
			t.hurt(damage, global_position)
			queue_free()
			return
	if _t >= HIDUP:
		queue_free()