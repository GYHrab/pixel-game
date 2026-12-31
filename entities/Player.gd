extends CharacterBody2D

const ZeroJudgementUltScript = preload("res://skills/ZeroJudgementUlt.gd")
const HammerQuakeSkillScript = preload("res://skills/HammerQuakeSkill.gd")
const SpearFlurrySkillScript = preload("res://skills/SpearFlurrySkill.gd")
const CyberOverdriveUltScript = preload("res://skills/CyberOverdriveUlt.gd")
const FleshCataclysmUltScript = preload("res://skills/FleshCataclysmUlt.gd")
const SuitAgentSprite2DScript = preload("res://components/SuitAgentSprite2D.gd")
const Hero000Sprite2DScript = preload("res://components/Hero000Sprite2D.gd")

signal tech_triggered(tech_name: String)
signal player_died()

@export var sandbox_auto_heal: bool = true
@export var use_pixel_sprite: bool = true
@export var use_suit_agent_2d: bool = false
@export var pixel_sprite_scale: float = 0.56

@onready var movement: MovementComponent = $MovementComponent
@onready var combat: CombatComponent = $CombatComponent
@onready var parry: ParryComponent = $ParryComponent
@onready var health: HealthComponent = $HealthComponent
@onready var innate_skill: SkillBase = $InnateSkill
@onready var loadout: LoadoutComponent = $LoadoutComponent
@onready var camera: Camera2D = $Camera2D
@onready var col_shape: CollisionShape2D = $CollisionShape2D

var evo_skill: SkillBase = null        # K 键进化路线技能插槽（进化树动态插拔）
var _synced_k_skill_id: String = ""    # 防止加进化点触发 save_changed 时误重建技能清空 CD
var _weapon_i_skills: Dictionary = {}  # 三把武器各自的 I 键专属技能（切武器同步切换！）
var _weapon_u_ults: Dictionary = {}    # 三把武器各自的 U 键专属终极大招（共享同一条过载能量槽！）
var _active_i_weapon_id: String = ""
var ultimate: UltimateBase = null      # 当前手持武器对应的 U 键终极大招
var held_prop: Node2D = null         # E 键拾取的投掷物（《武士零》风格瓶子/飞刃）

var body_size: Vector2 = Vector2(14, 22)
var visual_scale: Vector2 = Vector2.ONE
var visual_tilt: float = 0.0
var _cam_lookahead: Vector2 = Vector2.ZERO
var _swing_flash: float = 0.0
var _hurt_invuln: float = 0.0
var _current_aim: Vector2 = Vector2.RIGHT
var last_damage_source: String = "未知伤害"
var _ult_jump_buffer: float = 0.0
var _ult_dash_buffer: float = 0.0
var _floor_shadow_dist: float = 0.0

var _hero_2d: Hero000Sprite2D = null
var _suit_sprite_2d: Node2D = null

func _ready() -> void:
	add_to_group("player")
	set_collision_mask_value(4, true)  # 启用单向穿透平台碰撞层
	JuiceManager.register_camera(camera)
	health.max_hp = LoadoutComponent.DEFAULT_BASE_MAX_HP
	health.reset()
	if loadout:
		loadout.set_base_max_hp(LoadoutComponent.DEFAULT_BASE_MAX_HP)
		loadout.first_equip_quote.connect(func(q: String): emit_signal("tech_triggered", q))
		loadout.synergy_triggered.connect(func(s: String): emit_signal("tech_triggered", s))

	movement.jumped.connect(_on_jumped)
	movement.bhopped.connect(_on_bhopped)
	movement.wall_jumped.connect(_on_wall_jumped)
	movement.dashed.connect(_on_dashed)
	movement.phase_dashed.connect(_on_phase_dashed)
	movement.phase_evaded.connect(_on_phase_evaded)
	movement.dash_jumped.connect(_on_dash_jumped)
	movement.landed.connect(_on_landed)
	combat.attack_started.connect(_on_attack_started)
	combat.attack_hit.connect(_on_attack_hit)
	combat.pogo_bounced.connect(_on_pogo_bounced)
	combat.charge_tier_reached.connect(_on_charge_tier_reached)
	combat.charge_released.connect(_on_charge_released)
	combat.charge_expired.connect(_on_charge_expired)
	combat.combo_tech_triggered.connect(func(txt: String): emit_signal("tech_triggered", txt))
	combat.weapon_switched.connect(_on_weapon_switched)
	parry.parry_started.connect(_on_parry_started)
	parry.parry_normal.connect(_on_parry_normal)
	parry.parry_perfect.connect(_on_parry_perfect)
	health.died.connect(_on_player_died)
	if innate_skill:
		innate_skill.skill_cast.connect(_on_skill_cast)
		_weapon_i_skills["katana"] = innate_skill
	var hq = HammerQuakeSkillScript.new()
	add_child(hq)
	hq.skill_cast.connect(_on_skill_cast)
	_weapon_i_skills["hammer"] = hq
	var sf = SpearFlurrySkillScript.new()
	add_child(sf)
	sf.skill_cast.connect(_on_skill_cast)
	_weapon_i_skills["spear"] = sf

	# 三把武器各自绑定专属 U 键大招（共享同一条 100% 过载能量槽，满能量随时切武器选大招！）
	var u_katana = ZeroJudgementUltScript.new()
	u_katana.ult_name = "零号裁决"
	add_child(u_katana)
	_weapon_u_ults["katana"] = u_katana

	var u_hammer = FleshCataclysmUltScript.new()
	u_hammer.ult_name = "赤巢震岳"
	add_child(u_hammer)
	_weapon_u_ults["hammer"] = u_hammer

	var u_spear = CyberOverdriveUltScript.new()
	u_spear.ult_name = "曜石轨炮龙枪"
	add_child(u_spear)
	_weapon_u_ults["spear"] = u_spear

	for u_inst in _weapon_u_ults.values():
		u_inst.ultimate_ready.connect(func():
			if ultimate == u_inst:
				emit_signal("tech_triggered", "★ 过载能量 100%% — 按 [U] 释放「%s」!" % u_inst.ult_name)
		)
		u_inst.ultimate_started.connect(func(n: String):
			emit_signal("tech_triggered", n)
			if SaveManager.has_evo_node("flesh_3") and health and health.hp < health.max_hp:
				health.hp = min(health.hp + 1, health.max_hp)
		)

	_sync_weapon_skills()

	# 从 SaveManager 永久进化树自动挂载当前选定的 K 键主动进化技！
	_sync_k_skill_from_save()
	if not SaveManager.save_changed.is_connected(_sync_k_skill_from_save):
		SaveManager.save_changed.connect(_sync_k_skill_from_save)

	_setup_pixel_sprite()


