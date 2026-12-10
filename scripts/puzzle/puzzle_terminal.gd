extends Area2D

## PuzzleTerminal - terminal puzzle berbasis UI (GDD 5.3).

@export var puzzle_id := "L1_P01"

var data: Dictionary = {}
var _open_ui: CanvasLayer = null
var _feedback_node: Label = null
var _card_total := 0
var _placed_count := 0
var _wrong_count := 0

## State untuk column_match
var _slots := {}
var _filled := {}
var _cap := {}   # kapasitas slot per kolom (jumlah kartu domain itu)
var _card_used := {}
var _card_buttons: Array = []   # kartu nilai di UI (untuk disorot tombol HINT)

## Konversi nilai JSON ke teks: 7.0 -> "7", null -> "NULL".
func _txt(v) -> String:
	if v == null:
		return "NULL"
	if v is float and is_equal_approx(v, roundf(v)):
		return str(int(v))
	return str(v)

func _ready() -> void:
	var sprite: Sprite2D = $Sprite2D
	sprite.texture = load("res://assets/sprites/ui/terminal.png")
	var label: Label = $Label
	label.text = "Tekan E"
	body_entered.connect(func(b: Node):
		if b.is_in_group("player"):
			b.interacting = self
			label.visible = true
	)
	body_exited.connect(func(b: Node):
		if b.is_in_group("player"):
			b.interacting = null
			label.visible = false
	)
	var f := FileAccess.open("res://data/puzzles/%s.json" % puzzle_id, FileAccess.READ)
	if f != null:
		data = JSON.parse_string(f.get_as_text())
	if GameState.solved_puzzles.has(puzzle_id):
		label.text = "SELESAI"

func interact(player: Node) -> void:
	if _open_ui != null:
		return
	$Label.visible = false
	_open(player)

func _input(event: InputEvent) -> void:
	if _open_ui == null:
		return
	if event.is_action_pressed("interact") or event.is_action_pressed("ui_cancel"):
		_close()
		get_viewport().set_input_as_handled()

