class_name Houses
## Timber-and-plaster houses assembled from the Medieval Village MegaKit's
## 2 m wall modules, a tiled roof, gables, a chimney, doors and shuttered
## windows, then merged into one mesh per house type (one surface per
## material) so a whole street draws in a handful of calls.
##
## House front faces +Z; the door is in the middle of the front.

const FLOOR_H := 3.0

## type: [width, depth, floors, ground wall style, upper wall style, roof]
const TYPES := {
	"cottage": [4, 4, 1, "Plaster", "Plaster", "Roof_RoundTiles_4x4"],
	"house": [4, 6, 2, "UnevenBrick", "WoodGrid", "Roof_RoundTiles_4x6"],
	"longhouse": [4, 8, 1, "Plaster", "Plaster", "Roof_RoundTiles_4x8"],
	"townhouse": [6, 6, 2, "UnevenBrick", "WoodGrid", "Roof_RoundTiles_6x6"],
	"manor": [6, 8, 2, "UnevenBrick", "WoodGrid", "Roof_RoundTiles_6x8"],
	"hall": [8, 10, 2, "UnevenBrick", "Plaster", "Roof_RoundTiles_8x10"],
}

## Roof colours, kept to weathered clay, slate and moss tones.
const ROOFS := {
	"red": [Color(0.62, 0.33, 0.25), 0.55], "slate": [Color(0.33, 0.37, 0.43), 0.85], "moss": [Color(0.4, 0.46, 0.32), 0.8],
	"umber": [Color(0.5, 0.34, 0.26), 0.8], "plum": [Color(0.42, 0.33, 0.36), 0.8],
}
const WALLS := {
	"cream": Color(1, 1, 1), "rose": Color(1.0, 0.9, 0.88), "sky": Color(0.9, 0.95, 1.0), "honey": Color(1.0, 0.94, 0.78),
}

static var _built := {}


## The merged mesh of a house type in a roof colour and wall tint.
static func get_mesh(type: String, roof := "red", wall := "cream") -> ArrayMesh:
	var key := "%s/%s/%s" % [type, roof, wall]
	if _built.has(key):
		return _built[key]
	var base_key := type + "/base"
	if not _built.has(base_key):
		_built[base_key] = _assemble(type)
	var base: ArrayMesh = _built[base_key]
	var m := base.duplicate() as ArrayMesh
	for i in m.get_surface_count():
		var mat := m.surface_get_material(i)
		var n := String(mat.get_meta("kit_name", "")) if mat else ""
		if n == "MI_RoundTiles":
			m.surface_set_material(i, Kit.tinted(n, ROOFS[roof][0], ROOFS[roof][1]))
		elif n == "MI_Plaster" and wall != "cream":
			m.surface_set_material(i, Kit.tinted(n, Color.WHITE, 0.0, WALLS[wall]))
	_built[key] = m
	return m


## Footprint (width, depth) of a house type, for collision and placement.
static func footprint(type: String) -> Vector2:
	var t: Array = TYPES[type]
	return Vector2(t[0], t[1])


static func height(type: String) -> float:
	var t: Array = TYPES[type]
	return float(t[2]) * FLOOR_H + 3.5


