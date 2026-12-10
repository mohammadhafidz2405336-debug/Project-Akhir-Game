extends Node2D
## LevelBase - memuat data level ASCII (data/levels/<id>.json), mengecat TileMapLayer,
## membuat RoomBounds, dan meng-instance entitas nyata (GDD 5.3). Tiga scene level
## hanya menetapkan `level_id`; geometri hidup di data/ agar mudah diverifikasi.

const TILE := 16
const SOLID_ATLAS := {"#": Vector2i(0, 1), "=": Vector2i(5, 0), "G": Vector2i(5, 1)}

@export var level_id := "L1"

var data: Dictionary = {}
var room_bounds: Array = []
var current_room := ""
var player: Node2D = null
var _arena_gate: Node = null
var _camera_limited := false
var _arena_started := false
var _hints: Array = []   # [{node, x, y}]
var _journal: CanvasLayer = null

## Petunjuk hanya tampil saat pemain mendekat (~14 tile), supaya layar bersih.
const HINT_RANGE := 14 * 16.0

func _update_hints() -> void:
	if player_node == null:
		return
	for h in _hints:
		var n: Node2D = h["node"]
		var near := absf(player_node.global_position.x - n.global_position.x) < HINT_RANGE
		n.visible = near

func _physics_process(delta: float) -> void:
	if _arena_gate and not _arena_started and player_node and player_node.global_position.x > _arena_gate.global_position.x + TILE * 0.5:
		_arena_started = true
		_arena_gate.close_gate()
		_activate_guardians()
		AudioManager.play_music("boss")
	_update_hints()

@onready var solid: TileMapLayer = $Solid
@onready var decor: TileMapLayer = $Decor
@onready var rooms: Node2D = $Rooms
@onready var entities: Node2D = $Entities
@onready var player_node: Node = $Player
@onready var hud: CanvasLayer = $HUD
@onready var info: Label = $Info

func _ready() -> void:
	RoomManager.current_level = level_id
	RoomManager.level_scene = self
	data = _load_data()
	KeyCarrier.clear()   # kunci PK tidak boleh terbawa antar level
	_paint()
	_build_rooms()
	_spawn_entities()
	player = player_node
	# Journal (Tab/I): membaca ulang semua Ancient Record yang terkumpul
	_journal = preload("res://scripts/ui/journal_ui.gd").new()
	_journal.name = "Journal"
	add_child(_journal)
	var sp: Dictionary = data.get("spawn", {})
	player.global_position = _tile_to_world(int(sp.get("x", 3)), int(sp.get("y", 15)))
	RoomManager.set_checkpoint(level_id, player.global_position)
	if RoomManager.resume_from_save and String(GameState.last_sync.get("level", "")) == level_id:
		player.global_position = Vector2(float(GameState.last_sync.get("x", player.global_position.x)), float(GameState.last_sync.get("y", player.global_position.y)))
		RoomManager.resume_from_save = false
		RoomManager.set_checkpoint(level_id, player.global_position)
	SaveManager.save_game()
	AudioManager.play_music("level")
	await get_tree().process_frame
	if not room_bounds.is_empty():
		var first: Dictionary = room_bounds[0]
		_enter_room(first)
		_apply_room(String(first["id"]))
	_tile_background()
	_show_hint(String(data.get("nama", level_id)))

## Latar 480x270 px diulang sepanjang level; tanpa ini sisi kanan jadi hitam
## dan terlihat seperti "beda dunia" saat melewati batas room.
## Ponytail: pakai N salinan Sprite2D, bukan texture_repeat (tidak didukung
## di semua backend render 2D). Ganti ke repeat bila level jadi sangat lebar.
func _tile_background() -> void:
	var bg: Sprite2D = get_node_or_null("Background")
	if bg == null or bg.texture == null:
		return
	var w: int = int(data.get("width", 0))
	if w == 0:
		w = String(data.get("map", [""])[0]).length()
	var need := int(ceil((w * TILE) / float(bg.texture.get_width())))
	for i in range(1, need):
		var copy := Sprite2D.new()
		copy.texture = bg.texture
		copy.centered = false
		copy.z_index = -10
		copy.position = Vector2(bg.texture.get_width() * i, 0)
		bg.add_child(copy)

