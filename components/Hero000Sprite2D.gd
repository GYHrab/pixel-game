extends Node2D
class_name Hero000Sprite2D

# =============================================================================
# 《脊城》000号 Dead Cells 级 1:1 原生像素全武器差异化状态机 v2 (Hero000Sprite2D)
# -----------------------------------------------------------------------------
# - 53 套原生像素逐帧序列（136x84 单帧，scale = 1.0，36px 站立身高，0.0px 转身偏移）
# - 三武器 (katana / hammer / spear) 全动作独立分轨：
#   idle_<w>, run_<w>, jump_<w>(4帧按纵向速度实时驱动!), fall_<w>(3帧), land_<w>(2帧),
#   crouch_<w>, dash_<w>, parry_<w>, slash_1/2/3, up_slash, down_pogo, charge_hold, 技能/大招专属帧
# - 精准对齐 WeaponDB 各武器攻速（重锤 0.42/0.50/0.60s 沉重砸地、长枪 0.24/0.24/0.36s 极速贯刺！）
# =============================================================================

const MANIFEST_PATH: String = "res://assets/sprites/hero000_dc/manifest.json"
const SPRITE_DIR: String = "res://assets/sprites/hero000_dc/"
const GHOST_SHADER_PATH: String = "res://assets/shaders/hero_ghost.gdshader"

signal active_frame(anim_name: String, frame_idx: int)

var cell_w: int = 136
var cell_h: int = 84
var pivot_x: float = 58.0
var ground_y: float = 72.0
var base_scale: float = 1.0

var _sprite: AnimatedSprite2D = null
var _ghost_shader: Shader = null
var _facing: float = 1.0
var _cur_weapon: String = "katana"
var _anim_active: Dictionary = {}
var _anim_total: Dictionary = {}
var _desired_speed: float = 1.0

var _override_anim: String = ""
var _override_timer: float = 0.0

var _attack_anim: String = ""
var _attack_timer: float = 0.0

var _parry_timer: float = 0.0
var _dash_timer: float = 0.0
var _hurt_timer: float = 0.0
var _double_jump_timer: float = 0.0
var _land_timer: float = 0.0
var _fidget_timer: float = 0.0

class _PixelGhost extends Sprite2D:
	var life: float = 0.0
	var max_life: float = 0.2
	var base_col: Color = Color(0.22, 0.95, 1.0, 0.78)
	var mat: ShaderMaterial = null

	func _process(delta: float) -> void:
		life -= delta
		if life <= 0.0:
			queue_free()
			return
		var t: float = clampf(life / maxf(0.01, max_life), 0.0, 1.0)
		if mat:
			var c := base_col
			c.a = base_col.a * pow(t, 1.25)
			mat.set_shader_parameter("ghost_color", c)
		else:
			modulate.a = base_col.a * t

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if ResourceLoader.exists(GHOST_SHADER_PATH):
		_ghost_shader = load(GHOST_SHADER_PATH) as Shader

	_sprite = AnimatedSprite2D.new()
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.centered = true
	_sprite.sprite_frames = _load_manifest_frames()
	_sprite.offset = Vector2(float(cell_w) * 0.5 - pivot_x, float(cell_h) * 0.5 - ground_y)
	_sprite.position = Vector2(0.0, 11.0)
	_sprite.frame_changed.connect(_on_sprite_frame_changed)
	add_child(_sprite)
	_play_anim("idle_katana", true)

func _process(_delta: float) -> void:
	# 局部顿帧：只冻结主角动作帧（speed_scale=0），不冻结全局时间与 VFX 序列帧。
	if _sprite == null:
		return
	if JuiceManager.is_in_hitstop():
		_sprite.speed_scale = 0.0
	elif _sprite.speed_scale == 0.0:
		_sprite.speed_scale = _desired_speed

func _on_sprite_frame_changed() -> void:
	if _sprite == null:
		return
	var anim: String = String(_sprite.animation)
	var af: int = int(_anim_active.get(anim, -1))
	if af >= 0 and _sprite.frame == af and not JuiceManager.is_in_hitstop():
		emit_signal("active_frame", anim, af)

func _load_texture_safe(res_path: String) -> Texture2D:
	if ResourceLoader.exists(res_path):
		var tex = load(res_path)
		if tex is Texture2D:
			return tex
	var abs_p: String = ProjectSettings.globalize_path(res_path)
	var img := Image.new()
	if img.load(abs_p) == OK:
		return ImageTexture.create_from_image(img)
	return null

