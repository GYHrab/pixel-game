extends Node
class_name LoadoutComponent

signal loadout_changed()
signal first_equip_quote(text: String)
signal synergy_triggered(text: String)

const MAX_SLOTS: int = 6

var slots: Array[String] = ["", "", "", "", "", ""]
var cyber_count: int = 0
var flesh_count: int = 0
var has_rejection: bool = false
var has_combo_blackout: bool = false  # 跨系彩蛋：断电反杀（超频反应眼 + 骨刺腱索）

# 动态战斗资源（由装备被动驱动）
var shield_charges: int = 0
var bone_stacks: int = 0
var _equipped_ever: bool = false

var _base_max_hp: int = 15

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

func equip_item(item_id: String, replace_index: int = -1) -> bool:
	if EquipmentDB.get_item(item_id).is_empty():
		return false
	if slots.has(item_id):
		return false
	var idx = replace_index
	if idx < 0:
		for i in range(MAX_SLOTS):
			if slots[i] == "":
				idx = i
				break
	if idx < 0 or idx >= MAX_SLOTS:
		return false
	slots[idx] = item_id
	_recalculate()
	if not _equipped_ever:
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
	slots[slot_index] = ""
	_recalculate()
	emit_signal("loadout_changed")
	return true

func export_slots() -> Array[String]:
	return slots.duplicate()

func load_slots(new_slots: Array[String], suppress_signals: bool = true) -> void:
	for i in range(MAX_SLOTS):
		slots[i] = new_slots[i] if i < new_slots.size() else ""
	_recalculate(suppress_signals)
	emit_signal("loadout_changed")

func _recalculate(suppress_synergy_toast: bool = false) -> void:
	var prev_cyber_syn = (cyber_count >= 2)
	var prev_flesh_syn = (flesh_count >= 2)
	var prev_blackout = has_combo_blackout

	cyber_count = 0
	flesh_count = 0
	for id in slots:
		if id == "":
			continue
		var d = EquipmentDB.get_item(id)
		if d.get("faction", "") == "cyber":
			cyber_count += 1
		elif d.get("faction", "") == "flesh":
			flesh_count += 1

	has_rejection = (cyber_count > 0 and flesh_count > 0)
	has_combo_blackout = has_item("cyber_eye") and has_item("flesh_tendon")

	# 同步血量上限变化（血肉 2 件共振 +3 HP；跨系排异 -2 HP）
	var parent_p = get_parent()
	if parent_p and "health" in parent_p and parent_p.health:
		var bonus = (3 if flesh_count >= 2 else 0) - (2 if has_rejection else 0)
		var new_max = max(5, _base_max_hp + bonus)
		var delta_max = new_max - parent_p.health.max_hp
		parent_p.health.max_hp = new_max
		if delta_max > 0:
			parent_p.health.hp = min(parent_p.health.hp + delta_max, new_max)
		else:
			parent_p.health.hp = min(parent_p.health.hp, new_max)

	if not suppress_synergy_toast:
		if cyber_count >= 2 and not prev_cyber_syn:
			emit_signal("synergy_triggered", "【赛博共振 2/6】冲刺与技能冷却速度 +25%!")
		elif flesh_count >= 2 and not prev_flesh_syn:
			emit_signal("synergy_triggered", "【血肉共振 2/6】血上限+3、蓄力范围 +20%!")
		elif has_combo_blackout and not prev_blackout:
			emit_signal("synergy_triggered", "【跨系联动·断电反杀】慢放出刀满骨刺炸团!")

# ===== 纯查询与事件接口（供各模块零耦合调用） =====

func get_cd_speed_mult() -> float:
	return 1.25 if cyber_count >= 2 else 1.0

func get_slowmo_duration() -> float:
	return 0.85 if has_item("cyber_eye") else 0.42

func get_light_range_mult() -> float:
	return 1.25 if has_item("cyber_blade") else 1.0

func get_charge_range_mult() -> float:
	return 1.20 if flesh_count >= 2 else 1.0

func get_attack_bonus_damage(is_heavy_or_charge: bool, in_slowmo: bool) -> int:
	var bonus = 0
	if has_item("cyber_blade") and is_heavy_or_charge:
		bonus += 1
	if has_item("cyber_eye") and in_slowmo:
		bonus += 2
	if has_rejection and is_heavy_or_charge:
		bonus += 1  # 跨系玻璃大炮增伤
	return bonus

func on_light_hit() -> void:
	if has_item("flesh_tendon"):
		bone_stacks = min(bone_stacks + 1, 4)

func consume_bone_stacks(in_slowmo: bool) -> int:
	if not has_item("flesh_tendon"):
		return 0
	# 跨系彩蛋「断电反杀」：慢放中出蓄力直接白送满 4 层！
	var stacks = 4 if (has_combo_blackout and in_slowmo) else bone_stacks
	bone_stacks = 0
	return stacks

func on_any_parry() -> float:
	# 返回电容回充胸甲额外减少的技能 CD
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
	# 噬血腺体：重击/蓄力/技能击杀回血，返回回复量
	if not has_item("flesh_gland"):
		return 0
	var parent_p = get_parent()
	if parent_p and "health" in parent_p and parent_p.health:
		var heal = 2 if parent_p.health.hp_ratio() <= 0.5 else 1
		parent_p.health.hp = min(parent_p.health.hp + heal, parent_p.health.max_hp)
		return heal
	return 0

func trigger_spring_shockwave(world: Node, origin: Vector2) -> void:
	if not has_item("flesh_spring") or not is_instance_valid(world):
		return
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
