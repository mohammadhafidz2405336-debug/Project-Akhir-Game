extends CharacterBody2D
## EnemyBase - musuh umum (GDD 3.5). Perilaku dipilih lewat export `behavior`.
## patrol  : jalan kiri-kanan, balik di tepi/dinding
## hop     : patrol + lompat kecil tiap 2 detik
## chase   : mengejar pemain perlahan
## charge  : menerjang bolak-balik (Guardian)

signal died(kind: String, pos: Vector2)

const GRAVITY := 800.0

@export var kind := "glitch_blob"
@export var max_hp := 3
@export var damage := 1
@export var speed := 30.0
@export var behavior := "patrol"
@export var is_guardian := false
@export var is_boss := false
@export var drop_key := ""
@export var split_on_death := false
@export var xp_reward := 3

var hp := 3
var facing := -1
var player: Node2D = null
var _dead := false
var _hop_timer := 0.0
var _stun := 0.0
var _summoned := 0
var _hit_cd := 0.0
var arena_left := -1e9  # batas kiri arena guardian (diisi level_base dari gate)
var arena_right := 1e9  # batas kanan arena guardian (pintu keluar)
## Bos/guardian diam di titik spawn sampai pemain masuk arena (gerbang tertutup).
## Tanpa ini, setelah pemain mati level dimuat ulang dan bos berjalan sendiri ke
## gerbang, sehingga bisa ditembak dari luar arena sebelum pertarungan dimulai.
var dormant := false

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var hurtbox: Area2D = $Hurtbox
@onready var hitbox: Area2D = $Hitbox
@onready var wall_ray: RayCast2D = $WallRay
@onready var ledge_ray: RayCast2D = $LedgeRay
@onready var hp_bar: ProgressBar = $HpBar
@onready var shape_node: CollisionShape2D = $CollisionShape2D

## Tabel varian: frame, hp, damage, speed, perilaku, ukuran collision.
const VARIANTS := {
	"glitch_blob": ["res://assets/sprites/enemies/glitch_blob_frames.tres", 3, 1, 30.0, "patrol", Vector2(12, 12)],
	"duplicate_slime": ["res://assets/sprites/enemies/duplicate_slime_frames.tres", 4, 1, 26.0, "hop", Vector2(12, 12)],
	"orphan_glitch": ["res://assets/sprites/enemies/orphan_glitch_frames.tres", 2, 1, 50.0, "chase", Vector2(12, 12)],
	"duplicate_golem": ["res://assets/sprites/enemies/duplicate_golem_frames.tres", 20, 1, 40.0, "charge", Vector2(20, 26)],
	"composite_warden": ["res://assets/sprites/enemies/composite_warden_frames.tres", 25, 1, 18.0, "patrol", Vector2(20, 26)],
	# --- tiga bos dari pack CraftPix "Free Bosses Pixel Art Sprite Sheet Pack" ---
	"boss_keywarden": ["res://assets/bosses/b1_frames.tres", 40, 2, 38.0, "charge", Vector2(26, 40)],
	"boss_broker": ["res://assets/bosses/b2_frames.tres", 52, 2, 30.0, "shoot", Vector2(24, 36)],
	"boss_custodian": ["res://assets/bosses/b3_frames.tres", 66, 2, 44.0, "charge", Vector2(22, 40)],
	# golem batu: mendekat lalu menghantam tanah (gelombang kejut merambat di lantai)
	"boss_golem": ["res://assets/bosses/golem_frames.tres", 48, 2, 34.0, "slam", Vector2(34, 48)],
	# Demon Slime (pack boss_demon_slime_FREE): sapuan tangan + ludah lendir
	"boss_demon_slime": ["res://assets/bosses/demon_frames.tres", 56, 2, 40.0, "cleave", Vector2(30, 44)],
	# Minotaur (pack mino_v1.1_free): terjang lalu hantam tanah
	"boss_mino": ["res://assets/bosses/mino_frames.tres", 70, 2, 30.0, "slam", Vector2(34, 48)],
}

## Bos punya frame 72x72: sprite digeser supaya kaki tetap menempel di lantai.
const BOSS_KINDS := ["boss_keywarden", "boss_broker", "boss_custodian", "boss_golem",
	"boss_demon_slime", "boss_mino"]

