extends SkillBase
class_name RailgunBeamSkill

# 赛博进化树 K 键主动技：「磁轨贯穿炮」
# 8 方向瞬发 360px 超高压电磁光束，穿透沿途一排敌人（4 伤 + 必破盾 + 眩晕 0.9s + 引爆红罐/破门）！

const VfxNodeScript = preload("res://vfx/VfxNode.gd")

@export var beam_length: float = 360.0
@export var beam_width: float = 26.0
@export var beam_damage: int = 4

func _ready() -> void:
	skill_name = "磁轨贯穿炮"
	base_cooldown = 11.0
	kill_cd_refund = 1.0
	parry_cd_refund = 1.2

func _execute(ctx: Dictionary) -> bool:
	var body: CharacterBody2D = ctx.get("body", null)
	var aim: Vector2 = ctx.get("aim", Vector2.RIGHT)
	if body == null:
		return false
	aim = aim.normalized() if aim.length() > 0.01 else Vector2.RIGHT

	var start_pos = body.global_position
	var max_end = start_pos + aim * beam_length

	# 射线检测实墙终点（Layer 1），门可被直接轰碎贯穿！
	var space = body.get_world_2d().direct_space_state
	var ray = PhysicsRayQueryParameters2D.create(start_pos, max_end, 1)
	var exclude_list: Array = [body]
	for door in body.get_tree().get_nodes_in_group("doors"):
		if is_instance_valid(door) and door.has_method("smash"):
			if _pt_seg_dist(door.global_position, start_pos, max_end) <= beam_width:
				door.smash(aim.x if abs(aim.x) > 0.1 else 1.0)
				exclude_list.append(door)
	ray.exclude = exclude_list
	var hit_wall = space.intersect_ray(ray)
	var end_pos: Vector2 = hit_wall.position if not hit_wall.is_empty() else max_end

	# 引爆光束路径上的红罐与激光终端
	for barrel in body.get_tree().get_nodes_in_group("barrels"):
		if is_instance_valid(barrel) and barrel.has_method("detonate") and not barrel.is_exploded:
			if _pt_seg_dist(barrel.global_position, start_pos, end_pos) <= beam_width + 6.0:
				barrel.detonate()

	var world = body.get_parent()
	# 双层电磁炮光束特效 + 枪口/落点电弧冲击波
	var outer = VfxNodeScript.new()
	outer.setup_blink_line(start_pos + aim * 8.0, end_pos, Color(0.20, 0.94, 1.0), 0.30)
	world.add_child(outer)

	var core = VfxNodeScript.new()
	core.setup_blink_line(start_pos + aim * 8.0, end_pos, Color(0.95, 1.0, 1.0), 0.18)
	world.add_child(core)

	JuiceManager.spawn_shockwave(world, start_pos + aim * 12.0, 34.0, 4.0, Color(0.28, 0.96, 1.0), 0.18)
	JuiceManager.spawn_shockwave(world, end_pos, 42.0, 4.5, Color(0.28, 0.96, 1.0), 0.22)
	JuiceManager.spawn_burst(world, end_pos, -aim, Color(0.45, 0.98, 1.0), 14, 0.24, 1.25)

	# 电磁后坐力反馈
	body.velocity -= aim * 110.0

	var loadout: LoadoutComponent = body.loadout if ("loadout" in body) else null
	var extra = (loadout.get_attack_bonus_damage(true, JuiceManager.is_in_slowmo()) + loadout.get_skill_bonus_damage()) if loadout else 0
	var hit_any = false
	for enemy in body.get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or not enemy.has_method("get_health"):
			continue
		var h: HealthComponent = enemy.get_health()
		if h == null or h.is_dead:
			continue
		if _pt_seg_dist(enemy.global_position, start_pos, end_pos) <= beam_width:
			if enemy.has_method("check_front_shield"):
				enemy.check_front_shield(start_pos, true)
			hit_any = true
			var killed = h.take_damage(beam_damage + extra, aim * 320.0 + Vector2(0, -130.0), true)
			if not killed and enemy.has_method("apply_parry_stun"):
				enemy.apply_parry_stun(0.9, aim)
			JuiceManager.spawn_burst(world, enemy.global_position, aim, Color(0.35, 0.98, 1.0), 12, 0.22, 1.2)
			if killed:
				if body.has_method("notify_enemy_killed"):
					body.notify_enemy_killed()
				if loadout:
					loadout.on_heavy_or_skill_kill()
			if "ultimate" in body and body.ultimate:
				body.ultimate.add_energy(8.0)

	JuiceManager.hitstop(0.08 if hit_any else 0.03)
	JuiceManager.shake(8.5 if hit_any else 5.0)
	JuiceManager.play_charge_release_sfx(2, true)
	return true

func _pt_seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab = b - a
	var l2 = ab.length_squared()
	if l2 < 0.01:
		return p.distance_to(a)
	var t = clamp((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_to(a + ab * t)
