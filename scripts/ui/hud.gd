extends CanvasLayer
## HUD - hati, Energy, Logic XP/Level, Data Fragments, 5 slot skill, Knowledge Rank.
## Semua nilai datang dari EventBus (tanpa polling).

const SKILL_ICON := {
	"scan": "res://assets/sprites/ui/skill_scan.png",
	"vision": "res://assets/sprites/ui/skill_vision.png",
	"strike": "res://assets/sprites/ui/skill_strike.png",
	"pulse": "res://assets/sprites/ui/skill_pulse.png",
	"bridge": "res://assets/sprites/ui/skill_bridge.png",
}
const SLOT_ORDER := ["scan", "vision", "strike", "pulse", "bridge"]

@onready var hearts: HBoxContainer = $Root/Top/Hearts
@onready var energy_bar: ProgressBar = $Root/Top/Bars/EnergyBar
@onready var xp_bar: ProgressBar = $Root/Top/Bars/XPBar
@onready var level_label: Label = $Root/Top/Bars/LevelLabel
@onready var frag_label: Label = $Root/Top/Fragments/FragLabel
@onready var rank_label: Label = $Root/Top/Rank
@onready var slots: HBoxContainer = $Root/Slots
@onready var combat: HBoxContainer = $Root/Combat
@onready var key_label: Label = $Root/Top/Keys
@onready var held_key: HBoxContainer = $Root/HeldKey
@onready var held_key_text: Label = $Root/HeldKey/KeyText

var boss_box: VBoxContainer
var boss_name: Label
var boss_bar: ProgressBar
var toast_box: VBoxContainer
var hint_label: Label
var stock_label: Label
var _toast_q: Array = []
var _toast_t := 0.0
var _toast: PanelContainer
var _stock_txt := ""

func _ready() -> void:
	EventBus.health_changed.connect(_on_health)
	EventBus.health_max_changed.connect(func(_v): _rebuild_hearts())
	EventBus.energy_changed.connect(_on_energy)
	EventBus.energy_max_changed.connect(func(_v): _on_energy(0, GameState.energy))
	EventBus.fragments_changed.connect(_on_fragments)
	EventBus.logic_xp_changed.connect(_on_xp)
	EventBus.logic_level_up.connect(_on_level_up)
	EventBus.rank_changed.connect(func(r): rank_label.text = "RANK: " + r)
	EventBus.skill_unlocked.connect(_on_skill_unlocked)
	EventBus.collectible_taken.connect(_on_collect)
	_rebuild_hearts()
	_on_energy(0, GameState.energy)
	_on_xp(GameState.logic_xp, GameState.logic_level)
	_on_fragments(0, GameState.fragments)
	rank_label.text = "RANK: " + GameState.rank()
	KeyCarrier.changed.connect(_on_key_changed)
	_on_key_changed()
	_build_slots()
	_build_combat()
	_build_boss_bar()
	_build_toast()
	_build_hint()

## Bar HP bos: nama + bar merah di tengah atas, muncul saat bos terlihat.
func _build_boss_bar() -> void:
	boss_box = VBoxContainer.new()
	boss_box.name = "BossBar"
	boss_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_box.anchor_left = 0.5
	boss_box.anchor_right = 0.5
	boss_box.offset_left = -170.0
	boss_box.offset_right = 170.0
	boss_box.offset_top = 44.0
	boss_box.offset_bottom = 74.0
	boss_box.add_theme_constant_override("separation", 2)
	$Root.add_child(boss_box)
	boss_name = Label.new()
	boss_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_name.add_theme_font_size_override("font_size", 11)
	boss_name.add_theme_color_override("font_color", Color(1, 0.86, 0.55))
	boss_box.add_child(boss_name)
	boss_bar = ProgressBar.new()
	boss_bar.custom_minimum_size = Vector2(340, 10)
	boss_bar.show_percentage = false
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.09, 0.07, 0.12, 0.92)
	bg.set_border_width_all(1)
	bg.border_color = Color(0.55, 0.48, 0.35)
	var fg := StyleBoxFlat.new()
	fg.bg_color = Color(0.85, 0.22, 0.26)
	boss_bar.add_theme_stylebox_override("background", bg)
	boss_bar.add_theme_stylebox_override("fill", fg)
	boss_box.add_child(boss_bar)
	boss_box.visible = false
	EventBus.boss_bar_shown.connect(func(nama: String, hp: int, maks: int) -> void:
		boss_name.text = nama.to_upper()
		boss_bar.max_value = maks
		boss_bar.value = hp
		boss_box.visible = true)
	EventBus.boss_bar_value.connect(func(hp: int, _maks: int) -> void: boss_bar.value = hp)
	EventBus.boss_bar_hidden.connect(func() -> void: boss_box.visible = false)

