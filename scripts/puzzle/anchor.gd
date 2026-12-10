extends Area2D
## Anchor - PK Anchor dan FK Anchor untuk Relation Bridge (GDD 3.3, 4.4).
##
## Signposting (L3): tiap anchor memakai label tombol [5] di bawah sprite, berdenyut
## halus agar terlihat bisa diinteraksi. Saat sebuah FK dipilih, PK yang nilainya
## cocok menyala hijau dan berlabel "[5] COCOK" — jadi pemain tidak perlu menebak
## pasangan mana yang membentuk jembatan.

@export_enum("pk", "fk") var anchor_type := "pk"
@export var anchor_value := "1"
@export var anchor_label := "id_dosen"
@export var accepts_values: Array = []

@onready var sprite: Sprite2D = $Sprite2D
@onready var label: Label = $Label

var _selected := false
var _linked := false
var _hint: Label
var _t := 0.0

const WARNA_PK := Color(0.95, 0.86, 0.45)
const WARNA_FK := Color(0.55, 0.78, 1.0)
const WARNA_COCOK := Color(0.55, 1.0, 0.6)

func _ready() -> void:
	add_to_group("relation_anchor")
	add_to_group("pk_anchor" if anchor_type == "pk" else "fk_anchor")
	add_to_group("scannable")
	sprite.texture = load("res://assets/sprites/ui/anchor_%s.png" % ("pk" if anchor_type == "pk" else "fk"))
	label.text = "%s\n%s" % [anchor_label, anchor_value]
	_hint = Label.new()
	_hint.name = "KeyHint"
	_hint.text = "[5] sambung" if anchor_type == "pk" else "[5] pilih"
	_hint.add_theme_font_size_override("font_size", 7)
	_hint.add_theme_color_override("font_color", WARNA_PK if anchor_type == "pk" else WARNA_FK)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.position = Vector2(-32, 10)
	_hint.size = Vector2(64, 12)
	add_child(_hint)

func _process(delta: float) -> void:
	# denyut halus: tanda "objek ini bisa dipakai", tanpa mengganggu posisi dunia
	_t += delta
	sprite.scale = Vector2.ONE * (1.0 + sin(_t * 3.0) * 0.06)

func value_text() -> String:
	return anchor_value

func set_selected(v: bool) -> void:
	_selected = v
	sprite.modulate = Color(1.4, 1.4, 0.7) if v else Color(1, 1, 1)
	_hint.text = "[5] lepas" if v else ("[5] sambung" if anchor_type == "pk" else "[5] pilih")

## Dipanggil SkillCaster untuk semua anchor saat sebuah FK dipilih: PK dengan nilai
## yang sama diberi tanda hijau supaya pasangannya jelas.
func set_compatible(value: String) -> void:
	if anchor_type != "pk" or _selected:
		return
	var cocok := value != "" and accepts(value)
	_hint.text = "[5] COCOK" if cocok else "[5] sambung"
	_hint.add_theme_color_override("font_color", WARNA_COCOK if cocok else WARNA_PK)
	sprite.modulate = Color(0.75, 1.35, 0.85) if cocok else Color(1, 1, 1)
	label.add_theme_color_override("font_color", WARNA_COCOK if cocok else Color(1, 1, 1))

func is_selectable() -> bool:
	return not _linked

func accepts(value: String) -> bool:
	if anchor_type != "pk":
		return false
	if accepts_values.is_empty():
		return value == anchor_value
	return accepts_values.has(value)

## Dipakai terminal fk_fix: perbaiki nilai FK lalu aktifkan lagi sebagai target link.
func set_fk_value(v: String) -> void:
	if anchor_type != "fk":
		return
	anchor_value = v
	_linked = false
	label.text = "%s\n%s" % [anchor_label, anchor_value]
	sprite.modulate = Color(1, 1, 1)

func on_linked() -> void:
	_linked = true
	sprite.modulate = Color(1.0, 1.6, 1.2)
	label.modulate = Color(1, 1, 1)
	_hint.text = "[5] tersambung"
	_hint.add_theme_color_override("font_color", WARNA_COCOK)

## Jembatan pemiliknya sudah hilang/di-dissolve: PK kembali bisa dipakai untuk
## link baru. Tanpa ini _linked tertinggal true selamanya dan perisai ke-2/ke-3
## Null Sovereign di arena L3 (hanya 1 PK) tidak bisa dipecahkan lagi.
func release() -> void:
	_linked = false
	_selected = false
	sprite.modulate = Color(1, 1, 1)
	label.modulate = Color(1, 1, 1)
	label.add_theme_color_override("font_color", Color(1, 1, 1))
	_hint.text = "[5] sambung" if anchor_type == "pk" else "[5] pilih"
	_hint.add_theme_color_override("font_color", WARNA_PK if anchor_type == "pk" else WARNA_FK)

func reveal(_seconds: float) -> void:
	label.visible = true
	var t := create_tween()
	t.tween_property(label, "modulate:a", 0.0, 0.4).set_delay(_seconds)
