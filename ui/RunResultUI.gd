extends Control
class_name RunResultUI

# =============================================================================
# 《脊城》（SPINE CITY）1280×720 阵亡 / 通关结算（本局 +EP 放大提亮，累计余额压暗缩小！）
# =============================================================================

var _active: bool = false
var _is_clear: bool = false
var _title: String = ""
var _subtitle: String = ""
var _cause_or_rank: String = ""
var _kills: int = 0
var _total: int = 1
var _elapsed: float = 0.0
var _gained_ep: int = 0
var _total_ep: int = 0
var _fade: float = 0.0

func _ready() -> void:
	SpineUITheme.setup_hd_control(self, true)
	visible = false

func show_death(cause: String, kills: int, total: int, elapsed: float, gained_ep: int, total_ep: int) -> void:
	_active = true
	_is_clear = false
	_title = "生命体征中断"
	_subtitle = "临时插件与副武器已遗落  ·  进化点已保留"
	_cause_or_rank = cause
	_kills = kills
	_total = max(1, total)
	_elapsed = elapsed
	_gained_ep = gained_ep
	_total_ep = total_ep
	_fade = 0.0
	visible = true
	queue_redraw()

func show_clear(rank: String, kills: int, total: int, elapsed: float, gained_ep: int, total_ep: int) -> void:
	_active = true
	_is_clear = true
	_title = "突破赤巢封锁闸"
	_subtitle = "战利品已随身带回安全屋「老扳手」"
	_cause_or_rank = rank
	_kills = kills
	_total = max(1, total)
	_elapsed = elapsed
	_gained_ep = gained_ep
	_total_ep = total_ep
	_fade = 0.0
	visible = true
	queue_redraw()

func hide_result() -> void:
	_active = false
	visible = false

func _process(delta: float) -> void:
	if not _active:
		return
	_fade = min(1.0, _fade + delta * 4.2)
	queue_redraw()

