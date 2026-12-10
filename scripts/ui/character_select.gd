extends Control
## CharacterSelect - tiga karakter gangster sebagai kartu berjejer ke kanan.
## Dipanggil dari menu utama (PLAY) sebelum level dipilih. Data di data/characters.json.

@onready var box: HBoxContainer = $Center/Col/Cards
@onready var judul: Label = $Center/Col/Judul
@onready var info: Label = $Center/Col/Info
@onready var back_btn: Button = $Back

const CARD := Vector2(224, 288)
const PORTRAIT := 128   # frame 64 px ditampilkan tepat 2x, tetap tajam
const FRAME := 64

func _ready() -> void:
	get_tree().paused = false
	AudioManager.play_music("menu")
	var ke := RoomManager.pending_level
	judul.text = "PILIH KARAKTER"
	if ke != "":
		judul.text = "PILIH KARAKTER - " + RoomManager.level_name(ke).to_upper()
		info.text = "Klik kartu untuk mulai level ini dengan karakter tersebut."
	else:
		info.text = "Klik kartu untuk memilih. Bisa diganti kapan saja sebelum masuk level."
	back_btn.pressed.connect(func():
		AudioManager.play_sfx("ui_click")
		if ke != "":
			RoomManager.pending_level = ""
			RoomManager.goto_level_select()
		else:
			RoomManager.goto_menu())
	for c in GameState.characters():
		box.add_child(_card(c))
	AudioManager.play_sfx("ui_click")   # "ui_open" tidak ada di AudioManager.SFX

func _card(c: Dictionary) -> Button:
	var id := String(c["id"])
	var btn := Button.new()
	btn.custom_minimum_size = CARD
	btn.focus_mode = Control.FOCUS_ALL
	_skin(btn, id == GameState.character)
	btn.pressed.connect(_pick.bind(id))

	var pad := MarginContainer.new()
	pad.set_anchors_preset(Control.PRESET_FULL_RECT)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 10)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 4)
	pad.add_child(col)
	btn.add_child(pad)

	var at := AtlasTexture.new()
	at.atlas = load("res://assets/characters/%s/idle.png" % id)
	at.region = Rect2(0, 0, FRAME, FRAME)
	var port := TextureRect.new()
	port.texture = at
	port.custom_minimum_size = Vector2(PORTRAIT, PORTRAIT)
	port.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	port.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	port.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	port.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	port.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(port)

	col.add_child(_label(String(c["nama"]), 10, Color(0.96, 0.98, 1.0), true))
	col.add_child(_label(String(c["peran"]), 8, Color(0.62, 0.78, 0.88), true))
	var hp := 5 + int(c.get("hp", 0))
	col.add_child(_label("SPD %d   DMG %d   HP %d" % [int(c["speed"]), int(c["damage"]), hp],
		8, Color(0.95, 0.86, 0.5), true))
	col.add_child(_label(String(c["deskripsi"]), 7, Color(0.72, 0.76, 0.84), true))
	var jurus: Array = []
	for m in c.get("moves", []):
		jurus.append("%s %s" % [String(m.get("key", "J")), String(m.get("nama", ""))])
	if not jurus.is_empty():
		col.add_child(_label("JURUS: " + " | ".join(jurus), 7, Color(0.6, 1, 0.85), true))
	return btn

func _label(text: String, size: int, tone: Color, wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", tone)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

func _skin(btn: Button, chosen: bool) -> void:
	var base := Color(0.09, 0.12, 0.19)
	var edge := Color(0.95, 0.86, 0.5) if chosen else Color(0.35, 0.55, 0.7)
	for state in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = base.lightened(0.06) if state in ["hover", "pressed"] else base
		sb.border_color = edge.lightened(0.25) if state == "hover" else edge
		sb.set_border_width_all(3 if chosen else (2 if state != "normal" else 1))
		sb.set_content_margin_all(0)
		btn.add_theme_stylebox_override(state, sb)

func _pick(id: String) -> void:
	AudioManager.play_sfx("ui_click")
	GameState.set_character(id)
	if RoomManager.pending_level != "":
		var ke := RoomManager.pending_level
		RoomManager.pending_level = ""
		RoomManager.load_level(ke)
	else:
		RoomManager.goto_level_select()