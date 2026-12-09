class_name Layout
## Floor 1 of the Spire, laid out: a round floor 600 m across floating in the
## sky. Hearthstead, the walled starting city, sits in the south-west; roads
## branch out to three villages; the Silverrun falls from the northern
## mountains past Millbrook into Mirror Lake and pours off the floor's edge;
## the Spire Gate (the tower up to Floor 2) rises in the north-east with the
## Hollow Warden's arena at its foot.
##
## Positions are (x, z) on the ground; -z is north. Hearthstead is at the
## origin so the safe zone stays a circle around (0, 0).

const C := Vector2(110, -110)        # centre of the floor
const R := 300.0                      # floor radius

const TOWN := Vector2(0, 0)
const TOWN_WALL := 58.0               # radius of the city wall
const TOWN_LEVEL := 2.0               # ground height inside the walls
const PLAZA_R := 16.0                 # cobbled plaza round the Waystone
const AVENUE_HW := 3.5                # half-width of the avenues from the gates
const RING_R := 36.0                  # ring street between inner and outer houses
const RING_HW := 3.0
const GATES := {"north": Vector2(0, -1), "east": Vector2(1, 0), "south": Vector2(0, 1), "west": Vector2(-1, 0)}

const MILLBROOK := Vector2(46, -142)
const FERNHILL := Vector2(238, -40)
const PINEHOLLOW := Vector2(-95, -135)
const RUINS := Vector2(-35, -250)
const OVERLOOK := Vector2(6, 150)
const TOWER := Vector2(302, -264)
const TOWER_R := 26.0
const ARENA := Vector2(262, -222)
const ARENA_R := 22.0

## Flattened ground: [centre, inner radius, outer radius, level or NAN = the
## natural height at the centre].
const PADS := [
	[TOWN, 70.0, 104.0, TOWN_LEVEL],
	[MILLBROOK, 28.0, 46.0, NAN],
	[FERNHILL, 34.0, 54.0, NAN],
	[PINEHOLLOW, 22.0, 38.0, NAN],
	[ARENA, 30.0, 48.0, NAN],
	[TOWER, 44.0, 64.0, NAN],
	[RUINS, 24.0, 40.0, NAN],
	[OVERLOOK, 14.0, 28.0, NAN],
]

## The Silverrun, from its spring in the mountains to Mirror Lake.
const RIVER := [
	Vector2(166, -388), Vector2(152, -342), Vector2(130, -292), Vector2(113, -242), Vector2(99, -192),
	Vector2(92, -152), Vector2(91, -112), Vector2(99, -64), Vector2(107, -20), Vector2(117, 24),
	Vector2(131, 62), Vector2(146, 90),
]
const LAKE := Vector2(152, 114)
const LAKE_R := 34.0
## The stream that leaves the lake and falls off the edge of the floor.
const OUTFLOW := [Vector2(160, 144), Vector2(166, 166), Vector2(172, 190)]

const PONDS := [
	[Vector2(200, -88), 12.0], [Vector2(40, -206), 9.0], [Vector2(-112, 72), 15.0], [Vector2(232, 32), 10.0],
	[Vector2(-58, -196), 8.0],
]

## Roads (dirt outside the walls). Bridges sit where a road meets the river.
const ROADS := [
	# North gate -> Millbrook -> over the river -> the Spire Gate
	[Vector2(0, -60), Vector2(2, -92), Vector2(14, -122), Vector2(40, -140), Vector2(70, -146), Vector2(92, -151),
		Vector2(116, -164), Vector2(152, -186), Vector2(196, -202), Vector2(232, -212), Vector2(250, -216)],
	# East gate -> over the river -> Fernhill -> north to the Spire Gate
	[Vector2(60, 0), Vector2(84, -8), Vector2(108, -12), Vector2(140, -22), Vector2(188, -32), Vector2(224, -40),
		Vector2(256, -60), Vector2(276, -102), Vector2(282, -150), Vector2(274, -190), Vector2(266, -204)],
	# West gate -> Pinehollow -> the old ruins
	[Vector2(-60, 0), Vector2(-84, -14), Vector2(-100, -48), Vector2(-104, -94), Vector2(-96, -128),
		Vector2(-80, -170), Vector2(-58, -212), Vector2(-40, -238)],
	# Ruins -> Millbrook
	[Vector2(-30, -240), Vector2(-4, -214), Vector2(18, -186), Vector2(34, -160), Vector2(40, -144)],
	# South gate -> the overlook at the edge
	[Vector2(0, 60), Vector2(2, 92), Vector2(5, 122), Vector2(6, 140)],
	# The fishing path down to Mirror Lake
	[Vector2(140, -22), Vector2(156, 10), Vector2(166, 46), Vector2(170, 80)],
]
const BRIDGES := [Vector2(92, -151), Vector2(108, -12)]

