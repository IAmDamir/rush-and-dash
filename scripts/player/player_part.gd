class_name PlayerPart
extends Node
## One job of the player's ship. The parts are children of the Player node in player.tscn, and the
## ship calls them in a fixed order (see Player._physics_process), so none runs on its own.

@onready var player: Player = get_parent() as Player
