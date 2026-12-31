extends Node2D
class_name SuitAgentSprite2D

# =============================================================================
# 《脊城》纯 2D《武士零》风格像素精灵控制器（基于单张设定图生成的 72×48 帧表）
# -----------------------------------------------------------------------------
# - 10 组离散高张力像素动画：idle / run / jump / fall / dash / slash_1..3 / parry / hurt
# - 最近邻锐利像素渲染（TEXTURE_FILTER_NEAREST），零模糊、精准贴地（y=+11）
# - 叠加 6 节点 Verlet 程序化飘带（发带/领带尾迹），跑跳冲刺自带凌厉动态弧线
# =============================================================================

const FRAME_W: int = 72
const FRAME_H: int = 48
const CHAR_PIVOT_X: float = 28.0
const CHAR_GROUND_Y: float = 44.0

const ANIM_SPECS: Dictionary = {
	"idle":    {"path": "res://assets/sprites/suit_agent/idle.png",    "frames": 4, "fps": 6.0,  "loop": true},
	"run":     {"path": "res://assets/sprites/suit_agent/run.png",     "frames": 6, "fps": 14.0, "loop": true},
	"jump":    {"path": "res://assets/sprites/suit_agent/jump.png",    "frames": 2, "fps": 10.0, "loop": false},
	"fall":    {"path": "res://assets/sprites/suit_agent/fall.png",    "frames": 2, "fps": 10.0, "loop": true},
	"dash":    {"path": "res://assets/sprites/suit_agent/dash.png",    "frames": 2, "fps": 16.0, "loop": true},
	"slash_1": {"path": "res://assets/sprites/suit_agent/slash_1.png", "frames": 3, "fps": 18.0, "loop": false},
	"slash_2": {"path": "res://assets/sprites/suit_agent/slash_2.png", "frames": 3, "fps": 18.0, "loop": false},
	"slash_3": {"path": "res://assets/sprites/suit_agent/slash_3.png", "frames": 3, "fps": 16.0, "loop": false},
	"parry":   {"path": "res://assets/sprites/suit_agent/parry.png",   "frames": 2, "fps": 14.0, "loop": false},
	"hurt":    {"path": "res://assets/sprites/suit_agent/hurt.png",    "frames": 1, "fps": 10.0, "loop": false},
}

var sprite_scale: float = 0.88
var _sprite: AnimatedSprite2D = null
var _facing: float = 1.0

var _slash_timer: float = 0.0
var _slash_anim: String = "slash_1"
var _dash_timer: float = 0.0
var _parry_timer: float = 0.0
var _hurt_timer: float = 0.0
var _afterimage_cd: float = 0.0

# 6 节点 Verlet 程序化飘带（紧系在脑后丸子头处，纯 2D 像素增帅神器！）
const RIBBON_NODES: int = 6
const RIBBON_SEG_LEN: float = 3.2
var _ribbon_pts: Array[Vector2] = []
var _ribbon_prev: Array[Vector2] = []
var _ribbon_init: bool = false

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite = AnimatedSprite2D.new()
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.centered = true
	# 将 72×48 画布中的人物水平中心 (28) 与脚底 (44) 精准对齐到节点脚底 (0, +11)
	_sprite.offset = Vector2(float(FRAME_W) * 0.5 - CHAR_PIVOT_X, float(FRAME_H) * 0.5 - CHAR_GROUND_Y)
	_sprite.position = Vector2(0.0, 11.0)
	_sprite.sprite_frames = _build_sprite_frames()
	add_child(_sprite)
	_sprite.play("idle")

func _load_strip_texture(res_path: String) -> Texture2D:
	if ResourceLoader.exists(res_path):
		var loaded = load(res_path)
		if loaded is Texture2D:
			return loaded
	var abs_path: String = ProjectSettings.globalize_path(res_path)
	var img := Image.new()
	if img.load(abs_path) == OK:
		return ImageTexture.create_from_image(img)
	return null

