extends UltimateBase
class_name ZeroJudgementUlt

# 000号专属 U 键终极大招：「零号裁决 · ZERO JUDGEMENT」
# 时间轴：
# 0.00s ~ 0.14s : 全屏暗化 + 纯黑白冲击帧（Impact Frame）+ 锁定视野内所有敌人（强行破盾）
# 0.14s ~ 0.72s : 6 段高速瞬影交错斩（青白/绯红满屏撕裂刀光 + 连续金属斩击）
# 0.72s ~ 0.92s : 收刀定格蓄势（刀尖金闪）
# 0.92s         : 全屏标记目标同时引爆终结伤害（8 伤 + 必破盾 + 范围炸飞 + 清场回能）

const VfxNodeScript = preload("res://vfx/VfxNode.gd")
const UltimateVfxScript = preload("res://vfx/UltimateVfx.gd")

@export var search_radius: float = 380.0
@export var flurry_slashes: int = 6
@export var tick_damage: int = 1
@export var final_detonate_damage: int = 8

var _body: CharacterBody2D = null
var _world: Node = null
var _vfx: UltimateVfx = null
var _origin_pos: Vector2 = Vector2.ZERO
var _targets: Array = []
var _elapsed: float = 0.0
var _slashes_done: int = 0
var _sheathe_played: bool = false
var _detonated: bool = false

var _base_cam_zoom: Vector2 = Vector2.ONE
var _target_cam_zoom: Vector2 = Vector2.ONE

func _ready() -> void:
	ult_name = "零号裁决"

func _world_to_screen(world_pos: Vector2) -> Vector2:
	if _body == null or not is_instance_valid(_body):
		return Vector2(320, 180)
	return _body.get_viewport().get_canvas_transform() * world_pos

func _ensure_vfx() -> void:
	if is_instance_valid(_vfx):
		return
	_vfx = UltimateVfxScript.new()
	if _body and _body.get_parent():
		_body.get_parent().add_child(_vfx)

func _begin_cast(ctx: Dictionary) -> void:
	_body = ctx.get("body", null)
	if _body == null:
		_finish_cast()
		return
	_world = _body.get_parent()
	_origin_pos = _body.global_position
	_elapsed = 0.0
	_slashes_done = 0
	_sheathe_played = false
	_detonated = false
	_targets.clear()

	_ensure_vfx()

	# 1. 全程无敌 + 锁定普通移动避免大招中途坠坑
	if _body.has_method("grant_invuln"):
		_body.grant_invuln(1.45)
	if "movement" in _body and _body.movement:
		_body.movement.set_locked(true)
	_body.velocity = Vector2.ZERO

	# 2. 扫描全屏视野范围内的所有活体敌人（大招强行破除所有正面护盾！）
	for enemy in _body.get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or not enemy.has_method("get_health"):
			continue
		var h: HealthComponent = enemy.get_health()
		if h == null or h.is_dead:
			continue
		if enemy.global_position.distance_to(_origin_pos) <= search_radius:
			_targets.append(enemy)
			if enemy.has_method("check_front_shield"):
				enemy.check_front_shield(_origin_pos, true)
			if enemy.has_method("apply_parry_stun"):
				enemy.apply_parry_stun(1.25, Vector2.ZERO)

	# 3. 同步劈碎大招范围内的可破门、引爆红罐、反消子弹
	for door in _body.get_tree().get_nodes_in_group("doors"):
		if is_instance_valid(door) and door.has_method("smash"):
			if door.global_position.distance_to(_origin_pos) <= search_radius * 0.7:
				door.smash(sign(door.global_position.x - _origin_pos.x))
	for proj in _body.get_tree().get_nodes_in_group("projectiles"):
		if is_instance_valid(proj) and proj.global_position.distance_to(_origin_pos) <= search_radius:
			proj.queue_free()

	# 4. 镜头拉近特写 + 启动深邃暗域 + 极简高对比黑白冲击帧！
	if "camera" in _body and _body.camera:
		_base_cam_zoom = _body.camera.zoom
		_target_cam_zoom = _base_cam_zoom * 1.24
	if is_instance_valid(_vfx):
		_vfx.start_domain(_world_to_screen(_origin_pos))
		_vfx.trigger_impact_frame(0.11, false)
	JuiceManager.shake(8.5)
	JuiceManager.play_parry_sfx(true)
	JuiceManager.play_blink_slash_sfx()

func _tick_cast(delta: float) -> void:
	if _body == null or not is_instance_valid(_body):
		_cleanup_and_finish()
		return

	_elapsed += delta
	_body.velocity = Vector2.ZERO
	if "camera" in _body and _body.camera:
		_body.camera.zoom = _body.camera.zoom.lerp(_target_cam_zoom, min(1.0, delta * 14.0))

	# 阶段 1：0.12s ~ 0.68s 高速 7 段空间裂痕交错斩（裂痕定格悬停在每个敌人身上！）
	if _elapsed >= 0.12 and _slashes_done < flurry_slashes + 1:
		var next_t = 0.12 + float(_slashes_done) * 0.08
		if _elapsed >= next_t:
			_do_flurry_slash(_slashes_done)
			_slashes_done += 1

	# 阶段 2：0.72s 收刀定格（刀锷四角星芒金闪 + 镜头蓄力微退！）
	if _elapsed >= 0.72 and not _sheathe_played:
		_sheathe_played = true
		_body.global_position = _origin_pos
		_target_cam_zoom = _base_cam_zoom * 1.10
		if is_instance_valid(_vfx):
			_vfx.trigger_sheathe_glint(_world_to_screen(_origin_pos + Vector2(6, -2)))
			_vfx.trigger_impact_frame(0.055, true)
		JuiceManager.play_parry_sfx(true)

	# 阶段 3：0.94s 空间裂痕全屏撕碎引爆！
	if _elapsed >= 0.94 and not _detonated:
		_detonated = true
		_target_cam_zoom = _base_cam_zoom
		_detonate_all_targets()

	# 阶段 4：1.18s 结束大招归还操控
	if _elapsed >= 1.18:
		_cleanup_and_finish()

