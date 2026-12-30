class_name ShipGear
extends PlayerPart
## Shows on the ship what it is built from. Only a look: collecting one type gives nothing.
##  DASH     a bright blade along the prow
##  REFLEX   flames behind the engine that grow with the kill chain
##  HULL     heavy plates with cracks that glow hotter the more hull is missing
##  FIRE     burners on the wings
##  WRECK    claws and scrap at the tail
## Beaten sector bosses add a pair of wings each, with a light in the color of the boss.

const MOST := 3                ## sizes of each part: 1, 2, and 3 or more cards
const LONG_CHAIN := 10.0

## The colors of the bosses this ship has a part of.
var wings: Array[Color] = []

var _seen: int = 0             ## hash of the upgrades shown right now
var _parts: Node3D = null
var _flames: Array[MeshInstance3D] = []
var _cracks: StandardMaterial3D = null
var _flame_size: float = 0.0


func tick(delta: float) -> void:
	var now := player.upgrades.hash()
	if now != _seen:
		_seen = now
		_build()
	var reach := clampf(player.reflexes.chain / LONG_CHAIN, 0.0, 1.0)
	_flame_size = move_toward(_flame_size, reach, delta * 3.0)
	for i in _flames.size():
		var flicker := 1.0 + 0.12 * sin(player.clock * 31.0 + i * 2.0)
		_flames[i].scale = Vector3(1.0, 1.0, (0.35 + 1.5 * _flame_size) * flicker)
	if _cracks != null:
		var hurt := 1.0 - clampf(player.hull.health / player.hull.max_health, 0.0, 1.0)
		_cracks.albedo_color = Color(0.25, 0.32, 0.26).lerp(Color(2.4, 0.75, 0.2), smoothstep(0.05, 0.8, hurt))


func add_wings(color: Color) -> void:
	wings.append(color)
	_build()
	var at := player.global_position
	Sound.play(&"upgrade")
	Fx.ring(player, at, color, 5.5, 0.5)
	Fx.flash(player, at, color, 5.0, 10.0, 0.5)
	Fx.burst(player, at, color, 20, 11.0, 0.18)
	player.look.flash_hull(color)


func _build() -> void:
	if _parts != null:
		_parts.queue_free()
	_parts = Node3D.new()
	player.visual.add_child(_parts)
	_flames.clear()
	_cracks = null
	_build_blade(_size_of(Upgrades.Type.DASH))
	_build_flames(_size_of(Upgrades.Type.REFLEX))
	_build_plates(_size_of(Upgrades.Type.HULL))
	_build_pods(_size_of(Upgrades.Type.FIRE))
	_build_claws(_size_of(Upgrades.Type.WRECK))
	for i in wings.size():
		_build_wings(i, wings[i])
	StateLook.apply(player.visual, player.look.state)


func _size_of(type: Upgrades.Type) -> int:
	return mini(Upgrades.count_of_type(player.upgrades, type), MOST)


## A point on the edge of the wedge: 0 = the nose, 1 = the rear corner.
func _edge(side: float, share: float) -> Vector3:
	return Vector3(side * player.hull_width * 0.5 * share, 0.05, player.hull_length * (share - 0.5))


func _along_edge(side: float, from: float, to: float, width: float, height: float, mat: Material) -> void:
	var a := _edge(side, from)
	var b := _edge(side, to)
	var box := MeshKit.box(_parts, Vector3(width, height, a.distance_to(b)), (a + b) * 0.5, mat)
	box.rotation.y = Geo.yaw(a - b)


