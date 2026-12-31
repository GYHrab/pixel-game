extends WeaponVfxBase
class_name HammerVfx

# 重型拆解锤专属像素逐帧 VFX（橙红炽焰斩弧 / 熔岩旋风 / 砸地岩浆喷泉 / 双向地裂石柱）
const PixelVfxScript = preload("res://vfx/PixelVfxSprite.gd")

@export var swing_color: Color = Color(1.0, 0.56, 0.18, 1.0)
@export var heavy_color: Color = Color(1.0, 0.28, 0.15, 1.0)
@export var spark_color: Color = Color(1.0, 0.88, 0.32, 1.0)

const SLAM_GROUND_OFFSET: float = 30.0   # hammer_slam 144x96 地面线距精灵中心 30px

func _spawn_slam(parent: Node, ground_pos: Vector2, scale_f: float = 1.0, tint: Color = Color.WHITE, flip: bool = false) -> void:
	PixelVfxScript.play(parent, "hammer_slam", ground_pos + Vector2(0.0, -SLAM_GROUND_OFFSET * scale_f), 0.0, flip, scale_f, tint, 1.0, 0.72, 0.0, 8)

func _spawn_quake(parent: Node, origin: Vector2, range_px: float, tint: Color = Color.WHITE) -> void:
	# hammer_quake 224x112：地面 y=92，精灵中心 y=56 → 地面向下偏 36px；有效半宽 112px
	var sc: float = clampf(range_px / 112.0, 0.8, 2.0)
	PixelVfxScript.play(parent, "hammer_quake", origin + Vector2(0.0, 11.0 - 36.0 * sc), 0.0, false, sc, tint, 1.0, 0.78, 0.0, 8)

func play_swing(parent: Node, origin: Vector2, aim: Vector2, combo_step: int) -> void:
	if not is_instance_valid(parent):
		return
	if combo_step == 2:
		# 第 2 段：360° 像素熔岩烈焰大回环
		PixelVfxScript.play(parent, "hammer_whirlwind", origin + Vector2(0, -4), 0.0, false, 1.0, Color.WHITE, 1.0, 0.78, 0.18, 8)
		return
	if combo_step >= 3:
		# 第 3 段：重砸地面 → 像素岩浆喷泉 + 碎岩 + 灼痕
		var dir_x := signf(aim.x) if absf(aim.x) > 0.1 else 1.0
		if aim.y < -0.55:
			# W+J 上挑重锤：斜上斩弧 + 小范围地裂
			PixelVfxScript.play(parent, "hammer_cleave", origin + aim * 30.0 + Vector2(0, 6), aim.angle(), false, 1.15, swing_color, 1.0, 0.72, 0.0, 8)
			_spawn_slam(parent, origin + Vector2(dir_x * 18.0, 12.0), 0.9, Color(1.0, 0.85, 0.6), dir_x < 0.0)
		else:
			PixelVfxScript.play(parent, "hammer_cleave", origin + aim * 30.0 + Vector2(0, 6), aim.angle(), false, 1.25, heavy_color, 1.0, 0.75, 0.1, 8)
			_spawn_slam(parent, origin + Vector2(dir_x * 34.0, 12.0), 1.0, Color.WHITE, dir_x < 0.0)
		return
	# 第 1 段：厚重橙红炽焰像素砸弧
	if aim.y < -0.55:
		PixelVfxScript.play(parent, "hammer_cleave", origin + aim * 30.0 + Vector2(0, 6), aim.angle(), false, 1.1, swing_color, 1.0, 0.72, 0.0, 8)
	else:
		PixelVfxScript.play(parent, "hammer_cleave", origin + aim * 28.0 + Vector2(0, 6), aim.angle(), false, 1.0, swing_color, 1.0, 0.72, 0.0, 8)

