class_name GroundMark
extends Node3D
## Makes a trap part of the world: the ground around it and the sky below change as long as it is
## there. A trap puts one on itself and turns up its heat when something happens. EnvLighting
## hands all of them to the shaders, see world.gdshaderinc for what each kind does.

enum Kind { VENT, JET, STORM, WEB }

const GROUP := "ground_marks"
const EASE := 2.2              ## how fast a mark comes and goes, per second

var kind: Kind = Kind.VENT
var radius: float = 3.0        ## JET: half the width of the lane. WEB: half its length
var dir: Vector3 = Vector3.FORWARD
var heat: float = 1.0          ## 0 = quiet, 1 = normal, above = something is going on
var amount: float = 0.0
var _is_leaving: bool = false


static func put_on(trap: Node3D, what: Kind, how_wide: float, along: Vector3 = Vector3.FORWARD) -> GroundMark:
	var mark := GroundMark.new()
	mark.kind = what
	mark.radius = how_wide
	mark.dir = along
	trap.add_child(mark)
	return mark


func _ready() -> void:
	add_to_group(GROUP)


func _process(delta: float) -> void:
	amount = move_toward(amount, 0.0 if _is_leaving else 1.0, delta * EASE)


func leave() -> void:
	_is_leaving = true
