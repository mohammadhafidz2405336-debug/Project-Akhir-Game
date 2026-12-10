extends Node
## StoryUI - dialog bercerita + materi + kuis pilihan ganda untuk NPC.
## Dibangun dari data/dialog/<id>.json:
##   { "nama", "judul", "story": ["..."], "materi": [{"judul","isi"}],
##     "questions": [{"soal","opsi":[...],"benar":0,"penjelasan"}], "xp" }
## Selama terbuka, tree di-pause; node ini PROCESS_MODE_ALWAYS agar input tetap masuk.

signal finished(dialog_id: String, correct: int, total: int)

## Ambang lulus ujian: di bawah ini gerbang tetap tertutup dan kuis harus diulang.
const PASS_RATIO := 0.8

## Penjaga global: hanya satu StoryUI boleh hidup (spam tombol E dulu bisa
## menumpuk dua dialog sekaligus).
static var _aktif := false
var _pemilik := false

var data: Dictionary = {}
var quiz := true          # true = hanya soal (exam shrine); false = cerita+materi saja (NPC)
var practice := false     # true = latihan ulang setelah lulus (tanpa reward/gerbang)
var correct := 0
var total := 0
var passed := false       # hanya bermakna untuk mode kuis

var _layer: CanvasLayer
var _name_lbl: Label
var _body: Label
var _opts: VBoxContainer
var _hint: Label
var _next: Button
var _pages: Array = []
var _pi := 0
var _questions: Array = []
var _qi := 0
var _answered := false
var _last_pick := -1      # opsi terakhir yang dipilih (untuk mewarnai saat mengulang)
var _done := false
var _retry := false       # fase "skor di bawah ambang: E untuk mengulang"
var _guard_ms := 0

func start() -> void:
	if _aktif:
		push_warning("StoryUI: dialog lain masih aktif; instance baru dibatalkan.")
		finished.emit(String(data.get("id", "")), 0, 0)
		queue_free()
		return
	_pemilik = true
	_aktif = true
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = true
	_guard_ms = Time.get_ticks_msec() + 160
	_build()
	for s in data.get("story", []):
		_pages.append({"kind": "story", "text": String(s)})
	for m in data.get("materi", []):
		_pages.append({"kind": "materi", "text": String(m.get("isi", "")),
			"judul": String(m.get("judul", "Materi"))})
	_questions = data.get("questions", []) if quiz else []
	total = _questions.size()
	if _pages.is_empty() and not _questions.is_empty():
		_start_quiz()   # exam shrine: langsung soal, tanpa halaman cerita
		return
	_show_page()

# ------------------------------------------------------------------ bangun UI

func _build() -> void:
	_layer = CanvasLayer.new()
	_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	_layer.layer = 20
	add_child(_layer)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(root)

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)

	# ponytail: anchor bawah + ScrollContainer → panel tak pernah keluar 960x540
	# walau soal/opsi panjang; tinggi tetap 300 px agar tidak menutupi seluruh layar.
	var panel := PanelContainer.new()
	panel.anchor_left = 0.0
	panel.anchor_right = 1.0
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = 40
	panel.offset_right = -40
	panel.offset_top = -414
	panel.offset_bottom = -14
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.08, 0.11, 0.97)
	sb.set_border_width_all(2)
	sb.border_color = Color(0.35, 0.62, 0.66)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", sb)
	root.add_child(panel)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	panel.add_child(scroll)

	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 6)
	scroll.add_child(v)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	v.add_child(head)

	var portrait := TextureRect.new()
	portrait.custom_minimum_size = Vector2(48, 56)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture = load(String(data.get("potret", "res://assets/sprites/npc/archivist.png")))
	head.add_child(portrait)

	var hv := VBoxContainer.new()
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(hv)
	_name_lbl = Label.new()
	_name_lbl.text = String(data.get("nama", "NPC"))
	_name_lbl.add_theme_font_size_override("font_size", 18)
	_name_lbl.add_theme_color_override("font_color", Color(0.62, 0.94, 0.96))
	hv.add_child(_name_lbl)
	var sub := Label.new()
	sub.text = String(data.get("judul", ""))
	sub.add_theme_font_size_override("font_size", 11)
	sub.add_theme_color_override("font_color", Color(0.62, 0.68, 0.75))
	hv.add_child(sub)

	_body = Label.new()
	_body.custom_minimum_size = Vector2(0, 84)
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_body.add_theme_font_size_override("font_size", 14)
	_body.add_theme_color_override("font_color", Color(0.92, 0.95, 0.98))
	v.add_child(_body)

	_opts = VBoxContainer.new()
	_opts.add_theme_constant_override("separation", 4)
	v.add_child(_opts)

	_hint = Label.new()
	_hint.custom_minimum_size = Vector2(0, 26)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.add_theme_font_size_override("font_size", 11)
	_hint.add_theme_color_override("font_color", Color(0.98, 0.85, 0.5))
	v.add_child(_hint)

	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_END
	v.add_child(foot)
	_next = Button.new()
	_next.text = "Lanjut (E)"
	_next.add_theme_font_size_override("font_size", 13)
	_next.custom_minimum_size = Vector2(160, 30)
	_next.pressed.connect(_on_next_pressed)
	foot.add_child(_next)
	_next.grab_focus()

