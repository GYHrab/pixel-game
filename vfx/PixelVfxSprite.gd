extends Node2D
class_name PixelVfxSprite

# =============================================================================
# 《脊城》像素序列帧特效播放器 (PixelVfxSprite)
# -----------------------------------------------------------------------------
# 读取 res://assets/vfx/pixel_vfx/manifest.json 与真实像素逐帧 PNG 精灵表，
# 使用 AnimatedSprite2D + SpriteFrames.set_frame_duration() 播放每帧毫米时长，
# TEXTURE_FILTER_NEAREST + 像素发光着色器，不再使用代码多边形拼色块。
# - 帧时长在 PNG 表 manifest 内（非等速 FPS）
# - 以真实时间驱动（顿帧 / 子弹时间期间特效依然全速爆发，对应局部顿帧）
# - 播放完自动 queue_free
# =============================================================================

const VFX_DIR: String = "res://assets/vfx/pixel_vfx/"
const MANIFEST_PATH: String = VFX_DIR + "manifest.json"
const GLOW_SHADER_PATH: String = "res://assets/shaders/pixel_vfx_glow.gdshader"

static var _manifest_cache: Dictionary = {}
static var _frames_cache: Dictionary = {}
static var _meta_cache: Dictionary = {}
static var _shader_cache: Shader = null

var effect_name: String = ""
var _sprite: AnimatedSprite2D = null
var _glow_mat: ShaderMaterial = null
var _speed_mult: float = 1.0
var _glow_breath: float = 0.0
var _loop_mode: bool = false

# ---------------------------------------------------------------------------
# 静态查询
# ---------------------------------------------------------------------------
static func _load_manifest() -> Dictionary:
	if not _manifest_cache.is_empty():
		return _manifest_cache
	if not FileAccess.file_exists(MANIFEST_PATH):
		return {}
	var raw: String = FileAccess.get_file_as_string(MANIFEST_PATH)
	var parsed = JSON.parse_string(raw)
	if parsed is Dictionary:
		_manifest_cache = parsed
	return _manifest_cache

static func get_effect_meta(effect: String) -> Dictionary:
	var m := _load_manifest()
	var effects: Dictionary = m.get("effects", {})
	if effects.has(effect):
		return effects[effect]
	return {}

static func has_effect(effect: String) -> bool:
	return not get_effect_meta(effect).is_empty()

static func get_effect_size(effect: String) -> Vector2:
	var meta := get_effect_meta(effect)
	return Vector2(float(meta.get("cell_w", 0)), float(meta.get("cell_h", 0)))

static func get_total_duration(effect: String) -> float:
	var meta := get_effect_meta(effect)
	var total: float = 0.0
	for d in meta.get("durations", []):
		total += float(d) / 1000.0
	return maxf(total, 0.01)

static func get_texture(effect: String) -> Texture2D:
	var meta := get_effect_meta(effect)
	if meta.is_empty():
		return null
	var path: String = VFX_DIR + str(meta.get("file", ""))
	if ResourceLoader.exists(path):
		var res = load(path)
		if res is Texture2D:
			return res
	return null

static func _build_frames(effect: String) -> SpriteFrames:
	if _frames_cache.has(effect):
		return _frames_cache[effect]
	var meta := get_effect_meta(effect)
	if meta.is_empty():
		return null
	var tex: Texture2D = get_texture(effect)
	if tex == null:
		return null
	var sf := SpriteFrames.new()
	if sf.has_animation("default"):
		sf.remove_animation("default")
	sf.add_animation("vfx")
	sf.set_animation_loop("vfx", false)
	sf.set_animation_speed("vfx", 1.0)
	var fw: float = float(meta.get("cell_w", 1))
	var fh: float = float(meta.get("cell_h", 1))
	var count: int = int(meta.get("frames", 1))
	var durs: Array = meta.get("durations", [])
	for i in range(count):
		var atlas := AtlasTexture.new()
		atlas.atlas = tex
		atlas.region = Rect2(float(i) * fw, 0.0, fw, fh)
		atlas.filter_clip = true
		var ms: float = float(durs[i]) if i < durs.size() else 50.0
		# Godot 4.8：帧时长通过 add_frame(anim, texture, duration_sec) 写入（等价于逐帧独立时长）
		sf.add_frame("vfx", atlas, maxf(0.001, ms / 1000.0))
	_frames_cache[effect] = sf
	_meta_cache[effect] = meta
	return sf

