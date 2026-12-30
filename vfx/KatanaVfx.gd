extends WeaponVfxBase
class_name KatanaVfx

const VfxNodeScript = preload("res://vfx/VfxNode.gd")

@export var light_color: Color = Color(0.25, 0.95, 1.0, 1.0)
@export var second_color: Color = Color(0.55, 0.98, 1.0, 1.0)
@export var heavy_color: Color = Color(1.0, 0.25, 0.78, 1.0)
@export var spark_color: Color = Color(1.0, 0.92, 0.35, 1.0)

func play_swing(parent: Node, origin: Vector2, aim: Vector2, combo_step: int) -> void:
	if not is_instance_valid(parent):
		return
	var arc = VfxNodeScript.new()
	# W+J 上挑斩专属纵向拔地大弧光（从身前地面一刀撩过头顶！）
	if aim.y < -0.55:
		var up_pos = origin + Vector2(aim.x * 16.0, -8.0)
		arc.setup_slash_arc(up_pos, aim.angle(), 52.0, 1.48, 11.0, Color(0.45, 0.98, 1.0), 1.0, 0.17)
		parent.add_child(arc)
		var pillar = VfxNodeScript.new()
		pillar.setup_blink_line(origin + Vector2(aim.x * 18.0, 14.0), origin + Vector2(aim.x * 22.0, -56.0), Color(0.45, 0.98, 1.0), 0.18)
		parent.add_child(pillar)
		return
	# 空中 S+J 下劈专属纵向十字斩光！
	if aim.y > 0.55:
		var dn_pos = origin + Vector2(aim.x * 12.0, 14.0)
		arc.setup_slash_arc(dn_pos, aim.angle(), 48.0, 1.45, 11.0, Color(0.45, 0.98, 1.0), 1.0, 0.16)
		parent.add_child(arc)
		var drop_line = VfxNodeScript.new()
		drop_line.setup_blink_line(origin + Vector2(0, -18.0), origin + aim * 54.0, Color(0.85, 1.0, 1.0), 0.15)
		parent.add_child(drop_line)
		return
	var offset_pos = origin + aim * (12.0 if combo_step < 3 else 16.0)
	if combo_step == 1:
		arc.setup_slash_arc(offset_pos, aim.angle(), 36.0, 0.95, 7.0, light_color, 1.0, 0.12)
	elif combo_step == 2:
		arc.setup_slash_arc(offset_pos, aim.angle(), 40.0, 1.05, 8.0, second_color, -1.0, 0.13)
	else:
		# 第三段重斩：更宽、更亮、带双层斩弧
		arc.setup_slash_arc(offset_pos, aim.angle(), 52.0, 1.35, 12.0, heavy_color, 1.0, 0.18)
		var sub = VfxNodeScript.new()
		sub.setup_slash_arc(offset_pos, aim.angle(), 42.0, 1.15, 6.0, light_color, -1.0, 0.15)
		parent.add_child(sub)
	parent.add_child(arc)

func play_hit(parent: Node, hit_pos: Vector2, aim: Vector2, combo_step: int, is_kill: bool) -> void:
	if not is_instance_valid(parent):
		return
	if is_kill:
		JuiceManager.spawn_burst(parent, hit_pos, aim, heavy_color, 20, 0.32, 1.35)
		JuiceManager.spawn_burst(parent, hit_pos, -aim, spark_color, 12, 0.28, 1.1)
		JuiceManager.spawn_shockwave(parent, hit_pos, 46.0, 5.5, heavy_color, 0.22)
	elif combo_step >= 3:
		JuiceManager.spawn_burst(parent, hit_pos, aim, heavy_color, 15, 0.26, 1.2)
		JuiceManager.spawn_shockwave(parent, hit_pos, 34.0, 4.0, spark_color, 0.18)
	else:
		JuiceManager.spawn_burst(parent, hit_pos, aim, spark_color, 10, 0.22, 0.95)

