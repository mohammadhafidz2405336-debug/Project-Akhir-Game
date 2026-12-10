extends CharacterBody2D
## Player - Data Explorer. Gerak sesuai GDD 1.4, serangan Data Slash, 3 skill.

const RUN_SPEED := 110.0
const GRAVITY := 800.0
const JUMP_VELOCITY := -260.0
const JUMP_CUT := 0.5
const MAX_FALL_SPEED := 380.0
const COYOTE_TIME := 0.10
const JUMP_BUFFER := 0.10
const HURT_IFRAMES := 1.2
const KNOCKBACK := Vector2(120, -140)
const BASE_DAMAGE := 2
const ATTACK_CD := 0.35
const COMBO_WINDOW := 0.9   # jeda maksimal antar pukulan agar combo tidak putus

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var hurtbox: Area2D = $Hurtbox
@onready var hitbox: Area2D = $AttackPivot/Hitbox
@onready var attack_pivot: Node2D = $AttackPivot
@onready var coyote: Timer = $CoyoteTimer
@onready var jump_buffer: Timer = $JumpBufferTimer
@onready var iframes: Timer = $IFrameTimer
@onready var attack_cd: Timer = $AttackCooldown

var facing := 1
var _dead := false
var _attacking := false
var _can_attack := true
var _hurt_locked := false
var _energy_delay := 0.0
var _spawn_point := Vector2.ZERO
var interacting: Node = null
## Query aktif yang dibaca dari Query Gate (L5); dipakai Query Pulse (4).
var active_query: Dictionary = {}
var query_text := ""
var _vision_on := false
## Ditimpa dari data/characters.json di _ready (lihat GameState.character).
var run_speed := RUN_SPEED
var base_damage := BASE_DAMAGE
## Daftar jurus karakter (data/characters.json): melee = pukul, shot = tembak.
var moves: Array = []
var move_stage := 0         # tahap combo berikutnya (dibaca HUD untuk menyorot kotak)
var _combo_left := 0.0
var _shot_left := 0.0
var _move_bonus := 0

func _ready() -> void:
	add_to_group("player")
	_spawn_point = global_position
	hitbox.monitoring = false
	hitbox.monitorable = false  # hanya "terlihat" saat memukul (kristal PK dll)
	attack_cd.timeout.connect(_on_attack_cooldown_timeout)
	hurtbox.area_entered.connect(_on_hurtbox_area_entered)
	if not EventBus.player_died.is_connected(die):
		EventBus.player_died.connect(die)
	GameState.set_health(GameState.health)
	_apply_character()
	sprite.play("idle")

## Sprite & statistik mengikuti karakter yang dipilih (3 gangster CraftPix).
func _apply_character() -> void:
	var ch := GameState.character_data()
	var path := "res://assets/characters/%s_frames.tres" % GameState.character
	if not ResourceLoader.exists(path):
		return
	sprite.frames = load(path)
	sprite.offset = Vector2(0, -32)   # frame 64x64, kaki di dasar frame
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	run_speed = float(ch.get("speed", RUN_SPEED))
	base_damage = int(ch.get("damage", BASE_DAMAGE))
	moves = ch.get("moves", [])
	move_stage = 0

func _physics_process(delta: float) -> void:
	if _dead:
		return
	var dir := Input.get_axis("move_left", "move_right")
	if not _hurt_locked:
		velocity.x = move_toward(velocity.x, dir * run_speed, 900 * delta)
		if absf(dir) > 0.1:
			facing = signi(int(dir))
			attack_pivot.scale.x = facing
			sprite.flip_h = facing < 0
	if not is_on_floor():
		velocity.y = minf(velocity.y + GRAVITY * delta, MAX_FALL_SPEED)
	if is_on_floor():
		coyote.start(COYOTE_TIME)
	if Input.is_action_just_pressed("jump"):
		jump_buffer.start(JUMP_BUFFER)
	if jump_buffer.time_left > 0.0 and (coyote.time_left > 0.0 or is_on_floor()):
		velocity.y = JUMP_VELOCITY
		jump_buffer.stop()
		coyote.stop()
		AudioManager.play_sfx("jump")
	if Input.is_action_just_released("jump") and velocity.y < 0:
		velocity.y *= JUMP_CUT
	move_and_slide()
	_update_animation(dir)
	# tahan J untuk memukul berulang; K untuk menembak (bila karakter punya)
	if Input.is_action_pressed("attack"):
		_attack()
	if Input.is_action_just_pressed("attack_alt"):
		_shoot()
	_combo_left = maxf(0.0, _combo_left - delta)
	if _combo_left <= 0.0:
		move_stage = 0
	_shot_left = maxf(0.0, _shot_left - delta)
	if Input.is_action_just_pressed("interact"):
		_interact()
	# item konsumsi dari Market (stok, dipakai di dalam level)
	if Input.is_action_just_pressed("use_heal"):
		MarketManager.use("integrity_patch")
	if Input.is_action_just_pressed("use_energy"):
		MarketManager.use("logic_recovery")
	_regen_energy(delta)

