extends StaticBody2D
## PKBarrier - dinding kristal per kolom; hanya kolom unik yang pecah (GDD 5.3, 4.3).
## Validasi dihitung dari data `rows` (unik & bukan NULL), bukan dari kunci jawaban.
## Dua cara membuka: pukul kristal kolom (lama), atau pasang kunci PK di Key Hole
## (baru, lebih interaktif - kunci diambil di depan gerbang lalu disambungkan).

@export var puzzle_id := "L2_P01"
@export var barrier_width := 3
@export var barrier_height := 5
@export var composite := false

var data: Dictionary = {}
var solved := false
var _solved := false
var _mistakes := 0
var _combo: Array = []
var _combo_deadline := 0
var _q_col := ""
var _q_best := 1e9
var _q_busy := false

@onready var shape_node: CollisionShape2D = $CollisionShape2D
@onready var crystals: Node2D = $Crystals
@onready var hint: Label = $Hint

func _ready() -> void:
	data = _load_puzzle()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(barrier_width * 16, barrier_height * 16)
	shape_node.shape = rect
	shape_node.position = Vector2(barrier_width * 8, -barrier_height * 8)
	_build_crystals()
	_build_legend()
	if GameState.solved_puzzles.has(puzzle_id):
		_solved = true
		shape_node.set_deferred("disabled", true)
		modulate = Color(1, 1, 1, 0.2)
		_disable_crystals()

func _load_puzzle() -> Dictionary:
	var f := FileAccess.open("res://data/puzzles/%s.json" % puzzle_id, FileAccess.READ)
	if f == null:
		push_warning("PKBarrier: puzzle %s tidak ada" % puzzle_id)
		return {}
	return JSON.parse_string(f.get_as_text())

## Legenda kolom: satu label multi-baris di atas gerbang. Dulu tiap kristal punya
## label sendiri, tetapi jarak antar kristal hanya 16 px sedangkan teksnya ~50 px,
## sehingga nama-nama kolom saling menimpa.
func _build_legend() -> void:
	var cols: Array = data.get("columns", [])
	if cols.is_empty():
		return
	var lines := PackedStringArray(["PRIMARY KEY?"])
	for c in cols:
		lines.append("· " + String(c))
	hint.text = "\n".join(lines)
	hint.add_theme_font_size_override("font_size", 7)
	hint.add_theme_color_override("font_color", Color(0.85, 0.95, 1))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.offset_left = -70.0
	hint.offset_right = barrier_width * 16.0 - 2.0
	hint.offset_bottom = -84.0
	hint.offset_top = -84.0 - 10.0 * (cols.size() + 1)

func _build_crystals() -> void:
	var cols: Array = data.get("columns", [])
	var span := barrier_width * 16.0
	for i in cols.size():
		var c := Area2D.new()
		c.name = "Crystal_" + String(cols[i])
		c.collision_layer = 4
		c.collision_mask = 8  # deteksi Hitbox player (layer 8) agar bisa dipukul
		c.add_to_group("pk_crystal")
		var s := Sprite2D.new()
		s.texture = load("res://assets/sprites/ui/crystal_column.png")
		s.scale = Vector2(0.9, 2.6)
		c.add_child(s)
		var cs := CollisionShape2D.new()
		var r := RectangleShape2D.new()
		r.size = Vector2(14, 72)
		cs.shape = r
		c.add_child(cs)
		c.position = Vector2(span / cols.size() * (i + 0.5), -barrier_height * 8)
		var col_name := String(cols[i])
		# hitbox player selebar ~46 px, jadi beberapa kristal kena sekaligus:
		# hanya kristal terdekat dari pusat hitbox yang dihitung
		c.area_entered.connect(func(a: Area2D) -> void: _queue_hit(col_name, c, a))
		crystals.add_child(c)

## Dipanggil Key Hole saat pemain menyambungkan kunci yang dibawanya.
func try_key(column: String) -> bool:
	if _solved:
		return false
	var rows: Array = data.get("rows", [])
	if _is_unique([column], rows):
		_solve(column)
		return true
	_mistakes += 1
	var ex: Dictionary = data.get("explanations", {})
	EventBus.message.emit("Kunci %s ditolak - " % column
		+ String(ex.get(column, "Duplicate key value.")))
	AudioManager.play_sfx("puzzle_wrong")
	_shake()
	return false

## Matikan Area2D kristal: walau temboknya sudah pecah, kristal yang masih
## monitoring tetap menyerap peluru (shot.gd queue_free di grup pk_crystal).
func _disable_crystals() -> void:
	for c in crystals.get_children():
		if c is Area2D:
			c.set_deferred("monitoring", false)
			c.set_deferred("monitorable", false)
			c.remove_from_group("pk_crystal")
	crystals.visible = false

