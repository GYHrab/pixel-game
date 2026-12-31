extends Node
class_name CombatComponent

const KatanaVfxScript = preload("res://vfx/KatanaVfx.gd")
const HammerVfxScript = preload("res://vfx/HammerVfx.gd")
const SpearVfxScript = preload("res://vfx/SpearVfx.gd")
const VfxNodeScript = preload("res://vfx/VfxNode.gd")
const PixelVfxScript = preload("res://vfx/PixelVfxSprite.gd")

signal attack_started(combo_step: int, aim: Vector2)
signal attack_hit(target: Node, combo_step: int, is_kill: bool)
signal pogo_bounced()
signal charge_tier_reached(tier: int)
signal charge_released(tier: int, is_perfect: bool, aim: Vector2)
signal charge_expired()
signal weapon_switched(weapon_id: String, is_cancel_entry: bool)
signal combo_tech_triggered(text: String)

# 战斗手感参数（外置供 @export 和 F1 面板实时微调，切武器时按 WeaponDB 动态刷新）
@export var allow_air_combo_charge: bool = true
@export var combo_reset_time: float = 1.80
@export var attack_buffer_time: float = 0.14
@export var light_cooldown: float = 0.18
@export var heavy_cooldown: float = 0.34
@export var light_range: float = 54.0
@export var heavy_range: float = 74.0
@export var light_damage: int = 1
@export var heavy_damage: int = 2
@export var knockback_mult: float = 1.0
@export var lunge_speed: float = 115.0
@export var heavy_magnet_range: float = 115.0
@export var heavy_magnet_step: float = 28.0

# 长按 J 三段逐级蓄力参数
@export var charge_hold_delay: float = 0.16
@export var charge_full_time: float = 0.95
@export var charge_perfect_window: float = 0.35
@export var charge_max_hold_after_full: float = 3.2
@export var charge_range: float = 98.0
@export var charge_lunge_speed: float = 270.0
@export var charge_cooldown: float = 0.42

# 顿帧与震屏基准值
@export var light_hitstop: float = 0.045
@export var heavy_hitstop: float = 0.095
@export var kill_hitstop: float = 0.115
@export var light_shake: float = 3.2
@export var heavy_shake: float = 7.5
@export var kill_shake: float = 9.5

# F1 开发者面板：显示武器真实判定框（红色=当前武器真实 hitbox，金色=枪尖暴击区）
@export var show_hitboxes: bool = false

# Active 帧延迟（毫秒表，与 hero000_dc/manifest.json 的 durations 前摇累计严格一致）
const ACTIVE_FRAME_DELAYS: Dictionary = {
	"katana_slash_1": 0.050, "katana_slash_2": 0.050, "katana_slash_3": 0.050,
	"hammer_slash_1": 0.135, "hammer_slash_2": 0.095, "hammer_slash_3": 0.165,
	"spear_slash_1": 0.075, "spear_slash_2": 0.095, "spear_slash_3": 0.095,
}
# 三武器真实几何判定箱（角色中心为原点，x=前方，y=下方；按挥砍方向旋转）
# katana: 前方 x[+4,+54] y[-20,+14]；hammer：1段 x[+6,+72] y[-24,+16] / 2段半径78 / 3段 x[-10,+94] y[-28,+18]；
# spear：x[+8,+116] y[-12,+10]，远端 x[+68,+116] 为枪尖暴击区。
const ATTACK_HITBOXES: Dictionary = {
	"katana": {"type": "rect", "rect": Rect2(4.0, -20.0, 50.0, 34.0)},
	"hammer": {
		"1": {"type": "rect", "rect": Rect2(6.0, -24.0, 66.0, 40.0)},
		"2": {"type": "circle", "radius": 78.0},
		"3": {"type": "rect", "rect": Rect2(-10.0, -28.0, 104.0, 46.0)},
	},
	"spear": {"type": "rect", "rect": Rect2(8.0, -12.0, 108.0, 22.0), "tip_x0": 68.0},
}

var body: CharacterBody2D = null
var weapon_vfx: WeaponVfxBase = null
var _vfx_map: Dictionary = {}

# ===== 3 槽武器系统（最多手持 3 把，第 4 把起进背包；1/2/3 直切，Q 切回上次武器） =====
const MAX_EQUIPPED_WEAPONS: int = 3
var weapons: Array[String] = ["katana"]
var active_idx: int = 0
var last_weapon_index: int = -1

var hit_combo_count: int = 0
var combo_step: int = 0
var _light_swing_toggle: int = 0
var _attack_cd: float = 0.0
var _combo_timer: float = 0.0
var _attack_buffer: float = 0.0
var _air_hang_left: int = 1

# ===== 6 套按键衔接状态 =====
var _since_last_attack: float = 9.0         # 鬼泣式停顿派生计时（动态基于当前武器 light_cooldown！）
var _pause_cue_played: bool = false         # 停顿窗口开启瞬间的刀身金闪提示（零误触、节奏清晰！）
const SWITCH_TECH_COOLDOWN: float = 1.8     # Step 4.3: Q 切手派生独立 CD（冻结前最后一个计时器）
var _switch_tech_cd: float = 0.0
var _switch_cancel_timer: float = 0.0       # Q 键瞬切派生窗口（挥刀/冲刺/弹反/慢放后 0.58s 内）
var _meteor_cd: float = 0.0                 # 空中切重锤陨星砸地防无限刷冷却
var _meteor_trail_timer: float = 0.0        # 陨星下坠火焰拖尾计时
var _dash_attack_timer: float = 0.0         # Shift 冲刺后 0.38s 内接 J 触发冲刺突刺
var _meteor_slam_active: bool = false       # 空中瞬切重锤「陨星砸地」下坠状态
var _air_hit_streak: int = 0                # 空中命中连击计数（触发登龙下劈）
var _fast_charge_active: bool = false       # 黑猴式切手技：连击命中后长按J蓄力翻倍
var _fast_charge_window: float = 0.0        # 命中2刀后保留 1.25s 切手技快蓄资格（彻底修复第3下吞层数Bug！）
var _pending_dimension_cuts: Array = []     # 赛博树 3 阶「延迟次元斩」队列：[{target, pos, timer}]

# 帧同步普攻状态：前摇期间只蓄势不出伤，Active 帧才激活判定箱
var _pending_attack: Dictionary = {}
var _last_debug_hitbox: Dictionary = {}
var _debug_hitbox_ttl: float = 0.0

# 蓄力状态
var is_charging: bool = false
var charge_elapsed: float = 0.0
var charge_tier: int = 0
var _hold_time: float = 0.0
var _charge_cancelled_until_release: bool = false
var _charge_spark_timer: float = 0.0
var _counter_max_charge_timer: float = 0.0

func _ready() -> void:
	body = get_parent() as CharacterBody2D
	for child in get_children():
		if child is WeaponVfxBase:
			weapon_vfx = child
			_vfx_map["katana"] = child
			break
	if not _vfx_map.has("katana"):
		var kv = KatanaVfxScript.new()
		add_child(kv)
		_vfx_map["katana"] = kv
		weapon_vfx = kv
	var hv = HammerVfxScript.new()
	add_child(hv)
	_vfx_map["hammer"] = hv
	var sv = SpearVfxScript.new()
	add_child(sv)
	_vfx_map["spear"] = sv
	_apply_weapon_stats("katana")

func get_active_weapon_id() -> String:
	return weapons[active_idx] if active_idx < weapons.size() else "katana"

func get_active_weapon_data() -> Dictionary:
	return WeaponDB.get_weapon(get_active_weapon_id())

func has_second_weapon() -> bool:
	return weapons.size() >= 2

func get_offhand_weapon_id() -> String:
	if weapons.size() < 2:
		return ""
	if last_weapon_index >= 0 and last_weapon_index < weapons.size() and last_weapon_index != active_idx:
		return weapons[last_weapon_index]
	return weapons[(active_idx + 1) % weapons.size()]

