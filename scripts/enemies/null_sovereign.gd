extends CharacterBody2D
## NullSovereign - boss akhir L3 (GDD 3.5): 2 fase, perisai hanya pecah oleh
## Relation Bridge yang valid di arena.

signal defeated

const HOVER_SPEED := 34.0
# jeda antar-voli bola; dulu 2,5 s / 1,9 s terasa terlalu rapat
const SHOOT_CD := 3.6
const SHOOT_CD_FAST := 3.0
const ORB := preload("res://scenes/enemies/null_orb.tscn")

@export var max_hp := 40
@export var damage := 2

var hp := 40
var phase := 1
var shield := true
var _shield_timer := 0.0
## Replay: bos yang sudah pernah dikalahkan tidak menyalakan perisai lagi.
var _shield_enabled := true
var _shoot_timer := SHOOT_CD
var _summon_timer := 6.0
var _dir := 1
var _flip_cd := 0.0
var _blocked_t := 0.0
var _base_y := 0.0
var _placed := false
var _dead := false
var player: Node2D = null
## Diam di titik spawn sampai pemain masuk arena (level_base memanggil activate).
var dormant := true

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var hp_bar: ProgressBar = $HpBar
@onready var shield_fx: Sprite2D = $ShieldFx
@onready var hurtbox: Area2D = $Hurtbox
@onready var origin: Vector2 = global_position

func _ready() -> void:
	add_to_group("boss")
	add_to_group("enemy")
	hp = max_hp
	player = get_tree().get_first_node_in_group("player")
	hp_bar.max_value = max_hp
	hp_bar.value = hp
	hp_bar.visible = false
	if GameState.solved_puzzles.has(RoomManager.current_level + "_BOSS"):
		shield = false
		_shield_enabled = false

func activate() -> void:
	if not dormant:
		return
	dormant = false
	hp_bar.visible = true
	EventBus.message.emit("NULL SOVEREIGN muncul! Perisai hanya pecah oleh relasi yang valid.")

var _bar_shown := false

func _physics_process(delta: float) -> void:
	if _dead or dormant:
		return   # menunggu pemain masuk arena (lihat enemy_base.dormant)
	if not _bar_shown and player != null and is_instance_valid(player):
		if absf(player.global_position.x - global_position.x) < 320.0:
			_bar_shown = true
			EventBus.boss_bar_shown.emit("Null Sovereign", hp, max_hp)
	# level_base memberi posisi SETELAH _ready, jadi titik asal diambil di frame
	# fisika pertama. Kalau diambil di _ready, origin = (0,0): bos melayang ke atas
	# peta dan arah geraknya berbalik tiap frame.
	if not _placed:
		_placed = true
		_base_y = global_position.y
		origin = global_position
	phase = 1 if hp > max_hp * 0.5 else 2
	# mengambang tetap di ketinggian awal; dulu origin.y += ... membuat bos melayang
	# makin tinggi/jauh tiap frame sampai keluar layar dan tak terjangkau serangan.
	position.y = _base_y + sin(Time.get_ticks_msec() / 900.0) * 6.0
	# Dulu bos berpatroli ±90 px di sekitar titik spawn lalu berbalik di sana:
	# kalau spawn dekat tembok ia menempel di dinding dan jadi sasaran tembak
	# jarak jauh. Sekarang ia mengejar posisi pemain (menjaga jarak ~140 px),
	# dan bila benar-benar tertahan tembok ia berbalik dengan jeda 0,8 s agar
	# tidak bergetar di tempat.
	_flip_cd = maxf(_flip_cd - delta, 0.0)
	var ingin := 0
	if player != null and is_instance_valid(player):
		var dxp: float = player.global_position.x - global_position.x
		if absf(dxp) > 140.0:
			ingin = 1 if dxp > 0.0 else -1
	if ingin != 0 and _flip_cd <= 0.0:
		_dir = ingin
	velocity = Vector2(_dir * HOVER_SPEED, 0)
	move_and_slide()
	if absf(get_real_velocity().x) < 4.0:
		_blocked_t += delta
		if _blocked_t > 0.3 and _flip_cd <= 0.0:
			_dir *= -1
			_flip_cd = 0.8
			_blocked_t = 0.0
	else:
		_blocked_t = 0.0

	if shield:
		_shield_timer -= delta
		shield_fx.visible = true
		shield_fx.modulate.a = 0.5 + 0.3 * sin(Time.get_ticks_msec() / 200.0)
		if _check_bridge():
			_break_shield()
	else:
		_shield_timer -= delta
		shield_fx.visible = false
		if _shield_enabled and _shield_timer <= 0.0:
			shield = true
			EventBus.message.emit("Perisai Null Sovereign menyala lagi. Buat link baru!")

	_shoot_timer -= delta
	if _shoot_timer <= 0.0:
		_shoot_timer = SHOOT_CD if phase == 1 else SHOOT_CD_FAST
		# fase 2 tetap 3 bola: kipas 5 bola terlalu sulit dihindari di arena sempit
		_shoot_fan(3)
	if phase == 2:
		_summon_timer -= delta
		if _summon_timer <= 0.0:
			_summon_timer = 6.0
			_summon()

