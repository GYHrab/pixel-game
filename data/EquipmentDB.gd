extends RefCounted
class_name EquipmentDB

# 《脊城》六槽皮下插件纯数据表（首批 6 件：3 赛博 + 3 血肉，绝不减基础移速！）
const ITEMS: Dictionary = {
	"cyber_eye": {
		"id": "cyber_eye",
		"name": "超频反应眼",
		"faction": "cyber",
		"slot_tag": "神经",
		"desc": "Shift+S极限慢放延至0.85s，慢放期间出刀必暴击(+2伤)"
	},
	"cyber_chest": {
		"id": "cyber_chest",
		"name": "电容回充胸甲",
		"faction": "cyber",
		"slot_tag": "核心",
		"desc": "任意L弹反送1层临时护盾(上限2层)，且技能CD额外-1.5s"
	},
	"cyber_blade": {
		"id": "cyber_blade",
		"name": "高频震荡刃套",
		"faction": "cyber",
		"slot_tag": "攻势",
		"desc": "平A范围+25%，第3段平A与蓄力重击额外+1高频伤害"
	},
	"flesh_gland": {
		"id": "flesh_gland",
		"name": "噬血腺体",
		"faction": "flesh",
		"slot_tag": "核心",
		"desc": "蓄力/重击/技能击杀回1血（半血以下触发回2血）"
	},
	"flesh_spring": {
		"id": "flesh_spring",
		"name": "弹簧肌纤维",
		"faction": "flesh",
		"slot_tag": "机动",
		"desc": "二段跳与蹬墙跳爆发血肉震地波(85px 1伤+震晕小怪1.2s)"
	},
	"flesh_tendon": {
		"id": "flesh_tendon",
		"name": "骨刺腱索",
		"faction": "flesh",
		"slot_tag": "攻势",
		"desc": "平A命中叠骨刺(上限4层)，下次蓄力重击消耗全部层数每层+1伤"
	}
}

static func get_item(id: String) -> Dictionary:
	return ITEMS.get(id, {})

static func get_all_ids() -> Array:
	return ITEMS.keys()

static func roll_choices(exclude_ids: Array, count: int = 3) -> Array:
	var pool: Array = []
	for id in ITEMS.keys():
		if not exclude_ids.has(id):
			pool.append(id)
	if pool.size() < count:
		# 池子不够时允许从全池补齐
		for id in ITEMS.keys():
			if not pool.has(id):
				pool.append(id)
	pool.shuffle()
	return pool.slice(0, min(count, pool.size()))
