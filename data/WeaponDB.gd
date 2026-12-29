extends RefCounted
class_name WeaponDB

# 《脊城》模块化武器数据表（以后扩充长枪/双刀/骨鞭只需在此加条目 + 对应 WeaponVfxBase）
const WEAPONS: Dictionary = {
	"katana": {
		"id": "katana",
		"name": "输液架断刃",
		"short_name": "断刃",
		"light_cd": 0.18,
		"heavy_cd": 0.34,
		"light_range": 54.0,
		"heavy_range": 74.0,
		"light_damage": 1,
		"heavy_damage": 2,
		"charge_full_time": 1.55,
		"charge_range": 98.0,
		"knockback_mult": 1.0,
		"lunge_speed": 115.0,
		"magnet_step": 28.0,
		"blade_color": Color(0.85, 0.98, 1.0),
		"blade_len": 18.0,
		"blade_width": 2.2,
		"is_hammer": false,
	},
	"hammer": {
		"id": "hammer",
		"name": "重型拆解锤",
		"short_name": "拆解锤",
		"light_cd": 0.34,
		"heavy_cd": 0.50,
		"light_range": 76.0,
		"heavy_range": 96.0,
		"light_damage": 2,
		"heavy_damage": 4,
		"charge_full_time": 1.75,
		"charge_range": 126.0,
		"knockback_mult": 1.65,
		"lunge_speed": 75.0,
		"magnet_step": 18.0,
		"blade_color": Color(1.0, 0.56, 0.2),
		"blade_len": 23.0,
		"blade_width": 4.2,
		"is_hammer": true,
	}
}

static func get_weapon(id: String) -> Dictionary:
	return WEAPONS.get(id, WEAPONS["katana"])
