extends Node

# 《脊城》3 槽位永久存档管理器（严格保存在游戏本体目录 saves/ 下，绝不写 C 盘 AppData！）
# 铁律：死亡绝不掉进化点（EP）、绝不清空已点亮的进化树节点，仅切换/重置存档槽时独立计算。

signal save_changed()
signal evo_points_gained(amount: int, total: int)
signal save_warning(msg: String)

const SAVE_VERSION: int = 2
const MAX_SAVE_SLOTS: int = 3
# 测试版启动重置开关（正式跨局留存默认设为 false，保留玩家真实存档与进度！）
const DEBUG_RESET_ON_START: bool = false
# 调试加 EP 快捷键开关（独立于 DEBUG_RESET_ON_START，默认关闭防止测试/正式包误刷 EP）
const DEBUG_ALLOW_EP_CHEAT: bool = false

const DEFAULT_EQUIPPED_SLOTS: Array[String] = ["native_heart", "", "", "", ""]
const DEFAULT_STASH_ITEMS: Array[String] = ["native_heart"]
const DEFAULT_WEAPONS: Array[String] = ["katana"]

var active_slot: int = 1
var evo_points: int = 0
var unlocked_nodes: Array[String] = []
var equipped_k_skill: String = ""
var equipped_u_skill: String = "zero"
var total_clears: int = 0
var best_time: float = 0.0
var best_death_kills: int = 0  # 防自杀刷 EP：未通关死亡仅按刷新历史最高击杀进度发放里程碑 EP！
var last_warning: String = ""
var intro_played: bool = false
var equipped_slots: Array[String] = ["native_heart", "", "", "", ""]
var stash_items: Array[String] = ["native_heart"]
var weapons: Array[String] = ["katana"]
var weapon_stash: Array[String] = ["katana"]
var native_heart_broken: bool = false
var first_equip_quoted: bool = false
var old_wrench_greeted: bool = false

func _ready() -> void:
	_ensure_save_dir()
	var saved_slot = _load_active_slot_meta()
	load_slot(saved_slot)
	if DEBUG_RESET_ON_START:
		_apply_debug_reset_keep_intro()

func _get_meta_path() -> String:
	return _get_save_dir().path_join("meta.json")

func _load_active_slot_meta() -> int:
	var mp = _get_meta_path()
	if not FileAccess.file_exists(mp):
		return 1
	var f = FileAccess.open(mp, FileAccess.READ)
	if f == null:
		return 1
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) == TYPE_DICTIONARY:
		return clampi(int(parsed.get("active_slot", 1)), 1, MAX_SAVE_SLOTS)
	return 1

func _save_active_slot_meta() -> void:
	_ensure_save_dir()
	var f = FileAccess.open(_get_meta_path(), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"active_slot": active_slot}))
		f.close()

func _reset_run_fields_to_default() -> void:
	equipped_slots = DEFAULT_EQUIPPED_SLOTS.duplicate()
	stash_items = DEFAULT_STASH_ITEMS.duplicate()
	weapons = DEFAULT_WEAPONS.duplicate()
	weapon_stash = DEFAULT_WEAPONS.duplicate()
	native_heart_broken = false
	first_equip_quoted = false
	old_wrench_greeted = false

func _apply_debug_reset_keep_intro() -> void:
	var keep_intro = intro_played
	evo_points = 0
	unlocked_nodes.clear()
	equipped_k_skill = ""
	equipped_u_skill = "zero"
	total_clears = 0
	best_time = 0.0
	intro_played = keep_intro
	_reset_run_fields_to_default()
	save_current()
	var rs = get_node_or_null("/root/RunState")
	if rs != null and rs.has_method("apply_from_save"):
		rs.apply_from_save()
	emit_signal("save_changed")

func _get_save_dir() -> String:
	if OS.has_feature("editor"):
		return ProjectSettings.globalize_path("res://saves")
	return OS.get_executable_path().get_base_dir().path_join("saves")

func _ensure_save_dir() -> void:
	var d = _get_save_dir()
	if not DirAccess.dir_exists_absolute(d):
		DirAccess.make_dir_recursive_absolute(d)