## Nama yang tampil di bar HP bos.
const NAMA := {
	"duplicate_golem": "Duplicate Golem", "composite_warden": "Composite Warden",
	"boss_keywarden": "Key Warden", "boss_broker": "Broker Data", "boss_custodian": "Custodian",
	"boss_golem": "Golem Batu", "boss_demon_slime": "Demon Slime", "boss_mino": "Minotaur",
}

func _apply_variant() -> void:
	if not VARIANTS.has(kind):
		return
	var v: Array = VARIANTS[kind]
	# ponytail: kalau .tres belum ter-import (mis. aset baru dibuka tanpa editor),
	# frame dirakit langsung dari PNG. Jalur normal tetap load().
	var frames = load(v[0])
	if frames == null and kind == "boss_golem":
		frames = _frames_dari_png("res://assets/bosses/golem")
	if frames != null:
		sprite.sprite_frames = frames
	max_hp = int(v[1])
	damage = int(v[2])
	speed = float(v[3])
	behavior = String(v[4])
	var rect := RectangleShape2D.new()
	rect.size = v[5]
	shape_node.shape = rect
	shape_node.position = Vector2(0, -float(v[5].y) * 0.5)
	is_guardian = is_guardian or kind in ["duplicate_golem", "composite_warden"] or kind in BOSS_KINDS
	if kind in BOSS_KINDS:
		# Frame bos lama 72x72, golem 90x64, demon/mino 288x160. Yang 288 diperkecil
		# 0.5 supaya tetap tajam: zoom kamera 2 x 0.5 = 1 piksel aset = 1 piksel layar.
		match kind:
			"boss_golem":
				sprite.offset = Vector2(0, -32)
			"boss_demon_slime":
				sprite.offset = Vector2(0, -79)
				sprite.scale = Vector2(0.5, 0.5)
			"boss_mino":
				sprite.offset = Vector2(0, -80)
				sprite.scale = Vector2(0.5, 0.5)
			_:
				sprite.offset = Vector2(0, -36)
	if kind == "duplicate_slime":
		split_on_death = true
	if is_guardian:
		xp_reward = 150
		if behavior == "patrol":
			behavior = "charge"  # boss harus mendekat, bukan patroli di sudut

## Rakit SpriteFrames langsung dari PNG (cadangan bila .tres belum ter-import).
func _frames_dari_png(dir: String) -> SpriteFrames:
	const SPEC := {"idle": [8, true, 6.0], "walk": [10, true, 8.0], "attack": [11, false, 11.0],
		"hurt": [4, false, 10.0], "die": [13, false, 8.0]}
	const FW := 90
	const FH := 64
	var sf := SpriteFrames.new()
	sf.remove_animation("default")
	for anim in SPEC:
		var path := ProjectSettings.globalize_path("%s/%s.png" % [dir, anim])
		var img := Image.load_from_file(path)
		if img == null:
			continue
		var tex := ImageTexture.create_from_image(img)
		sf.add_animation(anim)
		sf.set_animation_loop(anim, SPEC[anim][1])
		sf.set_animation_speed(anim, SPEC[anim][2])
		for k in int(SPEC[anim][0]):
			var at := AtlasTexture.new()
			at.atlas = tex
			at.region = Rect2(k * FW, 0, FW, FH)
			sf.add_frame(anim, at)
	return sf

## Bar HP bos di atas layar: muncul saat pemain mendekat, hilang saat bos mati.
var _bar_shown := false

func _bar_tick() -> void:
	if _bar_shown or _dead or dormant or not (is_guardian or is_boss):
		return
	if player == null or not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player")
		return
	if absf(player.global_position.x - global_position.x) < 320.0:
		_bar_shown = true
		EventBus.boss_bar_shown.emit(NAMA.get(kind, "Boss"), hp, max_hp)

func _ready() -> void:
	add_to_group("enemy")
	_apply_variant()
	if is_guardian:
		add_to_group("guardian")
	if kind == "composite_warden":
		add_to_group("warden")
	hp = max_hp
	player = get_tree().get_first_node_in_group("player")
	if hp_bar != null:
		hp_bar.max_value = max_hp
		hp_bar.value = hp
		hp_bar.visible = not (is_guardian or is_boss)
	if is_guardian or is_boss:
		dormant = true   # menunggu pemain masuk arena (level_base memanggil activate)
	sprite.play("idle")

