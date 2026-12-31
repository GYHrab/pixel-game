extends CharacterBody2D
class_name TestDummy

const ProjectileScript = preload("res://entities/Projectile.gd")
const PixelVfxScript = preload("res://vfx/PixelVfxSprite.gd")

# 3 大真实战术兵种：
# 1) 默认(is_heavy=false, is_ranged=false) -> 激进刀手（高速追杀 + 跳台追击 + 快节奏 2 连斩）
# 2) is_heavy=true -> 持盾防暴兵（正面盾弹开普通平A！必须绕后/蓄力破盾/重锤砸碎/精准弹反）
# 3) is_ranged=true -> 红线狙击手（《武士零》细红激光瞄准线 -> 白闪锁定 -> 高速狙击弹 + 贴脸后跳拉扯）
@export var is_heavy: bool = false
@export var is_ranged: bool = false
@export var floor_tier: int = 4      # 1=B1, 2=1F, 3=2F, 4=3F/沙盒标准, 5=4F
@export var is_gatekeeper: bool = false
@export var auto_respawn: bool = true
@export var respawn_delay: float = 2.0

@onready var health: HealthComponent = $HealthComponent

var spawn_pos: Vector2 = Vector2.ZERO
var body_size: Vector2 = Vector2(14, 22)
var facing: float = -1.0

var _respawn_timer: float = 0.0
var _hitstun_timer: float = 0.0
var _juggle_timer: float = 0.0       # 被挑飞浮空计时（期间低重力滞空，方便玩家跳起接空中连段！）
var _spike_down_active: bool = false # 被空中 S+J 扣杀砸地状态（触地爆冲击波！）
var _homerun_timer: float = 0.0      # 重锤高阶进化「全垒打」炮弹横飞状态（撞怪连带击飞、撞墙爆炸！）
var _homerun_dir: float = 0.0
var _homerun_hit_set: Dictionary = {}
var _stun_timer: float = 0.0
var _patrol_dir: float = 1.0
var _patrol_timer: float = 0.0
var _alerted: bool = false

# 持盾防暴兵专属状态
var shield_intact: bool = false

# 攻击状态机（刀手2连斩 / 持盾重砸 / 狙击手红线锁定 + 防无脑平A反制）
var _attack_cd: float = 0.55
var _windup_timer: float = 0.0
var _windup_duration: float = 0.30
var _combo_followup_left: int = 0
var _chase_speed: float = 196.0
var _chase_accel: float = 1040.0
var _slash_cooldown: float = 0.65
var _slash_lunge: float = 225.0
var _allow_double_slash: bool = true
var _aim_dir: Vector2 = Vector2.LEFT
var _sniper_locked: bool = false
var _sniper_lock_point: Vector2 = Vector2.ZERO
var _jump_cd: float = 0.0
var _evade_cd: float = 0.0
var _light_hit_streak: int = 0
var _light_streak_reset: float = 0.0
var _counter_poise_timer: float = 0.0
var _floor_shadow_dist: float = 0.0
var _cached_player: Node2D = null
var _was_in_fog: bool = false

# 《小骨》风格脚底受击血条状态（满血隐藏，受击即显，白条定格累加 + 快速回缩，致死白闪淡出）
var _hp_bar_shown: bool = false
var trail_hp: float = 0.0
var trail_hold_timer: float = 0.0
var _death_flash_timer: float = 0.0
var _death_fade_timer: float = 0.0
var _death_flash_ratio: float = 0.0

# 真正的“卡肉/打肉感”：受击瞬间在顿帧期间以真实时间 60Hz 沿受力方向剧烈高频抖动！
var _hit_vibe_timer: float = 0.0
var _hit_vibe_max: float = 0.10
var _hit_vibe_strength: float = 0.0
var _hit_vibe_dir: Vector2 = Vector2.RIGHT
var _hit_vibe_offset: Vector2 = Vector2.ZERO
var _hit_vibe_phase: float = 0.0

const GRAVITY: float = 1150.0
const TRAIL_HOLD_DURATION: float = 0.20
const DEATH_FLASH_DURATION: float = 0.15
const DEATH_FADE_DURATION: float = 0.14

func _ready() -> void:
	add_to_group("enemies")
	set_collision_mask_value(4, true)
	spawn_pos = global_position
	_init_archetype()
	health.damaged.connect(_on_damaged)
	health.died.connect(_on_died)
	queue_redraw()