func _get_slot_path(slot_idx: int) -> String:
	return _get_save_dir().path_join("slot_%d.json" % clampi(slot_idx, 1, MAX_SAVE_SLOTS))

func _read_slot_dict(slot_idx: int, allow_backup_fallback: bool = false) -> Dictionary:
	var path = _get_slot_path(slot_idx)
	var bak_path = path + ".bak"
	for candidate in ([path, bak_path] if allow_backup_fallback else [path, bak_path]):
		if not FileAccess.file_exists(candidate):
			continue
		var f = FileAccess.open(candidate, FileAccess.READ)
		if f == null:
			continue
		var txt = f.get_as_text()
		f.close()
		var parsed = JSON.parse_string(txt)
		if typeof(parsed) == TYPE_DICTIONARY:
			if candidate == bak_path and allow_backup_fallback:
				last_warning = "存档 %d 主文件损坏，已自动从 .bak 备份恢复" % slot_idx
				emit_signal("save_warning", last_warning)
			return parsed
		elif candidate == path and allow_backup_fallback:
			last_warning = "警告：存档 %d 数据损坏，正在尝试读取备份..." % slot_idx
			emit_signal("save_warning", last_warning)
	return {}

func peek_slot_summary(slot_idx: int) -> Dictionary:
	var parsed = _read_slot_dict(slot_idx, false)
	if parsed.is_empty():
		return {"exists": false, "ep": 0, "nodes": 0, "clears": 0}
	var valid_nodes = 0
	for n in parsed.get("unlocked_nodes", []):
		if not SkillTreeDB.get_node_data(str(n)).is_empty():
			valid_nodes += 1
	return {
		"exists": true,
		"ep": max(0, int(parsed.get("evo_points", 0))),
		"nodes": valid_nodes,
		"clears": max(0, int(parsed.get("total_clears", 0)))
	}

func load_slot(slot_idx: int) -> void:
	active_slot = clampi(slot_idx, 1, MAX_SAVE_SLOTS)
	_save_active_slot_meta()
	evo_points = 0
	unlocked_nodes.clear()
	equipped_k_skill = ""
	equipped_u_skill = "zero"
	total_clears = 0
	best_time = 0.0
	best_death_kills = 0
	intro_played = false
	_reset_run_fields_to_default()

	var parsed = _read_slot_dict(active_slot, true)
	if not parsed.is_empty():
		evo_points = max(0, int(parsed.get("evo_points", 0)))
		# 去重并严格校验节点 ID 是否存在于 SkillTreeDB
		for n in parsed.get("unlocked_nodes", []):
			var nid = str(n)
			if not SkillTreeDB.get_node_data(nid).is_empty() and not unlocked_nodes.has(nid):
				unlocked_nodes.append(nid)
		equipped_k_skill = str(parsed.get("equipped_k_skill", ""))
		equipped_u_skill = str(parsed.get("equipped_u_skill", "zero"))
		total_clears = max(0, int(parsed.get("total_clears", 0)))
		best_time = max(0.0, float(parsed.get("best_time", 0.0)))
		best_death_kills = max(0, int(parsed.get("best_death_kills", 0)))
		intro_played = bool(parsed.get("intro_played", false))
		if parsed.has("equipped_slots") and typeof(parsed["equipped_slots"]) == TYPE_ARRAY:
			var raw_eq: Array = parsed["equipped_slots"]
			equipped_slots = ["", "", "", "", ""]
			# 兼容旧版 6 槽存档自动平滑迁移到 5 槽（按物品真实 slot_type 归位，绝不丢物品！）
			for raw_item in raw_eq:
				var iid = str(raw_item)
				if iid == "" or equipped_slots.has(iid):
					continue
				var item_d = EquipmentDB.get_item(iid)
				if item_d.is_empty():
					continue
				var st = str(item_d.get("slot_type", ""))
				if st == "core" and equipped_slots[0] == "":
					equipped_slots[0] = iid
				elif st == "gear" and equipped_slots[1] == "":
					equipped_slots[1] = iid
				elif st == "trinket":
					for ti in range(2, 5):
						if equipped_slots[ti] == "":
							equipped_slots[ti] = iid
							break
		if parsed.has("stash_items") and typeof(parsed["stash_items"]) == TYPE_ARRAY:
			stash_items.clear()
			for s in parsed["stash_items"]:
				var sid = str(s)
				if not EquipmentDB.get_item(sid).is_empty() and not stash_items.has(sid):
					stash_items.append(sid)
			if not stash_items.has("native_heart"):
				stash_items.push_front("native_heart")
		if parsed.has("weapons") and typeof(parsed["weapons"]) == TYPE_ARRAY:
			weapons.clear()
			for w in parsed["weapons"]:
				var wid = str(w)
				if not weapons.has(wid):
					weapons.append(wid)
			if weapons.is_empty():
				weapons = DEFAULT_WEAPONS.duplicate()
			if weapons.size() > 2:
				for extra_w in weapons.slice(2):
					if not weapon_stash.has(extra_w):
						weapon_stash.append(extra_w)
				weapons = weapons.slice(0, 2)
		if parsed.has("weapon_stash") and typeof(parsed["weapon_stash"]) == TYPE_ARRAY:
			weapon_stash.clear()
			for ws in parsed["weapon_stash"]:
				var wsid = str(ws)
				if not weapon_stash.has(wsid):
					weapon_stash.append(wsid)
		for w in weapons:
			if not weapon_stash.has(w):
				weapon_stash.append(w)
		native_heart_broken = bool(parsed.get("native_heart_broken", false))
		first_equip_quoted = bool(parsed.get("first_equip_quoted", false))
		old_wrench_greeted = bool(parsed.get("old_wrench_greeted", false))

	if equipped_k_skill != "" and not is_k_skill_unlocked(equipped_k_skill):
		equipped_k_skill = ""
	if equipped_u_skill != "zero" and not is_u_skill_unlocked(equipped_u_skill):
		equipped_u_skill = "zero"
	var rs = get_node_or_null("/root/RunState")
	if rs != null and rs.has_method("apply_from_save"):
		rs.apply_from_save()
	emit_signal("save_changed")

