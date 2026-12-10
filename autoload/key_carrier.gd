extends Node
## KeyCarrier - kunci PK yang sedang dibawa pemain (satu per level).
## Alur Level 2: ambil kunci di depan gerbang -> berdiri di Key Hole -> tekan E.
## Kunci hanya sah bila kolomnya unik & tanpa NULL; itu divalidasi KeyHole.

signal changed

var puzzle_id := ""
var column := ""

func carry(id: String, col: String) -> void:
	puzzle_id = id
	column = col
	changed.emit()

func clear() -> void:
	puzzle_id = ""
	column = ""
	changed.emit()

func has_key() -> bool:
	return column != ""
