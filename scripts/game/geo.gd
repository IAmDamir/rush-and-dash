class_name Geo
extends RefCounted
## Everything flies on one plane: small helpers for directions and distances on it.


static func flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


## From one point to another, on the plane.
static func to(from: Vector3, at: Vector3) -> Vector3:
	return Vector3(at.x - from.x, 0.0, at.z - from.z)


## Yaw of a node whose nose (-Z) points along `dir`.
static func yaw(dir: Vector3) -> float:
	return atan2(-dir.x, -dir.z)


static func right_of(dir: Vector3) -> Vector3:
	return Vector3(-dir.z, 0.0, dir.x)


## How far a point lies off the line through the origin along `dir`.
static func lateral(offset: Vector3, dir: Vector3) -> float:
	return (offset - dir * offset.dot(dir)).length()


## Meters from `from` along `dir` to the arena edge.
static func to_edge(from: Vector3, dir: Vector3) -> float:
	var b := from.dot(dir)
	var disc := b * b - (from.length_squared() - Game.ARENA_RADIUS * Game.ARENA_RADIUS)
	return maxf(-b + sqrt(maxf(disc, 0.0)), 0.5)
