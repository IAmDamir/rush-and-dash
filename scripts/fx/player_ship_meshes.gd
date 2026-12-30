class_name PlayerShipMeshes
extends RefCounted
## The hulls of the ships in the Hangar. All of them stay inside the same wedge, so what can be hit
## looks alike, and all are paler than the bosses they come from. Forward is -Z.

const LENGTH := 4.2
const WIDTH := 2.7
const HEIGHT := 0.7
const TAIL := 3                ## cars behind the Wyrm
const TAIL_START := 1.95       ## the first of them, behind the middle of the ship
const TAIL_GAP := 0.8


## Puts the ship under `parent` and returns its hull. The Wyrm's cars are extra children, "Car0" first.
static func build(parent: Node3D, id: StringName, length: float = LENGTH, width: float = WIDTH, height: float = HEIGHT) -> MeshInstance3D:
	match id:
		&"mirror":
			return ShipMeshes._ship(parent, "hangar mirror %s" % length, _mirror.bind(length, width, height))
		&"furnace":
			return ShipMeshes._ship(parent, "hangar furnace %s" % length, _furnace.bind(length, width, height))
		&"wyrm":
			var hull := ShipMeshes._ship(parent, "hangar wyrm %s" % length, _wyrm.bind(length, width, height))
			for i in TAIL:
				var car := Node3D.new()
				car.name = "Car%d" % i
				car.position.z = TAIL_START + TAIL_GAP * i
				parent.add_child(car)
				ShipMeshes._ship(car, "hangar wyrm car %d" % i, _car.bind(1.0 - 0.2 * i, i == TAIL - 1))
			return hull
	return ShipMeshes.build_player_ship(parent, length, width, height)


static func _wedge(to: Node3D, size: Vector3, at: Vector3, mat: Material, inset: float = 0.75, yaw: float = 0.0) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = ShipMeshes.wedge_mesh(size.x, size.y, size.z, inset)
	mi.position = at
	mi.rotation.y = yaw
	mi.material_override = mat
	to.add_child(mi)


static func _engines(to: Node3D, length: float, width: float, height: float, mat: Material) -> void:
	for x: float in [-0.3, 0.0, 0.3]:
		MeshKit.box(to, Vector3(width * 0.16, height * 0.45, 0.12), Vector3(x * width, 0.0, length * 0.38 + 0.04), mat)


## Two halves with a line of light between them: each is the reflection of the other.
static func _mirror(to: Node3D, length: float, width: float, height: float) -> void:
	var pale := MeshKit.solid(Color(0.84, 0.76, 0.9))
	var dark := MeshKit.solid(Color(0.36, 0.22, 0.46))
	var glow := MeshKit.glow(Color(1.0, 0.55, 0.92), 2.2)
	_wedge(to, Vector3(length, width, height * 0.6), Vector3(0.0, -0.1, 0.0), dark)
	for side: float in [-1.0, 1.0]:
		_wedge(to, Vector3(length * 0.92, width * 0.42, height), Vector3(side * width * 0.225, 0.08, 0.1), pale, 0.7, side * 0.16)
		var gem := MeshInstance3D.new()
		var prism := PrismMesh.new()
		prism.size = Vector3(0.36, 0.95, 0.36)
		gem.mesh = prism
		gem.position = Vector3(side * width * 0.24, height * 0.8, length * 0.2)
		gem.rotation = Vector3(-0.9, 0.0, 0.0)
		gem.material_override = glow
		to.add_child(gem)
	MeshKit.box(to, Vector3(0.13, height * 0.9, length * 0.78), Vector3(0.0, 0.14, -length * 0.06), glow)
	_engines(to, length, width, height, glow)