func add_weapon(weapon_id: String, auto_equip: bool = true) -> String:
	# 最多手持 3 把：未满 3 把放入空槽并默认立刻切为当前手持（原武器记为 last_weapon_index 便于 Q 切回）；第 4 把起进背包！
	if weapons.has(weapon_id):
		return "already_equipped"
	if weapons.size() < MAX_EQUIPPED_WEAPONS:
		var prev_idx = active_idx
		weapons.append(weapon_id)
		var new_idx = weapons.size() - 1
		if auto_equip:
			last_weapon_index = prev_idx
			active_idx = new_idx
			cancel_charge()
			_charge_cancelled_until_release = false
			_apply_weapon_stats(weapon_id)
			emit_signal("weapon_switched", weapon_id, false)
		elif last_weapon_index < 0:
			last_weapon_index = new_idx
		return "equipped"
	return "bag"

func equip_weapon_into_slot(slot_idx: int, weapon_id: String) -> bool:
	if weapon_id == "" or WeaponDB.get_weapon(weapon_id).is_empty():
		return false
	slot_idx = clampi(slot_idx, 0, MAX_EQUIPPED_WEAPONS - 1)
	if weapons.has(weapon_id):
		var old_idx = weapons.find(weapon_id)
		if old_idx == slot_idx:
			return false
		if slot_idx < weapons.size():
			var tmp = weapons[slot_idx]
			weapons[slot_idx] = weapon_id
			weapons[old_idx] = tmp
		_apply_weapon_stats(get_active_weapon_id())
		return true
	if slot_idx >= weapons.size():
		weapons.append(weapon_id)
	else:
		weapons[slot_idx] = weapon_id
	_apply_weapon_stats(get_active_weapon_id())
	return true

var dev_overrides: Dictionary = {}

func _apply_weapon_stats(weapon_id: String) -> void:
	var w = WeaponDB.get_weapon(weapon_id)
	light_cooldown = w["light_cd"]
	heavy_cooldown = w["heavy_cd"]
	light_range = w["light_range"]
	heavy_range = w["heavy_range"]
	light_damage = w["light_damage"]
	heavy_damage = w["heavy_damage"]
	charge_full_time = w["charge_full_time"]
	charge_range = w["charge_range"]
	knockback_mult = w["knockback_mult"]
	lunge_speed = w["lunge_speed"]
	heavy_magnet_step = w["magnet_step"]
	for key in dev_overrides.keys():
		if key in self:
			set(key, dev_overrides[key])
	if _vfx_map.has(weapon_id):
		weapon_vfx = _vfx_map[weapon_id]

func notify_dashed() -> void:
	_dash_attack_timer = 0.38
	open_switch_cancel_window(0.45)

func open_switch_cancel_window(dur: float = 0.58) -> void:
	_switch_cancel_timer = max(_switch_cancel_timer, dur)

func is_pause_combo_window() -> bool:
	# Step 4.2: 灰盒期间禁用停顿连段，仅保留核心 5 招（逻辑留档不删）
	return false

func get_charge_ratio() -> float:
	return clamp(charge_elapsed / max(charge_full_time, 0.1), 0.0, 1.0)

func is_charge_perfect_window() -> bool:
	return is_charging and charge_tier >= 3 and charge_elapsed <= (charge_full_time + charge_perfect_window)

func is_charge_expiring_soon() -> bool:
	return is_charging and charge_tier >= 3 and charge_elapsed >= (charge_full_time + charge_max_hold_after_full - 0.6)

func is_heavy_ready() -> bool:
	return hit_combo_count >= 2

func is_counter_ready() -> bool:
	return _counter_max_charge_timer > 0.0

func grant_perfect_counter() -> void:
	var win = 1.8
	if body and "loadout" in body and body.loadout:
		win = body.loadout.get_counter_window_duration()
	_counter_max_charge_timer = win
	open_switch_cancel_window(0.85)

func cancel_charge() -> void:
	is_charging = false
	charge_elapsed = 0.0
	charge_tier = 0
	_hold_time = 0.0
	_fast_charge_active = false
	_charge_cancelled_until_release = true
	_charge_spark_timer = 0.0

func try_switch_to_slot(slot_idx: int, aim_dir: Vector2) -> bool:
	if body == null or slot_idx < 0 or slot_idx >= weapons.size() or slot_idx == active_idx:
		return false
	cancel_charge()
	_charge_cancelled_until_release = false
	last_weapon_index = active_idx
	active_idx = slot_idx
	var new_id = get_active_weapon_id()
	_apply_weapon_stats(new_id)

	var is_air_hammer_drop = (new_id == "hammer" and not body.is_on_floor() and _meteor_cd <= 0.0)
	var wants_cancel = _switch_cancel_timer > 0.0 or JuiceManager.is_in_slowmo() or is_air_hammer_drop
	var is_cancel = wants_cancel and _switch_tech_cd <= 0.0
	_switch_cancel_timer = 0.0
	_attack_cd = 0.08
	emit_signal("weapon_switched", new_id, is_cancel)

	if is_cancel:
		_switch_tech_cd = SWITCH_TECH_COOLDOWN
		if is_air_hammer_drop:
			_meteor_cd = 0.85
		_execute_switch_entry(new_id, aim_dir)
	else:
		JuiceManager.spawn_shockwave(body.get_parent(), body.global_position, 24.0, 2.5, Color(0.7, 0.9, 1.0), 0.14)
		JuiceManager.play_swing_sfx(1)
	return true

func try_switch_weapon(aim_dir: Vector2) -> bool:
	if weapons.size() < 2 or body == null:
		return false
	var target_idx = last_weapon_index
	if target_idx < 0 or target_idx >= weapons.size() or target_idx == active_idx:
		target_idx = (active_idx + 1) % weapons.size()
	return try_switch_to_slot(target_idx, aim_dir)