func _init_archetype() -> void:
	var tier: int = clampi(floor_tier, 1, 5)
	if is_heavy:
		body_size = Vector2(20, 28)
		health.knockback_resist = 1.85
		shield_intact = true
		_allow_double_slash = false
		match tier:
			1:
				health.max_hp = 6
				_chase_speed = 66.0
				_chase_accel = 420.0
				_windup_duration = 0.50
				_slash_cooldown = 1.55
				_slash_lunge = 135.0
			2:
				health.max_hp = 8
				_chase_speed = 76.0
				_chase_accel = 460.0
				_windup_duration = 0.48
				_slash_cooldown = 1.38
				_slash_lunge = 148.0
			3:
				health.max_hp = 11
				_chase_speed = 88.0
				_chase_accel = 520.0
				_windup_duration = 0.44
				_slash_cooldown = 1.18
				_slash_lunge = 168.0
			4:
				health.max_hp = 14
				_chase_speed = 98.0
				_chase_accel = 580.0
				_windup_duration = 0.42
				_slash_cooldown = 1.05
				_slash_lunge = 185.0
			_:
				health.max_hp = 20 if is_gatekeeper else 16
				_chase_speed = 104.0
				_chase_accel = 620.0
				_windup_duration = 0.40
				_slash_cooldown = 0.98
				_slash_lunge = 195.0
	elif is_ranged:
		body_size = Vector2(14, 22)
		health.knockback_resist = 1.0
		shield_intact = false
		_allow_double_slash = false
		_windup_duration = 0.80  # 前 0.58s 红线追踪，最后 0.22s 红白线锁死预警
		match tier:
			1:
				health.max_hp = 3
			2:
				health.max_hp = 4
			3:
				health.max_hp = 5
			4:
				health.max_hp = 6
			_:
				health.max_hp = 10 if is_gatekeeper else 8
	else:
		body_size = Vector2(14, 22)
		health.knockback_resist = 1.0
		shield_intact = false
		match tier:
			1:
				health.max_hp = 3
				_chase_speed = 118.0
				_chase_accel = 640.0
				_windup_duration = 0.38
				_slash_cooldown = 1.25
				_slash_lunge = 145.0
				_allow_double_slash = false
			2:
				health.max_hp = 4
				_chase_speed = 138.0
				_chase_accel = 740.0
				_windup_duration = 0.34
				_slash_cooldown = 1.05
				_slash_lunge = 162.0
				_allow_double_slash = false
			3:
				health.max_hp = 6
				_chase_speed = 168.0
				_chase_accel = 880.0
				_windup_duration = 0.30
				_slash_cooldown = 0.82
				_slash_lunge = 195.0
				_allow_double_slash = true
			4:
				health.max_hp = 8
				_chase_speed = 196.0
				_chase_accel = 1040.0
				_windup_duration = 0.28
				_slash_cooldown = 0.65
				_slash_lunge = 225.0
				_allow_double_slash = true
			_:
				health.max_hp = 13 if is_gatekeeper else 10
				_chase_speed = 204.0
				_chase_accel = 1080.0
				_windup_duration = 0.27
				_slash_cooldown = 0.62
				_slash_lunge = 232.0
				_allow_double_slash = true
	health.reset()
	_alerted = false
	_sniper_locked = false
	_combo_followup_left = 0
	_light_hit_streak = 0
	_light_streak_reset = 0.0
	_counter_poise_timer = 0.0
	_hp_bar_shown = false
	trail_hp = float(health.max_hp)
	trail_hold_timer = 0.0
	_death_flash_timer = 0.0
	_death_fade_timer = 0.0
	_death_flash_ratio = 0.0

func has_hyper_armor() -> bool:
	if _stun_timer > 0.0:
		return false
	# 1) 带盾重装兵出招前摇霸体；2) 防无脑轻击连打的瞬间反制霸体（短促金光提示，逼迫玩家弹反/闪避/重击破防）
	return (shield_intact and _windup_timer > 0.0) or _counter_poise_timer > 0.0

func get_health() -> HealthComponent:
	return health

# 供 CombatComponent 调用：判断是否被持盾防暴兵正面弹刀！
# 返回 "blocked"（正面弹刀，0 伤害）| "broken"（蓄力/重锤砸碎护盾！）| "pass"（正常命中）
func check_front_shield(attacker_pos: Vector2, is_shield_breaker: bool) -> String:
	if not shield_intact or _stun_timer > 0.0:
		return "pass"
	var from_dir_x = sign(attacker_pos.x - global_position.x)
	# 攻击者位于盾牌正面（绕后背刺直接绕开护盾！）
	if from_dir_x == facing or from_dir_x == 0.0:
		if is_shield_breaker:
			shield_intact = false
			apply_parry_stun(2.0, Vector2(-facing, 0.0))
			JuiceManager.spawn_shockwave(get_parent(), global_position + Vector2(facing * 10, 0), 54.0, 5.0, Color(0.3, 0.95, 1.0), 0.24)
			JuiceManager.spawn_burst(get_parent(), global_position + Vector2(facing * 10, 0), Vector2(-facing, 0), Color(0.4, 0.98, 1.0), 20, 0.32, 1.35)
			JuiceManager.play_door_break_sfx()
			for p in get_tree().get_nodes_in_group("player"):
				if is_instance_valid(p) and p.has_signal("tech_triggered"):
					p.emit_signal("tech_triggered", "破盾成功 SHIELD BREAK!")
			return "broken"
		else:
			# 正面普通平A被硬盾弹开！
			velocity.x = -facing * 40.0
			JuiceManager.spawn_burst(get_parent(), global_position + Vector2(facing * 11, 0), Vector2(facing, 0), Color(0.55, 0.95, 1.0), 10, 0.18, 1.0)
			JuiceManager.hitstop(0.04)
			JuiceManager.shake(2.5)
			JuiceManager.play_parry_sfx(false)
			for p in get_tree().get_nodes_in_group("player"):
				if is_instance_valid(p) and p.has_signal("tech_triggered"):
					p.emit_signal("tech_triggered", "正面格挡! 蓄力破盾 / 瞬身绕后!")
			return "blocked"
	return "pass"

func apply_parry_stun(duration: float, push_dir: Vector2) -> void:
	_windup_timer = 0.0
	_combo_followup_left = 0
	_sniper_locked = false
	_stun_timer = max(_stun_timer, duration)
	_attack_cd = max(_attack_cd, duration + 0.45)
	velocity = push_dir * (260.0 / max(health.knockback_resist, 0.5)) + Vector2(0, -110.0)
	health.visual_scale = Vector2(1.45, 0.62)
	queue_redraw()

func apply_launch_juggle(launch_vy: float, duration: float, align_x: float = NAN) -> void:
	# 关键修复：先抬离地面 3px 并锁定向上初速度，防止首帧 is_on_floor() 把浮空计时误清零！
	if is_on_floor():
		global_position.y -= 3.0
	if not is_nan(align_x):
		global_position.x = lerpf(global_position.x, align_x, 0.45)
	velocity.y = min(velocity.y, launch_vy)
	_juggle_timer = max(_juggle_timer, duration)
	_hitstun_timer = max(_hitstun_timer, duration)
	_spike_down_active = false
	_windup_timer = 0.0
	_combo_followup_left = 0
	_sniper_locked = false
	health.visual_scale = Vector2(0.66, 1.52)
	queue_redraw()