func _physics_process(delta: float) -> void:
	if _dead:
		return
	if dormant:
		# diam di tempat sampai arena dimulai; tetap jatuh ke lantai bila di udara
		velocity.x = 0.0
		if not is_on_floor():
			velocity.y = minf(velocity.y + GRAVITY * delta, 380.0)
		else:
			velocity.y = 0.0
		move_and_slide()
		_animate()
		return
	if not is_on_floor():
		velocity.y = minf(velocity.y + GRAVITY * delta, 380.0)
	if _stun > 0.0:
		_stun -= delta
		velocity.x = move_toward(velocity.x, 0.0, 400 * delta)
		move_and_slide()
		return
	match behavior:
		"patrol": _do_patrol()
		"hop": _do_hop(delta)
		"chase": _do_chase()
		"charge": _do_charge()
		"shoot": _do_shoot(delta)
		"slam": _do_slam(delta)
		"cleave": _do_cleave(delta)
	move_and_slide()
	_clamp_arena()
	_unstuck(delta)
	_animate()
	_bar_tick()
	if behavior != "chase":
		_turn_at_edges()
	_touch_damage()

## Guardian/bos tidak boleh keluar ruangannya sendiri: dulu bos "shoot" hanya
## mengejar tanpa batas, jadi bisa jalan ke seluruh level dan jatuh ke jurang.
## Dipanggil level_base saat pemain melewati gerbang arena.
func activate() -> void:
	if not dormant:
		return
	dormant = false
	if hp_bar != null:
		hp_bar.visible = true

func _clamp_arena() -> void:
	if arena_left <= -1e8:
		return
	var lo := arena_left + 24.0
	var hi := arena_right - 24.0
	if global_position.x < lo:
		global_position.x = lo
		velocity.x = maxf(velocity.x, 0.0)
	elif global_position.x > hi:
		global_position.x = hi
		velocity.x = minf(velocity.x, 0.0)

## ---------- anti-tersangkut (bos & guardian) ----------
## Dulu bos hanya mendorong tembok: satu tanjakan 1 tile atau sudut arena sudah
## cukup membuatnya diam sampai mati, sehingga pemain bisa menembak dari jauh.
var _stuck_t := 0.0
var _last_x := 0.0
var _hop_cd := 0.0

func _unstuck(delta: float) -> void:
	if not (is_guardian or is_boss) or _dead or not is_on_floor():
		return
	# jangan menyela animasi serangan / terjangan yang sedang berjalan
	if _slam_t > 0.0 or _cl_t > 0.0 or _dash_t > 0.0:
		return
	if player == null or not is_instance_valid(player):
		return
	if absf(player.global_position.x - global_position.x) < 40.0:
		return
	_hop_cd = maxf(_hop_cd - delta, 0.0)
	if is_on_wall():
		_hop_over()          # tembok/tiang di depan: lompati
		return
	var dx := absf(global_position.x - _last_x)
	_last_x = global_position.x
	if dx < 0.4:
		_stuck_t += delta    # menjejak tapi tidak maju: tanjakan 1 tile / sudut
		if _stuck_t > 0.35:
			_stuck_t = 0.0
			_hop_over()
	else:
		_stuck_t = 0.0

func _hop_over() -> void:
	if _hop_cd > 0.0:
		return
	_hop_cd = 0.7
	velocity.y = -240.0

## Bos penembak: mengejar seperti chase, lalu menembak satu bola tiap 2,4 s.
var _shoot_cd := 1.5
const ORB := preload("res://scenes/enemies/null_orb.tscn")

func _do_shoot(delta: float) -> void:
	_do_chase()
	_shoot_cd -= delta
	if _shoot_cd > 0.0:
		return
	_shoot_cd = 2.4
	var p := get_tree().get_first_node_in_group("player")
	if p == null:
		return
	var orb := ORB.instantiate()
	orb.global_position = global_position + Vector2(0, -20)
	orb.direction = (p.global_position - orb.global_position).normalized()
	orb.damage = 1
	get_parent().add_child(orb)
	AudioManager.play_sfx("skill")

