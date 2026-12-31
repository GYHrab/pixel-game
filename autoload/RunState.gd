extends Node

# 全局单局与场景流转状态（选人终端 -> 开场分镜 -> 安全屋「老扳手」 -> 赤巢封锁区）
# 核心规则：
# 1) 初始武器为「输液架断刃」(katana)，最多手持 3 把（equipped_weapons），第 4 把起进背包（weapon_bag）。
# 2) 死亡不掉落武器：equipped_weapons 与 weapon_bag 永久保存于游戏目录 saves/slot_N.json。
# 3) 死亡仅掉落本局饰品与装备（native_heart_broken 永久破戒铁律保持不变）。
# 4) 永久进化点 EP 与已点亮进化树节点由 SaveManager 持久保存。

const STARTER_WEAPON: String = "katana"
const MAX_EQUIPPED_WEAPONS: int = 3

var selected_character: String = "000"  # "000" | "liquidator" | "boxer"
var intro_played: bool = false
var old_wrench_greeted: bool = false
var first_equip_quoted: bool = false

# 五槽脊柱：0=核心(默认原生心脏), 1=装备, 2..4=饰品1..3
var equipped_slots: Array[String] = ["native_heart", "", "", "", ""]
var native_heart_broken: bool = false
var stash_items: Array[String] = ["native_heart"]

# 3 槽手持武器 + 背包备用武器库（死亡不掉落，持久化到 SaveManager）
var equipped_weapons: Array[String] = [STARTER_WEAPON]
var weapon_bag: Array[String] = []

var run_picked_items: Array[String] = []
var run_picked_weapons: Array[String] = []

var last_run_cleared: bool = false
var last_run_died: bool = false
var last_run_kills: int = 0
var last_run_total: int = 0
var last_run_time: float = 0.0

func _ready() -> void:
	full_reset_new_game()

func full_reset_new_game() -> void:
	intro_played = SaveManager.intro_played
	old_wrench_greeted = false
	native_heart_broken = false
	reset_loadout_only()
	_load_weapons_from_save()
	reset_for_run()

func reset_loadout_only() -> void:
	first_equip_quoted = false
	equipped_slots = ["native_heart", "", "", "", ""]
	stash_items = ["native_heart"]
	run_picked_items.clear()

func reset_loadout_and_weapons_only() -> void:
	reset_loadout_only()
	_load_weapons_from_save()
	run_picked_weapons.clear()

func _load_weapons_from_save() -> void:
	equipped_weapons.clear()
	for w in SaveManager.equipped_weapons:
		var wid = str(w)
		if WeaponDB.WEAPONS.has(wid) and not equipped_weapons.has(wid) and equipped_weapons.size() < MAX_EQUIPPED_WEAPONS:
			equipped_weapons.append(wid)
	if equipped_weapons.is_empty():
		equipped_weapons = [STARTER_WEAPON]
	weapon_bag.clear()
	for bw in SaveManager.weapon_bag:
		var bwid = str(bw)
		if WeaponDB.WEAPONS.has(bwid) and not equipped_weapons.has(bwid) and not weapon_bag.has(bwid):
			weapon_bag.append(bwid)

func apply_from_save() -> void:
	intro_played = SaveManager.intro_played
	reset_loadout_only()
	_load_weapons_from_save()

func reset_for_new_character(char_id: String) -> void:
	selected_character = char_id
	intro_played = SaveManager.intro_played
	old_wrench_greeted = false
	native_heart_broken = false
	reset_loadout_only()
	_load_weapons_from_save()
	reset_for_run()

func reset_for_run() -> void:
	run_picked_items.clear()
	run_picked_weapons.clear()
	last_run_cleared = false
	last_run_died = false
	last_run_kills = 0
	last_run_total = 0
	last_run_time = 0.0

func on_run_death() -> void:
	# 死亡仅掉落本局装备与饰品（保留 native_heart_broken 永久破戒状态）；
	# 已获得的 3 槽手持武器与武器背包永久保留不掉落！
	reset_loadout_only()
	run_picked_weapons.clear()
	last_run_cleared = false
	last_run_died = true

func on_run_clear() -> void:
	run_picked_items.clear()
	run_picked_weapons.clear()
	last_run_cleared = true
	last_run_died = false

func has_weapon(weapon_id: String) -> bool:
	return equipped_weapons.has(weapon_id) or weapon_bag.has(weapon_id)

func record_run_weapon(weapon_id: String, into_bag: bool = false) -> void:
	if weapon_id == "" or not WeaponDB.WEAPONS.has(weapon_id):
		return
	if into_bag:
		if not equipped_weapons.has(weapon_id) and not weapon_bag.has(weapon_id):
			weapon_bag.append(weapon_id)
	else:
		if not equipped_weapons.has(weapon_id) and equipped_weapons.size() < MAX_EQUIPPED_WEAPONS:
			equipped_weapons.append(weapon_id)
			weapon_bag.erase(weapon_id)
		elif not equipped_weapons.has(weapon_id) and not weapon_bag.has(weapon_id):
			weapon_bag.append(weapon_id)
	if not run_picked_weapons.has(weapon_id):
		run_picked_weapons.append(weapon_id)
	SaveManager.save_weapons_state(equipped_weapons, weapon_bag)