func _load_manifest_frames() -> SpriteFrames:
	var sf := SpriteFrames.new()
	if sf.has_animation("default"):
		sf.remove_animation("default")

	var abs_manifest: String = ProjectSettings.globalize_path(MANIFEST_PATH)
	var raw_json: String = ""
	if FileAccess.file_exists(MANIFEST_PATH):
		raw_json = FileAccess.get_file_as_string(MANIFEST_PATH)
	elif FileAccess.file_exists(abs_manifest):
		raw_json = FileAccess.get_file_as_string(abs_manifest)

	if raw_json == "":
		return sf

	var parsed = JSON.parse_string(raw_json)
	if not (parsed is Dictionary):
		return sf

	cell_w = int(parsed.get("cell_w", 136))
	cell_h = int(parsed.get("cell_h", 84))
	pivot_x = float(parsed.get("pivot_x", 58.0))
	ground_y = float(parsed.get("ground_y", 72.0))

	var anims: Dictionary = parsed.get("anims", {})
	for anim_name in anims.keys():
		var spec: Dictionary = anims[anim_name]
		var strip_tex: Texture2D = _load_texture_safe(SPRITE_DIR + str(spec.get("file", anim_name + ".png")))
		if strip_tex == null:
			continue
		sf.add_animation(anim_name)
		var durs: Array = spec.get("durations", [])
		if durs.size() > 0:
			# 非均匀毫秒时序：动画 speed=1.0，逐帧用 durations(ms) 设每帧独立时长
			sf.set_animation_speed(anim_name, 1.0)
		else:
			sf.set_animation_speed(anim_name, float(spec.get("fps", 14.0)))
		sf.set_animation_loop(anim_name, bool(spec.get("loop", false)))
		var count: int = int(spec.get("frames", 1))
		for i in range(count):
			var atlas := AtlasTexture.new()
			atlas.atlas = strip_tex
			atlas.region = Rect2(float(i * cell_w), 0.0, float(cell_w), float(cell_h))
			if durs.size() > 0:
				var ms: float = float(durs[i]) if i < durs.size() else 50.0
				# Godot 4.8：帧时长通过 add_frame(anim, texture, duration_sec) 写入
				sf.add_frame(anim_name, atlas, maxf(0.001, ms / 1000.0))
			else:
				sf.add_frame(anim_name, atlas)
		_anim_active[anim_name] = int(spec.get("active_frame", -1))
		var total_ms: float = 0.0
		for d in durs:
			total_ms += float(d)
		_anim_total[anim_name] = total_ms / 1000.0 if total_ms > 0.0 else float(count) / maxf(float(spec.get("fps", 14.0)), 0.1)
	return sf

func _safe_w(wid: String) -> String:
	return wid if (wid == "katana" or wid == "hammer" or wid == "spear") else "katana"

func _play_anim(anim_name: String, force_restart: bool = false, speed_scale: float = 1.0) -> void:
	if _sprite == null or _sprite.sprite_frames == null:
		return
	if not _sprite.sprite_frames.has_animation(anim_name):
		return
	_desired_speed = speed_scale
	_sprite.speed_scale = 0.0 if JuiceManager.is_in_hitstop() else speed_scale
	if force_restart or _sprite.animation != anim_name:
		_sprite.play(anim_name)
		if force_restart:
			_sprite.frame = 0

func play_override(anim_name: String, duration: float, force_restart: bool = true) -> void:
	_override_anim = anim_name
	_override_timer = maxf(_override_timer, duration)
	_play_anim(anim_name, force_restart, 1.0)

func trigger_attack(weapon_id: String, combo_step: int, aim: Vector2, on_floor: bool, is_heavy: bool = false, duration: float = 0.22) -> void:
	var w := _safe_w(weapon_id)
	_cur_weapon = w
	var chosen := w + "_slash_1"
	if aim.y < -0.55:
		chosen = w + "_up_slash"
	elif not on_floor and aim.y > 0.55:
		chosen = w + "_down_pogo"
	else:
		if is_heavy or combo_step >= 3:
			chosen = w + "_slash_3"
		elif combo_step == 2:
			chosen = w + "_slash_2"
		else:
			chosen = w + "_slash_1"

	# 按武器真实攻速对齐动作播放时长（重锤不再半路切回待机！）
	var min_dur := 0.20
	if w == "hammer":
		min_dur = 0.38 if combo_step == 1 else (0.44 if combo_step == 2 else 0.52)
	elif w == "spear":
		min_dur = 0.24 if combo_step < 3 else 0.34
	else:
		min_dur = 0.19 if combo_step < 3 else 0.25

	_attack_anim = chosen
	# 8~10 帧完整动作时长（含前摇 / Active / 过冲 / 收招）全部播完
	_attack_timer = maxf(duration, maxf(min_dur, float(_anim_total.get(chosen, min_dur))))
	_land_timer = 0.0
	_play_anim(chosen, true, 1.0)

