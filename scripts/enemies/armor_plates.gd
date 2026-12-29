class_name ArmorPlates
extends EnemyPart
## Armor that breaks off layer by layer, so every dash on a tanky ship shows progress. The hull is
## split into (layers + 1) equal segments; a layer goes each time health drops below the next one.

var _layers: Array = []        ## Array of Array[Node3D], outermost first
var _total: int = 0


## A layer made of the given plate meshes (children of the visual).
func add_layer(plates: Array) -> void:
	_layers.append(plates)
	_total = _layers.size()


func update() -> void:
	if _total == 0:
		return
	var segment := ship.max_health / float(_total + 1)
	var keep := maxi(ceili(ship.health / segment - 0.001) - 1, 0)
	while _layers.size() > keep:
		break_off(_layers.pop_front())


## Meshes fly off the hull and shrink away.
func break_off(plates: Array) -> void:
	Sound.play(&"crash", ship.global_position, 0.0, 0.8)
	Game.shake(0.25)
	for p: Node3D in plates:
		if is_instance_valid(p):
			_throw_off(p)
	Fx.flash(ship, ship.global_position, Color(1.0, 0.8, 0.5), 4.0, 8.0, 0.3)


func _throw_off(plate: Node3D) -> void:
	var xform := plate.global_transform
	plate.get_parent().remove_child(plate)
	get_tree().current_scene.add_child(plate)
	StateLook.apply(plate, &"")
	plate.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	plate.global_transform = xform
	var out := Geo.to(ship.global_position, xform.origin)
	out = out.normalized() if out.length() > 0.01 else Vector3.RIGHT
	var turn := Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6))
	var tw := plate.create_tween().set_parallel(true)
	tw.tween_property(plate, "global_position", xform.origin + out * 4.5 + Vector3.UP * 1.5, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(plate, "rotation", plate.rotation + turn, 0.55)
	tw.tween_property(plate, "scale", Vector3.ONE * 0.05, 0.25).set_delay(0.35)
	tw.chain().tween_callback(plate.queue_free)
	Fx.burst(ship, xform.origin, Color(1.0, 0.8, 0.45), 12, 10.0, 0.16)
