extends Control
## MainMenu - Start Screen (GDD 2.2 W2-10). Menjalankan autotest bila dipanggil
## dengan `-- --autotest` (bukti uji otomatis, lihat scripts/_dev/autotest.gd).

@onready var play_btn: Button = $Box/Play
@onready var cont_btn: Button = $Box/Continue
@onready var select_btn: Button = $Box/LevelSelect
@onready var about_btn: Button = $Box/About
@onready var quit_btn: Button = $Box/Quit

func _ready() -> void:
	get_tree().paused = false
	AudioManager.play_music("menu")
	play_btn.pressed.connect(_on_play)
	cont_btn.pressed.connect(_on_continue)
	select_btn.pressed.connect(_on_level_select)
	about_btn.pressed.connect(_go.bind(func(): get_tree().change_scene_to_file("res://scenes/ui/about.tscn")))
	quit_btn.pressed.connect(func(): get_tree().quit())
	quit_btn.visible = not OS.has_feature("web")   # tombol Quit tak berfungsi di browser
	cont_btn.disabled = not SaveManager.has_save()
	# "Pilih Level" tanpa progres tersimpan = state kosong; dulu itu menimpa save lama
	# begitu level dimuat. Tombolnya butuh save, dan memuatnya dulu sebelum pindah.
	select_btn.disabled = not SaveManager.has_save()
	select_btn.tooltip_text = "Mulai Game Baru dulu" if select_btn.disabled else "Pilih level dari progres tersimpan"
	cont_btn.tooltip_text = "Tidak ada progres tersimpan" if cont_btn.disabled else "Lanjutkan dari checkpoint terakhir"
	play_btn.grab_focus()
	# build stamp dihapus: tidak informatif bagi pemain
	var args := OS.get_cmdline_user_args()
	if "--cari_teks" in args:
		var ct: Node = load("res://scripts/_dev/cari_teks.gd").new()
		ct.name = "CariTeks"
		get_tree().root.add_child.call_deferred(ct)
	if "--shotfix" in args:
		var sf: Node = load("res://scripts/_dev/shot_fix.gd").new()
		sf.name = "ShotFix"
		get_tree().root.add_child.call_deferred(sf)
	if "--autotest" in args:
		var t: Node = load("res://scripts/_dev/autotest.gd").new()
		t.name = "Autotest"
		get_tree().root.add_child.call_deferred(t)
	elif "--shots" in args:
		var s: Node = load("res://scripts/_dev/shots.gd").new()
		s.name = "Shots"
		get_tree().root.add_child.call_deferred(s)
	elif "--shothint" in args:
		var sh: Node = load("res://scripts/_dev/shots_hint.gd").new()
		sh.name = "ShotsHint"
		get_tree().root.add_child.call_deferred(sh)
	elif "--shotsnpc" in args:
		var sn: Node = load("res://scripts/_dev/shots_npc.gd").new()
		sn.name = "ShotsNpc"
		get_tree().root.add_child.call_deferred(sn)
	elif "--npcprobe" in args and not get_tree().root.has_node("NpcProbe"):
		var np: Node = load("res://scripts/_dev/npc_probe.gd").new()
		np.name = "NpcProbe"
		get_tree().root.add_child.call_deferred(np)
	elif "--shots5" in args:
		var s5: Node = load("res://scripts/_dev/shots5.gd").new()
		s5.name = "Shots5"
		get_tree().root.add_child.call_deferred(s5)
	elif "--fightprobe" in args and not get_tree().root.has_node("FightProbe"):
		var fp: Node = load("res://scripts/_dev/fight_probe.gd").new()
		fp.name = "FightProbe"
		get_tree().root.add_child.call_deferred(fp)
	elif "--pitprobe" in args and not get_tree().root.has_node("PitProbe"):
		var pt: Node = load("res://scripts/_dev/pit_probe.gd").new()
		pt.name = "PitProbe"
		get_tree().root.add_child.call_deferred(pt)
	elif "--fkswitchprobe" in args and not get_tree().root.has_node("FkSwitchProbe"):
		var fs: Node = load("res://scripts/_dev/fk_switch_probe.gd").new()
		fs.name = "FkSwitchProbe"
		get_tree().root.add_child.call_deferred(fs)
	elif "--traverseprobe" in args and not get_tree().root.has_node("TraverseProbe"):
		var tv: Node = load("res://scripts/_dev/traverse_probe.gd").new()
		tv.name = "TraverseProbe"
		get_tree().root.add_child.call_deferred(tv)
	elif "--bridgeshapeprobe" in args and not get_tree().root.has_node("BridgeShapeProbe"):
		var bs: Node = load("res://scripts/_dev/bridge_shape_probe.gd").new()
		bs.name = "BridgeShapeProbe"
		get_tree().root.add_child.call_deferred(bs)
	elif "--bridgeuseprobe" in args and not get_tree().root.has_node("BridgeUseProbe"):
		var bu: Node = load("res://scripts/_dev/bridge_use_probe.gd").new()
		bu.name = "BridgeUseProbe"
		get_tree().root.add_child.call_deferred(bu)
	elif "--l3probe" in args and not get_tree().root.has_node("L3Probe"):
		var lp: Node = load("res://scripts/_dev/l3_probe.gd").new()
		lp.name = "L3Probe"
		get_tree().root.add_child.call_deferred(lp)
	elif "--quizprobe" in args and not get_tree().root.has_node("QuizProbe"):
		var qp: Node = load("res://scripts/_dev/quiz_probe.gd").new()
		qp.name = "QuizProbe"
		get_tree().root.add_child.call_deferred(qp)
	elif "--bridgeprobe" in args and not get_tree().root.has_node("BridgeProbe"):
		var bg: Node = load("res://scripts/_dev/bridge_probe.gd").new()
		bg.name = "BridgeProbe"
		get_tree().root.add_child.call_deferred(bg)
	elif "--skillprobe" in args and not get_tree().root.has_node("SkillProbe"):
		var sk: Node = load("res://scripts/_dev/skill_probe.gd").new()
		sk.name = "SkillProbe"
		get_tree().root.add_child.call_deferred(sk)
	elif "--barrierprobe" in args and not get_tree().root.has_node("BarrierProbe"):
		var bp: Node = load("res://scripts/_dev/barrier_probe.gd").new()
		bp.name = "BarrierProbe"
		get_tree().root.add_child.call_deferred(bp)
	elif "--splitprobe" in args and not get_tree().root.has_node("SplitProbe"):
		var sp3: Node = load("res://scripts/_dev/split_probe.gd").new()
		sp3.name = "SplitProbe"
		get_tree().root.add_child.call_deferred(sp3)
	elif "--syncprobe" in args and not get_tree().root.has_node("SyncProbe"):
		var sp2: Node = load("res://scripts/_dev/sync_probe.gd").new()
		sp2.name = "SyncProbe"
		get_tree().root.add_child.call_deferred(sp2)
	elif "--deathprobe" in args and not get_tree().root.has_node("DeathProbe"):
		var dp: Node = load("res://scripts/_dev/death_probe.gd").new()
		dp.name = "DeathProbe"
		get_tree().root.add_child.call_deferred(dp)
	elif "--hitprobe" in args and not get_tree().root.has_node("HitProbe"):
		var hp: Node = load("res://scripts/_dev/hit_probe.gd").new()
		hp.name = "HitProbe"
		get_tree().root.add_child.call_deferred(hp)
	elif "--gateprobe" in args and not get_tree().root.has_node("GateProbe"):
		var gp: Node = load("res://scripts/_dev/gate_probe.gd").new()
		gp.name = "GateProbe"
		get_tree().root.add_child.call_deferred(gp)
	elif "--climbprobe" in args and not get_tree().root.has_node("ClimbProbe"):
		var cp: Node = load("res://scripts/_dev/climb_probe.gd").new()
		cp.name = "ClimbProbe"
		get_tree().root.add_child.call_deferred(cp)
	elif "--runprobe" in args and not get_tree().root.has_node("RunProbe"):
		var rp: Node = load("res://scripts/_dev/run_probe.gd").new()
		rp.name = "RunProbe"
		get_tree().root.add_child.call_deferred(rp)
	elif "--fixprobe" in args and not get_tree().root.has_node("FixProbe"):
		var fp: Node = load("res://scripts/_dev/fix_probe.gd").new()
		fp.name = "FixProbe"
		get_tree().root.add_child.call_deferred(fp)
	elif "--worldprobe" in args and not get_tree().root.has_node("WorldProbe"):
		var wp: Node = load("res://scripts/_dev/world_probe.gd").new()
		wp.name = "WorldProbe"
		get_tree().root.add_child.call_deferred(wp)
	elif "--moveprobe" in args and not get_tree().root.has_node("MoveProbe"):
		var mp: Node = load("res://scripts/_dev/move_probe.gd").new()
		mp.name = "MoveProbe"
		get_tree().root.add_child.call_deferred(mp)
	elif "--bossexit" in args and not get_tree().root.has_node("BossExit"):
		var be: Node = load("res://scripts/_dev/boss_exit_probe.gd").new()
		be.name = "BossExit"
		get_tree().root.add_child.call_deferred(be)
	elif "--menucards" in args and not get_tree().root.has_node("MenuCards"):
		var mc: Node = load("res://scripts/_dev/menu_cards_probe.gd").new()
		mc.name = "MenuCards"
		get_tree().root.add_child.call_deferred(mc)
	elif "--l3pass" in args and not get_tree().root.has_node("L3Pass"):
		var p3: Node = load("res://scripts/_dev/l3_pass_probe.gd").new()
		p3.name = "L3Pass"
		get_tree().root.add_child.call_deferred(p3)
	elif "--labelprobe" in args and not get_tree().root.has_node("LabelOverlap"):
		var lo: Node = load("res://scripts/_dev/label_overlap_probe.gd").new()
		lo.name = "LabelOverlap"
		get_tree().root.add_child.call_deferred(lo)
	elif "--npclevels" in args and not get_tree().root.has_node("NpcLevels"):
		var nl: Node = load("res://scripts/_dev/npc_levels_probe.gd").new()
		nl.name = "NpcLevels"
		get_tree().root.add_child.call_deferred(nl)
	elif "--keyprobe" in args and not get_tree().root.has_node("KeyChain"):
		var kc: Node = load("res://scripts/_dev/key_chain_probe.gd").new()
		kc.name = "KeyChain"
		get_tree().root.add_child.call_deferred(kc)
	elif "--shotkey" in args and not get_tree().root.has_node("ShotsKey"):
		var sk: Node = load("res://scripts/_dev/shots_key.gd").new()
		sk.name = "ShotsKey"
	elif "--floorshot" in args and not get_tree().root.has_node("FloorShot"):
		var fs: Node = load("res://scripts/_dev/floor_shot.gd").new()
		fs.name = "FloorShot"
		get_tree().root.add_child.call_deferred(fs)
	elif "--toastprobe" in args and not get_tree().root.has_node("ToastProbe"):
		var tpn: Node = load("res://scripts/_dev/toast_probe.gd").new()
		tpn.name = "ToastProbe"
		get_tree().root.add_child.call_deferred(tpn)
	elif "--uifit" in args and not get_tree().root.has_node("UiFit"):
		var uf: Node = load("res://scripts/_dev/ui_fit_probe.gd").new()
		uf.name = "UiFit"
		get_tree().root.add_child.call_deferred(uf)
	elif "--shotterm" in args and not get_tree().root.has_node("ShotsTerm"):
		var st: Node = load("res://scripts/_dev/shots_term.gd").new()
		st.name = "ShotsTerm"
		get_tree().root.add_child.call_deferred(st)
	elif "--termprobe" in args and not get_tree().root.has_node("TermProbe"):
		var tp: Node = load("res://scripts/_dev/term_probe.gd").new()
		tp.name = "TermProbe"
		get_tree().root.add_child.call_deferred(tp)
	elif "--aboutshot" in args and not get_tree().root.has_node("AboutShot"):
		var ab: Node = load("res://scripts/_dev/about_shot.gd").new()
		ab.name = "AboutShot"
		get_tree().root.add_child.call_deferred(ab)
	elif "--bossalign" in args and not get_tree().root.has_node("BossAlign"):
		var ba: Node = load("res://scripts/_dev/bossalign.gd").new()
		ba.name = "BossAlign"
		get_tree().root.add_child.call_deferred(ba)
	elif "--bossnew" in args and not get_tree().root.has_node("BossNew"):
		var bn: Node = load("res://scripts/_dev/bossnew_probe.gd").new()
		bn.name = "BossNew"
		get_tree().root.add_child.call_deferred(bn)
	elif "--golemshot" in args and not get_tree().root.has_node("GolemShot"):
		var gs: Node = load("res://scripts/_dev/golem_probe.gd").new()
		gs.name = "GolemShot"
		get_tree().root.add_child.call_deferred(gs)
	elif "--arenaprobe" in args and not get_tree().root.has_node("ArenaProbe"):
		var ap: Node = load("res://scripts/_dev/arena_probe.gd").new()
		ap.name = "ArenaProbe"
		get_tree().root.add_child.call_deferred(ap)
	elif "--charflow" in args and not get_tree().root.has_node("CharFlow"):
		var cf: Node = load("res://scripts/_dev/charflow_probe.gd").new()
		cf.name = "CharFlow"
		get_tree().root.add_child.call_deferred(cf)
	elif "--charprobe" in args and not get_tree().root.has_node("CharProbe"):
		var cp: Node = load("res://scripts/_dev/char_probe.gd").new()
		cp.name = "CharProbe"
		get_tree().root.add_child.call_deferred(cp)
	elif "--barrierdiag" in args and not get_tree().root.has_node("BarrierDiag"):
		var bd: Node = load("res://scripts/_dev/barrier_diag.gd").new()
		bd.name = "BarrierDiag"
		get_tree().root.add_child.call_deferred(bd)
	elif "--hudshot" in args and not get_tree().root.has_node("HudShot"):
		var hs: Node = load("res://scripts/_dev/hud_shot.gd").new()
		hs.name = "HudShot"
		get_tree().root.add_child.call_deferred(hs)
	elif "--combatprobe" in args and not get_tree().root.has_node("CombatProbe"):
		var cp: Node = load("res://scripts/_dev/combat_probe.gd").new()
		cp.name = "CombatProbe"
		get_tree().root.add_child.call_deferred(cp)
	elif "--examprobe" in args and not get_tree().root.has_node("ExamProbe"):
		var ep: Node = load("res://scripts/_dev/exam_probe.gd").new()
		ep.name = "ExamProbe"
		get_tree().root.add_child.call_deferred(ep)
	elif "--issues" in args and not get_tree().root.has_node("IssuesProbe"):
		var ip: Node = load("res://scripts/_dev/issues_probe.gd").new()
		ip.name = "IssuesProbe"
		get_tree().root.add_child.call_deferred(ip)
	elif "--holeprobe" in args and not get_tree().root.has_node("HoleProbe"):
		var hp: Node = load("res://scripts/_dev/key_hole_probe.gd").new()
		hp.name = "HoleProbe"
		get_tree().root.add_child.call_deferred(hp)
	elif "--bugfix" in args and not get_tree().root.has_node("BugfixProbe"):
		var bp: Node = load("res://scripts/_dev/bugfix_probe.gd").new()
		bp.name = "BugfixProbe"
		get_tree().root.add_child.call_deferred(bp)
	elif "--bagian2" in args and not get_tree().root.has_node("Bagian2Probe"):
		var b2: Node = load("res://scripts/_dev/bagian2_probe.gd").new()
		b2.name = "Bagian2Probe"
		get_tree().root.add_child.call_deferred(b2)
	elif "--menuprobe" in args and not get_tree().root.has_node("MenuProbe"):
		var p: Node = load("res://scripts/_dev/menu_probe.gd").new()
		p.name = "MenuProbe"
		get_tree().root.add_child.call_deferred(p)

