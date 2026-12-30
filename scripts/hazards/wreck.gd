class_name Wreck
extends ScalePlate
## Wreckage: what is left of a ship bigger than a swarmer, of a part torn off a boss, or of the player's
## own plating (TornPlating). It stops
## shots, and a dash through it sends it flying.

const SCENE_PATH := "res://scenes/hazards/wreck.tscn"
const SHIP_LIFE := 6.0
const BOSS_LIFE := 12.0
const MOST := 7                ## at once: the oldest one goes first
const HALF := 0.62             ## size of the halves of a Break
const SMALLEST := 0.9
const BIGGEST := 1.7

static var _paint: StandardMaterial3D = null

var _pieces: Array[Dictionary] = []    ## {mesh, at}: the hull it is made of, around its middle


## Leaves a wreck of everything solid in `nodes` at `at`, if the player has the upgrade.
static func leave(nodes: Array, middle: Vector3, at: Vector3, size: float, life: float) -> void:
	var player := Game.player as Player
	if not is_instance_valid(player) or player.is_dead or player.has_upgrade(&"wreckage") == 0:
		return
	var pieces: Array[Dictionary] = []
	for n: Node3D in nodes:
		if not is_instance_valid(n):
			continue
		var all: Array[Node] = n.find_children("*", "MeshInstance3D", true, false)
		all.append(n)
		for part in all:
			var mi := part as MeshInstance3D
			if mi == null or mi.mesh == null or not mi.is_inside_tree():
				continue
			var own := mi.material_override as StandardMaterial3D
			if own == null or own.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
				pieces.append({"mesh": mi.mesh, "at": Transform3D(Basis.IDENTITY, -middle) * mi.global_transform})
	if pieces.is_empty() or Geo.flat(at).length() > Game.ARENA_RADIUS - 1.0:
		return
	put(player, pieces, Geo.flat(at), clampf(size, SMALLEST, BIGGEST), life, player.power(&"wreckage"))


## A wreck made of `pieces`, and what the player earns for it.
static func put(player: Player, pieces: Array[Dictionary], at: Vector3, size: float, life: float, power: float) -> void:
	_put_down.call_deferred(player.get_tree().current_scene, pieces, at, size, life, power)
	appeared(player)


## Every wreck that appears, and every plate that breaks off the ship (ScrapArmor), pays Spare Parts.
static func appeared(player: Player) -> void:
	player.count("wrecks")
	if player.has_upgrade(&"spare_parts") > 0:
		player.energy.earn(Upgrades.PIP, &"spare_parts")


static func _put_down(scene: Node, pieces: Array[Dictionary], at: Vector3, size: float, life: float, power: float) -> void:
	if not is_instance_valid(scene) or not is_instance_valid(Game.player):
		return
	var others := scene.get_tree().get_nodes_in_group("wrecks")
	if others.size() >= MOST:
		(others[0] as Wreck).remove()
	var w := _make(pieces, size, power)
	w._life = life
	w.position = at
	scene.add_child(w)
	w.reset_physics_interpolation()
	w.let_through(Game.player as Player)
	for e in Enemy.alive(w):   # it does not push away what flies over it right now
		if e.is_huge() or Geo.to(at, e.global_position).length() < size + e.hit_radius() + 0.3:
			w.let_through(e)


static func _make(pieces: Array[Dictionary], size: float, power: float) -> Wreck:
	var w := (load(SCENE_PATH) as PackedScene).instantiate() as Wreck
	w._pieces = pieces
	w.radius = size
	w.ship_damage = power
	return w


static func paint() -> StandardMaterial3D:
	if _paint == null:
		_paint = MeshKit.solid(Color(0.36, 0.36, 0.4))
		_paint.vertex_color_use_as_albedo = true
		_paint.vertex_color_is_srgb = true
	return _paint


func _ready() -> void:
	super()
	add_to_group("wrecks")


func _build() -> void:
	for p in _pieces:
		var mi := MeshInstance3D.new()
		mi.mesh = p.mesh
		mi.material_override = paint()
		mi.transform = p.at
		_visual.add_child(mi)
	# It hangs low and tilted: nobody flies it any more.
	_visual.position.y = -0.35
	_visual.rotation = Vector3(randf_range(-0.3, 0.3), 0.0, randf_range(-0.35, 0.35))


func _vanish() -> void:
	super()
	remove_from_group("wrecks")


## Half of it, for a Break.
func _half() -> FloatingRock:
	var pieces: Array[Dictionary] = []
	for p in _pieces:
		pieces.append({"mesh": p.mesh, "at": Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * HALF), Vector3.ZERO) * (p.at as Transform3D)})
	return _make(pieces, radius * HALF, 0.0)
