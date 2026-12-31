extends Node2D
class_name PixelRig3D

# =============================================================================
# 《脊城》实时 3D 骨骼 -> 2D 像素渲染模块 (SubViewport + Skeleton3D + BoneAttachment3D)
# -----------------------------------------------------------------------------
# 1) 底层在独立 96x96 SubViewport 中运行真 3D 骨骼动画（支持平滑 Blend 与 Mixamo 动捕）。
# 2) 右手骨 (R_Hand) 实时挂载 3D 武器（断刃/重锤/穿刺枪），切武器同步瞬切。
# 3) 脊柱/双肩/头部/左臂/腰部挂载 5 槽装备可视化组件，装备赛博/血肉核心或饰品时直接长在身上！
# 4) 实时输出到 Sprite2D + Dead Cells 柔和 1px 像素描边 Shader，保证所有装备与人物像素风 100% 统一。
# =============================================================================

@export var model_scene_path: String = "res://assets/models/char000/char000_mixamo.glb"
@export var viewport_res: int = 64
@export var sprite_scale: float = 0.72

var _viewport: SubViewport = null
var _sprite: Sprite2D = null
var _shader_mat: ShaderMaterial = null
var _rig_root: Node3D = null
var _model_inst: Node3D = null
var _skeleton: Skeleton3D = null
var _anim_player: AnimationPlayer = null
var _charge_light: OmniLight3D = null
var _cam_3d: Camera3D = null

var _weapon_nodes: Dictionary = {}      # "katana" / "hammer" / "spear" -> Node3D
var _slot_visuals: Dictionary = {}      # "core_cyber", "core_flesh", "gear_cyber", "gear_flesh", "trinket_*" -> Node3D
var _anim_map: Dictionary = {}          # "idle"/"run"/"jump"/"slash"/"hurt" -> actual anim name
var _current_anim: String = ""
var _facing: float = 1.0
var _slash_timer: float = 0.0
var _slash_anim: String = "slash1"
var _hurt_timer: float = 0.0
var _roll_timer: float = 0.0
var _block_timer: float = 0.0
var _anim_t: float = 0.0


func _ready() -> void:
	_build_subviewport()
	_load_character_rig()


func _build_subviewport() -> void:
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(viewport_res, viewport_res)
	_viewport.transparent_bg = true
	_viewport.own_world_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.msaa_3d = Viewport.MSAA_DISABLED
	_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	_viewport.use_taa = false
	add_child(_viewport)

	# 干净的像素化环境与三点赛博/血肉双色布光
	var env = Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.78, 0.88)
	env.ambient_light_energy = 0.85
	var we = WorldEnvironment.new()
	we.environment = env
	_viewport.add_child(we)

	var key_light = DirectionalLight3D.new()
	key_light.light_color = Color(0.86, 0.95, 1.0)
	key_light.light_energy = 1.35
	key_light.rotation_degrees = Vector3(-35.0, -35.0, 0.0)
	_viewport.add_child(key_light)

	var rim_light = DirectionalLight3D.new()
	rim_light.light_color = Color(1.0, 0.30, 0.42)
	rim_light.light_energy = 0.95
	rim_light.rotation_degrees = Vector3(-15.0, 145.0, 0.0)
	_viewport.add_child(rim_light)

	_charge_light = OmniLight3D.new()
	_charge_light.position = Vector3(0.45, 1.05, 0.55)
	_charge_light.light_color = Color(0.30, 0.95, 1.0)
	_charge_light.light_energy = 0.0
	_charge_light.omni_range = 2.4
	_viewport.add_child(_charge_light)

	_cam_3d = Camera3D.new()
	_cam_3d.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam_3d.size = 3.25
	_cam_3d.position = Vector3(0.0, 1.38, 4.5)
	_cam_3d.current = true
	_viewport.add_child(_cam_3d)

	_rig_root = Node3D.new()
	_viewport.add_child(_rig_root)

	# 2D 像素输出载体 + 柔和 1px 描边 Shader
	_sprite = Sprite2D.new()
	_sprite.texture = _viewport.get_texture()
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.scale = Vector2(sprite_scale, sprite_scale)
	_sprite.position = Vector2(0.0, -10.0)
	var sh = load("res://components/pixel_outline_3d.gdshader")
	if sh:
		_shader_mat = ShaderMaterial.new()
		_shader_mat.shader = sh
		_sprite.material = _shader_mat
	add_child(_sprite)


func _find_first_of_type(node: Node, type_name: String) -> Node:
	if node.is_class(type_name):
		return node
	for c in node.get_children():
		var found = _find_first_of_type(c, type_name)
		if found:
			return found
	return null


