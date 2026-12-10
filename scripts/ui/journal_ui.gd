extends CanvasLayer
## Journal - daftar Ancient Record yang sudah terkumpul (judul + isi dari
## data/glossary.json). Dulu tombol Tab/I hanya mengirim satu pesan jumlah.

const LEBAR := 620.0

var _list: VBoxContainer

func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build()

func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.02, 0.04, 0.78)
	dim.anchor_right = 1.0
	dim.anchor_bottom = 1.0
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var panel := PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.offset_left = -LEBAR * 0.5
	panel.offset_right = LEBAR * 0.5
	panel.offset_top = 34.0
	panel.offset_bottom = 506.0
	add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)

	var judul := Label.new()
	judul.text = "JOURNAL — ANCIENT RECORD"
	judul.add_theme_font_size_override("font_size", 16)
	judul.add_theme_color_override("font_color", Color(0.62, 0.97, 0.92))
	judul.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(judul)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)

	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 10)
	scroll.add_child(_list)

	var tutup := Button.new()
	tutup.text = "TUTUP (Esc / Tab)"
	tutup.pressed.connect(close)
	box.add_child(tutup)

## Semua id Ancient Record -> {judul, isi} dari glossary.
func _glossary() -> Dictionary:
	var out := {}
	var f := FileAccess.open("res://data/glossary.json", FileAccess.READ)
	if f == null:
		return out
	var parsed = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary:
		for r in parsed.get("records", []):
			out[String(r.get("id", ""))] = r
	return out

func open() -> void:
	if _list == null:
		return
	for c in _list.get_children():
		c.queue_free()
	var glos := _glossary()
	if GameState.ancient_records.is_empty():
		var kosong := Label.new()
		kosong.text = "Belum ada Ancient Record terkumpul. Ambil dari pedestal di tiap level."
		kosong.add_theme_font_size_override("font_size", 10)
		kosong.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_list.add_child(kosong)
	for id in GameState.ancient_records:
		var r: Dictionary = glos.get(String(id), {})
		var judul := Label.new()
		judul.text = "• " + String(r.get("judul", id))
		judul.add_theme_font_size_override("font_size", 11)
		judul.add_theme_color_override("font_color", Color(0.95, 0.86, 0.5))
		_list.add_child(judul)
		var isi := Label.new()
		isi.text = String(r.get("isi", ""))
		isi.add_theme_font_size_override("font_size", 9)
		isi.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_list.add_child(isi)
	visible = true
	get_tree().paused = true

func close() -> void:
	visible = false
	get_tree().paused = false

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("journal") or event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()