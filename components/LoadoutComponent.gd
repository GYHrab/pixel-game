extends Node
class_name LoadoutComponent

signal loadout_changed()
signal first_equip_quote(text: String)
signal synergy_triggered(text: String)

# 五槽脊柱结构：0=核心, 1=装备, 2..4=饰品1..3（武器独立走 Q 键双武器栏！）
const MAX_SLOTS: int = 5
const MAIN_SLOT_COUNT: int = 2
const DEFAULT_BASE_MAX_HP: int = 8

var slots: Array[String] = ["native_heart", "", "", "", ""]
var core_faction: String = "native"   # 核心槽派系："native" | "cyber" | "flesh" | ""
var gear_faction: String = ""         # 装备槽派系
var core_gear_resonance: String = ""  # 核心+装备同系共鸣："cyber" | "flesh" | ""
var trinket_cyber_count: int = 0
var trinket_flesh_count: int = 0
var trinket_resonance: String = ""    # 3同系饰品共鸣："cyber" | "flesh" | ""
var cyber_count: int = 0              # 兼容统计（核心+装备赛博数）
var flesh_count: int = 0              # 兼容统计（核心+装备血肉数）
var main_faction: String = "native"
var has_rejection: bool = false
var rejection_count: int = 0          # 非原生核心时，装备或饰品槽中异系插件数量
var rejection_cd_penalty: float = 0.0 # 每件 +5%，上限 +20%
var has_combo_blackout: bool = false  # 跨系彩蛋：断电反杀（超频反应眼 + 骨刺腱索）
var has_native_heart: bool = true

# 动态战斗资源（由装备被动驱动）
var shield_charges: int = 0
var bone_stacks: int = 0
var _spring_cd: float = 0.0        # 弹簧肌纤维震地波 2.4s 内置冷却（防贴墙无限震晕赖招）
var _equipped_ever: bool = false

var _base_max_hp: int = DEFAULT_BASE_MAX_HP

func _process(delta: float) -> void:
	if _spring_cd > 0.0:
		_spring_cd = max(0.0, _spring_cd - delta / max(Engine.time_scale, 0.01))

func set_base_max_hp(hp_val: int) -> void:
	_base_max_hp = hp_val

func get_filled_count() -> int:
	var n = 0
	for s in slots:
		if s != "":
			n += 1
	return n

func get_equipped_ids() -> Array:
	var res: Array = []
	for s in slots:
		if s != "":
			res.append(s)
	return res

func has_item(id: String) -> bool:
	return slots.has(id)

func find_target_slot(item_id: String) -> int:
	var d = EquipmentDB.get_item(item_id)
	if d.is_empty():
		return -1
	var stype = str(d.get("slot_type", ""))
	match stype:
		"core":
			return 0
		"gear":
			return 1
		"trinket":
			for i in range(MAIN_SLOT_COUNT, MAX_SLOTS):
				if slots[i] == "":
					return i
			return -1
		_:
			return -1

func equip_item(item_id: String, replace_index: int = -1) -> bool:
	if EquipmentDB.get_item(item_id).is_empty():
		return false
	if slots.has(item_id):
		return false
	var idx = replace_index if replace_index >= 0 else find_target_slot(item_id)
	if idx < 0 or idx >= MAX_SLOTS:
		return false
	if not EquipmentDB.can_fit_slot(item_id, idx):
		return false
	var prev_id = slots[idx]
	slots[idx] = item_id
	if prev_id == "native_heart" and item_id != "native_heart":
		RunState.native_heart_broken = true
	_recalculate()
	if item_id != "native_heart" and not _equipped_ever:
		_equipped_ever = true
		var meta = RunState.get_character_meta()
		emit_signal("first_equip_quote", meta.get("first_equip", "000号：「这具身体……好像用过这个。」"))
	emit_signal("loadout_changed")
	return true

func unequip_slot(slot_index: int) -> bool:
	if slot_index < 0 or slot_index >= MAX_SLOTS:
		return false
	if slots[slot_index] == "":
		return false
	var prev_id = slots[slot_index]
	if prev_id == "native_heart":
		RunState.native_heart_broken = true
	slots[slot_index] = ""
	_recalculate()
	emit_signal("loadout_changed")
	return true

func export_slots() -> Array[String]:
	return slots.duplicate()