func save_current() -> void:
	_ensure_save_dir()
	var data = {
		"version": SAVE_VERSION,
		"slot": active_slot,
		"evo_points": evo_points,
		"unlocked_nodes": unlocked_nodes,
		"equipped_k_skill": equipped_k_skill,
		"equipped_u_skill": equipped_u_skill,
		"total_clears": total_clears,
		"best_time": best_time,
		"best_death_kills": best_death_kills,
		"intro_played": intro_played,
		"equipped_slots": equipped_slots,
		"stash_items": stash_items,
		"weapons": weapons,
		"weapon_stash": weapon_stash,
		"native_heart_broken": native_heart_broken,
		"first_equip_quoted": first_equip_quoted,
		"old_wrench_greeted": old_wrench_greeted
	}
	var target_path = _get_slot_path(active_slot)
	var tmp_path = target_path + ".tmp"
	var bak_path = target_path + ".bak"
	var f = FileAccess.open(tmp_path, FileAccess.WRITE)
	if f == null:
		last_warning = "警告：存档写入失败 (%s)" % tmp_path
		emit_signal("save_warning", last_warning)
		return
	f.store_string(JSON.stringify(data, "\t"))
	f.flush()
	f.close()

	# 原子替换：先将旧有效主档备份为 .bak，再将 .tmp 覆盖为主档
	if FileAccess.file_exists(target_path):
		DirAccess.copy_absolute(target_path, bak_path)
		DirAccess.remove_absolute(target_path)
	var err = DirAccess.rename_absolute(tmp_path, target_path)
	if err != OK:
		DirAccess.copy_absolute(tmp_path, target_path)
		DirAccess.remove_absolute(tmp_path)