func _do_flurry_slash(idx: int) -> void:
	var is_cyan = (idx % 2 == 0)
	var col = Color(0.28, 0.96, 1.0) if is_cyan else Color(1.0, 0.20, 0.45)

	# 选取本刀穿梭目标点（严格锚定在真实敌人中心斩穿，让每道空间裂痕都“长在怪身上”！）
	var target_pos = _origin_pos + Vector2(cos(float(idx) * 1.1) * 95.0, sin(float(idx) * 1.4) * 52.0)
	var valid_targets: Array = []
	for t in _targets:
		if is_instance_valid(t) and t.has_method("get_health") and not t.get_health().is_dead:
			valid_targets.append(t)

	var ang = -0.55 + float(idx % 4) * 0.42 + randf_range(-0.15, 0.15)
	if not valid_targets.is_empty():
		var e: Node2D = valid_targets[idx % valid_targets.size()]
		target_pos = e.global_position
		var d = Vector2(cos(ang), sin(ang))
		# 在屏幕空间留下一道锋利悬停的次元裂痕，直穿敌人屏幕坐标！
		if is_instance_valid(_vfx):
			_vfx.add_frozen_rift(_world_to_screen(target_pos), ang, randf_range(135.0, 230.0), randf_range(5.5, 9.0), col)
		JuiceManager.spawn_afterimage(_world, target_pos + Vector2(randf_range(-20, 20), randf_range(-10, 10)), Vector2(14, 22), col, 0.20)
		JuiceManager.spawn_burst(_world, target_pos, d, col, 8, 0.22, 1.15)
		var h: HealthComponent = e.get_health()
		if h.hp > 1:
			h.take_damage(tick_damage, Vector2(0, -35.0), false)
	else:
		if is_instance_valid(_vfx):
			_vfx.add_frozen_rift(_world_to_screen(target_pos), ang, randf_range(150.0, 260.0), randf_range(5.5, 9.0), col)
		JuiceManager.spawn_afterimage(_world, target_pos, Vector2(14, 22), col, 0.20)

	JuiceManager.shake(3.8)
	JuiceManager.play_hit_sfx(2 if is_cyan else 3, false)

func _detonate_all_targets() -> void:
	if is_instance_valid(_vfx):
		_vfx.trigger_shatter_detonate()
		_vfx.end_domain()

	# 引爆范围内所有红罐
	for barrel in _body.get_tree().get_nodes_in_group("barrels"):
		if is_instance_valid(barrel) and barrel.has_method("detonate") and not barrel.is_exploded:
			if barrel.global_position.distance_to(_origin_pos) <= search_radius:
				barrel.detonate()

	var loadout: LoadoutComponent = _body.loadout if ("loadout" in _body) else null
	var extra = loadout.get_attack_bonus_damage(true, true) if loadout else 0
	var dmg = final_detonate_damage + extra

	JuiceManager.spawn_shockwave(_world, _origin_pos, 165.0, 8.0, Color(1.0, 0.24, 0.45), 0.34)
	JuiceManager.spawn_shockwave(_world, _origin_pos, 120.0, 5.5, Color(0.32, 0.98, 1.0), 0.28)

	for enemy in _targets:
		if not is_instance_valid(enemy) or not enemy.has_method("get_health"):
			continue
		var h: HealthComponent = enemy.get_health()
		if h == null or h.is_dead:
			continue
		var dir = (enemy.global_position - _origin_pos).normalized()
		if dir.length() < 0.1:
			dir = Vector2.RIGHT
		var killed = h.take_damage(dmg, dir * 420.0 + Vector2(0, -260.0), true)
		JuiceManager.spawn_shockwave(_world, enemy.global_position, 68.0, 6.0, Color(1.0, 0.92, 0.35), 0.28)
		JuiceManager.spawn_burst(_world, enemy.global_position, dir, Color(1.0, 0.28, 0.55), 22, 0.36, 1.45)
		if killed:
			if _body.has_method("notify_enemy_killed"):
				_body.notify_enemy_killed()
			if loadout:
				loadout.on_heavy_or_skill_kill()

	JuiceManager.hitstop(0.14)
	JuiceManager.shake(14.0)
	JuiceManager.play_charge_release_sfx(3, true)
	JuiceManager.play_door_break_sfx()

func _cleanup_and_finish() -> void:
	if is_instance_valid(_vfx):
		_vfx.end_domain()
	if _body and is_instance_valid(_body):
		if "camera" in _body and _body.camera:
			_body.camera.zoom = _base_cam_zoom
		if "movement" in _body and _body.movement:
			_body.movement.set_locked(false)
	_finish_cast()