## Kunci PK yang sedang dibawa: ikon + nama kolom di kiri-atas, di bawah bar XP.
func _on_key_changed() -> void:
	held_key.visible = KeyCarrier.has_key()
	held_key_text.text = "KUNCI: " + KeyCarrier.column

func _rebuild_hearts() -> void:
	for c in hearts.get_children():
		c.queue_free()
	for i in GameState.health_max:
		var t := TextureRect.new()
		t.texture = load("res://assets/sprites/ui/heart_full.png" if i < GameState.health else "res://assets/sprites/ui/heart_empty.png")
		t.custom_minimum_size = Vector2(11, 10)
		t.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		hearts.add_child(t)

func _on_health(_old: int, _new: int) -> void:
	var i := 0
	for c in hearts.get_children():
		if c is TextureRect:
			c.texture = load("res://assets/sprites/ui/heart_full.png" if i < GameState.health else "res://assets/sprites/ui/heart_empty.png")
		i += 1

func _on_energy(_old: float, new: float) -> void:
	energy_bar.max_value = GameState.energy_max
	energy_bar.value = new
	energy_bar.tooltip_text = "Energy %d/%d" % [int(new), int(GameState.energy_max)]

func _on_xp(xp: int, level: int) -> void:
	xp_bar.max_value = GameState.xp_for_next_level()
	xp_bar.value = mini(xp, int(xp_bar.max_value))
	level_label.text = "LOGIC Lv %d  XP %d/%d" % [level, xp, int(xp_bar.max_value)]

func _on_level_up(_level: int) -> void:
	# umpan balik lewat label Lv/XP bar + bintang di layar; tanpa teks melayang.
	pass

func _on_fragments(_old: int, new: int) -> void:
	frag_label.text = "%d" % new

func _on_collect(_id: String, type: String) -> void:
	if type == "schema_key":
		key_label.text = "KEYS: %d" % GameState.schema_keys.size()
	elif type == "ancient_record":
		key_label.text = "KEYS: %d  RECORDS: %d" % [GameState.schema_keys.size(), GameState.ancient_records.size()]

## Kotak skill puzzle: diperbesar (52x54), diberi label tombol dan nama, di tengah bawah.
func _build_slots() -> void:
	for c in slots.get_children():
		c.queue_free()
	for id in SLOT_ORDER:
		var def: Dictionary = SkillManager.DEFS.get(id, {})
		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(52, 54)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 0)
		box.alignment = BoxContainer.ALIGNMENT_CENTER
		var key := Label.new()
		key.text = String(def.get("key", "?"))
		key.add_theme_font_size_override("font_size", 9)
		key.add_theme_color_override("font_color", Color(1, 0.85, 0.4))
		key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(key)
		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(26, 26)
		icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		icon.texture = load(SKILL_ICON.get(id, "res://assets/sprites/ui/skill_empty.png"))
		icon.modulate = Color(0.3, 0.3, 0.3, 0.6)
		box.add_child(icon)
		var nama := Label.new()
		nama.text = String(def.get("nama", id)).get_slice(" ", 1).to_upper()
		nama.add_theme_font_size_override("font_size", 6)
		nama.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(nama)
		panel.add_child(box)
		panel.set_meta("icon", icon)
		panel.set_meta("id", id)
		slots.add_child(panel)
	_center_row(slots, 6.0)
	_update_slot_states()