func tick(delta: float, attack_pressed: bool, attack_held: bool, aim_dir: Vector2) -> void:
	if not body:
		return

	if body.is_on_floor() or body.is_on_wall_only():
		_air_hang_left = 1
		if body.is_on_floor():
			_air_hit_streak = 0
			# 陨星下砸落地爆发！
			if _meteor_slam_active:
				_meteor_slam_active = false
				_detonate_meteor_slam()
	elif _meteor_slam_active:
		# 陨星下砸途中持续喷射熔岩烈焰残影！
		_meteor_trail_timer -= delta
		if _meteor_trail_timer <= 0.0:
			_meteor_trail_timer = 0.022
			JuiceManager.spawn_afterimage(body.get_parent(), body.global_position, Vector2(18, 24), Color(1.0, 0.42, 0.15), 0.16)
			JuiceManager.spawn_burst(body.get_parent(), body.global_position, Vector2.UP, Color(1.0, 0.78, 0.25), 3, 0.15, 0.8)

	var real_delta = delta / max(Engine.time_scale, 0.01)
	var in_hitstop = JuiceManager.is_in_hitstop()
	var window_dt = 0.0 if in_hitstop else delta

	# CD 计时不受 time_scale 影响；各类连段/窗口计时在顿帧期间暂停，避免顿帧吞掉输入或窗口
	_attack_cd = max(0.0, _attack_cd - real_delta)
	_switch_tech_cd = max(0.0, _switch_tech_cd - real_delta)
	_counter_max_charge_timer = max(0.0, _counter_max_charge_timer - window_dt)
	_switch_cancel_timer = max(0.0, _switch_cancel_timer - window_dt)
	_dash_attack_timer = max(0.0, _dash_attack_timer - window_dt)
	_fast_charge_window = max(0.0, _fast_charge_window - window_dt)
	_meteor_cd = max(0.0, _meteor_cd - real_delta)
	_since_last_attack += window_dt
	_tick_dimension_cuts(delta)

	# 帧同步普攻：前摇计时（顿帧期间暂停），到 Active 延迟仍未收到精灵帧信号时兜底触发
	if not _pending_attack.is_empty():
		_pending_attack["elapsed"] = float(_pending_attack.get("elapsed", 0.0)) + window_dt
		if float(_pending_attack["elapsed"]) >= float(_pending_attack.get("active_delay", 0.08)):
			_resolve_pending_attack()
	if _debug_hitbox_ttl > 0.0:
		_debug_hitbox_ttl = maxf(0.0, _debug_hitbox_ttl - window_dt)
		if _debug_hitbox_ttl <= 0.0:
			_last_debug_hitbox.clear()

	# 鬼泣停顿窗口刚开启时：触发一次清脆刀锷金闪 + 提示微音，让节奏点肉眼可见！
	if is_pause_combo_window() and not _pause_cue_played:
		_pause_cue_played = true
		JuiceManager.spawn_shockwave(body.get_parent(), body.global_position + aim_dir * 12.0, 22.0, 2.5, Color(1.0, 0.92, 0.32), 0.15)
		JuiceManager.play_charge_ready_sfx(1)

	if _combo_timer > 0.0:
		_combo_timer -= window_dt
		if _combo_timer <= 0.0:
			hit_combo_count = 0
			combo_step = 0

	if not attack_held:
		_charge_cancelled_until_release = false
		_hold_time = 0.0
		if is_charging:
			var released_tier = charge_tier
			var is_perfect = is_charge_perfect_window()
			is_charging = false
			charge_elapsed = 0.0
			charge_tier = 0
			_fast_charge_active = false
			_charge_spark_timer = 0.0
			if released_tier >= 1:
				_execute_charge_attack(aim_dir, released_tier, is_perfect)
			else:
				# 0.16s~1段之间松手不再吞输入，补出一次小斩（若仍在冷却则写入攻击缓冲）
				if _attack_cd <= 0.0:
					_execute_attack(aim_dir)
				else:
					_attack_buffer = attack_buffer_time
			return

	if attack_pressed:
		_attack_buffer = attack_buffer_time
		_hold_time = 0.0
	else:
		_attack_buffer = max(0.0, _attack_buffer - window_dt)

	if not is_charging and not in_hitstop and _attack_buffer > 0.0 and _attack_cd <= 0.0:
		_attack_buffer = 0.0
		_execute_attack(aim_dir)

	# 长按 J 转入三段蓄力（黑猴式切手技：连段命中后 1.25s 内长按 J 蓄力速度翻倍且直接 1 段起蓄！）
	if attack_held and not _charge_cancelled_until_release:
		_hold_time += delta
		if not is_charging and _hold_time >= charge_hold_delay:
			is_charging = true
			_fast_charge_active = (hit_combo_count >= 2 or _fast_charge_window > 0.0)
			_fast_charge_window = 0.0
			# 切手技直接从 1 段起蓄并双倍加速！
			charge_elapsed = charge_full_time * 0.32 if _fast_charge_active else 0.0
			charge_tier = 1 if _fast_charge_active else 0
			_charge_spark_timer = 0.0
			if _fast_charge_active:
				JuiceManager.spawn_shockwave(body.get_parent(), body.global_position, 34.0, 3.5, Color(0.35, 0.98, 1.0), 0.18)
				JuiceManager.play_charge_ready_sfx(1)
		if is_charging:
			var rate = 2.05 if _fast_charge_active else 1.0
			if body and "loadout" in body and body.loadout:
				rate *= body.loadout.get_charge_speed_mult()
			charge_elapsed += delta * rate
			if charge_elapsed >= charge_full_time + charge_max_hold_after_full:
				cancel_charge()
				JuiceManager.spawn_burst(body.get_parent(), body.global_position, Vector2.UP, Color(0.65, 0.7, 0.8), 10, 0.24, 0.7)
				emit_signal("charge_expired")
				return
			var ratio = get_charge_ratio()
			var new_tier = 0
			if ratio >= 1.0:
				new_tier = 3
			elif ratio >= 0.62:
				new_tier = 2
			elif ratio >= 0.28:
				new_tier = 1
			if new_tier > charge_tier:
				charge_tier = new_tier
				JuiceManager.play_charge_ready_sfx(charge_tier)
				emit_signal("charge_tier_reached", charge_tier)

			if charge_tier >= 2:
				_charge_spark_timer -= delta
				if _charge_spark_timer <= 0.0:
					var col = Color(1.0, 0.95, 0.45) if charge_tier >= 3 else Color(1.0, 0.35, 0.85)
					JuiceManager.spawn_burst(body.get_parent(), body.global_position, Vector2.UP, col, 3 if charge_tier == 2 else 5, 0.16, 0.65)
					_charge_spark_timer = 0.10 if charge_tier >= 3 else 0.16

func on_hero_active_frame(anim_name: String, _frame_idx: int) -> void:
	# Hero000Sprite2D 到达 manifest.active_frame 时发出信号 → 此刻才激活判定箱
	if _pending_attack.is_empty():
		return
	if str(_pending_attack.get("anim_name", "")) == anim_name:
		_resolve_pending_attack()

func _expected_attack_anim(weapon_id: String, combo_step: int, aim: Vector2, is_heavy: bool) -> String:
	var w: String = weapon_id if weapon_id in ["katana", "hammer", "spear"] else "katana"
	if aim.y < -0.55:
		return w + "_up_slash"
	if body != null and not body.is_on_floor() and aim.y > 0.55:
		return w + "_down_pogo"
	if is_heavy or combo_step >= 3:
		return w + "_slash_3"
	if combo_step == 2:
		return w + "_slash_2"
	return w + "_slash_1"

func _get_active_delay(anim_name: String) -> float:
	return float(ACTIVE_FRAME_DELAYS.get(anim_name, 0.08))

func _get_attack_hitbox(weapon_id: String, combo_step: int) -> Dictionary:
	if weapon_id == "hammer":
		var key: String = str(clampi(combo_step, 1, 3))
		var table: Dictionary = ATTACK_HITBOXES["hammer"]
		return table.get(key, table["1"])
	return ATTACK_HITBOXES.get(weapon_id, ATTACK_HITBOXES["katana"])

func _to_hitbox_local(world_pos: Vector2, aim: Vector2) -> Vector2:
	var rel: Vector2 = world_pos - body.global_position
	var a: Vector2 = aim.normalized() if aim.length() > 0.01 else Vector2.RIGHT
	var along: float = rel.dot(a)
	var perp := Vector2(-a.y, a.x)
	var lateral: float = rel.dot(perp)
	if a.x < -0.05:
		lateral = -lateral
	return Vector2(along, lateral)

func _point_in_hitbox(local: Vector2, hb: Dictionary) -> bool:
	if str(hb.get("type", "rect")) == "circle":
		return local.length() <= float(hb.get("radius", 0.0))
	var r: Rect2 = hb.get("rect", Rect2())
	return r.has_point(local)

func get_debug_hitbox_shapes() -> Array:
	# 供 Player._draw 绘制 F1 真实判定框
	var out: Array = []
	if body == null:
		return out
	if not _pending_attack.is_empty():
		out.append({
			"hb": _get_attack_hitbox(str(_pending_attack["weapon"]), int(_pending_attack["combo_step"])),
			"aim": _pending_attack["aim"],
			"origin": body.global_position,
			"color": Color(1.0, 0.86, 0.30, 0.85),
		})
	if not _last_debug_hitbox.is_empty():
		out.append({
			"hb": _last_debug_hitbox["hb"],
			"aim": _last_debug_hitbox["aim"],
			"origin": _last_debug_hitbox["origin"],
			"color": Color(1.0, 0.26, 0.32, 0.95),
		})
	return out

