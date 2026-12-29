class_name BossComponent
extends Node
## One job of a boss that is taken apart. The components are children of the base scene boss.tscn,
## and TornBoss calls them in a fixed order, so none runs on its own.

@onready var boss: TornBoss = get_parent() as TornBoss
