extends WeaponVfxBase
class_name KatanaVfx

# 输液架断刃专属像素逐帧 VFX（全部使用 res://assets/vfx/pixel_vfx 真实像素序列帧，零代码色块）
const PixelVfxScript = preload("res://vfx/PixelVfxSprite.gd")

@export var light_color: Color = Color(0.25, 0.95, 1.0, 1.0)
@export var second_color: Color = Color(0.55, 0.98, 1.0, 1.0)
@export var heavy_color: Color = Color(1.0, 0.25, 0.78, 1.0)
@export var spark_color: Color = Color(1.0, 0.92, 0.35, 1.0)

func _spawn_rift(parent: Node, from_pos: Vector2, aim: Vector2, dist: float, tint: Color, speed: float = 1.0) -> void:
	# katana_blink_rift 192x64：刀裂有效区 x=8..182（174px），中心在 x=96
	var sc: float = dist / 174.0
	var center: Vector2 = from_pos + aim * (88.0 * sc)
	PixelVfxScript.play(parent, "katana_blink_rift", center, aim.angle(), false, Vector2(sc, 1.0), tint, speed, 0.85, 0.0, 8)

func play_swing(parent: Node, origin: Vector2, aim: Vector2, combo_step: int) -> void:
	if not is_instance_valid(parent):
		return
	var ang: float = aim.angle()
	if aim.y < -0.55:
		# W+J 上挑：上挑青白弧 + 纵向像素刀裂
		PixelVfxScript.play(parent, "katana_slash_2", origin + aim * 24.0, ang, false, 1.12, second_color, 1.0, 0.72, 0.0, 7)
		_spawn_rift(parent, origin + aim * 8.0, aim, 74.0, Color(0.55, 0.98, 1.0), 1.15)
		return
	if aim.y > 0.55:
		# 空中 S+J 下劈
		PixelVfxScript.play(parent, "katana_slash_1", origin + aim * 24.0, ang, false, 1.08, light_color, 1.0, 0.72, 0.0, 7)
		return
	if combo_step <= 1:
		PixelVfxScript.play(parent, "katana_slash_1", origin + aim * 20.0 + Vector2(0, 2), ang, false, 1.0, light_color, 1.0, 0.7, 0.0, 7)
	elif combo_step == 2:
		# 反手撩斩：使用反向挥弧像素表
		PixelVfxScript.play(parent, "katana_slash_2", origin + aim * 20.0 + Vector2(0, 4), ang, false, 1.0, second_color, 1.0, 0.7, 0.0, 7)
	else:
		# 第三段重斩：品红 + 青双层交叉裂刃序列帧
		PixelVfxScript.play(parent, "katana_heavy", origin + aim * 30.0, ang, false, 1.0, Color.WHITE, 1.0, 0.78, 0.2, 8)
		PixelVfxScript.play(parent, "katana_slash_1", origin + aim * 22.0 + Vector2(0, 5), ang, true, 0.95, light_color, 1.0, 0.6, 0.0, 7)

func play_hit(parent: Node, hit_pos: Vector2, aim: Vector2, combo_step: int, is_kill: bool) -> void:
	if not is_instance_valid(parent):
		return
	var base_ang := aim.angle() + randf_range(-0.28, 0.28)
	if is_kill:
		JuiceManager.spawn_hit_cross(parent, hit_pos, base_ang, 38.0, heavy_color, 0.22)
		JuiceManager.spawn_hit_cross(parent, hit_pos, base_ang + 0.52, 26.0, spark_color, 0.18)
		JuiceManager.spawn_burst(parent, hit_pos, aim, heavy_color, 16, 0.32, 1.35)
		JuiceManager.spawn_burst(parent, hit_pos, -aim, spark_color, 10, 0.28, 1.1)
	elif combo_step >= 3:
		JuiceManager.spawn_hit_cross(parent, hit_pos, base_ang, 30.0, heavy_color, 0.18)
		JuiceManager.spawn_burst(parent, hit_pos, aim, heavy_color, 12, 0.26, 1.2)
	else:
		JuiceManager.spawn_hit_cross(parent, hit_pos, base_ang, 20.0, light_color, 0.13)
		JuiceManager.spawn_burst(parent, hit_pos, aim, spark_color, 8, 0.22, 0.95)