func apply_aerial_spike(spike_vx: float, spike_vy: float = 640.0) -> void:
	# 空中 S+J 下劈命中浮空怪：像排球扣杀一样狠狠砸回地面！
	_juggle_timer = 0.0
	_spike_down_active = true
	_hitstun_timer = max(_hitstun_timer, 0.42)
	velocity = Vector2(spike_vx, spike_vy)
	health.visual_scale = Vector2(0.65, 1.48)
	queue_redraw()

func apply_homerun_flight(dir_x: float) -> void:
	# 血肉树 3 阶「重锤全垒打」：把敌人当炮弹轰飞，撞翻沿途其他怪并在撞实墙时轰然爆裂！
	_homerun_dir = sign(dir_x) if abs(dir_x) > 0.05 else -facing
	_homerun_timer = 0.46
	_homerun_hit_set.clear()
	_juggle_timer = 0.0
	_hitstun_timer = max(_hitstun_timer, 0.55)
	_windup_timer = 0.0
	if is_on_floor():
		global_position.y -= 3.0
	velocity = Vector2(_homerun_dir * 540.0, -95.0)
	health.visual_scale = Vector2(1.55, 0.58)
	queue_redraw()

func _process(delta: float) -> void:
	if _hit_vibe_timer > 0.0:
		var real_dt := delta / maxf(Engine.time_scale, 0.01)
		_hit_vibe_timer = maxf(0.0, _hit_vibe_timer - real_dt)
		# 60Hz 沿受力方向剧烈卡肉颤动（顿帧冻结期真实时间驱动）
		_hit_vibe_phase += real_dt * 60.0 * TAU
		var decay := _hit_vibe_timer / maxf(0.01, _hit_vibe_max)
		var osc := sin(_hit_vibe_phase) * minf(5.2, _hit_vibe_strength) * decay
		var perp := Vector2(-_hit_vibe_dir.y, _hit_vibe_dir.x)
		_hit_vibe_offset = _hit_vibe_dir * osc + perp * (cos(_hit_vibe_phase * 0.83) * minf(5.2, _hit_vibe_strength) * 0.42 * decay)
		queue_redraw()
	elif _hit_vibe_offset != Vector2.ZERO:
		_hit_vibe_offset = Vector2.ZERO
		queue_redraw()

func lock_hit_vibe(duration: float, heavy: bool) -> void:
	# 由攻击方以实际局部顿帧时长调用：保证卡肉颤动恰好覆盖整段冻结
	_hit_vibe_max = maxf(_hit_vibe_max, duration)
	_hit_vibe_timer = maxf(_hit_vibe_timer, duration)
	_hit_vibe_strength = maxf(_hit_vibe_strength, 5.2 if heavy else 3.3)

func _on_damaged(amount: int, knockback: Vector2, is_heavy_hit: bool) -> void:
	# 触发受击高频卡肉抖动（即便引擎处于 0.05x 顿帧中依然 60Hz 剧烈颤动！）
	_hit_vibe_max = 0.13 if is_heavy_hit else 0.08
	_hit_vibe_timer = _hit_vibe_max
	_hit_vibe_strength = 5.8 if is_heavy_hit else 3.4
	_hit_vibe_dir = knockback.normalized() if knockback.length() > 5.0 else Vector2(-facing, 0.0)
	_hit_vibe_phase = 0.0

	var prev_hp_f: float = float(clampi(health.hp + amount, 0, health.max_hp))
	if not _hp_bar_shown:
		trail_hp = float(health.max_hp)
	else:
		trail_hp = maxf(trail_hp, prev_hp_f)
	_hp_bar_shown = true
	trail_hold_timer = TRAIL_HOLD_DURATION

	_alerted = true
	_alert_nearby_squad()
	if health.hp <= 0:
		queue_redraw()
		return
	if has_hyper_armor() and not is_heavy_hit:
		# 霸体抗打断：照常扣血，但不中断出招前摇也不产生击退硬直！
		JuiceManager.spawn_burst(get_parent(), global_position, Vector2.UP, Color(1.0, 0.92, 0.42), 6, 0.16, 0.9)
		queue_redraw()
		return
	if is_heavy_hit:
		# 重击 / 蓄力 / 技能打断并重置轻击反制计数（鼓励用真实连段与重击终结，而非无脑狂按 J！）
		_light_hit_streak = 0
		_counter_poise_timer = 0.0
		velocity = knockback
		_hitstun_timer = 0.24
		_windup_timer = 0.0
		_combo_followup_left = 0
		_sniper_locked = false
		queue_redraw()
		return

	# 轻击命中累计：连续吃 3 刀轻击（未被眩晕/挑飞）立刻触发防无脑平A反制！
	if _stun_timer <= 0.0 and _juggle_timer <= 0.0:
		_light_hit_streak += 1
		_light_streak_reset = 1.15
		var threshold = 4 if is_heavy else 3
		if _light_hit_streak >= threshold:
			_light_hit_streak = 0
			_trigger_anti_mash_counter()
			queue_redraw()
			return

	velocity = knockback
	_hitstun_timer = 0.11
	queue_redraw()

func _trigger_anti_mash_counter() -> void:
	var player = _get_player()
	var dir_x = facing
	if player != null and is_instance_valid(player):
		var dx = player.global_position.x - global_position.x
		if abs(dx) > 2.0:
			dir_x = sign(dx)
	facing = dir_x
	_hitstun_timer = 0.0
	if is_ranged:
		# 红线狙击手吃满轻击后立刻后跳拉开并缩短下一次锁定冷却
		velocity = Vector2(-dir_x * 265.0, -235.0)
		_evade_cd = 1.2
		_attack_cd = min(_attack_cd, 0.28)
		JuiceManager.spawn_burst(get_parent(), global_position, Vector2(-dir_x, -0.4), Color(0.85, 0.45, 1.0), 10, 0.18, 1.0)
	else:
		# 刀手 / 破盾重装兵：短促金光霸体 + 立刻反击挥砍（逼迫玩家按 L 弹反或 Shift+S 闪避！）
		_counter_poise_timer = 0.34
		_aim_dir = Vector2(dir_x, 0.0)
		_combo_followup_left = 0
		_windup_timer = 0.24 if not is_heavy else 0.32
		velocity.x = -dir_x * 45.0
		JuiceManager.spawn_shockwave(get_parent(), global_position, 28.0, 3.0, Color(1.0, 0.85, 0.25), 0.16)
		JuiceManager.play_parry_sfx(false)

