class_name WaveSet
extends Resource
## An ordered list of waves. After the last wave, the waves from `loop_from` onward
## repeat with more enemies. (Health stays the same so one-dash kills stay one-dash.)

@export var waves: Array[WaveData] = []
@export var loop_from: int = 0
@export var loop_count_bonus: float = 0.25   ## +25% enemies per group, per loop


func get_wave(index: int) -> WaveData:
	if index < waves.size():
		return waves[index]
	var loop_len := waves.size() - loop_from
	return waves[loop_from + (index - waves.size()) % loop_len]


func count_multiplier(index: int) -> float:
	if index < waves.size():
		return 1.0
	var loop_len := waves.size() - loop_from
	var loops := 1 + (index - waves.size()) / loop_len
	return 1.0 + loop_count_bonus * loops