## Golem: kejar pemain, lalu hantam tanah. Pukulan mengenai pemain di depan dan
## mengirim gelombang kejut yang merambat di lantai.
const SLAM_TIME := 0.95     # total animasi serangan
const SLAM_HIT_AT := 0.64   # frame ke-7 dari 11 (tangan paling maju)
var _slam_t := 0.0
var _slam_hit := false
var _slam_cd := 0.0
var _dash_t := 0.0
var _dash_cd := 0.4

func _do_slam(delta: float) -> void:
	if _slam_t > 0.0:
		_slam_t -= delta
		velocity.x = 0.0
		if not _slam_hit and _slam_t <= SLAM_TIME - SLAM_HIT_AT:
			_slam_hit = true
			_slam_strike()
		return
	if _dash_t > 0.0:
		_dash_t -= delta
		velocity.x = facing * 240.0
		return
	_dash_cd = maxf(_dash_cd - delta, 0.0)
	_slam_cd -= delta
	_do_chase()
	if not is_on_floor() or player == null or not is_instance_valid(player):
		return
	var d: Vector2 = player.global_position - global_position
	# Minotaur menerjang dulu dari jarak sedang, baru menghantam.
	if kind == "boss_mino" and _dash_cd <= 0.0 and absf(d.x) > 80.0 and absf(d.x) < 300.0:
		_dash_t = 0.45
		_dash_cd = 4.0
		facing = 1 if d.x > 0.0 else -1
		sprite.flip_h = facing < 0
		return
	if _slam_cd > 0.0:
		return
	if absf(d.x) < 92.0 and absf(d.y) < 64.0:
		_slam_t = SLAM_TIME
		_slam_hit = false
		_slam_cd = 2.4
		facing = 1 if d.x > 0.0 else -1
		sprite.flip_h = facing < 0
		sprite.play("attack")

func _slam_strike() -> void:
	AudioManager.play_sfx("attack")
	var p := get_tree().get_first_node_in_group("player")
	if p != null and is_instance_valid(p) and p.has_method("hurt"):
		var d: Vector2 = p.global_position - global_position
		if absf(d.x) < 78.0 and absf(d.y) < 60.0:
			p.hurt(damage, global_position)
	var wave: Node = load("res://scripts/enemies/shockwave.gd").new()
	get_parent().add_child(wave)
	wave.global_position = global_position + Vector2(facing * 20.0, 0.0)
	wave.dir = facing
	wave.damage = damage

func _animate() -> void:
	if _slam_t > 0.0 or _cl_t > 0.0:
		return
	var want := "walk" if absf(velocity.x) > 1.0 else "idle"
	if sprite.sprite_frames != null and sprite.sprite_frames.has_animation(want) and sprite.animation != want:
		sprite.play(want)

## Demon Slime: kejar, sapu dengan tangan bila dekat, dan ludah gumpalan lendir
## ke arah pemain saat masih berjarak.
const CLEAVE_TIME := 1.25    # 15 frame @12 fps
const CLEAVE_HIT_AT := 0.78  # frame ke-9 (tangan paling jauh)
var _cl_t := 0.0
var _cl_hit := false
var _cl_cd := 0.0
var _spit_cd := 2.4

func _do_cleave(delta: float) -> void:
	if _cl_t > 0.0:
		_cl_t -= delta
		velocity.x = 0.0
		if not _cl_hit and _cl_t <= CLEAVE_TIME - CLEAVE_HIT_AT:
			_cl_hit = true
			_cleave_strike()
		return
	_cl_cd -= delta
	_spit_cd -= delta
	_do_chase()
	if player == null or not is_instance_valid(player):
		return
	var d: Vector2 = player.global_position - global_position
	if _spit_cd <= 0.0 and absf(d.x) > 90.0 and absf(d.x) < 330.0 and absf(d.y) < 90.0:
		_spit_cd = 2.4
		var orb := ORB.instantiate()
		orb.global_position = global_position + Vector2(0, -26)
		orb.direction = (player.global_position - orb.global_position).normalized()
		orb.damage = 1
		get_parent().add_child(orb)
		AudioManager.play_sfx("skill")
	if _cl_cd <= 0.0 and absf(d.x) < 84.0 and absf(d.y) < 70.0:
		_cl_t = CLEAVE_TIME
		_cl_hit = false
		_cl_cd = 2.2
		facing = 1 if d.x > 0.0 else -1
		sprite.flip_h = facing < 0
		sprite.play("attack")