func _load_data() -> Dictionary:
	var path := "res://data/levels/%s.json" % level_id
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("LevelBase: %s tidak ditemukan" % path)
		return {}
	return JSON.parse_string(f.get_as_text())

## ---------- tilemap ----------
func _paint() -> void:
	var map: Array = data.get("map", [])
	for y in map.size():
		var row: String = map[y]
		for x in row.length():
			var ch := row[x]
			if ch == ".":
				if y % 3 == 0 and (x + y) % 7 == 0:
					decor.set_cell(Vector2i(x, y), 0, Vector2i(7, 1))
				continue
			if ch == "G":
				solid.set_cell(Vector2i(x, y), 0, Vector2i(5, 1))
				_make_ghost(Vector2i(x, y))
			elif ch == "=":
				solid.set_cell(Vector2i(x, y), 0, Vector2i(5, 0))
			else:
				solid.set_cell(Vector2i(x, y), 0, _solid_variant(map, x, y))
	_make_walls(map)

## Dinding tak terlihat di tepi kiri/kanan tilemap. Tanpa ini pemain bisa
## berjalan keluar peta lalu jatuh ke void (kehilangan 1 HP tanpa alasan).
func _make_walls(map: Array) -> void:
	if map.is_empty():
		return
	var w: int = String(map[0]).length()
	var h: int = map.size()
	for sx in [-0.5, float(w) + 0.5]:
		var wall := StaticBody2D.new()
		wall.collision_layer = 1
		wall.collision_mask = 0
		wall.position = Vector2(float(sx) * TILE, float(h) * TILE * 0.5)
		var cs := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = Vector2(TILE, float(h) * TILE)
		cs.shape = rect
		wall.add_child(cs)
		add_child(wall)

func _solid_variant(map: Array, x: int, y: int) -> Vector2i:
	var up := _solid_at(map, x, y - 1)
	var dn := _solid_at(map, x, y + 1)
	var lf := _solid_at(map, x - 1, y)
	var rt := _solid_at(map, x + 1, y)
	if not up and not lf:
		return Vector2i(0, 0)
	if not up and not rt:
		return Vector2i(2, 0)
	if not up:
		return Vector2i(1, 0)
	if not lf:
		return Vector2i(0, 1)
	if not rt:
		return Vector2i(2, 1)
	if not dn:
		return Vector2i(1, 2)
	return Vector2i(1, 1)

func _solid_at(map: Array, x: int, y: int) -> bool:
	if y < 0 or y >= map.size():
		return true
	var row: String = map[y]
	if x < 0 or x >= row.length():
		return true
	return row[x] == "#"

## Platform hantu: visual sudah ada di tilemap, collision baru aktif setelah dipindai.
func _make_ghost(cell: Vector2i) -> void:
	var body := StaticBody2D.new()
	body.set_script(load("res://scripts/world/ghost_platform.gd"))
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("ghost", true)
	var cs := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(TILE, TILE)
	cs.shape = rect
	body.add_child(cs)
	# 1 tile penuh, tapi one-way (diatur ghost_platform.gd)
	body.position = _tile_to_world(cell.x, cell.y) + Vector2(0, TILE * 0.5)
	body.add_to_group("scannable")
	body.add_to_group("ghost_platform")
	entities.add_child(body)

