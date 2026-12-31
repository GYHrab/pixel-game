extends SkillBase
class_name HammerQuakeSkill

# 重型拆解锤专属 I 键武器技能：「地裂重锤震荡」
# 猛踏砸地向两侧炸出双股 165px 熔岩地裂波：高伤 + 100% 破盾 + 挑飞眩晕 + 震碎周围门/红罐/子弹！

const VfxNodeScript = preload("res://vfx/VfxNode.gd")
const SpectacleScript = preload("res://vfx/SkillSpectacleVfx.gd")
const PixelVfxScript = preload("res://vfx/PixelVfxSprite.gd")

@export var quake_range: float = 165.0
@export var quake_damage: int = 4

func _ready() -> void:
	skill_name = "地裂重锤震荡"
	base_cooldown = 9.0
	kill_cd_refund = 1.0
	parry_cd_refund = 1.2

func _execute(ctx: Dictionary) -> bool:
	var body: CharacterBody2D = ctx.get("body", null)
	if body == null:
		return false
	var world = body.get_parent()
	var origin = body.global_position

	if body.has_method("grant_invuln"):
		body.grant_invuln(0.32)
	if body.has_method("play_hero_anim"):
		body.play_hero_anim("hammer_quake_slam", 0.36, true)
	JuiceManager.spawn_afterimage(world, origin, Vector2(16, 22), Color(1.0, 0.52, 0.18), 0.26)
	if not body.is_on_floor():
		body.velocity.y = max(body.velocity.y, 420.0)
	else:
		body.velocity.x *= 0.25

	# 真实像素逐帧地裂：12 帧双向递进岩浆石柱 + 沸腾裂谷 + 碎石雨（hammer_quake 224x112）
	var quake_sc: float = clampf(quake_range / 112.0, 0.8, 2.0)
	PixelVfxScript.play(world, "hammer_quake", origin + Vector2(0.0, 11.0 - 36.0 * quake_sc), 0.0, false, quake_sc, Color.WHITE, 1.0, 0.8, 0.0, 8)
	PixelVfxScript.play(world, "hammer_slam", origin + Vector2(0.0, 11.0 - 30.0), 0.0, false, 1.05, Color.WHITE, 1.0, 0.72, 0.0, 8)
	JuiceManager.kick_camera(Vector2.DOWN, 8.0)
	JuiceManager.punch_zoom(0.065)

	# 震碎周围门/红罐/贴脸子弹
	for door in body.get_tree().get_nodes_in_group("doors"):
		if is_instance_valid(door) and door.has_method("smash") and door.global_position.distance_to(origin) <= quake_range:
			door.smash(sign(door.global_position.x - origin.x))
	for barrel in body.get_tree().get_nodes_in_group("barrels"):
		if is_instance_valid(barrel) and barrel.has_method("detonate") and not barrel.is_exploded:
			if barrel.global_position.distance_to(origin) <= quake_range:
				barrel.detonate()
	for proj in body.get_tree().get_nodes_in_group("projectiles"):
		if is_instance_valid(proj) and proj.global_position.distance_to(origin) <= 105.0:
			proj.queue_free()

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
		if abs(rel.x) <= quake_range and abs(rel.y) <= 72.0:
			if enemy.has_method("check_front_shield"):
				enemy.check_front_shield(origin, true)
			hit_any = true
			var dir_x = sign(rel.x) if abs(rel.x) > 4.0 else 1.0
			var killed = h.take_damage(quake_damage + extra, Vector2(dir_x * 240.0, -250.0), true)
			if killed:
				kills += 1
				if loadout:
					loadout.on_heavy_or_skill_kill()
				if body.has_method("notify_enemy_killed"):
					body.notify_enemy_killed()
			elif enemy.has_method("apply_parry_stun"):
				enemy.apply_parry_stun(1.5, Vector2(dir_x, 0.0))
			JuiceManager.spawn_hit_cross(world, enemy.global_position, 0.42 * dir_x, 32.0, Color(1.0, 0.88, 0.32), 0.20)
			JuiceManager.spawn_flesh_hit(world, enemy.global_position, Vector2(dir_x, -0.5), 3, killed)
			JuiceManager.spawn_burst(world, enemy.global_position, Vector2(dir_x, -0.6), Color(1.0, 0.72, 0.24), 14, 0.28, 1.3)

	JuiceManager.hitstop(0.10 if hit_any else 0.04)
	JuiceManager.shake(10.5 if hit_any else 6.5)
	JuiceManager.play_door_break_sfx()
	if kills > 0:
		JuiceManager.play_hit_sfx(3, true)
	return true
