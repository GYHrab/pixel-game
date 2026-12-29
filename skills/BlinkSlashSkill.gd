extends SkillBase
class_name BlinkSlashSkill

const VfxNodeScript = preload("res://vfx/VfxNode.gd")

# 000号原生 I 键技能：本能瞬移斩（8 方向防穿墙瞬移斩穿路径敌人，击杀/精准弹反减 CD）
@export var blink_distance: float = 180.0
@export var slash_damage: int = 3
@export var hit_radius: float = 30.0
@export var exit_speed: float = 240.0

func _ready() -> void:
	skill_name = "本能瞬移斩"
	base_cooldown = 5.0
	kill_cd_refund = 1.5
	parry_cd_refund = 1.5

func _execute(ctx: Dictionary) -> bool:
	var body: CharacterBody2D = ctx.get("body", null)
	var aim: Vector2 = ctx.get("aim", Vector2.RIGHT)
	if body == null:
		return false
	if aim.length() < 0.01:
		aim = Vector2.RIGHT
	aim = aim.normalized()

	var start_pos: Vector2 = body.global_position
	var target_pos: Vector2 = start_pos + aim * blink_distance

	# 先检查路径上有没有可破门或高爆罐：瞬移斩直接劈碎/引爆！
	var exclude_list: Array = [body]
	for door in body.get_tree().get_nodes_in_group("doors"):
		if is_instance_valid(door) and door.has_method("smash"):
			var dist_d = _point_to_segment_dist(door.global_position, start_pos, target_pos)
			if dist_d <= 30.0:
				door.smash(aim.x if abs(aim.x) > 0.1 else 1.0)
				exclude_list.append(door)
	for barrel in body.get_tree().get_nodes_in_group("barrels"):
		if is_instance_valid(barrel) and barrel.has_method("detonate") and not barrel.is_exploded:
			if _point_to_segment_dist(barrel.global_position, start_pos, target_pos) <= 30.0:
				barrel.detonate()

	# 射线检测防穿墙（贴墙安全停靠）
	var space = body.get_world_2d().direct_space_state
	var ray = PhysicsRayQueryParameters2D.create(start_pos, target_pos, 1)
	ray.exclude = exclude_list
	var hit_wall = space.intersect_ray(ray)
	var end_pos: Vector2 = target_pos
	if hit_wall:
		end_pos = hit_wall.position - aim * 12.0

	var world = body.get_parent()
	# 1. 路径残影链
	for i in range(5):
		var p = start_pos.lerp(end_pos, float(i) / 5.0)
		var col = Color(0.25, 0.95, 1.0) if (i % 2 == 0) else Color(1.0, 0.22, 0.65)
		JuiceManager.spawn_afterimage(world, p, Vector2(16, 22), col, 0.24)

	# 2. 瞬间移动并保留出刀余速（支持衔接冲刺跳/蹬墙）
	body.global_position = end_pos
	body.velocity = aim * exit_speed
	if not body.is_on_floor() and body.velocity.y > -60.0:
		body.velocity.y = min(body.velocity.y, -95.0)

	# 3. 霓虹撕裂斩击线 + 起止点冲击波
	var line_vfx = VfxNodeScript.new()
	line_vfx.setup_blink_line(start_pos, end_pos, Color(1.0, 0.22, 0.68), 0.34)
	world.add_child(line_vfx)
	JuiceManager.spawn_shockwave(world, start_pos, 26.0, 3.0, Color(0.25, 0.95, 1.0), 0.16)
	JuiceManager.spawn_shockwave(world, end_pos, 40.0, 4.5, Color(1.0, 0.25, 0.72), 0.22)
	JuiceManager.play_blink_slash_sfx()

	# 4. 判定路径上所有敌人
	var hit_any: bool = false
	var kills: int = 0
	var loadout: LoadoutComponent = body.loadout if ("loadout" in body) else null
	var extra_dmg = loadout.get_attack_bonus_damage(true, JuiceManager.is_in_slowmo()) if loadout else 0
	for enemy in body.get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or not enemy.has_method("get_health"):
			continue
		var h: HealthComponent = enemy.get_health()
		if h == null or h.is_dead:
			continue
		var dist = _point_to_segment_dist(enemy.global_position, start_pos, end_pos)
		if dist <= hit_radius:
			hit_any = true
			var kb = aim * 300.0 + Vector2(0.0, -140.0)
			var killed = h.take_damage(slash_damage + extra_dmg, kb, true)
			JuiceManager.spawn_burst(world, enemy.global_position, aim, Color(1.0, 0.3, 0.78), 18, 0.30, 1.35)
			if killed:
				kills += 1
				if loadout:
					loadout.on_heavy_or_skill_kill()
				JuiceManager.spawn_shockwave(world, enemy.global_position, 48.0, 5.0, Color(1.0, 0.9, 0.3), 0.22)

	# 击杀反馈与本技能自身击杀减 CD（延迟到 try_cast 设完冷却后扣减，用 call_deferred 确保生效）
	if hit_any:
		JuiceManager.hitstop(0.11 if kills > 0 else 0.075)
		JuiceManager.shake(10.0 if kills > 0 else 6.5)
		JuiceManager.play_hit_sfx(3, kills > 0)
	else:
		JuiceManager.shake(3.5)

	if kills > 0:
		call_deferred("reduce_cooldown", float(kills) * kill_cd_refund)

	return true

func _point_to_segment_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab = b - a
	var len_sq = ab.length_squared()
	if len_sq < 0.001:
		return p.distance_to(a)
	var t = clamp((p - a).dot(ab) / len_sq, 0.0, 1.0)
	return p.distance_to(a + ab * t)