## ---------- room & kamera ----------
func _build_rooms() -> void:
	for r in data.get("rooms", []):
		var area := Area2D.new()
		area.name = String(r["id"])
		area.collision_layer = 0
		area.collision_mask = 2
		var cs := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		var x0: int = int(r["x0"])
		var x1: int = int(r["x1"])
		rect.size = Vector2((x1 - x0 + 1) * TILE, int(data.get("height", 20)) * TILE)
		cs.shape = rect
		area.add_child(cs)
		area.position = Vector2((x0 + x1 + 1) * TILE * 0.5, rect.size.y * 0.5)
		area.body_entered.connect(func(b):
			if b.is_in_group("player"):
				_enter_room(r))
		rooms.add_child(area)
		room_bounds.append({"id": String(r["id"]), "x0": x0, "x1": x1, "nama": String(r["nama"])})

func _enter_room(r: Dictionary) -> void:
	if current_room == String(r["id"]):
		return
	current_room = String(r["id"])
	RoomManager.enter_room(current_room)
	_apply_room(current_room)
	var hint := String(r.get("hint", ""))
	if hint != "":
		EventBus.message.emit(hint)

func _apply_room(id: String) -> void:
	# Kamera memakai limit seluruh level (bukan per room) supaya tidak ada
	# lompatan/"beda dunia" saat melewati batas room. Room hanya untuk hint.
	if not room_bounds.is_empty() and not _camera_limited:
		_camera_limited = true
		var w: int = int(data.get("width", 0))
		if w == 0:
			w = String(data.get("map", [""])[0]).length()
		_set_camera_limits(0, w - 1)

func _set_camera_limits(x0: int, x1: int) -> void:
	var cam: Camera2D = player_node.get_node_or_null("Camera2D")
	if cam == null:
		return
	cam.limit_left = x0 * TILE
	cam.limit_right = (x1 + 1) * TILE
	cam.limit_top = 0
	cam.limit_bottom = int(data.get("height", 20)) * TILE
	cam.reset_smoothing()

## ---------- entitas ----------
func _spawn_entities() -> void:
	for e in data.get("entities", []):
		var node := _build_entity(e)
		if node == null:
			continue
		entities.add_child(node)
		node.global_position = _tile_to_world(int(e["x"]), int(e["y"])) \
			+ Vector2(0, int(e.get("dy", 0)) * TILE)
		if String(e["type"]) == "secret_wall":
			node.tiles = solid
			# dinding berdiri di baris y-h..y-1; baris y adalah lantai (dulu ikut terhapus)
			for yy in range(int(e["y"]) - int(e.get("h", 3)), int(e["y"])):
				for xx in range(int(e["x"]), int(e["x"]) + int(e.get("w", 2))):
					node.cells.append(Vector2i(xx, yy))
		if String(e["type"]) == "gate" and bool(e.get("closes", false)):
			_arena_gate = node
	for h in data.get("hints", []):
		var hint_node := _make_hint(h)
		hint_node.visible = false
		entities.add_child(hint_node)
		_hints.append({"node": hint_node})
	# arena punya dua batas: gate di kiri, pintu keluar (atau ujung peta) di kanan
	var arena_kanan := float(int(data.get("width", 0)) * TILE) - 32.0
	for e in data.get("entities", []):
		if String(e["type"]) == "exit_marker":
			arena_kanan = float(int(e["x"]) * TILE) + 8.0
	if _arena_gate == null:
		_activate_guardians()   # level tanpa gerbang arena: bos aktif langsung
	_atur_label_platform()
	for g in get_tree().get_nodes_in_group("guardian"):
		g.died.connect(_on_guardian_died)
		g.arena_right = arena_kanan
		if _arena_gate != null:
			g.arena_left = _arena_gate.global_position.x

func _activate_guardians() -> void:
	# guardian memakai skrip enemy_base; Null Sovereign (L3) skrip sendiri di grup "boss"
	var sudah := {}
	for grup in ["guardian", "boss"]:
		for g in get_tree().get_nodes_in_group(grup):
			if sudah.has(g):
				continue
			sudah[g] = true
			if g.has_method("activate"):
				g.activate()

