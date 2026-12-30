class_name BossBar
extends Control
## Boss bar for a boss that is torn apart: one block per part, a wider gap between armor
## stages. A block drains as its part loses hull and stays empty once it is gone. While the boss is
## open a white line runs under every part a dash can still hit. The thin gold bar below is the
## strain: full, and the boss buckles.

const GAP := 4.0
const STAGE_GAP := 18.0

var _parts: Array = []
var _stage: int = 0
var _targets: Array[bool] = []
var _is_shielded: bool = false
var _strain: float = 0.0


func show_parts(parts: Array, stage: int, targets: Array[bool], is_shielded: bool, strain: float) -> void:
	_strain = strain
	_is_shielded = is_shielded
	_targets = targets
	_parts = parts
	_stage = stage
	queue_redraw()


func _draw() -> void:
	if _strain > 0.0:
		draw_rect(Rect2(0.0, size.y + 11.0, size.x, 4.0), Color(0.05, 0.08, 0.12, 0.75))
		draw_rect(Rect2(0.0, size.y + 11.0, size.x * _strain, 4.0), UiKit.GOLD if _strain < 1.0 else Color.WHITE)
	var units := 0.0
	var gaps := STAGE_GAP * (_parts.size() - 1)
	for s: Array in _parts:
		units += float(s.size())
		gaps += GAP * (s.size() - 1)
	var unit := (size.x - gaps) / maxf(units, 1.0)
	var x := 0.0
	for k in _parts.size():
		var s: Array = _parts[k]
		for j in s.size():
			var share: float = s[j]
			var box := Rect2(x, 0.0, unit, size.y)
			if k == _stage and j < _targets.size() and _targets[j]:
				draw_rect(Rect2(x, size.y + 4.0, unit, 5.0), Color(0.85, 1.0, 1.0))
			draw_rect(box, Color(0.05, 0.08, 0.12, 0.75))
			if share > 0.0:
				var fill := (BossEscort.TINT if _is_shielded else Color(1.0, 0.45, 0.3)) if k == _stage else Color(0.55, 0.42, 0.45)
				draw_rect(Rect2(x, 0.0, unit * share, size.y), fill)
			draw_rect(box, Color(1, 1, 1, 0.3 if share > 0.0 else 0.12), false, 1.0)
			x += unit + GAP
		x += STAGE_GAP - GAP
