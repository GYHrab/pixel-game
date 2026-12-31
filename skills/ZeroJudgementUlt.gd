extends UltimateBase
class_name ZeroJudgementUlt

# 输液架断刃专属 U 键终极大招：「零号裁决 · 时停千刃界」（总时长 2.35s）
# 时间轴：
# 0.00s ~ 0.28s : 时停深空结界展开 + 居合压低蓄势 + 拔刀黑白冲击帧 + 锁定全屏 460px 所有敌人（强行破盾定身）
# 0.28s ~ 1.48s : 主角真身全屏高速瞬移 12 连斩（每刀真身闪现到敌人身侧劈出悬停空间裂痕，12 道巨型刀网铺满全屏！）
# 1.48s ~ 1.92s : 瞬回原位缓缓推刀入鞘 —— 0.44s 绝对寂静戏剧张力 + 刀锷十字金白星芒“叮！”
# 1.92s ~ 2.35s : 全屏空间裂痕如玻璃般同帧崩裂引爆（18 点终结爆伤 + 连斩削血 = 20+ 总伤，全屏连同 12 血持盾重装一齐蒸发！）

const VfxNodeScript = preload("res://vfx/VfxNode.gd")
const UltimateVfxScript = preload("res://vfx/UltimateVfx.gd")
const SpectacleScript = preload("res://vfx/SkillSpectacleVfx.gd")
const PixelVfxScript = preload("res://vfx/PixelVfxSprite.gd")

@export var search_radius: float = 460.0
@export var flurry_slashes: int = 12
@export var tick_damage: int = 1
@export var final_detonate_damage: int = 18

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
	ult_name = "零号裁决·千刃界"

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

	if _body.has_method("grant_invuln"):
		_body.grant_invuln(2.65)
	if _body.has_method("play_hero_anim"):
		_body.play_hero_anim("katana_charge_hold", 0.30, true)
	if "visual_scale" in _body:
		_body.visual_scale = Vector2(1.40, 0.62)
	if "movement" in _body and _body.movement:
		_body.movement.set_locked(true)
	_body.velocity = Vector2.ZERO

	# 扫描全屏 460px 范围内所有敌人（跨上下层高台一并锁定 + 强行破盾定身！）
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
				enemy.apply_parry_stun(2.4, Vector2.ZERO)

	for door in _body.get_tree().get_nodes_in_group("doors"):
		if is_instance_valid(door) and door.has_method("smash"):
			if door.global_position.distance_to(_origin_pos) <= search_radius * 0.85:
				door.smash(sign(door.global_position.x - _origin_pos.x))
	for proj in _body.get_tree().get_nodes_in_group("projectiles"):
		if is_instance_valid(proj) and proj.global_position.distance_to(_origin_pos) <= search_radius:
			proj.queue_free()

	if "camera" in _body and _body.camera:
		_base_cam_zoom = _body.camera.zoom
		_target_cam_zoom = _base_cam_zoom * 1.18
	if is_instance_valid(_vfx):
		_vfx.start_domain(_world_to_screen(_origin_pos))
		_vfx.trigger_impact_frame(0.12, false)
	SpectacleScript.spawn_ult_banner(_world, "零号裁决 · 千刃界", "ZERO JUDGEMENT // TIME-STOP DOMAIN", Color(1.0, 0.22, 0.52))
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
		_body.camera.zoom = _body.camera.zoom.lerp(_target_cam_zoom, min(1.0, delta * 12.0))

	# 阶段 1：0.28s ~ 1.48s 主角真身全屏瞬移 12 连斩（每 0.10s 一刀！）
	if _elapsed >= 0.28 and _slashes_done < flurry_slashes:
		var next_t = 0.28 + float(_slashes_done) * 0.10
		if _elapsed >= next_t:
			_do_flurry_slash(_slashes_done)
			_slashes_done += 1

	# 阶段 2：1.52s 瞬移归位收刀定格（0.42s 寂静蓄势 + 000号 经典推刀入鞘动作 + 刀锷四角星芒金闪！）
	if _elapsed >= 1.52 and not _sheathe_played:
		_sheathe_played = true
		_body.global_position = _origin_pos
		if _body.has_method("play_hero_anim"):
			_body.play_hero_anim("katana_sheathe", 0.44, true)
		if "visual_scale" in _body:
			_body.visual_scale = Vector2(0.88, 1.16)
		_target_cam_zoom = _base_cam_zoom * 1.06
		if is_instance_valid(_vfx):
			_vfx.trigger_sheathe_glint(_world_to_screen(_origin_pos + Vector2(8, -2)))
		JuiceManager.play_parry_sfx(true)

	# 阶段 3：1.94s 全屏 12 道空间裂痕同时崩碎引爆清场！
	if _elapsed >= 1.94 and not _detonated:
		_detonated = true
		_target_cam_zoom = _base_cam_zoom
		_detonate_all_targets()

	# 阶段 4：2.35s 归还操控
	if _elapsed >= 2.35:
		_cleanup_and_finish()

