class_name Bullseye
extends Trial
## Perfect hits in a row on gunboats that shoot back.

const NEEDS := [5, 5, 6]       ## by sector
const TARGET := "res://data/enemies/gunboat.tres"

var _targets: ShipFeed
var _was_dashing: bool = false
var _full: int = 0             ## the player's counter when the dash began


func _set_up() -> void:
	need = by_sector(NEEDS)
	time = by_sector([25.0, 25.0, 28.0])


func _begin() -> void:
	_targets = ShipFeed.new(arena.spawner, [TARGET], by_sector([3, 3, 4]))


func _tick(delta: float) -> void:
	_targets.tick(delta)
	if player.is_dashing and not _was_dashing:
		_full = int(player.stats.full_hits)
	elif _was_dashing and not player.is_dashing:
		var hits := int(player.stats.full_hits) - _full
		if hits > 0:
			gain(hits)
		else:
			_start_over("Missed" if player.hits.is_empty() else "Weak hit")
	_was_dashing = player.is_dashing


func _was_hit() -> void:
	_start_over("Hit")


func _start_over(why: String) -> void:
	count = 0
	spoil(why)