func _build_sprite_frames() -> SpriteFrames:
	var sf := SpriteFrames.new()
	if sf.has_animation("default"):
		sf.remove_animation("default")
	for anim_name in ANIM_SPECS.keys():
		var spec: Dictionary = ANIM_SPECS[anim_name]
		sf.add_animation(anim_name)
		sf.set_animation_speed(anim_name, float(spec["fps"]))
		sf.set_animation_loop(anim_name, bool(spec["loop"]))
		var strip: Texture2D = _load_strip_texture(str(spec["path"]))
		if strip == null:
			continue
		var count: int = int(spec["frames"])
		for i in range(count):
			var atlas := AtlasTexture.new()
			atlas.atlas = strip
			atlas.region = Rect2(float(i * FRAME_W), 0.0, float(FRAME_W), float(FRAME_H))
			sf.add_frame(anim_name, atlas)
	return sf

func trigger_slash(duration: float, combo_step: int, is_heavy: bool = false) -> void:
	_slash_timer = maxf(duration, 0.18)
	if is_heavy or combo_step >= 3:
		_slash_anim = "slash_3"
	elif combo_step == 2:
		_slash_anim = "slash_2"
	else:
		_slash_anim = "slash_1"
	if _sprite:
		_sprite.play(_slash_anim)
		_sprite.frame = 0

func trigger_dash(duration: float = 0.22) -> void:
	_dash_timer = maxf(_dash_timer, duration)
	if _sprite:
		_sprite.play("dash")
		_sprite.frame = 0

func trigger_parry(duration: float = 0.24) -> void:
	_parry_timer = maxf(_parry_timer, duration)
	if _sprite:
		_sprite.play("parry")
		_sprite.frame = 0

func trigger_hurt(duration: float = 0.18) -> void:
	_hurt_timer = maxf(_hurt_timer, duration)
	if _sprite:
		_sprite.play("hurt")
		_sprite.frame = 0

func update_state(
	delta: float,
	facing: float,
	vel: Vector2,
	on_floor: bool,
	visual_scale: Vector2,
	visual_tilt: float,
	is_flashing: bool,
	is_phase_evading: bool,
	charge_tier: int
) -> void:
	if _sprite == null:
		return
	if absf(facing) > 0.1:
		_facing = signf(facing)

	_slash_timer = maxf(0.0, _slash_timer - delta)
	_dash_timer = maxf(0.0, _dash_timer - delta)
	_parry_timer = maxf(0.0, _parry_timer - delta)
	_hurt_timer = maxf(0.0, _hurt_timer - delta)
	_afterimage_cd = maxf(0.0, _afterimage_cd - delta)

	# 1. 动作优先级状态机（受击 > 挥砍 > 弹反 > 冲刺 > 空中 > 疾跑 > 待机）
	var target_anim: String = "idle"
	if _hurt_timer > 0.0:
		target_anim = "hurt"
	elif _slash_timer > 0.0:
		target_anim = _slash_anim
	elif _parry_timer > 0.0:
		target_anim = "parry"
	elif _dash_timer > 0.0 or is_phase_evading:
		target_anim = "dash"
	elif not on_floor:
		target_anim = "jump" if vel.y < 15.0 else "fall"
	elif absf(vel.x) > 22.0:
		target_anim = "run"
	else:
		target_anim = "idle"

	if _sprite.animation != target_anim:
		_sprite.play(target_anim)

	# 2. 朝向镜像 + 挤压拉伸形变（继承 Player.gd 打击感缩放）
	var sx: float = sprite_scale * clampf(visual_scale.x, 0.72, 1.38)
	var sy: float = sprite_scale * clampf(visual_scale.y, 0.72, 1.38)
	_sprite.scale = Vector2(sx * _facing, sy)
	_sprite.rotation = visual_tilt * 0.45

	# 3. 配色反馈：受击纯白闪 / 瞬身紫透 / 蓄力阶段微亮边
	if is_flashing:
		_sprite.modulate = Color(2.2, 1.6, 1.6, 1.0)
	elif is_phase_evading:
		_sprite.modulate = Color(0.68, 0.46, 1.25, 0.56)
	elif charge_tier >= 3:
		_sprite.modulate = Color(1.25, 1.18, 0.85, 1.0)
	elif charge_tier >= 1:
		_sprite.modulate = Color(0.88, 1.12, 1.22, 1.0)
	else:
		_sprite.modulate = Color(1.0, 1.0, 1.0, 1.0)

	# 4. 冲刺 / 重斩高光残影拖尾（复刻《武士零》青/红鬼影）
	if (_dash_timer > 0.0 or _slash_timer > 0.10) and _afterimage_cd <= 0.0:
		_afterimage_cd = 0.036
		var ghost_col := Color(1.0, 0.28, 0.42, 0.55) if _slash_anim == "slash_3" and _slash_timer > 0.0 else Color(0.28, 0.90, 1.0, 0.52)
		_spawn_sprite_afterimage(ghost_col)

	# 5. 更新 6 节点 Verlet 程序化飘带
	_update_ribbon(delta, vel)
	queue_redraw()

