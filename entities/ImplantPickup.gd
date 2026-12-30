extends Node2D
class_name ImplantPickup

# 局内实体散落插件胶囊（无弹窗、不打断战斗节奏！按 E 直接收入背包，带到改装台/安全屋插装）
@export var item_id: String = "cyber_chest"

var is_collected: bool = false
var _base_y: float = 0.0

func _ready() -> void:
	add_to_group("implant_pickups")
	z_index = 3
	_base_y = position.y
	if RunState.stash_items.has(item_id) or RunState.equipped_slots.has(item_id):
		is_collected = true
		visible = false
	queue_redraw()

func can_collect(player_pos: Vector2) -> bool:
	return (not is_collected) and global_position.distance_to(player_pos) <= 44.0

func collect() -> Dictionary:
	if is_collected:
		return {}
	is_collected = true
	visible = false
	var data = EquipmentDB.get_item(item_id)
	RunState.add_to_stash(item_id, true)
	var col = Color(0.28, 0.95, 1.0) if data.get("faction", "") == "cyber" else Color(1.0, 0.32, 0.48)
	JuiceManager.spawn_burst(get_parent(), global_position, Vector2.UP, col, 14, 0.28, 1.1)
	JuiceManager.play_charge_ready_sfx(1)
	return data

func _process(_delta: float) -> void:
	if not is_collected:
		queue_redraw()

func _draw() -> void:
	if is_collected:
		return
	var data = EquipmentDB.get_item(item_id)
	var is_cyber = data.get("faction", "cyber") == "cyber"
	var col = Color(0.28, 0.95, 1.0) if is_cyber else Color(1.0, 0.32, 0.48)
	var bob = sin(Time.get_ticks_msec() * 0.006) * 2.5

	# 极细竖直光柱（不喧宾夺主）
	draw_rect(Rect2(-2, -26 + bob, 4, 26), Color(col.r, col.g, col.b, 0.16))
	# 实体插件胶囊核心
	draw_rect(Rect2(-5, -8 + bob, 10, 10), Color(0.10, 0.12, 0.16, 0.96))
	draw_rect(Rect2(-5, -8 + bob, 10, 10), col, false, 1.5)
	draw_rect(Rect2(-2, -5 + bob, 4, 4), col)
	# 底座暗影
	draw_rect(Rect2(-7, 4, 14, 2), Color(col.r, col.g, col.b, 0.35))
