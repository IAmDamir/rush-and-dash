class_name EnemyPart
extends Node
## One job of an enemy ship. The parts are children of the base scene enemy.tscn, and the ship calls
## them in a fixed order (see Enemy._physics_process), so none runs on its own.

@onready var ship: Enemy = get_parent() as Enemy
