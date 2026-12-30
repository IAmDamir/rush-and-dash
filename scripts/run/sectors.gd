class_name Sectors
extends RefCounted
## The three sectors of a run: name, colors of the world, and the hazard that turns up in
## every fight there. World turns the look into light, ground and sky.

enum Hazard { JET, VENTS, WEBS }

const TABLE := [
	{
		"name": "CLOUD SEA", "color": Color(0.6, 0.82, 1.0), "hazard": Hazard.JET,
		"arrive": "", "hazard_name": "JET STREAM",
		"hazard_desc": "Jet stream: dash along the wind lane to turn the wind and blow ships off the edge",
		"look": {
			"background": Color(0.10, 0.12, 0.24), "ambient": Color(0.55, 0.55, 0.75), "sun": Color(1.0, 0.88, 0.75),
			"deep_color": Color(0.10, 0.12, 0.25), "mid_color": Color(0.38, 0.36, 0.58), "light_color": Color(0.95, 0.78, 0.70),
			"vein_color": Color(0.0, 0.0, 0.0), "thread_color": Color(0.0, 0.0, 0.0),
			"ground_color": Color(0.30, 0.30, 0.50), "crack_color": Color(0.0, 0.0, 0.0),
			"cover": 0.42, "haze": 1.0, "columns": 0.0, "weave": 0.0,
			"grid_color": Color(0.5, 0.5, 0.78), "rim": Color(1.05, 0.9, 1.35), "buoy": Color(2.0, 1.6, 1.1),
		},
	},
	{
		"name": "EMBER REACH", "color": Color(1.0, 0.62, 0.35), "hazard": Hazard.VENTS,
		"arrive": "Black stone, yellow dust, fire underneath", "hazard_name": "FIRE VENTS",
		"hazard_desc": "Fire vents: a disc fills the vent, and when it is full the fire erupts. Dash through one to roll its fire ahead of you",
		# Black basalt under drifts of sulfur: here red and orange belong to fire, shots and ships alone.
		"look": {
			"background": Color(0.07, 0.075, 0.05), "ambient": Color(0.62, 0.64, 0.62), "sun": Color(1.0, 0.95, 0.82),
			"deep_color": Color(0.055, 0.06, 0.05), "mid_color": Color(0.22, 0.225, 0.13), "light_color": Color(0.54, 0.53, 0.31),
			"vein_color": Color(0.15, 0.15, 0.05), "thread_color": Color(0.0, 0.0, 0.0),
			"ground_color": Color(0.17, 0.18, 0.21), "crack_color": Color(1.0, 0.36, 0.1), "dust_color": Color(0.37, 0.365, 0.22),
			"cover": 0.96, "haze": 0.0, "columns": 1.0, "weave": 0.0,
			"grid_color": Color(0.62, 0.62, 0.46), "rim": Color(1.3, 1.28, 0.85), "buoy": Color(1.9, 1.8, 1.1),
		},
	},
	{
		"name": "THE LOOM", "color": Color(0.45, 0.95, 0.8), "hazard": Hazard.WEBS,
		"arrive": "Something has strung the dark with wire", "hazard_name": "SLING WEBS",
		"hazard_desc": "Sling webs: dash through one to fly 60% further at full strength, or knock a ship into it",
		"look": {
			"background": Color(0.02, 0.05, 0.07), "ambient": Color(0.5, 0.62, 0.7), "sun": Color(0.82, 0.95, 1.0),
			"deep_color": Color(0.01, 0.035, 0.055), "mid_color": Color(0.04, 0.15, 0.17), "light_color": Color(0.22, 0.45, 0.42),
			"vein_color": Color(0.0, 0.0, 0.0), "thread_color": Color(0.1, 0.42, 0.36),
			"ground_color": Color(0.035, 0.10, 0.115), "crack_color": Color(0.0, 0.0, 0.0),
			"cover": 0.72, "haze": 0.0, "columns": 0.0, "weave": 1.0,
			"grid_color": Color(0.28, 0.66, 0.46), "rim": Color(0.6, 1.4, 0.85), "buoy": Color(0.85, 1.9, 1.15),
		},
	},
]


static func info(sector: int) -> Dictionary:
	return TABLE[clampi(sector, 0, TABLE.size() - 1)]