func add_weapon_to_bag(weapon_id: String) -> bool:
	if weapon_id == "" or not WeaponDB.WEAPONS.has(weapon_id):
		return false
	if not equipped_weapons.has(weapon_id) and not weapon_bag.has(weapon_id):
		weapon_bag.append(weapon_id)
		SaveManager.save_weapons_state(equipped_weapons, weapon_bag)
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
	if player == null or SaveManager.freeze_disk_writes:
		return
	if "loadout" in player and player.loadout:
		equipped_slots = player.loadout.export_slots()
		if player.loadout._equipped_ever:
			first_equip_quoted = true
	if "combat" in player and player.combat:
		var old_eq = equipped_weapons.duplicate()
		equipped_weapons = player.combat.weapons.slice(0, MAX_EQUIPPED_WEAPONS)
		if equipped_weapons.is_empty():
			equipped_weapons = [STARTER_WEAPON]
		# 被换下来的旧武器自动退回武器背包，已装上手持槽的武器从背包移出
		for ow in old_eq:
			if not equipped_weapons.has(ow) and not weapon_bag.has(ow) and WeaponDB.WEAPONS.has(ow):
				weapon_bag.append(ow)
		for w in equipped_weapons:
			weapon_bag.erase(w)
		SaveManager.save_weapons_state(equipped_weapons, weapon_bag)

func apply_to_player(player: Node) -> void:
	if player == null:
		return
	if "loadout" in player and player.loadout:
		player.loadout._equipped_ever = first_equip_quoted
		player.loadout.load_slots(equipped_slots, true)
	if "combat" in player and player.combat:
		player.combat.weapons = equipped_weapons.slice(0, MAX_EQUIPPED_WEAPONS)
		if player.combat.weapons.is_empty():
			player.combat.weapons = [STARTER_WEAPON]
		player.combat.active_idx = clampi(player.combat.active_idx, 0, player.combat.weapons.size() - 1)
		if player.combat.weapons.size() >= 2:
			if player.combat.last_weapon_index < 0 or player.combat.last_weapon_index >= player.combat.weapons.size() or player.combat.last_weapon_index == player.combat.active_idx:
				player.combat.last_weapon_index = (player.combat.active_idx + 1) % player.combat.weapons.size()
		else:
			player.combat.last_weapon_index = -1
		player.combat._apply_weapon_stats(player.combat.get_active_weapon_id())
	if player.has_method("_sync_weapon_skills"):
		player._sync_weapon_skills()

func get_character_meta(char_id: String = "") -> Dictionary:
	var cid = selected_character if char_id == "" else char_id
	match cid:
		"liquidator":
			return {
				"name": "女清算员",
				"sub": "曜石内部审计部",
				"archive": "档案：曜石审计部 · 权限已注销",
				"slot_tag": "槽位：离职资产已强制回收 · 初始：审计甩棍",
				"keepsake": "[熔断的曜石工牌]",
				"quote": "中距突刺 / 宽窗精准弹反 / 精准处决",
				"intro_log": "[曜石资产回收协议：已完成]",
				"intro_color": Color(0.92, 0.96, 1.0),
				"old_wrench": "“哟，曜石清算部的王牌？看你这身空荡荡的接口，临死前连体内的公司货都被远程拔干净了吧。怎么，现在肯用咱们底层的破铜烂铁了？”",
				"first_equip": "女清算员：「……真恶心，但够用。」",
				"playable": false
			}
		"boxer":
			return {
				"name": "赤巢黑拳手",
				"sub": "下城 46 连胜拳王",
				"archive": "档案：赤巢地下拳场 · 46 连胜",
				"slot_tag": "槽位：排异坏死，已手动撕除 · 初始：缠手铁拳",
				"keepsake": "[染血的 46 连胜拳票]",
				"quote": "高削韧 / 重击霸体 / 拆家爆发流",
				"intro_log": "[赤巢拳场：生物灭活毒气已释放]",
				"intro_color": Color(1.0, 0.85, 0.25),
				"old_wrench": "“哟，46 连胜的狠角色？听说今晚拳场放了公司的‘排异毒气’，你居然能把全身烂掉的血肉件硬扯干净爬出来……行，槽位都空了，这回打算装点什么杀上去？”",
				"first_equip": "黑拳手：「拿老爷的铁，砸老爷的头。」",
				"playable": false
			}
		_:
			return {
				"name": "000号",
				"sub": "逃亡病患",
				"archive": "档案：B-000 废弃隔离病房 · 拒绝接入网络",
				"slot_tag": "槽位：原生未激活 · 初始：输液架断刃",
				"keepsake": "[发黄的 B-000 腕带]",
				"quote": "高攻速 / 短前摇 / 本能拔刀流",
				"intro_log": "[警告：B-000 镇静剂输液中断]",
				"intro_color": Color(1.0, 0.22, 0.30),
				"old_wrench": "“等等……B-000 隔离病区？小子，那栋疯人院不是一百年前建城时就灌水泥封死了吗？”",
				"first_equip": "000号：「这具身体……好像用过这个。」",
				"playable": true
			}
