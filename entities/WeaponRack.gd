extends Node2D
class_name WeaponRack

# 大楼内可拾取的工业武器架（按 E 拾取第 2 把武器解锁 Q 键双武器秒切！）
@export var weapon_id: String = "hammer"
var is_taken: bool = false

func _ready() -> void:
	add_to_group("weapon_racks")
	z_index = 3
	if RunState.has_weapon(weapon_id):
		is_taken = true
	queue_redraw()

func can_take(player_pos: Vector2) -> bool:
	return (not is_taken) and global_position.distance_to(player_pos) <= 44.0

func mark_taken() -> void:
	is_taken = true
	JuiceManager.spawn_burst(get_parent(), global_position, Vector2.UP, Color(1.0, 0.6, 0.2), 18, 0.32, 1.2)
	JuiceManager.play_parry_sfx(true)
	queue_redraw()

func _process(_delta: float) -> void:
	if not is_taken:
		queue_redraw()

func _draw() -> void:
	var w = WeaponDB.get_weapon(weapon_id)
	var col: Color = w.get("blade_color", Color(1.0, 0.6, 0.2))
	if is_taken:
		draw_rect(Rect2(-12, -2, 24, 4), Color(0.22, 0.24, 0.28, 0.7))
		return
	var pulse = 0.65 + 0.35 * sin(Time.get_ticks_msec() * 0.008)
	# 武器底座 + 悬空微浮的拆解锤轮廓
	var bob = sin(Time.get_ticks_msec() * 0.005) * 3.0
	draw_rect(Rect2(-14, 4, 28, 4), Color(0.32, 0.36, 0.42))
	if weapon_id == "spear":
		draw_line(Vector2(-15, -4 + bob), Vector2(10, -20 + bob), Color(0.75, 0.82, 0.88), 2.0)
		draw_colored_polygon(PackedVector2Array([
			Vector2(18, -25 + bob),
			Vector2(11, -15 + bob),
			Vector2(6, -19 + bob),
			Vector2(9, -24 + bob)
		]), col)
	elif weapon_id == "katana":
		draw_line(Vector2(-12, -4 + bob), Vector2(12, -20 + bob), col, 2.2)
		draw_line(Vector2(-6, -5 + bob), Vector2(-3, -11 + bob), Color(1.0, 0.88, 0.40), 2.0)
	else:
		draw_line(Vector2(-10, -6 + bob), Vector2(8, -16 + bob), Color(0.75, 0.8, 0.85), 2.5)
		draw_rect(Rect2(3, -24 + bob, 12, 14), col)
		draw_rect(Rect2(3, -24 + bob, 12, 14), Color(1.0, 0.92, 0.5, pulse), false, 1.5)
	var font = ThemeDB.fallback_font
	if font:
		SpineUITheme.draw_world_label(self, font, Vector2(0, -30 + bob), "%s [E]" % w.get("name", "武器"), 8, Color(1.0, 0.82, 0.38, pulse), true)
