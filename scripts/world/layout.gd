class_name Layout
## Floor 1 of the Spire, laid out: a round floor 1.4 km across floating in
## the sky, ringed by mountains on most sides. Hearthstead, the great walled
## starting city, stands in the east; Greywatch Keep holds the middle of the
## floor; Merewick sits on the west shore of Mirror Lake; villages, farms and
## forests fill the lowlands. The Silverrun springs in the north-eastern
## peaks, runs west below the Stonewold Heights, loops south down the western
## range and back east past the south of the city, and pours off the eastern
## rim. The Spire Gate, the way up to Floor 2, rises in a basin in the
## north-western peaks. The floor boss waits in a hidden dungeon behind the
## falls at the Silverrun's spring.
##
## Positions are (x, z) on the ground; -z is north. Hearthstead is at the
## origin so the safe zone stays a circle around (0, 0).

const C := Vector2(-330, -20)        # centre of the floor
const R := 700.0                      # floor radius

const TOWN := Vector2(0, 0)
const TOWN_WALL := 100.0              # radius of the city wall
const TOWN_LEVEL := 2.0               # ground height inside the walls
const PLAZA_R := 20.0                 # cobbled plaza round the Waystone
const AVENUE_HW := 4.0                # half-width of the avenues from the gates
const RING_R := 44.0                  # inner ring street
const RING_HW := 3.0
const RING2_R := 76.0                 # outer ring street
const RING2_HW := 3.0
const GATES := {"north": Vector2(0, -1), "east": Vector2(1, 0), "south": Vector2(0, 1), "west": Vector2(-1, 0)}

const CASTLE := Vector2(-262, -112)   # Greywatch Keep, on its mound
const CASTLE_R := 34.0                # curtain wall radius
const CASTLE_RAISE := 7.0             # the mound above the plain
const LAKE := Vector2(-505, -20)
const LAKE_R := 92.0                  # mean radius; the shore wanders
const MEREWICK := Vector2(-640, -58)
const MILLBROOK := Vector2(-118, 182)
const PINEHOLLOW := Vector2(-420, 168)
const ASHFORD := Vector2(-505, 345)
const FERNHILL := Vector2(245, -100)
const HUNTERS_REST := Vector2(-236, -478)
const RUINS := Vector2(-905, 10)
const OVERLOOK := Vector2(-130, 612)
const TOWER := Vector2(-620, -520)
const TOWER_R := 26.0
const TOWER_LEVEL := 24.0
const SPRING := Vector2(98, -432)     # the Silverrun's spring: falls, and the hidden way in
const HEIGHTS := Vector2(-430, -440)  # the Stonewold Heights

## Flattened ground: [centre, inner radius, outer radius, level or NAN = the
## natural height at the centre (+ raise)].
const PADS := [
	[TOWN, 112.0, 150.0, TOWN_LEVEL],
	[MILLBROOK, 30.0, 50.0, NAN],
	[FERNHILL, 36.0, 58.0, NAN],
	[PINEHOLLOW, 26.0, 44.0, NAN],
	[ASHFORD, 26.0, 44.0, NAN],
	[MEREWICK, 36.0, 58.0, NAN],
	[TOWER, 58.0, 96.0, TOWER_LEVEL],
	[RUINS, 26.0, 46.0, 16.0],
	[OVERLOOK, 14.0, 28.0, NAN],
	[CASTLE, 50.0, 92.0, NAN],
	[HUNTERS_REST, 18.0, 32.0, NAN],
]
const PAD_CASTLE := 9

## The Silverrun, from its spring to the eastern rim (the last point lies
## past the edge, where the water falls).
const RIVER := [
	Vector2(98, -432), Vector2(62, -398), Vector2(16, -366), Vector2(-60, -346), Vector2(-150, -338),
	Vector2(-250, -344), Vector2(-350, -356), Vector2(-460, -362), Vector2(-560, -358), Vector2(-660, -346),
	Vector2(-745, -318), Vector2(-805, -262), Vector2(-840, -190), Vector2(-852, -110), Vector2(-842, -30),
	Vector2(-815, 45), Vector2(-775, 115), Vector2(-720, 180), Vector2(-650, 228), Vector2(-560, 262),
	Vector2(-460, 280), Vector2(-350, 282), Vector2(-240, 270), Vector2(-140, 254), Vector2(-40, 234),
	Vector2(60, 204), Vector2(150, 166), Vector2(240, 128), Vector2(318, 100), Vector2(392, 82),
]

