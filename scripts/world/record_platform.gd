extends StaticBody2D
## RecordPlatform - platform data untuk L4/L5 (ekstensi 5 level).
## mode "vision": hanya solid saat Schema Vision (2) aktif; label menunjukkan
## nilai FK. Platform dengan `valid=false` adalah record yatim: solid juga,
## tetapi runtuh saat diinjak (referential integrity).
## mode "query": hanya solid setelah Query Pulse (4) mencocokkan `attrs` dengan
## filter query (SELECT ... WHERE). Kolom di `hidden_cols` disamarkan sampai
## Schema Vision aktif.

const TILE := 16
const THICK := 8

@export var width_tiles := 3
@export var mode := "vision"
@export var attrs: Dictionary = {}
@export var valid := true
@export var hidden_cols: Array = []

var _shape: CollisionShape2D
var _visual: Polygon2D
var _label: Label
var _revealed := false
var _gen := 0

func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	add_to_group("record_platform")
	add_to_group("schema_reveal")
	add_to_group("schema_platform" if mode == "vision" else "query_row")
	_build()
	if mode == "vision":
		_apply_vision(false)
		if not valid:
			_add_collapse_trigger()
	else:
		_shape.disabled = true
		_refresh_label()

func _build() -> void:
	var w := width_tiles * TILE
	_visual = Polygon2D.new()
	_visual.polygon = PackedVector2Array([Vector2(-w * 0.5, 0), Vector2(w * 0.5, 0),
		Vector2(w * 0.5, THICK), Vector2(-w * 0.5, THICK)])
	_visual.color = Color(0.34, 0.86, 0.55, 0.9) if valid else Color(0.9, 0.35, 0.35, 0.9)
	add_child(_visual)
	var line := Line2D.new()
	line.points = PackedVector2Array([Vector2(-w * 0.5, 0), Vector2(w * 0.5, 0)])
	line.width = 2.0
	line.default_color = Color(0.75, 1.0, 0.85)
	add_child(line)
	_shape = CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(w, THICK)
	_shape.shape = rect
	_shape.position = Vector2(0, THICK * 0.5)
	_shape.one_way_collision = true
	add_child(_shape)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 6 if width_tiles <= 2 else 8)
	# AUTOWRAP dulu memecah "kota=Bandung" per huruf karena platform cuma 48 px
	# lebar -> teks menjulur ke bawah menutupi level. Lebar kini mengikuti teks.
	_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)
	_fit_label()

## Dipanggil lewat call_group("schema_reveal", "set_schema_visible", on).
func set_schema_visible(on: bool) -> void:
	_revealed = on
	if mode == "vision":
		_apply_vision(on)
	else:
		_refresh_label()

func _apply_vision(on: bool) -> void:
	# Platform "valid" SELALU bisa dipijak; Schema Vision hanya menerangkan label
	# dan menaikkan kontras. Dulu kolisi ikut mati saat skill 2 tidak aktif,
	# sehingga parkour L4/L5 menuntut lompatan ke platform tak terlihat.
	# Platform FK yatim (valid=false) JUGA selalu solid, tetapi runtuh saat
	# diinjak dan warnanya merah mencurigakan sejak awal. Schema Vision hanya
	# menerangkan alasan, bukan mengubah kolisi.
	_shape.set_deferred("disabled", false)
	_label.visible = on
	_visual.modulate.a = 1.0 if on else (0.95 if not valid else 0.6)
	if not valid:
		_visual.color = Color(0.9, 0.35, 0.35, 0.9)
	else:
		_visual.color = Color(0.34, 0.86, 0.55, 0.9)
	if mode == "vision":
		_label.text = _vision_text()
		_fit_label()

func _vision_text() -> String:
	if attrs.is_empty():
		return "FK ?"
	var parts: Array[String] = []
	for k in attrs:
		parts.append("%s=%s" % [String(k), str(attrs[k])])
	var out := " ".join(parts)
	if not valid:
		out += "\nTIDAK ADA INDUK"
	return out

func _refresh_label() -> void:
	var parts: Array[String] = []
	for k in attrs:
		var key := String(k)
		var v := "???" if key in hidden_cols and not _revealed else str(attrs[key])
		# mode query: nilai saja. "kota=Surabaya" + label tetangga saling menimpa.
		parts.append(v if mode == "query" else "%s=%s" % [key, v])
	_label.text = " · ".join(parts)
	_fit_label()

## Lebar label mengikuti teks (min 40 px) supaya tidak membungkus & tidak menimpa.
func _fit_label() -> void:
	var f := _label.get_theme_font("font")
	var fs := _label.get_theme_font_size("font_size")
	var lw := 40.0
	for line in String(_label.text).split("\n"):
		lw = maxf(lw, f.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 4.0)
	_label.size = Vector2(lw, 14)
	_label.position = Vector2(-lw * 0.5, -30)


## Naikkan label satu baris; dipakai level_base untuk label yang bersebelahan.
func naikkan_label() -> void:
	_label.position.y -= 20.0

func _add_collapse_trigger() -> void:
	var area := Area2D.new()
	area.collision_layer = 0
	area.collision_mask = 2
	var cs := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(width_tiles * TILE, 20)
	cs.shape = rect
	cs.position = Vector2(0, -8)
	area.add_child(cs)
	area.body_entered.connect(func(b: Node) -> void:
		if b.is_in_group("player"):
			collapse(b))
	add_child(area)

## Platform FK yatim: player jatuh, damage 1, pesan constraint.
func collapse(player: Node) -> void:
	if not valid and not _shape.disabled:
		_shape.set_deferred("disabled", true)
		_visual.color = Color(1.0, 0.2, 0.3, 0.5)
		EventBus.message.emit("Foreign key constraint fails: parent row not found (FK %s)." % str(attrs.values()))
		AudioManager.play_sfx("puzzle_wrong")
		if player != null and player.has_method("hurt"):
			player.hurt(1, global_position)

func matches(filter: Dictionary) -> bool:
	for k in filter:
		if str(attrs.get(k, "")) != str(filter[k]):
			return false
	return true

## Query Pulse memanggil ini hanya untuk row yang lolos filter.
func activate(seconds: float = 10.0) -> void:
	_gen += 1
	var gen := _gen
	_shape.set_deferred("disabled", false)
	_visual.color = Color(0.35, 0.8, 1.0, 1.0)
	_label.modulate = Color(0.8, 1.0, 1.0)
	await get_tree().create_timer(seconds).timeout
	if gen != _gen or not is_inside_tree():
		return
	_shape.set_deferred("disabled", true)
	_visual.color = Color(0.4, 0.55, 0.9, 0.55)
	_label.modulate = Color(1, 1, 1)

func is_active() -> bool:
	return not _shape.disabled