## Forests: [centre, radius, density, kind]. Clearings keep villages, roads
## and the ruins open.
const FORESTS := [
	[Vector2(-92, -118), 86.0, 1.0, "mixed"],    # Greywood (wolves)
	[Vector2(16, -272), 64.0, 0.95, "pine"],     # Northwood, below the mountains
	[Vector2(222, -140), 54.0, 0.9, "mixed"],    # Eastwood
	[Vector2(214, 122), 38.0, 0.75, "birch"],    # by Mirror Lake
	[Vector2(-128, 20), 46.0, 0.65, "mixed"],    # west of the city, towards the edge
	[Vector2(70, 120), 34.0, 0.55, "mixed"],     # south meadows
	[Vector2(152, -100), 40.0, 0.8, "mixed"],    # Mossheart, between the river and Fernhill
]

## Farm fields: [centre, size (x, z), angle in degrees].
const FIELDS := [
	[Vector2(270, -14), Vector2(36, 26), 8.0], [Vector2(224, 6), Vector2(30, 22), -6.0],
	[Vector2(246, -96), Vector2(26, 18), 12.0], [Vector2(64, -176), Vector2(26, 18), -18.0],
]

## Monster camps: [kind, centre, count].
const CAMPS := [
	["boar", Vector2(-62, 66), 2], ["boar", Vector2(74, 42), 2], ["boar", Vector2(-78, -40), 2],
	["boar", Vector2(36, -92), 2], ["boar", Vector2(160, -64), 2], ["boar", Vector2(190, 14), 1],
	["wolf", Vector2(-124, -96), 3], ["wolf", Vector2(-64, -166), 3], ["wolf", Vector2(226, -150), 2],
	["slime", Vector2(-108, 90), 3], ["slime", Vector2(196, -100), 2], ["slime", Vector2(118, 138), 3],
	["sporecap", Vector2(28, -284), 2], ["sporecap", Vector2(-36, -118), 2], ["sporecap", Vector2(206, 130), 2],
	["thorn_slime", Vector2(-38, -262), 2], ["thorn_slime", Vector2(232, -184), 2],
]


## Named places: [name, centre, radius, kind, (label offset in metres)].
## Labels on the map and the region shown on the HUD (the first match wins,
## so smaller places first).
const PLACES := [
	["Hearthstead", TOWN, 62.0, "town"],
	["Millbrook", MILLBROOK, 40.0, "village"],
	["Fernhill", FERNHILL, 46.0, "village"],
	["Pinehollow", PINEHOLLOW, 30.0, "village"],
	["Elder Watch Ruins", RUINS, 34.0, "ruins"],
	["The Warden's Ring", ARENA, 34.0, "arena"],
	["The Spire Gate", TOWER, 50.0, "tower"],
	["Skyward Overlook", OVERLOOK, 26.0, "landmark"],
	["Mirror Lake", LAKE, 48.0, "water"],
	["Greywood", Vector2(-92, -118), 74.0, "forest", Vector2(-18, 52)],
	["Northwood", Vector2(16, -272), 54.0, "forest"],
	["Eastwood", Vector2(222, -140), 44.0, "forest"],
	["Birchmere", Vector2(214, 122), 34.0, "forest"],
	["Westbrake", Vector2(-128, 20), 38.0, "forest"],
	["Sunmeadow Copse", Vector2(70, 120), 30.0, "forest"],
	["Mossheart Wood", Vector2(152, -100), 36.0, "forest"],
]


## The name of the region a spot is in, for the HUD.
static func region_name(p: Vector2) -> String:
	for pl in PLACES:
		if p.distance_to(pl[1]) < float(pl[2]):
			return pl[0]
	if mountain_mask(p) > 0.35:
		return "Greyback Peaks"
	return "Vaelmoor Fields"


static func v3(p: Vector2, y := 0.0) -> Vector3:
	return Vector3(p.x, y, p.y)


static func in_floor(p: Vector2, margin := 0.0) -> bool:
	return p.distance_to(C) < R - margin


## 0..1: how much of the northern mountain range covers this spot.
static func mountain_mask(p: Vector2) -> float:
	var c := p - C
	var r := c.length()
	var a := rad_to_deg(atan2(c.x, -c.y))      # 0 = north, 90 = east
	var band := smoothstep(-104.0, -70.0, a) * (1.0 - smoothstep(58.0, 92.0, a))
	var wobble := sin(a * 0.09) * 18.0 + sin(a * 0.23 + 1.3) * 9.0
	var radial := smoothstep(R - 170.0 + wobble, R - 52.0 + wobble * 0.4, r)
	return clampf(band * radial, 0.0, 1.0)


## Smooth a polyline (Catmull-Rom), one point every `step` metres.
static func smooth_path(pts: Array, step := 2.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in pts.size() - 1:
		var p0: Vector2 = pts[maxi(i - 1, 0)]
		var p1: Vector2 = pts[i]
		var p2: Vector2 = pts[i + 1]
		var p3: Vector2 = pts[mini(i + 2, pts.size() - 1)]
		var n := maxi(int(ceil(p1.distance_to(p2) / step)), 1)
		for k in n:
			var t := float(k) / float(n)
			var t2 := t * t
			var t3 := t2 * t
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
				+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	out.append(pts[-1])
	return out