## HINT (Puzzle Hint): sorot kolom/kombinasi kolom yang unik di legenda,
## tanpa menyelesaikan puzzle. Dipakai dari Key Hole saat pemain tak punya kunci.
func show_hint() -> String:
	var cols: Array = data.get("columns", [])
	var rows: Array = data.get("rows", [])
	var benar := ""
	for c in cols:
		if _is_unique([c], rows):
			benar = String(c)
			break
	if benar == "" and composite:
		for i in cols.size():
			for j in range(i + 1, cols.size()):
				if _is_unique([cols[i], cols[j]], rows):
					benar = "%s + %s" % [cols[i], cols[j]]
					break
			if benar != "":
				break
	if benar == "":
		EventBus.message.emit("Hint: tidak ada kolom tunggal yang unik di tabel ini.")
		return ""
	var lines := PackedStringArray(["PRIMARY KEY?"])
	for c in cols:
		var nama := String(c)
		var sorot := benar.contains(nama)
		lines.append(("→ " if sorot else "· ") + nama)
	hint.text = "\n".join(lines)
	hint.add_theme_color_override("font_color", Color(0.6, 1.0, 0.65))
	EventBus.message.emit("Hint: %s unik untuk setiap baris." % benar)
	return benar

func _shake() -> void:
	var t := create_tween()
	t.tween_property(self, "modulate", Color(1.5, 0.5, 0.5), 0.08)
	t.tween_property(self, "modulate", Color(1, 1, 1), 0.22)

func _queue_hit(column: String, crystal: Node2D, area: Area2D) -> void:
	# Kristal hanya menerima hitbox pukul (J). Peluru (K) berada di layer yang sama
	# dengan hitbox, jadi harus disaring: tembakan tidak boleh membuka dinding PK.
	if area.is_in_group("player_shot"):
		return
	# Area hitbox berada di origin player; offset pukulan ada di CollisionShape2D-nya
	var cs := area.get_node_or_null("CollisionShape2D") as Node2D
	var cx: float = cs.global_position.x if cs != null else area.global_position.x
	var d := absf(crystal.global_position.x - cx)
	if d < _q_best:
		_q_best = d
		_q_col = column
	if _q_busy:
		return
	_q_busy = true
	await get_tree().physics_frame
	_q_busy = false
	_q_best = 1e9
	if _q_col != "":
		hit_column(_q_col)
		_q_col = ""

func hit_column(column: String) -> void:
	if _solved:
		return
	var rows: Array = data.get("rows", [])
	if not composite:
		if _is_unique([column], rows):
			_solve(column)
		else:
			_deflect(column)
		return
	var now := Time.get_ticks_msec()
	if _combo.size() == 1 and now > _combo_deadline:
		_combo.clear()
	if _combo.has(column):
		EventBus.message.emit("Kolom itu sudah dipukul. Pukul kolom lain dalam 2 detik.")
		return
	_combo.append(column)
	AudioManager.play_sfx("skill")
	if _combo.size() == 1:
		_combo_deadline = now + 2000
		EventBus.message.emit("Kristal %s terpukul. Butuh 1 kolom lagi (2 detik)." % column)
		return
	if _is_unique(_combo, rows):
		_solve("%s+%s" % _combo)
	else:
		_deflect(_combo[0])
		_combo.clear()

func _is_unique(cols: Array, rows: Array) -> bool:
	if rows.is_empty():
		return false
	var seen := {}
	for r in rows:
		var key := ""
		for c in cols:
			var v = r.get(c)
			if v == null:
				return false
			key += str(v) + "|"
		if seen.has(key):
			return false
		seen[key] = true
	return true

func _deflect(column: String) -> void:
	_mistakes += 1
	var ex: Dictionary = data.get("explanations", {})
	EventBus.message.emit("Bukan primary key - " + String(ex.get(column, "Duplicate key value.")))
	AudioManager.play_sfx("puzzle_wrong")
	_shake()

func _solve(column: String) -> void:
	_solved = true
	solved = true
	var ex: Dictionary = data.get("explanations", {})
	EventBus.message.emit("Benar! " + String(ex.get(column, "Primary key valid.")))
	AudioManager.play_sfx("puzzle_correct")
	shape_node.set_deferred("disabled", true)
	var stars := 3 if _mistakes == 0 else (2 if _mistakes <= 2 else 1)
	GameState.solve_puzzle(puzzle_id, stars, 120 if composite else 80)
	GameState.refresh_rank()
	if composite:
		for w in get_tree().get_nodes_in_group("warden"):
			w.stun(6.0)
	_disable_crystals()
	var t := create_tween()
	t.tween_property(crystals, "modulate", Color(1, 1, 1, 0), 0.3)
	t.parallel().tween_property(self, "modulate:a", 0.15, 0.3)