func play_charge_release(parent: Node, origin: Vector2, aim: Vector2, tier: int, is_perfect: bool) -> void:
	if not is_instance_valid(parent):
		return
	var offset_pos = origin + aim * (18.0 + float(tier) * 10.0)
	# 八方拔刀居合突斩：沿 8 方向拉出长距离居合刀光轨！
	var trail_len = 74.0 if tier == 1 else (98.0 if tier == 2 else (136.0 if is_perfect else 122.0))
	var dash_line = VfxNodeScript.new()
	dash_line.setup_blink_line(origin, origin + aim * trail_len, Color(1.0, 0.96, 0.55) if (tier >= 3 and is_perfect) else (heavy_color if tier >= 2 else light_color), 0.24)
	parent.add_child(dash_line)
	if tier == 1:
		# 1 段：青蓝亮弧
		var a1 = VfxNodeScript.new()
		a1.setup_slash_arc(offset_pos, aim.angle(), 48.0, 1.15, 9.0, light_color, 1.0, 0.16)
		parent.add_child(a1)
		JuiceManager.spawn_burst(parent, offset_pos, aim, light_color, 10, 0.22, 1.05)
	elif tier == 2:
		# 2 段：品红双层强弧 + 冲击波
		var a2 = VfxNodeScript.new()
		a2.setup_slash_arc(offset_pos, aim.angle(), 62.0, 1.38, 13.0, heavy_color, 1.0, 0.20)
		parent.add_child(a2)
		var sub2 = VfxNodeScript.new()
		sub2.setup_slash_arc(offset_pos, aim.angle(), 48.0, 1.20, 7.0, light_color, -1.0, 0.17)
		parent.add_child(sub2)
		JuiceManager.spawn_shockwave(parent, offset_pos, 46.0, 4.5, heavy_color, 0.20)
		JuiceManager.spawn_burst(parent, offset_pos, aim, heavy_color, 16, 0.26, 1.25)
	else:
		# 3 段满蓄 / 完美爆发：超亮金白 + 品红三层拔刀大弧 + 双冲击波
		var col_main = Color(1.0, 0.96, 0.55, 1.0) if is_perfect else Color(1.0, 0.85, 0.2, 1.0)
		var outer = VfxNodeScript.new()
		outer.setup_slash_arc(offset_pos, aim.angle(), 84.0 if is_perfect else 74.0, 1.65, 18.0 if is_perfect else 15.0, col_main, 1.0, 0.32)
		parent.add_child(outer)

		var mid = VfxNodeScript.new()
		mid.setup_slash_arc(offset_pos, aim.angle(), 66.0 if is_perfect else 58.0, 1.45, 11.0, heavy_color, -1.0, 0.28)
		parent.add_child(mid)

		var inner = VfxNodeScript.new()
		inner.setup_slash_arc(offset_pos, aim.angle(), 48.0, 1.25, 6.0, Color(1.0, 1.0, 1.0), 1.0, 0.24)
		parent.add_child(inner)

		JuiceManager.spawn_shockwave(parent, offset_pos, 72.0 if is_perfect else 58.0, 6.5, col_main, 0.32)
		if is_perfect:
			JuiceManager.spawn_shockwave(parent, offset_pos, 48.0, 4.5, heavy_color, 0.26)
		JuiceManager.spawn_burst(parent, offset_pos, aim, col_main, 26 if is_perfect else 18, 0.38, 1.55)

func play_pause_combo(parent: Node, origin: Vector2, aim: Vector2) -> void:
	# 太刀节奏停顿派生「剑鞘拼刀斩」：青金双弧 + 防反闪环
	if not is_instance_valid(parent):
		return
	var pos = origin + aim * 16.0
	var a1 = VfxNodeScript.new()
	a1.setup_slash_arc(pos, aim.angle(), 56.0, 1.45, 11.0, Color(1.0, 0.92, 0.3), 1.0, 0.22)
	parent.add_child(a1)
	var a2 = VfxNodeScript.new()
	a2.setup_slash_arc(pos, aim.angle(), 44.0, 1.3, 7.0, light_color, -1.0, 0.18)
	parent.add_child(a2)
	JuiceManager.spawn_shockwave(parent, origin, 42.0, 4.0, Color(1.0, 0.92, 0.3), 0.18)

func play_switch_entry(parent: Node, origin: Vector2, aim: Vector2, _is_air: bool) -> void:
	# 瞬切太刀「居合拉回斩」：交叉十字残影弧 + 真空回吸射线
	if not is_instance_valid(parent):
		return
	var pos = origin + aim * 20.0
	var a1 = VfxNodeScript.new()
	a1.setup_slash_arc(pos, aim.angle() + 0.25, 62.0, 1.35, 11.0, light_color, 1.0, 0.22)
	parent.add_child(a1)
	var a2 = VfxNodeScript.new()
	a2.setup_slash_arc(pos, aim.angle() - 0.25, 62.0, 1.35, 11.0, heavy_color, -1.0, 0.22)
	parent.add_child(a2)
	JuiceManager.spawn_burst(parent, pos + aim * 24.0, -aim, light_color, 16, 0.24, 1.3)

func play_dash_attack(parent: Node, origin: Vector2, aim: Vector2) -> void:
	# 冲刺突刺斩：凌厉青白贯穿剑气线 + 前冲破风波！
	if not is_instance_valid(parent):
		return
	var beam = VfxNodeScript.new()
	beam.setup_blink_line(origin - aim * 12.0, origin + aim * 72.0, Color(0.45, 1.0, 1.0), 0.22)
	parent.add_child(beam)
	var arc = VfxNodeScript.new()
	arc.setup_slash_arc(origin + aim * 28.0, aim.angle(), 44.0, 0.85, 10.0, Color(1.0, 0.96, 0.55), 1.0, 0.16)
	parent.add_child(arc)
	JuiceManager.spawn_burst(parent, origin + aim * 20.0, aim, light_color, 14, 0.22, 1.35)