func _cleave_strike() -> void:
	AudioManager.play_sfx("attack")
	var p := get_tree().get_first_node_in_group("player")
	if p != null and is_instance_valid(p) and p.has_method("hurt"):
		var d: Vector2 = p.global_position - global_position
		if absf(d.x) < 96.0 and absf(d.y) < 70.0:
			p.hurt(damage, global_position)

func _do_patrol() -> void:
	velocity.x = facing * speed

func _do_hop(delta: float) -> void:
	_do_patrol()
	_hop_timer -= delta
	if _hop_timer <= 0.0 and is_on_floor():
		velocity.y = -180.0
		_hop_timer = 2.0

func _do_chase() -> void:
	if player == null or not is_instance_valid(player):
		velocity.x = 0.0
		return
	var d := player.global_position - global_position
	velocity.x = signf(d.x) * speed if absf(d.x) > 8.0 else 0.0
	facing = 1 if d.x > 0 else -1
	# sprite harus ikut arah gerak: dulu hanya flip saat dash/slam, jadi Minotaur
	# menghadap kanan terus walau mengejar pemain di kiri.
	if sprite != null:
		sprite.flip_h = facing < 0

func _do_charge() -> void:
	# Guardian bertarung di dalam arena: tidak keluar lewat gate dan tidak
	# berdiri di pintu masuk, tapi tetap mengejar player yang sudah masuk.
	var in_arena := is_instance_valid(player) and player.global_position.x > arena_left
	if arena_left > -1e8 and global_position.x < arena_left + 48.0:
		facing = 1
		velocity.x = speed
	elif in_arena:
		_do_chase()
	else:
		velocity.x = 0.0
	sprite.flip_h = facing < 0

func _turn_at_edges() -> void:
	sprite.flip_h = facing < 0
	if is_on_floor() and not ledge_ray.is_colliding():
		facing *= -1
	elif wall_ray.is_colliding():
		facing *= -1

## ---------- damage masuk ----------
## Damage kontak: polling overlap tiap frame, karena sinyal Area2D.area_entered
## tidak andal untuk dua body yang sudah saling menempel sejak spawn.
func _touch_damage() -> void:
	_hit_cd -= get_physics_process_delta_time()
	if _hit_cd > 0.0:
		return
	for a in hitbox.get_overlapping_areas():
		var t: Node = a if a.has_method("hurt") else a.get_parent()
		if t != null and t != self and t.has_method("hurt"):
			t.hurt(damage, global_position)
			_hit_cd = 0.8
			return

func take_hit(amount: int, _dir: int = 1) -> void:
	if _dead or dormant:
		return   # belum masuk arena: kebal, supaya tidak bisa ditembak dari luar gerbang
	hp -= amount
	if hp_bar != null:
		hp_bar.value = hp
	if _bar_shown:
		EventBus.boss_bar_value.emit(maxi(hp, 0), max_hp)
	AudioManager.play_sfx("hurt")
	_flash()
	if hp <= 0:
		_die()
		return
	if is_guardian and hp <= max_hp * 0.75 * (_summoned + 1) and _summoned < 3:
		call_deferred("_summon_minion")

func _flash() -> void:
	sprite.modulate = Color(1, 0.4, 0.4)
	var t := create_tween()
	t.tween_property(sprite, "modulate", Color(1, 1, 1, 1), 0.18)

## Minion mengikuti level bos, bukan selalu mob level 1.
const SUMMONS := {
	"duplicate_golem": ["glitch_blob", "Duplicate Golem"],
	"composite_warden": ["duplicate_slime", "Composite Warden"],
	"null_sovereign": ["orphan_glitch", "Null Sovereign"],
}