## Kotak jurus karakter (J/K) di atas kotak skill: nama jurus + tombolnya.
func _build_combat() -> void:
	for c in combat.get_children():
		c.queue_free()
	var ch := GameState.character_data()
	var i := 0
	for m in ch.get("moves", []):
		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(100, 34)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		var ic := TextureRect.new()
		ic.texture = load("res://assets/sprites/ui/%s.png" % String(m.get("icon", "move_fist")))
		ic.custom_minimum_size = Vector2(16, 16)
		ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		row.add_child(ic)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 0)
		box.alignment = BoxContainer.ALIGNMENT_CENTER
		var key := Label.new()
		key.text = "[%s]" % String(m.get("key", "J"))
		key.add_theme_font_size_override("font_size", 9)
		key.add_theme_color_override("font_color", Color(0.6, 1, 0.85))
		key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(key)
		var nama := Label.new()
		nama.text = String(m.get("nama", "Serang"))
		nama.add_theme_font_size_override("font_size", 7)
		nama.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(nama)
		row.add_child(box)
		panel.add_child(row)
		panel.set_meta("stage", i)
		panel.set_meta("kind", String(m.get("kind", "melee")))
		combat.add_child(panel)
		i += 1
	# tepat di atas baris skill, berapa pun tinggi baris skill
	_center_row(combat, 12.0 + slots.get_combined_minimum_size().y)

## Taruh baris HUD di tengah-bawah layar, berapa pun jumlah kotaknya.
func _center_row(row: Control, gap: float) -> void:
	# ukuran minimum gabungan anak: bisa dihitung seketika, tanpa menunggu layout
	var mn := row.get_combined_minimum_size()
	var w := mn.x
	var h := mn.y
	row.anchor_left = 0.5
	row.anchor_right = 0.5
	row.anchor_top = 1.0
	row.anchor_bottom = 1.0
	row.offset_left = -w * 0.5
	row.offset_right = w * 0.5
	row.offset_top = -gap - h
	row.offset_bottom = -gap

func _on_skill_unlocked(_id: String) -> void:
	_update_slot_states()   # slot menyala = umpan balik, tanpa teks melayang

func _update_slot_states() -> void:
	for panel in slots.get_children():
		var id := String(panel.get_meta("id"))
		var icon: TextureRect = panel.get_meta("icon")
		var unlocked := SkillManager.is_unlocked(id)
		icon.modulate = Color(1, 1, 1, 1) if unlocked else Color(0.3, 0.3, 0.3, 0.5)

## Toast pesan sistem: hint level, error Energy, teks pedestal skill, isi Ancient
## Record. Sebelumnya tidak ada listener EventBus.message, jadi 48 pemanggilan
## pesan tidak pernah terlihat. Satu pesan ~3 detik, antrian maksimal 3.
func _build_toast() -> void:
	toast_box = VBoxContainer.new()
	toast_box.name = "Toast"
	toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_box.anchor_left = 0.5
	toast_box.anchor_right = 0.5
	toast_box.offset_left = -230.0
	toast_box.offset_right = 230.0
	toast_box.offset_top = 82.0
	toast_box.offset_bottom = 150.0
	$Root.add_child(toast_box)
	EventBus.message.connect(_on_message)

func _on_message(text: String) -> void:
	if text.strip_edges() == "":
		return
	_toast_q.append(text)
	if _toast_q.size() > 3:
		_toast_q.pop_front()
	if _toast_t <= 0.0:
		_show_next_toast()

