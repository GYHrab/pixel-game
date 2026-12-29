extends Node
class_name WeaponVfxBase

# 武器特效统一基类：所有武器特效继承此类即可无缝插拔，无需改动 CombatComponent
func play_swing(_parent: Node, _origin: Vector2, _aim: Vector2, _combo_step: int) -> void:
	pass

func play_hit(_parent: Node, _hit_pos: Vector2, _aim: Vector2, _combo_step: int, _is_kill: bool) -> void:
	pass

func play_charge_release(_parent: Node, _origin: Vector2, _aim: Vector2, _tier: int, _is_perfect: bool) -> void:
	pass

func play_pause_combo(_parent: Node, _origin: Vector2, _aim: Vector2) -> void:
	pass

func play_switch_entry(_parent: Node, _origin: Vector2, _aim: Vector2, _is_air: bool) -> void:
	pass

func play_dash_attack(_parent: Node, _origin: Vector2, _aim: Vector2) -> void:
	pass