func settle_run_ep(kills: int, total_enemies: int, is_cleared: bool) -> int:
	# 第4步防刷 EP 经济：
	# - 通关撤离：基础 +8 EP + 清剿率奖励最高 +5 EP（全清一趟 13 EP，约 2.5~3 趟点满 32 EP 树！）
	# - 半途阵亡：仅当刷新本档未通关最高击杀纪录时发放差额里程碑 EP（最多累计 6 EP），彻底堵死出门杀两怪按 R 刷点！
	var gained = 0
	if is_cleared:
		var ratio = clamp(float(kills) / float(max(total_enemies, 1)), 0.0, 1.0)
		gained = 8 + int(round(ratio * 5.0))
		best_death_kills = max(best_death_kills, kills)
	else:
		if kills > best_death_kills:
			var prev_tier = int(floor(float(best_death_kills) / 3.0))
			var new_tier = min(6, int(floor(float(kills) / 3.0)))
			gained = max(0, new_tier - prev_tier)
			best_death_kills = kills
	if gained > 0:
		add_evo_points(gained)
	else:
		save_current()
	return gained

func reset_slot(slot_idx: int) -> void:
	var p = _get_slot_path(slot_idx)
	for ext in ["", ".bak", ".tmp"]:
		var fp = p + ext
		if FileAccess.file_exists(fp):
			DirAccess.remove_absolute(fp)
	if slot_idx == active_slot:
		load_slot(active_slot)
	else:
		emit_signal("save_changed")

func add_evo_points(amount: int) -> void:
	if amount <= 0:
		return
	evo_points += amount
	save_current()
	emit_signal("evo_points_gained", amount, evo_points)
	emit_signal("save_changed")

func record_stage_clear(run_time: float) -> void:
	total_clears += 1
	if best_time <= 0.01 or run_time < best_time:
		best_time = run_time
	save_current()
	emit_signal("save_changed")

func has_evo_node(node_id: String) -> bool:
	return unlocked_nodes.has(node_id)

func is_k_skill_unlocked(skill_id: String) -> bool:
	var kd = SkillTreeDB.get_k_skill_data(skill_id)
	if kd.is_empty():
		return false
	return has_evo_node(kd["node_req"])

func is_u_skill_unlocked(skill_id: String) -> bool:
	if skill_id == "" or skill_id == "zero":
		return true
	var ud = SkillTreeDB.get_u_skill_data(skill_id)
	var req = str(ud.get("node_req", ""))
	return req == "" or has_evo_node(req)

func equip_u_skill(skill_id: String) -> bool:
	if not is_u_skill_unlocked(skill_id):
		return false
	equipped_u_skill = skill_id if skill_id != "" else "zero"
	save_current()
	emit_signal("save_changed")
	return true

func can_unlock_node(node_id: String) -> bool:
	if has_evo_node(node_id):
		return false
	var nd = SkillTreeDB.get_node_data(node_id)
	if nd.is_empty():
		return false
	var req: String = nd.get("req", "")
	if req != "" and not has_evo_node(req):
		return false
	return evo_points >= int(nd["cost"])

func unlock_node(node_id: String) -> bool:
	if not can_unlock_node(node_id):
		return false
	var nd = SkillTreeDB.get_node_data(node_id)
	evo_points -= int(nd["cost"])
	unlocked_nodes.append(node_id)
	# 若解锁了首个 K 键主动技且当前未装配，贴心自动装上 K 键！
	var uk: String = nd.get("unlocks_k", "")
	if uk != "" and equipped_k_skill == "":
		equipped_k_skill = uk
	var uu: String = nd.get("unlocks_u", "")
	if uu != "":
		equipped_u_skill = uu
	save_current()
	emit_signal("save_changed")
	return true

func equip_k_skill(skill_id: String) -> bool:
	if skill_id != "" and not is_k_skill_unlocked(skill_id):
		return false
	equipped_k_skill = skill_id
	save_current()
	emit_signal("save_changed")
	return true

func refund_all_nodes() -> void:
	# 黑猴式零惩罚免费洗点：全额返还已消耗进化点，随时切换流派！
	if unlocked_nodes.is_empty():
		return
	var refund = 0
	for nid in unlocked_nodes:
		var nd = SkillTreeDB.get_node_data(nid)
		refund += int(nd.get("cost", 0))
	unlocked_nodes.clear()
	equipped_k_skill = ""
	equipped_u_skill = "zero"
	evo_points += refund
	save_current()
	emit_signal("save_changed")
