class_name DashStrength
extends PlayerPart
## How hard a dash lands. It is strongest in the middle of its path and on its center line. Also
## answers what a dash started right now would reach, for markers, bosses and the bot.

const BLINK_REACH := 24.0        ## how far a blink through an open boss goes (m): across any of them

@export_range(0.0, 1.0) var ramp_end: float = 0.2     ## fraction of the dash where full strength starts
@export_range(0.0, 1.0) var fade_start: float = 0.7   ## fraction where it starts to fade
@export var weakest: float = 0.45                     ## strength at the very start/end of the dash
@export var core_half: float = 1.2                    ## half-width of the full-strength center line (m)
@export var side: float = 0.55                        ## strength for a ship clipped by the hull's flank
@export var side_reach: float = 0.8                   ## how far past the hull edge a clip still counts (m)


## Strength at a fraction of the path: weak at the start, full in the middle, fading at the end.
## Anything before the prow tip or past the end is weak.
func along(f: float) -> float:
	if player.dash.is_blink:
		return 1.0
	if player.dash.has_turned() or (f > ramp_end and player.dash.holds_on()):
		return 1.0   # a Hairpin does not fade
	if f < 0.0 or f > 1.0:
		return weakest
	if f < ramp_end:
		return lerpf(weakest, 1.0, f / maxf(ramp_end, 0.001))
	if f > fade_start:
		return lerpf(1.0, weakest, clampf((f - fade_start) / maxf(1.0 - fade_start, 0.001), 0.0, 1.0))
	return 1.0


## Strength from how far a ship is from the dash's center line.
func across(lateral: float) -> float:
	if lateral <= core_half:
		return 1.0
	return lerpf(1.0, side, clampf((lateral - core_half) / maxf(half_width() - core_half, 0.01), 0.0, 1.0))


## Half the width of what a dash touches.
func half_width() -> float:
	return player.hull_width * 0.5 + side_reach


# --- A dash started now ---------------------------------------------------------------------

## How far the prow tip would travel.
func reach() -> float:
	return player.dash.speed * player.tether.dash_drag(player.get_forward()) * player.dash.duration


## Strength with which a dash aimed at `at` would hit it, 0 if it falls short. `blink`: at an open
## boss, where the dash is strong from start to end.
func forecast(at: Vector3, blink: bool) -> float:
	if blink:
		return 1.0 if Geo.to(player.global_position, at).length() < BLINK_REACH else 0.0
	var f := (Geo.to(player.global_position, at).length() - player.hull_length * 0.5) / maxf(reach(), 0.01)
	if f > 1.0:
		return 0.0
	return along(f)


## True if it would touch something round at `at`. A blink reaches further, and always cuts what
## the ship is already over.
func would_touch(at: Vector3, radius: float, blink: bool = false) -> bool:
	var to := Geo.to(player.global_position, at)
	if blink and to.length() < player.hull_length * 0.5 + radius:
		return true
	var way := player.aim.dash_way()
	var ahead := to.dot(way)
	return ahead > 0.0 and ahead < (BLINK_REACH if blink else reach() + player.hull_length * 0.5 + 0.4) \
		and Geo.lateral(to, way) <= half_width() + radius


## True if it would run into a rock or a mine at `at`, and there is a charge for it.
func would_strike(at: Vector3, radius: float) -> bool:
	return not player.is_dead and player.energy.has(1.0) and would_touch(at, radius - side_reach)