func _summon_minion() -> void:
	_summoned += 1
	var entry: Array = SUMMONS.get(kind, ["glitch_blob", "Musuh"])
	var scn: PackedScene = load("res://scenes/enemies/%s.tscn" % entry[0])
	var e: Node = scn.instantiate()
	e.global_position = global_position + Vector2(-28, -8)
	get_parent().add_child(e)
	EventBus.message.emit("%s memanggil minion!" % entry[1])

## id deterministik dari level (diisi level_base) supaya hadiah tidak bisa diulang.
func _grant_id() -> String:
	var gid := String(get_meta("grant_id", ""))
	if gid != "":
		return gid
	# minion hasil split tidak membawa meta: pakai posisi spawn (stabil per titik)
	return "%s_%d_%d" % [kind, int(global_position.x), int(global_position.y)]

func _die() -> void:
	_dead = true
	if _bar_shown:
		EventBus.boss_bar_hidden.emit()
	died.emit(kind, global_position)
	# Hadiah (XP + loot) hanya sekali per musuh per level: replay tidak bisa memfarm.
	var sekali := GameState.loot_once(_grant_id())
	if sekali:
		GameState.add_xp(xp_reward)
	# deferred: take_hit bisa terpanggil dari callback fisika (area_entered)
	if sekali:
		call_deferred("_drop_loot")
	if split_on_death:
		call_deferred("_split")
	AudioManager.play_sfx("death")
	if sprite.sprite_frames != null and sprite.sprite_frames.has_animation("die"):
		sprite.play("die")
		await sprite.animation_finished
		var t0 := create_tween()
		t0.tween_property(sprite, "modulate", Color(1, 1, 1, 0), 0.2)
		await t0.finished
		queue_free()
		return
	var t := create_tween()
	t.tween_property(sprite, "modulate", Color(1, 1, 1, 0), 0.25)
	await t.finished
	queue_free()

## Posisi loot yang dijamin tidak berada di dalam tile/platform solid. Dulu drop
## memakai global_position mentah, jadi di L2 fragment muncul di dalam kolisi
## platform dan tidak bisa diambil.
func _loot_pos(off: Vector2) -> Vector2:
	var pos := global_position + off
	var space := get_world_2d().direct_space_state
	for i in 8:
		var q := PhysicsPointQueryParameters2D.new()
		q.position = pos + Vector2(0, -6)
		q.collision_mask = 1          # tile/platform solid
		q.collide_with_bodies = true
		if space.intersect_point(q, 1).is_empty():
			return pos
		pos.y -= 8.0
	return pos

func _drop_loot() -> void:
	var scn := preload("res://scenes/items/pickup.tscn")
	var n := randi_range(2, 4)
	for i in n:
		var p := scn.instantiate()
		p.kind = "fragment"
		p.collectible_id = ""
		p.amount = 1
		p.global_position = _loot_pos(Vector2(randf_range(-10, 10), -2))
		get_parent().add_child(p)
	if randf() < 0.25:
		var e := scn.instantiate()
		e.kind = "energy_cell"
		e.collectible_id = ""
		e.global_position = _loot_pos(Vector2(randf_range(-6, 6), -2))
		get_parent().add_child(e)
	if drop_key != "":
		var k := scn.instantiate()
		k.kind = "schema_key"
		k.collectible_id = drop_key
		k.global_position = _loot_pos(Vector2(0, -2))
		get_parent().add_child(k)
	if is_guardian:
		var c := scn.instantiate()
		c.kind = "logic_core"
		c.collectible_id = ""
		c.global_position = global_position + Vector2(12, -8)
		get_parent().add_child(c)

func _split() -> void:
	var scn: PackedScene = load("res://scenes/enemies/duplicate_slime.tscn")
	for i in 2:
		var e: Node = scn.instantiate()
		e.global_position = global_position + Vector2(-14 + i * 28, -4)
		get_parent().add_child(e)
		# set SETELAH add_child: _ready() -> _apply_variant() menimpa nilai ini
		e.max_hp = 1
		e.hp = 1
		e.speed = 42.0
		e.split_on_death = false
		e.xp_reward = 0

func stun(seconds: float) -> void:
	_stun = seconds
	sprite.modulate = Color(0.6, 0.8, 1.0)

func hit_damage() -> int:
	return damage
