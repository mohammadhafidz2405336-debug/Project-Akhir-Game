extends Node
## SkillCaster - pencarian anchor dan pembentukan Relation Bridge (GDD 3.3).

const BRIDGE := preload("res://scenes/skills/bridge.tscn")
const MAX_LINKS := 2
const LINK_RANGE := 200.0

var pending_fk: Node = null
var active_bridges: Array = []

func reset() -> void:
	pending_fk = null
	for b in active_bridges:
		if is_instance_valid(b):
			if b.has_method("release_anchors"):
				b.release_anchors()
			b.queue_free()
	active_bridges.clear()

## Dipanggil player saat tombol 5 ditekan bila ada anchor terdekat.
func toggle(anchor: Node) -> void:
	if anchor == null:
		EventBus.message.emit("Tidak ada anchor dalam jangkauan (maks %d px)." % int(LINK_RANGE))
		return
	if anchor.is_in_group("pk_anchor"):
		_finish_link(anchor)
		return
	if pending_fk == anchor:
		anchor.set_selected(false)
		pending_fk = null
		_sorot_pk("")
		EventBus.message.emit("Anchor FK dilepas.")
		return
	if pending_fk != null and is_instance_valid(pending_fk):
		pending_fk.set_selected(false)
	pending_fk = anchor
	anchor.set_selected(true)
	_sorot_pk(anchor.value_text())
	EventBus.message.emit("FK %s dipilih (biru). Dekati PK Anchor kuning bernilai %s." % [anchor.value_text(), anchor.value_text()])

func _finish_link(pk: Node) -> void:
	if pending_fk == null or not is_instance_valid(pending_fk):
		EventBus.message.emit("Ini PK Anchor (kuning). Tekan 5 dulu di FK Anchor (biru) yang nilainya sama.")
		return
	if pending_fk.global_position.distance_to(pk.global_position) > LINK_RANGE:
		EventBus.message.emit("Jarak anchor terlalu jauh (maks %d px)." % int(LINK_RANGE))
		return
	var ok: bool = pk.accepts(pending_fk.value_text())
	if not ok:
		EventBus.message.emit("Foreign key constraint fails: parent row not found.")
		AudioManager.play_sfx("puzzle_wrong")
		_spawn_orphan(pending_fk.global_position)
		pending_fk.set_selected(false)
		pending_fk = null
		_sorot_pk("")
		return
	if active_bridges.size() >= MAX_LINKS:
		var old = active_bridges.pop_front()
		if is_instance_valid(old):
			old.dissolve()
	var bridge := BRIDGE.instantiate()
	bridge.setup(pending_fk.global_position, pk.global_position, _floor_y())
	bridge.link(pk, pending_fk)
	get_tree().current_scene.add_child(bridge)
	active_bridges.append(bridge)
	AudioManager.play_sfx("bridge")
	EventBus.message.emit("Relasi valid: %s -> %s. Jembatan aktif 20 detik." %
		[pending_fk.value_text(), pk.value_text()])
	pending_fk.set_selected(false)
	pending_fk = null
	_sorot_pk("")
	pk.on_linked()

## Permukaan lantai level (data["ground_row"] * TILE), fallback -1 bila tak diketahui.
func _floor_y() -> float:
	var lvl: Node = get_tree().current_scene
	if lvl != null:
		var d = lvl.get("data")
		if d is Dictionary and d.has("ground_row"):
			return float(d["ground_row"]) * 16.0
	return NAN

func _spawn_orphan(pos: Vector2) -> void:
	var scn := preload("res://scenes/enemies/orphan_glitch.tscn")
	var e := scn.instantiate()
	e.global_position = pos
	get_tree().current_scene.add_child(e)

## Tandai PK yang nilainya cocok dengan FK terpilih (hijau + label "[5] COCOK").
func _sorot_pk(value: String) -> void:
	get_tree().call_group("relation_anchor", "set_compatible", value)

func _process(_delta: float) -> void:
	active_bridges = active_bridges.filter(func(b): return is_instance_valid(b))