func _show_next_toast() -> void:
	if _toast != null and is_instance_valid(_toast):
		_toast.queue_free()
	_toast = null
	if _toast_q.is_empty():
		_toast_t = 0.0
		return
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.05, 0.09, 0.84)
	sb.border_color = Color(0.4, 0.85, 0.8, 0.55)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 2.0
	panel.add_theme_stylebox_override("panel", sb)
	var l := Label.new()
	l.text = String(_toast_q.pop_front())
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Label autowrap di dalam container tidak punya lebar -> minimum width 1 px dan
	# teks membungkus per huruf (terukur: S: (1, 1373), 86 baris) sehingga muncul
	# kolom teks menjulur ke bawah. Lebar dipatok.
	l.custom_minimum_size.x = 420.0
	l.add_theme_font_size_override("font_size", 9)
	l.add_theme_color_override("font_color", Color(0.93, 0.97, 1))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(l)
	toast_box.add_child(panel)
	_toast = panel
	_toast_t = 3.0

## Sisa Puzzle Hint tampil di samping Data Fragments (hanya bila ada).
func _build_hint() -> void:
	var frag := get_node_or_null("Root/Top/Fragments")
	if frag == null:
		return
	hint_label = Label.new()
	hint_label.name = "HintCount"
	hint_label.add_theme_font_size_override("font_size", 9)
	hint_label.add_theme_color_override("font_color", Color(0.95, 0.86, 0.5))
	frag.add_child(hint_label)
	# sisa item konsumsi: tombol 6 (heal) dan 7 (energi)
	stock_label = Label.new()
	stock_label.name = "StockCount"
	stock_label.add_theme_font_size_override("font_size", 9)
	stock_label.add_theme_color_override("font_color", Color(0.75, 0.9, 1))
	frag.add_child(stock_label)
	_update_stock()
	EventBus.hint_changed.connect(_on_hint)
	_on_hint(GameState.hints_left)

func _update_stock() -> void:
	if stock_label == null:
		return
	var h := MarketManager.stock_of("integrity_patch")
	var e := MarketManager.stock_of("logic_recovery")
	var txt := "[6] heal x%d  [7] energi x%d" % [h, e]
	# Logic Core hanya koleksi: tampil sebagai hitungan, tanpa mekanik baru
	if GameState.logic_cores > 0:
		txt += "  Core x%d" % GameState.logic_cores
	stock_label.visible = h + e > 0 or GameState.logic_cores > 0
	if txt == _stock_txt:
		return   # teks sama: jangan alokasi string tiap frame
	_stock_txt = txt
	stock_label.text = txt

func _on_hint(n: int) -> void:
	if hint_label == null:
		return
	hint_label.visible = n > 0
	hint_label.text = "HINT: %d" % n

func _process(delta: float) -> void:
	if stock_label != null:
		_update_stock()
	if _toast_t > 0.0:
		_toast_t -= delta
		if _toast_t <= 0.0:
			_show_next_toast()
	# sorot jurus combo berikutnya + redupkan tembakan saat cooldown
	var p := get_tree().get_first_node_in_group("player")
	var stage: int = int(p.get("move_stage")) if p != null and p.get("move_stage") != null else 0
	var shot_cd: float = float(p.get("_shot_left")) if p != null and p.get("_shot_left") != null else 0.0
	for panel in combat.get_children():
		var is_stage: bool = int(panel.get_meta("stage")) == stage
		var cooling: bool = String(panel.get_meta("kind")) == "shot" and shot_cd > 0.0
		panel.modulate = Color(0.55, 0.6, 0.65, 0.85) if cooling else (
			Color(1, 1, 1, 1) if is_stage else Color(0.8, 0.85, 0.9, 0.9))
	# overlay cooldown sederhana
	for panel in slots.get_children():
		var id := String(panel.get_meta("id"))
		var icon: TextureRect = panel.get_meta("icon")
		if SkillManager.is_unlocked(id) and SkillManager.cooldown_left(id) > 0.0:
			icon.modulate = Color(0.6, 0.7, 0.8, 0.8)
		elif SkillManager.is_unlocked(id):
			icon.modulate = Color(1, 1, 1, 1)