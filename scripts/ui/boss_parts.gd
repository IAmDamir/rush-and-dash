class_name BossParts
extends Control
## Boss bar for a boss that is torn apart: one block per part, a wider gap between armor
## stages. A block drains as its part loses hull and stays empty once it is gone.

const GAP := 4.0
const STAGE_GAP := 18.0
const CORE_WIDTH := 2.4   ## a stage with a single part is one long block

var _parts: Array = []
var _stage: int = 0


func show_parts(parts: Array, stage: int) -> void:
	_parts = parts
	_stage = stage
	queue_redraw()


func _draw() -> void:
	var units := 0.0
	var gaps := STAGE_GAP * (_parts.size() - 1)
	for s: Array in _parts:
		units += CORE_WIDTH if s.size() == 1 else float(s.size())
		gaps += GAP * (s.size() - 1)
	var unit := (size.x - gaps) / maxf(units, 1.0)
	var x := 0.0
	for k in _parts.size():
		var s: Array = _parts[k]
		var w := unit * (CORE_WIDTH if s.size() == 1 else 1.0)
		for share: float in s:
			var box := Rect2(x, 0.0, w, size.y)
			draw_rect(box, Color(0.05, 0.08, 0.12, 0.75))
			if share > 0.0:
				var fill := Color(1.0, 0.45, 0.3) if k == _stage else Color(0.55, 0.42, 0.45)
				draw_rect(Rect2(x, 0.0, w * share, size.y), fill)
			draw_rect(box, Color(1, 1, 1, 0.3 if share > 0.0 else 0.12), false, 1.0)
			x += w + GAP
		x += STAGE_GAP - GAP