func load_slots(new_slots: Array[String], suppress_signals: bool = true) -> void:
	var seen: Array[String] = []
	for i in range(MAX_SLOTS):
		var raw_id = str(new_slots[i]) if i < new_slots.size() else ""
		if raw_id == "" or seen.has(raw_id) or not EquipmentDB.can_fit_slot(raw_id, i):
			slots[i] = ""
		else:
			seen.append(raw_id)
			slots[i] = raw_id
	_recalculate(suppress_signals)
	emit_signal("loadout_changed")

func _recalculate(suppress_synergy_toast: bool = false) -> void:
	var prev_cg = core_gear_resonance
	var prev_tr = trinket_resonance
	var prev_blackout = has_combo_blackout

	core_faction = str(EquipmentDB.get_item(slots[0]).get("faction", "")) if slots[0] != "" else ""
	gear_faction = str(EquipmentDB.get_item(slots[1]).get("faction", "")) if slots[1] != "" else ""
	has_native_heart = (slots[0] == "native_heart")

	cyber_count = (1 if core_faction == "cyber" else 0) + (1 if gear_faction == "cyber" else 0)
	flesh_count = (1 if core_faction == "flesh" else 0) + (1 if gear_faction == "flesh" else 0)
	main_faction = core_faction

	# 1. 核心 + 装备同系共鸣（原生心脏不参与共鸣也不引发排异）
	if core_faction == "cyber" and gear_faction == "cyber":
		core_gear_resonance = "cyber"
	elif core_faction == "flesh" and gear_faction == "flesh":
		core_gear_resonance = "flesh"
	else:
		core_gear_resonance = ""

	# 2. 3 同系饰品共鸣（槽 2..4 全满且同派系，即使核心是原生心脏也能吃满！）
	trinket_cyber_count = 0
	trinket_flesh_count = 0
	for i in range(MAIN_SLOT_COUNT, MAX_SLOTS):
		var tid = slots[i]
		if tid == "":
			continue
		var tf = str(EquipmentDB.get_item(tid).get("faction", ""))
		if tf == "cyber":
			trinket_cyber_count += 1
		elif tf == "flesh":
			trinket_flesh_count += 1

	if trinket_cyber_count >= 3:
		trinket_resonance = "cyber"
	elif trinket_flesh_count >= 3:
		trinket_resonance = "flesh"
	else:
		trinket_resonance = ""

	# 3. 排异规则：核心槽装了非原生核心（赛博/血肉）时，任何异系装备或饰品每件 +5% CD（上限 +20%，绝不扣血不减速）
	rejection_count = 0
	if core_faction == "cyber" or core_faction == "flesh":
		for i in range(1, MAX_SLOTS):
			var sid = slots[i]
			if sid == "":
				continue
			var sf = str(EquipmentDB.get_item(sid).get("faction", ""))
			if (sf == "cyber" or sf == "flesh") and sf != core_faction:
				rejection_count += 1
	rejection_cd_penalty = min(float(rejection_count) * 0.05, 0.20)
	has_rejection = rejection_count > 0
	has_combo_blackout = has_item("cyber_eye") and has_item("flesh_tendon")

	# 精准清理动态战斗资源
	if not has_item("cyber_chest"):
		shield_charges = 0
	if not has_item("flesh_tendon"):
		bone_stacks = 0

	# 同步血量上限（血肉核心+装备共鸣 +2 HP；狂热骨髓囊饰品 +2 HP；仅调 max_hp 并钳制，不借装卸回血）
	var parent_p = get_parent()
	if parent_p and "health" in parent_p and parent_p.health:
		var bonus = (2 if core_gear_resonance == "flesh" else 0) + (2 if has_item("flesh_marrow") else 0)
		var new_max = max(5, _base_max_hp + bonus)
		parent_p.health.max_hp = new_max
		parent_p.health.hp = min(parent_p.health.hp, new_max)

	if not suppress_synergy_toast:
		if core_gear_resonance == "cyber" and prev_cg != "cyber":
			emit_signal("synergy_triggered", "【核心共鸣·赛博】技能与冲刺冷却速度 +15%!")
		elif core_gear_resonance == "flesh" and prev_cg != "flesh":
			emit_signal("synergy_triggered", "【核心共鸣·血肉】生命上限 +2!")
		elif trinket_resonance == "cyber" and prev_tr != "cyber":
			emit_signal("synergy_triggered", "【3饰品共鸣·赛博】暴击反击+1伤 · 击杀刷新冲刺!")
		elif trinket_resonance == "flesh" and prev_tr != "flesh":
			emit_signal("synergy_triggered", "【3饰品共鸣·血肉】蓄力范围+25% · 重击额外+1伤!")
		elif has_combo_blackout and not prev_blackout:
			emit_signal("synergy_triggered", "【跨系联动·断电反杀】慢放出刀满骨刺炸团!")

