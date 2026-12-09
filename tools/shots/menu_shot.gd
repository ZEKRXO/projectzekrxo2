extends SceneTree
## The title menu with its Graphics panel open:
##   gview.sh . res://tools/shots/menu_shot.gd <out.png>

var _f := 0
var _menu


func _process(_d: float) -> bool:
	_f += 1
	if _f == 3:
		root.get_node("Gfx").use_preset("High")
		_menu = load("res://scripts/ui/main_menu.gd").new()
		root.add_child(_menu)
	if _f == 10:
		_menu._toggle_graphics()
	if _f == 40:
		var out: String = OS.get_cmdline_user_args()[0]
		root.get_viewport().get_texture().get_image().save_png(out)
		print("saved ", out)
		quit()
	return false