func _alert_nearby_squad() -> void:
	for other in get_tree().get_nodes_in_group("enemies"):
		if other == self or not is_instance_valid(other):
			continue
		if "health" in other and other.health and other.health.is_dead:
			continue
		if other.global_position.distance_to(global_position) <= 260.0 and abs(other.global_position.y - global_position.y) <= 95.0:
			if other.has_method("_is_in_fog") and not other._is_in_fog():
				other._alerted = true

func _on_died(_pos: Vector2) -> void:
	# 致死血肉迸裂 + 地面血泊留痕！
	if get_parent():
		JuiceManager.spawn_flesh_hit(get_parent(), global_position, _hit_vibe_dir, 3, true)
	_hp_bar_shown = true
	_death_flash_ratio = clampf(trail_hp / float(maxi(1, health.max_hp)), 0.14, 1.0)
	_death_flash_timer = DEATH_FLASH_DURATION
	_death_fade_timer = DEATH_FADE_DURATION
	_windup_timer = 0.0
	_stun_timer = 0.0
	_homerun_timer = 0.0
	_sniper_locked = false
	velocity = Vector2.ZERO
	$CollisionShape2D.set_deferred("disabled", true)
	if auto_respawn:
		_respawn_timer = respawn_delay
	else:
		# 立即移出 enemies 组，确保击杀计数零延迟更新，本体仅留作 0.29s 致死白闪血条渲染后销毁
		if is_in_group("enemies"):
			remove_from_group("enemies")
	queue_redraw()