func _spawn_sprite_afterimage(tint: Color) -> void:
	if _sprite == null or _sprite.sprite_frames == null:
		return
	var host = get_parent()
	if host == null or host.get_parent() == null:
		return
	var tex: Texture2D = _sprite.sprite_frames.get_frame_texture(_sprite.animation, _sprite.frame)
	if tex == null:
		return
	var ghost := Sprite2D.new()
	ghost.texture = tex
	ghost.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ghost.centered = true
	ghost.offset = _sprite.offset
	ghost.global_position = _sprite.global_position
	ghost.scale = _sprite.scale
	ghost.rotation = _sprite.rotation
	ghost.modulate = tint
	ghost.z_index = -1
	host.get_parent().add_child(ghost)
	var tw := ghost.create_tween()
	tw.tween_property(ghost, "modulate:a", 0.0, 0.16)
	tw.tween_callback(ghost.queue_free)

func _update_ribbon(delta: float, vel: Vector2) -> void:
	var anchor_local := Vector2(-_facing * 4.5, -18.5)
	var anchor_world: Vector2 = to_global(anchor_local)
	if not _ribbon_init:
		_ribbon_pts.clear()
		_ribbon_prev.clear()
		for i in range(RIBBON_NODES):
			var p: Vector2 = anchor_world + Vector2(-_facing * float(i) * RIBBON_SEG_LEN, float(i) * 0.6)
			_ribbon_pts.append(p)
			_ribbon_prev.append(p)
		_ribbon_init = true
		return

	_ribbon_pts[0] = anchor_world
	_ribbon_prev[0] = anchor_world
	var wind := Vector2(-_facing * (48.0 + absf(vel.x) * 0.35), 95.0 - vel.y * 0.08)
	var dt: float = minf(delta, 0.033)
	for i in range(1, RIBBON_NODES):
		var cur: Vector2 = _ribbon_pts[i]
		var prev: Vector2 = _ribbon_prev[i]
		var v: Vector2 = (cur - prev) * 0.84
		_ribbon_prev[i] = cur
		var wave: float = sin(float(Time.get_ticks_msec()) * 0.014 + float(i) * 0.9) * 18.0
		_ribbon_pts[i] = cur + v + (wind + Vector2(0.0, wave)) * dt * dt * 16.0

	for _iter in range(3):
		_ribbon_pts[0] = anchor_world
		for i in range(1, RIBBON_NODES):
			var diff: Vector2 = _ribbon_pts[i] - _ribbon_pts[i - 1]
			var dist: float = diff.length()
			if dist > 0.001:
				_ribbon_pts[i] = _ribbon_pts[i - 1] + diff * (RIBBON_SEG_LEN / dist)

func _draw() -> void:
	if not _ribbon_init or _ribbon_pts.size() < 2:
		return
	# 细长深绯红/暗青领带尾迹（纯像素点段，随速度拉出《武士零》标志残风感）
	var local_pts := PackedVector2Array()
	for wp in _ribbon_pts:
		local_pts.append(to_local(wp).round())
	var col_main := Color(0.95, 0.18, 0.32, 0.88) if (_slash_anim == "slash_3" and _slash_timer > 0.0) else Color(0.86, 0.16, 0.28, 0.84)
	draw_polyline(local_pts, Color(0.04, 0.05, 0.08, 0.85), 3.0, false)
	draw_polyline(local_pts, col_main, 1.5, false)
