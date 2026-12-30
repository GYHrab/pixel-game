extends RefCounted
class_name EquipmentDB

# 《脊城》五槽皮下插件纯数据表（武器独立走 Q 键双武器栏！）
# 槽位结构：槽0=核心(含原生心脏) | 槽1=装备 | 槽2..4=饰品1..3
# 共鸣规则：
# - 核心+装备同系（非原生）-> 主槽共鸣（赛博：CD速度+15% / 血肉：HP上限+2）
# - 3个同系饰品 -> 饰品共鸣（赛博：慢放与反击+1伤+击杀刷新冲刺 / 血肉：蓄力范围+25%且重击+1伤）
# - 非原生核心与异系装备/饰品冲突 -> 排异（每件异系插件CD+5%，原生心脏零排异）

const SLOT_TYPES: Array[String] = ["core", "gear", "trinket", "trinket", "trinket"]
const SLOT_LABELS: Array[String] = ["核心", "装备", "饰品1", "饰品2", "饰品3"]

const ITEMS: Dictionary = {
	"native_heart": {
		"id": "native_heart",
		"name": "原生心脏",
		"faction": "native",
		"slot_type": "core",
		"slot_tag": "核心",
		"desc": "还在跳动的原装心脏。中立零排异，未检出改造接口。"
	},
	"cyber_chest": {
		"id": "cyber_chest",
		"name": "电容回充胸甲",
		"faction": "cyber",
		"slot_type": "core",
		"slot_tag": "核心",
		"desc": "任意L弹反送1层临时护盾(上限2层)，且技能CD额外-1.5s"
	},
	"flesh_gland": {
		"id": "flesh_gland",
		"name": "噬血腺体",
		"faction": "flesh",
		"slot_type": "core",
		"slot_tag": "核心",
		"desc": "蓄力/重击/技能击杀回1血（半血以下触发回2血）"
	},
	"cyber_eye": {
		"id": "cyber_eye",
		"name": "超频反应眼",
		"faction": "cyber",
		"slot_type": "gear",
		"slot_tag": "装备",
		"desc": "Shift+S极限慢放延至0.85s，慢放期间出刀必暴击(+2伤)"
	},
	"flesh_spring": {
		"id": "flesh_spring",
		"name": "弹簧肌纤维",
		"faction": "flesh",
		"slot_type": "gear",
		"slot_tag": "装备",
		"desc": "二段跳与蹬墙跳爆发血肉震地波(85px 1伤+震晕1.2s，2.4s CD)"
	},
	"cyber_blade": {
		"id": "cyber_blade",
		"name": "高频震荡刃套",
		"faction": "cyber",
		"slot_type": "trinket",
		"slot_tag": "饰品",
		"desc": "平A范围+25%，第3段平A与蓄力重击额外+1高频伤害"
	},
	"cyber_coil": {
		"id": "cyber_coil",
		"name": "过载电容环",
		"faction": "cyber",
		"slot_type": "trinket",
		"slot_tag": "饰品",
		"desc": "冲刺冷却-0.15s，U键终极大招充能效率+25%"
	},
	"cyber_lens": {
		"id": "cyber_lens",
		"name": "神经弱点镜",
		"faction": "cyber",
		"slot_type": "trinket",
		"slot_tag": "饰品",
		"desc": "精准弹反反击窗口延至2.4s，I/K技能命中额外+1伤害"
	},
	"flesh_tendon": {
		"id": "flesh_tendon",
		"name": "骨刺腱索",
		"faction": "flesh",
		"slot_type": "trinket",
		"slot_tag": "饰品",
		"desc": "平A命中叠骨刺(上限4层)，下次蓄力重击消耗全部层数每层+1伤"
	},
	"flesh_fang": {
		"id": "flesh_fang",
		"name": "裂骨嗜牙",
		"faction": "flesh",
		"slot_type": "trinket",
		"slot_tag": "饰品",
		"desc": "长按蓄力速度+20%，重击与破盾造成的眩晕延长0.4s"
	},
	"flesh_marrow": {
		"id": "flesh_marrow",
		"name": "狂热骨髓囊",
		"faction": "flesh",
		"slot_type": "trinket",
		"slot_tag": "饰品",
		"desc": "生命上限+2，半血及以下时平A攻击范围+18%"
	}
}

static func get_item(id: String) -> Dictionary:
	return ITEMS.get(id, {})

static func get_all_ids() -> Array:
	return ITEMS.keys()

static func get_slot_type_for_index(idx: int) -> String:
	if idx < 0 or idx >= SLOT_TYPES.size():
		return ""
	return SLOT_TYPES[idx]

static func get_slot_label(idx: int) -> String:
	if idx < 0 or idx >= SLOT_LABELS.size():
		return "槽位"
	return SLOT_LABELS[idx]

static func can_fit_slot(item_id: String, idx: int) -> bool:
	var item = get_item(item_id)
	if item.is_empty():
		return false
	var target_type = get_slot_type_for_index(idx)
	if target_type == "":
		return false
	return str(item.get("slot_type", "")) == target_type
