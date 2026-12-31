class_name Enemy
extends RigidBody3D
## Base class for enemy ships: a physics body locked to the XZ plane, with one node per job
## (see enemy.tscn).
##  Throwing   being launched, crashing, Ricochet, wrecks
##  Marks      lock, cover, pull, fire
##  Armor      plates that break off
##  Traits     what makes a veteran special
##  Look       the state shown on the hull, flashes, smoke
## A kind of ship overrides _build_visual() and _ai(), and whatever else it does differently.

signal died(enemy: Enemy)

@export var max_health: float = 50.0
@export var knockback_resistance: float = 1.0   ## divides knockback; heavy ships use > 1
@export var hit_color: Color = Color(1.0, 0.5, 0.25)
@export var contact_damage: float = 12.0        ## damage to the player on side/rear contact

## At or below this share of its hull a ship is crippled: slow, smoking, one small hit
## from death. A perfect dash leaves most basic ships in this state.
const CRIPPLED_AT := 0.3
const TINY_HULL := 20.0         ## ships this small die to anything, so they are never crippled
## Ships attack this much faster while the player is harpooned.
const FOCUS_FIRE := 1.6
## How fast a shot must fly to reach a player who outruns the shooter.
const CHASE_SHOT := 21.0

## Stats from an EnemyData resource, applied in _ready if set before adding to the tree.
var data: EnemyData = null
var health_multiplier: float = 1.0
var hull_growth: float = 1.0        ## see EnemyData
var health: float
var is_dead: bool = false
var ai_off: bool = false            ## a practice target: it only brakes, or flies straight on:
var drift: Vector3 = Vector3.ZERO
var veteran: StringName = &""       ## "", anchored, jinking or volatile

## Chain Reaction: damage of the blast this ship sets off when it explodes (0 = none).
var blast_on_explode: float = 0.0
var blast_radius: float = 4.0
var blast_ignites: bool = false     ## it burned: the blast sets others on fire

@onready var throwing: Throwing = $Throwing
@onready var marks: EnemyMarks = $Marks
@onready var armor: ArmorPlates = $Armor
@onready var traits: VeteranTrait = $Traits
@onready var look: EnemyLook = $Look
@onready var visual: Node3D = $Visual


## Every ship that is still in the fight.
static func alive(from: Node) -> Array[Enemy]:
	var out: Array[Enemy] = []
	for n in from.get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e != null and not e.is_dead:
			out.append(e)
	return out


func _ready() -> void:
	add_to_group("enemies")
	if data != null:
		data.apply_to(self)
	if can_fall():   # bosses have their own numbers
		health_multiplier *= minf(Game.threat_hull, hull_growth)
	max_health = roundf(max_health * health_multiplier)
	health = max_health
	body_entered.connect(touch)
	_build_visual()
	if veteran != &"":
		ShipMeshes.build_veteran(visual, veteran, hit_radius() + 0.35)
	look.spawn_in()
	if not is_huge():
		look.light_engine()


func _physics_process(delta: float) -> void:
	throwing.remember_speed()
	throwing.hold_course(delta)
	look.update()
	marks.tick(delta)
	if is_dead:
		throwing.fly_wreck(delta)
		return
	throwing.tick(delta)
	if is_past_edge() and can_fall() and not throwing.bounce_off_edge():
		_fall_off_edge()
		return
	if marks.is_stunned():
		if not is_launched():
			_steer(Vector3.ZERO, 3.0)
		return
	traits.tick(delta)
	if throwing.has_control():
		if ai_off:
			_steer(drift, 3.0)
			if drift != Vector3.ZERO:
				_face(global_position + drift, 6.0)
		else:
			_ai(delta)
	elif is_launched():
		_knocked()
	if is_crippled():
		look.smoke(delta)


# --- What a kind of ship fills in -------------------------------------------------------------

## Override to build meshes under `visual` and set look.hull_material.
func _build_visual() -> void:
	pass


## Override for movement and attacks. Only called while the ship is in control.
func _ai(_delta: float) -> void:
	pass


## Override: every frame while a hit has thrown this ship out of control.
func _knocked() -> void:
	pass


## No shots, no dodges and no shield for a while. Not for bosses.
func stun(duration: float) -> void:
	if is_dead or is_huge():
		return
	marks.stun(duration)
	Game.count("stuns")
	Fx.ring(self, global_position, StateLook.tint(&"stunned"), hit_radius() + 1.6, 0.3)
	_stunned(duration)


