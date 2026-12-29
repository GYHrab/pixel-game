extends Node2D

# 自动化连招演示录制脚本（加载真实 Sandbox 场景，用真实按键驱动角色打出完整连招）
const SandboxScene = preload("res://scenes/Sandbox.tscn")

var _sb: Node2D = null
var _player: CharacterBody2D = null
var _t: float = 0.0
var _step: int = 0
var _step_t: float = 0.0
var _label: Label = null

func _ready() -> void:
	_sb = SandboxScene.instantiate()
	add_child(_sb)
	_player = _sb.get_node("Player")
	# 录屏演示时隐藏右下/右侧 DevPanel，保持画面干净
	var dev = _sb.get_node_or_null("HUD/DevPanel")
	if dev:
		dev.visible = false

	var hud = _sb.get_node("HUD")
	_label = Label.new()
	_label.position = Vector2(14, 326)
	_label.add_theme_font_size_override("font_size", 11)
	_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.35))
	hud.add_child(_label)
	_set_caption("【演示开始】双武器沙盒 · 准备接入目标")

func _set_caption(txt: String) -> void:
	if _label:
		_label.text = txt

func _release_all() -> void:
	for act in ["move_left", "move_right", "aim_up", "aim_down", "jump", "dash", "attack", "parry", "skill", "switch_weapon"]:
		if Input.is_action_pressed(act):
			Input.action_release(act)

func _nearest_enemy() -> Node2D:
	var best: Node2D = null
	var best_d: float = 99999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(e) or not e.visible:
			continue
		var d = e.global_position.distance_to(_player.global_position)
		if d < best_d:
			best_d = d
			best = e
	return best

func _face_enemy(e: Node2D) -> void:
	Input.action_release("move_left")
	Input.action_release("move_right")
	if e.global_position.x > _player.global_position.x + 8.0:
		Input.action_press("move_right")
	elif e.global_position.x < _player.global_position.x - 8.0:
		Input.action_press("move_left")

func _physics_process(delta: float) -> void:
	_t += delta
	_step_t += delta
	var e = _nearest_enemy()

	match _step:
		0:
			# 1. 接近第一个激进刀手
			_set_caption("① 接近目标：8 方向升龙挑飞起手 (W + J)")
			if e != null:
				_face_enemy(e)
				if abs(e.global_position.x - _player.global_position.x) <= 46.0 and abs(e.global_position.y - _player.global_position.y) <= 30.0:
					_next_step()
			else:
				Input.action_press("move_right")
			if _step_t > 1.6:
				_next_step()
		1:
			# 2. W + J 升龙挑飞！
			_release_all()
			Input.action_press("aim_up")
			if _step_t < 0.08:
				Input.action_press("attack")
			else:
				Input.action_release("attack")
			if _step_t >= 0.22:
				_next_step()
		2:
			# 3. 免费追空高跳 (Space)
			_set_caption("② 免费追空高跳 (Space) 贴脸浮空连击")
			_release_all()
			if _step_t < 0.12:
				Input.action_press("jump")
			if e != null:
				_face_enemy(e)
			if _step_t >= 0.30:
				_next_step()
		3:
			# 4. 空中平 A 连砍托住浮空怪
			_release_all()
			if e != null:
				_face_enemy(e)
			if (_step_t >= 0.02 and _step_t < 0.08) or (_step_t >= 0.26 and _step_t < 0.32):
				Input.action_press("attack")
			if _step_t >= 0.45:
				_next_step()
		4:
			# 5. 空中 Q 瞬切重锤 · 陨星垂直砸地！
			_set_caption("③ 空中瞬切重锤：陨星砸地 (Q)!")
			_release_all()
			if _step_t < 0.08:
				Input.action_press("switch_weapon")
			if _step_t >= 0.72:
				_next_step()
		5:
			# 6. 冲刺重锤突刺找持盾防暴兵
			_set_caption("④ 冲刺突刺 (Shift + J) 破盾重击")
			_release_all()
			if e != null:
				_face_enemy(e)
				if _step_t >= 0.18 and _step_t < 0.26:
					Input.action_press("dash")
				if _step_t >= 0.34 and _step_t < 0.42:
					Input.action_press("attack")
			else:
				Input.action_press("move_right")
			if _step_t >= 0.95:
				_next_step()
		6:
			# 7. 长按 J 蓄力重击爆发！
			_set_caption("⑤ 长按 J 三段蓄力重击破盾爆发")
			_release_all()
			if e != null and _step_t < 0.15:
				_face_enemy(e)
			Input.action_press("attack")
			if _step_t >= 1.25:
				Input.action_release("attack")
				_next_step()
		7:
			# 8. 切回断刃 + 居合拉回斩 + 8 方向本能瞬移斩
			_set_caption("⑥ Q 瞬切居合拉回斩 -> I 键 8 方向瞬移斩")
			_release_all()
			Input.action_press("move_right")
			if _step_t >= 0.12 and _step_t < 0.18:
				Input.action_press("switch_weapon")
			if _step_t >= 0.55 and _step_t < 0.62:
				Input.action_press("aim_up")
				Input.action_press("skill")
			if _step_t >= 1.25:
				_next_step()
		8:
			# 9. 冲刺跳 + 斜上冲刺收尾
			_set_caption("⑦ 8 方向斜上冲刺 + 空中 S+J 下劈收尾")
			_release_all()
			if _step_t < 0.12:
				Input.action_press("move_right")
				Input.action_press("jump")
			elif _step_t >= 0.26 and _step_t < 0.34:
				Input.action_press("move_right")
				Input.action_press("aim_up")
				Input.action_press("dash")
			elif _step_t >= 0.62 and _step_t < 0.70:
				Input.action_press("aim_down")
				Input.action_press("attack")
			if _step_t >= 1.25:
				_next_step()
		_:
			_release_all()
			_set_caption("【演示结束】按 F2 进沙盒亲自搓招")

func _next_step() -> void:
	_release_all()
	_step += 1
	_step_t = 0.0

func _exit_tree() -> void:
	_release_all()
