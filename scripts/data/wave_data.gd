class_name WaveData
extends Resource
## One wave: several spawn groups, plus arena hazards present during the wave.

@export var title: String = ""
## Difficulty tier (1-3). Run fights pick waves by tier from how deep the stop is.
@export_range(1, 3) var tier: int = 1
@export var groups: Array[SpawnGroup] = []

@export_group("Hazards")
@export var rocks: int = 0
@export var storms: int = 0
