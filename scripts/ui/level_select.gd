extends Control
# LevelSelect - lima region sebagai kartu berjejer ke kanan, tiap kartu ada gambar region.

const ORDER := ["L1", "L2", "L3", "L4", "L5"]
const CARD_SIZE := Vector2(176, 240)
const THUMB_SIZE := Vector2(160, 96)

@onready var cards: HBoxContainer = $Cards
@onready var market_btn: Button = $Actions/Market
@onready var back_btn: Button = $Actions/Back
@onready var status: Label = $Status

func _ready() -> void:
	get_tree().paused = false
	AudioManager.play_music("menu")
	for i in ORDER.size():
		_build_card(i)
	market_btn.icon = load("res://assets/sprites/ui/shop_logo.png")
	market_btn.pressed.connect(_open_market)
	back_btn.pressed.connect(func():
		AudioManager.play_sfx("ui_click")
		RoomManager.goto_menu())
	status.text = "Fragments %d  //  Logic Lv %d  //  Solved %d/%d  //  Rank %s" % [
		GameState.fragments, GameState.logic_level,
		GameState.progress_count(), GameState.TOTAL_PUZZLES, GameState.rank()]

func _unlocked(index: int) -> bool:
	if index == 0:
		return true
	return GameState.levels_completed.has(ORDER[index - 1])

func _build_card(index: int) -> void:
	var id: String = ORDER[index]
	var unlocked := _unlocked(index)
	var done: bool = GameState.levels_completed.has(id)

	var card := Button.new()
	card.custom_minimum_size = CARD_SIZE
	card.disabled = not unlocked
	card.focus_mode = Control.FOCUS_NONE
	_skin(card, unlocked)
	card.pressed.connect(_on_level.bind(id))

	var pad := MarginContainer.new()
	pad.set_anchors_preset(Control.PRESET_FULL_RECT)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 8)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 4)
	pad.add_child(col)
	card.add_child(pad)

	var thumb := TextureRect.new()
	thumb.texture = load("res://assets/sprites/ui/region_%s.png" % id.to_lower())
	thumb.custom_minimum_size = THUMB_SIZE
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	thumb.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not unlocked:
		thumb.modulate = Color(0.3, 0.32, 0.38)
	col.add_child(thumb)

	col.add_child(_label(id, 14, Color(0.96, 0.98, 1.0)))
	col.add_child(_label(RoomManager.level_name(id).to_upper(), 7, Color(0.62, 0.78, 0.88), true))
	var state := "SELESAI" if done else ("SIAP DIMAINKAN" if unlocked else "TERKUNCI")
	var tone := Color(0.45, 0.92, 0.72) if done else (Color(0.95, 0.86, 0.5) if unlocked else Color(0.45, 0.45, 0.52))
	col.add_child(_label(state, 7, tone, true))

	cards.add_child(card)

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

func _skin(btn: Button, unlocked: bool) -> void:
	var base := Color(0.09, 0.12, 0.19) if unlocked else Color(0.07, 0.08, 0.11)
	var edge := Color(0.35, 0.55, 0.7) if unlocked else Color(0.22, 0.24, 0.3)
	for state in ["normal", "hover", "pressed", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = base.lightened(0.06) if state == "hover" and unlocked else base
		sb.border_color = edge.lightened(0.25) if state == "hover" and unlocked else edge
		sb.set_border_width_all(2 if state == "hover" else 1)
		sb.set_content_margin_all(0)
		btn.add_theme_stylebox_override(state, sb)

func _on_level(id: String) -> void:
	AudioManager.play_sfx("ui_click")
	RoomManager.goto_character_select(id)   # setiap level diawali pilih karakter

func _open_market() -> void:
	AudioManager.play_sfx("ui_click")
	var m := preload("res://scenes/ui/market_ui.tscn").instantiate()
	add_child(m)