func _physics_process(delta: float) -> void:
	if health.is_dead:
		if _death_flash_timer > 0.0:
			_death_flash_timer = maxf(0.0, _death_flash_timer - delta)
			queue_redraw()
		elif _death_fade_timer > 0.0:
			_death_fade_timer = maxf(0.0, _death_fade_timer - delta)
			queue_redraw()
		if not auto_respawn:
			if _death_flash_timer <= 0.0 and _death_fade_timer <= 0.0:
				queue_free()
			return
		if _death_flash_timer <= 0.0 and _death_fade_timer <= 0.0 and visible:
			visible = false
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			global_position = spawn_pos
			velocity = Vector2.ZERO
			_init_archetype()
			_stun_timer = 0.0
			_windup_timer = 0.0
			_attack_cd = 0.9
			visible = true
			$CollisionShape2D.disabled = false
			JuiceManager.spawn_burst(get_parent(), global_position, Vector2.UP, Color(0.5, 0.9, 1.0), 8, 0.2)
			queue_redraw()
		return

	# 局部顿帧：受击者物理位移冻结（解冻瞬间保留 velocity 狠狠飞出），VFX 不受影响
	if JuiceManager.is_actor_frozen(self):
		return

	if _hp_bar_shown:
		var cur_hp_f: float = float(maxi(0, health.hp))
		if trail_hold_timer > 0.0:
			trail_hold_timer = maxf(0.0, trail_hold_timer - delta)
		elif trail_hp > cur_hp_f:
			trail_hp = move_toward(trail_hp, cur_hp_f, float(maxi(1, health.max_hp)) * 4.2 * delta)
			queue_redraw()

	# 未揭雾远端房间休眠剔除：已落地且未受击/未惊动时跳过射线、巡逻物理与每帧重绘
	var in_fog_now: bool = (not auto_respawn) and _is_in_fog()
	if in_fog_now:
		if not _alerted and is_on_floor() and _homerun_timer <= 0.0 and _stun_timer <= 0.0 and _hitstun_timer <= 0.0 and _windup_timer <= 0.0:
			velocity = Vector2.ZERO
			if not _was_in_fog:
				_was_in_fog = true
				queue_redraw()
			return
	elif _was_in_fog:
		_was_in_fog = false
		queue_redraw()

	if is_on_floor() and velocity.y >= 0.0:
		if _spike_down_active:
			_spike_down_active = false
			health.visual_scale = Vector2(1.55, 0.52)
			JuiceManager.spawn_shockwave(get_parent(), global_position + Vector2(0, body_size.y * 0.5), 52.0, 4.5, Color(0.35, 0.95, 1.0), 0.20)
			JuiceManager.spawn_burst(get_parent(), global_position + Vector2(0, body_size.y * 0.5), Vector2.UP, Color(0.55, 0.98, 1.0), 12, 0.24, 1.2)
			JuiceManager.shake(5.5)
		_juggle_timer = 0.0
	elif not is_on_floor():
		if _juggle_timer > 0.0:
			_juggle_timer = max(0.0, _juggle_timer - delta)
			# 上升段顺畅冲顶，到达顶点后极低重力悬浮在半空等你跳上来连砍！
			if velocity.y < -45.0:
				velocity.y += GRAVITY * 0.82 * delta
			else:
				velocity.y = min(velocity.y + GRAVITY * 0.22 * delta, 75.0)
		else:
			velocity.y += GRAVITY * delta

	_attack_cd = max(0.0, _attack_cd - delta)
	_jump_cd = max(0.0, _jump_cd - delta)
	_evade_cd = max(0.0, _evade_cd - delta)
	_counter_poise_timer = max(0.0, _counter_poise_timer - delta)
	if is_on_floor():
		_floor_shadow_dist = 0.0
	else:
		var space_sh = get_world_2d().direct_space_state
		var fp = global_position + Vector2(0.0, body_size.y * 0.5)
		var q_sh = PhysicsRayQueryParameters2D.create(fp, fp + Vector2(0.0, 60.0), 9)
		q_sh.exclude = [self]
		var h_sh = space_sh.intersect_ray(q_sh)
		_floor_shadow_dist = (h_sh.position.y - fp.y) if not h_sh.is_empty() else -1.0
	if _light_streak_reset > 0.0:
		_light_streak_reset -= delta
		if _light_streak_reset <= 0.0:
			_light_hit_streak = 0

	# 重锤高阶进化「全垒打」炮弹横飞判定（撞怪保龄球连锁 + 撞实墙大爆炸！）
	if _homerun_timer > 0.0:
		_homerun_timer -= delta
		velocity.x = _homerun_dir * 520.0
		JuiceManager.spawn_afterimage(get_parent(), global_position, body_size, Color(1.0, 0.45, 0.18), 0.12)
		for other in get_tree().get_nodes_in_group("enemies"):
			if other == self or not is_instance_valid(other) or _homerun_hit_set.has(other):
				continue
			if other.has_method("get_health") and not other.get_health().is_dead:
				if other.global_position.distance_to(global_position) <= 30.0:
					_homerun_hit_set[other] = true
					if other.has_method("check_front_shield"):
						other.check_front_shield(global_position, true)
					other.get_health().take_damage(3, Vector2(_homerun_dir * 260.0, -220.0), true)
					JuiceManager.spawn_burst(get_parent(), other.global_position, Vector2(_homerun_dir, -0.5), Color(1.0, 0.72, 0.25), 12, 0.22, 1.2)
		move_and_slide()
		if is_on_wall() and not health.is_dead:
			_homerun_timer = 0.0
			JuiceManager.spawn_shockwave(get_parent(), global_position, 74.0, 6.5, Color(1.0, 0.35, 0.18), 0.28)
			JuiceManager.spawn_burst(get_parent(), global_position, Vector2(-_homerun_dir, -0.3), Color(1.0, 0.85, 0.3), 20, 0.30, 1.4)
			JuiceManager.hitstop(0.08)
			JuiceManager.shake(9.5)
			JuiceManager.play_door_break_sfx()
			health.take_damage(4, Vector2(-_homerun_dir * 160.0, -180.0), true)
		queue_redraw()
		return

	# 眩晕态
	if _stun_timer > 0.0:
		_stun_timer = max(0.0, _stun_timer - delta)
		velocity.x = move_toward(velocity.x, 0.0, 680.0 * delta)
		move_and_slide()
		queue_redraw()
		return

	# 受击硬直
	if _hitstun_timer > 0.0:
		_hitstun_timer -= delta
		var fric = 680.0 if is_on_floor() else 140.0
		velocity.x = move_toward(velocity.x, 0.0, fric * delta)
		move_and_slide()
		queue_redraw()
		return

	var player = _get_player()
	# 玩家死亡后立刻停止追击、蓄力与红线锁定
	if player != null and "health" in player and player.health and player.health.is_dead:
		_windup_timer = 0.0
		_combo_followup_left = 0
		_sniper_locked = false
		velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
		move_and_slide()
		queue_redraw()
		return
	var can_see = player != null and _can_detect_player(player)
	if can_see:
		if not _alerted:
			_alerted = true
			_alert_nearby_squad()
		else:
			_alerted = true

	# ===== 攻击蓄力前摇状态 =====
	if _windup_timer > 0.0:
		_windup_timer -= delta
		velocity.x = move_toward(velocity.x, 0.0, 950.0 * delta)
		if is_ranged and player != null:
			# 红线狙击手：前 0.74s 持续追踪目标，最后 0.22s 锁死激光变白金线预警！
			if _windup_timer > 0.22:
				if _is_in_fog() or not _has_line_of_sight(player):
					# 玩家躲进掩体或身处迷雾：中断瞄准！
					_windup_timer = 0.0
					_attack_cd = 0.45
					_sniper_locked = false
					move_and_slide()
					queue_redraw()
					return
				_aim_dir = (player.global_position - global_position).normalized()
				facing = sign(_aim_dir.x) if abs(_aim_dir.x) > 0.05 else facing
				_sniper_lock_point = _raycast_laser_end(_aim_dir)
			elif not _sniper_locked:
				_sniper_locked = true
				JuiceManager.play_charge_ready_sfx(2)
		if _windup_timer <= 0.0:
			_fire_attack(player)
		move_and_slide()
		queue_redraw()
		return

	# ===== 三大兵种真实战斗 AI =====
	if _alerted and player != null and can_see:
		var to_p = player.global_position - global_position
		var dist = to_p.length()
		var dir_x = sign(to_p.x) if abs(to_p.x) > 4.0 else facing
		facing = dir_x
		_patrol_dir = dir_x

		if is_ranged:
			# 红线狙击手：太近立刻后跳拉开距离；中远距拉红线锁定狙击！
			if dist < 92.0 and is_on_floor() and _evade_cd <= 0.0:
				velocity = Vector2(-dir_x * 235.0, -230.0)
				_evade_cd = 1.6
			elif dist <= 420.0 and _attack_cd <= 0.0:
				_aim_dir = to_p.normalized()
				_sniper_locked = false
				_sniper_lock_point = _raycast_laser_end(_aim_dir)
				_windup_timer = _windup_duration
			else:
				var keep_dir = -dir_x if dist < 130.0 else (dir_x if dist > 340.0 else 0.0)
				velocity.x = move_toward(velocity.x, keep_dir * 75.0, 500.0 * delta)
		elif is_heavy:
			# 持盾防暴兵：稳步举盾推进，前两层放缓移速与挥击频率
			if dist <= 66.0 and abs(to_p.y) <= 44.0 and _attack_cd <= 0.0:
				_aim_dir = Vector2(dir_x, 0.0)
				_windup_timer = _windup_duration
			else:
				velocity.x = move_toward(velocity.x, dir_x * _chase_speed, _chase_accel * delta)
		else:
			# 刀手：前两层（B1/1F）放缓追击移速且仅单刀挥砍；中高层恢复高速追击与二连斩
			if dist <= 58.0 and abs(to_p.y) <= 40.0 and _attack_cd <= 0.0:
				_aim_dir = Vector2(dir_x, 0.0)
				_combo_followup_left = 1 if _allow_double_slash else 0
				_windup_timer = _windup_duration
			else:
				velocity.x = move_toward(velocity.x, dir_x * _chase_speed, _chase_accel * delta)
				var j_cd: float = 1.25 if floor_tier <= 2 else 0.72
				# 玩家在上方高台且在可跳范围内：主动起跳追击
				if is_on_floor() and _jump_cd <= 0.0 and to_p.y < -36.0 and to_p.y > -120.0 and abs(to_p.x) < 130.0:
					velocity.y = -355.0
					_jump_cd = j_cd
				# 前方撞矮障碍自动跳
				elif is_on_floor() and is_on_wall() and _jump_cd <= 0.0:
					velocity.y = -320.0
					_jump_cd = j_cd
		move_and_slide()
		queue_redraw()
		return

	# 未警戒时平稳巡逻（主动避开毒池边缘，不往毒里走）
	_patrol_timer += delta
	var next_step = global_position + Vector2(_patrol_dir * 18.0, body_size.y * 0.5)
	if _patrol_timer > 2.0 or is_on_wall() or _point_in_hazard_pool(next_step):
		_patrol_dir = -_patrol_dir
		facing = _patrol_dir
		_patrol_timer = 0.0
	var idle_spd = 24.0 if (is_heavy or is_ranged) else 48.0
	velocity.x = move_toward(velocity.x, _patrol_dir * idle_spd, 420.0 * delta)
	move_and_slide()
	queue_redraw()

