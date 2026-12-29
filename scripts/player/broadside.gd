class_name Broadside
extends PlayerPart
## Broadside upgrade: every thrust loads a row of guns. The next dash fires all loaded rows at each
## ship it passes, never at one it rams. The rows stay loaded until a dash passes something.

const MOST := 3
const REACH := 7.0             ## from the dash line to the hull of the other ship
const REACH_II := 10.0
const SPEED := 46.0
const COLOR := Color(1.0, 0.75, 0.4)

var rows: int = 0

var _shot_at: Dictionary = {}   ## instance ids this dash has fired at
var _reload: bool = false       ## Broadside II: this dash landed a perfect hit
var _barrels: Array[Node3D] = []


func thrust_started() -> void:
	if player.has_upgrade(&"broadside") > 0:
		_load()


func _load() -> void:
	if rows >= MOST:
		return
	rows += 1
	Sound.play(&"mark", null, -3.0, 0.8 + 0.15 * rows)
	Fx.flash(player, player.global_position, COLOR, 2.0, 5.0, 0.2)


func dash_started() -> void:
	_shot_at.clear()
	_reload = false


func perfect_hit() -> void:
	_reload = player.has_upgrade(&"broadside") >= 2


func dash_ended() -> void:
	if not _shot_at.is_empty():
		rows = 0
		_shot_at.clear()
	if _reload:
		_load()
	_reload = false


## Called while the ship dashes: a ship that has come level with it is shot at.
func sweep() -> void:
	if rows == 0:
		return
	var dir := player.dash.direction
	var reach := REACH_II if player.has_upgrade(&"broadside") >= 2 else REACH
	for e in Enemy.alive(self):
		if _shot_at.has(e.get_instance_id()) or player.hits.reaches(e):
			continue
		var to := Geo.to(player.global_position, e.global_position)
		var ahead := to.dot(dir)
		if ahead < 1.0 and ahead > -3.0 and Geo.lateral(to, dir) < reach + e.hit_radius():
			_fire_at(e, to, dir)


func _fire_at(e: Enemy, to: Vector3, dir: Vector3) -> void:
	_shot_at[e.get_instance_id()] = true
	var right := Geo.right_of(dir)
	var side := right * signf(to.dot(right))
	var damage := player.power(&"broadside")
	for k in rows:
		var from := player.global_position + side * player.hull_width * 0.45 + dir * (float(k) - (rows - 1) * 0.5) * 1.1
		var shot := PlayerShot.fire(player, from, Geo.to(from, e.global_position).normalized() * SPEED, damage, COLOR)
		shot.homing = e
		shot.turn_rate = 30.0
	Fx.flash(player, player.global_position + side * 2.0, COLOR, 3.5, 7.0, 0.2)
	Fx.warp(player.global_position + side * 2.0, 4.0, 1.0, 0.3)
	player.count("broadsides")
	Sound.play(&"broadside")


## One pair of glowing barrels on the flanks for every loaded row.
func tick(_delta: float) -> void:
	while _barrels.size() < rows:
		_barrels.append(_build_pair(_barrels.size()))
	while _barrels.size() > rows:
		(_barrels.pop_back() as Node).queue_free()


func _build_pair(row: int) -> Node3D:
	var pair := Node3D.new()
	player.visual.add_child(pair)
	var share := 0.88 - 0.22 * row    # 0 = the nose, 1 = the rear corner
	for side: float in [-1.0, 1.0]:
		var at := Vector3(side * (player.hull_width * 0.5 * share + 0.3), 0.15, player.hull_length * (share - 0.5))
		MeshKit.box(pair, Vector3(0.75, 0.22, 0.3), at, MeshKit.glow(COLOR, 2.4))
	return pair