func _load_character_rig() -> void:
	var packed = load(model_scene_path)
	if packed == null:
		return
	_model_inst = packed.instantiate()
	_rig_root.add_child(_model_inst)

	# Tripo GLB 面向 +Z，绕 Y 旋转 62° 呈经典横版 3/4 英雄正侧面（绝不背对镜头！）
	_rig_root.rotation_degrees.y = 62.0
	# Tripo GLB 原始身高约 0.55m，放大到标准 1.80m 方便正交相机和武器比例
	_model_inst.scale = Vector3(3.0, 3.0, 3.0)

	_skeleton = _find_first_of_type(_model_inst, "Skeleton3D") as Skeleton3D
	_anim_player = _find_first_of_type(_model_inst, "AnimationPlayer") as AnimationPlayer

	if _anim_player:
		var anim_list = _anim_player.get_animation_list()
		for a_name in anim_list:
			var low = a_name.to_lower()
			var an = _anim_player.get_animation(a_name)
			_anim_map[low] = a_name
			if low in ["idle", "run", "jump", "block", "crouch"]:
				if an: an.loop_mode = Animation.LOOP_LINEAR

	if _skeleton:
		_build_bone_sockets()

	_play_anim("idle", 0.0, 1.0)


func _make_emissive_mat(albedo: Color, emission: Color, emit_energy: float = 1.6, metallic: float = 0.4) -> StandardMaterial3D:
	var m = StandardMaterial3D.new()
	m.albedo_color = albedo
	m.metallic = metallic
	m.roughness = 0.35
	if emit_energy > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = emit_energy
	return m


func _attach_socket(bone_name: String) -> BoneAttachment3D:
	if _skeleton == null or _skeleton.find_bone(bone_name) < 0:
		return null
	var ba = BoneAttachment3D.new()
	ba.bone_name = bone_name
	_skeleton.add_child(ba)
	return ba