func _execute_attack(aim_dir: Vector2) -> void:
	# 普攻出手立刻撤掉尚未触发的弹反架势并结算冷却（防普攻取消弹反后摇 / 边砍边防反）
	if body and "parry" in body and body.parry and body.parry.has_method("cancel_for_attack"):
		body.parry.cancel_for_attack()
	# 1. 精准弹反派生：直接瞬发满蓄力重击！
	if _counter_max_charge_timer > 0.0:
		_counter_max_charge_timer = 0.0
		_execute_charge_attack(aim_dir, 3, true)
		return

	var aim = aim_dir.normalized() if aim_dir.length() > 0.01 else Vector2.RIGHT

	# 2. 鬼泣式节奏停顿派生（J -> J -> 稍停 0.24s~0.68s -> J）
	if is_pause_combo_window():
		_execute_pause_combo(aim)
		return

	var is_dash_atk = _dash_attack_timer > 0.0
	_dash_attack_timer = 0.0
	if is_dash_atk and "movement" in body and body.movement and body.movement.has_method("cancel_dash_for_action"):
		body.movement.cancel_dash_for_action()
	var in_slowmo = JuiceManager.is_in_slowmo()

	var is_heavy = (hit_combo_count >= 2)
	if is_heavy:
		combo_step = 3
		hit_combo_count = 0
		_combo_timer = 0.0
	else:
		_light_swing_toggle = (_light_swing_toggle % 2) + 1
		combo_step = _light_swing_toggle
		if allow_air_combo_charge:
			hit_combo_count = min(hit_combo_count + 1, 2)
			_combo_timer = combo_reset_time

	var active_w = get_active_weapon_id()
	var w_data = get_active_weapon_data()
	var combo_cds: Array = w_data.get("combo_cds", [light_cooldown, light_cooldown, heavy_cooldown])
	var combo_dmgs: Array = w_data.get("combo_damages", [light_damage, light_damage, heavy_damage])
	var step_idx = clampi(combo_step - 1, 0, 2)

	_since_last_attack = 0.0
	_pause_cue_played = false
	_attack_cd = float(combo_cds[step_idx])
	open_switch_cancel_window(0.55)

	# 磁吸只给第 3 段重击（轻击不再自动贴脸拉人）
	var mag_step = heavy_magnet_step if is_heavy else 0.0
	if mag_step > 0.0 and abs(aim.y) < 0.5:
		var best_enemy: Node2D = _find_magnet_target(aim)
		if best_enemy != null:
			var to_target = best_enemy.global_position - body.global_position
			var dist = to_target.length()
			if dist > 26.0 and dist <= heavy_magnet_range:
				var pull_dir = Vector2(sign(to_target.x), 0.0) if body.is_on_floor() else to_target.normalized()
				var pull_dist = min(dist - 24.0, mag_step)
				JuiceManager.spawn_afterimage(body.get_parent(), body.global_position, Vector2(14, 22), Color(1.0, 0.3, 0.8), 0.12)
				body.move_and_collide(pull_dir * pull_dist)

	# 三把武器截然不同的三连击位移节奏：
	# - 断刃：1段快踏 / 2段轻垫步 / 3段交叉瞬步高速穿斩
	# - 重锤：1段稳抡 / 2段360°原地旋风回环 / 3段重砸踏地
	# - 穿刺枪：1段稳刺 / 2段疾风双连刺微后拉稳距 / 3段突进破盾贯穿刺
	if is_dash_atk:
		body.velocity = aim * 290.0 if not body.is_on_floor() else Vector2(aim.x * 310.0, min(body.velocity.y, aim.y * 180.0))
		JuiceManager.spawn_afterimage(body.get_parent(), body.global_position, Vector2(14, 22), Color(0.35, 0.98, 1.0), 0.16)
	elif body.is_on_floor():
		if active_w == "katana" and combo_step == 3:
			body.velocity.x = aim.x * 235.0
			JuiceManager.spawn_afterimage(body.get_parent(), body.global_position, Vector2(14, 22), Color(0.35, 0.95, 1.0), 0.14)
		elif active_w == "spear" and combo_step == 2:
			body.velocity.x = -aim.x * 55.0
		elif active_w == "spear" and combo_step == 3:
			body.velocity.x = aim.x * 215.0
			JuiceManager.spawn_afterimage(body.get_parent(), body.global_position, Vector2(14, 22), Color(0.30, 1.0, 0.78), 0.14)
		elif active_w == "hammer" and combo_step == 2:
			body.velocity.x *= 0.45
		else:
			body.velocity.x += aim.x * lunge_speed * (1.25 if is_heavy else 1.0)
	elif _air_hang_left > 0:
		_air_hang_left -= 1
		body.velocity.x += aim.x * lunge_speed * 0.55
		if body.velocity.y > 25.0:
			body.velocity.y = 25.0

	# ===== 前摇阶段：只播前摇动作与武器专属挥风声，此时完全不出伤 =====
	var loadout: LoadoutComponent = body.loadout if ("loadout" in body) else null
	var reach = (heavy_range if is_heavy else (light_range * (loadout.get_light_range_mult() if loadout else 1.0))) * (1.32 if is_dash_atk else 1.0)
	var base_dmg = int(combo_dmgs[step_idx])
	var dmg = base_dmg + (1 if is_dash_atk else 0) + (loadout.get_attack_bonus_damage(is_heavy or is_dash_atk, in_slowmo) if loadout else 0)
	if in_slowmo:
		dmg = int(ceil(float(dmg) * 1.6))
	var is_launcher = false
	var is_down_slash = (aim.y > 0.6 and not body.is_on_floor())
	var facing_x = body.movement.facing if ("movement" in body and body.movement) else (sign(aim.x) if abs(aim.x) > 0.1 else 1.0)
	var expected_anim: String = _expected_attack_anim(active_w, combo_step, aim, is_heavy)
	var active_delay: float = _get_active_delay(expected_anim)

	JuiceManager.play_swing_sfx_weapon(active_w, 3 if is_dash_atk else combo_step)
	emit_signal("attack_started", combo_step, aim)
	_pending_attack = {
		"weapon": active_w,
		"combo_step": combo_step,
		"aim": aim,
		"anim_name": expected_anim,
		"is_heavy": is_heavy,
		"is_dash_atk": is_dash_atk,
		"is_launcher": is_launcher,
		"is_down_slash": is_down_slash,
		"in_slowmo": in_slowmo,
		"dmg": dmg,
		"reach": reach,
		"facing_x": facing_x,
		"active_delay": active_delay,
		"elapsed": 0.0,
		"loadout": loadout,
	}

func _hitbox_max_extent(hb: Dictionary) -> float:
	if str(hb.get("type", "rect")) == "circle":
		return float(hb.get("radius", 0.0))
	var r: Rect2 = hb.get("rect", Rect2())
	return maxf(absf(r.position.x), absf(r.end.x))

