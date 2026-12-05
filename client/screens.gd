extends SceneTree
# Renders the table in every language (needs a display, e.g. xvfb-run). Usage: godot --path client -s res://screens.gd -- /output/dir
func _initialize():
	call_deferred("run")
func run():
	var out=OS.get_cmdline_user_args()[0]
	var game=load("res://Table.tscn").instantiate()
	root.add_child(game)
	game.screen="table"
	game.sound=false
	game.help=false
	game.set_physics_process(false)
	for lang in ["en","hi","ur","bn","ar"]:
		game.set_lang(lang)
		game.cpu=true
		game.level=2
		await shot(out,lang+"_table")
		game.help=true
		await shot(out,lang+"_rules")
		game.help=false
		game.rack_confirm=true
		await shot(out,lang+"_confirm")
		game.rack_confirm=false
		game.hand=true
		game.say([["foul_first",-1],["foul_tail",1]]," · ")
		await shot(out,lang+"_foul")
		game.hand=false
		game.winner=1
		game.say([["wins_rack",1]])
		await shot(out,lang+"_result")
		game.winner=-1
	quit()
func shot(dir:String,name:String):
	game_redraw()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir+"/"+name+".png")
func game_redraw():
	for c in root.get_children(): if c.has_method("queue_redraw"): c.queue_redraw()
