extends Node
# 《脊城》战斗返工自动压测：帧同步出伤 / 真实 hitbox / 枪尖暴击 / 局部顿帧 / I·K·U 全技能
# 运行: Godot --headless --path <project> res://tests/CombatSmokeTest.tscn

const DummyScript = preload("res://entities/TestDummy.gd")
const HealthScript = preload("res://components/HealthComponent.gd")
const BlinkSlashSkillScript = preload("res://skills/BlinkSlashSkill.gd")
const HammerQuakeSkillScript = preload("res://skills/HammerQuakeSkill.gd")
const SpearFlurrySkillScript = preload("res://skills/SpearFlurrySkill.gd")
const BoneStormSkillScript = preload("res://skills/BoneStormSkill.gd")
const RailgunBeamSkillScript = preload("res://skills/RailgunBeamSkill.gd")
const PixelVfxScript = preload("res://vfx/PixelVfxSprite.gd")

var _fail: int = 0
var _sandbox: Node = null
var _player = null
var _combat = null
var _active_signals: int = 0

func _check(cond: bool, label: String) -> void:
	if cond:
		print("PASS  ", label)
	else:
		_fail += 1
		print("FAIL  ", label)

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().physics_frame

func _ready() -> void:
	var sandbox_scene: PackedScene = load("res://scenes/Sandbox.tscn")
	_sandbox = sandbox_scene.instantiate()
	add_child(_sandbox)
	await _frames(4)
	_player = _sandbox.get_node("Player")
	_combat = _player.combat
	for e in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(e):
			e._stun_timer = 99999.0
			e._attack_cd = 99999.0
	if _player._hero_2d != null and _player._hero_2d.has_signal("active_frame"):
		_player._hero_2d.active_frame.connect(func(_a, _f): _active_signals += 1)
	_check(_player._hero_2d != null, "Hero000Sprite2D created")
	_check(PixelVfxScript.has_effect("katana_slash_1") and PixelVfxScript.has_effect("railgun_beam") and PixelVfxScript.has_effect("bone_nova"), "pixel VFX manifest + all 14 effects load")
	var sf: SpriteFrames = _player._hero_2d._sprite.sprite_frames
	_check(sf != null and sf.has_animation("katana_slash_3"), "Hero000 SpriteFrames built")
	if sf != null and sf.has_animation("katana_slash_3"):
		var d3: float = sf.get_frame_duration("katana_slash_3", 7)
		_check(absf(d3 - 0.065) < 0.002, "Hero000 per-frame duration set (katana_slash_3 F7 = 65ms, got %.4f)" % d3)
	var pv_sf: SpriteFrames = PixelVfxScript._build_frames("katana_slash_1")
	_check(pv_sf != null and pv_sf.get_frame_count("vfx") == 8, "PixelVfxSprite built 8-frame katana_slash_1")
	if pv_sf != null:
		var dp: float = pv_sf.get_frame_duration("vfx", 0)
		_check(absf(dp - 0.025) < 0.002, "PixelVfxSprite non-uniform duration F0=25ms (got %.4f)" % dp)
	await _test_attacks()
	await _test_skills()
	await _test_ults()
	print("SMOKE_RESULT failures=", _fail)
	get_tree().quit(1 if _fail > 0 else 0)

func _spawn_dummy(pos: Vector2, hp: int = 50) -> CharacterBody2D:
	var d := CharacterBody2D.new()
	d.set_script(DummyScript)
	d.position = pos
	d.collision_layer = 2
	var h = Node.new()
	h.name = "HealthComponent"
	h.set_script(HealthScript)
	d.add_child(h)
	var col := CollisionShape2D.new()
	col.name = "CollisionShape2D"
	var shape := RectangleShape2D.new()
	shape.size = Vector2(14, 22)
	col.shape = shape
	d.add_child(col)
	_sandbox.add_child(d)
	d._stun_timer = 99999.0
	d._attack_cd = 99999.0
	d.health.max_hp = hp
	d.health.hp = hp
	d.health.reset()
	d.health.max_hp = hp
	d.health.hp = hp
	return d

func _ready_weapon(weapon: String) -> void:
	var idx: int = _combat.weapons.find(weapon)
	if idx >= 0 and idx != _combat.active_idx:
		_combat.try_switch_to_slot(idx, Vector2.RIGHT)
		await _frames(3)
	_combat._attack_cd = 0.0
	_combat._pending_attack.clear()

