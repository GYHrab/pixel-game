extends RefCounted
class_name SkillTreeDB

# 《脊城》黑猴式永久进化树数据表（绑定存档槽永久保留，死亡绝不掉点，支持免费洗点重配！）
# 不做注水数值，每个节点都是实打实改变手感与玩法的新机制 / K 键主动技 / 武器高阶衍生。

const NODES: Dictionary = {
	"cyber_1": {
		"id": "cyber_1",
		"branch": "cyber",
		"tier": 1,
		"cost": 3,
		"req": "",
		"unlocks_k": "",
		"name": "超频神经预判",
		"desc": "L 精准弹反窗口放宽 +0.04s，且任意弹反额外回 +10% 过载大招能量"
	},
	"cyber_2": {
		"id": "cyber_2",
		"branch": "cyber",
		"tier": 2,
		"cost": 5,
		"req": "cyber_1",
		"unlocks_k": "railgun",
		"name": "K技能 · 磁轨贯穿炮",
		"desc": "解锁 K 键主动技：8 方向瞬发 360px 电磁光束，直线穿排 4 伤 + 必破盾 + 引爆红罐"
	},
	"cyber_3": {
		"id": "cyber_3",
		"branch": "cyber",
		"tier": 3,
		"cost": 8,
		"req": "cyber_2",
		"unlocks_k": "",
		"name": "高阶过载 · 延迟次元斩",
		"desc": "断刃满蓄/反击追加延迟次元斩(4伤)，且全武器 U 键大招充能速度永久 +25%"
	},
	"flesh_1": {
		"id": "flesh_1",
		"branch": "flesh",
		"tier": 1,
		"cost": 3,
		"req": "",
		"unlocks_k": "",
		"name": "狂暴骨甲本能",
		"desc": "蓄力释放与重锤瞬切获得 0.45s 免伤霸体，且重击/大招击杀额外回 1 血"
	},
	"flesh_2": {
		"id": "flesh_2",
		"branch": "flesh",
		"tier": 2,
		"cost": 5,
		"req": "flesh_1",
		"unlocks_k": "bonestorm",
		"name": "K技能 · 血肉骨刺爆发",
		"desc": "解锁 K 键主动技：周身 130px 炸出漫天骨刺（4伤+破盾+眩晕1.8s，命中≥2怪回1血）"
	},
	"flesh_3": {
		"id": "flesh_3",
		"branch": "flesh",
		"tier": 3,
		"cost": 8,
		"req": "flesh_2",
		"unlocks_k": "",
		"name": "高阶狂暴 · 全垒打轰飞",
		"desc": "重锤蓄力轰飞敌人撞墙爆破(+4伤)，且释放任意武器 U 键大招额外回复 +1 血"
	}
}

const ORDERED_CYBER: Array[String] = ["cyber_1", "cyber_2", "cyber_3"]
const ORDERED_FLESH: Array[String] = ["flesh_1", "flesh_2", "flesh_3"]

const K_SKILLS: Dictionary = {
	"railgun": {
		"id": "railgun",
		"name": "磁轨贯穿炮",
		"branch": "cyber",
		"node_req": "cyber_2",
		"script_path": "res://skills/RailgunBeamSkill.gd"
	},
	"bonestorm": {
		"id": "bonestorm",
		"name": "血肉骨刺爆发",
		"branch": "flesh",
		"node_req": "flesh_2",
		"script_path": "res://skills/BoneStormSkill.gd"
	}
}

const U_SKILLS: Dictionary = {
	"zero": {
		"id": "zero",
		"name": "零号裁决",
		"branch": "native",
		"node_req": "",
		"script_path": "res://skills/ZeroJudgementUlt.gd"
	},
	"cyber_ult": {
		"id": "cyber_ult",
		"name": "曜石·绝对零度超载",
		"branch": "cyber",
		"node_req": "cyber_3",
		"script_path": "res://skills/CyberOverdriveUlt.gd"
	},
	"flesh_ult": {
		"id": "flesh_ult",
		"name": "赤巢·血肉狂潮湮灭",
		"branch": "flesh",
		"node_req": "flesh_3",
		"script_path": "res://skills/FleshCataclysmUlt.gd"
	}
}

static func get_node_data(node_id: String) -> Dictionary:
	return NODES.get(node_id, {})

static func get_k_skill_data(skill_id: String) -> Dictionary:
	return K_SKILLS.get(skill_id, {})

static func get_u_skill_data(skill_id: String) -> Dictionary:
	return U_SKILLS.get(skill_id, U_SKILLS["zero"])
