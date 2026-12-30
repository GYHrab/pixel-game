extends SkillBase
class_name BoneStormSkill

# 血肉进化树 K 键主动技：「血肉骨刺爆发」
# 以自身为中心 130px 瞬间刺出 12 道绯红白骨尖刺（4 伤 + 必破盾 + 震晕 1.8s，命中 ≥2 名敌人或击杀即回 1 血）！

const VfxNodeScript = preload("res://vfx/VfxNode.gd")

@export var burst_radius: float = 130.0
@export var burst_damage: int = 4
var _heal_cd: float = 0.0

func _ready() -> void:
	skill_name = "血肉骨刺爆发"
	base_cooldown = 12.0
	kill_cd_refund = 1.0
	parry_cd_refund = 1.2

func tick(delta: float) -> void:
	super.tick(delta)
	if _heal_cd > 0.0:
		_heal_cd = max(0.0, _heal_cd - delta)

func _execute(ctx: Dictionary) -> bool:
	var body: CharacterBody2D = ctx.get("body", null)
	if body == null:
		return false

	var origin = body.global_position
	var world = body.get_parent()

	if body.has_method("grant_invuln"):
		body.grant_invuln(0.30)

	# 12 根放射状骨刺视觉 + 双层血肉震荡环
	for i in range(12):
		var ang = float(i) * (TAU / 12.0) + randf_range(-0.08, 0.08)
		var dir = Vector2(cos(ang), sin(ang))
		var len_r = burst_radius * randf_range(0.78, 1.04)
		var spike = VfxNodeScript.new()
		var col = Color(0.96, 0.20, 0.36) if i % 2 == 0 else Color(0.95, 0.90, 0.86)
		spike.setup_blink_line(origin + dir * 10.0, origin + dir * len_r, col, 0.28)
		world.add_child(spike)

	JuiceManager.spawn_shockwave(world, origin, burst_radius, 7.0, Color(1.0, 0.22, 0.40), 0.28)
	JuiceManager.spawn_shockwave(world, origin, burst_radius * 0.62, 4.5, Color(0.98, 0.88, 0.82), 0.20)
	JuiceManager.spawn_burst(world, origin, Vector2.UP, Color(1.0, 0.26, 0.42), 24, 0.32, 1.4)

	# 顺带震碎周围门与红罐、清空贴脸子弹
	for door in body.get_tree().get_nodes_in_group("doors"):
		if is_instance_valid(door) and door.has_method("smash") and door.global_position.distance_to(origin) <= burst_radius:
			door.smash(sign(door.global_position.x - origin.x))
	for barrel in body.get_tree().get_nodes_in_group("barrels"):
		if is_instance_valid(barrel) and barrel.has_method("detonate") and not barrel.is_exploded:
			if barrel.global_position.distance_to(origin) <= burst_radius:
				barrel.detonate()
	for proj in body.get_tree().get_nodes_in_group("projectiles"):
		if is_instance_valid(proj) and proj.global_position.distance_to(origin) <= burst_radius * 0.85:
			proj.queue_free()

	var loadout: LoadoutComponent = body.loadout if ("loadout" in body) else null
	var extra = (loadout.get_attack_bonus_damage(true, JuiceManager.is_in_slowmo()) + loadout.get_skill_bonus_damage()) if loadout else 0
	var hits = 0
	for enemy in body.get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or not enemy.has_method("get_health"):
			continue
		var h: HealthComponent = enemy.get_health()
		if h == null or h.is_dead:
			continue
		var rel = enemy.global_position - origin
		if rel.length() <= burst_radius:
			if enemy.has_method("check_front_shield"):
				enemy.check_front_shield(origin, true)
			hits += 1
			var d = rel.normalized() if rel.length() > 2.0 else Vector2.UP
			var killed = h.take_damage(burst_damage + extra, d * 340.0 + Vector2(0, -210.0), true)
			if not killed and enemy.has_method("apply_parry_stun"):
				enemy.apply_parry_stun(1.8, d)
			if killed:
				if body.has_method("notify_enemy_killed"):
					body.notify_enemy_killed()
				if loadout:
					loadout.on_heavy_or_skill_kill()
			if "ultimate" in body and body.ultimate:
				body.ultimate.add_energy(7.0)

	# 血肉回血护栏：需命中 ≥2 名敌人且处于 9s 内置回血冷却外才回 1 血（防止单技能兼顾清场+破盾+高频无脑回满血）
	if hits >= 2 and _heal_cd <= 0.0 and "health" in body and body.health:
		if body.health.hp < body.health.max_hp:
			_heal_cd = 9.0
			body.health.hp = min(body.health.hp + 1, body.health.max_hp)
			JuiceManager.spawn_shockwave(world, origin, 36.0, 3.5, Color(0.35, 1.0, 0.55), 0.22)
			if body.has_signal("tech_triggered"):
				body.emit_signal("tech_triggered", "骨刺嗜血 +1 HP!")

	JuiceManager.hitstop(0.10 if hits > 0 else 0.04)
	JuiceManager.shake(10.0 if hits > 0 else 5.5)
	JuiceManager.play_door_break_sfx()
	JuiceManager.play_charge_release_sfx(3, false)
	return true
