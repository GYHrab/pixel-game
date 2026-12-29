extends Node

# 全局单局与场景流转状态（连接：选人终端 -> 安全屋「老扳手」 -> 赤巢封锁区 -> 安全屋）
# 后续 3.5 SaveManager 持久化存档将直接挂接此状态层。

var selected_character: String = "000"  # "000" | "liquidator" | "boxer"
var intro_played: bool = false
var old_wrench_greeted: bool = false
var first_equip_quoted: bool = false

# 玩家当前已插装进脊柱 6 槽的插件（开局严格 0/6 空槽！）
var equipped_slots: Array[String] = ["", "", "", "", "", ""]

# 玩家随身收集 / 安全屋库存的可用插件（开局老扳手台子上放 2 件残次底货方便随时体验改装台，其余局内实体回收）
var stash_items: Array[String] = ["cyber_eye", "flesh_gland"]

# 当前已获取的武器（开局 000 号只有输液架断刃）
var weapons: Array[String] = ["katana"]

# 上一局战绩摘要（回到安全屋后老扳手点评用）
var last_run_cleared: bool = false
var last_run_kills: int = 0
var last_run_total: int = 0
var last_run_time: float = 0.0
var total_clears: int = 0

func reset_for_new_character(char_id: String) -> void:
	selected_character = char_id
	intro_played = false
	old_wrench_greeted = false
	first_equip_quoted = false
	equipped_slots = ["", "", "", "", "", ""]
	stash_items = ["cyber_eye", "flesh_gland"]
	weapons = ["katana"]
	last_run_cleared = false
	last_run_kills = 0
	last_run_total = 0
	last_run_time = 0.0

func add_to_stash(item_id: String) -> bool:
	if EquipmentDB.get_item(item_id).is_empty():
		return false
	if stash_items.has(item_id) or equipped_slots.has(item_id):
		return false
	stash_items.append(item_id)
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
		weapons = player.combat.weapons.duplicate()

func apply_to_player(player: Node) -> void:
	if player == null:
		return
	if "loadout" in player and player.loadout:
		player.loadout._equipped_ever = first_equip_quoted
		player.loadout.load_slots(equipped_slots, true)
	if "combat" in player and player.combat:
		for w_id in weapons:
			if not player.combat.weapons.has(w_id):
				player.combat.add_weapon(w_id)

func get_character_meta(char_id: String = "") -> Dictionary:
	var cid = selected_character if char_id == "" else char_id
	match cid:
		"liquidator":
			return {
				"name": "清算员",
				"sub": "曜石审计部",
				"archive": "编号：OB-47 // 权限已注销",
				"slot_tag": "槽位：0/6 [空槽]",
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
				"slot_tag": "槽位：0/6 [空槽]",
				"quote": "风格：重击霸体 / 高削韧爆发",
				"intro_log": "[赤巢拳场：生物灭活毒气已释放]",
				"intro_color": Color(1.0, 0.85, 0.25),
				"old_wrench": "“哟，46 连胜的狠角色？听说今晚拳场放了公司的‘排异毒气’，你居然能把全身烂掉的血肉件硬扯干净爬出来……行，槽位都空了，这回打算装点什么杀上去？”",
				"first_equip": "黑拳手：「拿老爷的铁，砸老爷的头。」",
				"playable": false
			}
		_:
			return {
				"name": "000号",
				"sub": "未知个体",
				"archive": "编号：B-000 // 拒绝接入网络",
				"slot_tag": "槽位：0/6 [原生未激活]",
				"quote": "风格：高攻速 / 本能拔刀流",
				"intro_log": "[警告：B-000 镇静剂输液中断]",
				"intro_color": Color(1.0, 0.22, 0.30),
				"old_wrench": "“等等……B-000 隔离病区？小子，那栋疯人院不是一百年前建城时就灌水泥封死了吗？”",
				"first_equip": "000号：「这具身体……好像用过这个。」",
				"playable": true
			}
