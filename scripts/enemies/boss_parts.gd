class_name BossParts
extends BossComponent
## The parts a dash can tear off: where they are, how much hull each has left, and the ring over
## each one that says whether a dash from here would reach it.

const RIM := 0.17
const EMBERS := 0.14           ## lights never go fully dark

var list: Array[BossPart] = []
var target: int = -1           ## the one part a dash hits: the one aimed at, fixed when it starts


## Registers part number list.size(), with its ring `lift` meters up.
func add(on: Node3D, pos: Vector3, radius: float, hp: float, nodes: Array, glow: StandardMaterial3D, lift: float = 1.4) -> void:
	var p := BossPart.new()
	p.on = on
	p.pos = pos
	p.radius = radius
	p.hp = hp
	p.max_hp = hp
	p.nodes = nodes
	p.glow = glow
	p.lit = glow.albedo_color
	p.ring_mat = MeshKit.light(Color.WHITE)
	p.ring_mat.no_depth_test = true
	p.ring = MeshKit.ring(radius, RIM, p.ring_mat, 28)
	p.ring.position = Vector3(pos.x, lift, pos.z)
	p.ring.visible = false
	on.add_child(p.ring)
	p.fill_mat = p.ring_mat.duplicate() as StandardMaterial3D
	p.fill = MeshKit.cylinder(p.ring, radius - RIM, radius - RIM, 0.02, Vector3.ZERO, p.fill_mat, 28)
	list.append(p)


func total_health() -> float:
	var sum := 0.0
	for p in list:
		sum += p.hp
	return sum


## Of the given parts, the weakest one that is still above `floor_share` of its hull. -1 if none.
func weakest(which: Array[int], floor_share: float) -> int:
	var idx := -1
	for i in which:
		if list[i].hp > floor_share * list[i].max_hp and (idx < 0 or list[i].hp < list[idx].hp):
			idx = i
	return idx


## Of the parts a dash started now would touch, picks the one closest to the aim point.
func aim(player: Player) -> void:
	target = -1
	var best_d := INF
	for i in boss.exposed_points():
		var at := list[i].where()
		if not player.strength.would_touch(at, list[i].radius, boss.lets_blink()):
			continue
		var d := at.distance_to(player.aim.point)
		if d < best_d:
			best_d = d
			target = i


## Rings: dull while the part is guarded, bright while it can be torn off. In a run they close
## in as the time runs out.
func show_all(age: float) -> void:
	var player := Game.player as Player
	if not is_instance_valid(player):
		player = null
	elif not player.is_dashing:
		aim(player)
	var open := boss.exposed_points()
	var pulse := 0.5 + 0.5 * sin(age * 6.0)
	for i in list.size():
		var p := list[i]
		p.ring.visible = i in open
		p.glow.albedo_color = p.lit * maxf(boss.power.level, EMBERS)
		if not p.ring.visible:
			continue
		if boss.mode == TornBoss.Mode.RUN:
			p.ring.scale = Vector3.ONE * lerpf(0.75, 1.35, boss.run.share())
			_show_reach(p, i == target, player, Color(0.35, 1.9, 2.5))
		elif boss.is_open():
			p.ring.scale = Vector3.ONE * lerpf(0.95, 1.1, pulse)
			_show_reach(p, i == target, player, Color(2.0, 1.4, 0.45))
		else:
			p.ring.scale = Vector3.ONE * 0.9
			p.ring_mat.albedo_color = Color(1.2, 0.5, 0.3, 0.32)
			p.fill.visible = false


## White: the part a dash would hit now. Filled: from here with full strength. A bare ring: only
## the weak end of a dash gets there. A faint one: out of reach, fly closer.
func _show_reach(p: BossPart, is_target: bool, player: Player, tint: Color) -> void:
	var strength := player.strength.forecast(p.where(), boss.lets_blink()) if player != null else 0.0
	p.fill.visible = strength >= 0.99
	if is_target:
		p.ring_mat.albedo_color = Color(2.6, 2.6, 2.6, 1.0)
		p.fill_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.24)
	elif strength <= 0.0:
		p.ring_mat.albedo_color = Color(0.75, 0.8, 0.95, 0.22)
	elif strength < 0.99:
		p.ring_mat.albedo_color = Color(tint, 0.55)
	else:
		p.ring_mat.albedo_color = Color(tint, 1.0)
		p.fill_mat.albedo_color = Color(tint.r * 0.45, tint.g * 0.45, tint.b * 0.45, 0.2)