func _do_flurry_slash(idx: int) -> void:
	var is_cyan = (idx % 2 == 0)
	var col = Color(0.28, 0.96, 1.0) if is_cyan else Color(1.0, 0.20, 0.48)

	var prev_pos = _body.global_position
	var target_pos = _origin_pos + Vector2(cos(float(idx) * 1.35) * 125.0, sin(float(idx) * 1.7) * 68.0)
	var valid_targets: Array = []
	for t in _targets:
		if is_instance_valid(t) and t.has_method("get_health") and not t.get_health().is_dead:
			valid_targets.append(t)

	var ang = -0.75 + float(idx % 5) * 0.38 + randf_range(-0.14, 0.14)
	var side_offset = Vector2(22.0 if idx % 2 == 0 else -22.0, -4.0)
	var slash_anims := ["katana_slash_1", "katana_slash_2", "katana_slash_3"]
	if "movement" in _body and _body.movement:
		_body.movement.facing = -1.0 if side_offset.x > 0.0 else 1.0
	if _body.has_method("play_hero_anim"):
		_body.play_hero_anim(slash_anims[idx % 3], 0.14, true)
	if not valid_targets.is_empty():
		var e: Node2D = valid_targets[idx % valid_targets.size()]
		target_pos = e.global_position
		# 主角真身瞬移闪现到该敌人身侧挥刀（但做防进墙保护）！
		var blink_dest = target_pos + side_offset
		var space = _body.get_world_2d().direct_space_state
		var rq = PhysicsRayQueryParameters2D.create(target_pos, blink_dest, 1)
		rq.exclude = [_body, e]
		if space.intersect_ray(rq).is_empty():
			_body.global_position = blink_dest
		if "visual_scale" in _body:
			_body.visual_scale = Vector2(1.42, 0.68)

		var d = Vector2(cos(ang), sin(ang))
		if is_instance_valid(_vfx):
			_vfx.add_frozen_rift(_world_to_screen(target_pos), ang, randf_range(155.0, 260.0), randf_range(6.0, 10.0), col)
		# 像素次元裂刃闪现（真实 PNG 序列帧，替代多边形闪光线）
		PixelVfxScript.play(_world, "katana_blink_rift", target_pos + Vector2(randf_range(-10, 10), randf_range(-6, 6)), ang + PI, false, Vector2(1.25, 1.35), Color(col.r, col.g, col.b, 1.0), 1.15, 0.85, 0.0, 8)
		PixelVfxScript.play(_world, "hit_flesh_blood", target_pos, ang, false, 1.25, Color.WHITE, 1.0, 0.7, 0.0, 9)
		JuiceManager.spawn_afterimage(_world, _body.global_position, Vector2(15, 22), col, 0.32)
		JuiceManager.spawn_hit_cross(_world, target_pos, ang, 34.0, col, 0.20)
		JuiceManager.spawn_burst(_world, target_pos, d, col, 9, 0.24, 1.2)
		var h: HealthComponent = e.get_health()
		if h.hp > 1:
			h.take_damage(tick_damage, Vector2(0, -42.0), false)
	else:
		if is_instance_valid(_vfx):
			_vfx.add_frozen_rift(_world_to_screen(target_pos), ang, randf_range(170.0, 280.0), randf_range(6.0, 9.5), col)
		JuiceManager.spawn_afterimage(_world, target_pos, Vector2(15, 22), col, 0.24)

	JuiceManager.shake(4.0)
	JuiceManager.play_hit_sfx(2 if is_cyan else 3, false)

