extends Node

# 全局单局与场景流转状态（连接：选人终端 -> 安全屋「老扳手」 -> 赤巢封锁区 -> 安全屋）
# 单局规则（第2步定案）：
# - 死亡：掉落本局新拾取、尚未带回安全屋的插件与副武器；保留 EP、进化树、安全屋已存库存。
# - 通关回安全屋：本局新拾取的插件与副武器正式入库永久保留。
# - total_clears 仅存于 SaveManager，本类不重复保存。

var selected_character: String = "000"  # "000" | "liquidator" | "boxer"
var intro_played: bool = false
var old_wrench_greeted: bool = false
var first_equip_quoted: bool = false

# 五槽脊柱：0=核心(默认原生心脏), 1=装备, 2..4=饰品1..3（武器独立走 Q 键双武器栏）
var equipped_slots: Array[String] = ["native_heart", "", "", "", ""]
var native_heart_broken: bool = false  # 是否在本周目卸下/替换过原生心脏

# 安全屋已入库插件（A案不再预置赛博/血肉强力插件，只留原生心脏可供换回）
var stash_items: Array[String] = ["native_heart"]

# 当前 Q 键随身携带武器（最多 2 把，开局 000 号只有输液架断刃）
var weapons: Array[String] = ["katana"]
# 武器背包（第 3 把及更多拾取的武器自动收入背包，随时按 B 打开背包替换进 Q 键 2 槽！）
var weapon_stash: Array[String] = ["katana"]

# 本局临时拾取（死亡掉落，通关带回安全屋后并入正式库存）
var run_picked_items: Array[String] = []
var run_picked_weapons: Array[String] = []

# 上一局战绩摘要（回到安全屋后老扳手点评用）
var last_run_cleared: bool = false
var last_run_kills: int = 0
var last_run_total: int = 0
var last_run_time: float = 0.0

func _ready() -> void:
	apply_from_save()

func apply_from_save() -> void:
	intro_played = SaveManager.intro_played
	equipped_slots = SaveManager.equipped_slots.duplicate()
	stash_items = SaveManager.stash_items.duplicate()
	weapons = SaveManager.weapons.duplicate()
	if weapons.is_empty():
		weapons = ["katana"]
	if weapons.size() > 2:
		weapons = weapons.slice(0, 2)
	weapon_stash = SaveManager.weapon_stash.duplicate()
	for w in weapons:
		if not weapon_stash.has(w):
			weapon_stash.append(w)
	if weapon_stash.is_empty():
		weapon_stash = ["katana"]
	native_heart_broken = SaveManager.native_heart_broken
	first_equip_quoted = SaveManager.first_equip_quoted
	old_wrench_greeted = SaveManager.old_wrench_greeted
	reset_for_run()

func save_to_slot() -> void:
	SaveManager.equipped_slots = equipped_slots.duplicate()
	SaveManager.stash_items = stash_items.duplicate()
	SaveManager.weapons = weapons.duplicate()
	SaveManager.weapon_stash = weapon_stash.duplicate()
	SaveManager.native_heart_broken = native_heart_broken
	SaveManager.first_equip_quoted = first_equip_quoted
	SaveManager.old_wrench_greeted = old_wrench_greeted
	SaveManager.save_current()

func reset_for_new_character(char_id: String) -> void:
	# 同一角色重选不清空已有装备/库存/武器；仅切换不同角色时初始化
	if selected_character == char_id and not stash_items.is_empty():
		apply_from_save()
		return
	selected_character = char_id
	intro_played = SaveManager.intro_played
	old_wrench_greeted = false
	first_equip_quoted = false
	equipped_slots = ["native_heart", "", "", "", ""]
	native_heart_broken = false
	stash_items = ["native_heart"]
	weapons = ["katana"]
	weapon_stash = ["katana"]
	reset_for_run()
	save_to_slot()

func reset_for_run() -> void:
	run_picked_items.clear()
	run_picked_weapons.clear()
	last_run_cleared = false
	last_run_kills = 0
	last_run_total = 0
	last_run_time = 0.0

func on_run_death() -> void:
	# 死亡掉落本局未带回安全屋的新拾取插件与副武器
	for pid in run_picked_items:
		stash_items.erase(pid)
		for i in range(equipped_slots.size()):
			if equipped_slots[i] == pid:
				equipped_slots[i] = ""
	# 破戒后核心槽空着就空着，死亡结算不得自动把 native_heart 塞回 0 号槽
	for wid in run_picked_weapons:
		if wid != "katana":
			weapons.erase(wid)
			weapon_stash.erase(wid)
	if weapons.is_empty():
		weapons = ["katana"]
	run_picked_items.clear()
	run_picked_weapons.clear()
	last_run_cleared = false
	save_to_slot()