const PONDS := [
	[Vector2(-210, 70), 13.0], [Vector2(150, -212), 10.0], [Vector2(-372, 58), 14.0], [Vector2(165, 42), 9.0],
	[Vector2(-470, 444), 11.0], [Vector2(-330, -268), 10.0],
]

## Roads (dirt outside the walls). Bridges stand wherever a road meets the
## river.
const ROADS := [
	# West gate -> Greywatch Keep
	[Vector2(-104, 0), Vector2(-140, -12), Vector2(-185, -40), Vector2(-212, -66), Vector2(-226, -86)],
	# The Keep's north gate -> the north crossing -> the Spire Gate
	[Vector2(-290, -140), Vector2(-330, -184), Vector2(-400, -238), Vector2(-490, -290), Vector2(-570, -328),
		Vector2(-628, -350), Vector2(-648, -394), Vector2(-650, -440), Vector2(-638, -470)],
	# The lake road: north of Mirror Lake to Merewick
	[Vector2(-330, -184), Vector2(-400, -176), Vector2(-470, -166), Vector2(-545, -150), Vector2(-598, -120),
		Vector2(-624, -92)],
	# South gate -> Millbrook -> over the river -> the south woods -> the overlook
	[Vector2(0, 104), Vector2(-14, 136), Vector2(-58, 164), Vector2(-104, 178), Vector2(-134, 206), Vector2(-150, 250),
		Vector2(-160, 300), Vector2(-170, 370), Vector2(-165, 450), Vector2(-150, 530), Vector2(-136, 592)],
	# Millbrook -> Pinehollow -> over the river -> Ashford
	[Vector2(-126, 180), Vector2(-190, 172), Vector2(-270, 164), Vector2(-350, 163), Vector2(-408, 166),
		Vector2(-458, 202), Vector2(-488, 248), Vector2(-500, 290), Vector2(-505, 326)],
	# Merewick -> south round the lake -> Pinehollow
	[Vector2(-646, -28), Vector2(-642, 40), Vector2(-610, 100), Vector2(-550, 138), Vector2(-470, 160),
		Vector2(-432, 166)],
	# Merewick -> over the river -> the Elder Watch ruins
	[Vector2(-680, -52), Vector2(-740, -40), Vector2(-800, -22), Vector2(-846, -8), Vector2(-878, 4),
		Vector2(-892, 8)],
	# East gate -> Fernhill
	[Vector2(104, 0), Vector2(140, -20), Vector2(180, -54), Vector2(216, -84), Vector2(236, -96)],
	# North gate -> over the river -> Hunter's Rest in the Northwood
	[Vector2(0, -104), Vector2(-8, -160), Vector2(-30, -230), Vector2(-70, -300), Vector2(-95, -342),
		Vector2(-130, -400), Vector2(-185, -448), Vector2(-226, -472)],
]

## Forests: [centre, radius, density, kind]. Long woods are chains of
## circles. Clearings keep villages, roads and the ruins open.
const FORESTS := [
	[Vector2(-200, -470), 85.0, 0.95, "pine"],     # Northwood
	[Vector2(-92, -452), 60.0, 0.9, "pine"],
	[Vector2(-310, -486), 52.0, 0.85, "pine"],
	[Vector2(-60, -252), 70.0, 1.0, "mixed"],      # Greywood (wolves)
	[Vector2(42, -282), 56.0, 0.95, "mixed"],
	[Vector2(-160, -268), 52.0, 0.9, "mixed"],
	[Vector2(-762, -132), 58.0, 0.9, "mixed"],     # Westbrake
	[Vector2(-735, -222), 44.0, 0.85, "pine"],
	[Vector2(-612, 150), 50.0, 0.85, "pine"],      # Pinewood
	[Vector2(-272, 462), 95.0, 0.95, "mixed"],     # Southwood
	[Vector2(-300, 368), 50.0, 0.85, "mixed"],
	[Vector2(-60, 404), 62.0, 0.9, "birch"],
	[Vector2(240, 214), 72.0, 0.95, "mixed"],      # Eastwood
	[Vector2(150, 292), 60.0, 0.9, "mixed"],
	[Vector2(58, 334), 44.0, 0.8, "birch"],
	[Vector2(122, -178), 40.0, 0.8, "birch"],      # small copses
	[Vector2(-176, 92), 38.0, 0.7, "mixed"],
	[Vector2(92, 124), 34.0, 0.6, "birch"],
	[Vector2(-372, -60), 30.0, 0.65, "birch"],
	[Vector2(-560, 420), 40.0, 0.8, "pine"],
]