func _detonate_all_targets() -> void:
	_body.global_position = _origin_pos
	if _body.has_method("play_hero_anim"):
		_body.play_hero_anim("katana_charge_release", 0.36, true)
	if is_instance_valid(_vfx):
		_vfx.trigger_impact_frame(0.08, true)
		_vfx.trigger_shatter_detonate()
		_vfx.end_domain()

	# 像素碎玻璃 / 裂刃崩散：沿 12 道裂痕轨迹抛出像素星芒与碎屑
	for k in range(14):
		var a: float = float(k) * (TAU / 14.0)
		var p: Vector2 = _origin_pos + Vector2(cos(a), sin(a)) * randf_range(50.0, 150.0)
		PixelVfxScript.play(_world, "star_glint", p, a, false, 0.6 + 0.4 * (k % 2), Color(0.45, 0.98, 1.0) if k % 2 == 0 else Color(1.0, 0.32, 0.62), 1.25, 0.7, 0.0, 9)
	JuiceManager.spawn_burst(_world, _origin_pos, Vector2.UP, Color(1.0, 0.32, 0.62), 28, 0.40, 1.6)
	JuiceManager.spawn_burst(_world, _origin_pos, Vector2.DOWN, Color(0.45, 0.98, 1.0), 22, 0.40, 1.4)

	for barrel in _body.get_tree().get_nodes_in_group("barrels"):
		if is_instance_valid(barrel) and barrel.has_method("detonate") and not barrel.is_exploded:
			if barrel.global_position.distance_to(_origin_pos) <= search_radius:
				barrel.detonate()

	# 再补扫一次引爆瞬间半径内的全部敌人（防止中途走入范围的漏网之鱼）
	for enemy in _body.get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(enemy) and not _targets.has(enemy):
			if enemy.global_position.distance_to(_origin_pos) <= search_radius:
				_targets.append(enemy)

	var loadout: LoadoutComponent = _body.loadout if ("loadout" in _body) else null
	var extra = loadout.get_attack_bonus_damage(true, true) if loadout else 0
	var dmg = final_detonate_damage + extra

	# 像素音爆星环（用像素序列帧代替代码多边形冲击波）
	for k in range(3):
		PixelVfxScript.play(_world, "star_glint", _origin_pos, float(k) * 0.52, false, 3.0 - 0.5 * k, Color(1.0, 0.30, 0.55) if k != 1 else Color(0.4, 0.98, 1.0), 0.9, 0.8, 0.0, 9)

	for enemy in _targets:
		if not is_instance_valid(enemy) or not enemy.has_method("get_health"):
			continue
		var h: HealthComponent = enemy.get_health()
		if h == null or h.is_dead:
			continue
		if enemy.has_method("check_front_shield"):
			enemy.check_front_shield(_origin_pos, true)
		var dir = (enemy.global_position - _origin_pos).normalized()
		if dir.length() < 0.1:
			dir = Vector2.RIGHT
		var killed = h.take_damage(dmg, dir * 460.0 + Vector2(0, -280.0), true)
		JuiceManager.spawn_flesh_hit(_world, enemy.global_position, dir, 3, true)
		PixelVfxScript.play(_world, "katana_heavy", enemy.global_position, randf_range(-PI, PI), false, 0.9, Color.WHITE, 1.0, 0.8, 0.1, 8)
		JuiceManager.spawn_hit_cross(_world, enemy.global_position, dir.angle(), 40.0, Color(1.0, 0.92, 0.35), 0.26)
		JuiceManager.spawn_burst(_world, enemy.global_position, dir, Color(1.0, 0.28, 0.55), 24, 0.38, 1.55)
		if killed:
			if _body.has_method("notify_enemy_killed"):
				_body.notify_enemy_killed()
			if SaveManager.has_evo_node("flesh_1") and "health" in _body and _body.health:
				if _body.health.hp < _body.health.max_hp:
					_body.health.hp = min(_body.health.hp + 1, _body.health.max_hp)
			if loadout:
				loadout.on_heavy_or_skill_kill()

	JuiceManager.hitstop(0.15)
	JuiceManager.shake(14.5)
	JuiceManager.play_charge_release_sfx(3, true)
	JuiceManager.play_door_break_sfx()

func _cleanup_and_finish() -> void:
	if is_instance_valid(_vfx):
		_vfx.end_domain()
	if _body and is_instance_valid(_body):
		_body.global_position = _origin_pos
		if "camera" in _body and _body.camera:
			_body.camera.zoom = _base_cam_zoom
		if "movement" in _body and _body.movement:
			_body.movement.set_locked(false)
	_finish_cast()
