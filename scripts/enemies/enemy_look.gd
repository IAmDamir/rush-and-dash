class_name EnemyLook
extends EnemyPart
## How an enemy ship shows what happens to it: the special state on its hull, a flash when hit,
## smoke when crippled.

const SMOKE_GAP := 0.22

## The special state shown on the ship and around it, see StateLook.
var state: StringName = &""
var hull_material: StandardMaterial3D = null

var _smoke_wait: float = 0.0


func spawn_in() -> void:
	ship.visual.scale = Vector3.ONE * 0.05
	var tw := ship.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_property(ship.visual, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func update() -> void:
	ship.marks.show_brand()
	var now := ship.current_look()
	if now != state:
		state = now
		StateLook.apply(ship.visual, now)


func smoke(delta: float) -> void:
	_smoke_wait -= delta
	if _smoke_wait <= 0.0:
		_smoke_wait = SMOKE_GAP
		Fx.burst(ship, ship.global_position, Color(1.0, 0.45, 0.15), 3, 3.5, 0.16)


func flash(color: Color = Color.WHITE, energy: float = 3.0) -> void:
	MeshKit.flash(hull_material, ship, color, energy, 0.15, Tween.TWEEN_PROCESS_PHYSICS)


## A burning wreck.
func set_alight() -> void:
	if hull_material == null:
		return
	hull_material.emission_enabled = true
	hull_material.emission = Color(1.0, 0.45, 0.15)
	hull_material.emission_energy_multiplier = 2.0


func fall() -> void:
	var tw := ship.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).set_parallel(true)
	tw.tween_property(ship, "global_position:y", -14.0, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(ship.visual, "rotation:x", randf_range(-1.2, 1.2), 0.9)
	tw.tween_property(ship.visual, "scale", Vector3.ONE * 0.5, 0.9)
	tw.chain().tween_callback(func() -> void:
		Fx.burst(ship, ship.global_position, Color(0.9, 0.9, 1.0), 16, 8.0, 0.3)
		ship.queue_free())