func play_charge_release(parent: Node, origin: Vector2, aim: Vector2, tier: int, is_perfect: bool) -> void:
	if not is_instance_valid(parent):
		return
	var beam_col := Color(1.0, 0.96, 0.55) if (tier >= 3 and is_perfect) else (heavy_color if tier >= 2 else light_color)
	if tier == 1:
		PixelVfxScript.play(parent, "katana_slash_1", origin + aim * 26.0, aim.angle(), false, 1.15, light_color, 1.0, 0.72, 0.0, 8)
		_spawn_rift(parent, origin, aim, 78.0, light_color, 1.05)
	elif tier == 2:
		PixelVfxScript.play(parent, "katana_heavy", origin + aim * 34.0, aim.angle(), false, 1.05, Color.WHITE, 1.0, 0.78, 0.15, 8)
		_spawn_rift(parent, origin, aim, 102.0, heavy_color, 1.0)
	else:
		PixelVfxScript.play(parent, "katana_heavy", origin + aim * 38.0, aim.angle(), false, 1.2, Color.WHITE, 1.0, 0.82, 0.25, 8)
		PixelVfxScript.play(parent, "katana_slash_2", origin + aim * 26.0, aim.angle(), false, 1.15, beam_col, 1.0, 0.7, 0.0, 7)
		_spawn_rift(parent, origin, aim, 130.0 if is_perfect else 122.0, beam_col, 0.95)
	JuiceManager.spawn_hit_cross(parent, origin + aim * 60.0, aim.angle() + 0.35, 22.0 + float(tier) * 8.0, beam_col, 0.20)

func play_pause_combo(parent: Node, origin: Vector2, aim: Vector2) -> void:
	if not is_instance_valid(parent):
		return
	PixelVfxScript.play(parent, "katana_heavy", origin + aim * 28.0, aim.angle(), false, 0.95, Color.WHITE, 1.0, 0.75, 0.15, 8)
	PixelVfxScript.play(parent, "katana_slash_1", origin + aim * 20.0, aim.angle(), false, 1.0, Color(1.0, 0.92, 0.3, 1.0), 1.0, 0.65, 0.0, 7)
	JuiceManager.spawn_hit_cross(parent, origin + aim * 26.0, aim.angle(), 26.0, Color(1.0, 0.92, 0.3), 0.18)

func play_switch_entry(parent: Node, origin: Vector2, aim: Vector2, _is_air: bool) -> void:
	if not is_instance_valid(parent):
		return
	# 瞬切太刀「居合拉回斩」：交叉裂刃 + 真空回吸
	PixelVfxScript.play(parent, "katana_heavy", origin + aim * 26.0, aim.angle() + 0.2, false, 0.95, Color.WHITE, 1.0, 0.75, 0.15, 8)
	PixelVfxScript.play(parent, "katana_slash_2", origin + aim * 20.0, aim.angle() - 0.2, true, 1.0, light_color, 1.0, 0.65, 0.0, 7)
	JuiceManager.spawn_burst(parent, origin + aim * 30.0, -aim, light_color, 12, 0.24, 1.3)

func play_dash_attack(parent: Node, origin: Vector2, aim: Vector2) -> void:
	if not is_instance_valid(parent):
		return
	PixelVfxScript.play(parent, "katana_slash_1", origin + aim * 26.0, aim.angle(), false, 1.1, Color(1.0, 0.96, 0.55, 1.0), 1.0, 0.72, 0.0, 8)
	_spawn_rift(parent, origin - aim * 8.0, aim, 92.0, Color(0.45, 1.0, 1.0), 1.1)
	JuiceManager.spawn_burst(parent, origin + aim * 20.0, aim, light_color, 10, 0.22, 1.35)