func _resolve_pending_attack() -> void:
	# Active 帧爆发：此刻才真正激活判定箱、播像素刀光 / 噪帧特效与命中反馈
	if _pending_attack.is_empty():
		return
	if body == null or not is_instance_valid(body):
		_pending_attack.clear()
		return
	var atk: Dictionary = _pending_attack.duplicate()
	_pending_attack.clear()

	var aim: Vector2 = atk["aim"]
	var combo_step: int = int(atk["combo_step"])
	var active_w: String = str(atk["weapon"])
	var is_heavy: bool = bool(atk["is_heavy"])
	var is_dash_atk: bool = bool(atk["is_dash_atk"])
	var is_launcher: bool = bool(atk["is_launcher"])
	var is_down_slash: bool = bool(atk["is_down_slash"])
	var in_slowmo: bool = bool(atk["in_slowmo"])
	var dmg: int = int(atk["dmg"])
	var reach: float = float(atk["reach"])
	var facing_x: float = float(atk["facing_x"])
	var loadout: LoadoutComponent = atk.get("loadout")

	var hb: Dictionary = _get_attack_hitbox(active_w, combo_step)
	_last_debug_hitbox = {"hb": hb, "aim": aim, "origin": body.global_position}
	_debug_hitbox_ttl = 0.30

	# 同步播放真实像素逐帧刀光 / 锤焰 / 枪芒序列帧
	if weapon_vfx:
		if is_dash_atk:
			weapon_vfx.play_dash_attack(body.get_parent(), body.global_position, aim)
		else:
			weapon_vfx.play_swing(body.get_parent(), body.global_position, aim, combo_step)

	var reach_eff = reach * (1.10 if (is_launcher or is_down_slash) else 1.0)
	_hit_world_props(maxf(reach_eff, _hitbox_max_extent(hb)), aim)

	var hit_any = false
	var killed_any = false
	var launched_any = false
	var juggled_air_hit = false
	var tipper_hit = false
	var hit_enemies: Array = []
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or not enemy.has_method("get_health"):
			continue
		var h: HealthComponent = enemy.get_health()
		if h == null or h.is_dead:
			continue
		# 真实几何判定箱：把敌人相对位置投影到挥砍局部坐标系 (前方 x, 侧向 y)
		var local: Vector2 = _to_hitbox_local(enemy.global_position, aim)
		if not _point_in_hitbox(local, hb):
			continue
		var to_enemy = enemy.global_position - body.global_position
		var dist = to_enemy.length()
		# 持盾防暴兵正面盾判定：重锤重击/冲刺砸、穿刺枪重刺/冲刺穿、慢放背刺均可直接破盾！
		var breaks_shield = ((active_w == "hammer" or active_w == "spear") and (is_heavy or is_dash_atk)) or in_slowmo
		if enemy.has_method("check_front_shield"):
			var shield_res = enemy.check_front_shield(body.global_position, breaks_shield)
			if shield_res == "blocked":
				body.velocity.x = -sign(to_enemy.x) * 140.0
				continue
		hit_any = true
		hit_enemies.append(enemy)
		var final_dmg = dmg
		# 枪尖暴击区：远端 x[+68,+116] → 额外 +1 伤 + 金色像素暴击星闪 + 追加 25ms 顿帧
		var is_tipper = (active_w == "spear" and local.x >= float(hb.get("tip_x0", 68.0)))
		if is_tipper:
			final_dmg += 1
			tipper_hit = true
			JuiceManager.spawn_hit_cross(body.get_parent(), enemy.global_position, aim.angle() + 0.32, 26.0, Color(1.0, 0.94, 0.42), 0.20)
			JuiceManager.spawn_burst(body.get_parent(), enemy.global_position, aim, Color(1.0, 0.94, 0.42), 10, 0.22, 1.3)
		var enemy_airborne = not enemy.is_on_floor()
		var kb_power = (310.0 if is_heavy else 190.0) * knockback_mult
		if active_w == "hammer":
			kb_power *= 1.15
		var kb_up = -465.0 if is_launcher else ((-150.0 if is_heavy else -90.0) * knockback_mult)
		var kb = Vector2(facing_x * 26.0 if is_launcher else aim.x * kb_power, kb_up)
		if not is_launcher and not is_down_slash and enemy_airborne:
			# 空中平A打浮空怪：水平微收拢，垂直托住不掉下来！
			kb = Vector2(facing_x * 42.0, -165.0)
		var killed = h.take_damage(final_dmg, kb, is_heavy or is_launcher or in_slowmo or is_tipper)
		if not killed:
			if is_launcher:
				launched_any = true
				var ideal_x = body.global_position.x + facing_x * 32.0
				var l_vy = -395.0 if ("is_heavy" in enemy and enemy.is_heavy) else -465.0
				if enemy.has_method("apply_launch_juggle"):
					enemy.apply_launch_juggle(l_vy, 0.90, ideal_x)
				var epos = enemy.global_position
				JuiceManager.spawn_shockwave(body.get_parent(), epos + Vector2(0, 10), 38.0, 3.5, Color(0.35, 0.96, 1.0), 0.18)
				JuiceManager.spawn_burst(body.get_parent(), epos + Vector2(0, 8), Vector2.UP, Color(0.5, 0.98, 1.0), 14, 0.28, 1.35)
			elif is_down_slash and enemy_airborne and enemy.has_method("apply_aerial_spike"):
				# 空中 S+J 命中浮空怪：暴力扣杀砸向地面！
				enemy.apply_aerial_spike(aim.x * 130.0, 640.0)
			elif enemy_airborne:
				juggled_air_hit = true
				if enemy.has_method("apply_launch_juggle"):
					enemy.apply_launch_juggle(-165.0, 0.55)
		if not is_heavy and loadout:
			loadout.on_light_hit()
		if killed:
			killed_any = true
			if is_heavy:
				_try_flesh1_heal()
				if loadout:
					loadout.on_heavy_or_skill_kill()
		if weapon_vfx:
			weapon_vfx.play_hit(body.get_parent(), enemy.global_position, aim, combo_step, killed)
		var flesh_lvl := 3 if (killed or active_w == "hammer") else (2 if (is_heavy or is_tipper or in_slowmo) else 1)
		JuiceManager.spawn_flesh_hit(body.get_parent(), enemy.global_position, aim, flesh_lvl, killed)
		emit_signal("attack_hit", enemy, combo_step, killed)

	if hit_any:
		open_switch_cancel_window(0.58)
		# 断刃独占特性：每次命中返还 I/K 技能 0.35s 冷却
		if active_w == "katana":
			if "innate_skill" in body and body.innate_skill:
				body.innate_skill.reduce_cooldown(0.35)
			if "evo_skill" in body and body.evo_skill:
				body.evo_skill.reduce_cooldown(0.35)
		if is_heavy or hit_combo_count >= 2:
			_fast_charge_window = 1.25
		if launched_any:
			if body.is_on_floor():
				body.velocity.y = min(body.velocity.y, -115.0)
			elif body.velocity.y > -150.0:
				body.velocity.y = -150.0
			if "movement" in body and body.movement and body.movement.has_method("grant_launch_chase"):
				body.movement.grant_launch_chase(0.55)
		elif juggled_air_hit and not body.is_on_floor() and not is_down_slash:
			body.velocity.y = min(body.velocity.y, -125.0)

		if not is_heavy and not allow_air_combo_charge:
			hit_combo_count = min(hit_combo_count + 1, 2)
			_combo_timer = combo_reset_time
			if hit_combo_count >= 2:
				_fast_charge_window = 1.25

		if not body.is_on_floor():
			_air_hit_streak += 1

		# 空中下劈命中敌人：触发 POGO（附 0.18s 防换血无敌保护）
		if is_down_slash:
			body.velocity.y = -340.0
			_air_hang_left = 1
			if body.has_method("grant_invuln"):
				body.grant_invuln(0.18)
			if _air_hit_streak >= 2:
				JuiceManager.spawn_shockwave(body.get_parent(), body.global_position + Vector2(0, 18), 82.0, 5.5, Color(0.3, 0.95, 1.0), 0.24)
				emit_signal("combo_tech_triggered", "登龙扣杀下劈!")
			emit_signal("pogo_bounced")

		# ===== 三武器完全不同的局部顿帧 / 震屏 / 镜头 / 独立材质音效 =====
		var hs := 0.035
		var sh := 2.8
		var kick_amt := 3.0
		var zoom_amt := 0.035
		var kick_dir := aim
		var heavy_moment: bool = is_heavy or is_dash_atk or launched_any or in_slowmo or tipper_hit
		match active_w:
			"hammer":
				# 重锤：超重卡肉 95~130ms + 向下重砸震屏与镜头瞬推
				hs = 0.130 if killed_any else (0.110 if heavy_moment else 0.095)
				sh = 11.0 if killed_any else (9.0 if heavy_moment else 7.5)
				kick_amt = 7.0
				zoom_amt = 0.085 if killed_any else 0.065
				kick_dir = Vector2.DOWN
			"spear":
				# 长枪：精准 45~85ms（枪尖暴击追加 25ms）+ 水平贯穿推镜
				hs = (0.085 if killed_any else (0.065 if heavy_moment else 0.045)) + (0.025 if tipper_hit else 0.0)
				sh = 7.5 if killed_any else (6.2 if heavy_moment else 4.5)
				kick_amt = 5.0 if tipper_hit else 4.0
				zoom_amt = 0.05 if tipper_hit else 0.04
				kick_dir = aim if abs(aim.x) > 0.2 else Vector2(facing_x, 0.0)
			_:
				# 断刃：轻快 35~55ms + 小幅切向拉镜
				hs = 0.055 if (killed_any or heavy_moment) else 0.035
				sh = 5.6 if killed_any else (4.2 if heavy_moment else 2.8)
				kick_amt = 3.4 if heavy_moment else 2.4
				zoom_amt = 0.055 if killed_any else 0.035
				kick_dir = aim

		# 局部顿帧：只冻结攻受双方的动作 / 物理；飙血、刀光、碎石粒子全速爆发
		var freeze_actors: Array = [body]
		for e in hit_enemies:
			if is_instance_valid(e):
				freeze_actors.append(e)
				if e.has_method("lock_hit_vibe"):
					e.lock_hit_vibe(hs, active_w == "hammer")
		JuiceManager.hitstop(hs, 0.05, freeze_actors)
		JuiceManager.shake(sh)
		JuiceManager.kick_camera(kick_dir, kick_amt)
		JuiceManager.punch_zoom(zoom_amt)
		JuiceManager.play_hit_sfx_weapon(active_w, combo_step, killed_any, tipper_hit)