# ===== 纯查询与事件接口（供各模块零耦合调用） =====

func get_cd_speed_mult() -> float:
	var base_mult = 1.15 if core_gear_resonance == "cyber" else 1.0
	return base_mult / (1.0 + rejection_cd_penalty)

func get_dash_cd_reduction() -> float:
	return 0.15 if has_item("cyber_coil") else 0.0

func get_ult_charge_mult() -> float:
	return 1.25 if has_item("cyber_coil") else 1.0

func get_skill_bonus_damage() -> int:
	return 1 if has_item("cyber_lens") else 0

func get_counter_window_duration() -> float:
	return 2.4 if has_item("cyber_lens") else 1.8

func get_charge_speed_mult() -> float:
	return 1.20 if has_item("flesh_fang") else 1.0

func get_heavy_stun_bonus() -> float:
	return 0.4 if has_item("flesh_fang") else 0.0

func has_kill_dash_refresh() -> bool:
	return trinket_resonance == "cyber"

func get_slowmo_duration() -> float:
	return 0.85 if has_item("cyber_eye") else 0.42

func get_light_range_mult() -> float:
	var m = 1.25 if has_item("cyber_blade") else 1.0
	var p = get_parent()
	if has_item("flesh_marrow") and p and "health" in p and p.health and p.health.hp_ratio() <= 0.5:
		m += 0.18
	return m

func get_charge_range_mult() -> float:
	return 1.25 if trinket_resonance == "flesh" else 1.0

func get_attack_bonus_damage(is_heavy_or_charge: bool, in_slowmo: bool) -> int:
	var bonus = 0
	if has_item("cyber_blade") and is_heavy_or_charge:
		bonus += 1
	if has_item("cyber_eye") and in_slowmo:
		bonus += 2
	if trinket_resonance == "cyber" and in_slowmo:
		bonus += 1
	if trinket_resonance == "flesh" and is_heavy_or_charge:
		bonus += 1
	return min(bonus, 3)  # 单发装备+共鸣增伤软上限，确保3同系共鸣有体感提升但不致数值失控

func on_light_hit() -> void:
	if has_item("flesh_tendon"):
		bone_stacks = min(bone_stacks + 1, 4)

func consume_bone_stacks(in_slowmo: bool) -> int:
	if not has_item("flesh_tendon"):
		return 0
	var stacks = 4 if (has_combo_blackout and in_slowmo) else bone_stacks
	bone_stacks = 0
	return stacks

func on_any_parry() -> float:
	if has_item("cyber_chest"):
		shield_charges = min(shield_charges + 1, 2)
		return 1.5
	return 0.0

func try_absorb_shield() -> bool:
	if shield_charges > 0:
		shield_charges -= 1
		return true
	return false

func on_heavy_or_skill_kill() -> int:
	if not has_item("flesh_gland"):
		return 0
	var parent_p = get_parent()
	if parent_p and "health" in parent_p and parent_p.health:
		var heal = 2 if parent_p.health.hp_ratio() <= 0.5 else 1
		parent_p.health.hp = min(parent_p.health.hp + heal, parent_p.health.max_hp)
		return heal
	return 0

func trigger_spring_shockwave(world: Node, origin: Vector2) -> void:
	if not has_item("flesh_spring") or _spring_cd > 0.0 or not is_instance_valid(world):
		return
	_spring_cd = 2.4
	JuiceManager.spawn_shockwave(world, origin, 85.0, 4.5, Color(0.95, 0.25, 0.45), 0.22)
	for enemy in world.get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or not enemy.has_method("get_health"):
			continue
		var h: HealthComponent = enemy.get_health()
		if h == null or h.is_dead:
			continue
		var rel = enemy.global_position - origin
		if rel.length() <= 85.0:
			var dir = rel.normalized() if rel.length() > 2.0 else Vector2.UP
			var killed = h.take_damage(1, dir * 180.0 + Vector2(0, -120.0), false)
			if not killed and enemy.has_method("apply_parry_stun"):
				enemy.apply_parry_stun(1.2, dir)
			if killed:
				var p = get_parent()
				if p and p.has_method("notify_enemy_killed"):
					p.notify_enemy_killed()