func _go(f: Callable) -> void:
	AudioManager.play_sfx("ui_click")
	f.call()

func _on_play() -> void:
	AudioManager.play_sfx("ui_click")
	# Game Baru menghapus progres: minta konfirmasi bila sudah ada save.
	if SaveManager.has_save():
		_konfirmasi_baru()
		return
	_mulai_baru()

func _konfirmasi_baru() -> void:
	var d := ConfirmationDialog.new()
	d.title = "Mulai Baru"
	d.dialog_text = "Progres tersimpan akan DIHAPUS dan permainan mulai dari awal. Lanjutkan?"
	d.ok_button_text = "Hapus & Mulai"
	d.cancel_button_text = "Batal"
	d.confirmed.connect(func() -> void:
		d.queue_free()
		_mulai_baru())
	d.canceled.connect(d.queue_free)
	add_child(d)
	d.popup_centered()

func _mulai_baru() -> void:
	RoomManager.resume_from_save = false
	GameState.reset_run()
	SaveManager.delete_save()
	RoomManager.goto_level_select()   # pilih region dulu; karakter dipilih per level

## Pilih Level: muat save dulu supaya GameState bukan state default kosong.
func _on_level_select() -> void:
	AudioManager.play_sfx("ui_click")
	if not SaveManager.load_game():
		return
	RoomManager.resume_from_save = false
	RoomManager.goto_level_select()

func _on_continue() -> void:
	AudioManager.play_sfx("ui_click")
	if not SaveManager.load_game():
		return
	RoomManager.resume_from_save = true
	RoomManager.load_level(String(GameState.last_sync.get("level", "L1")))