# ===== 鬼泣式节奏停顿派生（J -> J -> 稍停 0.25s -> J） =====
func _execute_pause_combo(aim: Vector2) -> void:
	_pending_attack.clear()
	hit_combo_count = 0
	_combo_timer = 0.0
	_since_last_attack = 0.0
	_attack_cd = heavy_cooldown + 0.05
	var w_id = get_active_weapon_id()
	var loadout: LoadoutComponent = body.loadout if ("loadout" in body) else null
	var bonus = loadout.get_attack_bonus_damage(true, JuiceManager.is_in_slowmo()) if loadout else 0

	if weapon_vfx:
		weapon_vfx.play_pause_combo(body.get_parent(), body.global_position, aim)
	JuiceManager.play_charge_release_sfx(2, false)
	open_switch_cancel_window(0.55)

	if w_id == "hammer":
		# 重锤节奏派生：「三连走廊地震波」（沿前方 210px 地面炸翻一排敌人！）
		emit_signal("combo_tech_triggered", "节奏派生·三连地震波!")
		var dir_x = sign(aim.x) if abs(aim.x) > 0.1 else 1.0
		_hit_world_props(140.0, Vector2(dir_x, 0.0))
		var hit_any = false
		for enemy in get_tree().get_nodes_in_group("enemies"):
			if not is_instance_valid(enemy) or not enemy.has_method("get_health"):
				continue
			var h: HealthComponent = enemy.get_health()
			if h == null or h.is_dead:
				continue
			var rel = enemy.global_position - body.global_position
			if abs(rel.y) <= 60.0 and rel.x * dir_x >= -15.0 and rel.x * dir_x <= 215.0:
				if enemy.has_method("check_front_shield"):
					enemy.check_front_shield(body.global_position, true)
				hit_any = true
				var killed = h.take_damage(4 + bonus, Vector2(dir_x * 260.0, -240.0), true)
				if not killed:
					if SaveManager.has_evo_node("flesh_3") and enemy.has_method("apply_homerun_flight"):
						enemy.apply_homerun_flight(dir_x)
						emit_signal("combo_tech_triggered", "高阶衍生·重锤全垒打!")
					elif enemy.has_method("apply_parry_stun"):
						enemy.apply_parry_stun(1.1, Vector2(dir_x, 0.0))
				if killed:
					_try_flesh1_heal()
					if loadout:
						loadout.on_heavy_or_skill_kill()
				emit_signal("attack_hit", enemy, 3, killed)
		JuiceManager.hitstop(0.09 if hit_any else 0.04)
		JuiceManager.shake(9.5)
	else:
		# 太刀节奏派生：「剑鞘拼刀斩」（自带 0.14s 自动弹反窗口 + 宽弧 3 伤斩！）
		emit_signal("combo_tech_triggered", "节奏派生·剑鞘拼刀斩!")
		if "parry" in body and body.parry and body.parry.cooldown_timer <= 0.0:
			body.parry.active_elapsed = 0.0  # 进攻自带精准弹反窗口（受冷却约束，绝不绕过 CD）
		_hit_world_props(85.0, aim)
		var hit_any = false
		for enemy in get_tree().get_nodes_in_group("enemies"):
			if not is_instance_valid(enemy) or not enemy.has_method("get_health"):
				continue
			var h: HealthComponent = enemy.get_health()
			if h == null or h.is_dead:
				continue
			var to_e = enemy.global_position - body.global_position
			if to_e.length() <= 82.0 and (to_e.length() < 26.0 or to_e.normalized().dot(aim) > -0.1):
				hit_any = true
				var killed = h.take_damage(3 + bonus, aim * 280.0 + Vector2(0, -140.0), true)
				if killed:
					_try_flesh1_heal()
					if loadout:
						loadout.on_heavy_or_skill_kill()
				emit_signal("attack_hit", enemy, 3, killed)
		if hit_any:
			JuiceManager.hitstop(0.085)
			JuiceManager.shake(7.5)
			JuiceManager.play_hit_sfx(3, false)

# ===== Q 键双武器瞬切派生（Switch Cancel） =====
func _execute_switch_entry(new_weapon_id: String, aim_dir: Vector2) -> void:
	_pending_attack.clear()
	var aim = aim_dir.normalized() if aim_dir.length() > 0.01 else Vector2.RIGHT
	var loadout: LoadoutComponent = body.loadout if ("loadout" in body) else null
	var bonus = loadout.get_attack_bonus_damage(true, JuiceManager.is_in_slowmo()) if loadout else 0

	if new_weapon_id == "hammer":
		if not body.is_on_floor():
			# 空中瞬切重锤：「陨星垂直下砸」高速砸地爆 130px 熔岩大震荡波！
			_meteor_slam_active = true
			body.velocity = Vector2(aim.x * 90.0, 680.0)
			if body.has_method("grant_invuln"):
				body.grant_invuln(0.35)
			JuiceManager.play_swing_sfx(3)
			return
		# 地面瞬切重锤：震荡横扫
		if SaveManager.has_evo_node("flesh_1") and body.has_method("grant_invuln"):
			body.grant_invuln(0.45)
		if weapon_vfx:
			weapon_vfx.play_switch_entry(body.get_parent(), body.global_position, aim, false)
		_hit_world_props(92.0, aim)
		for enemy in get_tree().get_nodes_in_group("enemies"):
			if not is_instance_valid(enemy) or not enemy.has_method("get_health"):
				continue
			var h: HealthComponent = enemy.get_health()
			if h == null or h.is_dead:
				continue
			var rel = enemy.global_position - body.global_position
			if rel.length() <= 96.0:
				if enemy.has_method("check_front_shield"):
					enemy.check_front_shield(body.global_position, true)
				var d = rel.normalized() if rel.length() > 2.0 else aim
				var killed = h.take_damage(3 + bonus, d * 340.0 + Vector2(0, -160.0), true)
				if not killed and enemy.has_method("apply_parry_stun"):
					enemy.apply_parry_stun(0.9, d)
				if killed:
					_try_flesh1_heal()
					if loadout:
						loadout.on_heavy_or_skill_kill()
				emit_signal("attack_hit", enemy, 3, killed)
		JuiceManager.hitstop(0.085)
		JuiceManager.shake(8.5)
		JuiceManager.play_charge_release_sfx(2, false)
	elif new_weapon_id == "spear":
		# 瞬切穿刺枪：「回马穿心突刺」（128px 直线破盾贯穿 + 优雅后撤微跳拉开最佳枪尖暴击距离！）
		if weapon_vfx:
			weapon_vfx.play_switch_entry(body.get_parent(), body.global_position, aim, not body.is_on_floor())
		_hit_world_props(128.0, aim)
		var hit_any_sp = false
		for enemy in get_tree().get_nodes_in_group("enemies"):
			if not is_instance_valid(enemy) or not enemy.has_method("get_health"):
				continue
			var h: HealthComponent = enemy.get_health()
			if h == null or h.is_dead:
				continue
			var rel = enemy.global_position - body.global_position
			var along_s = rel.dot(aim)
			var perp_s = abs(rel.x * (-aim.y) + rel.y * aim.x)
			if along_s >= -8.0 and along_s <= 132.0 and perp_s <= 28.0:
				if enemy.has_method("check_front_shield"):
					enemy.check_front_shield(body.global_position, true)
				hit_any_sp = true
				var tip_add = 1 if along_s >= 56.0 else 0
				var killed = h.take_damage(3 + bonus + tip_add, aim * 260.0 + Vector2(0, -130.0), true)
				if not killed and enemy.has_method("apply_parry_stun"):
					enemy.apply_parry_stun(0.75, aim)
				if killed:
					_try_flesh1_heal()
					if loadout:
						loadout.on_heavy_or_skill_kill()
				emit_signal("attack_hit", enemy, 3, killed)
		# 后撤微跳拉距，刚好卡在枪尖暴击区间
		var retreat_x = -sign(aim.x) if abs(aim.x) > 0.1 else -(body.movement.facing if "movement" in body else 1.0)
		body.velocity = Vector2(retreat_x * 165.0, min(body.velocity.y, -110.0))
		JuiceManager.hitstop(0.08 if hit_any_sp else 0.03)
		JuiceManager.shake(7.0)
		JuiceManager.play_blink_slash_sfx()
	else:
		# 瞬切太刀：「居合拉回斩」（双弧十字斩 + 真空回吸把前方怪直接拽回刀前！）
		body.velocity.x = aim.x * 210.0
		if weapon_vfx:
			weapon_vfx.play_switch_entry(body.get_parent(), body.global_position, aim, false)
		_hit_world_props(92.0, aim)
		var face_x = sign(aim.x) if abs(aim.x) > 0.1 else (body.movement.facing if "movement" in body else 1.0)
		var snap_x = body.global_position.x + face_x * 30.0
		for enemy in get_tree().get_nodes_in_group("enemies"):
			if not is_instance_valid(enemy) or not enemy.has_method("get_health"):
				continue
			var h: HealthComponent = enemy.get_health()
			if h == null or h.is_dead:
				continue
			var rel = enemy.global_position - body.global_position
			if rel.length() <= 96.0 and (rel.length() < 30.0 or rel.normalized().dot(aim) > -0.1):
				var killed = h.take_damage(2 + bonus, Vector2(-face_x * 120.0, -185.0), true)
				if not killed:
					enemy.global_position.x = lerpf(enemy.global_position.x, snap_x, 0.65)
					if enemy.has_method("apply_launch_juggle"):
						enemy.apply_launch_juggle(-185.0, 0.42, snap_x)
				if killed and loadout:
					loadout.on_heavy_or_skill_kill()
				emit_signal("attack_hit", enemy, 2, killed)
		JuiceManager.hitstop(0.075)
		JuiceManager.shake(6.5)
		JuiceManager.play_blink_slash_sfx()