func _fire_attack(player: Node2D) -> void:
	_light_hit_streak = 0
	if is_ranged:
		_sniper_locked = false
		_attack_cd = 1.25
		var proj = ProjectileScript.new()
		proj.setup(global_position + _aim_dir * 12.0, _aim_dir, 560.0, self)
		proj.damage = 3
		get_parent().add_child(proj)
		JuiceManager.spawn_burst(get_parent(), global_position + _aim_dir * 12.0, _aim_dir, Color(1.0, 0.92, 0.45), 10, 0.18, 1.3)
		JuiceManager.play_swing_sfx(3)
	else:
		# 挥刀前窜压迫感（按楼层梯度动态缩放前窜冲量）
		velocity.x = _aim_dir.x * _slash_lunge
		# 敌方近战像素斩弧（橙红重装 / 猩红刀手）
		var arc_col = Color(1.0, 0.52, 0.25) if is_heavy else Color(1.0, 0.32, 0.40)
		PixelVfxScript.play(get_parent(), "katana_slash_1", global_position + _aim_dir * 22.0, _aim_dir.angle(), false, 1.15 if is_heavy else 1.0, arc_col, 1.0, 0.7, 0.0, 6)
		JuiceManager.play_swing_sfx(2 if is_heavy else 1)

		var was_parried = false
		if player != null and is_instance_valid(player):
			var dist = global_position.distance_to(player.global_position)
			var reach = 72.0 if is_heavy else 62.0
			if dist <= reach:
				if player.has_method("try_parry_incoming") and player.parry.is_active():
					var tier = player.try_parry_incoming("melee", self)
					if tier == "perfect":
						shield_intact = false  # 精准弹反直接破掉持盾兵的盾！
						_counter_poise_timer = 0.0
						apply_parry_stun(2.0, -_aim_dir)
						return
					elif tier == "normal":
						_counter_poise_timer = 0.0
						apply_parry_stun(0.55, -_aim_dir)
						return
				elif player.has_method("try_phase_evade") and player.movement.is_phase_evading():
					player.try_phase_evade()
					was_parried = true
				elif player.has_method("receive_enemy_hit"):
					var dmg = 3 if is_heavy else 2
					var src = "持盾重装近战" if is_heavy else "刀手近战"
					player.receive_enemy_hit(dmg, _aim_dir * (290.0 if is_heavy else 230.0) + Vector2(0, -140.0), src)

		# 刀手第 2 连斩追击（仅 2F 及以上启用）
		if not is_heavy and _combo_followup_left > 0 and not was_parried:
			_combo_followup_left -= 1
			if player != null and is_instance_valid(player):
				var dx = sign(player.global_position.x - global_position.x)
				if dx != 0.0:
					facing = dx
					_aim_dir = Vector2(dx, 0.0)
			_windup_timer = 0.24 if floor_tier >= 4 else 0.28
		else:
			_attack_cd = _slash_cooldown

func _is_in_fog() -> bool:
	var pnode = get_parent()
	if pnode != null and pnode.has_method("is_point_in_unrevealed_fog"):
		return pnode.is_point_in_unrevealed_fog(global_position)
	return false

func _point_in_hazard_pool(pt: Vector2) -> bool:
	for pool in get_tree().get_nodes_in_group("hazard_pools"):
		if is_instance_valid(pool) and pool.has_method("get_pool_rect"):
			if pool.get_pool_rect().grow(6.0).has_point(pt):
				return true
	return false

func _can_detect_player(player: Node2D) -> bool:
	if _is_in_fog():
		return false
	var max_sight = 430.0 if is_ranged else 290.0
	var to_p = player.global_position - global_position
	if to_p.length() > max_sight or abs(to_p.y) > 190.0:
		return false
	return _has_line_of_sight(player)

func _raycast_laser_end(dir: Vector2) -> Vector2:
	var space = get_world_2d().direct_space_state
	var target = global_position + dir * 440.0
	var ray = PhysicsRayQueryParameters2D.create(global_position, target, 1)
	ray.exclude = [self]
	var hit = space.intersect_ray(ray)
	return hit.position if not hit.is_empty() else target

