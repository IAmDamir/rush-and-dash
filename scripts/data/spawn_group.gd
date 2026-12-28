class_name SpawnGroup
extends Resource
## A group of identical enemies within a wave.

enum Formation { SCATTERED, CLUSTER, EDGE }

@export var enemy: EnemyData
@export var count: int = 1
@export var formation: Formation = Formation.SCATTERED
## Seconds after the wave starts before this group appears.
@export var delay: float = 0.0