func _add_box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi = MeshInstance3D.new()
	var bm = BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func _build_bone_sockets() -> void:
	var mat_metal = _make_emissive_mat(Color(0.22, 0.26, 0.34), Color.BLACK, 0.0, 0.85)
	var mat_cyan = _make_emissive_mat(Color(0.30, 0.95, 1.0), Color(0.22, 0.92, 1.0), 2.2, 0.5)
	var mat_flesh = _make_emissive_mat(Color(0.88, 0.14, 0.24), Color(1.0, 0.15, 0.25), 1.6, 0.1)
	var mat_bone = _make_emissive_mat(Color(0.90, 0.86, 0.80), Color(0.95, 0.35, 0.40), 0.35, 0.1)
	var mat_blade = _make_emissive_mat(Color(0.86, 0.94, 1.0), Color(0.45, 0.92, 1.0), 1.1, 0.9)

	# 1) 右手骨 (R_Hand) — 三把武器实时挂点（按 Q 瞬切！）
	var hand_ba = _attach_socket("R_Hand")
	if hand_ba:
		# 输液架断刃 (katana)
		var katana = Node3D.new()
		_add_box(katana, Vector3(0.022, 0.08, 0.022), Vector3(0, 0.02, 0), mat_metal)
		_add_box(katana, Vector3(0.016, 0.34, 0.032), Vector3(0, 0.22, 0), mat_blade)
		_add_box(katana, Vector3(0.05, 0.016, 0.05), Vector3(0, 0.06, 0), mat_cyan)
		hand_ba.add_child(katana)
		_weapon_nodes["katana"] = katana

		# 重型拆解锤 (hammer)
		var hammer = Node3D.new()
		_add_box(hammer, Vector3(0.024, 0.34, 0.024), Vector3(0, 0.16, 0), mat_metal)
		_add_box(hammer, Vector3(0.11, 0.11, 0.18), Vector3(0, 0.33, 0), mat_metal)
		_add_box(hammer, Vector3(0.12, 0.04, 0.12), Vector3(0, 0.33, 0), mat_flesh)
		hammer.visible = false
		hand_ba.add_child(hammer)
		_weapon_nodes["hammer"] = hammer

		# 脊柱穿刺枪 (spear)
		var spear = Node3D.new()
		_add_box(spear, Vector3(0.018, 0.56, 0.018), Vector3(0, 0.24, 0), mat_metal)
		_add_box(spear, Vector3(0.036, 0.14, 0.036), Vector3(0, 0.54, 0), mat_cyan)
		spear.visible = false
		hand_ba.add_child(spear)
		_weapon_nodes["spear"] = spear

	# 2) 脊柱骨 (Spine02) — 核心槽外观体现（赛博青脊柱反应炉 / 血肉猩红骨刺）
	var spine_ba = _attach_socket("Spine02")
	if spine_ba:
		var core_cyber = Node3D.new()
		_add_box(core_cyber, Vector3(0.09, 0.18, 0.05), Vector3(0, 0.02, -0.08), mat_metal)
		_add_box(core_cyber, Vector3(0.04, 0.14, 0.06), Vector3(0, 0.02, -0.095), mat_cyan)
		core_cyber.visible = false
		spine_ba.add_child(core_cyber)
		_slot_visuals["core_cyber"] = core_cyber

		var core_flesh = Node3D.new()
		_add_box(core_flesh, Vector3(0.04, 0.14, 0.10), Vector3(0.03, 0.06, -0.10), mat_flesh, Vector3(-28, 12, 0))
		_add_box(core_flesh, Vector3(0.04, 0.14, 0.10), Vector3(-0.03, 0.06, -0.10), mat_flesh, Vector3(-28, -12, 0))
		_add_box(core_flesh, Vector3(0.035, 0.12, 0.09), Vector3(0.0, -0.02, -0.10), mat_bone, Vector3(-42, 0, 0))
		core_flesh.visible = false
		spine_ba.add_child(core_flesh)
		_slot_visuals["core_flesh"] = core_flesh

	# 3) 肩骨 (L_Clavicle) — 装备槽外观体现（赛博肩甲 / 血肉骨甲）
	var sh_ba = _attach_socket("L_Clavicle")
	if sh_ba:
		var gear_cyber = Node3D.new()
		_add_box(gear_cyber, Vector3(0.11, 0.06, 0.11), Vector3(0.05, 0.03, 0.0), mat_metal)
		_add_box(gear_cyber, Vector3(0.12, 0.02, 0.06), Vector3(0.05, 0.05, 0.0), mat_cyan)
		gear_cyber.visible = false
		sh_ba.add_child(gear_cyber)
		_slot_visuals["gear_cyber"] = gear_cyber

		var gear_flesh = Node3D.new()
		_add_box(gear_flesh, Vector3(0.11, 0.08, 0.11), Vector3(0.05, 0.04, 0.0), mat_flesh, Vector3(0, 0, -18))
		_add_box(gear_flesh, Vector3(0.04, 0.10, 0.04), Vector3(0.08, 0.09, 0.0), mat_bone, Vector3(0, 0, -35))
		gear_flesh.visible = false
		sh_ba.add_child(gear_flesh)
		_slot_visuals["gear_flesh"] = gear_flesh

	# 4) 头部骨 (Head) — 饰品槽外观（赛博青目镜 / 血肉红角）
	var head_ba = _attach_socket("Head")
	if head_ba:
		var tr_cyber = Node3D.new()
		_add_box(tr_cyber, Vector3(0.11, 0.026, 0.04), Vector3(0.0, 0.03, 0.07), mat_cyan)
		tr_cyber.visible = false
		head_ba.add_child(tr_cyber)
		_slot_visuals["trinket_cyber"] = tr_cyber

		var tr_flesh = Node3D.new()
		_add_box(tr_flesh, Vector3(0.024, 0.09, 0.024), Vector3(0.045, 0.10, 0.02), mat_flesh, Vector3(15, 0, -22))
		_add_box(tr_flesh, Vector3(0.024, 0.09, 0.024), Vector3(-0.045, 0.10, 0.02), mat_flesh, Vector3(15, 0, 22))
		tr_flesh.visible = false
		head_ba.add_child(tr_flesh)
		_slot_visuals["trinket_flesh"] = tr_flesh


func set_weapon(weapon_id: String) -> void:
	for k in _weapon_nodes.keys():
		_weapon_nodes[k].visible = (k == weapon_id)


func sync_loadout(loadout: Node) -> void:
	if loadout == null:
		return
	var core_f = ""
	var gear_f = ""
	var has_tr_cyber = false
	var has_tr_flesh = false

	if "slots" in loadout and loadout.slots is Dictionary:
		for slot_key in loadout.slots.keys():
			var item_id = str(loadout.slots[slot_key])
			if item_id == "" or item_id == "native_heart":
				continue
			var data = EquipmentDB.get_item(item_id) if EquipmentDB else {}
			var fac = str(data.get("faction", ""))
			if slot_key == "core":
				core_f = fac
			elif slot_key == "gear":
				gear_f = fac
			else:
				if fac == "cyber":
					has_tr_cyber = true
				elif fac == "flesh":
					has_tr_flesh = true

	if _slot_visuals.has("core_cyber"):
		_slot_visuals["core_cyber"].visible = (core_f == "cyber")
	if _slot_visuals.has("core_flesh"):
		_slot_visuals["core_flesh"].visible = (core_f == "flesh")
	if _slot_visuals.has("gear_cyber"):
		_slot_visuals["gear_cyber"].visible = (gear_f == "cyber")
	if _slot_visuals.has("gear_flesh"):
		_slot_visuals["gear_flesh"].visible = (gear_f == "flesh")
	if _slot_visuals.has("trinket_cyber"):
		_slot_visuals["trinket_cyber"].visible = has_tr_cyber
	if _slot_visuals.has("trinket_flesh"):
		_slot_visuals["trinket_flesh"].visible = has_tr_flesh


