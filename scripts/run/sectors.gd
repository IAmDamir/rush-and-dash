class_name Sectors
extends RefCounted
## The three sectors of a run: name, colors of the world, and the hazard that turns up in
## every fight there. The arena blends from one look to the next when the player flies on.

enum Hazard { JET, VENTS, FENCES }

const TABLE := [
	{
		"name": "CLOUD SEA", "color": Color(0.6, 0.82, 1.0), "hazard": Hazard.JET,
		"arrive": "", "hazard_name": "JET STREAM",
		"hazard_desc": "Jet stream: the wind lane carries ships along. Knock them into it and they fly off the edge",
		"look": {
			"background": Color(0.10, 0.12, 0.24), "ambient": Color(0.55, 0.55, 0.75), "sun": Color(1.0, 0.88, 0.75),
			"deep": Color(0.10, 0.12, 0.25), "mid": Color(0.38, 0.36, 0.58), "light": Color(0.95, 0.78, 0.70),
			"vein": Color(0.0, 0.0, 0.0), "thread": Color(0.0, 0.0, 0.0),
			"grid": Color(0.35, 0.6, 0.9), "edge": Color(0.5, 0.9, 1.4), "buoy": Color(0.9, 1.7, 2.0),
		},
	},
	{
		"name": "EMBER REACH", "color": Color(1.0, 0.62, 0.35), "hazard": Hazard.VENTS,
		"arrive": "Smoke over burning ground", "hazard_name": "FIRE VENTS",
		"hazard_desc": "Fire vents: they glow, then erupt. The fire burns ships as well as you",
		"look": {
			"background": Color(0.09, 0.05, 0.05), "ambient": Color(0.72, 0.58, 0.55), "sun": Color(1.0, 0.76, 0.58),
			"deep": Color(0.10, 0.045, 0.04), "mid": Color(0.27, 0.15, 0.13), "light": Color(0.52, 0.34, 0.27),
			"vein": Color(0.62, 0.2, 0.07), "thread": Color(0.0, 0.0, 0.0),
			"grid": Color(0.75, 0.42, 0.26), "edge": Color(1.5, 0.75, 0.35), "buoy": Color(2.0, 1.1, 0.5),
		},
	},
	{
		"name": "THE LOOM", "color": Color(0.45, 0.95, 0.8), "hazard": Hazard.FENCES,
		"arrive": "Something has strung the dark with wire", "hazard_name": "ARC FENCES",
		"hazard_desc": "Arc fences: beams between pylons switch on and off. A dash passes through, thrown ships burn",
		"look": {
			"background": Color(0.02, 0.05, 0.07), "ambient": Color(0.5, 0.62, 0.7), "sun": Color(0.82, 0.95, 1.0),
			"deep": Color(0.01, 0.035, 0.055), "mid": Color(0.04, 0.15, 0.17), "light": Color(0.22, 0.45, 0.42),
			"vein": Color(0.0, 0.0, 0.0), "thread": Color(0.1, 0.42, 0.36),
			"grid": Color(0.25, 0.7, 0.58), "edge": Color(0.5, 1.4, 1.1), "buoy": Color(0.7, 1.9, 1.5),
		},
	},
]


static func info(sector: int) -> Dictionary:
	return TABLE[clampi(sector, 0, TABLE.size() - 1)]


## A look between two sectors, for the flight from one to the other.
static func blend(from: Dictionary, to: Dictionary, t: float) -> Dictionary:
	var out := {}
	for key: String in to:
		out[key] = (from[key] as Color).lerp(to[key], t)
	return out