func _draw() -> void:
	if not _active:
		return
	var font = ThemeDB.fallback_font
	if font == null:
		return

	var a = _fade
	var accent = SpineUITheme.CLEAR_GREEN if _is_clear else SpineUITheme.DANGER_RED
	var acc_a = Color(accent.r, accent.g, accent.b, a)

	# 深暗不透底幕（底层 HUD 已隐藏，画面彻底干净！）
	draw_rect(Rect2(0, 0, SpineUITheme.HD_W, SpineUITheme.HD_H), Color(0.010, 0.013, 0.022, 0.92 * a))

	var cw = 720.0
	var ch = 396.0
	var cx = (SpineUITheme.HD_W - cw) * 0.5
	var cy = (SpineUITheme.HD_H - ch) * 0.5 - (1.0 - a) * 18.0
	var card = Rect2(cx, cy, cw, ch)

	SpineUITheme.draw_chamfer_panel(self, card, Color(0.026, 0.034, 0.054, 0.98 * a), Color(accent.r, accent.g, accent.b, 0.82 * a), 18.0, 2.0, acc_a)

	# 阵亡 vs 通关差异化视觉头（阵亡画心电骤停断线，通关画双升层箭头 ▲▲）
	var hdr_r = Rect2(cx + 26.0, cy + 22.0, cw - 52.0, 58.0)
	draw_rect(hdr_r, Color(accent.r, accent.g, accent.b, 0.12 * a))
	draw_string(font, Vector2(cx + 42.0, cy + 61.0), _title, HORIZONTAL_ALIGNMENT_LEFT, 420.0, 28, acc_a)
	if not _is_clear:
		var fy = hdr_r.get_center().y + 4.0
		var fx0 = hdr_r.end.x - 210.0
		draw_polyline(PackedVector2Array([
			Vector2(fx0, fy), Vector2(fx0 + 36, fy), Vector2(fx0 + 46, fy - 18),
			Vector2(fx0 + 56, fy + 12), Vector2(fx0 + 66, fy), Vector2(hdr_r.end.x - 20, fy)
		]), Color(accent.r, accent.g, accent.b, 0.65 * a), 2.2, true)
	else:
		for k in range(2):
			var ay = hdr_r.get_center().y + 6.0 - float(k) * 11.0
			var ax = hdr_r.end.x - 46.0
			draw_polyline(PackedVector2Array([
				Vector2(ax - 12, ay + 6), Vector2(ax, ay - 5), Vector2(ax + 12, ay + 6)
			]), acc_a, 2.8, true)

	draw_string(font, Vector2(cx + 30.0, cy + 104.0), _subtitle, HORIZONTAL_ALIGNMENT_LEFT, cw - 60.0, 14, Color(SpineUITheme.TEXT_MUTED.r, SpineUITheme.TEXT_MUTED.g, SpineUITheme.TEXT_MUTED.b, a))

	# 三项简明战绩块
	var mins = int(_elapsed / 60.0)
	var secs = int(_elapsed) % 60
	var ratio = clamp(float(_kills) / float(_total), 0.0, 1.0)
	var tiles = [
		{"k": "评级" if _is_clear else "致死来源", "v": _cause_or_rank, "c": acc_a},
		{"k": "清剿进度", "v": "%d / %d" % [_kills, _total], "c": Color(SpineUITheme.TEXT_PRIMARY.r, SpineUITheme.TEXT_PRIMARY.g, SpineUITheme.TEXT_PRIMARY.b, a)},
		{"k": "用时", "v": "%02d:%02d" % [mins, secs], "c": Color(SpineUITheme.TEXT_SECONDARY.r, SpineUITheme.TEXT_SECONDARY.g, SpineUITheme.TEXT_SECONDARY.b, a)},
	]
	for ti in range(3):
		var tile_r = Rect2(cx + 28.0 + float(ti) * 226.0, cy + 124.0, 212.0, 72.0)
		SpineUITheme.draw_chamfer_panel(self, tile_r, Color(0.048, 0.062, 0.094, 0.92 * a), SpineUITheme.BORDER_DIM, 8.0, 1.1)
		draw_string(font, Vector2(tile_r.position.x + 16, tile_r.position.y + 25), tiles[ti]["k"], HORIZONTAL_ALIGNMENT_LEFT, 180, 13, Color(SpineUITheme.TEXT_MUTED.r, SpineUITheme.TEXT_MUTED.g, SpineUITheme.TEXT_MUTED.b, a))
		draw_string(font, Vector2(tile_r.position.x + 16, tile_r.position.y + 54), tiles[ti]["v"], HORIZONTAL_ALIGNMENT_LEFT, 180, 18, tiles[ti]["c"])

	# 主次彻底拉开的 EP 结算区：本局【+X EP】28号大白/绿字居中抢眼，历史余额压暗为 13号灰字附注！
	var ep_box = Rect2(cx + 28.0, cy + 216.0, cw - 56.0, 76.0)
	SpineUITheme.draw_chamfer_panel(self, ep_box, Color(0.045, 0.058, 0.088, 0.94 * a), SpineUITheme.BORDER_LIGHT, 10.0, 1.4)
	var hero_ep = ("+%d EP" % _gained_ep) if _gained_ep > 0 else "+0 EP"
	var hero_col = Color(SpineUITheme.CLEAR_GREEN.r, SpineUITheme.CLEAR_GREEN.g, SpineUITheme.CLEAR_GREEN.b, a) if _gained_ep > 0 else Color(SpineUITheme.TEXT_MUTED.r, SpineUITheme.TEXT_MUTED.g, SpineUITheme.TEXT_MUTED.b, a)
	draw_string(font, Vector2(ep_box.position.x + 24.0, ep_box.position.y + 32.0), "本局获得进化点", HORIZONTAL_ALIGNMENT_LEFT, 180.0, 14, Color(SpineUITheme.TEXT_SECONDARY.r, SpineUITheme.TEXT_SECONDARY.g, SpineUITheme.TEXT_SECONDARY.b, a))
	draw_string(font, Vector2(ep_box.position.x + 24.0, ep_box.position.y + 62.0), hero_ep, HORIZONTAL_ALIGNMENT_LEFT, 240.0, 28, hero_col)
	draw_string(font, Vector2(ep_box.end.x - 220.0, ep_box.position.y + 58.0), "（当前总余额 %d EP）" % _total_ep, HORIZONTAL_ALIGNMENT_RIGHT, 198.0, 13, Color(SpineUITheme.TEXT_MUTED.r, SpineUITheme.TEXT_MUTED.g, SpineUITheme.TEXT_MUTED.b, a))

	if not _is_clear:
		var ky = cy + ch - 60.0
		var k1w = SpineUITheme.draw_keycap(self, font, Vector2(cx + 124.0, ky), "R", SpineUITheme.INTERACT_CYAN, 15, true)
		draw_string(font, Vector2(cx + 138.0 + k1w, ky + 19.0), "立即重开", HORIZONTAL_ALIGNMENT_LEFT, 140.0, 17, Color(SpineUITheme.TEXT_PRIMARY.r, SpineUITheme.TEXT_PRIMARY.g, SpineUITheme.TEXT_PRIMARY.b, a))

		var k_int = SettingsManager.get_key_label("interact")
		var k2w = SpineUITheme.draw_keycap(self, font, Vector2(cx + 392.0, ky), k_int, SpineUITheme.INTERACT_CYAN, 15, true)
		draw_string(font, Vector2(cx + 406.0 + k2w, ky + 19.0), "回安全屋点进化树", HORIZONTAL_ALIGNMENT_LEFT, 220.0, 17, Color(SpineUITheme.TEXT_PRIMARY.r, SpineUITheme.TEXT_PRIMARY.g, SpineUITheme.TEXT_PRIMARY.b, a))
	else:
		draw_string(font, Vector2(cx, cy + ch - 34.0), "正在返航安全屋...", HORIZONTAL_ALIGNMENT_CENTER, cw, 16, acc_a)