func trigger_charge_release(weapon_id: String, tier: int, _aim: Vector2) -> void:
	var w := _safe_w(weapon_id)
	_cur_weapon = w
	var chosen := "katana_charge_release"
	var dur := 0.28
	if w == "hammer":
		chosen = "hammer_quake_slam" if tier >= 2 else "hammer_slash_3"
		dur = 0.42
	elif w == "spear":
		chosen = "spear_slash_3"
		dur = 0.34
	_attack_anim = chosen
	_attack_timer = dur
	_land_timer = 0.0
	_play_anim(chosen, true, 1.0)

func trigger_jump(is_double: bool) -> void:
	_land_timer = 0.0
	if is_double:
		_double_jump_timer = 0.24
		_play_anim("double_jump", true, 1.0)
	else:
		_double_jump_timer = 0.0
		_play_anim("jump_" + _cur_weapon, true, 1.0)

func trigger_land(impact_speed: float) -> void:
	if impact_speed >= 160.0 and _attack_timer <= 0.0 and _override_timer <= 0.0:
		_land_timer = 0.11
		_play_anim("land_" + _cur_weapon, true, 1.0)

func trigger_dash(duration: float = 0.18) -> void:
	_dash_timer = maxf(_dash_timer, duration)
	if _attack_timer <= 0.0 and _override_timer <= 0.0:
		_play_anim("dash_" + _cur_weapon, true, 1.0)

func trigger_parry(duration: float = 0.24) -> void:
	_parry_timer = maxf(_parry_timer, duration)
	_attack_timer = 0.0
	_play_anim("parry_" + _cur_weapon, true, 1.0)

func trigger_hurt(duration: float = 0.22) -> void:
	_hurt_timer = maxf(_hurt_timer, duration)
	_attack_timer = 0.0
	_play_anim("hurt", true, 1.0)

func spawn_ghost(world_parent: Node, world_pos: Vector2, col: Color, duration: float = 0.22) -> void:
	if _sprite == null or _sprite.sprite_frames == null or not is_instance_valid(world_parent):
		return
	var anim_now: StringName = _sprite.animation
	if not _sprite.sprite_frames.has_animation(anim_now):
		return
	var frame_cnt: int = _sprite.sprite_frames.get_frame_count(anim_now)
	if frame_cnt <= 0:
		return
	var tex: Texture2D = _sprite.sprite_frames.get_frame_texture(anim_now, clampi(_sprite.frame, 0, frame_cnt - 1))
	if tex == null:
		return

	var g := _PixelGhost.new()
	g.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	g.centered = true
	g.texture = tex
	g.offset = _sprite.offset
	g.global_position = world_pos + Vector2(0.0, 11.0)
	g.scale = _sprite.scale
	g.rotation = _sprite.rotation
	g.z_index = -1
	g.max_life = maxf(0.06, duration)
	g.life = g.max_life
	g.base_col = Color(col.r, col.g, col.b, clampf(col.a * 0.80, 0.38, 0.88))
	if _ghost_shader != null:
		var sm := ShaderMaterial.new()
		sm.shader = _ghost_shader
		sm.set_shader_parameter("ghost_color", g.base_col)
		g.material = sm
		g.mat = sm
	else:
		g.modulate = g.base_col
	world_parent.add_child(g)

