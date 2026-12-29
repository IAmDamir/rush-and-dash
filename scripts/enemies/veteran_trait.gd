class_name VeteranTrait
extends EnemyPart
## Veterans turn up from sector 2 on (see Encounters.VETERANS). Each kind has its own answer to a dash:
##  anchored  cannot be thrown, and ships thrown at it just bounce off. Use rocks, or stagger it
##  jinking   jets out of the lane of a dash that comes from far away, then needs time to recover
##  volatile  its wreck explodes and hurts everyone near, you too: mind where you throw it

const JINK_FROM := 5.4         ## a dash that starts closer than this always connects
const JINK_TO := 15.0
const JINK_LANE := 2.8         ## how close to the dash's line it has to be to bother
const JINK_WAIT := 4.5
const JINK_SPEED := 23.0
const BLAST := 3.8
const BLAST_PLAYER := 11.0
const BLAST_SHIPS := 24.0

var _jink_wait: float = 0.0
var _dash_seen: int = -1


func tick(delta: float) -> void:
	if ship.veteran == &"jinking":
		_watch_for_dash(delta)


## It has just dodged: now it can be caught.
func is_spent() -> bool:
	return ship.veteran == &"jinking" and _jink_wait > 0.0


func _watch_for_dash(delta: float) -> void:
	_jink_wait -= delta
	var player := Game.player as Player
	if not is_instance_valid(player) or not player.is_dashing or int(player.stats.dashes) == _dash_seen:
		return
	_dash_seen = int(player.stats.dashes)
	if _jink_wait > 0.0 or not ship.throwing.has_control():
		return
	var dir := player.get_forward()
	var rel := Geo.to(player.global_position, ship.global_position)
	var ahead := rel.dot(dir)
	var side := rel - dir * ahead
	if ahead < JINK_FROM or ahead > JINK_TO or side.length() > JINK_LANE:
		return
	_jink_wait = JINK_WAIT
	ship.throwing.lock_control(0.28)
	var out := side.normalized() if side.length() > 0.15 else Geo.right_of(dir) * (1.0 if randf() < 0.5 else -1.0)
	ship.linear_velocity = out * JINK_SPEED
	Game.count("jinks")
	var tint := StateLook.tint(&"jinking")
	Fx.burst(ship, ship.global_position - out * 1.2, tint, 12, 10.0, 0.13)
	Fx.flash(ship, ship.global_position, tint, 3.0, 7.0, 0.25)
	Fx.warp(ship.global_position, 3.5, 1.0, 0.3)


func exploded() -> void:
	if ship.veteran != &"volatile":
		return
	var at := ship.global_position
	var tint := StateLook.tint(&"volatile")
	Sound.play(&"explosion", at, -3.0)
	Fx.ring(ship, at, tint, BLAST, 0.35)
	Fx.burst(ship, at, tint, 26, 14.0, 0.26)
	Fx.flash(ship, at, tint, 8.0, 12.0, 0.4)
	Fx.warp(at, BLAST * 1.6, 1.7, 0.4)
	Game.shake(0.3)
	var player := Game.player as Player
	if is_instance_valid(player) and not player.is_dead and not player.is_invulnerable():
		var off := Geo.to(at, player.global_position)
		if off.length() < BLAST:
			player.take_damage(BLAST_PLAYER, player.global_position)
			player.apply_push(off.normalized() * 12.0)
	for e in Enemy.alive(self):
		if e != ship and e.global_position.distance_to(at) <= BLAST + e.hit_radius():
			Fx.number(ship, e.global_position, e.shown_damage(BLAST_SHIPS), tint)
			e.take_damage.call_deferred(BLAST_SHIPS, &"volatile")