func play_hit(parent: Node, hit_pos: Vector2, aim: Vector2, combo_step: int, is_kill: bool) -> void:
	if not is_instance_valid(parent):
		return
	JuiceManager.spawn_hit_cross(parent, hit_pos, aim.angle() + 0.4, 34.0 if (is_kill or combo_step >= 3) else 24.0, spark_color, 0.18)
	JuiceManager.spawn_burst(parent, hit_pos, aim, spark_color, 16 if (is_kill or combo_step >= 3) else 10, 0.30, 1.35)
	if is_kill or combo_step >= 3:
		# 额外像素熔岩碎星
		PixelVfxScript.play(parent, "hammer_whirlwind", hit_pos, 0.0, false, 0.55, heavy_color, 1.0, 0.6, 0.0, 7)

func play_charge_release(parent: Node, origin: Vector2, aim: Vector2, tier: int, is_perfect: bool) -> void:
	if not is_instance_valid(parent):
		return
	var tint := Color(1.0, 0.94, 0.55) if is_perfect else Color.WHITE
	var dir_x := signf(aim.x) if absf(aim.x) > 0.1 else 1.0
	if tier >= 2:
		_spawn_quake(parent, origin, 165.0 if tier >= 3 else 132.0, tint)
		_spawn_quake(parent, origin + Vector2(dir_x * 26.0, 0.0), 132.0, Color(1.0, 0.9, 0.72))
	else:
		PixelVfxScript.play(parent, "hammer_cleave", origin + aim * 30.0 + Vector2(0, 6), aim.angle(), false, 1.3, tint, 1.0, 0.78, 0.1, 8)
	_spawn_slam(parent, origin + Vector2(dir_x * 36.0, 12.0), 1.1 + float(tier) * 0.12, tint, dir_x < 0.0)
	JuiceManager.spawn_hit_cross(parent, origin + aim * 30.0, aim.angle(), 30.0 + float(tier) * 8.0, spark_color, 0.22)

func play_pause_combo(parent: Node, origin: Vector2, aim: Vector2) -> void:
	# 重锤节奏派生「三连地震波」：沿地面递进三连像素地裂
	if not is_instance_valid(parent):
		return
	var dir_x = sign(aim.x) if abs(aim.x) > 0.1 else 1.0
	for i in range(3):
		var p := origin + Vector2(dir_x * (46.0 + float(i) * 58.0), 12.0)
		_spawn_slam(parent, p, 0.85 + float(i) * 0.08, Color(1.0, 0.78, 0.4), dir_x < 0.0)

func play_switch_entry(parent: Node, origin: Vector2, _aim: Vector2, is_air: bool) -> void:
	# 瞬切重锤「陨星砸地」：双向像素地裂 + 砸地喷泉
	if not is_instance_valid(parent):
		return
	if is_air:
		_spawn_quake(parent, origin, 150.0, Color.WHITE)
		_spawn_slam(parent, origin + Vector2(0.0, 12.0), 1.1, Color.WHITE)
	else:
		_spawn_slam(parent, origin + Vector2(0.0, 12.0), 1.0, Color.WHITE)
		_spawn_quake(parent, origin, 96.0, Color(1.0, 0.9, 0.72))
	JuiceManager.spawn_burst(parent, origin + Vector2(0, 8), Vector2.UP, spark_color, 20, 0.38, 1.55)

func play_dash_attack(parent: Node, origin: Vector2, aim: Vector2) -> void:
	# 重锤冲刺猛击：炽焰像素斩弧 + 地表小型喷泉
	if not is_instance_valid(parent):
		return
	PixelVfxScript.play(parent, "hammer_cleave", origin + aim * 30.0 + Vector2(0, 6), aim.angle(), false, 1.2, heavy_color, 1.0, 0.75, 0.1, 8)
	var dir_x := signf(aim.x) if absf(aim.x) > 0.1 else 1.0
	_spawn_slam(parent, origin + Vector2(dir_x * 30.0, 12.0), 0.9, Color.WHITE, dir_x < 0.0)
	JuiceManager.spawn_burst(parent, origin + aim * 28.0, aim, spark_color, 14, 0.28, 1.4)
