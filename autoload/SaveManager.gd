extends Node

# 《脊城》（SPINE CITY）永久进化存档管理器（严格保存在游戏目录 saves/ 下，绝不写 C 盘！）
# 核心规则：
# 1) 每次在编辑器按 F5 启动（或新开游戏）均为全新开局（0 EP、0 进化节点、仅 1 把初始断刃、仅原生心脏）。
# 2) 单次游玩周期内：死亡会清空所有拾取的装备与额外武器，但本局获得的【进化点 EP】与【已点亮进化树节点】永久保留！
# 3) 练功沙盒（F2）开启 freeze_disk_writes 隔离锁，绝不污染主流程数据。

signal save_changed()
signal evo_points_gained(amount: int, total: int)
signal save_warning(msg: String)

const SAVE_VERSION: int = 3
const MAX_SAVE_SLOTS: int = 3
# 编辑器按 F5 启动时强制作为全新游戏开局，彻底杜绝旧测试存档污染！
const FRESH_NEW_GAME_ON_EDITOR_BOOT: bool = true
const DEBUG_ALLOW_EP_CHEAT: bool = false

var active_slot: int = 1
var evo_points: int = 0
var unlocked_nodes: Array[String] = []
var equipped_k_skill: String = ""
var equipped_u_skill: String = "zero"
var total_clears: int = 0
var best_time: float = 0.0
var last_warning: String = ""
var intro_played: bool = false
var equipped_weapons: Array[String] = ["katana"]
var weapon_bag: Array[String] = []
var freeze_disk_writes: bool = false  # 沙盒隔离锁：为 true 时绝不写盘

func _ready() -> void:
	_ensure_save_dir()
	if OS.has_feature("editor") and FRESH_NEW_GAME_ON_EDITOR_BOOT:
		# 每次按 F5 打开都是干干净净的新游戏，并清理旧脏档！
		wipe_all_disk_saves()
		reset_to_brand_new_game(false)
	else:
		var saved_slot = _load_active_slot_meta()
		load_slot(saved_slot)

func reset_to_brand_new_game(write_disk: bool = true) -> void:
	evo_points = 0
	unlocked_nodes.clear()
	equipped_k_skill = ""
	equipped_u_skill = "zero"
	total_clears = 0
	best_time = 0.0
	intro_played = false
	equipped_weapons = ["katana"]
	weapon_bag.clear()
	if write_disk and not freeze_disk_writes:
		save_current()
	var rs = get_node_or_null("/root/RunState")
	if rs != null and rs.has_method("full_reset_new_game"):
		rs.full_reset_new_game()
	emit_signal("save_changed")

func wipe_all_disk_saves() -> void:
	var d = _get_save_dir()
	if not DirAccess.dir_exists_absolute(d):
		return
	for s in range(1, MAX_SAVE_SLOTS + 1):
		var p = _get_slot_path(s)
		for ext in ["", ".bak", ".tmp"]:
			if FileAccess.file_exists(p + ext):
				DirAccess.remove_absolute(p + ext)
	var mp = _get_meta_path()
	if FileAccess.file_exists(mp):
		DirAccess.remove_absolute(mp)

func _get_save_dir() -> String:
	if OS.has_feature("editor"):
		return ProjectSettings.globalize_path("res://saves")
	return OS.get_executable_path().get_base_dir().path_join("saves")

func _ensure_save_dir() -> void:
	var d = _get_save_dir()
	if not DirAccess.dir_exists_absolute(d):
		DirAccess.make_dir_recursive_absolute(d)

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
	if freeze_disk_writes:
		return
	_ensure_save_dir()
	var f = FileAccess.open(_get_meta_path(), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"active_slot": active_slot}))
		f.close()

func _get_slot_path(slot_idx: int) -> String:
	return _get_save_dir().path_join("slot_%d.json" % clampi(slot_idx, 1, MAX_SAVE_SLOTS))