func _setup_pixel_sprite() -> void:
	if not use_pixel_sprite:
		return
	_suit_sprite_2d = SuitAgentSprite2DScript.new()
	add_child(_suit_sprite_2d)
	_suit_sprite_2d.visible = use_suit_agent_2d

	_hero_2d = Hero000Sprite2DScript.new()
	_hero_2d.visible = not use_suit_agent_2d
	add_child(_hero_2d)
	if _hero_2d.has_signal("active_frame"):
		_hero_2d.active_frame.connect(_on_hero_active_frame)

func _on_hero_active_frame(anim_name: String, frame_idx: int) -> void:
	if combat != null:
		combat.on_hero_active_frame(anim_name, frame_idx)


func play_hero_anim(anim_name: String, duration: float, force_restart: bool = true) -> void:
	if _hero_2d != null and not use_suit_agent_2d:
		_hero_2d.play_override(anim_name, duration, force_restart)


func spawn_pixel_ghost(world_parent: Node, world_pos: Vector2, col: Color, duration: float = 0.22) -> void:
	if _hero_2d != null and not use_suit_agent_2d:
		_hero_2d.spawn_ghost(world_parent, world_pos, col, duration)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and int(event.physical_keycode) == KEY_F6:
		use_suit_agent_2d = not use_suit_agent_2d
		if _suit_sprite_2d:
			_suit_sprite_2d.visible = use_pixel_sprite and use_suit_agent_2d
		if _hero_2d:
			_hero_2d.visible = use_pixel_sprite and not use_suit_agent_2d
		emit_signal("tech_triggered", "切换角色：西装特工纯2D [F6]" if use_suit_agent_2d else "切换角色：000号默认像素 [F6]")
		get_viewport().set_input_as_handled()


func _update_pixel_sprite(delta: float) -> void:
	var ct = combat.charge_tier if (combat and combat.is_charging) else 0
	if _suit_sprite_2d != null:
		_suit_sprite_2d.visible = use_pixel_sprite and use_suit_agent_2d
		if _suit_sprite_2d.visible:
			_suit_sprite_2d.update_state(delta, movement.facing, velocity, is_on_floor(), visual_scale, visual_tilt, health.is_flashing(), movement.is_phase_evading(), ct)
	if _hero_2d == null:
		return
	_hero_2d.visible = use_pixel_sprite and not use_suit_agent_2d
	if not _hero_2d.visible:
		return

	var wid: String = combat.get_active_weapon_id() if combat else "katana"
	var has_rope: bool = is_instance_valid(movement.active_rope) if movement else false
	var is_meteor: bool = combat._meteor_slam_active if combat else false
	_hero_2d.update_state(
		delta,
		wid,
		movement.facing,
		velocity,
		is_on_floor(),
		is_on_wall_only(),
		movement.is_crouching,
		has_rope,
		combat.is_charging if combat else false,
		ct,
		is_meteor,
		visual_scale,
		visual_tilt,
		health.is_flashing(),
		movement.is_phase_evading()
	)

func _sync_weapon_skills() -> void:
	if combat == null:
		return
	var wid = combat.get_active_weapon_id()
	if wid == _active_i_weapon_id and is_instance_valid(innate_skill) and is_instance_valid(ultimate):
		return
	# 大招正在演出中时暂不切换 ultimate 引用，防止演出中断
	if is_instance_valid(ultimate) and ultimate.is_casting:
		return
	var shared_energy = ultimate.energy if is_instance_valid(ultimate) else 0.0
	_active_i_weapon_id = wid
	if _weapon_i_skills.has(wid):
		innate_skill = _weapon_i_skills[wid]
	if _weapon_u_ults.has(wid):
		ultimate = _weapon_u_ults[wid]
		ultimate.energy = shared_energy

func set_evo_skill(new_skill: SkillBase) -> void:
	if is_instance_valid(evo_skill):
		evo_skill.queue_free()
	evo_skill = new_skill
	if evo_skill:
		add_child(evo_skill)
		evo_skill.skill_cast.connect(_on_skill_cast)

func _sync_k_skill_from_save() -> void:
	var kid = SaveManager.equipped_k_skill
	if kid == "" or not SaveManager.is_k_skill_unlocked(kid):
		if _synced_k_skill_id != "" or is_instance_valid(evo_skill):
			_synced_k_skill_id = ""
			set_evo_skill(null)
		return
	if kid == _synced_k_skill_id and is_instance_valid(evo_skill):
		return
	var kd = SkillTreeDB.get_k_skill_data(kid)
	if kd.is_empty():
		_synced_k_skill_id = ""
		set_evo_skill(null)
		return
	var scr = load(kd["script_path"])
	if scr:
		_synced_k_skill_id = kid
		var inst = scr.new()
		set_evo_skill(inst)

func notify_enemy_killed() -> void:
	if innate_skill:
		innate_skill.on_enemy_killed()
	if evo_skill:
		evo_skill.on_enemy_killed()
	if loadout and loadout.has_kill_dash_refresh() and movement:
		movement.refresh_air_mobility()

func try_parry_incoming(kind: String, source: Node) -> String:
	return parry.evaluate_incoming(kind, source)

func try_phase_evade() -> bool:
	if not movement.is_phase_evading():
		return false
	movement.trigger_phase_evade()
	return true

func grant_invuln(duration: float) -> void:
	_hurt_invuln = max(_hurt_invuln, duration)

