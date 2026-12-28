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