func _check_bridge() -> bool:
	for b in get_tree().get_nodes_in_group("bridge"):
		if is_instance_valid(b) and b.global_position.distance_to(global_position) < 260.0:
			return true
	return false

func _break_shield() -> void:
	shield = false
	_shield_timer = 8.0
	AudioManager.play_sfx("puzzle_correct")
	EventBus.message.emit("Perisai pecah! Serang Null Sovereign selama 8 detik.")

func _shoot_fan(count: int) -> void:
	if player == null or not is_instance_valid(player):
		return
	var base := (player.global_position - global_position).normalized()
	var spread := deg_to_rad(18)
	for i in count:
		var orb := ORB.instantiate()
		orb.global_position = global_position
		var angle := (i - (count - 1) / 2.0) * spread
		orb.direction = base.rotated(angle)
		orb.damage = 1
		orb.owner_group = "boss_orb"
		get_parent().add_child(orb)
	AudioManager.play_sfx("skill")

func _summon() -> void:
	var scn := preload("res://scenes/enemies/orphan_glitch.tscn")
	for i in 2:
		var e := scn.instantiate()
		e.global_position = global_position + Vector2(-40 + i * 80, -40)
		get_parent().add_child(e)
	EventBus.message.emit("Null Sovereign memunculkan Orphan Glitch!")

func take_hit(amount: int, _dir: int = 1) -> void:
	if dormant:
		return   # belum masuk arena: kebal
	if _dead:
		return
	if shield:
		EventBus.message.emit("Perisai menolak serangan. Buat Relation Bridge yang valid dulu.")
		AudioManager.play_sfx("puzzle_wrong")
		return
	hp -= amount
	hp_bar.value = hp
	if _bar_shown:
		EventBus.boss_bar_value.emit(maxi(hp, 0), max_hp)
	AudioManager.play_sfx("hurt")
	sprite.modulate = Color(1, 0.5, 0.6)
	var t := create_tween()
	t.tween_property(sprite, "modulate", Color(1, 1, 1), 0.15)
	if hp <= 0:
		_die()

func _grant_id() -> String:
	var gid := String(get_meta("grant_id", ""))
	return gid if gid != "" else "%s_b_null_sovereign" % RoomManager.current_level

func _die() -> void:
	_dead = true
	if _bar_shown:
		EventBus.boss_bar_hidden.emit()
	# XP hanya sekali per level (replay tidak bisa memfarm bos)
	if GameState.loot_once(_grant_id()):
		GameState.add_xp(300)
	var lvl := RoomManager.current_level
	GameState.solve_puzzle(lvl + "_BOSS", 3, 0)
	# level selesai dihitung di pintu keluar, sama seperti level lain
	defeated.emit("null_sovereign")
	EventBus.boss_defeated.emit("null_sovereign")
	AudioManager.play_sfx("victory")
	EventBus.message.emit("NULL SOVEREIGN hancur. Schema pulih!")
	var t := create_tween()
	t.tween_property(sprite, "modulate", Color(2, 2, 2, 0), 1.0)
	await t.finished
	visible = false
	SaveManager.save_game()

func hit_damage() -> int:
	return damage