func receive_enemy_hit(amount: int, knockback: Vector2, source: String = "近战") -> void:
	if _hurt_invuln > 0.0:
		return
	last_damage_source = source
	# 电容回充胸甲临时护盾优先抵挡伤害！
	if loadout and loadout.try_absorb_shield():
		_hurt_invuln = 0.45
		JuiceManager.spawn_shockwave(get_parent(), global_position, 34.0, 3.5, Color(0.25, 0.95, 1.0), 0.18)
		JuiceManager.play_parry_sfx(false)
		return
	_hurt_invuln = 0.42
	if _hero_2d:
		_hero_2d.trigger_hurt(0.24)
	if _suit_sprite_2d:
		_suit_sprite_2d.trigger_hurt(0.22)
	var burst_col = Color(1.0, 0.25, 0.35)
	if source.find("毒") >= 0:
		burst_col = Color(0.35, 1.0, 0.30)
	elif source.find("狙") >= 0:
		burst_col = Color(1.0, 0.92, 0.35)
	health.take_damage(amount, knockback, true)
	JuiceManager.spawn_burst(get_parent(), global_position, Vector2.UP, burst_col, 10, 0.22, 1.1)
	velocity = knockback
	JuiceManager.hitstop(0.06)
	JuiceManager.shake(6.5)
	JuiceManager.play_hit_sfx(1, false)
	if health.hp > 0 and health.hp <= 2:
		emit_signal("tech_triggered", "低血警告! HP %d/%d" % [health.hp, health.max_hp])

func _on_player_died(_pos: Vector2) -> void:
	if sandbox_auto_heal:
		# 练习场自动回满血，不打断手感调试
		health.reset()
		_hurt_invuln = 0.8
		emit_signal("tech_triggered", "练习场自动回满血")
	else:
		# 正式关卡真实死亡：锁定移动并通知关卡结算
		movement.set_locked(true)
		combat.cancel_charge()
		velocity = Vector2.ZERO
		visible = false
		JuiceManager.spawn_burst(get_parent(), global_position, Vector2.UP, Color(1.0, 0.2, 0.35), 24, 0.45, 1.4)
		JuiceManager.hitstop(0.14)
		JuiceManager.shake(10.0)
		emit_signal("player_died")

func _physics_process(delta: float) -> void:
	if health.is_dead and not sandbox_auto_heal:
		return
	# 局部顿帧：只冻结主角自身动作与物理，VFX / 粒子 / 其他敌人照常全速运行
	if JuiceManager.is_actor_frozen(self):
		return
	_hurt_invuln = max(0.0, _hurt_invuln - delta)

	var input_x = Input.get_axis("move_left", "move_right")
	var up_held = Input.is_action_pressed("aim_up")
	var down_held = Input.is_action_pressed("aim_down")
	var jump_pressed = Input.is_action_just_pressed("jump")
	var jump_held = Input.is_action_pressed("jump")
	var dash_pressed = Input.is_action_just_pressed("dash")
	var attack_pressed = Input.is_action_just_pressed("attack")
	var attack_held = Input.is_action_pressed("attack")
	var parry_pressed = Input.is_action_just_pressed("parry")
	var innate_pressed = Input.is_action_just_pressed("skill")
	var evo_pressed = Input.is_action_just_pressed("evo_skill")
	var switch_pressed = Input.is_action_just_pressed("switch_weapon")
	var slot1_pressed = Input.is_action_just_pressed("weapon_slot_1")
	var slot2_pressed = Input.is_action_just_pressed("weapon_slot_2")
	var slot3_pressed = Input.is_action_just_pressed("weapon_slot_3")
	var slot_any_pressed = slot1_pressed or slot2_pressed or slot3_pressed
	var ult_pressed = Input.is_action_just_pressed("ultimate")

	# U 键终极大招时间轴更新（大招演出期间暂停普通输入，保证无敌演出完整流畅）
	if ultimate:
		if sandbox_auto_heal and not ultimate.is_ready() and not ultimate.is_casting:
			ultimate.add_energy(22.0 * delta)  # 练功沙盒自动快充，方便随时按 U 爽测大招！
		ultimate.tick(delta)
		if ultimate.is_casting:
			var ult_real_dt = delta / max(Engine.time_scale, 0.01)
			_ult_jump_buffer = max(0.0, _ult_jump_buffer - ult_real_dt)
			_ult_dash_buffer = max(0.0, _ult_dash_buffer - ult_real_dt)
			if jump_pressed:
				_ult_jump_buffer = 0.22
			if dash_pressed:
				_ult_dash_buffer = 0.22
			visual_scale = visual_scale.lerp(Vector2.ONE, 14.0 * ult_real_dt)
			_update_pixel_sprite(ult_real_dt)
			queue_redraw()
			return
		if ult_pressed:
			if ultimate.is_ready():
				combat.cancel_charge()
				movement.cancel_dash_for_action()
				ultimate.try_cast({"body": self, "aim": _current_aim})
				return
			else:
				emit_signal("tech_triggered", "过载能量不足 (%d%%)" % int(ultimate.energy))

	# 消费大招演出结束前按下的跳/冲刺缓冲，防止演出收尾丢键
	if _ult_jump_buffer > 0.0:
		jump_pressed = true
		_ult_jump_buffer = 0.0
	if _ult_dash_buffer > 0.0:
		dash_pressed = true
		_ult_dash_buffer = 0.0

	# E 键：拾取或投掷场景道具（不与箱子/武器架冲突）
	if Input.is_action_just_pressed("interact"):
		_handle_prop_interact(input_x)

	# 蓄力期间或刚松手蓄力时启用全 8 方向精准瞄准（地面也能 W/W+D/S+D/S 全 8 方向蓄力出招！）
	_current_aim = _get_8dir_aim(input_x) if (combat.is_charging or attack_held) else _get_keyboard_aim(input_x)

	# 冲刺、弹反、技能或切武器随时可取消蓄力
	if (dash_pressed or parry_pressed or innate_pressed or evo_pressed or switch_pressed or slot_any_pressed) and combat.is_charging:
		combat.cancel_charge()

	if slot1_pressed:
		combat.try_switch_to_slot(0, _current_aim)
	elif slot2_pressed:
		combat.try_switch_to_slot(1, _current_aim)
	elif slot3_pressed:
		combat.try_switch_to_slot(2, _current_aim)
	elif switch_pressed:
		combat.try_switch_weapon(_current_aim)

	if parry_pressed:
		movement.cancel_dash_for_action()
		if parry.try_parry():
			combat._attack_buffer = 0.0
			combat._attack_cd = max(combat._attack_cd, 0.12)
	parry.tick(delta)

	# I 键武器专属技能 & U 键武器专属大招随武器同步切换（三把武器 I 技能冷却并行运转）
	_sync_weapon_skills()
	var real_delta = delta / max(Engine.time_scale, 0.01)
	var cd_mult = loadout.get_cd_speed_mult() if loadout else 1.0
	for sk in _weapon_i_skills.values():
		if is_instance_valid(sk):
			sk.tick(real_delta * cd_mult)
	if innate_skill and innate_pressed:
		var aim8 = _get_8dir_aim(input_x)
		if innate_skill.try_cast({"body": self, "aim": aim8}):
			visual_scale = Vector2(1.55, 0.58)
	if evo_skill:
		evo_skill.tick(real_delta * cd_mult)
		if evo_pressed:
			var aim8 = _get_8dir_aim(input_x)
			if evo_skill.try_cast({"body": self, "aim": aim8}):
				visual_scale = Vector2(1.45, 0.65)
	elif evo_pressed:
		emit_signal("tech_triggered", "K 进化技未解锁 — 回安全屋进化终端点亮")

	# 子弹时间（Shift+S 慢放）玩家独立时间流速补偿：敌人与子弹降至 0.28x，主角自身保持 ~0.64x 利落收割！
	var p_dt = delta
	if JuiceManager.is_in_slowmo() and not JuiceManager.is_in_hitstop():
		p_dt = min(real_delta * 0.64, delta * 2.3)

	# 同帧 Shift+J 优先判定冲刺斩：先跑 movement 触发冲刺与 notify_dashed()，再跑 combat 出冲刺突刺
	if dash_pressed and attack_pressed:
		movement.tick(p_dt, input_x, up_held, down_held, jump_pressed, jump_held, dash_pressed, combat.is_charging)
		combat.tick(p_dt, attack_pressed, attack_held, _current_aim)
	else:
		combat.tick(p_dt, attack_pressed, attack_held, _current_aim)
		# 蓄力期间由 MovementComponent 统一限制水平微调与空中缓降
		movement.tick(p_dt, input_x, up_held, down_held, jump_pressed, jump_held, dash_pressed, combat.is_charging)

	# 同步下蹲碰撞箱高度（脚底紧贴地面）
	var rect_shape = col_shape.shape as RectangleShape2D
	if rect_shape:
		if movement.is_crouching:
			rect_shape.size = Vector2(14, 13)
			col_shape.position = Vector2(0, 4.5)
		else:
			rect_shape.size = Vector2(14, 22)
			col_shape.position = Vector2.ZERO

	_swing_flash = max(0.0, _swing_flash - delta)
	var target_scale = Vector2(1.22, 0.58) if movement.is_crouching else (Vector2(0.84, 1.18) if movement.is_fast_falling else Vector2.ONE)
	visual_scale = visual_scale.lerp(target_scale, 18.0 * delta)
	var target_tilt = -movement.active_rope.sway_angle * 0.9 if is_instance_valid(movement.active_rope) else clamp(velocity.x / 1800.0, -0.22, 0.22)
	visual_tilt = lerpf(visual_tilt, target_tilt, 18.0 * delta)

	var target_ahead = Vector2(clamp(velocity.x * 0.11, -38.0, 38.0), clamp(velocity.y * 0.04, -14.0, 18.0))
	_cam_lookahead = _cam_lookahead.lerp(target_ahead, 6.5 * delta)
	camera.position = _cam_lookahead

	# 计算脚底到地面的接触阴影距离（落地为0，腾空随高度缩小变淡）
	if is_on_floor():
		_floor_shadow_dist = 0.0
	else:
		var space = get_world_2d().direct_space_state
		var foot_p = global_position + Vector2(0.0, body_size.y * 0.5)
		var q_sh = PhysicsRayQueryParameters2D.create(foot_p, foot_p + Vector2(0.0, 68.0), 9)
		q_sh.exclude = [self]
		var sh_hit = space.intersect_ray(q_sh)
		_floor_shadow_dist = (sh_hit.position.y - foot_p.y) if not sh_hit.is_empty() else -1.0

	_update_pixel_sprite(delta)
	queue_redraw()

