extends WeaponVfxBase
class_name SpearVfx

const VfxNodeScript = preload("res://vfx/VfxNode.gd")

@export var thrust_color: Color = Color(0.30, 1.0, 0.80, 1.0)
@export var tipper_color: Color = Color(1.0, 0.94, 0.42, 1.0)
@export var heavy_color: Color = Color(0.18, 0.95, 1.0, 1.0)

func play_swing(parent: Node, origin: Vector2, aim: Vector2, combo_step: int) -> void:
	if not is_instance_valid(parent):
		return
	var reach = 94.0 if combo_step < 3 else 122.0
	var start_p = origin + aim * 6.0
	var end_p = origin + aim * reach
	var col = heavy_color if combo_step >= 3 else thrust_color

	if combo_step == 2:
		# 第 2 段：疾风双连点刺（双平行极细穿刺光针！）
		var perp = Vector2(-aim.y, aim.x)
		for off in [-4.5, 4.5]:
			var b2 = VfxNodeScript.new()
			b2.setup_blink_line(start_p + perp * off, end_p + perp * off, thrust_color if off < 0.0 else tipper_color, 0.16)
			parent.add_child(b2)
		JuiceManager.spawn_shockwave(parent, end_p, 24.0, 3.5, tipper_color, 0.15)
		return

	var beam = VfxNodeScript.new()
	beam.setup_blink_line(start_p, end_p, col, 0.16 if combo_step < 3 else 0.24)
	parent.add_child(beam)

	# 枪尖甜点区微闪环（标出最远端高伤落点）
	JuiceManager.spawn_shockwave(parent, end_p, 18.0 if combo_step < 3 else 30.0, 3.0 if combo_step < 3 else 4.5, tipper_color if combo_step >= 3 else col, 0.14)
	if combo_step >= 3:
		# 第 3 段重刺：沿枪身爆出两圈穿刺音爆环
		JuiceManager.spawn_shockwave(parent, origin + aim * (reach * 0.45), 22.0, 3.0, col, 0.16)
		JuiceManager.spawn_burst(parent, end_p, aim, tipper_color, 12, 0.22, 1.25)

func play_hit(parent: Node, hit_pos: Vector2, aim: Vector2, combo_step: int, is_kill: bool) -> void:
	if not is_instance_valid(parent):
		return
	JuiceManager.spawn_burst(parent, hit_pos, aim, tipper_color if (is_kill or combo_step >= 3) else thrust_color, 14 if is_kill else 8, 0.24, 1.25)
	if is_kill or combo_step >= 3:
		JuiceManager.spawn_shockwave(parent, hit_pos, 34.0, 4.0, heavy_color, 0.18)

func play_charge_release(parent: Node, origin: Vector2, aim: Vector2, tier: int, is_perfect: bool) -> void:
	if not is_instance_valid(parent):
		return
	var reach = 132.0 if tier == 1 else (168.0 if tier == 2 else (228.0 if is_perfect else 212.0))
	var col = tipper_color if is_perfect else (heavy_color if tier >= 2 else thrust_color)
	var main_beam = VfxNodeScript.new()
	main_beam.setup_blink_line(origin + aim * 4.0, origin + aim * reach, col, 0.30)
	parent.add_child(main_beam)

	# 沿超长 8 方向枪线释放 4 圈递增音爆贯穿环
	for i in range(4):
		var frac = 0.22 + float(i) * 0.25
		JuiceManager.spawn_shockwave(parent, origin + aim * (reach * frac), 22.0 + float(i) * 9.0, 4.5, col, 0.22 + float(i) * 0.04)
	JuiceManager.spawn_burst(parent, origin + aim * reach, aim, tipper_color, 22 + tier * 4, 0.34, 1.50)

func play_pause_combo(parent: Node, origin: Vector2, aim: Vector2) -> void:
	# 长枪节奏派生「三连穿云突刺」：三道极细高频平行穿刺线！
	if not is_instance_valid(parent):
		return
	var perp = Vector2(-aim.y, aim.x)
	for offset in [-7.0, 0.0, 7.0]:
		var b = VfxNodeScript.new()
		b.setup_blink_line(origin + perp * offset + aim * 8.0, origin + perp * offset + aim * 124.0, heavy_color if offset == 0.0 else thrust_color, 0.22)
		parent.add_child(b)
	JuiceManager.spawn_shockwave(parent, origin + aim * 116.0, 44.0, 5.0, tipper_color, 0.24)

func play_switch_entry(parent: Node, origin: Vector2, aim: Vector2, _is_air: bool) -> void:
	# Q 键瞬切长枪「回马穿心突刺」：超长翠青贯穿枪影 + 尖端金闪！
	if not is_instance_valid(parent):
		return
	var b = VfxNodeScript.new()
	b.setup_blink_line(origin, origin + aim * 132.0, thrust_color, 0.26)
	parent.add_child(b)
	JuiceManager.spawn_shockwave(parent, origin + aim * 64.0, 28.0, 3.5, heavy_color, 0.18)
	JuiceManager.spawn_shockwave(parent, origin + aim * 128.0, 42.0, 5.0, tipper_color, 0.24)
	JuiceManager.spawn_burst(parent, origin + aim * 128.0, aim, tipper_color, 18, 0.28, 1.35)

func play_dash_attack(parent: Node, origin: Vector2, aim: Vector2) -> void:
	if not is_instance_valid(parent):
		return
	var b = VfxNodeScript.new()
	b.setup_blink_line(origin - aim * 6.0, origin + aim * 126.0, tipper_color, 0.22)
	parent.add_child(b)
	JuiceManager.spawn_shockwave(parent, origin + aim * 120.0, 38.0, 4.5, thrust_color, 0.20)
