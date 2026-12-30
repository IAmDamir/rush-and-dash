class_name Player
extends CharacterBody3D
## The player's wedge warship: a body that reads the buttons and drives its parts, one node each.
##  Aim          where the player points
##  Flight       cruising, turning, staying inside the arena
##  DashEnergy   the pips, and every way to win some back
##  Dash         the dash itself; DashStrength says how hard it lands, DashHits what it hits,
##               DashThings what it does to shots, mines and rocks
##  Thrusters    the sidestep, with Follow-Up; RunUp the dash right after it
##  Tether       being hooked by a tether ship
##  Core         what can be hit: a small circle that does not turn with the prow
##  Contacts     touching a ship outside of a dash
##  Hull         health, Iron Prow, Last Stand; ScrapArmor holds the plates, Reclaim what can be
##               won back, BloodPrice pays for dashes; Grudge, FuelLeak and TornPlating answer a hit
##  WreckingBall the ship carried on the prow
##  Reflexes     what a kill or a close call sets off
##  Weapons      blasts, fire and the stolen bolt
##  Magazine     caught shots; DroneBay the drones that thrusts leave
##  FullDraw     the dash charged by holding the button; Crosscut where dashes cross; HeldBreath
##               blows that wait for slow motion to end; Turncoat shots sent back; PhantomDash
##               the dash that comes twice; Tripwires the wire between two thrusts
##  DashRow      what bosses leave behind: cheaper dashes in a row, Backdraft the fire after perfect
##               hits, LongBody the wall of plates
##  Look         lights, engine, the state shown on the hull; Gear shows what the ship is built from
## What a part offers to others is called on the part: player.energy.refund(DashEnergy.DASH).

const ENEMY_LAYER := 1 << 2
const CHARGE_LAYER := 1 << 4   ## the boss while it charges
const WORLD_LAYER := 1 << 0

@export_group("Hull shape")
@export var hull_length: float = 4.2
@export var hull_width: float = 2.7
@export var hull_height: float = 0.7

var is_dead: bool = false
## Which one of the Hangar this is.
var ship: StringName = Hangar.CORE
## Upgrades taken this run: id -> stacks (see Upgrades).
var upgrades: Dictionary = {}
## Counters for automated playtests, balancing and the end screen.
var stats: Dictionary = {"full_hits": 0, "dashes": 0, "boosts": 0, "prow_hits": 0, "dash_kills": 0, "side_hits": 0, "shield_blocks": 0, "damage_taken": 0.0}
var clock: float = 0.0         ## the ship's own time in seconds

var is_dashing: bool:
	get: return dash.is_active
var is_boosting: bool:
	get: return thrusters.is_active

var _normal_layer: int = 0
var _normal_mask: int = 0

@onready var aim: PlayerAim = $Aim
@onready var flight: PlayerFlight = $Flight
@onready var energy: DashEnergy = $DashEnergy
@onready var strength: DashStrength = $DashStrength
@onready var dash: PlayerDash = $Dash
@onready var hits: DashHits = $DashHits
@onready var things: DashThings = $DashThings
@onready var thrusters: Thrusters = $Thrusters
@onready var tether: PlayerTether = $Tether
@onready var core: ShipCore = $Core
@onready var contacts: ShipContacts = $Contacts
@onready var hull: PlayerHull = $Hull
@onready var armor: ScrapArmor = $ScrapArmor
@onready var reclaim: Reclaim = $Reclaim
@onready var ball: WreckingBall = $WreckingBall
@onready var gear: ShipGear = $Gear
@onready var reflexes: Reflexes = $Reflexes
@onready var weapons: PlayerWeapons = $Weapons
@onready var magazine: Magazine = $Magazine
@onready var bay: DroneBay = $DroneBay
@onready var full_draw: FullDraw = $FullDraw
@onready var crosscut: Crosscut = $Crosscut
@onready var breath: HeldBreath = $HeldBreath
@onready var turncoat: Turncoat = $Turncoat
@onready var phantom: PhantomDash = $PhantomDash
@onready var dash_row: DashRow = $DashRow
@onready var backdraft: Backdraft = $Backdraft
@onready var long_body: LongBody = $LongBody
@onready var tripwires: Tripwires = $Tripwires
@onready var run_up: RunUp = $RunUp
@onready var blood: BloodPrice = $BloodPrice
@onready var grudge: Grudge = $Grudge
@onready var leak: FuelLeak = $FuelLeak
@onready var plating: TornPlating = $TornPlating
@onready var look: PlayerLook = $Look
@onready var passes: PassWatch = $PassWatch
@onready var abilities: AbilityStates = $AbilityStates
@onready var visual: Node3D = $Visual
@onready var shape: CollisionShape3D = $CollisionShape3D