func _get_keyboard_aim(input_x: float) -> Vector2:
	# 8 方向精准出刀：支持 W+A/D 斜上斩、空中 S+A/D 斜下劈；地面单按 S 保持水平出刀不砍地板
	var vy = 0.0
	if Input.is_action_pressed("aim_up"):
		vy = -1.0
	elif Input.is_action_pressed("aim_down") and not is_on_floor():
		vy = 1.0
	var vx = sign(input_x) if input_x != 0.0 else (0.0 if vy != 0.0 else movement.facing)
	return Vector2(vx, vy).normalized()

func _get_8dir_aim(input_x: float) -> Vector2:
	var vy = 0.0
	if Input.is_action_pressed("aim_up"):
		vy = -1.0
	elif Input.is_action_pressed("aim_down"):
		vy = 1.0
	var vx = sign(input_x) if input_x != 0.0 else (0.0 if vy != 0.0 else movement.facing)
	return Vector2(vx, vy).normalized()

func _on_attack_hit(_target: Node, combo_step: int, is_kill: bool) -> void:
	if ultimate:
		var u_mult = (loadout.get_ult_charge_mult() if loadout else 1.0) * (1.25 if SaveManager.has_evo_node("cyber_3") else 1.0)
		ultimate.add_energy((ultimate.heavy_energy_gain if combo_step >= 3 else ultimate.hit_energy_gain) * u_mult)
		if is_kill:
			ultimate.add_energy(ultimate.kill_energy_gain * u_mult)
	if is_kill:
		notify_enemy_killed()

func _on_skill_cast(s_name: String) -> void:
	emit_signal("tech_triggered", "发动 %s!" % s_name)

func _handle_prop_interact(input_x: float) -> void:
	# 站在未开启的插件箱或武器架旁按 E 时优先交互，不误甩手里的投掷瓶
	for ch in get_tree().get_nodes_in_group("chests"):
		if is_instance_valid(ch) and ch.has_method("can_open") and ch.can_open(global_position):
			return
	for wr in get_tree().get_nodes_in_group("weapon_racks"):
		if is_instance_valid(wr) and wr.has_method("can_take") and wr.can_take(global_position):
			return
	if is_instance_valid(held_prop):
		var dir = _get_8dir_aim(input_x)
		held_prop.throw_from(global_position + dir * 10.0, dir)
		held_prop = null
		emit_signal("tech_triggered", "甩出投掷物!")
		return
	var best: Node2D = null
	var best_d: float = 38.0
	for prop in get_tree().get_nodes_in_group("throwables"):
		if is_instance_valid(prop) and not prop.is_held and not prop.is_thrown:
			var d = global_position.distance_to(prop.global_position)
			if d <= best_d:
				best_d = d
				best = prop
	if best != null:
		best.pickup()
		held_prop = best
		emit_signal("tech_triggered", "拾取 [%s] (再按E投掷)" % best.prop_label)

