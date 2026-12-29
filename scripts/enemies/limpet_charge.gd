class_name LimpetCharge
extends EnemyPart
## The bomb of the Limpet Charge upgrade: a ship carries it until it crashes or time runs out.

const TIME := 0.9
const HOLD := 0.06             ## the crash of the very hit that planted it does not count

var damage: float = 0.0        ## 0 = no bomb
var _left: float = 0.0
var _mesh: Node3D = null


func is_planted() -> bool:
	return damage > 0.0


func plant(amount: float) -> void:
	if ship.is_dead or is_planted():
		return
	damage = amount
	_left = TIME
	_mesh = Node3D.new()
	_mesh.position.y = 1.0
	ship.visual.add_child(_mesh)
	ShipMeshes.build_mine(_mesh, 0.38)
	Fx.flash(ship, ship.global_position, StateLook.tint(&"armed"), 3.0, 6.0, 0.2)


func tick(delta: float) -> void:
	if not is_planted():
		return
	_left -= delta
	if _left <= 0.0:
		go_off()


func crashed() -> void:
	if is_planted() and _left < TIME - HOLD:
		go_off.call_deferred()


func go_off() -> void:
	if not is_planted():
		return
	var amount := damage
	damage = 0.0
	if is_instance_valid(_mesh):
		_mesh.queue_free()
	var player := Game.player as Player
	if is_instance_valid(player):
		player.weapons.limpet_blast(ship, amount)