# ------------------------------------------------------------------ halaman

func _show_page() -> void:
	_next.visible = true
	_next.text = "Lanjut (E)"
	_opts.visible = false
	_hint.text = "Tekan E atau klik Lanjut untuk meneruskan."
	var p: Dictionary = _pages[_pi]
	if String(p["kind"]) == "materi":
		_body.text = "MATERI — %s\n\n%s" % [String(p["judul"]), String(p["text"])]
		_hint.text = "Materi %d dari %d. Tekan E bila sudah paham." % [_pi + 1, _pages.size()]
	else:
		_body.text = String(p["text"])
		_hint.text = "Tekan E untuk lanjut."
	_clear_opts()

func _advance() -> void:
	# mode kuis (Exam Shrine) tidak punya halaman cerita → _pi sudah 0 sejak awal,
	# jadi tombol Lanjut harus mengarah ke soal berikutnya, bukan berhenti di sini.
	if _answered and not _questions.is_empty():
		_next_question()
		return
	if _pi >= _pages.size():
		return  # sudah masuk kuis; E saat soal belum dijawab tidak mengulang kuis
	_pi += 1
	if _pi < _pages.size():
		_show_page()
	else:
		_start_quiz()

func _start_quiz() -> void:
	if _questions.is_empty():
		_finish()
		return
	_qi = 0
	correct = 0            # ulang ujian: skor dihitung dari nol lagi
	passed = false
	_retry = false
	_done = false
	_show_question()

func _show_question() -> void:
	_answered = false
	_opts.visible = true
	_next.visible = false
	_hint.text = ""
	_clear_opts()
	var q: Dictionary = _questions[_qi]
	_body.text = "Soal %d dari %d\n%s" % [_qi + 1, total, String(q.get("soal", ""))]
	var opsi: Array = q.get("opsi", [])
	for i in opsi.size():
		var b := Button.new()
		# Pilihan ditampilkan sebagai A/B/C/D (bukan 1/2/3/4) supaya mirip ujian nyata;
		# tombol angka 1-4 tetap berfungsi sebagai pintasan.
		b.text = "%s. %s   [%s]" % [_huruf(i), String(opsi[i]), _huruf(i)]
		b.add_theme_font_size_override("font_size", 13)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 26)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_answer.bind(i))
		_opts.add_child(b)

func _answer(idx: int) -> void:
	if _answered:
		return
	_answered = true
	var q: Dictionary = _questions[_qi]
	var benar := int(q.get("benar", 0))
	if idx == benar:
		correct += 1
	var kids := _opts.get_children()
	for i in kids.size():
		var b: Button = kids[i]
		b.disabled = true
		if i == benar:
			b.add_theme_color_override("font_color", Color(0.55, 0.95, 0.6))
		elif i == idx:
			b.add_theme_color_override("font_color", Color(1.0, 0.55, 0.55))
	_last_pick = idx
	var tail := "Benar!" if idx == benar else "Belum tepat. Jawaban benar: %s." % _huruf(benar)
	_hint.text = "%s %s" % [tail, String(q.get("penjelasan", ""))
		+ "\n\nTekan E untuk lanjut."]
	_next.visible = true
	_next.text = "Soal berikutnya (E)" if _qi + 1 < _questions.size() else "Lihat hasil (E)"
	_next.grab_focus()
	AudioManager.play_sfx("puzzle_correct" if idx == benar else "puzzle_wrong")

