extends WeaponVfxBase
class_name SpearVfx

# 脊柱穿刺枪专属像素逐帧 VFX（超长翠青像素枪芒 / 枪尖金色星闪 / 透视像素音爆圈 / 9 道幻影枪阵）
const PixelVfxScript = preload("res://vfx/PixelVfxSprite.gd")

@export var thrust_color: Color = Color(0.30, 1.0, 0.80, 1.0)
@export var tipper_color: Color = Color(1.0, 0.94, 0.42, 1.0)
@export var heavy_color: Color = Color(0.18, 0.95, 1.0, 1.0)

func _spawn_thrust(parent: Node, origin: Vector2, aim: Vector2, reach: float, tint: Color, speed: float = 1.0) -> void:
	# spear_thrust 144x48：枪芒有效区 x=6..138（132px），精灵中心 x=72 → 起点 x=6 距中心 -66px
	var sc: float = clampf(reach / 132.0, 0.7, 2.2)
	PixelVfxScript.play(parent, "spear_thrust", origin + aim * (66.0 * sc), aim.angle(), false, Vector2(sc, 1.0), tint, speed, 0.78, 0.0, 8)

func _spawn_ring(parent: Node, pos: Vector2, aim: Vector2, radius: float, tint: Color) -> void:
	var sc: float = clampf(radius / 26.0, 0.5, 2.4)
	PixelVfxScript.play(parent, "spear_mach_ring", pos, aim.angle(), false, sc, tint, 1.0, 0.7, 0.0, 7)

func play_swing(parent: Node, origin: Vector2, aim: Vector2, combo_step: int) -> void:
	if not is_instance_valid(parent):
		return
	var reach := 122.0 if combo_step >= 3 else 108.0
	var col := heavy_color if combo_step >= 3 else thrust_color
	if combo_step == 2:
		# 第 2 段：疾风双连点刺（两道错位像素枪芒）
		var perp := Vector2(-aim.y, aim.x)
		_spawn_thrust(parent, origin + perp * 4.0, aim, reach * 0.92, thrust_color, 1.05)
		_spawn_thrust(parent, origin - perp * 4.0, aim, reach * 0.92, tipper_color, 0.95)
		_spawn_ring(parent, origin + aim * 44.0, aim, 20.0, thrust_color)
		JuiceManager.spawn_hit_cross(parent, origin + aim * reach * 0.9, aim.angle(), 22.0, tipper_color, 0.15)
		return
	_spawn_thrust(parent, origin, aim, reach, col, 1.0)
	_spawn_ring(parent, origin + aim * (reach * 0.42), aim, 19.0 if combo_step < 3 else 28.0, col)
	JuiceManager.spawn_hit_cross(parent, origin + aim * reach, aim.angle(), 20.0 if combo_step < 3 else 32.0, tipper_color if combo_step >= 3 else col, 0.16)
	if combo_step >= 3:
		_spawn_ring(parent, origin + aim * (reach * 0.74), aim, 23.0, tipper_color)
		JuiceManager.spawn_burst(parent, origin + aim * reach, aim, tipper_color, 12, 0.22, 1.25)

func play_hit(parent: Node, hit_pos: Vector2, aim: Vector2, combo_step: int, is_kill: bool) -> void:
	if not is_instance_valid(parent):
		return
	var c := tipper_color if (is_kill or combo_step >= 3) else thrust_color
	JuiceManager.spawn_hit_cross(parent, hit_pos, aim.angle(), 32.0 if is_kill else 22.0, c, 0.17)
	JuiceManager.spawn_burst(parent, hit_pos, aim, c, 12 if is_kill else 8, 0.24, 1.25)
	if is_kill or combo_step >= 3:
		_spawn_ring(parent, hit_pos, aim, 26.0, heavy_color)

func play_charge_release(parent: Node, origin: Vector2, aim: Vector2, tier: int, is_perfect: bool) -> void:
	if not is_instance_valid(parent):
		return
	var reach := 132.0 if tier == 1 else (168.0 if tier == 2 else (228.0 if is_perfect else 212.0))
	var col := tipper_color if is_perfect else (heavy_color if tier >= 2 else thrust_color)
	_spawn_thrust(parent, origin, aim, reach, col, 0.95)
	# 沿超长 8 方向枪线释放 4 道递增透视像素音爆圈 + 枪尖爆裂星芒
	for i in range(4):
		var frac := 0.20 + float(i) * 0.22
		_spawn_ring(parent, origin + aim * (reach * frac), aim, 20.0 + float(i) * 7.5, col)
	JuiceManager.spawn_hit_cross(parent, origin + aim * reach, aim.angle(), 42.0, tipper_color, 0.26)
	JuiceManager.spawn_burst(parent, origin + aim * reach, aim, tipper_color, 18 + tier * 3, 0.34, 1.50)

func play_pause_combo(parent: Node, origin: Vector2, aim: Vector2) -> void:
	# 长枪节奏派生「三连穿云突刺」：像素 9 道幻影枪阵
	if not is_instance_valid(parent):
		return
	var sc := 0.72
	var center := origin + aim * (88.0 * sc)
	PixelVfxScript.play(parent, "spear_flurry", center, aim.angle(), false, sc, Color.WHITE, 1.0, 0.75, 0.0, 8)
	_spawn_ring(parent, origin + aim * 116.0, aim, 42.0, tipper_color)

func play_switch_entry(parent: Node, origin: Vector2, aim: Vector2, _is_air: bool) -> void:
	# Q 键瞬切长枪「回马穿心突刺」：超长贯穿像素枪芒 + 尖端金闪
	if not is_instance_valid(parent):
		return
	_spawn_thrust(parent, origin, aim, 134.0, thrust_color, 0.92)
	_spawn_ring(parent, origin + aim * 64.0, aim, 28.0, heavy_color)
	_spawn_ring(parent, origin + aim * 128.0, aim, 42.0, tipper_color)
	JuiceManager.spawn_burst(parent, origin + aim * 128.0, aim, tipper_color, 16, 0.28, 1.35)

func play_dash_attack(parent: Node, origin: Vector2, aim: Vector2) -> void:
	if not is_instance_valid(parent):
		return
	_spawn_thrust(parent, origin, aim, 128.0, tipper_color, 0.92)
	_spawn_ring(parent, origin + aim * 120.0, aim, 38.0, thrust_color)