func _detonate_meteor_slam() -> void:
	var loadout: LoadoutComponent = body.loadout if ("loadout" in body) else null
	var bonus = loadout.get_attack_bonus_damage(true, JuiceManager.is_in_slowmo()) if loadout else 0
	if weapon_vfx:
		weapon_vfx.play_switch_entry(body.get_parent(), body.global_position, Vector2.DOWN, true)
	_hit_world_props(135.0, Vector2.DOWN)
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or not enemy.has_method("get_health"):
			continue
		var h: HealthComponent = enemy.get_health()
		if h == null or h.is_dead:
			continue
		var rel = enemy.global_position - body.global_position
		if rel.length() <= 135.0:
			if enemy.has_method("check_front_shield"):
				enemy.check_front_shield(body.global_position, true)
			var d = rel.normalized() if rel.length() > 2.0 else Vector2.UP
			var killed = h.take_damage(4 + bonus, d * 360.0 + Vector2(0, -240.0), true)
			if not killed and enemy.has_method("apply_parry_stun"):
				enemy.apply_parry_stun(1.4, d)
			if killed:
				_try_flesh1_heal()
				if loadout:
					loadout.on_heavy_or_skill_kill()
			emit_signal("attack_hit", enemy, 3, killed)
	JuiceManager.hitstop(0.115)
	JuiceManager.shake(12.0)
	JuiceManager.play_charge_release_sfx(3, true)

func _hit_world_props(reach: float, aim: Vector2) -> void:
	for door in get_tree().get_nodes_in_group("doors"):
		if is_instance_valid(door) and door.has_method("smash"):
			var to_d = door.global_position - body.global_position
			if to_d.length() <= reach + 14.0 and (to_d.length() < 28.0 or to_d.normalized().dot(aim) > -0.1):
				door.smash(aim.x if abs(aim.x) > 0.1 else sign(to_d.x))
	for barrel in get_tree().get_nodes_in_group("barrels"):
		if is_instance_valid(barrel) and barrel.has_method("detonate") and not barrel.is_exploded:
			var to_b = barrel.global_position - body.global_position
			if to_b.length() <= reach + 12.0 and (to_b.length() < 28.0 or to_b.normalized().dot(aim) > -0.1):
				barrel.detonate()
	for laser in get_tree().get_nodes_in_group("lasers"):
		if is_instance_valid(laser) and laser.is_active:
			if laser.get_switch_pos().distance_to(body.global_position) <= reach + 12.0:
				laser.disable_gate()

func _find_magnet_target(aim: Vector2) -> Node2D:
	var best: Node2D = null
	var best_dist: float = heavy_magnet_range
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or not enemy.has_method("get_health"):
			continue
		var h: HealthComponent = enemy.get_health()
		if h == null or h.is_dead:
			continue
		var to_e = enemy.global_position - body.global_position
		var dist = to_e.length()
		if dist <= best_dist and dist > 1.0 and to_e.normalized().dot(aim) > 0.25:
			best_dist = dist
			best = enemy
	return best

