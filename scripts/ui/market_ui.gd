extends CanvasLayer
## MarketUI - Data Market (GDD 3.4, P1). Item tampil sebagai kartu bergambar. Harga dari data/market_items.json.

const ICON := {
	"health_max": "res://assets/sprites/ui/heart_full.png",
	"energy_max": "res://assets/sprites/ui/energy_icon.png",
	"damage": "res://assets/sprites/ui/skill_strike.png",
	"heal": "res://assets/sprites/ui/icon_heal.png",
	"hint": "res://assets/sprites/ui/skill_scan.png",
	"energy": "res://assets/sprites/items/energy_cell.png",
}
const CARD_SIZE := Vector2(218, 100)

@onready var grid: GridContainer = $Panel/Grid
@onready var feedback: Label = $Panel/Feedback
@onready var close_btn: Button = $Panel/Close

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = true
	close_btn.pressed.connect(close)
	_build()

func close() -> void:
	AudioManager.play_sfx("ui_click")
	get_tree().paused = false
	queue_free()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		close()

func _build() -> void:
	for c in grid.get_children():
		c.queue_free()
	feedback.text = "Fragments: %d   Memory Crystal: %d" % [GameState.fragments, GameState.memory_crystals]
	if MarketManager.items.is_empty():
		feedback.text = "Data Market kosong (data/market_items.json tidak terbaca)."
		return
	for it in MarketManager.items:
		grid.add_child(_card(it))

func _card(it: Dictionary) -> Button:
	var id := String(it.get("id", ""))
	var effect := String(it.get("effect", ""))
	var price := int(it.get("cost", 0))
	var mc := int(it.get("cost_mc", 0))
	var need := int(it.get("min_level", 1))
	var res := MarketManager.check(id)
	var st := String(res.get("state", "blocked"))
	var bisa := bool(res.get("ok", false))

	var card := Button.new()
	card.custom_minimum_size = CARD_SIZE
	card.focus_mode = Control.FOCUS_NONE
	# warna kartu = status: hijau bisa dibeli, abu dimiliki/max, oranye terkunci,
	# merah saldo kurang. Tombol non-beli dinonaktifkan agar tidak bisa diklik.
	var warna := {
		"buy": Color(0.55, 0.95, 0.62),
		"owned": Color(0.55, 0.6, 0.68),
		"carry_max": Color(0.55, 0.6, 0.68),
		"need_prev": Color(1.0, 0.78, 0.35),
		"level": Color(0.85, 0.6, 1.0),
		"crystal": Color(1.0, 0.5, 0.5),
		"fragment": Color(1.0, 0.5, 0.5),
	}
	var garis: Color = warna.get(st, Color(0.4, 0.5, 0.6))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.12, 0.19) if bisa else Color(0.07, 0.08, 0.11)
	sb.border_color = garis
	sb.set_border_width_all(2)
	sb.border_width_left = 6
	card.add_theme_stylebox_override("normal", sb)
	var hi := sb.duplicate()
	hi.bg_color = Color(0.13, 0.18, 0.27)
	hi.border_color = garis.lightened(0.2)
	card.add_theme_stylebox_override("hover", hi)
	card.add_theme_stylebox_override("pressed", hi)
	var off := sb.duplicate()
	off.bg_color = Color(0.06, 0.07, 0.1)
	card.add_theme_stylebox_override("disabled", off)
	card.disabled = not bisa
	card.pressed.connect(_buy.bind(id))

	var pad := MarginContainer.new()
	pad.set_anchors_preset(Control.PRESET_FULL_RECT)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 8)
	card.add_child(pad)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	pad.add_child(row)

	var icon := TextureRect.new()
	icon.texture = load(ICON.get(effect, "res://assets/sprites/ui/fragment_icon.png"))
	icon.custom_minimum_size = Vector2(40, 40)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)

	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 2)
	row.add_child(col)

	var name_l := Label.new()
	name_l.text = String(it.get("nama", id))
	name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_l.add_theme_font_size_override("font_size", 8)
	name_l.add_theme_color_override("font_color", Color(0.94, 0.97, 1.0))
	name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(name_l)

	var price_l := Label.new()
	price_l.text = "%d FG%s" % [price, "  +%d MC" % mc if mc > 0 else ""]
	price_l.add_theme_font_size_override("font_size", 8)
	price_l.add_theme_color_override("font_color", Color(0.95, 0.86, 0.5))
	price_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(price_l)

	var meta := Label.new()
	meta.text = "%s  ·  butuh Lv %d" % [_effect_text(effect, int(it.get("value", 0))), need]
	meta.add_theme_font_size_override("font_size", 7)
	meta.add_theme_color_override("font_color", Color(0.55, 0.68, 0.78))
	meta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(meta)

	var badge := Label.new()
	badge.text = _status_text(st, need)
	badge.add_theme_font_size_override("font_size", 8)
	badge.add_theme_color_override("font_color", garis)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(badge)
	return card

## Label status kartu (dipakai juga oleh _status_text di probe).
func _status_text(st: String, need: int) -> String:
	match st:
		"buy": return "BELI"
		"owned": return "DIMILIKI"
		"carry_max": return "MAX"
		"need_prev": return "TERKUNCI - tier sebelumnya"
		"level": return "TERKUNCI - butuh Lv %d" % need
		"crystal": return "CRYSTAL KURANG"
		"fragment": return "FRAGMENT KURANG"
	return "-"

func _effect_text(effect: String, value: int) -> String:
	match effect:
		"health_max": return "HP maks +%d" % value
		"energy_max": return "Energi maks +%d" % value
		"damage": return "Damage +%d" % value
		"heal": return "Pulih %d HP" % value
		"hint": return "Petunjuk puzzle"
		"energy": return "Isi energi +%d" % value
	return effect

func _buy(id: String) -> void:
	var res := MarketManager.buy(id)
	feedback.text = String(res.get("reason", ""))
	AudioManager.play_sfx("purchase" if bool(res.get("ok", false)) else "puzzle_wrong")
	_build()