## Farm fields: [centre, size (x, z), angle in degrees, crop: 0 wheat, 1 green].
const FIELDS := [
	[Vector2(200, -150), Vector2(40, 26), 10.0, 0], [Vector2(292, -62), Vector2(34, 24), -8.0, 1],
	[Vector2(196, -52), Vector2(30, 22), 5.0, 1], [Vector2(-58, 150), Vector2(30, 20), -12.0, 0],
	[Vector2(-362, 132), Vector2(28, 20), 15.0, 1], [Vector2(-440, 384), Vector2(30, 20), 0.0, 0],
	[Vector2(-662, 40), Vector2(26, 18), 20.0, 1], [Vector2(278, -146), Vector2(28, 20), -14.0, 0],
]

## Monster camps: [kind, centre, count]. Gentle beasts near the city, packs
## and stranger things further out.
const CAMPS := [
	["boar", Vector2(60, -150), 2], ["boar", Vector2(-60, -150), 2], ["boar", Vector2(124, 80), 2],
	["boar", Vector2(-150, 50), 2], ["boar", Vector2(40, 160), 2], ["boar", Vector2(-205, -20), 2],
	["boar", Vector2(170, -60), 2], ["boar", Vector2(-560, 200), 2], ["boar", Vector2(-380, 240), 2],
	["boar", Vector2(200, 20), 2], ["boar", Vector2(300, -150), 1],
	["slime", Vector2(-430, -92), 3], ["slime", Vector2(-560, 62), 3], ["slime", Vector2(-412, 62), 2],
	["slime", Vector2(-700, 40), 3], ["slime", Vector2(-462, 410), 2],
	["wolf", Vector2(-260, 430), 3], ["wolf", Vector2(-60, 424), 3], ["wolf", Vector2(-70, -262), 3],
	["wolf", Vector2(30, -292), 3], ["wolf", Vector2(-200, -490), 3], ["wolf", Vector2(-760, -150), 3],
	["wolf", Vector2(230, 222), 3], ["wolf", Vector2(150, 300), 2], ["wolf", Vector2(-600, -462), 3],
	["sporecap", Vector2(-300, 360), 2], ["sporecap", Vector2(-160, -282), 2], ["sporecap", Vector2(60, 340), 2],
	["sporecap", Vector2(-862, -42), 2], ["sporecap", Vector2(-612, 150), 2],
	["thorn_slime", Vector2(-120, -462), 2], ["thorn_slime", Vector2(-420, -430), 2], ["thorn_slime", Vector2(-488, -396), 2],
	["thorn_slime", Vector2(-880, 44), 2], ["thorn_slime", Vector2(-676, -488), 2],
]