## Override: drop whatever it was about to do.
func _stunned(_duration: float) -> void:
	pass


## Override: true if a player ram arriving along `ram_dir` (player -> us) is blocked.
func blocks_ram(_ram_dir: Vector3) -> bool:
	return false


## Override: visual/audio reaction when a ram is blocked.
func on_shield_hit(_contact: Vector3, _was_dash: bool) -> void:
	pass


## Override: damage multiplier for a player ram arriving along `ram_dir` (e.g. from behind).
func ram_damage_multiplier(_ram_dir: Vector3) -> float:
	return 1.0


## Override: false for ships that must never fall off the edge (the boss).
func can_fall() -> bool:
	return true


## Override: true for the boss. Dashes hit its weak points instead of its center.
func is_huge() -> bool:
	return false


## Override: true while the player's dash may end on top of this huge ship.
func lets_land() -> bool:
	return false


## Override: true while a dash at one of its weak points goes right through it, see PlayerDash.
func lets_blink() -> bool:
	return false


## Override: how far from the center blasts and drones still touch the hull.
func hit_radius() -> float:
	return 0.8


## Override: false for ships that need no marker at the edge of the screen.
## False while nothing can hurt it: shots look for another ship.
func can_be_hurt() -> bool:
	return true


func is_marked_offscreen() -> bool:
	return true


## Override: true during the warning before a shot.
func is_about_to_fire() -> bool:
	return false


## Override: true while it shows the blue light: dash into it.
func shows_blue() -> bool:
	return false


## Override: attacks on their way in from outside the picture, [{at, dir, blue}, ...]. The edge of
## the screen shows an arrow for each.
func arrivals() -> Array[Dictionary]:
	return []


## Override: true while the ship acts on another ship's order.
func is_enraged() -> bool:
	return false


## Override: pips of energy the player gets back when this ship dies.
func dash_refund() -> float:
	return 0.0


## Override: how much this ship counts for the kill chain and everything it feeds.
func chain_worth() -> float:
	return 1.0


## Override: share of the damage of a crash this ship takes. Big ships shrug half of it off.
func crash_share() -> float:
	return 1.0


## Override: a rock the player sent flying hits this ship. True if the ship deals with it itself.
func on_rock(_rock: FloatingRock, _dir: Vector3) -> bool:
	return false


## The one special state this ship shows right now, the most important one first.
func current_look() -> StringName:
	if is_dead:
		if veteran == &"volatile":
			return &"volatile"
		if blast_on_explode > 0.0:
			return &"armed"
		return &"burning" if marks.is_burning() else &"thrown"
	if marks.is_held:
		return &"held"
	if marks.is_haunted():
		return &"haunted"
	if throwing.is_carried():
		return &"thrown"
	if is_flying():
		return &"dash_now"
	if _is_begrudged():
		return &"dash_ready"
	if marks.is_stunned():
		return &"stunned"
	if marks.is_doomed():
		return &"doomed"
	if is_crippled():
		return &"crippled"
	if marks.is_burning():
		return &"burning"
	if marks.wounds > 0:
		return &"wounded"
	if marks.is_pulled():
		return &"pulled"
	if is_enraged():
		return &"enraged"
	if marks.is_covered():
		return &"covered"
	if Game.is_focused():
		return &"slowed"
	return &"" if traits.is_spent() else veteran


## Grudge: it hurt the player last, and any dash hit on it is perfect.
func _is_begrudged() -> bool:
	var player := Game.player as Player
	return is_instance_valid(player) and player.grudge.is_on(self)


# --- State ------------------------------------------------------------------------------------

func is_launched() -> bool:
	return throwing.is_launched()


func is_flying() -> bool:
	return throwing.is_flying()


func is_wreck() -> bool:
	return throwing.is_wreck()


## How loud this ship burns, see FireHum. A wreck in flight burns too.
func fire_heat() -> float:
	if not is_wreck() and (is_dead or not marks.is_burning()):
		return 0.0
	return (2.5 if is_huge() else 1.0) * Sound.nearness(global_position)


func is_anchored() -> bool:
	return veteran == &"anchored" and not is_dead


## Nothing has damaged it yet.
func is_unhurt() -> bool:
	return health >= max_health