func _read_slot_dict(slot_idx: int, allow_backup_fallback: bool = false) -> Dictionary:
	var path = _get_slot_path(slot_idx)
	var bak_path = path + ".bak"
	for candidate in [path, bak_path]:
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
				last_warning = "存档 %d 主文件损坏，已自动从备份恢复" % slot_idx
				emit_signal("save_warning", last_warning)
			return parsed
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
	intro_played = false
	equipped_weapons = ["katana"]
	weapon_bag.clear()

	var parsed = _read_slot_dict(active_slot, true)
	if not parsed.is_empty():
		evo_points = max(0, int(parsed.get("evo_points", 0)))
		for n in parsed.get("unlocked_nodes", []):
			var nid = str(n)
			if not SkillTreeDB.get_node_data(nid).is_empty() and not unlocked_nodes.has(nid):
				unlocked_nodes.append(nid)
		equipped_k_skill = str(parsed.get("equipped_k_skill", ""))
		equipped_u_skill = str(parsed.get("equipped_u_skill", "zero"))
		total_clears = max(0, int(parsed.get("total_clears", 0)))
		best_time = max(0.0, float(parsed.get("best_time", 0.0)))
		intro_played = bool(parsed.get("intro_played", false))
		var loaded_eq: Array[String] = []
		for w in parsed.get("equipped_weapons", []):
			var wid = str(w)
			if WeaponDB.WEAPONS.has(wid) and not loaded_eq.has(wid) and loaded_eq.size() < 3:
				loaded_eq.append(wid)
		if not loaded_eq.is_empty():
			equipped_weapons = loaded_eq
		for bw in parsed.get("weapon_bag", []):
			var bwid = str(bw)
			if WeaponDB.WEAPONS.has(bwid) and not equipped_weapons.has(bwid) and not weapon_bag.has(bwid):
				weapon_bag.append(bwid)

	if equipped_k_skill != "" and not is_k_skill_unlocked(equipped_k_skill):
		equipped_k_skill = ""
	if equipped_u_skill != "zero" and not is_u_skill_unlocked(equipped_u_skill):
		equipped_u_skill = "zero"

	var rs = get_node_or_null("/root/RunState")
	if rs != null and rs.has_method("apply_from_save"):
		rs.apply_from_save()
	emit_signal("save_changed")

func save_weapons_state(eq: Array[String], bag: Array[String]) -> void:
	if freeze_disk_writes:
		return
	equipped_weapons.clear()
	for w in eq:
		if WeaponDB.WEAPONS.has(w) and not equipped_weapons.has(w) and equipped_weapons.size() < 3:
			equipped_weapons.append(w)
	if equipped_weapons.is_empty():
		equipped_weapons = ["katana"]
	weapon_bag.clear()
	for bw in bag:
		if WeaponDB.WEAPONS.has(bw) and not equipped_weapons.has(bw) and not weapon_bag.has(bw):
			weapon_bag.append(bw)
	save_current()

func save_current() -> void:
	if freeze_disk_writes:
		return
	# 存档保存【永久进化进度 + 已获得武器】（死亡不掉武器，仅掉落本局装备与饰品）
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
		"intro_played": intro_played,
		"equipped_weapons": equipped_weapons,
		"weapon_bag": weapon_bag,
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

	if FileAccess.file_exists(target_path):
		DirAccess.copy_absolute(target_path, bak_path)
		DirAccess.remove_absolute(target_path)
	var err = DirAccess.rename_absolute(tmp_path, target_path)
	if err != OK:
		DirAccess.copy_absolute(tmp_path, target_path)
		DirAccess.remove_absolute(tmp_path)

func settle_run_ep(kills: int, total_enemies: int, is_cleared: bool) -> int:
	# EP 结算规则：
	# - 通关撤离：基础 +8 EP + 清剿率奖励最高 +5 EP（全清 +13 EP）
	# - 阵亡结算：击杀 < 3 怪防出门送死刷点给 0 EP；击杀 >= 3 怪按真实战果发放 1~6 EP，死亡保留点数！
	var gained = 0
	if is_cleared:
		var ratio = clamp(float(kills) / float(max(total_enemies, 1)), 0.0, 1.0)
		gained = 8 + int(round(ratio * 5.0))
	else:
		if kills >= 3:
			gained = clampi(int(floor(float(kills) / 3.5)), 1, 6)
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
		reset_to_brand_new_game(false)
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