func _process(delta: float) -> void:
	if _dead or get_tree().paused:
		_set_vision(false)
		return
	if Input.is_action_just_pressed("skill_1"):
		_cast_scan()
	elif Input.is_action_just_pressed("skill_4"):
		_cast_pulse()
	elif Input.is_action_just_pressed("skill_3"):
		_cast_strike()
	elif Input.is_action_just_pressed("skill_5"):
		_cast_bridge()
	_update_vision(delta)
	# batas bawah level (tinggi peta * 16 + 64 px): dulu 1200 px, pemain melayang
	# 2-3 detik di layar kosong sebelum respawn.
	var batas := 1200.0
	if RoomManager.level_scene != null and RoomManager.level_scene.data is Dictionary:
		batas = float(int(RoomManager.level_scene.data.get("height", 20)) * 16 + 64)
	if global_position.y > batas:
		_fall_off()

## Schema Vision: tahan 2, biaya 4 Energy/detik (GDD 3.3). Memperlihatkan label
## skema dan membuat platform `schema_platform` solid; lepas tombol -> padam.
func _update_vision(delta: float) -> void:
	if not Input.is_action_pressed("skill_2"):
		_set_vision(false)
		return
	if not SkillManager.is_unlocked("vision"):
		if Input.is_action_just_pressed("skill_2"):
			EventBus.message.emit("Skill belum diperoleh.")
		return
	if GameState.energy <= 0.0 or not GameState.spend_energy(4.0 * delta):
		_set_vision(false)
		if Input.is_action_just_pressed("skill_2"):
			EventBus.message.emit("Energy habis untuk Schema Vision.")
		return
	_set_vision(true)

func _set_vision(on: bool) -> void:
	if on == _vision_on:
		return
	_vision_on = on
	get_tree().call_group("schema_reveal", "set_schema_visible", on)
	if on:
		EventBus.message.emit("Schema Vision aktif (4 Energy/detik).")

func _cast_pulse() -> void:
	if not SkillManager.pay("pulse"):
		_skill_denied("pulse")
		return
	_energy_delay = 1.5
	sprite.play("cast")
	var pulse := preload("res://scenes/skills/query_pulse.tscn").instantiate()
	pulse.setup(active_query)
	pulse.global_position = global_position
	get_parent().add_child(pulse)

func _regen_energy(delta: float) -> void:
	_energy_delay = maxf(0.0, _energy_delay - delta)
	if _vision_on:
		# Schema Vision menguras 4/dtk; regen 3/dtk membuatnya nyaris gratis
		_energy_delay = 1.5
		return
	if _energy_delay <= 0.0 and GameState.energy < GameState.energy_max:
		GameState.add_energy(3.0 * GameState.difficulty_regen_mult() * delta)

func _update_animation(dir: float) -> void:
	if _attacking or _hurt_locked:
		return
	if not is_on_floor():
		# ponytail: tidak semua karakter punya animasi jump/fall
		var udara := "fall" if velocity.y > 0 else "jump"
		if sprite.sprite_frames.has_animation(udara):
			sprite.play(udara)
	elif absf(dir) > 0.1:
		sprite.play("run")
	else:
		sprite.play("idle")

## ---------- serangan ----------
## Jurus pukul aktif: untuk karakter berkombo (g2) bergilir Jab -> Hook -> Uppercut.
func melee_moves() -> Array:
	return moves.filter(func(m): return String(m.get("kind", "melee")) == "melee")

func current_move() -> Dictionary:
	var mm := melee_moves()
	return mm[move_stage % mm.size()] if not mm.is_empty() else {}