func is_crippled() -> bool:
	return not is_dead and can_fall() and max_health > TINY_HULL and health <= max_health * CRIPPLED_AT


func is_past_edge() -> bool:
	return Geo.flat(global_position).length() > Game.ARENA_RADIUS + 1.0


## Share of any damage that gets through.
func cover_factor() -> float:
	return EnemyMarks.COVER if marks.is_covered() else 1.0


## What a hit of `amount` (not the player's own ram) will really take off. For numbers on screen.
func shown_damage(amount: float) -> float:
	return amount * cover_factor()


## Speed of attack timers: rises with the threat level, and while the player is harpooned.
func attack_rate() -> float:
	var player := Game.player as Player
	var held := is_instance_valid(player) and player.is_tethered()
	return Game.threat_rate * (FOCUS_FIRE if held else 1.0)


# --- Damage -----------------------------------------------------------------------------------

## Hit by the player's ship. `knockback` is a velocity change. Returns true if this killed us.
func take_ram(damage: float, knockback: Vector3, cause: StringName = &"ram") -> bool:
	if is_dead:
		return false
	if veteran == &"anchored":
		throwing.hold_ground(knockback)
	else:
		throwing.launch(knockback)
	return take_damage(damage, cause)


func take_damage(amount: float, cause: StringName = &"damage") -> bool:
	if is_dead or amount <= 0.0:
		return false
	health -= amount * cover_factor()
	look.flash()
	if health <= 0.0:
		die(cause)
		return true
	armor.update()
	return false


## Touched the player, a rock or another ship.
func touch(body: Node) -> void:
	if body is Player:
		if not is_dead:
			(body as Player).contacts.receive(self)   # the player sorts out prow against side
		return
	if body is FloatingRock:
		throwing.hit_rock(body as FloatingRock)
	elif body is Enemy:
		throwing.crash_into(body as Enemy)


func die(cause: StringName) -> void:
	if is_dead:
		return
	is_dead = true
	Game.report_kill(self, cause)
	died.emit(self)
	if throwing.is_fast():
		throwing.become_wreck()
	else:
		explode()


func explode() -> void:
	Sound.play(&"kill" if max_health > TINY_HULL else &"kill_small", global_position)
	collision_layer = 0
	collision_mask = 0
	var is_small := max_health <= TINY_HULL
	Fx.burst(self, global_position, hit_color, 12 if is_small else 22, 16.0, 0.24)
	Fx.wreckage(self, global_position, look.wreck_color(), 6 if is_small else 14, 9.0 + hit_radius() * 2.0, 0.3 + 0.16 * hit_radius())
	Fx.ring(self, global_position, hit_color, 4.5, 0.35)
	Fx.flash(self, global_position, Color(1.0, 0.6, 0.3), 7.0, 11.0, 0.45)
	Fx.shockwave(self, global_position, 5.0, 6.0, self)
	traits.exploded()
	if max_health > TINY_HULL and not is_huge():
		Wreck.leave([visual], global_position, global_position, hit_radius(), Wreck.SHIP_LIFE)
	var player := Game.player as Player
	if blast_on_explode > 0.0 and is_instance_valid(player):
		player.weapons.chain_blast.call_deferred(global_position, blast_radius, blast_on_explode, blast_ignites or marks.is_burning())
	queue_free()


## Gone without a fight, and nobody's kill.
func leave() -> void:
	is_dead = true
	collision_layer = 0
	collision_mask = 0
	queue_free()


func _fall_off_edge() -> void:
	is_dead = true
	collision_layer = 0
	collision_mask = 0
	freeze = true
	Game.report_kill(self, &"fall")
	died.emit(self)
	look.fall()


# --- Movement --------------------------------------------------------------------------------

## Steers toward `desired_velocity` with a force, keeping physics in charge.
func _steer(desired_velocity: Vector3, strength: float) -> void:
	if is_crippled():
		desired_velocity *= 0.5
	apply_central_force((desired_velocity - linear_velocity) * mass * strength)


## Turns the ship's nose (-Z) toward a world point.
func _face(point: Vector3, turn_rate: float) -> void:
	var to := Geo.to(global_position, point)
	if to.length() < 0.1:
		return
	angular_velocity.y = clampf(angle_difference(rotation.y, Geo.yaw(to)) * 5.0, -turn_rate, turn_rate)
