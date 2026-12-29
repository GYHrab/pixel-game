extends Node2D
class_name EquipChest

signal opened(chest: Node2D)

var is_opened: bool = false
var chest_size: Vector2 = Vector2(22, 16)

func _ready() -> void:
	add_to_group("chests")
	z_index = 3
	queue_redraw()

func can_open(player_pos: Vector2) -> bool:
	return (not is_opened) and global_position.distance_to(player_pos) <= 44.0

func mark_opened() -> void:
	is_opened = true
	JuiceManager.spawn_burst(get_parent(), global_position, Vector2.UP, Color(1.0, 0.85, 0.25), 14, 0.28, 1.1)
	JuiceManager.play_charge_ready_sfx(2)
	emit_signal("opened", self)
	queue_redraw()

func _process(_delta: float) -> void:
	if not is_opened:
		queue_redraw()

func _draw() -> void:
	var r = Rect2(-chest_size * 0.5, chest_size)
	if is_opened:
		draw_rect(r, Color(0.14, 0.14, 0.18, 0.7))
		draw_rect(r, Color(0.35, 0.38, 0.44, 0.6), false, 1.2)
		return
	var pulse = 0.65 + 0.35 * sin(Time.get_ticks_msec() * 0.007)
	draw_rect(r, Color(0.22, 0.18, 0.30, 0.95))
	draw_rect(Rect2(r.position.x, -2, r.size.x, 4), Color(1.0, 0.82, 0.25, pulse))
	draw_rect(r, Color(1.0, 0.86, 0.3, pulse), false, 1.8)
	var font = ThemeDB.fallback_font
	if font:
		draw_string(font, Vector2(-22, -13), "插件箱 [E]", HORIZONTAL_ALIGNMENT_CENTER, -1, 8, Color(1.0, 0.9, 0.38, pulse))