static func _assemble(type: String) -> ArrayMesh:
	var t: Array = TYPES[type]
	var w: int = t[0]
	var d: int = t[1]
	var floors: int = t[2]
	var parts: Array = []        # [part, Transform3D]
	for f in floors:
		var y := f * FLOOR_H
		var style: String = t[3] if f == 0 else t[4]
		# Front (+Z) and back (-Z): modules along x. Sides along z.
		for side in 4:
			var along := w if side < 2 else d
			var n := along / 2
			var rot: float = [0.0, PI, -PI * 0.5, PI * 0.5][side]
			for k in n:
				var off := -float(along) * 0.5 + 1.0 + 2.0 * k
				var pos: Vector3
				match side:
					0: pos = Vector3(off, y, d * 0.5)
					1: pos = Vector3(-off, y, -d * 0.5)
					2: pos = Vector3(-w * 0.5, y, off)
					_: pos = Vector3(w * 0.5, y, -off)
				var xf := Transform3D(Basis(Vector3.UP, rot), pos)
				var mid := k == n / 2 if n % 2 == 1 else k == n / 2 - 1
				var module := _wall(style, f, side, k, n, mid)
				parts.append([module, xf])
				if module.contains("Door"):
					parts.append(["Door_1_Round", xf * Transform3D(Basis.IDENTITY, Vector3(-0.53, 0.0, -0.06))])
				elif module.contains("Window_Wide"):
					parts.append(["Window_Wide_Round1", xf])
					parts.append(["WindowShutters_Wide_Round_Open", xf])
				elif module.contains("Window_Thin"):
					parts.append(["Window_Thin_Round1", xf])
					parts.append(["WindowShutters_Thin_Round_Open", xf])
		for cx in [-1.0, 1.0]:
			for cz in [-1.0, 1.0]:
				parts.append(["Corner_Exterior_Wood", Transform3D(Basis.IDENTITY, Vector3(cx * w * 0.5, y, cz * d * 0.5))])
		if f > 0:
			for side in 4:
				var along2 := w if side < 2 else d
				for k in along2 / 2:
					var off2 := -float(along2) * 0.5 + 1.0 + 2.0 * k
					var rot2: float = [0.0, PI, -PI * 0.5, PI * 0.5][side]
					var pos2: Vector3
					match side:
						0: pos2 = Vector3(off2, y, d * 0.5)
						1: pos2 = Vector3(-off2, y, -d * 0.5)
						2: pos2 = Vector3(-w * 0.5, y, off2)
						_: pos2 = Vector3(w * 0.5, y, -off2)
					parts.append(["Wall_BottomCover", Transform3D(Basis(Vector3.UP, rot2), pos2)])
	var top := floors * FLOOR_H
	parts.append([t[5], Transform3D(Basis.IDENTITY, Vector3(0, top, 0))])
	var gable := "Roof_Front_Brick%d" % w
	if Kit.has(gable):
		parts.append([gable, Transform3D(Basis.IDENTITY, Vector3(0, top, d * 0.5))])
		parts.append([gable, Transform3D(Basis(Vector3.UP, PI), Vector3(0, top, -d * 0.5))])
	parts.append(["Prop_Chimney", Transform3D(Basis.IDENTITY, Vector3(w * 0.5 - 1.0, top + 0.4, -d * 0.25))])
	return _merge(parts)


static func _wall(style: String, f: int, side: int, k: int, n: int, mid: bool) -> String:
	var prefix := "Wall_UnevenBrick_" if style == "UnevenBrick" else "Wall_Plaster_"
	if f == 0 and side == 0 and mid:
		return prefix + "Door_Round"
	var window := (k + side + f) % 2 == 0
	if style == "WoodGrid":
		return "Wall_Plaster_Window_Wide_Round" if window else "Wall_Plaster_WoodGrid"
	if window:
		return prefix + ("Window_Wide_Round" if side < 2 else "Window_Thin_Round")
	return prefix + "Straight"


## Merge parts into one mesh, one surface per material.
static func _merge(parts: Array) -> ArrayMesh:
	var tools := {}        # material -> SurfaceTool
	for p in parts:
		var m := Kit.mesh(str(p[0]))
		if m == null:
			continue
		for i in m.get_surface_count():
			var mat := m.surface_get_material(i)
			if not tools.has(mat):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				tools[mat] = st
			(tools[mat] as SurfaceTool).append_from(m, i, p[1])
	var out := ArrayMesh.new()
	for mat in tools:
		var st: SurfaceTool = tools[mat]
		st.set_material(mat)
		st.commit(out)
	return out