func _on_parry_started() -> void:
	visual_scale = Vector2(1.18, 0.9)
	if _hero_2d:
		_hero_2d.trigger_parry(0.24)
	if _suit_sprite_2d:
		_suit_sprite_2d.trigger_parry(0.24)

func _on_parry_normal(_kind: String, _source: Node) -> void:
	visual_scale = Vector2(1.3, 0.78)
	if loadout:
		var extra_cd = loadout.on_any_parry()
		if extra_cd > 0.0:
			if innate_skill:
				innate_skill.reduce_cooldown(extra_cd)
			if evo_skill:
				evo_skill.reduce_cooldown(extra_cd)
	JuiceManager.hitstop(0.06)
	JuiceManager.shake(4.5)
	JuiceManager.spawn_shockwave(get_parent(), global_position, 34.0, 3.5, Color(0.35, 0.95, 1.0), 0.18)
	JuiceManager.spawn_burst(get_parent(), global_position, _current_aim, Color(0.5, 0.98, 1.0), 10, 0.2)
	JuiceManager.play_parry_sfx(false)
	if ultimate:
		var bonus_e = 10.0 if SaveManager.has_evo_node("cyber_1") else 0.0
		ultimate.add_energy(ultimate.normal_parry_gain + bonus_e)

func _on_parry_perfect(_kind: String, _source: Node) -> void:
	# 精准弹反超高正反馈：下一次点J直出满蓄力重击 + 刷新冲刺/二段跳 + 强顿帧 + 金色冲击波 + 金属“叮！”
	visual_scale = Vector2(1.48, 0.68)
	if _hero_2d:
		_hero_2d.trigger_parry(0.28)
		spawn_pixel_ghost(get_parent(), global_position, Color(1.0, 0.92, 0.28), 0.26)
	combat.grant_perfect_counter()
	movement.refresh_air_mobility()
	if innate_skill:
		innate_skill.on_perfect_parry()
	if evo_skill:
		evo_skill.on_perfect_parry()
	if loadout:
		var extra_cd = loadout.on_any_parry()
		if extra_cd > 0.0:
			if innate_skill:
				innate_skill.reduce_cooldown(extra_cd)
			if evo_skill:
				evo_skill.reduce_cooldown(extra_cd)
	JuiceManager.hitstop(0.13)
	JuiceManager.shake(9.5)
	JuiceManager.spawn_shockwave(get_parent(), global_position, 56.0, 6.0, Color(1.0, 0.9, 0.25), 0.25)
	JuiceManager.spawn_burst(get_parent(), global_position, _current_aim, Color(1.0, 0.92, 0.3), 18, 0.3, 1.35)
	JuiceManager.play_parry_sfx(true)
	JuiceManager.play_charge_ready_sfx(3)  # 满蓄反击上膛提示音（配合 HUD 主武器框金光脉冲双信号！）
	if ultimate:
		var bonus_e = 10.0 if SaveManager.has_evo_node("cyber_1") else 0.0
		ultimate.add_energy(ultimate.perfect_parry_gain + bonus_e)

func _on_attack_started(combo_step: int, aim: Vector2) -> void:
	_swing_flash = 0.09
	if _hero_2d:
		_hero_2d.trigger_attack(combat.get_active_weapon_id(), combo_step, aim, is_on_floor(), combo_step >= 3, 0.22)
		if combo_step >= 3:
			var g_col := Color(1.0, 0.28, 0.78) if combat.get_active_weapon_id() == "katana" else (Color(1.0, 0.45, 0.16) if combat.get_active_weapon_id() == "hammer" else Color(0.24, 1.0, 0.82))
			spawn_pixel_ghost(get_parent(), global_position - aim * 5.0, g_col, 0.20)
	if _suit_sprite_2d:
		_suit_sprite_2d.trigger_slash(0.22, combo_step, false)
	visual_scale = Vector2(1.38, 0.72) if combo_step == 3 else Vector2(1.22, 0.84)

func _on_pogo_bounced() -> void:
	movement.refresh_air_mobility()
	visual_scale = Vector2(0.72, 1.38)

func _on_charge_tier_reached(tier: int) -> void:
	visual_scale = Vector2(1.16 + float(tier) * 0.08, 0.88 - float(tier) * 0.06)
	var col = Color(0.3, 0.92, 1.0) if tier == 1 else (Color(1.0, 0.3, 0.85) if tier == 2 else Color(1.0, 0.96, 0.45))
	JuiceManager.spawn_shockwave(get_parent(), global_position, 18.0 + float(tier) * 10.0, 2.0 + float(tier), col, 0.16)
	if tier == 3:
		JuiceManager.shake(2.5)

func _on_charge_released(tier: int, _is_perfect: bool, aim: Vector2) -> void:
	_swing_flash = 0.12 + float(tier) * 0.03
	if _hero_2d:
		_hero_2d.trigger_charge_release(combat.get_active_weapon_id(), tier, aim)
		var g_col := Color(1.0, 0.92, 0.35) if tier >= 3 else (Color(1.0, 0.28, 0.80) if tier == 2 else Color(0.25, 0.95, 1.0))
		spawn_pixel_ghost(get_parent(), global_position - aim * 8.0, g_col, 0.26)
	if _suit_sprite_2d:
		_suit_sprite_2d.trigger_slash(0.28, 3, tier >= 2)
	visual_scale = Vector2(1.32 + float(tier) * 0.1, 0.78 - float(tier) * 0.05)

func _on_charge_expired() -> void:
	visual_scale = Vector2(0.9, 1.05)

func _on_jumped(is_double: bool) -> void:
	visual_scale = Vector2(0.74, 1.32)
	if _hero_2d:
		_hero_2d.trigger_jump(is_double)
	var col = Color(0.4, 0.95, 1.0) if is_double else Color(0.85, 0.92, 1.0)
	JuiceManager.spawn_burst(get_parent(), global_position + Vector2(0, 10), Vector2.DOWN, col, 6, 0.18)
	if is_double and loadout:
		loadout.trigger_spring_shockwave(get_parent(), global_position)

func _on_bhopped(_speed: float) -> void:
	visual_scale = Vector2(0.7, 1.38)
	JuiceManager.spawn_burst(get_parent(), global_position + Vector2(0, 10), Vector2.DOWN, Color(1.0, 0.9, 0.25), 10, 0.22)
	JuiceManager.shake(2.0)