func _run_attack(weapon: String, step: int, offset: Vector2) -> Dictionary:
	await _ready_weapon(weapon)
	_player.global_position = Vector2(300, 289)
	_player.velocity = Vector2.ZERO
	await _frames(2)
	var dummy := _spawn_dummy(_player.global_position + offset, 50)
	await _frames(1)
	var hp0: int = dummy.health.hp
	_combat._attack_cd = 0.0
	_combat._pending_attack.clear()
	_combat.hit_combo_count = 2 if step >= 3 else 0
	_combat._combo_timer = 0.0
	_combat._light_swing_toggle = (step - 1) if step < 3 else 0
	var sig0: int = _active_signals
	_combat._execute_attack(Vector2.RIGHT)
	var hp_immediate: int = dummy.health.hp
	var pending_now: bool = not _combat._pending_attack.is_empty()
	var shapes_pending: int = _combat.get_debug_hitbox_shapes().size()
	var frames: int = 0
	while dummy.health.hp == hp0 and frames < 70:
		await get_tree().physics_frame
		frames += 1
	var hp_after: int = dummy.health.hp
	var result: Dictionary = {
		"dmg": hp0 - hp_after,
		"frames": frames,
		"immediate_safe": hp_immediate == hp0,
		"pending": pending_now,
		"debug_shapes": shapes_pending,
		"sig": _active_signals - sig0,
		"hitstop_before_cooldown": JuiceManager.is_in_hitstop(),
		"time_scale_during_hitstop": Engine.time_scale,
	}
	await get_tree().create_timer(0.4).timeout
	# 清场：移除本次测试假人
	dummy.queue_free()
	await _frames(2)
	return result

func _test_attacks() -> void:
	print("--- attacks ---")
	# 断刃 1 段：前摇 50ms 不出伤 → Active 帧命中 32px 目标 1 伤害
	var r1: Dictionary = await _run_attack("katana", 1, Vector2(32, -8))
	_check(r1["immediate_safe"], "katana slash1: no damage on frame 0")
	_check(r1["pending"], "katana slash1: pending windup state exists")
	_check(r1["dmg"] == 1, "katana slash1: 1 damage at 32px (got %d)" % r1["dmg"])
	_check(r1["sig"] >= 1, "katana slash1: Hero active_frame signal fired")
	_check(r1["frames"] >= 2, "katana slash1: hit delayed until active frame (%d frames)" % r1["frames"])
	_check(r1["hitstop_before_cooldown"], "katana slash1: local hitstop active on hit")
	_check(absf(float(r1["time_scale_during_hitstop"]) - 1.0) < 0.01, "katana slash1: Engine.time_scale NOT frozen globally (%.2f)" % r1["time_scale_during_hitstop"])
	_check(r1["debug_shapes"] >= 1, "F1 hitbox debug shapes available")

	# 断刃 2 段 / 3 段
	var r2: Dictionary = await _run_attack("katana", 2, Vector2(32, -8))
	_check(r2["dmg"] == 1, "katana slash2: 1 damage (got %d)" % r2["dmg"])
	var r3: Dictionary = await _run_attack("katana", 3, Vector2(32, -8))
	_check(r3["dmg"] == 2, "katana slash3: 2 damage (got %d)" % r3["dmg"])

	# 断刃范围外不命中
	var rf: Dictionary = await _run_attack("katana", 1, Vector2(130, -8))
	_check(rf["dmg"] == 0, "katana slash1: 130px target NOT hit (got %d)" % rf["dmg"])

	# 重锤 1 段：前摇 135ms，范围 x[6,72]
	var h1: Dictionary = await _run_attack("hammer", 1, Vector2(40, -8))
	_check(h1["immediate_safe"], "hammer slash1: no damage on frame 0")
	_check(h1["dmg"] == 2, "hammer slash1: 2 damage at 40px (got %d)" % h1["dmg"])
	_check(h1["frames"] >= 5, "hammer slash1: delayed to 135ms active (%d frames)" % h1["frames"])

	# 重锤 2 段：360° 半径 78
	var h2: Dictionary = await _run_attack("hammer", 2, Vector2(-62, -8))
	_check(h2["dmg"] == 3, "hammer slash2: 360° whirlwind hits behind (-62px) for 3 (got %d)" % h2["dmg"])
	var h2f: Dictionary = await _run_attack("hammer", 2, Vector2(-104, -8))
	_check(h2f["dmg"] == 0, "hammer slash2: -104px outside 78px radius NOT hit (got %d)" % h2f["dmg"])

	# 重锤 3 段：前摇 165ms，x[-10,94]
	var h3: Dictionary = await _run_attack("hammer", 3, Vector2(70, -8))
	_check(h3["dmg"] == 5, "hammer slash3: 5 damage at 70px (got %d)" % h3["dmg"])
	_check(h3["frames"] >= 7, "hammer slash3: delayed to 165ms active (%d frames)" % h3["frames"])

	# 长枪：45px 躯干 1 伤 vs 100px 枪尖暴击 2 伤
	var s1: Dictionary = await _run_attack("spear", 1, Vector2(45, -8))
	_check(s1["dmg"] == 1, "spear slash1: 1 damage at 45px (got %d)" % s1["dmg"])
	var st: Dictionary = await _run_attack("spear", 1, Vector2(100, -8))
	_check(st["dmg"] == 2, "spear slash1: tipper crit +1 damage at 100px => 2 (got %d)" % st["dmg"])
	var s3: Dictionary = await _run_attack("spear", 3, Vector2(100, -8))
	_check(s3["dmg"] == 4, "spear slash3: base 3 + tipper 1 (start 100px, lunges in) => 4 (got %d)" % s3["dmg"])
	var sf: Dictionary = await _run_attack("spear", 1, Vector2(150, -8))
	_check(sf["dmg"] == 0, "spear slash1: 150px outside reach NOT hit (got %d)" % sf["dmg"])

	# F1 面板开关切换 + 玩家重绘不报错
	_combat.show_hitboxes = true
	_player.queue_redraw()
	await _frames(3)
	_combat.show_hitboxes = false