## The first pair sweeps back from the rear corners, the second sits further forward.
func _build_wings(row: int, color: Color) -> void:
	var steel := MeshKit.solid(Color(0.6, 0.64, 0.7))
	var dark := MeshKit.solid(Color(0.24, 0.27, 0.32))
	var bright := MeshKit.glow(color, 2.2)
	for side: float in [-1.0, 1.0]:
		var root := _edge(side, 0.88 - 0.36 * row)
		var wing := Node3D.new()
		wing.position = root
		wing.rotation.y = -side * 0.55
		_parts.add_child(wing)
		var span := 1.25 - 0.25 * row
		MeshKit.box(wing, Vector3(span, 0.16, 0.6), Vector3(side * span * 0.42, 0.0, 0.0), steel)
		MeshKit.box(wing, Vector3(span * 0.7, 0.2, 0.2), Vector3(side * span * 0.3, 0.02, 0.22), dark)
		MeshKit.box(wing, Vector3(0.16, 0.24, 0.95), Vector3(side * span * 0.94, 0.02, 0.05), bright)


func _build_blade(size: int) -> void:
	if size > 0:
		# A dark spine under the bright edge, so it stands out from the pale hull.
		var bright := MeshKit.glow(Color(0.75, 0.97, 1.0), 2.2)
		var spine := MeshKit.solid(Color(0.1, 0.13, 0.2))
		var to := 0.3 + 0.15 * size
		for side: float in [-1.0, 1.0]:
			_along_edge(side, 0.02, to, 0.3, 0.3, spine)
			_along_edge(side * 1.22, 0.02, to, 0.13 + 0.03 * size, 0.36, bright)


func _build_flames(size: int) -> void:
	var mat := MeshKit.light(Color(1.5, 0.8, 2.0, 0.75))
	for i in size:
		var x := (float(i) - (size - 1) * 0.5) * 0.62
		var cone := MeshKit.cylinder(_parts, 0.0, 0.17, 1.0, Vector3.ZERO, mat, 8)
		cone.rotation.x = PI * 0.5
		var pivot := Node3D.new()   # so a flame grows backwards from the engine
		pivot.position = Vector3(x, 0.1, player.hull_length * 0.42)
		_parts.add_child(pivot)
		cone.reparent(pivot, false)
		cone.position = Vector3(0.0, 0.0, 0.5)
		_flames.append(cone)


func _build_pods(size: int) -> void:
	var steel := MeshKit.solid(Color(0.3, 0.29, 0.3))
	var muzzle := MeshKit.glow(Color(1.0, 0.45, 0.15), 2.2)
	for i in size:
		for side: float in [-1.0, 1.0]:
			var at := _edge(side, 0.92 - 0.22 * i) * Vector3(0.8, 1.0, 1.0) + Vector3(0.0, 0.28, 0.0)
			MeshKit.box(_parts, Vector3(0.24, 0.2, 0.75), at, steel)
			MeshKit.box(_parts, Vector3(0.13, 0.12, 0.12), at + Vector3(0.0, 0.0, -0.42), muzzle)


func _build_claws(size: int) -> void:
	var rust := MeshKit.solid(Color(0.55, 0.49, 0.38))
	var steel := MeshKit.solid(Color(0.32, 0.31, 0.3))
	for side: float in [-1.0, 1.0]:
		for i in size:
			var at := Vector3(side * (0.35 + 0.42 * i), 0.18 + 0.08 * (i % 2), player.hull_length * 0.5 + 0.12)
			var arm := MeshKit.box(_parts, Vector3(0.16, 0.2, 0.62), at, steel)
			arm.rotation.y = side * 0.35
			var claw := MeshKit.box(_parts, Vector3(0.3, 0.24, 0.2), at + Vector3(side * -0.12, 0.0, 0.34), rust)
			claw.rotation.y = side * 0.8


func _build_plates(size: int) -> void:
	if size == 0:
		return
	var plate := MeshKit.solid(Color(0.42, 0.5, 0.45))
	_cracks = MeshKit.light(Color.WHITE)
	_cracks.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	for i in size:
		var from := 0.98 - 0.25 * i
		for side: float in [-1.0, 1.0]:
			_along_edge(side, from - 0.2, from, 0.3, 0.42, plate)
			_along_edge(side, from - 0.23, from - 0.2, 0.26, 0.36, _cracks)