## Named places: [name, centre, radius, kind, (label offset in metres)].
## Labels on the map and the region shown on the HUD (the first match wins,
## so smaller places first).
const PLACES := [
	["Hearthstead", TOWN, 104.0, "town"],
	["Greywatch Keep", CASTLE, 48.0, "castle"],
	["Merewick", MEREWICK, 44.0, "village"],
	["Millbrook", MILLBROOK, 40.0, "village"],
	["Fernhill", FERNHILL, 46.0, "village"],
	["Pinehollow", PINEHOLLOW, 34.0, "village"],
	["Ashford", ASHFORD, 34.0, "village"],
	["Hunter's Rest", HUNTERS_REST, 24.0, "village", Vector2(46, 4)],
	["Elder Watch Ruins", RUINS, 36.0, "ruins"],
	["The Spire Gate", TOWER, 70.0, "tower"],
	["Skyward Overlook", OVERLOOK, 26.0, "landmark"],
	["Mirror Lake", LAKE, 110.0, "water"],
	["Northwood", Vector2(-200, -470), 110.0, "forest", Vector2(0, -20)],
	["Greywood", Vector2(-60, -262), 100.0, "forest"],
	["Westbrake", Vector2(-756, -160), 70.0, "forest"],
	["Pinewood", Vector2(-612, 150), 44.0, "forest"],
	["Southwood", Vector2(-260, 450), 110.0, "forest"],
	["Eastwood", Vector2(210, 240), 90.0, "forest"],
	["Stonewold Heights", HEIGHTS, 90.0, "highland"],
]


## The Provisioner's stall: the first market stall round the plaza (the
## merchant stands on its inner side, facing the Waystone).
const SHOP_ANGLE := PI * 0.125


static func shop_pos() -> Vector2:
	return TOWN + Vector2(cos(SHOP_ANGLE), sin(SHOP_ANGLE)) * 12.4


## The name of the region a spot is in, for the HUD.
static func region_name(p: Vector2) -> String:
	for pl in PLACES:
		if p.distance_to(pl[1]) < float(pl[2]):
			return pl[0]
	if mountain_mask(p) > 0.35:
		return "Greyback Peaks"
	return "Vaelmoor Fields"


## What kind of place region_name(p) names ("town", "village", "forest", ...).
static func region_kind(p: Vector2) -> String:
	for pl in PLACES:
		if p.distance_to(pl[1]) < float(pl[2]):
			return pl[3]
	if mountain_mask(p) > 0.35:
		return "mountains"
	return "fields"


static func v3(p: Vector2, y := 0.0) -> Vector3:
	return Vector3(p.x, y, p.y)


static func in_floor(p: Vector2, margin := 0.0) -> bool:
	return p.distance_to(C) < R - margin


## Mountain ranges round the rim: [from, to (degrees, 0 = north, 90 =
## east), inner edge as a fraction of R, height scale].
const RANGES := [
	[6.0, 70.0, 0.64, 1.0],        # the Greyback Peaks (north-east)
	[-80.0, -8.0, 0.7, 1.0],       # round the Spire Gate's basin (north-west)
	[-120.0, -76.0, 0.79, 0.72],   # the western range, past the river's loop
	[-154.0, -116.0, 0.74, 0.78],  # the south-western range
	[-18.0, 12.0, 0.5, 0.3],       # the Stonewold Heights (high moor)
]


## 0..1: how much of a mountain range covers this spot (scaled so that the
## height, which goes with the square, follows the range's height scale).
static func mountain_mask(p: Vector2) -> float:
	var c := p - C
	var r := c.length()
	if r < R * 0.52:
		return 0.0
	var a := rad_to_deg(atan2(c.x, -c.y))
	var best := 0.0
	for rg: Array in RANGES:
		var a0: float = rg[0]
		var a1: float = rg[1]
		var band := smoothstep(a0 - 14.0, a0 + 8.0, a) * (1.0 - smoothstep(a1 - 8.0, a1 + 14.0, a))
		if band <= 0.0:
			continue
		var wobble := sin(a * 0.09 + a0) * 26.0 + sin(a * 0.23 + 1.3) * 12.0
		var inner: float = R * float(rg[2])
		var radial := smoothstep(inner + wobble, inner + R * 0.24 + wobble * 0.4, r)
		best = maxf(best, band * radial * sqrt(float(rg[3])))
	return clampf(best, 0.0, 1.0)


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


## Where two polylines cross: Array of [point, direction of a at the crossing].
static func crossings(a: PackedVector2Array, b: PackedVector2Array) -> Array:
	var out: Array = []
	for i in a.size() - 1:
		var p := a[i]
		var p2 := a[i + 1]
		for j in b.size() - 1:
			var q := b[j]
			var q2 := b[j + 1]
			var hit: Variant = Geometry2D.segment_intersects_segment(p, p2, q, q2)
			if hit != null:
				out.append([hit, (p2 - p).normalized()])
	return out