## Lubang kunci ditanam di tengah gerbang, sedikit di atas dasar, supaya pemain
## bisa berinteraksi tanpa harus memukul kristal.
func _add_key_hole(barrier: Node, puzzle_id: String) -> void:
	if GameState.solved_puzzles.has(puzzle_id) or barrier.composite:
		return   # gerbang composite tetap dibuka dengan memukul dua kristal
	var hole := preload("res://scenes/puzzle/pk_key_hole.tscn").instantiate()
	hole.puzzle_id = puzzle_id
	hole.barrier = barrier
	# ditaruh di lantai tepat di tengah gerbang: pemain cukup berdiri di depannya.
	# Area2D-nya dilebarkan selebar tembok (plus 12 px tiap sisi) dan setinggi tembok,
	# sebab badan tembok menghalangi pemain sekitar 8-20 px dari titik tengah: dengan
	# bentuk 24x30 yang lama, pemain tidak pernah menyentuh lubang kunci sehingga E
	# tidak mengarah ke apa pun (bug "kunci benar tapi tidak bisa dipakai").
	hole.position = Vector2(barrier.barrier_width * 8.0, 0.0)
	var cs: CollisionShape2D = hole.get_node("CollisionShape2D")
	var rect := RectangleShape2D.new()
	rect.size = Vector2(barrier.barrier_width * 16.0 + 24.0, 80.0)
	cs.shape = rect
	cs.position = Vector2(0, -40)
	var lb: Label = hole.get_node("Label")
	# prompt E ditaruh tepat di atas puncak tembok (di bawah legenda kolom)
	lb.offset_left = -74.0
	lb.offset_right = 74.0
	lb.offset_top = -80.0
	lb.offset_bottom = -68.0
	barrier.add_child(hole)