func _execute_charge_attack(aim_dir: Vector2, tier: int, is_perfect: bool) -> void:
	_pending_attack.clear()
	var aim = aim_dir.normalized() if aim_dir.length() > 0.01 else Vector2.RIGHT
	var active_w = get_active_weapon_id()
	var w_data = get_active_weapon_data()
	var tier_idx = clampi(tier - 1, 0, 2)
	var dmg_table: Array = w_data.get("charge_damages", [3, 4, 5, 6])
	var range_table: Array = w_data.get("charge_ranges", [76.0, 96.0, 120.0])

	_attack_cd = (0.20 if active_w == "katana" else (0.42 if active_w == "hammer" else 0.30)) + float(tier_idx) * 0.08
	hit_combo_count = 0
	_combo_timer = 0.0
	_since_last_attack = 0.0

	var start_pos = body.global_position
	var lunge_mult = 0.65 if tier == 1 else (0.95 if tier == 2 else (1.30 if is_perfect else 1.12))

	# 三把武器截然不同的 8 方向蓄力位移与形态：
	# 1) 断刃：「八方拔刀居合突斩」——朝 8 方向高速突进位移（含斜上/斜下），斩穿路径与落点！
	# 2) 重锤：「八方陨岩震荡重锤」——短距沉重砸击并在 8 方向落点爆出超大 360° 熔岩地震冲击波！
	# 3) 穿刺枪：「八方音爆贯穿龙枪」——原地微后坐稳桩，发射超长 8 方向贯穿枪芒（最远 212px）！
	if active_w == "katana":
		var dash_spd = 350.0 * lunge_mult
		body.velocity = aim * dash_spd
		if aim.y < -0.2:
			body.velocity.y = min(body.velocity.y, aim.y * dash_spd * 0.92)
		for k in range(3):
			JuiceManager.spawn_afterimage(body.get_parent(), start_pos + aim * (float(k) * 18.0), Vector2(16, 22), Color(0.28, 0.96, 1.0) if tier < 3 else Color(1.0, 0.92, 0.35), 0.18)
	elif active_w == "hammer":
		body.velocity = aim * (155.0 * lunge_mult)
		if body.is_on_floor() and aim.y > 0.2:
			body.velocity.y = 0.0
		JuiceManager.spawn_afterimage(body.get_parent(), start_pos, Vector2(18, 24), Color(1.0, 0.45, 0.18), 0.18)
	else:
		# 穿刺枪蓄力：稳桩微后坐，绝不冲进怪堆送头
		body.velocity = -aim * (75.0 + float(tier) * 18.0)
		JuiceManager.spawn_afterimage(body.get_parent(), start_pos, Vector2(15, 22), Color(0.32, 1.0, 0.80), 0.16)

	if weapon_vfx:
		weapon_vfx.play_charge_release(body.get_parent(), body.global_position, aim, tier, is_perfect)
	JuiceManager.play_charge_release_sfx(tier, is_perfect)
	emit_signal("charge_released", tier, is_perfect, aim)

	var loadout: LoadoutComponent = body.loadout if ("loadout" in body) else null
	var in_slowmo = JuiceManager.is_in_slowmo()
	var bone_bonus = loadout.consume_bone_stacks(in_slowmo) if loadout else 0
	var blackout_blast = (loadout != null and loadout.has_combo_blackout and in_slowmo)

	if (tier >= 3 or SaveManager.has_evo_node("flesh_1")) and body.has_method("grant_invuln"):
		body.grant_invuln(0.45 if SaveManager.has_evo_node("flesh_1") else 0.32)
		if tier >= 3:
			JuiceManager.spawn_shockwave(body.get_parent(), body.global_position, 96.0, 5.0, Color(1.0, 0.9, 0.35), 0.24)

	var range_mult = loadout.get_charge_range_mult() if loadout else 1.0
	var reach = float(range_table[tier_idx]) * (1.15 if is_perfect else 1.0) * range_mult
	if blackout_blast:
		reach *= 1.32
		JuiceManager.spawn_shockwave(body.get_parent(), body.global_position, 130.0, 7.0, Color(1.0, 0.2, 0.55), 0.30)

	var base_dmg = int(dmg_table[3] if (tier >= 3 and is_perfect) else dmg_table[tier_idx])
	var dmg = base_dmg + bone_bonus + (3 if blackout_blast else 0) + (loadout.get_attack_bonus_damage(true, in_slowmo) if loadout else 0)
	var stun_dur = (0.50 if tier == 1 else (0.90 if tier == 2 else (1.55 if is_perfect else 1.30))) + (0.45 if active_w == "hammer" else 0.0) + (loadout.get_heavy_stun_bonus() if loadout else 0.0)
	var kb_power = (250.0 if tier == 1 else (330.0 if tier == 2 else (430.0 if is_perfect else 370.0))) * knockback_mult
	var kb_up = (-120.0 if tier == 1 else (-155.0 if tier == 2 else (-200.0 if is_perfect else -170.0))) * knockback_mult

	_hit_world_props(reach, aim)

	var slam_center = body.global_position + aim * (28.0 if active_w == "hammer" else 0.0)
	var hit_any = false
	var killed_any = false
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or not enemy.has_method("get_health"):
			continue
		var h: HealthComponent = enemy.get_health()
		if h == null or h.is_dead:
			continue
		var to_enemy = enemy.global_position - body.global_position
		var dist = to_enemy.length()
		var hit_cone = false
		if active_w == "spear":
			# 穿刺枪 8 方向超长直线贯穿（宽 34px 走廊全穿！）
			var along_c = to_enemy.dot(aim)
			var perp_c = abs(to_enemy.x * (-aim.y) + to_enemy.y * aim.x)
			hit_cone = (along_c >= -12.0 and along_c <= reach and perp_c <= 34.0)
		elif active_w == "hammer":
			# 重锤 8 方向落点超大 360° 震荡波（所有处于冲击圈内的怪全吃满！）
			hit_cone = (enemy.global_position.distance_to(slam_center) <= reach)
		else:
			# 断刃 8 方向拔刀突斩（8方向细长刀道 + 身周贴身判定）
			var along_k = to_enemy.dot(aim)
			var perp_k = abs(to_enemy.x * (-aim.y) + to_enemy.y * aim.x)
			hit_cone = (dist < 36.0) or (along_k >= -8.0 and along_k <= reach and perp_k <= 42.0)
		if hit_cone:
			# 铁律：三把武器任意段位蓄力重击 100% 砸碎持盾兵护盾并打断霸体！
			if enemy.has_method("check_front_shield"):
				enemy.check_front_shield(body.global_position, true)
			hit_any = true
			var c_dmg = dmg + (1 if (active_w == "spear" and to_enemy.dot(aim) >= 68.0) else 0)
			var kb = (to_enemy.normalized() if dist > 2.0 else aim) * kb_power + Vector2(0.0, kb_up)
			var killed = h.take_damage(c_dmg, kb, true)
			if killed:
				killed_any = true
				_try_flesh1_heal()
				if loadout:
					loadout.on_heavy_or_skill_kill()
			else:
				if active_w == "hammer" and tier >= 2 and SaveManager.has_evo_node("flesh_3") and enemy.has_method("apply_homerun_flight"):
					var hdir = sign(to_enemy.x) if abs(to_enemy.x) > 4.0 else (sign(aim.x) if abs(aim.x) > 0.1 else 1.0)
					enemy.apply_homerun_flight(hdir)
					emit_signal("combo_tech_triggered", "高阶衍生·重锤全垒打!")
				elif enemy.has_method("apply_parry_stun"):
					enemy.apply_parry_stun(stun_dur, aim)
				# 赛博树 3 阶「断刃·延迟次元斩」：3 段满蓄 / 精准反击命中后 0.42s 原地爆开十字次元刀裂！
				if active_w == "katana" and tier >= 3 and SaveManager.has_evo_node("cyber_3"):
					_pending_dimension_cuts.append({"target": enemy, "pos": enemy.global_position, "timer": 0.42})
			if weapon_vfx:
				weapon_vfx.play_hit(body.get_parent(), enemy.global_position, aim, 3 if tier >= 2 else 2, killed)
			emit_signal("attack_hit", enemy, 3 if tier >= 2 else 2, killed)

	if hit_any:
		open_switch_cancel_window(0.55)
		# 断刃蓄力命中额外大幅返还技能 CD（0.8s / 1.2s / 1.6s）
		if active_w == "katana":
			var refund = 0.8 + float(tier_idx) * 0.4
			if "innate_skill" in body and body.innate_skill:
				body.innate_skill.reduce_cooldown(refund)
			if "evo_skill" in body and body.evo_skill:
				body.evo_skill.reduce_cooldown(refund)
		if aim.y > 0.6 and not body.is_on_floor():
			body.velocity.y = -325.0 - float(tier) * 18.0
			emit_signal("pogo_bounced")
		var w_hs = 0.025 if active_w == "hammer" else 0.0
		var w_sh = 2.0 if active_w == "hammer" else 0.0
		var hs = (0.06 if tier == 1 else (0.10 if tier == 2 else (0.15 if (is_perfect or killed_any) else 0.12))) + w_hs
		var sh = (5.0 if tier == 1 else (8.0 if tier == 2 else (12.0 if (is_perfect or killed_any) else 9.5))) + w_sh
		JuiceManager.hitstop(hs)
		JuiceManager.shake(sh)
		JuiceManager.play_hit_sfx_weapon(active_w, 3 if tier >= 2 else 2, killed_any, active_w == "spear")
	else:
		JuiceManager.shake(1.5 if tier == 1 else (3.0 if tier == 2 else (5.0 if is_perfect else 3.5)))

func _try_flesh1_heal() -> void:
	# 回血唯一主力收敛：若核心槽已装「噬血腺体」则不重复叠回血，防止单杀暴回 3 血
	if body and "loadout" in body and body.loadout and body.loadout.has_item("flesh_gland"):
		return
	if SaveManager.has_evo_node("flesh_1") and body and "health" in body and body.health:
		if body.health.hp < body.health.max_hp:
			body.health.hp = min(body.health.hp + 1, body.health.max_hp)
			JuiceManager.spawn_shockwave(body.get_parent(), body.global_position, 30.0, 3.0, Color(0.35, 1.0, 0.55), 0.18)

func _tick_dimension_cuts(delta: float) -> void:
	if _pending_dimension_cuts.is_empty() or body == null:
		return
	var world = body.get_parent()
	for i in range(_pending_dimension_cuts.size() - 1, -1, -1):
		_pending_dimension_cuts[i]["timer"] -= delta
		var tgt = _pending_dimension_cuts[i]["target"]
		if is_instance_valid(tgt):
			_pending_dimension_cuts[i]["pos"] = tgt.global_position
		if _pending_dimension_cuts[i]["timer"] <= 0.0:
			var p: Vector2 = _pending_dimension_cuts[i]["pos"]
			_pending_dimension_cuts.remove_at(i)
			# 像素十字次元裂刃序列帧 + 像素飙血 + 二次爆发伤害！
			PixelVfxScript.play(world, "katana_heavy", p, randf_range(-0.6, 0.6), false, 1.05, Color(0.82, 0.96, 1.0), 1.05, 0.82, 0.15, 8)
			PixelVfxScript.play(world, "hit_flesh_blood", p, Vector2.RIGHT.angle(), false, 1.2, Color.WHITE, 1.0, 0.68, 0.0, 8)
			JuiceManager.spawn_hit_cross(world, p, 0.78, 34.0, Color(0.42, 0.98, 1.0), 0.22)
			JuiceManager.play_blink_slash_sfx()
			JuiceManager.shake(5.5)
			if is_instance_valid(tgt) and tgt.has_method("get_health") and not tgt.get_health().is_dead:
				var killed = tgt.get_health().take_damage(4, Vector2(0, -190.0), true)
				emit_signal("combo_tech_triggered", "延迟次元斩 爆裂!")
				if killed and body.has_method("notify_enemy_killed"):
					body.notify_enemy_killed()