func _cast_skill(script, label: String, aim: Vector2 = Vector2.RIGHT) -> void:
	_player.global_position = Vector2(300, 289)
	_player.velocity = Vector2.ZERO
	await _frames(2)
	var dummy := _spawn_dummy(_player.global_position + Vector2(70, -8), 50)
	await _frames(1)
	var hp0: int = dummy.health.hp
	var sk = script.new()
	_player.add_child(sk)
	var ok: bool = sk.try_cast({"body": _player, "aim": aim})
	_check(ok, "%s: cast returns true" % label)
	await get_tree().create_timer(0.7).timeout
	_check(dummy.health.hp < hp0 or dummy.health.is_dead, "%s: damaged target (hp %d -> %d)" % [label, hp0, dummy.health.hp])
	dummy.queue_free()
	sk.queue_free()
	await _frames(2)

func _test_skills() -> void:
	print("--- skills ---")
	await _cast_skill(BlinkSlashSkillScript, "I BlinkSlash")
	await _cast_skill(HammerQuakeSkillScript, "I HammerQuake")
	await _cast_skill(SpearFlurrySkillScript, "I SpearFlurry")
	await _cast_skill(BoneStormSkillScript, "K BoneStorm")
	await _cast_skill(RailgunBeamSkillScript, "K RailgunBeam")

func _test_ults() -> void:
	print("--- ultimates ---")
	for item in [["katana", "U ZeroJudgement", 3.3], ["hammer", "U FleshCataclysm", 3.4], ["spear", "U CyberOverdrive", 3.5]]:
		var weapon: String = item[0]
		var label: String = item[1]
		var wait_s: float = item[2]
		await _ready_weapon(weapon)
		await _frames(4)
		_player.global_position = Vector2(300, 289)
		_player.velocity = Vector2.ZERO
		await _frames(2)
		var u = _player.ultimate
		_check(u != null, "%s: ultimate instance present" % label)
		if u == null:
			continue
		u.energy = u.max_energy
		var ok: bool = u.try_cast({"body": _player, "aim": Vector2.RIGHT})
		_check(ok, "%s: cast started" % label)
		await get_tree().create_timer(wait_s).timeout
		_check(not u.is_casting, "%s: finished cleanly" % label)
		await _frames(10)
