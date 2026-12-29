class_name EnemyData
extends Resource
## Stats for one enemy type. Stored as .tres files in data/enemies/ so new variants
## can be made (or generated) without touching code.

@export var id: StringName = &""
@export var display_name: String = ""
@export var scene: PackedScene
@export_multiline var description: String = ""

@export_group("Stats")
@export var max_health: float = 50.0
## The most its hull grows along the route. 1 = never: what kills it once kills it all run.
@export var hull_growth: float = 1.0
@export var mass: float = 2.0
@export var knockback_resistance: float = 1.0
@export var contact_damage: float = 12.0
@export var collision_damage_per_speed: float = 1.8

@export_group("Waves")
## Cost of one ship when building waves from a difficulty budget.
@export var threat: int = 1

@export_group("Type-specific")
## Any other exported property of the enemy script, by name (e.g. {"move_speed": 7.0}).
@export var overrides: Dictionary = {}


func apply_to(enemy: Enemy) -> void:
	enemy.max_health = max_health
	enemy.hull_growth = hull_growth
	enemy.mass = mass
	enemy.knockback_resistance = knockback_resistance
	enemy.contact_damage = contact_damage
	enemy.throwing.crash_damage_per_speed = collision_damage_per_speed
	for key: Variant in overrides:
		var prop := StringName(str(key))
		if prop in enemy:
			enemy.set(prop, overrides[key])
		else:
			push_warning("EnemyData %s: '%s' is not a property of %s" % [id, prop, enemy.name])