func update_state(
	delta: float,
	weapon_id: String,
	facing_dir: float,
	vel: Vector2,
	on_floor: bool,
	on_wall_only: bool,
	is_crouching: bool,
	has_rope: bool,
	is_charging: bool,
	charge_tier: int,
	is_meteor_slam: bool,
	v_scale: Vector2,
	v_tilt: float,
	is_hurt_flash: bool,
	is_phase: bool
) -> void:
	if _sprite == null:
		return

	var w := _safe_w(weapon_id)
	_cur_weapon = w

	_override_timer = maxf(0.0, _override_timer - delta)
	_attack_timer = maxf(0.0, _attack_timer - delta)
	_parry_timer = maxf(0.0, _parry_timer - delta)
	_dash_timer = maxf(0.0, _dash_timer - delta)
	_hurt_timer = maxf(0.0, _hurt_timer - delta)
	_double_jump_timer = maxf(0.0, _double_jump_timer - delta)
	_land_timer = maxf(0.0, _land_timer - delta)

	if absf(facing_dir) > 0.01:
		_facing = -1.0 if facing_dir < 0.0 else 1.0

	var sx: float = lerpf(1.0, v_scale.x, 0.45) * base_scale
	var sy: float = lerpf(1.0, v_scale.y, 0.45) * base_scale
	_sprite.scale = Vector2(_facing * sx, sy)
	_sprite.rotation = v_tilt * 0.72
	_sprite.position = Vector2(0.0, 11.0)

	if is_phase:
		_sprite.modulate = Color(0.72, 0.45, 1.0, 0.56)
	elif is_hurt_flash:
		_sprite.modulate = Color(1.55, 0.45, 0.50, 1.0)
	elif is_charging and charge_tier >= 3:
		var pulse3: float = 0.5 + 0.5 * sin(float(Time.get_ticks_msec()) * 0.025)
		_sprite.modulate = Color(1.18 + pulse3 * 0.28, 1.12 + pulse3 * 0.22, 0.65, 1.0)
	elif is_charging and charge_tier == 2:
		_sprite.modulate = Color(1.25, 0.72, 1.18, 1.0)
	elif is_charging and charge_tier == 1:
		_sprite.modulate = Color(0.76, 1.24, 1.32, 1.0)
	else:
		_sprite.modulate = Color.WHITE

	if _override_timer > 0.0 and _override_anim != "":
		_fidget_timer = 0.0
		_play_anim(_override_anim, false, 1.0)
		return

	if is_meteor_slam:
		_fidget_timer = 0.0
		_play_anim("hammer_meteor", false, 1.0)
		return

	if _hurt_timer > 0.0:
		_fidget_timer = 0.0
		_play_anim("hurt", false, 1.0)
		return

	if _parry_timer > 0.0:
		_fidget_timer = 0.0
		_play_anim("parry_" + w, false, 1.0)
		return

	if is_charging:
		_fidget_timer = 0.0
		_play_anim(w + "_charge_hold", false, 1.0 + float(charge_tier) * 0.25)
		return

	if _attack_timer > 0.0 and _attack_anim != "":
		_fidget_timer = 0.0
		_play_anim(_attack_anim, false, 1.0)
		return

	if _dash_timer > 0.0:
		_fidget_timer = 0.0
		_play_anim("dash_" + w, false, 1.0)
		return

	if has_rope:
		_fidget_timer = 0.0
		_play_anim("rope_swing", false, 1.0)
		return

	if not on_floor:
		_fidget_timer = 0.0
		if on_wall_only and vel.y > 15.0:
			_play_anim("wall_slide", false, 1.0)
		elif _double_jump_timer > 0.0:
			_play_anim("double_jump", false, 1.0)
		elif vel.y < 70.0:
			# 6 帧按纵向速度实时映射的丝滑跳跃弧线：
			# F0 压缩蓄力 -> F1 蹬伸 -> F2 收膝 -> F3 顶点悬停 -> F4 翻身 -> F5 转落
			var j_anim := "jump_" + w
			if _sprite.sprite_frames.has_animation(j_anim):
				if _sprite.animation != j_anim:
					_sprite.animation = j_anim
				_sprite.pause()
				var jf := 0
				if vel.y < -260.0:
					jf = 0
				elif vel.y < -185.0:
					jf = 1
				elif vel.y < -105.0:
					jf = 2
				elif vel.y < -25.0:
					jf = 3
				elif vel.y < 40.0:
					jf = 4
				else:
					jf = 5
				_sprite.frame = clampi(jf, 0, _sprite.sprite_frames.get_frame_count(j_anim) - 1)
		else:
			_play_anim("fall_" + w, false, 1.0)
		return

	if is_crouching:
		_fidget_timer = 0.0
		_play_anim("crouch_" + w, false, 1.0)
		return

	if _land_timer > 0.0 and absf(vel.x) < 90.0:
		_fidget_timer = 0.0
		_play_anim("land_" + w, false, 1.0)
		return

	if absf(vel.x) > 22.0:
		_fidget_timer = 0.0
		var run_spd: float = clampf(absf(vel.x) / 185.0, 0.85, 1.55)
		_play_anim("run_" + w, false, run_spd)
		return

	# 静止待机（仅持断刃时每 5.5 秒自然低头查看黄腕带；锤/枪保持各自霸气专属待机！）
	if w == "katana":
		_fidget_timer += delta
		if _sprite.animation == &"idle_check" and _sprite.is_playing():
			return
		if _fidget_timer >= 5.5 and _sprite.sprite_frames.has_animation("idle_check"):
			_fidget_timer = 0.0
			_play_anim("idle_check", true, 1.0)
			return
	else:
		_fidget_timer = 0.0
	_play_anim("idle_" + w, false, 1.0)