func on_run_clear() -> void:
	# 通关安全撤离：本局拾取正式入库保留
	run_picked_items.clear()
	run_picked_weapons.clear()
	last_run_cleared = true
	save_to_slot()

func record_run_weapon(weapon_id: String) -> void:
	if weapon_id == "katana" or weapon_id == "":
		return
	if not weapon_stash.has(weapon_id):
		weapon_stash.append(weapon_id)
	if not run_picked_weapons.has(weapon_id):
		run_picked_weapons.append(weapon_id)

func add_weapon_to_bag(weapon_id: String) -> bool:
	if weapon_id == "" or WeaponDB.get_weapon(weapon_id).is_empty():
		return false
	if not weapon_stash.has(weapon_id):
		weapon_stash.append(weapon_id)
		return true
	return false

func add_to_stash(item_id: String, from_run: bool = false) -> bool:
	if EquipmentDB.get_item(item_id).is_empty():
		return false
	if stash_items.has(item_id) or equipped_slots.has(item_id):
		return false
	stash_items.append(item_id)
	if from_run and not run_picked_items.has(item_id):
		run_picked_items.append(item_id)
	return true

func get_available_unequipped_items() -> Array[String]:
	var out: Array[String] = []
	for id in stash_items:
		if not equipped_slots.has(id):
			out.append(id)
	return out

func sync_from_player(player: Node) -> void:
	if player == null:
		return
	if "loadout" in player and player.loadout:
		equipped_slots = player.loadout.export_slots()
		if player.loadout._equipped_ever:
			first_equip_quoted = true
	if "combat" in player and player.combat:
		weapons = player.combat.weapons.slice(0, 2)
		for w in weapons:
			if not weapon_stash.has(w):
				weapon_stash.append(w)
	save_to_slot()

func apply_to_player(player: Node) -> void:
	if player == null:
		return
	if "loadout" in player and player.loadout:
		player.loadout._equipped_ever = first_equip_quoted
		player.loadout.load_slots(equipped_slots, true)
	if "combat" in player and player.combat:
		player.combat.weapons = weapons.slice(0, 2)
		if player.combat.weapons.is_empty():
			player.combat.weapons = ["katana"]
		player.combat.active_idx = clampi(player.combat.active_idx, 0, player.combat.weapons.size() - 1)
		player.combat._apply_weapon_stats(player.combat.get_active_weapon_id())

func get_character_meta(char_id: String = "") -> Dictionary:
	var cid = selected_character if char_id == "" else char_id
	match cid:
		"liquidator":
			return {
				"name": "清算员",
				"sub": "曜石审计部",
				"archive": "编号：OB-47 // 权限已注销",
				"slot_tag": "槽位：1/5 [原生心脏]",
				"keepsake": "[熔断的曜石工牌]",
				"quote": "风格：中距突刺 / 宽窗弹反",
				"intro_log": "[曜石资产回收协议：已完成]",
				"intro_color": Color(0.92, 0.96, 1.0),
				"old_wrench": "“哟，曜石清算部的王牌？看你这身空荡荡的接口，临死前连体内的公司货都被远程拔干净了吧。怎么，现在肯用咱们底层的破铜烂铁了？”",
				"first_equip": "清算员：「……真恶心，但够用。」",
				"playable": false
			}
		"boxer":
			return {
				"name": "黑拳手",
				"sub": "赤巢底层",
				"archive": "编号：RN-46 // 信号丢失",
				"slot_tag": "槽位：1/5 [原生心脏]",
				"keepsake": "[染血的 46 连胜拳票]",
				"quote": "风格：重击霸体 / 高削韧爆发",
				"intro_log": "[赤巢拳场：生物灭活毒气已释放]",
				"intro_color": Color(1.0, 0.85, 0.25),
				"old_wrench": "“哟，46 连胜的狠角色？听说今晚拳场放了公司的‘排异毒气’，你居然能把全身烂掉的血肉件硬扯干净爬出来……行，这回打算装点什么杀上去？”",
				"first_equip": "黑拳手：「拿老爷的铁，砸老爷的头。」",
				"playable": false
			}
		_:
			return {
				"name": "000号",
				"sub": "未知个体",
				"archive": "编号：B-000 // 拒绝接入网络",
				"slot_tag": "槽位：1/5 [原生心脏]",
				"keepsake": "[发黄的 B-000 腕带]",
				"quote": "风格：高攻速 / 本能拔刀流",
				"intro_log": "[警告：B-000 镇静剂输液中断]",
				"intro_color": Color(1.0, 0.22, 0.30),
				"old_wrench": "“等等……B-000 隔离病区？小子，那栋疯人院不是一百年前建城时就灌水泥封死了吗？”",
				"first_equip": "000号：「这具身体……好像用过这个。」",
				"playable": true
			}
