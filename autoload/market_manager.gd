extends Node
## MarketManager - Data Market (GDD 3.4). Harga dari data/market_items.json.

const DATA_PATH := "res://data/market_items.json"

var items: Array = []
var owned := {}  # id -> tier yang sudah dibeli
## Item konsumsi (Logic Recovery / Integrity Patch) disimpan sebagai stok, baru
## dipakai di dalam level lewat tombol 6/7. Dulu efeknya langsung dipakai di layar
## Level Select (HP sudah penuh) dan counter bawaannya tidak pernah berkurang.
var stock := {}  # id -> jumlah tersimpan

func _ready() -> void:
	var f := FileAccess.open(DATA_PATH, FileAccess.READ)
	if f == null:
		push_warning("MarketManager: %s tidak ditemukan" % DATA_PATH)
		return
	var parsed = JSON.parse_string(f.get_as_text())
	if typeof(parsed) == TYPE_DICTIONARY:
		items = parsed.get("items", [])

func item(id: String) -> Dictionary:
	for it in items:
		if String(it.get("id", "")) == id:
			return it
	return {}

func next_tier(id: String) -> int:
	return int(owned.get(id, 0)) + 1

func stock_of(id: String) -> int:
	return int(stock.get(id, 0))

## Dipakai GameState untuk menyimpan/memulihkan Market (tier + stok) ke save.
func to_dict() -> Dictionary:
	return {"owned": owned.duplicate(), "stock": stock.duplicate()}

func from_dict(d: Dictionary) -> void:
	owned = d.get("owned", {})
	stock = d.get("stock", {})

func reset() -> void:
	owned = {}
	stock = {}

## Tier tertinggi yang sudah dimiliki dalam satu keluarga efek.
## Item bertingkat disimpan sebagai id terpisah (health_t1, health_t2, ...), jadi
## "tier sebelumnya" harus dicari per efek, bukan per id — dulu health_t2 selalu
## dianggap belum punya prasyarat sehingga tidak pernah bisa dibeli.
func family_tier(it: Dictionary) -> int:
	var fam := String(it.get("effect", ""))
	var best := 0
	for o in items:
		if String(o.get("effect", "")) == fam:
			best = maxi(best, int(owned.get(String(o.get("id", "")), 0)))
	return best

## Status kartu Market untuk UI: buy / owned / need_prev / level / crystal /
## fragment / carry_max. `ok` tetap jadi penentu tombol aktif.
func status(id: String) -> String:
	var r := check(id)
	return String(r.get("state", "buy")) if bool(r.get("ok", false)) else String(r.get("state", "blocked"))

## Validasi berurutan: tier -> syarat level -> batas bawa -> saldo.
func check(id: String) -> Dictionary:
	var it := item(id)
	if it.is_empty():
		return {"ok": false, "state": "blocked", "reason": "Item tidak dikenal."}
	var tier := int(it.get("tier", 1))
	var cur := int(owned.get(id, 0))
	if "max_tier" in it:
		var fam := family_tier(it)
		if fam >= tier:
			return {"ok": false, "state": "owned", "reason": "Tier ini sudah dimiliki."}
		if fam + 1 < tier:
			return {"ok": false, "state": "need_prev",
				"reason": "Beli Tier %d dahulu." % (tier - 1)}
	elif cur >= 1:
		return {"ok": false, "state": "owned", "reason": "Item sudah dimiliki."}
	if GameState.logic_level < int(it.get("min_level", 1)):
		return {"ok": false, "state": "level",
			"reason": "Butuh Logic Level %d." % int(it["min_level"])}
	if int(it.get("cost_mc", 0)) > GameState.memory_crystals:
		return {"ok": false, "state": "crystal", "reason": "Memory Crystal kurang."}
	if "carry_max" in it:
		var punya := GameState.hints_left if String(it.get("effect", "")) == "hint" else stock_of(id)
		if punya >= int(it["carry_max"]):
			return {"ok": false, "state": "carry_max", "reason": "Batas bawa tercapai (%d)." % int(it["carry_max"])}
	if GameState.fragments < int(it.get("cost", 0)):
		return {"ok": false, "state": "fragment",
			"reason": "Data Fragment kurang (%d)." % int(it.get("cost", 0))}
	return {"ok": true, "state": "buy", "reason": "", "item": it}

func buy(id: String) -> Dictionary:
	var res := check(id)
	if not bool(res["ok"]):
		AudioManager.play_sfx("puzzle_wrong")
		return res
	var it: Dictionary = res["item"]
	GameState.spend_fragments(int(it.get("cost", 0)))
	GameState.memory_crystals -= int(it.get("cost_mc", 0))
	match String(it.get("effect", "")):
		"health_max":
			GameState.add_health_max(int(it.get("value", 1)))
			GameState.health_tier = int(it.get("tier", 1))
		"energy_max":
			GameState.add_energy_max(float(it.get("value", 20)))
			GameState.energy_tier = int(it.get("tier", 1))
		"damage":
			GameState.damage_tier = int(it.get("tier", 1))
		"energy", "heal":
			pass   # konsumsi: masuk stok dulu, dipakai di level lewat tombol 6/7
		"hint":
			GameState.hints_left += 1
	if "max_tier" in it:
		owned[id] = int(it.get("tier", 1))
	elif "carry_max" in it:
		stock[id] = stock_of(id) + 1
	AudioManager.play_sfx("purchase")
	EventBus.market_purchase.emit(id, int(it.get("tier", 1)))
	SaveManager.save_game()
	return {"ok": true, "reason": "Berhasil membeli %s." % String(it.get("nama", id))}

## Pakai satu item konsumsi di dalam level (tombol 6 = heal, 7 = energi).
## Mengembalikan true bila stok terpakai.
func use(id: String) -> bool:
	var it := item(id)
	if it.is_empty() or stock_of(id) <= 0:
		EventBus.message.emit("Stok %s habis." % String(it.get("nama", id)))
		return false
	var eff := String(it.get("effect", ""))
	if eff == "heal" and GameState.health >= GameState.health_max:
		EventBus.message.emit("HP masih penuh - item tidak terpakai.")
		return false
	if eff == "energy" and GameState.energy >= GameState.energy_max - 0.5:
		EventBus.message.emit("Energy masih penuh - item tidak terpakai.")
		return false
	stock[id] = stock_of(id) - 1
	match eff:
		"heal":
			GameState.heal(int(it.get("value", 2)))
			EventBus.message.emit("%s dipakai: +%d HP (sisa %d)." % [String(it.get("nama", id)), int(it.get("value", 2)), stock_of(id)])
		"energy":
			GameState.add_energy(float(it.get("value", 50)))
			EventBus.message.emit("%s dipakai: +%d energy (sisa %d)." % [String(it.get("nama", id)), int(it.get("value", 50)), stock_of(id)])
	AudioManager.play_sfx("pickup")
	SaveManager.save_game()
	return true

func damage_bonus() -> int:
	return GameState.damage_tier