func _attack() -> void:
	if not _can_attack or _hurt_locked or _dead:
		return
	var mv := current_move()
	_move_bonus = int(mv.get("bonus", 0))
	var reach := float(mv.get("reach", 1.0))
	hitbox.scale = Vector2(reach, reach)
	_can_attack = false
	_attacking = true
	sprite.play("attack")
	attack_cd.start(float(mv.get("cd", ATTACK_CD)))
	var mm := melee_moves()
	if mm.size() > 1:
		move_stage = (move_stage + 1) % mm.size()
		_combo_left = COMBO_WINDOW
	AudioManager.play_sfx("attack")
	hitbox.monitoring = true
	hitbox.monitorable = true
	# cek overlap setelah physics frame: body_entered tidak andal untuk musuh
	# yang sudah menempel (edge-triggered), jadi pukul langsung saat jendela aktif
	# Level bisa berganti di tengah jendela ini (mati/keluar); node lalu keluar
	# dari tree, get_tree() == null, dan area2d menolak get_overlapping_*.
	var tree := get_tree()
	await tree.physics_frame
	await tree.physics_frame
	if not is_inside_tree():
		_attacking = false
		return
	if is_instance_valid(hitbox):
		var targets: Array = []
		for b in hitbox.get_overlapping_bodies():
			if b.has_method("take_hit") and not targets.has(b):
				targets.append(b)
		for a in hitbox.get_overlapping_areas():
			var t: Node = a if a.has_method("take_hit") else a.get_parent()
			if t != null and t.has_method("take_hit") and not targets.has(t):
				targets.append(t)
		for t in targets:
			t.take_hit(_hit_damage(), facing)
	await tree.create_timer(0.08).timeout
	if not is_inside_tree():
		return
	if is_instance_valid(hitbox):
		hitbox.monitoring = false
		hitbox.monitorable = false
	_attacking = false

## Timer yang aman dipakai dari coroutine: level bisa berganti saat menunggu,
## sehingga get_tree() jadi null ("create_timer on a null value").
func _wait(sec: float) -> void:
	var t := get_tree()
	if t != null:
		await t.create_timer(sec).timeout

func damage_amount() -> int:
	# MarketManager.damage_bonus() sudah mengembalikan GameState.damage_tier;
	# menambahkannya lagi membuat upgrade damage dihitung dua kali.
	return base_damage + MarketManager.damage_bonus()

## Damage pukulan aktif = damage dasar + bonus jurus (combo g2 makin sakit).
func _hit_damage() -> int:
	return damage_amount() + _move_bonus

## Tembakan (K). Karakter tanpa jurus shot diberi tahu, bukan diam saja.
func _shoot() -> void:
	if _dead or _hurt_locked:
		return
	var mv: Dictionary = {}
	for m in moves:
		if String(m.get("kind", "")) == "shot":
			mv = m
	if mv.is_empty():
		EventBus.message.emit("Karakter ini tidak punya tembakan - andalkan combo J.")
		return
	if _shot_left > 0.0:
		return
	_shot_left = float(mv.get("cd", 0.6))
	_attacking = true
	sprite.play("cast")
	AudioManager.play_sfx("attack")
	var s := preload("res://scenes/skills/shot.tscn").instantiate()
	s.setup(facing, damage_amount() + int(mv.get("bonus", 0)), float(mv.get("speed", 340.0)))
	s.global_position = global_position + Vector2(14 * facing, -18)
	get_parent().add_child(s)
	await _wait(0.25)
	if is_inside_tree():
		_attacking = false

func _on_attack_cooldown_timeout() -> void:
	_can_attack = true

func _on_hitbox_area_entered(area: Area2D) -> void:
	if area.has_method("take_hit"):
		area.take_hit(_hit_damage(), facing)
	elif area.get_parent() != null and area.get_parent().has_method("take_hit"):
		area.get_parent().take_hit(_hit_damage(), facing)

func _on_hitbox_body_entered(body: Node2D) -> void:
	if body.has_method("take_hit"):
		body.take_hit(_hit_damage(), facing)

## ---------- menerima damage ----------
func _on_hurtbox_area_entered(area: Area2D) -> void:
	if iframes.time_left > 0.0 or _dead:
		return
	if area.has_method("hit_damage"):
		hurt(area.hit_damage(), area.global_position)

func hurt(amount: int, from: Vector2) -> void:
	if iframes.time_left > 0.0 or _dead:
		return
	GameState.damage(maxi(1, amount))
	if _dead:
		return   # HP habis: die() sudah memutar animasi mati, jangan ditimpa "hurt"
	iframes.start(HURT_IFRAMES)
	sprite.play("hurt")
	AudioManager.play_sfx("hurt")
	_hurt_locked = true
	var kb := KNOCKBACK
	kb.x = KNOCKBACK.x * (-1.0 if from.x > global_position.x else 1.0)
	velocity = kb
	_flash()
	await _wait(0.25)
	# jangan menimpa animasi mati bila HP habis saat terluka
	if is_inside_tree() and not _dead:
		_hurt_locked = false
		sprite.play("idle")

func _flash() -> void:
	sprite.modulate = Color(1, 0.5, 0.5)
	var t := create_tween()
	t.tween_property(sprite, "modulate", Color(1, 1, 1, 1), 0.3)