func _get_player() -> Node2D:
	if _cached_player != null and is_instance_valid(_cached_player):
		return _cached_player
	var list = get_tree().get_nodes_in_group("player")
	_cached_player = list[0] if list.size() > 0 else null
	return _cached_player

func _has_line_of_sight(player: Node2D) -> bool:
	var space = get_world_2d().direct_space_state
	var ray = PhysicsRayQueryParameters2D.create(global_position, player.global_position, 1)
	ray.exclude = [self, player]
	return space.intersect_ray(ray).is_empty()

func _draw() -> void:
	if health.is_dead:
		_draw_foot_hp_bar()
		return
	if not auto_respawn and _is_in_fog():
		return
	if _floor_shadow_dist >= 0.0:
		var sk = clamp(1.0 - _floor_shadow_dist / 60.0, 0.18, 1.0)
		var sy = body_size.y * 0.5 + _floor_shadow_dist
		var sw = (14.5 if is_heavy else 10.5) * sk
		draw_set_transform(Vector2(0.0, sy), 0.0, Vector2(1.0, 0.25))
		draw_circle(Vector2.ZERO, sw, Color(0.0, 0.0, 0.0, 0.36 * sk))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var sc = health.visual_scale
	var sz = Vector2(body_size.x * sc.x, body_size.y * sc.y)
	var top_left = Vector2(-sz.x * 0.5, body_size.y * 0.5 - sz.y)

	# 施加顿帧高频卡肉抖动偏移！
	if _hit_vibe_offset != Vector2.ZERO:
		draw_set_transform(_hit_vibe_offset, 0.0, Vector2.ONE)

	var col = Color(0.68, 0.22, 0.92) if is_ranged else (Color(0.95, 0.44, 0.14) if is_heavy else Color(0.92, 0.18, 0.34))
	if health.hp_ratio() <= 0.4:
		col = col.darkened(0.28)
	if _stun_timer > 0.0:
		col = Color(0.75, 0.72, 0.35)
	var flash_st: int = health.get_flash_stage() if health.has_method("get_flash_stage") else (2 if health.is_flashing() else 0)
	if flash_st == 3:
		col = Color(1.0, 1.0, 1.0)
	elif flash_st == 2:
		col = Color(1.0, 0.62, 0.58)
	elif flash_st == 1:
		col = Color(0.72, 0.05, 0.12)

	# 三兵种差异化战术剪影（一眼区分：刀手 / 持盾重装 / 红线狙击手！）
	if is_heavy:
		# 持盾防暴重装兵：厚重肩甲 + 头盔面罩 + 高压电击锤
		draw_rect(Rect2(top_left.x, top_left.y + 5.0, sz.x, sz.y - 5.0), col.darkened(0.25))
		draw_rect(Rect2(top_left.x - 1.5, top_left.y + 4.0, sz.x + 3.0, 8.0), col)
		draw_rect(Rect2(-5.5, top_left.y - 1.0, 11.0, 7.0), col.darkened(0.1))
		var baton_tip = Vector2(-facing * 10.0, top_left.y - 6.0) if _windup_timer > 0.0 else Vector2(-facing * 8.0, top_left.y + 10.0)
		draw_line(Vector2(-facing * 4.0, top_left.y + 9.0), baton_tip, Color(1.0, 0.78, 0.28), 2.6)
	elif is_ranged:
		# 红线狙击手：兜帽风衣 + 长管电磁狙击枪随瞄准线实时转动！
		draw_rect(Rect2(top_left.x + 1.0, top_left.y + 6.0, sz.x - 2.0, sz.y - 6.0), col.darkened(0.2))
		var hood = PackedVector2Array([
			Vector2(-5.5, top_left.y + 7.0),
			Vector2(0.0, top_left.y - 2.0),
			Vector2(5.5, top_left.y + 7.0)
		])
		draw_colored_polygon(hood, col)
		var gun_dir = _aim_dir if _windup_timer > 0.0 else Vector2(facing, 0.0)
		draw_line(Vector2(0, top_left.y + 10.0), gun_dir * 16.0 + Vector2(0, top_left.y + 10.0), Color(0.75, 0.80, 0.88), 2.0)
	else:
		# 激进突击刀手：前倾猎杀体态 + 反手赤红战刃（前摇时红白高危闪烁，不抢金色）
		draw_rect(Rect2(top_left.x + 1.0, top_left.y + 6.0, sz.x - 2.0, sz.y - 6.0), col.darkened(0.18))
		draw_circle(Vector2(facing * 1.2, top_left.y + 3.5), 4.2, col)
		var blade_end = Vector2(-facing * 14.0, top_left.y + 2.0) if _windup_timer > 0.0 else Vector2(facing * 13.0, top_left.y + 13.0)
		draw_line(Vector2(facing * 3.0, top_left.y + 10.0), blade_end, Color(1.0, 0.85, 0.88) if _windup_timer <= 0.0 else Color(1.0, 0.24, 0.34), 2.2)

	# 浮空受击态：醒目青白反重力托环 + 上升气流线（一眼看清已被挑飞可追击！）
	if _juggle_timer > 0.0 and not is_on_floor():
		var pulse_j = 0.65 + 0.35 * sin(Time.get_ticks_msec() * 0.015)
		var foot_y = body_size.y * 0.5 + 3.0
		draw_line(Vector2(-12, foot_y), Vector2(12, foot_y), Color(0.32, 0.96, 1.0, 0.85 * pulse_j), 2.0)
		draw_line(Vector2(-7, foot_y + 4), Vector2(7, foot_y + 4), Color(0.75, 1.0, 1.0, 0.6 * pulse_j), 1.2)
		draw_line(Vector2(-sz.x * 0.5 - 4, 6), Vector2(-sz.x * 0.5 - 4, -12), Color(0.4, 0.95, 1.0, 0.55), 1.2)
		draw_line(Vector2(sz.x * 0.5 + 4, 6), Vector2(sz.x * 0.5 + 4, -12), Color(0.4, 0.95, 1.0, 0.55), 1.2)
	# 眼睛/目镜（警觉态用危险猩红，不再借用黄色）
	var eye_x = 2.6 * facing
	var eye_col = Color(1.0, 0.22, 0.34) if _alerted else Color(0.18, 0.18, 0.24)
	draw_rect(Rect2(Vector2(eye_x - 1.8, top_left.y + 3.0), Vector2(3.6, 2.2)), eye_col)

	# 持盾防暴兵：醒目的正面厚重青蓝能量防暴盾（盾碎消失！）
	if shield_intact and _stun_timer <= 0.0:
		var sx = facing * (sz.x * 0.5 + 3.0)
		draw_rect(Rect2(sx - 2.5, top_left.y + 1.0, 5.0, sz.y - 2.0), Color(0.22, 0.88, 1.0, 0.92))
		draw_rect(Rect2(sx - 1.0, top_left.y + 3.0, 2.0, sz.y - 6.0), Color(0.85, 0.98, 1.0))

	# 红线狙击手：锁定最后 0.22s 改用鲜红+纯白爆闪线（彻底杜绝与玩家金色语义串台）
	if is_ranged and _windup_timer > 0.0:
		var local_end = _sniper_lock_point - global_position
		if _sniper_locked:
			draw_line(Vector2.ZERO, local_end, Color(1.0, 0.16, 0.26, 0.95), 3.2)
			draw_line(Vector2.ZERO, local_end, Color(1.0, 1.0, 1.0, 1.0), 1.4)
		else:
			draw_line(Vector2.ZERO, local_end, Color(1.0, 0.15, 0.22, 0.65), 1.2)
	elif _windup_timer > 0.0:
		# 近战前摇统一收束到红/白爆闪警告
		var prog = 1.0 - (_windup_timer / max(_windup_duration, 0.05))
		var warn_col = Color(1.0, 0.94, 0.96, 0.98) if prog > 0.60 else Color(1.0, 0.18, 0.28, 0.90)
		draw_circle(Vector2(0, top_left.y - 8.0), 3.0 + prog * 3.2, warn_col)
		draw_line(Vector2.ZERO, _aim_dir * (12.0 + prog * 14.0), warn_col, 2.2)

	# 眩晕银白环星标记
	if _stun_timer > 0.0:
		var t = Time.get_ticks_msec() * 0.008
		for i in range(3):
			var a = t + i * (TAU / 3.0)
			draw_circle(Vector2(cos(a) * 10.0, top_left.y - 7.0 + sin(a) * 2.5), 2.0, Color(0.90, 0.96, 1.0))

	# 霸体危险红白描边 + 顶部强韧菱标（收束到红/白，金色专留给玩家正向爆发）
	if has_hyper_armor():
		var hpulse = 0.65 + 0.35 * sin(Time.get_ticks_msec() * 0.025)
		draw_rect(Rect2(top_left - Vector2(2.0, 2.0), sz + Vector2(4.0, 4.0)), Color(1.0, 0.20, 0.32, 0.95 * hpulse), false, 2.2)
		var apex = Vector2(0.0, top_left.y - 14.0)
		var ha_pts = PackedVector2Array([
			apex + Vector2(0, -4.5),
			apex + Vector2(4.0, 0),
			apex + Vector2(0, 4.5),
			apex + Vector2(-4.0, 0)
		])
		draw_colored_polygon(ha_pts, Color(1.0, 0.94, 0.96, 0.96))
		var ha_cl = ha_pts.duplicate()
		ha_cl.append(ha_pts[0])
		draw_polyline(ha_cl, Color(1.0, 0.18, 0.30, 0.95), 1.4, true)

	_draw_foot_hp_bar()

