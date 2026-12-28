class_name SectorMap
extends RefCounted
## A branching route through one sector: rows of stops from the launch fight to the
## boss. The player picks one linked stop in the next row each time.

enum Kind { FIGHT, ELITE, SHOP, REPAIR, EVENT, BOSS }

const KIND_NAMES := {Kind.FIGHT: "FIGHT", Kind.ELITE: "ELITE", Kind.SHOP: "SHOP",
	Kind.REPAIR: "REPAIR", Kind.EVENT: "EVENT", Kind.BOSS: "BOSS"}
const KIND_COLORS := {Kind.FIGHT: Color(0.55, 0.8, 1.0), Kind.ELITE: Color(1.0, 0.45, 0.35),
	Kind.SHOP: Color(1.0, 0.85, 0.35), Kind.REPAIR: Color(0.5, 1.0, 0.6),
	Kind.EVENT: Color(0.8, 0.6, 1.0), Kind.BOSS: Color(1.0, 0.3, 0.25)}

## Which kinds each row may hold (row 0 is the launch fight, the last row the boss).
const ROW_KINDS := [
	[Kind.FIGHT],
	[Kind.FIGHT, Kind.FIGHT, Kind.EVENT],
	[Kind.FIGHT, Kind.SHOP, Kind.FIGHT],
	[Kind.ELITE, Kind.EVENT, Kind.FIGHT],
	[Kind.FIGHT, Kind.REPAIR, Kind.FIGHT],
	[Kind.ELITE, Kind.FIGHT, Kind.EVENT],
	[Kind.SHOP, Kind.REPAIR],
	[Kind.BOSS],
]

## rows[r] = Array of stops; a stop is {kind, row, col, links: Array[int] (cols in row r+1)}.
var rows: Array = []


static func generate(rng: RandomNumberGenerator) -> SectorMap:
	var m := SectorMap.new()
	for r in ROW_KINDS.size():
		var kinds: Array = ROW_KINDS[r].duplicate()
		var count := 1 if kinds.size() == 1 else (2 if kinds.size() == 2 else (3 if rng.randf() < 0.7 else 2))
		for i in kinds.size():
			var j := rng.randi() % kinds.size()
			var t: int = kinds[i]
			kinds[i] = kinds[j]
			kinds[j] = t
		var row: Array = []
		for c in count:
			row.append({"kind": kinds[c % kinds.size()], "row": r, "col": c, "links": []})
		m.rows.append(row)
	# Link each stop to the nearest stops in the next row (by relative position), and
	# make sure every stop in the next row is reachable.
	for r in m.rows.size() - 1:
		var here: Array = m.rows[r]
		var nxt: Array = m.rows[r + 1]
		for s: Dictionary in here:
			# Always the nearest stop ahead, sometimes a neighbor too, so routes cross.
			var x := _rel(s.col, here.size())
			var near := _nearest(x, nxt)
			s.links.append(near)
			for t: Dictionary in nxt:
				if t.col != near and absi(t.col - near) == 1 and rng.randf() < 0.55:
					s.links.append(t.col)
		for t: Dictionary in nxt:
			var reached := false
			for s: Dictionary in here:
				if t.col in s.links:
					reached = true
			if not reached:
				var best: Dictionary = here[0]
				for s: Dictionary in here:
					if absf(_rel(s.col, here.size()) - _rel(t.col, nxt.size())) < absf(_rel(best.col, here.size()) - _rel(t.col, nxt.size())):
						best = s
				best.links.append(t.col)
	return m


static func _rel(col: int, count: int) -> float:
	return 0.5 if count <= 1 else float(col) / float(count - 1)


static func _nearest(x: float, row: Array) -> int:
	var best := 0
	for t: Dictionary in row:
		if absf(_rel(t.col, row.size()) - x) < absf(_rel(best, row.size()) - x):
			best = t.col
	return best


func stop(row: int, col: int) -> Dictionary:
	return rows[row][col]


func stop_count() -> int:
	return rows.size()
