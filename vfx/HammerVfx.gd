extends WeaponVfxBase
class_name HammerVfx

const VfxNodeScript = preload("res://vfx/VfxNode.gd")

@export var swing_color: Color = Color(1.0, 0.56, 0.18, 1.0)
@export var heavy_color: Color = Color(1.0, 0.28, 0.15, 1.0)
@export var spark_color: Color = Color(1.0, 0.88, 0.32, 1.0)

func play_swing(parent: Node, origin: Vector2, aim: Vector2, combo_step: int) -> void:
	if not is_instance_valid(parent):
		return
	var arc = VfxNodeScript.new()
	if aim.y < -0.55:
		var up_pos = origin + Vector2(aim.x * 20.0, -10.0)
		arc.setup_slash_arc(up_pos, aim.angle(), 66.0, 1.55, 16.0, swing_color, 1.0, 0.22)
		parent.add_child(arc)
		var pillar = VfxNodeScript.new()
		pillar.setup_blink_line(origin + Vector2(aim.x * 20.0, 16.0), origin + Vector2(aim.x * 24.0, -68.0), spark_color, 0.22)
		parent.add_child(pillar)
		JuiceManager.spawn_shockwave(parent, origin + Vector2(aim.x * 22.0, 8.0), 48.0, 4.5, swing_color, 0.20)
		return
	var offset_pos = origin + aim * (18.0 if combo_step < 3 else 24.0)
	if combo_step == 1:
		arc.setup_slash_arc(offset_pos, aim.angle(), 48.0, 1.35, 14.0, swing_color, 1.0, 0.18)
	elif combo_step == 2:
		# 第 2 段：360° 全周旋风大回环！
		arc.setup_slash_arc(origin, aim.angle(), 68.0, 3.10, 16.0, swing_color, -1.0, 0.24)
		JuiceManager.spawn_shockwave(parent, origin, 78.0, 6.0, swing_color, 0.22)
	else:
		# 第 3 段：重锤砸地爆熔岩大冲击波！
		arc.setup_slash_arc(offset_pos, aim.angle(), 68.0, 1.7, 22.0, heavy_color, 1.0, 0.26)
		JuiceManager.spawn_shockwave(parent, offset_pos, 92.0, 7.0, heavy_color, 0.26)
		JuiceManager.spawn_burst(parent, offset_pos, Vector2.UP, spark_color, 14, 0.28, 1.35)
	parent.add_child(arc)

func play_hit(parent: Node, hit_pos: Vector2, aim: Vector2, combo_step: int, is_kill: bool) -> void:
	if not is_instance_valid(parent):
		return
	JuiceManager.spawn_burst(parent, hit_pos, aim, spark_color, 18 if (is_kill or combo_step >= 3) else 12, 0.30, 1.35)
	if is_kill or combo_step >= 3:
		JuiceManager.spawn_shockwave(parent, hit_pos, 54.0, 5.5, heavy_color, 0.24)

func play_charge_release(parent: Node, origin: Vector2, aim: Vector2, tier: int, is_perfect: bool) -> void:
	if not is_instance_valid(parent):
		return
	var offset_pos = origin + aim * 28.0
	var col = Color(1.0, 0.94, 0.4) if is_perfect else (heavy_color if tier >= 2 else swing_color)
	var radius = 92.0 if tier == 1 else (124.0 if tier == 2 else (168.0 if is_perfect else 156.0))
	var outer = VfxNodeScript.new()
	outer.setup_slash_arc(offset_pos, aim.angle(), radius * 0.55, 2.8, 18.0 + float(tier) * 4.0, col, 1.0, 0.32)
	parent.add_child(outer)
	JuiceManager.spawn_shockwave(parent, offset_pos, radius, 8.5, col, 0.34)
	JuiceManager.spawn_shockwave(parent, offset_pos, radius * 0.62, 5.0, spark_color, 0.25)
	JuiceManager.spawn_burst(parent, offset_pos, aim, col, 26 + tier * 5, 0.38, 1.55)

func play_pause_combo(parent: Node, origin: Vector2, aim: Vector2) -> void:
	# 重锤节奏派生「三连地震波」：沿地面递进 3 圈熔岩冲击波！
	if not is_instance_valid(parent):
		return
	var dir_x = sign(aim.x) if abs(aim.x) > 0.1 else 1.0
	for i in range(3):
		var p = origin + Vector2(dir_x * (46.0 + float(i) * 58.0), 8.0)
		JuiceManager.spawn_shockwave(parent, p, 42.0 + float(i) * 8.0, 5.5, heavy_color, 0.24 + float(i) * 0.06)
		JuiceManager.spawn_burst(parent, p, Vector2.UP, spark_color, 10, 0.28, 1.2)

func play_switch_entry(parent: Node, origin: Vector2, _aim: Vector2, is_air: bool) -> void:
	# 瞬切重锤「陨星砸地」：超大范围熔岩双冲击波 + 碎石爆发！
	if not is_instance_valid(parent):
		return
	var r = 135.0 if is_air else 88.0
	JuiceManager.spawn_shockwave(parent, origin + Vector2(0, 8), r, 8.5, heavy_color, 0.34)
	JuiceManager.spawn_shockwave(parent, origin + Vector2(0, 8), r * 0.65, 5.0, spark_color, 0.25)
	JuiceManager.spawn_burst(parent, origin + Vector2(0, 8), Vector2.UP, spark_color, 28, 0.38, 1.55)

func play_dash_attack(parent: Node, origin: Vector2, aim: Vector2) -> void:
	# 重锤冲刺猛击：熔岩破城重冲波！
	if not is_instance_valid(parent):
		return
	var pos = origin + aim * 28.0
	var arc = VfxNodeScript.new()
	arc.setup_slash_arc(pos, aim.angle(), 64.0, 1.35, 18.0, heavy_color, 1.0, 0.22)
	parent.add_child(arc)
	JuiceManager.spawn_shockwave(parent, pos, 58.0, 5.5, spark_color, 0.22)
	JuiceManager.spawn_burst(parent, pos, aim, spark_color, 18, 0.28, 1.4)
