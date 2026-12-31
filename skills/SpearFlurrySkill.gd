extends SkillBase
class_name SpearFlurrySkill

# 脊柱穿刺枪专属 I 键武器技能：「疾风连环穿刺」
# 朝 8 方向高速刺出 4 道交错 175px 音爆穿透枪芒（穿排 + 100% 破盾 + 远端枪尖暴击），收招微后撤稳距！

const VfxNodeScript = preload("res://vfx/VfxNode.gd")
const SpectacleScript = preload("res://vfx/SkillSpectacleVfx.gd")
const PixelVfxScript = preload("res://vfx/PixelVfxSprite.gd")

@export var pierce_range: float = 175.0
@export var pierce_width: float = 30.0
@export var base_damage: int = 5

func _ready() -> void:
	skill_name = "疾风连环穿刺"
	base_cooldown = 8.0
	kill_cd_refund = 1.0
	parry_cd_refund = 1.2

func _execute(ctx: Dictionary) -> bool:
	var body: CharacterBody2D = ctx.get("body", null)
	if body == null:
		return false
	var aim: Vector2 = ctx.get("aim", Vector2.RIGHT)
	if aim.length() < 0.01:
		aim = Vector2.RIGHT
	else:
		aim = aim.normalized()

	var world = body.get_parent()
	var origin = body.global_position
	var perp = Vector2(-aim.y, aim.x)

	if body.has_method("grant_invuln"):
		body.grant_invuln(0.22)
	if "movement" in body and body.movement and absf(aim.x) > 0.05:
		body.movement.facing = signf(aim.x)
	if body.has_method("play_hero_anim"):
		body.play_hero_anim("spear_flurry", 0.28, true)
	JuiceManager.spawn_afterimage(world, origin - aim * 6.0, Vector2(16, 22), Color(0.28, 1.0, 0.80), 0.24)

	# 真实像素逐帧 9 道错落幻影枪阵 + 音爆气流（spear_flurry 192x80）
	var flurry_sc: float = pierce_range / 176.0
	var flurry_center: Vector2 = origin + aim * (88.0 * flurry_sc)
	PixelVfxScript.play(world, "spear_flurry", flurry_center, aim.angle(), false, Vector2(flurry_sc, 1.0), Color.WHITE, 1.0, 0.8, 0.0, 8)
	JuiceManager.spawn_mach_cone(world, origin + aim * (pierce_range * 0.28), aim, 24.0, Color(0.28, 1.0, 0.80), 0.18)
	JuiceManager.spawn_mach_cone(world, origin + aim * (pierce_range * 0.60), aim, 30.0, Color(0.28, 1.0, 0.80), 0.20)
	JuiceManager.spawn_mach_cone(world, origin + aim * (pierce_range * 0.90), aim, 36.0, Color(1.0, 0.94, 0.42), 0.22)
	JuiceManager.kick_camera(aim, 5.8)
	JuiceManager.punch_zoom(0.045)
	JuiceManager.spawn_burst(world, origin + aim * pierce_range, aim, Color(1.0, 0.94, 0.42), 18, 0.28, 1.35)

	# 劈门 + 引爆路径油桶
	for door in body.get_tree().get_nodes_in_group("doors"):
		if is_instance_valid(door) and door.has_method("smash"):
			var rel_d = door.global_position - origin
			var along_d = rel_d.dot(aim)
			var perp_d = abs(rel_d.dot(perp))
			if along_d >= -8.0 and along_d <= pierce_range and perp_d <= pierce_width:
				door.smash(aim.x if abs(aim.x) > 0.1 else 1.0)
	for barrel in body.get_tree().get_nodes_in_group("barrels"):
		if is_instance_valid(barrel) and barrel.has_method("detonate") and not barrel.is_exploded:
			var rel_b = barrel.global_position - origin
			var along_b = rel_b.dot(aim)
			var perp_b = abs(rel_b.dot(perp))
			if along_b >= -8.0 and along_b <= pierce_range and perp_b <= pierce_width + 6.0:
				barrel.detonate()

	var loadout: LoadoutComponent = body.loadout if ("loadout" in body) else null
	var extra = (loadout.get_attack_bonus_damage(true, JuiceManager.is_in_slowmo()) + loadout.get_skill_bonus_damage()) if loadout else 0
	var hit_any = false
	var kills = 0
	for enemy in body.get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or not enemy.has_method("get_health"):
			continue
		var h: HealthComponent = enemy.get_health()
		if h == null or h.is_dead:
			continue
		var rel = enemy.global_position - origin
		var along = rel.dot(aim)
		var pdist = abs(rel.dot(perp))
		if along >= -10.0 and along <= pierce_range and pdist <= pierce_width:
			if enemy.has_method("check_front_shield"):
				enemy.check_front_shield(origin, true)
			hit_any = true
			var tip_bonus = 1 if along >= 64.0 else 0
			var killed = h.take_damage(base_damage + extra + tip_bonus, aim * 310.0 + Vector2(0, -135.0), true)
			if killed:
				kills += 1
				if loadout:
					loadout.on_heavy_or_skill_kill()
				if body.has_method("notify_enemy_killed"):
					body.notify_enemy_killed()
			elif enemy.has_method("apply_parry_stun"):
				enemy.apply_parry_stun(0.95, aim)
			JuiceManager.spawn_hit_cross(world, enemy.global_position, aim.angle(), 30.0, Color(1.0, 0.94, 0.42), 0.18)
			JuiceManager.spawn_flesh_hit(world, enemy.global_position, aim, 3 if killed else 2, killed)
			JuiceManager.spawn_burst(world, enemy.global_position, aim, Color(1.0, 0.94, 0.42), 12, 0.24, 1.25)

	# 收招优雅后撤，刚好拉开最佳枪尖暴击距离
	body.velocity = Vector2(-aim.x * 150.0, min(body.velocity.y, -95.0))
	JuiceManager.hitstop(0.09 if hit_any else 0.03)
	JuiceManager.shake(8.0 if hit_any else 4.0)
	JuiceManager.play_blink_slash_sfx()
	if kills > 0:
		JuiceManager.play_hit_sfx(3, true)
	return true