func trigger_slash(duration: float = 0.24, combo_step: int = 1, is_heavy: bool = false) -> void:
	_slash_timer = maxf(_slash_timer, duration)
	if is_heavy and _anim_map.has("spin"):
		_slash_anim = "spin"
	elif combo_step == 2 and _anim_map.has("slash2"):
		_slash_anim = "slash2"
	elif combo_step >= 3 and _anim_map.has("slash3"):
		_slash_anim = "slash3"
	else:
		_slash_anim = "slash1" if _anim_map.has("slash1") else "slash"
	_current_anim = ""  # 允许同招式连按重播


func trigger_hurt(duration: float = 0.22) -> void:
	_hurt_timer = maxf(_hurt_timer, duration)


func trigger_roll(duration: float = 0.24) -> void:
	_roll_timer = maxf(_roll_timer, duration)


func trigger_block(duration: float = 0.26) -> void:
	_block_timer = maxf(_block_timer, duration)


func _play_anim(logical_name: String, blend: float = 0.09, speed: float = 1.0) -> void:
	if _anim_player == null or not _anim_map.has(logical_name):
		return
	var real_name = _anim_map[logical_name]
	if _current_anim != logical_name or not _anim_player.is_playing():
		_anim_player.play(real_name, blend)
		_current_anim = logical_name
	_anim_player.speed_scale = speed


func update_state(delta: float, facing: float, vel: Vector2, on_floor: bool, v_scale: Vector2, v_tilt: float, is_flashing: bool, is_phase: bool, charge_tier: int) -> void:
	_anim_t += delta
	_slash_timer = maxf(0.0, _slash_timer - delta)
	_hurt_timer = maxf(0.0, _hurt_timer - delta)
	_roll_timer = maxf(0.0, _roll_timer - delta)
	_block_timer = maxf(0.0, _block_timer - delta)

	if facing != 0.0:
		_facing = sign(facing)

	# 3D 角色平滑转向（经典 3/4 英雄正侧面）
	if _rig_root:
		var target_yaw = 62.0 if _facing >= 0.0 else -62.0
		_rig_root.rotation_degrees.y = lerpf(_rig_root.rotation_degrees.y, target_yaw, minf(1.0, delta * 24.0))
		var slash_lean = -16.0 * (_slash_timer / 0.24) if _slash_timer > 0.0 else 0.0
		_rig_root.rotation_degrees.z = slash_lean * _facing

	# 2D 载体同步压扁弹回与脚底贴地（64x64 粗像素 @ 0.72 倍 ≈ 38px 身高）
	if _sprite:
		_sprite.rotation = v_tilt
		_sprite.scale = Vector2(sprite_scale * v_scale.x, sprite_scale * v_scale.y)
		_sprite.position = Vector2(0.0, 11.0 - 15.0 * v_scale.y)

	if _shader_mat:
		_shader_mat.set_shader_parameter("flash_amount", 1.0 if is_flashing else 0.0)
		_shader_mat.set_shader_parameter("phase_amount", 1.0 if is_phase else 0.0)

	# 蓄力动态 3D 光
	if _charge_light:
		if charge_tier >= 3:
			_charge_light.light_color = Color(1.0, 0.94, 0.35)
			_charge_light.light_energy = 3.2
		elif charge_tier == 2:
			_charge_light.light_color = Color(1.0, 0.35, 0.90)
			_charge_light.light_energy = 2.4
		elif charge_tier == 1:
			_charge_light.light_color = Color(0.28, 0.95, 1.0)
			_charge_light.light_energy = 1.6
		else:
			_charge_light.light_energy = 0.0

	# 状态机驱动 Mixamo 3D 骨骼丝滑融合
	if _hurt_timer > 0.0 and _anim_map.has("hurt"):
		_play_anim("hurt", 0.04, 1.8)
	elif _block_timer > 0.0 and _anim_map.has("block"):
		_play_anim("block", 0.04, 1.6)
	elif (_roll_timer > 0.0 or is_phase) and _anim_map.has("slide"):
		_play_anim("slide", 0.05, 2.2)
	elif _slash_timer > 0.0 and _anim_map.has(_slash_anim):
		_play_anim(_slash_anim, 0.05, 2.8)
	elif not on_floor and _anim_map.has("jump"):
		_play_anim("jump", 0.07, 1.2)
	elif abs(vel.x) > 25.0 and _anim_map.has("run"):
		_play_anim("run", 0.08, clampf(abs(vel.x) / 165.0, 1.0, 1.9))
	else:
		_play_anim("idle", 0.10, 1.0)