func _on_wall_jumped(normal: Vector2, is_boosted: bool) -> void:
	visual_scale = Vector2(0.7, 1.35)
	if _hero_2d:
		_hero_2d.trigger_jump(false)
	var col = Color(1.0, 0.85, 0.25) if is_boosted else Color(0.3, 1.0, 0.85)
	JuiceManager.spawn_burst(get_parent(), global_position - normal * 6.0, normal, col, 10 if is_boosted else 7, 0.22)
	if loadout:
		loadout.trigger_spring_shockwave(get_parent(), global_position)
	if is_boosted:
		JuiceManager.shake(2.5)

func _on_dashed(dir: Vector2) -> void:
	visual_scale = Vector2(0.72, 1.42) if abs(dir.y) > abs(dir.x) else Vector2(1.42, 0.68)
	if _hero_2d:
		_hero_2d.trigger_dash(0.18)
	if _suit_sprite_2d:
		_suit_sprite_2d.trigger_dash(0.22)
	combat.notify_dashed()
	JuiceManager.spawn_burst(get_parent(), global_position, -dir, Color(0.2, 0.95, 1.0), 8, 0.2)

func _on_phase_dashed(dir: Vector2) -> void:
	visual_scale = Vector2(1.55, 0.52)
	if _hero_2d:
		_hero_2d.trigger_dash(0.22)
	combat.notify_dashed()
	JuiceManager.spawn_burst(get_parent(), global_position + Vector2(0, 6), -dir, Color(0.7, 0.38, 1.0), 10, 0.22)

func _on_weapon_switched(weapon_id: String, is_cancel_entry: bool) -> void:
	visual_scale = Vector2(1.3, 0.8)
	if is_cancel_entry and _hero_2d:
		if weapon_id == "hammer":
			_hero_2d.play_override("hammer_meteor" if not is_on_floor() else "hammer_quake_slam", 0.28, true)
		elif weapon_id == "spear":
			_hero_2d.play_override("spear_slash_3", 0.24, true)
		else:
			_hero_2d.play_override("katana_slash_3", 0.24, true)
		spawn_pixel_ghost(get_parent(), global_position, Color(1.0, 0.90, 0.32), 0.22)

func _on_phase_evaded() -> void:
	# Shift+S 极限闪避成功：触发酷炫子弹时间慢放（超频反应眼延长至 0.85s）+ 紫色冲击波 + 返还 50% 冲刺 CD！
	var dur = loadout.get_slowmo_duration() if loadout else 0.42
	JuiceManager.trigger_slowmo(dur, 0.28)
	JuiceManager.shake(3.5)
	JuiceManager.spawn_shockwave(get_parent(), global_position, 38.0, 3.5, Color(0.75, 0.4, 1.0), 0.18)
	JuiceManager.spawn_burst(get_parent(), global_position, Vector2.UP, Color(0.75, 0.5, 1.0), 14, 0.24)
	JuiceManager.play_phase_sfx()
	if ultimate:
		ultimate.add_energy(ultimate.phase_evade_gain)

func _on_dash_jumped(dir: Vector2) -> void:
	visual_scale = Vector2(1.45, 0.68)
	JuiceManager.spawn_burst(get_parent(), global_position + Vector2(0, 10), -dir + Vector2.UP, Color(1.0, 0.95, 0.35), 12, 0.24)
	JuiceManager.shake(2.8)

func _on_landed(impact_speed: float) -> void:
	var squash = clamp(impact_speed / 500.0, 0.12, 0.35)
	visual_scale = Vector2(1.0 + squash, 1.0 - squash * 0.8)
	if _hero_2d:
		_hero_2d.trigger_land(impact_speed)
	JuiceManager.spawn_burst(get_parent(), global_position + Vector2(0, 11), Vector2.UP, Color(0.7, 0.8, 0.9), 5, 0.14)