func _build_entity(e: Dictionary) -> Node:
	match String(e["type"]):
		"pickup":
			var p := preload("res://scenes/items/pickup.tscn").instantiate()
			p.kind = String(e.get("kind", "fragment"))
			# fragment tanpa cid bisa difarm dengan mengulang level: beri id deterministik
			var cid := String(e.get("cid", ""))
			if cid == "":
				cid = "%s_%s_%d_%d" % [level_id, p.kind, int(e.get("x", 0)), int(e.get("y", 0))]
			p.collectible_id = cid
			p.amount = int(e.get("amount", 1))
			return p
		"enemy":
			var en := _enemy_scene(String(e.get("kind", "glitch_blob"))).instantiate()
			en.set_meta("grant_id", "%s_e_%s_%d_%d" % [level_id, String(e.get("kind", "glitch_blob")), int(e.get("x", 0)), int(e.get("y", 0))])
			if e.has("guardian"):
				en.is_guardian = true
			if e.has("split"):
				en.split_on_death = bool(e["split"])
			if e.has("key"):
				en.drop_key = String(e["key"])
			return en
		"boss":
			var boss_kind := String(e.get("kind", ""))
			if boss_kind == "" or boss_kind == "null_sovereign":
				var b := preload("res://scenes/enemies/null_sovereign.tscn").instantiate()
				b.set_meta("grant_id", "%s_b_null_sovereign" % level_id)
				b.defeated.connect(_on_boss_defeated)
				return b
			# bos tambahan: satu scene generik, varian dipilih lewat data level
			var bb := preload("res://scenes/enemies/boss_pack.tscn").instantiate()
			bb.kind = boss_kind
			bb.set_meta("grant_id", "%s_b_%s" % [level_id, boss_kind])
			if e.has("key"):
				bb.drop_key = String(e["key"])   # kunci pengganti bos lama
			return bb
		"pedestal":
			var pd := preload("res://scenes/puzzle/skill_pedestal.tscn").instantiate()
			pd.skill = String(e.get("skill", "scan"))
			return pd
		"npc":
			# NPC pengajar: cerita + materi saja (tanpa soal). Kuis ada di exam_shrine.
			var npc := preload("res://scenes/world/npc.tscn").instantiate()
			npc.dialog_id = String(e.get("dialog", "L1_D01"))
			if e.has("sprite"):
				npc.sprite_path = String(e["sprite"])
			var dd: Dictionary = JSON.parse_string(
				FileAccess.get_file_as_string("res://data/dialog/%s.json" % npc.dialog_id))
			npc.sprite_path = String(dd.get("potret", "res://assets/sprites/npc/archivist.png"))
			return npc
		"exam_shrine":
			# Ujian akhir level: satu titik kuis yang membuka gerbang bos.
			var ex := preload("res://scenes/world/exam_shrine.tscn").instantiate()
			ex.exam_id = String(e.get("exam", "L1_EXAM"))
			return ex
		"terminal", "fk_fix_terminal":
			var t := preload("res://scenes/puzzle/puzzle_terminal.tscn").instantiate()
			t.puzzle_id = String(e.get("puzzle", "L1_P01"))
			return t
		"pk_barrier":
			var pb := preload("res://scenes/puzzle/pk_barrier.tscn").instantiate()
			pb.puzzle_id = String(e.get("puzzle", "L2_P01"))
			pb.barrier_width = int(e.get("w", 3))
			pb.barrier_height = int(e.get("h", 5))
			pb.composite = bool(e.get("composite", false))
			_add_key_hole(pb, String(e.get("puzzle", "L2_P01")))
			return pb
		"pk_key":
			var pk := preload("res://scenes/puzzle/pk_key.tscn").instantiate()
			pk.puzzle_id = String(e.get("puzzle", "L2_P01"))
			pk.column = String(e.get("column", "NIM"))
			return pk
		"pk_anchor", "fk_anchor":
			var a := preload("res://scenes/puzzle/anchor.tscn").instantiate()
			a.anchor_type = "pk" if String(e["type"]) == "pk_anchor" else "fk"
			a.anchor_value = String(e.get("value", "1"))
			a.anchor_label = String(e.get("label", "id_dosen"))
			if e.has("accepts"):
				a.accepts_values = e["accepts"]
			return a
		"sync_point":
			return preload("res://scenes/puzzle/sync_point.tscn").instantiate()
		"secret_wall":
			var sw := preload("res://scenes/puzzle/secret_wall.tscn").instantiate()
			sw.wall_width = int(e.get("w", 2))
			sw.wall_height = int(e.get("h", 3))
			return sw
		"gate":
			var gt := preload("res://scenes/puzzle/gate.tscn").instantiate()
			gt.puzzle_id = String(e.get("puzzle", ""))
			gt.closes = bool(e.get("closes", false))
			return gt
		"exit_marker":
			var ex := preload("res://scenes/puzzle/exit_marker.tscn").instantiate()
			ex.target_room = String(e.get("target", "level_select"))
			return ex
		"spike":
			return preload("res://scenes/world/spike.tscn").instantiate()
		"record_platform":
			var rp := preload("res://scripts/world/record_platform.gd").new()
			rp.width_tiles = int(e.get("w", 3))
			rp.mode = String(e.get("mode", "vision"))
			rp.attrs = e.get("attrs", {})
			rp.valid = bool(e.get("valid", true))
			rp.hidden_cols = e.get("hidden", [])
			return rp
		"query_gate":
			var qg := preload("res://scenes/puzzle/query_gate.tscn").instantiate()
			qg.filter = e.get("filter", {})
			qg.query_text = String(e.get("text", "WHERE ..."))
			return qg
		"puzzle_zone":
			var pz := preload("res://scripts/puzzle/puzzle_zone.gd").new()
			pz.puzzle_id = String(e.get("puzzle", "L4_JOIN"))
			pz.stars = int(e.get("stars", 3))
			pz.xp = int(e.get("xp", 120))
			var cs := CollisionShape2D.new()
			var rect := RectangleShape2D.new()
			rect.size = Vector2(int(e.get("w", 2)) * TILE, int(e.get("h", 4)) * TILE)
			cs.shape = rect
			pz.add_child(cs)
			return pz
	return null