func _draw_foot_hp_bar() -> void:
	if not _hp_bar_shown or _is_in_fog():
		return
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var bw: float = 22.0 if is_heavy else 18.0
	var bh: float = 3.0
	var bx: float = -bw * 0.5
	# 紧贴脚底正下方 2~3px（外层 1px 纯黑实线边框顶边位于脚底 +2px，内条位于 +3px）
	var by: float = body_size.y * 0.5 + 3.0

	if health.is_dead:
		if _death_flash_timer <= 0.0 and _death_fade_timer <= 0.0:
			return
		var alpha: float = 1.0
		var seg_w: float = bw * _death_flash_ratio
		if _death_flash_timer <= 0.0:
			alpha = clampf(_death_fade_timer / DEATH_FADE_DURATION, 0.0, 1.0)
			seg_w *= (0.35 + 0.65 * alpha)
		draw_rect(Rect2(bx - 1.0, by - 1.0, bw + 2.0, bh + 2.0), Color(0.0, 0.0, 0.0, alpha))
		draw_rect(Rect2(bx, by, bw, bh), Color(0.16, 0.18, 0.22, alpha))
		if seg_w > 0.2:
			draw_rect(Rect2(bx, by, seg_w, bh), Color(1.0, 1.0, 1.0, alpha))
		return

	var max_f: float = float(maxi(1, health.max_hp))
	var hp_ratio: float = clampf(float(maxi(0, health.hp)) / max_f, 0.0, 1.0)
	var trail_ratio: float = clampf(trail_hp / max_f, hp_ratio, 1.0)

	# 1px 纯黑实线外框 + 暗灰底槽 + 纯白受击延迟条 + 高饱和鲜红当前血量（无圆角花边）
	draw_rect(Rect2(bx - 1.0, by - 1.0, bw + 2.0, bh + 2.0), Color(0.0, 0.0, 0.0, 1.0))
	draw_rect(Rect2(bx, by, bw, bh), Color(0.16, 0.18, 0.22, 1.0))
	if trail_ratio > hp_ratio:
		draw_rect(Rect2(bx, by, bw * trail_ratio, bh), Color(1.0, 1.0, 1.0, 1.0))
	if hp_ratio > 0.0:
		draw_rect(Rect2(bx, by, bw * hp_ratio, bh), Color(0.98, 0.10, 0.20, 1.0))