func _open(player: Node) -> void:
	get_tree().paused = true
	process_mode = Node.PROCESS_MODE_ALWAYS
	# UI dibangun ulang tiap kali dibuka, jadi state jawaban harus ikut kosong.
	# Tanpa ini, menutup terminal di tengah jalan lalu membukanya lagi membuat
	# semua kolom dianggap "sudah terisi" -> puzzle mustahil diselesaikan.
	_slots.clear()
	_filled.clear()
	_card_used.clear()
	_card_buttons.clear()
	_placed_count = 0
	_wrong_count = 0
	var layer := CanvasLayer.new()
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)
	_open_ui = layer

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(root)

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.04, 0.06, 0.82)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)

	# ponytail: panel di-anchor penuh dengan margin → tidak pernah keluar viewport 960x540.
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 40
	panel.offset_top = 14
	panel.offset_right = -40
	panel.offset_bottom = -14
	var sbp := StyleBoxFlat.new()
	sbp.bg_color = Color(0.08, 0.10, 0.12)
	sbp.set_border_width_all(2)
	sbp.border_color = Color(0.24, 0.42, 0.46)
	sbp.set_corner_radius_all(8)
	sbp.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", sbp)
	root.add_child(panel)

	# ScrollContainer: bila isi melebihi tinggi panel, muncul scrollbar alih-alih terpotong.
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	panel.add_child(scroll)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 6)
	scroll.add_child(vbox)

	# ---- title ----
	var title := Label.new()
	title.text = "%s — %s" % [_txt(data.get("table", "")), puzzle_id]
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(0.55, 0.95, 0.92))
	vbox.add_child(title)
	vbox.add_child(HSeparator.new())

	# ---- instruksi ----
	var instr := Label.new()
	instr.text = _txt(data.get("instruksi", "Seret setiap nilai ke kolom yang domainnya sesuai."))
	instr.add_theme_font_size_override("font_size", 14)
	instr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	instr.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92))
	vbox.add_child(instr)

	# ---- data card ----
	var data_card := PanelContainer.new()
	var sbc := StyleBoxFlat.new()
	sbc.bg_color = Color(0.07, 0.09, 0.11)
	sbc.set_border_width_all(2)
	sbc.border_color = Color(0.2, 0.25, 0.3)
	sbc.corner_radius_top_left = 6
	sbc.corner_radius_top_right = 6
	sbc.corner_radius_bottom_left = 6
	sbc.corner_radius_bottom_right = 6
	data_card.add_theme_stylebox_override("panel", sbc)
	vbox.add_child(data_card)

	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 4)
	data_card.add_child(dv)

	# header baris
	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 2)
	dv.add_child(header_row)
	for c in data.get("columns", []):
		var hlbl := Label.new()
		hlbl.text = "[%s]" % c
		hlbl.add_theme_font_size_override("font_size", 12)
		hlbl.add_theme_color_override("font_color", Color(0.7, 0.8, 0.85))
		hlbl.custom_minimum_size = Vector2(150, 24)
		hlbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		header_row.add_child(hlbl)

	# baris data: urutan asli data (dulu dibalik sehingga tampak terbalik)
	var rows: Array = data.get("rows", [])
	for i in range(rows.size()):
		var r: Dictionary = rows[i]
		var row_hbox := HBoxContainer.new()
		row_hbox.add_theme_constant_override("separation", 2)
		dv.add_child(row_hbox)
		for c in data.get("columns", []):
			var vlbl := Label.new()
			vlbl.text = _txt(r.get(c, ""))
			vlbl.add_theme_font_size_override("font_size", 11)
			vlbl.add_theme_color_override("font_color", Color(0.9, 0.92, 0.95))
			vlbl.custom_minimum_size = Vector2(150, 22)
			vlbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row_hbox.add_child(vlbl)

	# ---- area jawaban ----
	var ans_label := Label.new()
	ans_label.text = "Jawaban:"
	ans_label.add_theme_font_size_override("font_size", 12)
	ans_label.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92))
	vbox.add_child(ans_label)

	var ans_hbox := HBoxContainer.new()
	ans_hbox.add_theme_constant_override("separation", 12)
	vbox.add_child(ans_hbox)

	var cols: Array = data.get("columns", [])
	var cards: Array = data.get("cards", [])
	var types := _txt(data.get("type", ""))
	var puzzle_type := types

	_feedback_node = Label.new()
	_feedback_node.text = "Pilih jawaban."
	_feedback_node.add_theme_font_size_override("font_size", 10)
	_feedback_node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_feedback_node.add_theme_color_override("font_color", Color(1, 1, 1))
	vbox.add_child(_feedback_node)

	# ---- tombol HINT: memakai 1 Puzzle Hint dari Market, menyorot jawaban ----
	var hint_btn := Button.new()
	hint_btn.text = "HINT (%d)" % GameState.hints_left
	hint_btn.add_theme_font_size_override("font_size", 10)
	hint_btn.disabled = GameState.hints_left <= 0
	vbox.add_child(hint_btn)

	if puzzle_type == "column_match":
		_card_total = cards.size()
		_placed_count = 0
		_wrong_count = 0
		var cols_: Array = cols
		var cards_: Array = cards
		var feedback_node: Label = _feedback_node
		hint_btn.pressed.connect(func() -> void:
			if not GameState.use_hint():
				return
			hint_btn.text = "HINT (%d)" % GameState.hints_left
			hint_btn.disabled = GameState.hints_left <= 0
			var target := ""
			for c in cols_:
				var ck := _txt(c)
				if int(_filled.get(ck, 0)) < int(_cap.get(ck, 1)):
					target = ck
					break
			if target == "":
				return
			var val := ""
			for cd in cards_:
				if _txt(cd.get("column", "")) == target:
					val = _txt(cd.get("value", ""))
			for b in _card_buttons:
				if is_instance_valid(b) and String(b.get_meta("column", "")) == target:
					b.modulate = Color(0.6, 1.0, 0.65)
			feedback_node.text = "HINT: kolom %s domainnya '%s' (kartu hijau)." % [target, val]
		)

		# Kapasitas tiap kolom = jumlah kartu yang domainnya kolom itu (L1_P01: 2 per kolom).
		for cd in cards_:
			var ck := _txt(cd.get("column", ""))
			_cap[ck] = int(_cap.get(ck, 0)) + 1
		for c in cols_:
			var cname := _txt(c)
			var kapasitas := int(_cap.get(cname, 1))
			var col_vbox := VBoxContainer.new()
			col_vbox.add_theme_constant_override("separation", 4)
			ans_hbox.add_child(col_vbox)
			var col_label := Label.new()
			col_label.text = "[%s]" % c
			col_label.add_theme_font_size_override("font_size", 12)
			col_label.add_theme_color_override("font_color", Color(0.7, 0.8, 0.85))
			col_label.custom_minimum_size = Vector2(150, 22)
			col_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			col_vbox.add_child(col_label)
			var slots_kolom: Array = []
			for _i in range(kapasitas):
				var slot := DropSlot.new()
				slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				slot.column = cname
				slots_kolom.append(slot)
				col_vbox.add_child(slot)
				slot.pressed.connect(func():
					feedback_node.text = "Seret kartu nilai ke slot ini."
				)
				slot.value_dropped.connect(func(payload: Dictionary) -> void:
					var val := _txt(payload.get("value", ""))
					if _txt(payload.get("column", "")) != cname:
						feedback_node.text = "Salah: '%s' bukan domain kolom %s." % [val, cname]
						_wrong_count += 1
						return
					if int(_filled.get(cname, 0)) >= kapasitas:
						feedback_node.text = "Kolom %s sudah penuh (%d nilai)." % [cname, kapasitas]
						return
					slot.mark_filled(val, true)
					_filled[cname] = int(_filled.get(cname, 0)) + 1
					_placed_count += 1
					# kartu yang sudah dipakai hilang dari daftar pilihan
					for b in _card_buttons:
						if is_instance_valid(b) and not b.disabled \
								and String(b.text) == val and String(b.get_meta("column", "")) == cname:
							b.disabled = true
							b.modulate = Color(1, 1, 1, 0.3)
							break
					feedback_node.text = "Benar: %s masuk domain kolom %s." % [val, cname]
					if _placed_count >= _card_total:
						_finish(column_type_ok())
				)
			_slots[cname] = slots_kolom

		var val_label := Label.new()
		val_label.text = "Nilai tersedia:"
		val_label.add_theme_font_size_override("font_size", 12)
		val_label.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92))
		vbox.add_child(val_label)

		var val_hbox := HBoxContainer.new()
		val_hbox.add_theme_constant_override("separation", 6)
		vbox.add_child(val_hbox)

		for cd in cards_:
			var val := _txt(cd.get("value", ""))
			var col := _txt(cd.get("column", ""))
			var card := DragValueCard.new()
			card.text = val
			card.payload = {"type": "value", "value": val, "column": col}
			card.set_meta("column", col)
			_card_buttons.append(card)
			card.add_theme_color_override("font_color", Color(0.9, 0.93, 0.96))
			card.add_theme_font_size_override("font_size", 11)
			card.custom_minimum_size = Vector2(96, 30)
			card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			card.pressed.connect(func():
				feedback_node.text = "Dipilih: %s (pilih slot kolom yang benar)." % val
			)
			val_hbox.add_child(card)

	elif puzzle_type == "fk_fix":
		var feedback_node: Label = _feedback_node
		var col_vbox := VBoxContainer.new()
		col_vbox.add_theme_constant_override("separation", 4)
		ans_hbox.add_child(col_vbox)
		var col_label := Label.new()
		col_label.text = "Kolom FK"
		col_label.add_theme_font_size_override("font_size", 12)
		col_label.add_theme_color_override("font_color", Color(0.7, 0.8, 0.85))
		col_vbox.add_child(col_label)
		var slot := DropSlot.new()
		# kolom FK = kolom yang juga ada di tabel induk (bukan kolom nama)
		var fk_col := _txt(data.get("columns", [])[0] if data.get("columns", []).size() > 0 else "id_dosen")
		var parent_rows: Array = data.get("parent_rows", [])
		if parent_rows.size() > 0:
			var pkeys: Array = (parent_rows[0] as Dictionary).keys()
			for c in data.get("columns", []):
				if pkeys.has(_txt(c)) and _txt(c) != "nama":
					fk_col = _txt(c)
					break
		slot.column = fk_col
		var target := _txt(data.get("table", "")) + "." + slot.column
		slot.value_dropped.connect(func(payload: Dictionary):
			var val := _txt(payload.get("value", ""))
			if not _fk_valid(val):
				feedback_node.text = "FK tidak valid: '%s'." % val
				return
			slot.mark_filled(val, true)
			feedback_node.text = "FK diperbaiki: %s = %s" % [target, val]
			# hanya FK Anchor milik terminal ini (terdekat); jangan ubah FK lain di level
			var owner_fk: Node = null
			var best := 200.0
			for a in get_tree().get_nodes_in_group("fk_anchor"):
				var d: float = global_position.distance_to(a.global_position)
				if d < best:
					best = d
					owner_fk = a
			if owner_fk != null and owner_fk.has_method("set_fk_value"):
				owner_fk.set_fk_value(val)
			for e in get_tree().get_nodes_in_group("orphan_glitch"):
				if is_instance_valid(e):
					e.queue_free()
			var stars := 3 if val != "NULL" else 2
			GameState.solve_puzzle(_txt(data["id"]), stars, 80)
			GameState.refresh_rank()
			get_tree().create_timer(1.4, true).timeout.connect(_close)
			AudioManager.play_sfx("puzzle_correct")
		)
		hint_btn.pressed.connect(func() -> void:
			if not GameState.use_hint():
				return
			hint_btn.text = "HINT (%d)" % GameState.hints_left
			hint_btn.disabled = GameState.hints_left <= 0
			var val := ""
			# dibaca saat tombol ditekan: `opts` dideklarasikan setelah lambda dibuat
			var opts2: Array = data.get("valid_values", []).duplicate()
			if data.get("allow_null", false):
				opts2.append("NULL")
			for ov in opts2:
				if _fk_valid(_txt(ov)):
					val = _txt(ov)
					break
			feedback_node.text = "HINT: nilai FK yang valid untuk %s adalah '%s'." % [target, val]
		)
		col_vbox.add_child(slot)
		_slots[fk_col] = slot   # samakan dengan branch column_match agar UI bisa diuji otomatis
		var vl := Label.new()
		vl.text = "Nilai tersedia:"
		vl.add_theme_font_size_override("font_size", 12)
		vl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92))
		vbox.add_child(vl)
		var vh := HBoxContainer.new()
		vh.add_theme_constant_override("separation", 6)
		vbox.add_child(vh)
		# .duplicate(): dulu append("NULL") mengubah array JSON asli sehingga
		# kartu NULL bertambah setiap terminal dibuka.
		var opts: Array = data.get("valid_values", []).duplicate()
		opts.append_array(data.get("decoy_values", []))
		if data.get("allow_null", false):
			opts.append("NULL")
		var unik: Array = []
		for ov in opts:
			if not unik.has(_txt(ov)):
				unik.append(_txt(ov))
		opts = unik
		for ov in opts:
			var card := DragValueCard.new()
			card.text = _txt(ov)
			card.payload = {"type": "value", "value": _txt(ov), "column": slot.column}
			card.add_theme_color_override("font_color", Color(0.9, 0.93, 0.96))
			card.add_theme_font_size_override("font_size", 11)
			card.custom_minimum_size = Vector2(96, 30)
			card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			card.pressed.connect(func():
				feedback_node.text = "Pilih: %s" % _txt(ov)
			)
			vh.add_child(card)

	# ---- kartu penjelasan ----
	var expl_panel := PanelContainer.new()
	var sbx := StyleBoxFlat.new()
	sbx.bg_color = Color(0.07, 0.09, 0.12)
	sbx.set_border_width_all(2)
	sbx.border_color = Color(0.2, 0.25, 0.3)
	sbx.corner_radius_top_left = 6
	sbx.corner_radius_top_right = 6
	sbx.corner_radius_bottom_left = 6
	sbx.corner_radius_bottom_right = 6
	expl_panel.add_theme_stylebox_override("panel", sbx)
	expl_panel.custom_minimum_size = Vector2(0, 72)
	vbox.add_child(expl_panel)
	var ev := VBoxContainer.new()
	expl_panel.add_child(ev)
	var ex_title := Label.new()
	ex_title.text = "Penjelasan Materi"
	ex_title.add_theme_font_size_override("font_size", 12)
	ex_title.add_theme_color_override("font_color", Color(0.8, 0.85, 1.0))
	ev.add_child(ex_title)
	var explanations: Dictionary = data.get("explanations", {})
	var expl_parts: Array = []
	for c in cols:
		if explanations.has(c):
			expl_parts.append("%s: %s" % [c, explanations[c]])
	if expl_parts.size() == 0:
		if explanations.has("valid"):
			expl_parts.append(_txt(explanations["valid"]))
		if explanations.has("null"):
			expl_parts.append("NULL: %s" % _txt(explanations["null"]))
		if explanations.has("invalid"):
			expl_parts.append("Salah: %s" % _txt(explanations["invalid"]))
	var expl_lbl := Label.new()
	expl_lbl.text = "  ".join(PackedStringArray(expl_parts))
	expl_lbl.add_theme_font_size_override("font_size", 10)
	expl_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	expl_lbl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.9))
	ev.add_child(expl_lbl)

	# ---- tombol tutup ----
	var close_btn := Button.new()
	close_btn.text = "Tutup (Esc)"
	close_btn.add_theme_font_size_override("font_size", 12)
	close_btn.add_theme_color_override("font_color", Color(1, 1, 1))
	close_btn.custom_minimum_size = Vector2(0, 30)
	close_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	close_btn.focus_mode = Control.FOCUS_ALL
	var sbcb := StyleBoxFlat.new()
	sbcb.bg_color = Color(0.16, 0.30, 0.34)
	sbcb.corner_radius_top_left = 5
	sbcb.corner_radius_top_right = 5
	sbcb.corner_radius_bottom_left = 5
	sbcb.corner_radius_bottom_right = 5
	close_btn.add_theme_stylebox_override("normal", sbcb)
	close_btn.add_theme_stylebox_override("hover", sbcb)
	close_btn.add_theme_stylebox_override("pressed", sbcb)
	close_btn.pressed.connect(func(): _close())
	vbox.add_child(close_btn)

func _fk_valid(value: String) -> bool:
	var valid: Array = data.get("valid_values", [])
	for v in valid:
		if _txt(v) == value or (value == "NULL" and v == null):
			return true
	return false

func column_type_ok() -> bool:
	# semua kolom terisi sebanyak kapasitasnya (jumlah kartu domain itu)
	for c in data.get("columns", []):
		var ck := _txt(c)
		if int(_filled.get(ck, 0)) < int(_cap.get(ck, 1)):
			return false
	return true

func _finish(ok: bool) -> void:
	var feedback: Label = _feedback_node
	var wrong := _wrong_count
	var stars := 3 if wrong == 0 else (2 if wrong <= 2 else 1)
	GameState.solve_puzzle(_txt(data["id"]), stars, 80)
	GameState.refresh_rank()
	feedback.text = "Selesai! Tabel %s utuh. Bintang: %d" % [_txt(data.get("table", "")), stars]
	AudioManager.play_sfx("puzzle_correct")
	get_tree().create_timer(1.4, true).timeout.connect(_close)

func _close() -> void:
	if _open_ui != null:
		_open_ui.queue_free()
		_open_ui = null
	process_mode = Node.PROCESS_MODE_INHERIT
	get_tree().paused = false