# ---------------------------------------------------------------------------
# 静态播放入口
# ---------------------------------------------------------------------------
static func play(parent: Node, effect: String, pos: Vector2, rotation: float = 0.0,
		flip_h: bool = false, scale_f = 1.0, tint: Color = Color.WHITE,
		speed: float = 1.0, glow: float = 0.65, glow_breath: float = 0.0,
		z: int = 8, loop: bool = false) -> PixelVfxSprite:
	if not is_instance_valid(parent) or not has_effect(effect):
		return null
	var inst := PixelVfxSprite.new()
	inst.effect_name = effect
	inst._speed_mult = maxf(0.05, speed)
	inst._glow_breath = glow_breath
	inst._loop_mode = loop
	inst.setup_custom(rotation, flip_h, scale_f, tint, glow, z)
	parent.add_child(inst)
	inst.global_position = pos
	inst._start_playback()
	return inst

static func play_at_world(parent: Node, effect: String, world_pos: Vector2, rotation: float = 0.0,
		flip_h: bool = false, scale_f = 1.0, tint: Color = Color.WHITE,
		speed: float = 1.0, glow: float = 0.65, glow_breath: float = 0.0,
		z: int = 8) -> PixelVfxSprite:
	return play(parent, effect, world_pos, rotation, flip_h, scale_f, tint, speed, glow, glow_breath, z)

func setup_custom(rot: float, flip_h: bool, scale_f, tint: Color, glow: float, z: int) -> void:
	rotation = rot
	if scale_f is Vector2:
		var sv: Vector2 = scale_f
		scale = Vector2(-sv.x if flip_h else sv.x, sv.y)
	else:
		var s: float = float(scale_f)
		scale = Vector2(-s if flip_h else s, s)
	z_index = z
	_configure_material(tint, glow)

func _configure_material(tint: Color, glow: float) -> void:
	if _shader_cache == null and ResourceLoader.exists(GLOW_SHADER_PATH):
		_shader_cache = load(GLOW_SHADER_PATH) as Shader
	if _shader_cache != null:
		_glow_mat = ShaderMaterial.new()
		_glow_mat.shader = _shader_cache
		_glow_mat.set_shader_parameter("tint", tint)
		_glow_mat.set_shader_parameter("glow_strength", glow)
		_glow_mat.set_shader_parameter("glow_breath", _glow_breath)
		material = _glow_mat
	else:
		modulate = tint

func _start_playback() -> void:
	if effect_name == "" or _sprite != null:
		return
	var sf := _build_frames(effect_name)
	if sf == null:
		queue_free()
		return
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite = AnimatedSprite2D.new()
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.centered = true
	_sprite.sprite_frames = sf
	_sprite.animation = &"vfx"
	_sprite.speed_scale = _speed_mult / maxf(Engine.time_scale, 0.01)
	if not _sprite.animation_finished.is_connected(_on_finished):
		_sprite.animation_finished.connect(_on_finished)
	add_child(_sprite)
	# 非循环的瞬发特效永远指向最后一帧（单帧辅助件循环则由 loop 参数控制）
	if _loop_mode:
		sf.set_animation_loop("vfx", true)
	_sprite.play(&"vfx")
	_sprite.frame = 0

func _on_finished() -> void:
	if _loop_mode:
		_sprite.play(&"vfx")
		return
	queue_free()

func _process(_delta: float) -> void:
	# 以真实时间推进：局部顿帧 / 慢放期间像素特效不卡顿
	if _sprite != null:
		_sprite.speed_scale = _speed_mult / maxf(Engine.time_scale, 0.01)
	if _glow_mat != null and _glow_breath > 0.0:
		_glow_mat.set_shader_parameter("glow_breath", _glow_breath)

func get_sprite() -> AnimatedSprite2D:
	return _sprite

func set_frame(idx: int) -> void:
	if _sprite != null:
		_sprite.frame = clampi(idx, 0, _sprite.sprite_frames.get_frame_count(&"vfx") - 1)