## A boiler between armor plates, with stacks at the stern. Its core is a lamp of its own, which
## PlayerLook makes brighter.
static func _furnace(to: Node3D, length: float, width: float, height: float) -> void:
	var brass := MeshKit.solid(Color(0.8, 0.66, 0.48))
	var dark := MeshKit.solid(Color(0.3, 0.25, 0.25))
	var glow := MeshKit.glow(Color(1.0, 0.5, 0.18), 2.0)
	_wedge(to, Vector3(length, width, height), Vector3.ZERO, brass)
	MeshKit.cylinder(to, 0.62, 0.72, height * 0.9, Vector3(0.0, height * 0.5, length * 0.13), dark, 10)
	for i in 6:
		var a := TAU * (i + 0.5) / 6.0
		var rib := MeshKit.box(to, Vector3(0.34, 0.3, 0.16), Vector3(sin(a) * 0.66, height * 0.95, length * 0.13 + cos(a) * 0.66), brass)
		rib.rotation.y = a + PI * 0.5
	for side: float in [-1.0, 1.0]:
		MeshKit.cylinder(to, 0.15, 0.19, 0.95, Vector3(side * width * 0.33, height * 0.75, length * 0.28), dark, 8)
		MeshKit.cylinder(to, 0.1, 0.1, 0.08, Vector3(side * width * 0.33, height * 0.75 + 0.5, length * 0.28), glow, 8)
	for k in 3:
		MeshKit.box(to, Vector3(0.24 + 0.2 * k, 0.1, 0.13), Vector3(0.0, height * 0.52, -length * (0.36 - 0.09 * k)), glow)
	_engines(to, length, width, height, glow)


## Two jaws with horns, scales on the back.
static func _wyrm(to: Node3D, length: float, width: float, height: float) -> void:
	var bone := MeshKit.solid(Color(0.76, 0.74, 0.58))
	var dark := MeshKit.solid(Color(0.26, 0.3, 0.22))
	var glow := MeshKit.glow(Color(0.75, 1.0, 0.35), 1.8)
	_wedge(to, Vector3(length, width, height * 0.7), Vector3(0.0, -0.08, 0.0), dark)
	for side: float in [-1.0, 1.0]:
		_wedge(to, Vector3(length * 0.6, width * 0.32, height * 0.95), Vector3(side * width * 0.13, 0.06, -length * 0.2), bone, 0.8, side * 0.1)
		var horn := MeshKit.box(to, Vector3(0.17, 0.18, 1.25), Vector3(side * width * 0.32, height * 0.55, length * 0.14), bone)
		horn.rotation.y = side * 0.42
		MeshKit.box(to, Vector3(0.2, 0.16, 0.26), Vector3(side * width * 0.13, height * 0.58, -length * 0.13), glow)
	MeshKit.box(to, Vector3(0.12, 0.3, length * 0.42), Vector3(0.0, 0.12, -length * 0.3), glow)
	for k in 3:
		_wedge(to, Vector3(0.95, width * (0.36 + 0.1 * k), height * 0.5), Vector3(0.0, height * (0.42 + 0.06 * k), length * (0.04 + 0.12 * k)), bone, 0.7)
	_engines(to, length, width, height, glow)


static func _car(to: Node3D, size: float, is_last: bool) -> void:
	var bone := MeshKit.solid(Color(0.76, 0.74, 0.58))
	var dark := MeshKit.solid(Color(0.26, 0.3, 0.22))
	var glow := MeshKit.glow(Color(0.75, 1.0, 0.35), 1.5)
	MeshKit.box(to, Vector3(0.8, 0.45, 0.6) * size, Vector3.ZERO, bone)
	MeshKit.box(to, Vector3(0.36, 0.12, 0.36) * size, Vector3(0.0, 0.26 * size, 0.0), glow)
	for side: float in [-1.0, 1.0]:
		var fin := MeshKit.box(to, Vector3(0.5, 0.12, 0.2) * size, Vector3(side * 0.52 * size, 0.0, 0.12), dark)
		fin.rotation.y = side * -0.5
	if is_last:
		_wedge(to, Vector3(0.9, 0.42, 0.25), Vector3(0.0, 0.0, 0.5), bone, 0.7, PI)
