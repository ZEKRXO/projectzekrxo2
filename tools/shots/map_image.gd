extends SceneTree
## Top-down picture of Floor 1 straight from the terrain data (no rendering):
##   godot --headless --path . --script res://tools/shots/map_image.gd -- <out.png> [pixels per metre]

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "/tmp/floor_map.png"
	var ppm := float(args[1]) if args.size() > 1 else 1.0
	var t: Script = load("res://scripts/world/terrain.gd")
	var lay: Script = load("res://scripts/world/layout.gd")
	t.ensure()
	var c: Vector2 = lay.C
	var r: float = lay.R
	var size := int((r * 2.0 + 20.0) * ppm)
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var x0 := c.x - r - 10.0
	var z0 := c.y - r - 10.0
	var sun := Vector3(-0.5, 0.75, -0.45).normalized()
	for py in size:
		for px in size:
			var x := x0 + px / ppm
			var z := z0 + py / ppm
			if Vector2(x, z).distance_to(c) > r:
				img.set_pixel(px, py, Color(0.12, 0.14, 0.2))
				continue
			var h: float = t.height_at(x, z)
			var n: Vector3 = t.normal_at(x, z)
			var p: Color = t.paint_at(x, z)
			var col := Color(0.42, 0.62, 0.3).lerp(Color(0.55, 0.66, 0.36), clampf(h / 12.0, 0.0, 1.0))
			var rock := 1.0 - smoothstep(0.62, 0.8, n.y)
			col = col.lerp(Color(0.52, 0.48, 0.44), rock)
			if h > 60.0:
				col = col.lerp(Color(0.95, 0.96, 1.0), smoothstep(60.0, 80.0, h) * smoothstep(0.55, 0.75, n.y))
			col = col.lerp(Color(0.62, 0.52, 0.38), p.b * 0.8)
			col = col.lerp(Color(0.85, 0.8, 0.62), p.a * 0.8)
			col = col.lerp(Color(0.66, 0.54, 0.38), p.r)
			col = col.lerp(Color(0.7, 0.68, 0.64), p.g)
			var shade := clampf(n.dot(sun) * 1.1, 0.35, 1.2)
			col = Color(col.r * shade, col.g * shade, col.b * shade)
			if t.is_wet(x, z):
				col = Color(0.25, 0.5, 0.78)
			img.set_pixel(px, py, col)
	img.save_png(out)
	print("saved ", out)
	quit()