func _enemy_scene(kind: String) -> PackedScene:
	match kind:
		"duplicate_slime": return preload("res://scenes/enemies/duplicate_slime.tscn")
		"orphan_glitch": return preload("res://scenes/enemies/orphan_glitch.tscn")
		"duplicate_golem": return preload("res://scenes/enemies/duplicate_golem.tscn")
		"composite_warden": return preload("res://scenes/enemies/composite_warden.tscn")
	return preload("res://scenes/enemies/glitch_blob.tscn")

func _on_guardian_died(_kind: String, _pos: Vector2) -> void:
	GameState.mark_boss_down(level_id)
	AudioManager.play_music("level")
	EventBus.message.emit("Bos tumbang. Gerbang arena terbuka - menuju pintu keluar.")
	if _arena_gate and _arena_started:
		_arena_gate.open_gate()

func _on_boss_defeated(_id: String) -> void:
	GameState.mark_boss_down(level_id)
	AudioManager.play_music("level")
	EventBus.message.emit("Bos tumbang. Gerbang arena terbuka - menuju pintu keluar.")
	if _arena_gate and _arena_started:
		_arena_gate.open_gate()

## Label platform data yang bersebelahan (L5: tiga baris di satu teras) dinaikkan
## selang-seling supaya tidak saling menimpa.
func _atur_label_platform() -> void:
	var baris := {}
	for n in get_tree().get_nodes_in_group("record_platform"):
		var k := int(n.global_position.y)
		baris[k] = baris.get(k, []) + [n]
	for k in baris:
		var list: Array = baris[k]
		list.sort_custom(func(a, b) -> bool: return a.global_position.x < b.global_position.x)
		var naik := false
		var prev := -1e9
		for n in list:
			if n.global_position.x - prev < 56.0:
				naik = not naik
				if naik:
					n.naikkan_label()
			else:
				naik = false
			prev = n.global_position.x


func _tile_to_world(x: int, y: int) -> Vector2:
	return Vector2(x * TILE + TILE * 0.5, y * TILE)


## Petunjuk: kartu kecil melayang di atas objeknya, tidak menutupi layar.
## Dulu lebar `w: 64` tile (±1024 px) membuat teks membentang penuh di tengah pandangan.
func _make_hint(h: Dictionary) -> Node2D:
	# ponytail: baris dibungkus manual, bukan autowrap. Autowrap pada Label dalam
	# PanelContainer di luar tree tidak pernah membungkus (terukur: 41 char = 256 px,
	# lines=1), jadi kartu melar. Manual wrap = ukuran pasti, tanpa tebak-tebakan layout.
	var holder := Node2D.new()
	holder.position = _tile_to_world(int(h["x"]), int(h["y"]))

	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.07, 0.10, 0.78)
	sb.border_color = Color(0.25, 0.55, 0.55, 0.9)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(2)
	sb.set_content_margin_all(3)
	panel.add_theme_stylebox_override("panel", sb)
	holder.add_child(panel)

	var l := Label.new()
	l.text = _wrap_hint(String(h["text"]), int(h.get("w", 30)))
	l.add_theme_font_size_override("font_size", 7)
	l.add_theme_color_override("font_color", Color(0.62, 0.97, 0.92))
	panel.add_child(l)
	return holder


func _wrap_hint(text: String, chars: int) -> String:
	var lines := PackedStringArray()
	var cur := ""
	for word in text.split(" ", false):
		if cur == "":
			cur = word
		elif (cur + " " + word).length() <= chars:
			cur += " " + word
		else:
			lines.append(cur)
			cur = word
	if cur != "":
		lines.append(cur)
	return "\n".join(lines)

func _show_hint(text: String) -> void:
	info.text = " %s " % text
	var t := create_tween()
	t.tween_property(info, "modulate:a", 0.0, 1.0).set_delay(3.0)

func _unhandled_input(event: InputEvent) -> void:
	# "pause" ditangani PauseMenu sendiri (node ini berhenti saat tree paused).
	if event.is_action_pressed("journal"):
		if _journal != null and not get_tree().paused:
			_journal.open()
		get_viewport().set_input_as_handled()