func _ready() -> void:
	add_to_group("player")
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	collision_layer = 1 << 1               # player
	collision_mask = (1 << 0) | (1 << 2)   # world + enemies
	_normal_layer = collision_layer
	_normal_mask = collision_mask
	var wedge := ConvexPolygonShape3D.new()
	wedge.points = ShipMeshes.wedge_points(hull_length, hull_width, hull_height)
	hits.set_shape(wedge)
	core.build(wedge)
	look.build()
	Game.player = self


func _physics_process(delta: float) -> void:
	if is_dead:
		return
	clock += delta
	thrusters.tick(delta)
	weapons.tick(delta)
	energy.tick(delta)
	reflexes.tick(delta)
	reclaim.tick(delta)
	contacts.tick(delta)
	tether.tick(delta)
	aim.update()
	_read_buttons()
	full_draw.tick(delta)

	if is_dashing:
		dash.fly(delta)
	else:
		flight.steer(delta)
		if is_boosting:
			thrusters.burn(delta)
		else:
			flight.cruise(delta)
	flight.keep_in_arena(delta)

	var pre_velocity := velocity
	move_and_slide()
	global_position.y = 0.0
	if is_dashing:
		look.show_dash()
		things.sweep()
		hits.sweep()
		ball.sweep()
		crosscut.sweep()
	if is_dashing or is_boosting:
		magazine.catch_shots()
		turncoat.turn_shots()
		leak.sweep()
	contacts.handle(pre_velocity)
	look.update()
	gear.tick(delta)
	magazine.tick(delta)
	core.tick(delta)
	crosscut.tick(delta)
	breath.tick(delta)
	phantom.tick(delta)
	dash_row.tick(delta)
	tripwires.tick(delta)
	run_up.tick(delta)
	leak.tick(delta)


func _read_buttons() -> void:
	if Input.is_action_just_pressed("dash") and not is_dashing and has_upgrade(&"full_draw") == 0:
		dash.try_start()
	elif Input.is_action_just_pressed("boost") and not is_boosting:
		thrusters.try_start()
	thrusters.start_follow_up()


# --- Upgrades ---------------------------------------------------------------------------

## Stacks of an upgrade the player has (0 if none).
func has_upgrade(id: StringName) -> int:
	return int(upgrades.get(id, 0))


func has_combo(combo: StringName) -> bool:
	return Upgrades.has_combo(upgrades, combo)


## Damage of one hit of an upgrade, at the level owned.
func power(id: StringName) -> float:
	return Upgrades.hit_damage(id, upgrades)


# --- What the rest of the game asks ---------------------------------------------------------

func get_forward() -> Vector3:
	return -global_basis.z


## True in a dash or thrust, and for a moment after a hit.
func is_invulnerable() -> bool:
	return hull.is_invulnerable()


func is_tethered() -> bool:
	return tether.is_held()


## `from`: the ship that did it, if one did.
func take_damage(amount: float, at: Vector3, from: Enemy = null) -> void:
	hull.take_damage(amount, at, "other", from)


## External shove, e.g. a mine blast. Ignored mid-dash so dashes stay reliable.
func apply_push(v: Vector3) -> void:
	if is_dead or is_dashing:
		return
	velocity += Geo.flat(v)


## Adds to a counter in `stats`.
func count(what: String, by: int = 1) -> void:
	stats[what] = int(stats.get(what, 0)) + by


# --- What the parts ask ---------------------------------------------------------------------

## During a dash the ship passes through ships: it collides with the world (rocks) only, and
## enemies and their shots do not see it.
func set_ghost(on: bool) -> void:
	collision_layer = 0 if on else _normal_layer
	collision_mask = WORLD_LAYER if on else _normal_mask
	core.set_prow_out(on)


func die() -> void:
	is_dead = true
	dash.is_active = false
	thrusters.is_active = false
	velocity = Vector3.ZERO
	collision_layer = 0
	collision_mask = 0
	look.blow_up()
	Game.player_died.emit()
