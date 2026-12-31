extends Node
# 真实渲染截图验收：短暂启动沙盒窗口，在 Active 帧 / 技能爆发瞬间抓取游戏内画面
const DummyScript = preload("res://entities/TestDummy.gd")
const HealthScript = preload("res://components/HealthComponent.gd")
const HammerQuakeSkillScript = preload("res://skills/HammerQuakeSkill.gd")
const BoneStormSkillScript = preload("res://skills/BoneStormSkill.gd")
const RailgunBeamSkillScript = preload("res://skills/RailgunBeamSkill.gd")

var _sandbox: Node = null
var _player = null
var _combat = null

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _ready() -> void:
	_sandbox = load("res://scenes/Sandbox.tscn").instantiate()
	add_child(_sandbox)
	await _frames(10)
	_player = _sandbox.get_node("Player")
	_combat = _player.combat
	for e in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(e):
			e._stun_timer = 99999.0
			e._attack_cd = 99999.0
	await _capture_attack("katana", 1, Vector2(70, -8), 0.13, "ingame_katana_slash")
	await _capture_attack("hammer", 1, Vector2(70, -8), 0.20, "ingame_hammer_cleave")
	await _capture_attack("spear", 1, Vector2(100, -8), 0.12, "ingame_spear_tip")
	await _capture_skill(HammerQuakeSkillScript, 0.20, "ingame_hammer_quake")
	await _capture_skill(BoneStormSkillScript, 0.16, "ingame_bone_nova")
	await _capture_skill(RailgunBeamSkillScript, 0.16, "ingame_railgun")
	await _capture_ult("katana", 0.62, "ingame_ult_zero_judgement")
	await _capture_ult("spear", 1.05, "ingame_ult_cyber_overdrive")
	get_tree().quit(0)

func _spawn_dummy(pos: Vector2) -> CharacterBody2D:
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
	d.health.max_hp = 60
	d.health.reset()
	d.health.max_hp = 60
	d.health.hp = 60
	return d

func _ready_weapon(weapon: String) -> void:
	var idx: int = _combat.weapons.find(weapon)
	if idx >= 0 and idx != _combat.active_idx:
		_combat.try_switch_to_slot(idx, Vector2.RIGHT)
		await _frames(4)
	_combat._attack_cd = 0.0
	_combat._pending_attack.clear()

func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path: String = ProjectSettings.globalize_path("res://demo_preview/pixel_vfx_preview/") + name + ".png"
	img.save_png(path)
	print("CAPTURED ", name)

func _capture_attack(weapon: String, step: int, offset: Vector2, wait_s: float, name: String) -> void:
	await _ready_weapon(weapon)
	_player.global_position = Vector2(300, 289)
	_player.velocity = Vector2.ZERO
	await _frames(4)
	var d := _spawn_dummy(_player.global_position + offset)
	await _frames(2)
	_combat._attack_cd = 0.0
	_combat._pending_attack.clear()
	_combat.hit_combo_count = 2 if step >= 3 else 0
	_combat._light_swing_toggle = (step - 1) if step < 3 else 0
	_combat._execute_attack(Vector2.RIGHT)
	await get_tree().create_timer(wait_s).timeout
	await _snap(name)
	await get_tree().create_timer(0.55).timeout
	d.queue_free()
	await _frames(2)

func _capture_skill(script, wait_s: float, name: String) -> void:
	_player.global_position = Vector2(300, 289)
	_player.velocity = Vector2.ZERO
	await _frames(4)
	var d := _spawn_dummy(_player.global_position + Vector2(70, -8))
	await _frames(2)
	var sk = script.new()
	_player.add_child(sk)
	sk.try_cast({"body": _player, "aim": Vector2.RIGHT})
	await get_tree().create_timer(wait_s).timeout
	await _snap(name)
	await get_tree().create_timer(0.65).timeout
	d.queue_free()
	sk.queue_free()
	await _frames(2)

func _capture_ult(weapon: String, wait_s: float, name: String) -> void:
	await _ready_weapon(weapon)
	await _frames(4)
	_player.global_position = Vector2(300, 289)
	_player.velocity = Vector2.ZERO
	await _frames(3)
	var u = _player.ultimate
	if u == null:
		return
	u.energy = u.max_energy
	u.try_cast({"body": _player, "aim": Vector2.RIGHT})
	await get_tree().create_timer(wait_s).timeout
	await _snap(name)
	await get_tree().create_timer(3.4).timeout
	await _frames(4)