## ---------- interact ----------
func _interact() -> void:
	if interacting != null and is_instance_valid(interacting) and interacting.has_method("interact"):
		interacting.interact(self)

## ---------- skill ----------
func _cast_scan() -> void:
	if not SkillManager.pay("scan"):
		_skill_denied("scan")
		return
	_energy_delay = 1.5
	sprite.play("cast")
	var wave := preload("res://scenes/skills/scan_wave.tscn").instantiate()
	wave.global_position = global_position
	get_parent().add_child(wave)

func _cast_strike() -> void:
	if not SkillManager.pay("strike"):
		_skill_denied("strike")
		return
	_energy_delay = 1.5
	sprite.play("attack")
	var strike := preload("res://scenes/skills/unique_strike.tscn").instantiate()
	strike.setup(facing, damage_amount() * 2)
	strike.global_position = global_position + Vector2(16 * facing, -4)
	get_parent().add_child(strike)
	velocity.x = 80.0 * facing

func _cast_bridge() -> void:
	var range_px: float = $SkillCaster.LINK_RANGE
	var pending: Node = $SkillCaster.pending_fk
	if pending != null and not is_instance_valid(pending):
		pending = null

	var fk := _nearest_anchor("fk_anchor", range_px)
	var pk := _nearest_anchor("pk_anchor", range_px, pending)

	# 1) pindah FK (gratis) bila PK pasangan tidak ada di dekat sini dan FK lain
	#    lebih dekat: tanpa ini pemain terkunci di FK yang salah ("FK 2 terus").
	if fk != null and fk != pending and pk == null:
		var closer: bool = pending == null \
			or global_position.distance_to(fk.global_position) < global_position.distance_to(pending.global_position)
		if closer:
			$SkillCaster.toggle(fk)
			return

	# 2) FK sudah dipilih: bentuk link bila ada PK pasangan dalam jangkauan
	if pending != null:
		if pk != null:
			if SkillManager.pay("bridge"):
				_energy_delay = 1.5
				$SkillCaster.toggle(pk)
			else:
				_skill_denied("bridge")
			return
		EventBus.message.emit("Belum ada PK Anchor bernilai %s dalam jangkauan (maks %d px)." % [
			pending.value_text(), int(range_px)])
		return

	# 3) belum ada FK terpilih
	if fk != null:
		$SkillCaster.toggle(fk)
		return
	EventBus.message.emit("Tidak ada anchor dalam jangkauan (maks %d px)." % int(range_px))

## Anchor terdekat dalam jangkauan; bila `pending` diberikan, hanya PK yang
## nilainya cocok (anchor bertumpuk membuat PK di atas tak pernah "terdekat").
func _nearest_anchor(group: String, max_dist: float, pending: Node = null) -> Node:
	var best := max_dist
	var found: Node = null
	for a in get_tree().get_nodes_in_group(group):
		if not a.has_method("is_selectable") or not a.is_selectable():
			continue
		if pending != null and not a.accepts(pending.value_text()):
			continue
		var d: float = global_position.distance_to(a.global_position)
		if d < best:
			best = d
			found = a
	return found

func _skill_denied(id: String) -> void:
	if not SkillManager.is_unlocked(id):
		EventBus.message.emit("Skill belum diperoleh.")
	elif SkillManager.cooldown_left(id) > 0.0:
		EventBus.message.emit("Skill masih cooldown.")
	else:
		EventBus.message.emit("Energy tidak cukup.")

## ---------- kematian ----------
func _fall_off() -> void:
	GameState.damage(1)
	if GameState.health > 0:
		global_position = RoomManager.last_checkpoint if RoomManager.last_checkpoint != Vector2.ZERO else _spawn_point
		velocity = Vector2.ZERO
	elif not _dead:
		die()

func die() -> void:
	if _dead:
		return
	_dead = true
	hitbox.monitoring = false
	hurtbox.set_deferred("monitoring", false)
	velocity = Vector2.ZERO
	_attacking = false
	sprite.play("death")
	AudioManager.play_sfx("death")
	EventBus.message.emit("HP habis - sesi berakhir.")
	# tunggu animasi mati benar-benar selesai (jangan langsung pindah layar)
	var dur := 1.2
	var sf := sprite.sprite_frames
	if sf != null and sf.has_animation("death"):
		dur = sf.get_frame_count("death") / maxf(1.0, sf.get_animation_speed("death")) + 0.45
	await _wait(dur)
	RoomManager.goto_end_session(false, "dead")

func on_player_died() -> void:
	die()

func set_checkpoint(pos: Vector2) -> void:
	_spawn_point = pos
	RoomManager.set_checkpoint(RoomManager.current_level, pos)