func _next_question() -> void:
	_qi += 1
	if _qi < _questions.size():
		_show_question()
	else:
		_finish()

func _finish() -> void:
	_done = true
	var id := String(data.get("id", ""))
	if total == 0:
		# NPC tanpa soal: tidak ada bintang, tapi ditandai sudah dibaca
		if id != "":
			# XP dialog diberikan sekali (solve_puzzle hanya menambah XP saat pertama)
			GameState.solve_puzzle(id, 0, int(data.get("xp", 20)))
			GameState.refresh_rank()
		_clear_opts()
		_opts.visible = false
		_body.text = "%s\n\n%s" % [String(data.get("penutup", "Lanjutkan perjalananmu.")),
			"Tekan E untuk menutup."]
		_hint.text = ""
		_next.visible = true
		_next.text = "Tutup (E)"
		_next.grab_focus()
		return
	var pct := int(round(100.0 * float(correct) / float(total)))
	var need := int(round(PASS_RATIO * 100.0))
	_clear_opts()
	_opts.visible = false
	_next.visible = true
	_next.grab_focus()
	if pct < need:
		# belum lulus: gerbang tetap tertutup, ujian bisa diulang tanpa keluar
		passed = false
		_done = false
		_retry = true
		_body.text = "Ujian belum lulus. Skor %d dari %d (%d%%).\n\n" % [correct, total, pct] \
			+ "Gerbang butuh minimal %d%%.\n\nTekan E untuk menjawab lagi." % need
		_hint.text = "Esc untuk keluar dan mencoba nanti."
		_next.text = "Ulangi ujian (E)"
		AudioManager.play_sfx("puzzle_wrong")
		return
	passed = true
	_done = true
	# 5 soal: 5/5 = 3 bintang, 4/5 = 2 bintang (ambang lulus 80%)
	var stars := GameState.exam_stars(correct, total)
	if id != "" and not practice:
		GameState.solve_puzzle(id, stars, int(data.get("xp", 80)))
		GameState.refresh_rank()
	AudioManager.play_sfx("victory")
	if practice:
		# latihan ulang setelah lulus: skor ditampilkan, reward & gerbang tidak diulang
		_body.text = "Latihan selesai. Skor %d dari %d (%d%%).\n\n%s" % [
			correct, total, pct, "Tidak ada reward tambahan — kamu sudah lulus ujian ini."]
		_hint.text = ""
		_next.text = "Tutup (E)"
		return
	_body.text = "Ujian lulus. Skor %d dari %d (%d%%).\nBintang: %d\n\n%s" % [
		correct, total, pct, stars, String(data.get("penutup", "Lanjutkan perjalananmu."))]
	_hint.text = ""
	_next.text = "Tutup (E)"

## Huruf pilihan untuk jawaban: 0->A, 1->B, 2->C, 3->D.
func _huruf(i: int) -> String:
	return "ABCD".substr(i, 1) if i >= 0 and i < 4 else str(i + 1)

func _clear_opts() -> void:
	for c in _opts.get_children():
		c.queue_free()

# -------------------------------------------------------------------- input

func _on_next_pressed() -> void:
	if _retry:
		_start_quiz()
	elif _done:
		_close()
	else:
		_advance()

func _input(event: InputEvent) -> void:
	if Time.get_ticks_msec() < _guard_ms:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()   # bisa diulang: progres hanya tercatat setelah kuis tuntas
		return
	if event is InputEventKey and event.pressed and not event.echo and _opts.visible:
		var k: int = event.keycode
		if k >= KEY_1 and k <= KEY_4:
			if not _answered:
				_answer(k - KEY_1)
			get_viewport().set_input_as_handled()
			return
		if k >= KEY_A and k <= KEY_D:      # pintasan A/B/C/D
			if not _answered:
				_answer(k - KEY_A)
			get_viewport().set_input_as_handled()
			return
	if not (event.is_action_pressed("interact") or event.is_action_pressed("ui_accept")):
		return
	get_viewport().set_input_as_handled()
	if _retry:
		_start_quiz()          # ulangi dari soal 1, skor di-reset
	elif _done:
		_close()
	elif _answered:
		_next_question()
	elif _pi < _pages.size():
		_advance()

func _close() -> void:
	get_tree().paused = false
	_aktif = false
	finished.emit(String(data.get("id", "")), correct, total)
	queue_free()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _pemilik:
		_aktif = false