func _draw() -> void:
	# 脚底动态贴地接触阴影（彻底消除人物悬空贴纸感）
	if _floor_shadow_dist >= 0.0:
		var sk = clamp(1.0 - _floor_shadow_dist / 68.0, 0.20, 1.0)
		var sy = body_size.y * 0.5 + _floor_shadow_dist
		draw_set_transform(Vector2(0.0, sy), 0.0, Vector2(1.0, 0.25))
		draw_circle(Vector2.ZERO, 12.0 * sk, Color(0.0, 0.0, 0.0, 0.34 * sk))
		draw_circle(Vector2.ZERO, 7.5 * sk, Color(0.0, 0.0, 0.0, 0.28 * sk))

	draw_set_transform(Vector2.ZERO, visual_tilt, Vector2.ONE)
	var sz = Vector2(body_size.x * visual_scale.x, body_size.y * visual_scale.y)
	var f = movement.facing

	# ===== 000号 剧本剪影（当启用纯 2D 逐帧像素精灵时跳过旧灰盒火柴人） =====
	if (_hero_2d == null and _suit_sprite_2d == null) or not use_pixel_sprite:
		var phase_a = 0.46 if movement.is_phase_evading() else 1.0
		var gown_col = Color(0.76, 0.85, 0.93, phase_a)
		var stripe_col = Color(0.26, 0.46, 0.72, phase_a)
		if movement.is_phase_evading():
			gown_col = Color(0.62, 0.42, 1.0, phase_a)
			stripe_col = Color(0.38, 0.22, 0.78, phase_a)
		elif health.is_flashing():
			gown_col = Color(1.0, 0.35, 0.42, 1.0)
			stripe_col = Color(1.0, 0.75, 0.78, 1.0)

		# 赤脚微步态（奔跑时交替起伏）
		var step = sin(Time.get_ticks_msec() * 0.022) * 1.6 if (is_on_floor() and abs(velocity.x) > 35.0) else 0.0
		var foot_col = Color(0.84, 0.72, 0.66, phase_a)
		draw_rect(Rect2(-4.5, body_size.y * 0.5 - 2.5 + step * 0.5, 3.5, 2.5), foot_col)
		draw_rect(Rect2(1.2, body_size.y * 0.5 - 2.5 - step * 0.5, 3.5, 2.5), foot_col)

		# 病号服躯干 + 两条竖纹
		var torso_h = max(8.0, sz.y - 7.5)
		var torso_y = body_size.y * 0.5 - 2.2 - torso_h
		draw_rect(Rect2(-sz.x * 0.44, torso_y, sz.x * 0.88, torso_h), gown_col)
		draw_line(Vector2(-sz.x * 0.18, torso_y + 1.0), Vector2(-sz.x * 0.18, torso_y + torso_h), stripe_col, 1.4)
		draw_line(Vector2(sz.x * 0.18, torso_y + 1.0), Vector2(sz.x * 0.18, torso_y + torso_h), stripe_col, 1.4)

		# 飘动病历腕带 / 领巾（随速度反向飘曳，超速变金、瞬身变紫、平时发黄/青光）
		var band_col = Color(0.88, 0.78, 0.36, phase_a) if not movement.is_overdrive() else Color(1.0, 0.92, 0.25, phase_a)
		var trail_x = clamp(-velocity.x * 0.032, -13.0, 13.0) - f * 4.5
		var trail_y = clamp(-velocity.y * 0.018, -6.0, 7.0) + sin(Time.get_ticks_msec() * 0.016) * 1.4
		draw_line(Vector2(-f * 2.0, torso_y + 3.0), Vector2(trail_x, torso_y + 3.5 + trail_y), band_col, 2.0)

		# 头部 + 炸毛遮眼黑发 + 冷白微光眼神
		var head_c = Vector2(f * 0.8, torso_y - 3.2)
		draw_circle(head_c, 4.4, Color(0.85, 0.76, 0.72, phase_a))
		var hair_col = Color(0.09, 0.11, 0.16, phase_a)
		draw_circle(head_c + Vector2(-f * 0.6, -1.2), 4.7, hair_col)
		draw_line(head_c + Vector2(-4.5, -3.5), head_c + Vector2(-6.5, -5.5), hair_col, 1.6)
		draw_line(head_c + Vector2(1.0, -4.2), head_c + Vector2(3.5, -6.2), hair_col, 1.6)
		var eye_glow = Color(1.0, 0.92, 0.35) if movement.is_overdrive() else Color(0.32, 0.96, 1.0)
		draw_rect(Rect2(head_c.x + f * 1.6 - 1.0, head_c.y - 0.5, 2.4, 1.5), eye_glow)

	# 电容护盾：改为身侧悬浮迷你青菱形挂件（不再画大圆环遮挡主角）
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if loadout and loadout.shield_charges > 0:
		var bob = sin(Time.get_ticks_msec() * 0.008) * 1.4
		for si in range(loadout.shield_charges):
			var sc_pos = Vector2(-f * 11.5, -5.0 - float(si) * 7.5 + bob)
			var sh_pts = PackedVector2Array([
				sc_pos + Vector2(0, -3.4), sc_pos + Vector2(2.8, 0),
				sc_pos + Vector2(0, 3.4), sc_pos + Vector2(-2.8, 0),
			])
			draw_colored_polygon(sh_pts, Color(0.22, 0.92, 1.0, 0.92))

	# 弹反外环（唯一保留的居中外环：金色=精准窗口，青色=普通窗口）
	if parry.is_active():
		var ring_col = Color(1.0, 0.92, 0.25, 0.92) if parry.is_in_perfect_window() else Color(0.3, 0.9, 1.0, 0.68)
		draw_arc(Vector2.ZERO, 19.0, 0.0, TAU, 24, ring_col, 2.4 if parry.is_in_perfect_window() else 1.8, false)

	# 手里拿着投掷物时在身侧显示亮青色小瓶提示
	if is_instance_valid(held_prop):
		draw_rect(Rect2(Vector2(-movement.facing * 9.0 - 2.5, -2.0), Vector2(5, 8)), Color(0.35, 1.0, 0.92))

	# 武器轮廓 + 蓄力光效收束到武器刃身与刀尖（不再画满屏同心圆环糊住主角！）
	var w_data = combat.get_active_weapon_data()
	var blade_col: Color = w_data["blade_color"]
	var blade_len: float = w_data["blade_len"]
	var blade_w: float = w_data["blade_width"]
	var charge_tip_star: float = 0.0
	var charge_star_col: Color = Color(1.0, 0.92, 0.32)
	var charge_warn_flicker: bool = true

	if combat.is_charging:
		var pulse = 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.025)
		if combat.charge_tier == 0:
			var r_ratio = clamp(combat.get_charge_ratio() / 0.28, 0.15, 1.0)
			draw_circle(_current_aim * 5.0, 2.2 * r_ratio, Color(0.55, 0.85, 1.0, 0.55))
		elif combat.charge_tier == 1:
			blade_col = Color(0.35, 0.98, 1.0)
			blade_len += 3.0
			blade_w += 0.9
			charge_tip_star = 3.2
			charge_star_col = Color(0.35, 0.98, 1.0, 0.85)
		elif combat.charge_tier == 2:
			blade_col = Color(1.0, 0.42, 0.9)
			blade_len += 6.0
			blade_w += 1.5
			charge_tip_star = 4.6 + pulse * 1.2
			charge_star_col = Color(1.0, 0.42, 0.9, 0.95)
		elif combat.charge_tier >= 3:
			var perf = combat.is_charge_perfect_window()
			charge_warn_flicker = (not combat.is_charge_expiring_soon()) or (int(float(Time.get_ticks_msec()) / 60.0) % 2 == 0)
			if charge_warn_flicker:
				blade_col = Color(1.0, 1.0, 0.88) if perf else Color(1.0, 0.90, 0.28)
				blade_len += 9.0
				blade_w += 2.3
				charge_tip_star = (7.2 if perf else 5.8) + pulse * 1.8
				charge_star_col = Color(1.0, 1.0, 0.92, 1.0) if perf else Color(1.0, 0.92, 0.30, 0.96)
	elif combat.is_counter_ready():
		var pulse = 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.03)
		blade_col = Color(1.0, 0.95, 0.36)
		blade_len += 7.0
		blade_w += 1.6
		charge_tip_star = 5.2 + pulse * 1.8
		charge_star_col = Color(1.0, 0.92, 0.32, 0.92)
	elif combat.is_pause_combo_window():
		blade_col = Color(1.0, 0.95, 0.35)
		charge_tip_star = 4.0
		charge_star_col = Color(1.0, 0.95, 0.35, 0.9)
	elif combat.is_heavy_ready() or (_swing_flash > 0.0 and combat.combo_step == 3):
		blade_col = Color(1.0, 0.35, 0.85)
		blade_len += 2.0
		blade_w += 0.6

	# 五槽装备共鸣与骨片环绕的克制像素灵气微粒（不篡改 000号 原生服装，只做微妙环境粒子反馈！）
	if loadout:
		var t_ms := float(Time.get_ticks_msec()) * 0.004
		var res_kind: String = loadout.core_gear_resonance if loadout.core_gear_resonance != "" else loadout.trinket_resonance
		if res_kind == "cyber" or res_kind == "flesh":
			var r_col := Color(0.22, 0.95, 1.0, 0.72) if res_kind == "cyber" else Color(1.0, 0.24, 0.38, 0.72)
			for ei in range(3):
				var ph := fmod(t_ms + float(ei) * 0.33, 1.0)
				var ex := sin(t_ms * 2.4 + float(ei) * 2.1) * 8.0
				var ey := 9.0 - ph * 22.0
				draw_rect(Rect2(Vector2(ex, ey).round(), Vector2(1.5, 1.5)), Color(r_col.r, r_col.g, r_col.b, (1.0 - ph) * 0.75))
		if loadout.bone_stacks > 0:
			for bi in range(min(loadout.bone_stacks, 4)):
				var bang := t_ms * 1.6 + float(bi) * (TAU / float(max(1, min(loadout.bone_stacks, 4))))
				var bp := Vector2(cos(bang) * 12.5, sin(bang) * 4.5 - 3.0)
				draw_rect(Rect2(bp.round(), Vector2(2.0, 2.0)), Color(0.96, 0.90, 0.84, 0.85))

	# 启用纯 2D 逐帧像素精灵时，挥刀与三把武器已在逐帧动画中手绘完成，不再画旧版火柴人白线武器
	var w_style = str(w_data.get("style", "katana"))
	if (_hero_2d == null and _suit_sprite_2d == null) or not use_pixel_sprite:
		if w_style == "hammer":
			draw_line(_current_aim * 4.0, _current_aim * (blade_len - 4.0), Color(0.75, 0.8, 0.86), 2.4)
			var head_center = _current_aim * blade_len
			var perp = Vector2(-_current_aim.y, _current_aim.x)
			draw_line(head_center - perp * 6.5, head_center + perp * 6.5, blade_col, 6.5)
		elif w_style == "spear":
			draw_line(-_current_aim * 5.0, _current_aim * (blade_len - 7.0), Color(0.72, 0.80, 0.86), 1.8)
			var tip = _current_aim * (blade_len + 3.0)
			var base = _current_aim * (blade_len - 8.0)
			var mid = _current_aim * (blade_len - 4.0)
			var perp_s = Vector2(-_current_aim.y, _current_aim.x)
			draw_colored_polygon(PackedVector2Array([tip, mid + perp_s * 3.6, base, mid - perp_s * 3.6]), blade_col)
		else:
			if combat.is_charging and combat.charge_tier >= 2 and charge_warn_flicker:
				draw_line(_current_aim * 3.0, _current_aim * (blade_len + 2.0), Color(blade_col.r, blade_col.g, blade_col.b, 0.32), blade_w + 4.0)
			draw_line(_current_aim * 4.0, _current_aim * blade_len, blade_col, blade_w)

	# 刀尖蓄力/满蓄/反击十字星芒
	if charge_tip_star > 0.0 and charge_warn_flicker:
		var tip_p = _current_aim * blade_len
		draw_line(tip_p - Vector2(charge_tip_star, 0), tip_p + Vector2(charge_tip_star, 0), charge_star_col, 1.8)
		draw_line(tip_p - Vector2(0, charge_tip_star), tip_p + Vector2(0, charge_tip_star), charge_star_col, 1.8)
		draw_circle(tip_p, charge_tip_star * 0.36, Color(1.0, 1.0, 1.0, 0.92))

	# F1 调试：武器真实判定框可视化（金色=前摇未出伤 / 红色=Active 判定 / 亮金=枪尖暴击区）
	if combat != null and combat.show_hitboxes and combat.body == self:
		for shape in combat.get_debug_hitbox_shapes():
			_draw_debug_hitbox_local(shape)

func _draw_debug_hitbox_local(shape: Dictionary) -> void:
	var hb: Dictionary = shape.get("hb", {})
	if hb.is_empty():
		return
	var aim: Vector2 = shape.get("aim", Vector2.RIGHT)
	var a: Vector2 = aim.normalized() if aim.length() > 0.01 else Vector2.RIGHT
	var perp := Vector2(-a.y, a.x)
	if a.x < -0.05:
		perp = -perp
	var origin_local: Vector2 = shape.get("origin", global_position) - global_position
	var col: Color = shape.get("color", Color(1.0, 0.3, 0.3))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if str(hb.get("type", "rect")) == "circle":
		var r: float = float(hb.get("radius", 0.0))
		draw_arc(origin_local, r, 0.0, TAU, 36, col, 1.6, false)
		draw_circle(origin_local, r, Color(col.r, col.g, col.b, 0.10))
		return
	var rect: Rect2 = hb.get("rect", Rect2())
	var corners: Array = [
		Vector2(rect.position.x, rect.position.y),
		Vector2(rect.end.x, rect.position.y),
		Vector2(rect.end.x, rect.end.y),
		Vector2(rect.position.x, rect.end.y),
	]
	var pts := PackedVector2Array()
	for c in corners:
		pts.append(origin_local + a * c.x + perp * c.y)
	draw_colored_polygon(pts, Color(col.r, col.g, col.b, 0.12))
	var outline := PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]])
	draw_polyline(outline, col, 1.6, false)
	if hb.has("tip_x0"):
		var x0: float = float(hb.get("tip_x0", 68.0))
		var x1: float = rect.end.x
		var y0: float = rect.position.y
		var y1: float = rect.end.y
		var tpts := PackedVector2Array([
			origin_local + a * x0 + perp * y0,
			origin_local + a * x1 + perp * y0,
			origin_local + a * x1 + perp * y1,
			origin_local + a * x0 + perp * y1,
			origin_local + a * x0 + perp * y0,
		])
		draw_colored_polygon(PackedVector2Array([tpts[0], tpts[1], tpts[2], tpts[3]]), Color(1.0, 0.92, 0.30, 0.22))
		draw_polyline(tpts, Color(1.0, 0.92, 0.30, 0.98), 1.8, false)
